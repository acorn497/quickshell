import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: controller

    property bool active: false
    property var screen: null
    property bool tileSwapEnabled: true
    property string tileSwapTargetMode: "overlap"
    property int currentWorkspaceId: 1
    property string pendingPositionAddress: ""
    property int pendingPositionX: 0
    property int pendingPositionY: 0
    // Cross-workspace insert-plan correction (see runInsertCorrection()):
    // the address/rect the just-moved window is being walked toward, and
    // how many correction rounds have run so far.
    property string pendingInsertAddress: ""
    property var pendingInsertRect: null
    property int pendingInsertRounds: 0
    property var workspaceData: []
    property var clientData: []
    property var soloTileRect: null
    // Mirrors ToplevelManager.toplevels.values so property-change
    // notifications exist for Connections handlers (the list itself has
    // no changed signal usable from QML bindings otherwise).
    readonly property var allToplevels: ToplevelManager.toplevels.values
    // Raw JSON from the last parse of each, so a no-op refresh (nothing
    // actually changed on the compositor side) can skip reassigning
    // workspaceData/clientData. Reassigning is just wasted churn now —
    // delegate stability for the toplevels Repeater is owned by each
    // card's own slotModel (see workspaceCard.slotModel), not by this.
    property string lastWorkspacesRaw: ""
    property string lastClientsRaw: ""
    readonly property int maxWindowPreviews: 4

    // exec() on a running Process kills and restarts it, and the killed
    // run's onExited then delivers whatever partial stdout was collected —
    // typically "" — which downstream parses as an empty clients list and
    // (via each card's slotModel) tears down every preview delegate,
    // killing any in-flight tile drag. Back-to-back refresh requests are
    // common (drag start + first hover card land ~2ms apart), so a
    // still-running fetch simply keeps its in-flight result; the 1.2s
    // live-refresh timer covers whatever staleness remains.
    function refreshWorkspaceData() {
        if (!activeWorkspaceProcess.running)
            activeWorkspaceProcess.exec(["hyprctl", "-j", "activeworkspace"]);

        if (!workspaceProcess.running)
            workspaceProcess.exec(["hyprctl", "-j", "workspaces"]);

        if (!clientsProcess.running)
            clientsProcess.exec(["hyprctl", "-j", "clients"]);
    }

    // Gaps, border and reserved area only change with the config or the
    // bar, so this is measured when the view activates, not on every refresh.
    function refreshSoloTileRect() {
        if (!soloTileRectProcess.running)
            soloTileRectProcess.exec(["sh", "-c", "printf '['; hyprctl getoption general:gaps_out -j; printf ','; hyprctl getoption general:border_size -j; printf ','; hyprctl monitors -j; printf ']'"]);
    }

    function parseSoloTileRect(rawText) {
        if (!rawText || rawText.trim().length === 0)
            return;

        try {
            const values = JSON.parse(rawText);
            if (!Array.isArray(values) || values.length !== 3)
                return;

            const gaps = values[0];
            const borderOption = values[1];
            const monitors = values[2];
            if (!gaps || typeof gaps.css !== "string" || !borderOption || typeof borderOption.int !== "number" || !Array.isArray(monitors) || monitors.length === 0)
                return;

            const gapValues = gaps.css.trim().split(/\s+/).map(Number);
            if (gapValues.length < 1 || gapValues.length > 4 || gapValues.some((value) => !isFinite(value)))
                return;

            let topGap;
            let rightGap;
            let bottomGap;
            let leftGap;
            if (gapValues.length === 1) {
                topGap = rightGap = bottomGap = leftGap = gapValues[0];
            } else if (gapValues.length === 2) {
                topGap = bottomGap = gapValues[0];
                rightGap = leftGap = gapValues[1];
            } else if (gapValues.length === 3) {
                topGap = gapValues[0];
                rightGap = leftGap = gapValues[1];
                bottomGap = gapValues[2];
            } else {
                topGap = gapValues[0];
                rightGap = gapValues[1];
                bottomGap = gapValues[2];
                leftGap = gapValues[3];
            }

            let monitor = null;
            if (screen) {
                for (let i = 0; i < monitors.length; i++) {
                    if (monitors[i] && monitors[i].name === screen.name) {
                        monitor = monitors[i];
                        break;
                    }
                }
                if (!monitor)
                    return;
            } else {
                monitor = monitors[0];
            }

            if (!monitor || !Array.isArray(monitor.reserved) || monitor.reserved.length < 4)
                return;
            const scale = Number(monitor.scale);
            const monitorX = Number(monitor.x);
            const monitorY = Number(monitor.y);
            const width = Number(monitor.width);
            const height = Number(monitor.height);
            const reserved = monitor.reserved.map(Number);
            const border = borderOption.int;
            if (![scale, monitorX, monitorY, width, height, border].concat(reserved).every((value) => isFinite(value)) || scale <= 0)
                return;

            const rect = {
                "x": Math.round(monitorX + reserved[0] + leftGap + border),
                "y": Math.round(monitorY + reserved[1] + topGap + border),
                "w": Math.round(width / scale - reserved[0] - reserved[2] - leftGap - rightGap - 2 * border),
                "h": Math.round(height / scale - reserved[1] - reserved[3] - topGap - bottomGap - 2 * border)
            };
            soloTileRect = rect;
        } catch (error) {
            console.warn("Failed to parse solo tile geometry:", error);
        }
    }

    function syncFocusedWorkspace() {
        const workspace = Hyprland.focusedWorkspace;
        if (workspace && typeof workspace.id === "number")
            currentWorkspaceId = workspace.id;

    }

    function parseWorkspaces(rawText) {
        // Empty output only ever comes from a killed/failed hyprctl run
        // (real "no workspaces" is "[]"); treat it as no-data, not as data.
        if (!rawText || rawText.trim().length === 0)
            return;

        const normalized = rawText;
        if (normalized === lastWorkspacesRaw)
            return;

        lastWorkspacesRaw = normalized;
        try {
            workspaceData = JSON.parse(normalized);
        } catch (error) {
            console.warn("Failed to parse workspaces:", error);
            // Partial JSON from a killed process must not wipe live state;
            // reset the guard so the next good output isn't skipped.
            lastWorkspacesRaw = "";
        }
    }

    function parseActiveWorkspace(rawText) {
        // Empty output only ever comes from a killed/failed hyprctl run
        // (real output is always at least "{}"); treat it as no-data.
        if (!rawText || rawText.trim().length === 0)
            return;

        try {
            const workspace = JSON.parse(rawText);
            if (typeof workspace.id === "number")
                currentWorkspaceId = workspace.id;

        } catch (error) {
            console.warn("Failed to parse active workspace:", error);
        }
    }

    function parseClients(rawText) {
        // Empty output only ever comes from a killed/failed hyprctl run
        // (real "no clients" is "[]"); treat it as no-data, not as data.
        if (!rawText || rawText.trim().length === 0)
            return;

        const normalized = rawText;
        if (normalized === lastClientsRaw)
            return;

        lastClientsRaw = normalized;
        try {
            clientData = JSON.parse(normalized).filter((client) => {
                return client && client.mapped && !client.hidden;
            });
        } catch (error) {
            console.warn("Failed to parse clients:", error);
            // Partial JSON from a killed process must not wipe live state;
            // reset the guard so the next good output isn't skipped.
            lastClientsRaw = "";
        }
    }

    function workspaceById(workspaceId) {
        for (let i = 0; i < workspaceData.length; i++) {
            if (workspaceData[i].id === workspaceId)
                return workspaceData[i];

        }
        return {
            "id": workspaceId,
            "name": String(workspaceId),
            "windows": 0,
            "lastwindowtitle": "",
            "hasfullscreen": false
        };
    }

    function clientsForWorkspace(workspaceId) {
        const clients = [];
        for (let i = 0; i < clientData.length; i++) {
            const client = clientData[i];
            if (client.workspace && client.workspace.id === workspaceId)
                clients.push(client);

        }
        return clients;
    }

    function toplevelAddress(toplevel) {
        if (!toplevel || !toplevel.HyprlandToplevel)
            return "";

        const address = String(toplevel.HyprlandToplevel.address || "");
        if (address.length === 0)
            return "";

        return address.indexOf("0x") === 0 ? address : "0x" + address;
    }

    function clientForAddress(address) {
        if (!address)
            return null;

        const targetAddress = address.indexOf("0x") === 0 ? address : "0x" + address;
        for (let i = 0; i < clientData.length; i++) {
            if (clientData[i].address === targetAddress)
                return clientData[i];

        }
        return null;
    }

    function clientForToplevel(toplevel) {
        return clientForAddress(toplevelAddress(toplevel));
    }

    // Unordered address-set comparison: the preview delegates position
    // themselves from live client geometry, not model order, so a mere
    // re-sort of the same windows must not count as a model change —
    // reassigning the Repeater model destroys every delegate, and delegate
    // destruction cancels an in-flight tile drag.
    function sameToplevelSet(a, b) {
        if (!a || !b || a.length !== b.length)
            return false;

        const addresses = {};
        for (let i = 0; i < a.length; i++)
            addresses[toplevelAddress(a[i])] = true;
        for (let i = 0; i < b.length; i++) {
            if (!addresses[toplevelAddress(b[i])])
                return false;
        }
        return true;
    }

    function toplevelsForWorkspace(workspaceId) {
        const toplevels = ToplevelManager.toplevels.values || [];
        const matches = [];
        for (let i = 0; i < toplevels.length; i++) {
            const client = clientForToplevel(toplevels[i]);
            if (client && client.workspace && client.workspace.id === workspaceId)
                matches.push(toplevels[i]);

        }
        matches.sort(function(a, b) {
            const clientA = clientForToplevel(a);
            const clientB = clientForToplevel(b);
            const areaA = clientA && clientA.size ? clientA.size[0] * clientA.size[1] : 0;
            const areaB = clientB && clientB.size ? clientB.size[0] * clientB.size[1] : 0;
            return areaB - areaA;
        });
        return matches.slice(0, maxWindowPreviews);
    }

    function screenWidth() {
        return screen ? Math.max(1, screen.width) : 1920;
    }

    function screenHeight() {
        return screen ? Math.max(1, screen.height) : 1080;
    }

    function focusToplevel(toplevel) {
        const client = clientForToplevel(toplevel);
        if (!client)
            return ;

        switchWorkspaceProcess.exec(["hyprctl", "dispatch", "hl.dsp.focus({ window = \"address:" + client.address + "\" })"]);
    }

    function appIconSource(iconName) {
        if (!iconName)
            return "";

        const resolved = Quickshell.iconPath(iconName, true);
        return resolved.length > 0 ? resolved : Qt.resolvedUrl("../assets/icons/app-window.svg");
    }

    function normalizedAppKey(value) {
        return String(value || "").toLowerCase().replace(/\.desktop$/, "").replace(/[^a-z0-9]/g, "");
    }

    function clientIconSource(client) {
        if (!client)
            return "";

        const candidates = [
            client.initialClass,
            client.class,
            client.initialTitle,
            client.title
        ].filter((value) => {
            return value && String(value).length > 0;
        });

        const apps = DesktopEntries.applications.values || [];
        for (let i = 0; i < apps.length; i++) {
            const app = apps[i];
            if (!app || !app.icon)
                continue;

            const appKeys = [
                app.id,
                app.name,
                app.genericName,
                app.icon
            ].map((value) => {
                return normalizedAppKey(value);
            });

            for (let candidateIndex = 0; candidateIndex < candidates.length; candidateIndex++) {
                const candidate = normalizedAppKey(candidates[candidateIndex]);
                if (candidate.length === 0)
                    continue;

                for (let appIndex = 0; appIndex < appKeys.length; appIndex++) {
                    const appKey = appKeys[appIndex];
                    if (appKey.length > 0 && (appKey === candidate || appKey.indexOf(candidate) !== -1 || candidate.indexOf(appKey) !== -1))
                        return appIconSource(app.icon);
                }
            }
        }

        for (let i = 0; i < candidates.length; i++) {
            const direct = appIconSource(candidates[i]);
            if (direct.length > 0)
                return direct;
        }

        return "";
    }

    function switchWorkspace(workspaceId) {
        currentWorkspaceId = workspaceId;
        switchWorkspaceProcess.exec(["hyprctl", "dispatch", "hl.dsp.focus({ workspace = " + workspaceId + " })"]);
    }

    function clamp(value, minValue, maxValue) {
        return Math.max(minValue, Math.min(maxValue, value));
    }

    function moveWindowToWorkspace(address, workspaceId) {
        if (!address || address.length === 0)
            return;

        const targetAddress = address.indexOf("0x") === 0 ? address : "0x" + address;
        moveWindowProcess.exec(["hyprctl", "dispatch", "hl.dsp.window.move({ workspace = " + workspaceId + ", follow = false, window = \"address:" + targetAddress + "\" })"]);
    }

    function positionWindowAtCoordinates(address, x, y) {
        if (!address || address.length === 0)
            return;

        const targetAddress = address.indexOf("0x") === 0 ? address : "0x" + address;
        positionWindowProcess.exec(["hyprctl", "dispatch", "hl.dsp.window.move({ x = \"" + x + "\", y = \"" + y + "\", window = \"address:" + targetAddress + "\" })"]);
    }

    function swapWindows(address, targetAddress) {
        if (!address || address.length === 0 || !targetAddress || targetAddress.length === 0)
            return;

        const normalizedAddress = address.indexOf("0x") === 0 ? address : "0x" + address;
        const normalizedTarget = targetAddress.indexOf("0x") === 0 ? targetAddress : "0x" + targetAddress;
        if (normalizedAddress === normalizedTarget)
            return;

        swapWindowProcess.exec(["hyprctl", "dispatch", "hl.dsp.window.swap({ window = \"address:" + normalizedAddress + "\", target = \"address:" + normalizedTarget + "\" })"]);
    }

    function clientAtScreenPoint(workspaceId, excludeAddress, screenX, screenY) {
        let nearestClient = null;
        let nearestDistance = Number.MAX_VALUE;

        for (let i = 0; i < clientData.length; i++) {
            const client = clientData[i];
            if (!client || !client.workspace || client.workspace.id !== workspaceId || client.address === excludeAddress || !client.at || !client.size)
                continue;

            const left = client.at[0];
            const top = client.at[1];
            const right = left + client.size[0];
            const bottom = top + client.size[1];
            if (screenX >= left && screenX <= right && screenY >= top && screenY <= bottom)
                return client;

            if (tileSwapTargetMode === "overlap")
                continue;

            const centerX = left + client.size[0] / 2;
            const centerY = top + client.size[1] / 2;
            const distance = Math.pow(screenX - centerX, 2) + Math.pow(screenY - centerY, 2);
            if (distance < nearestDistance) {
                nearestDistance = distance;
                nearestClient = client;
            }
        }

        return nearestClient;
    }

    // Hyprland re-tiles on arrival and that layout can't be queried ahead of
    // the drop, so this is only an approximation of its dwindle behaviour:
    // find the sibling tile under (or nearest) the drop point, split it
    // along its longer side, and take the half nearer the cursor. The other
    // half is what that sibling shrinks to — dwindle only ever affects the
    // one tile being split, so no other sibling's rect changes. Kept as a
    // small pure function of its arguments (no manager state reads) so the
    // approximation is easy to reason about and test in isolation.
    //
    // Returns { rect, reflow }: `rect` is the ghost's rect; `reflow` is a
    // [{address, rect}] list (empty, or one entry for the split sibling) for
    // resolveDropPlan to pass through unchanged.
    function dwindleInsertRect(siblingClients, dropX, dropY, screenW, screenH) {
        const canvasRect = soloTileRect && soloTileRect.w > 0 && soloTileRect.h > 0 ? soloTileRect : {
            "x": 0,
            "y": 0,
            "w": screenW,
            "h": screenH
        };
        const fullCanvas = {
            "rect": canvasRect,
            "reflow": []
        };

        if (!siblingClients || siblingClients.length === 0)
            return fullCanvas;

        let target = null;
        let nearestDistance = Number.MAX_VALUE;
        for (let i = 0; i < siblingClients.length; i++) {
            const client = siblingClients[i];
            if (!client.at || !client.size)
                continue;

            const left = client.at[0];
            const top = client.at[1];
            const right = left + client.size[0];
            const bottom = top + client.size[1];
            if (dropX >= left && dropX <= right && dropY >= top && dropY <= bottom) {
                target = client;
                break;
            }

            const centerX = left + client.size[0] / 2;
            const centerY = top + client.size[1] / 2;
            const distance = Math.pow(dropX - centerX, 2) + Math.pow(dropY - centerY, 2);
            if (distance < nearestDistance) {
                nearestDistance = distance;
                target = client;
            }
        }

        if (!target || !target.at || !target.size)
            return fullCanvas;

        const left = target.at[0];
        const top = target.at[1];
        const width = target.size[0];
        const height = target.size[1];
        let ghostRect;
        let otherRect;

        if (width >= height) {
            const half = width / 2;
            const nearRight = dropX - left > half;
            ghostRect = {
                "x": nearRight ? left + half : left,
                "y": top,
                "w": half,
                "h": height
            };
            otherRect = {
                "x": nearRight ? left : left + half,
                "y": top,
                "w": half,
                "h": height
            };
        } else {
            const half = height / 2;
            const nearBottom = dropY - top > half;
            ghostRect = {
                "x": left,
                "y": nearBottom ? top + half : top,
                "w": width,
                "h": half
            };
            otherRect = {
                "x": left,
                "y": nearBottom ? top : top + half,
                "w": width,
                "h": half
            };
        }

        return {
            "rect": ghostRect,
            "reflow": [{
                "address": target.address,
                "rect": otherRect
            }]
        };
    }

    // ---- Drop planning -------------------------------------------------
    // resolveDropPlan() is the single source of truth for "what would
    // dropping this window here do, and exactly where would it land". The
    // ghost overlay (see the DropGhost component below) renders plan.rect;
    // finishWindowDrag() executes the very same plan. Deriving both from one
    // function guarantees what-you-see-is-where-it-lands by construction.

    function planDrop(address, sourceWorkspaceId, targetWorkspaceId, screenX, screenY, grabFx, grabFy) {
        if (!address || address.length === 0 || targetWorkspaceId <= 0)
            return null;

        grabFx = Number.isFinite(grabFx) ? clamp(grabFx, 0, 1) : 0.5;
        grabFy = Number.isFinite(grabFy) ? clamp(grabFy, 0, 1) : 0.5;
        const normalizedAddress = address.indexOf("0x") === 0 ? address : "0x" + address;
        const draggedClient = clientForAddress(normalizedAddress);
        const stayPlan = {
            "kind": "stay",
            "rect": {
                "x": draggedClient && draggedClient.at ? draggedClient.at[0] : 0,
                "y": draggedClient && draggedClient.at ? draggedClient.at[1] : 0,
                "w": draggedClient && draggedClient.size ? draggedClient.size[0] : screenWidth(),
                "h": draggedClient && draggedClient.size ? draggedClient.size[1] : screenHeight()
            },
            "targetClient": null,
            "reflow": []
        };

        if (draggedClient && draggedClient.floating) {
            const windowWidth = draggedClient.size ? draggedClient.size[0] : Math.round(screenWidth() * 0.48);
            const windowHeight = draggedClient.size ? draggedClient.size[1] : Math.round(screenHeight() * 0.48);
            const x = Math.round(clamp(screenX - grabFx * windowWidth, 0, Math.max(0, screenWidth() - windowWidth)));
            const y = Math.round(clamp(screenY - grabFy * windowHeight, 0, Math.max(0, screenHeight() - windowHeight)));
            if (sourceWorkspaceId === targetWorkspaceId && draggedClient.at && Math.abs(x - draggedClient.at[0]) <= 16 && Math.abs(y - draggedClient.at[1]) <= 16)
                return stayPlan;
            return {
                "kind": "float-position",
                "rect": {
                    "x": x,
                    "y": y,
                    "w": windowWidth,
                    "h": windowHeight
                },
                "targetClient": null,
                "reflow": []
            };
        }

        // Swaps are same-workspace only: a cross-workspace drop re-tiles the
        // target workspace as part of the move dispatch itself (Hyprland
        // splits a sibling to make room), which happens before any follow-up
        // swap could run. That makes the swap's outcome unpredictable from
        // the pre-move geometry this function reads, so the ghost and the
        // actual result would diverge. Cross-workspace drags fall through to
        // the insert branch below instead, whose prediction and execution
        // (a plain move, then Hyprland's own dwindle split) agree by
        // construction.
        const crossWorkspace = sourceWorkspaceId > 0 && sourceWorkspaceId !== targetWorkspaceId;
        const targetClient = tileSwapEnabled && !crossWorkspace ? clientAtScreenPoint(targetWorkspaceId, normalizedAddress, screenX, screenY) : null;
        if (targetClient) {
            // A swap trades the two windows' geometries outright, so the
            // target tile's destination (the dragged window's current rect)
            // is exact — reflow it there.
            const reflow = draggedClient && draggedClient.at && draggedClient.size ? [{
                "address": targetClient.address,
                "rect": {
                    "x": draggedClient.at[0],
                    "y": draggedClient.at[1],
                    "w": draggedClient.size[0],
                    "h": draggedClient.size[1]
                }
            }] : [];
            return {
                "kind": "swap",
                "rect": {
                    "x": targetClient.at[0],
                    "y": targetClient.at[1],
                    "w": targetClient.size[0],
                    "h": targetClient.size[1]
                },
                "targetClient": targetClient,
                "reflow": reflow
            };
        }

        if (sourceWorkspaceId === targetWorkspaceId)
            return stayPlan;

        const siblingClients = clientsForWorkspace(targetWorkspaceId).filter(function(client) {
            return client.address !== normalizedAddress;
        });
        const insertResult = dwindleInsertRect(siblingClients, screenX, screenY, screenWidth(), screenHeight());
        return {
            "kind": "insert",
            "rect": insertResult.rect,
            "targetClient": null,
            "reflow": insertResult.reflow
        };
    }

    function executeDrop(address, sourceWorkspaceId, targetWorkspaceId, plan) {
        if (plan && plan.kind === "stay")
            return;

        if (plan && targetWorkspaceId !== sourceWorkspaceId) {
            if (plan.kind === "float-position") {
                pendingPositionAddress = address || "";
                pendingPositionX = plan.rect.x;
                pendingPositionY = plan.rect.y;
            } else if (plan.kind === "insert" && plan.reflow.length > 0) {
                pendingInsertAddress = address || "";
                pendingInsertRect = plan.rect;
                pendingInsertRounds = 0;
            }
            moveWindowToWorkspace(address, targetWorkspaceId);
        } else if (plan && plan.kind === "float-position") {
            positionWindowAtCoordinates(address, plan.rect.x, plan.rect.y);
        } else if (plan && plan.kind === "swap" && plan.targetClient) {
            swapWindows(address, plan.targetClient.address);
        }
    }

    function planGroupDrop(addresses, targetWorkspaceId) {
        if (!Array.isArray(addresses) || addresses.length === 0 || targetWorkspaceId <= 0)
            return null;

        const moving = [];
        for (let i = 0; i < addresses.length; i++) {
            const address = addresses[i];
            const normalizedAddress = address.indexOf("0x") === 0 ? address : "0x" + address;
            const client = clientForAddress(normalizedAddress);
            if (client && client.workspace && client.workspace.id !== targetWorkspaceId)
                moving.push(normalizedAddress);
        }

        const rect = soloTileRect && soloTileRect.w > 0 && soloTileRect.h > 0 ? soloTileRect : {
            "x": 0,
            "y": 0,
            "w": screenWidth(),
            "h": screenHeight()
        };
        return {
            "kind": moving.length > 0 ? "group" : "stay",
            "rect": rect,
            "targetClient": null,
            "reflow": [],
            "moving": moving
        };
    }

    function executeGroupDrop(addresses, targetWorkspaceId) {
        const plan = planGroupDrop(addresses, targetWorkspaceId);
        if (!plan || plan.moving.length === 0 || !Number.isInteger(targetWorkspaceId) || targetWorkspaceId < 1)
            return;

        const validAddresses = plan.moving.filter(function(address) {
            return /^0x[0-9a-fA-F]+$/.test(address);
        });
        if (validAddresses.length === 0)
            return;

        const dispatches = validAddresses.map(function(address) {
            return "dispatch hl.dsp.window.move({ workspace = " + targetWorkspaceId + ", follow = false, window = \"address:" + address + "\" })";
        });
        groupMoveProcess.exec(["hyprctl", "--batch", dispatches.join(" ; ")]);
    }

    function clearPendingInsert() {
        pendingInsertAddress = "";
        pendingInsertRect = null;
        pendingInsertRounds = 0;
    }

    // movetoworkspacesilent inserts next to the target workspace's most-
    // recently-active window and picks the half via Hyprland's own mouse
    // heuristic — the drop point has no influence, so with 2+ windows the
    // landing tile usually differs from the one the ghost promised. The
    // directional window.move dispatch (verified: accepts an explicit
    // window address, preserves the window's row/column side when crossing
    // into a neighbor tile, and swaps within a node) lets a bounded loop
    // walk the window to the planned rect: re-read geometry, step toward
    // the planned center, stop when planned and actual centers mutually
    // contain each other, give up after 3 rounds.
    function runInsertCorrection(rawText) {
        if (pendingInsertAddress.length === 0 || !pendingInsertRect)
            return;

        let clients;
        try {
            clients = JSON.parse(rawText || "[]");
        } catch (error) {
            clearPendingInsert();
            return;
        }

        let moved = null;
        for (let i = 0; i < clients.length; i++) {
            if (clients[i] && clients[i].address === pendingInsertAddress && clients[i].mapped) {
                moved = clients[i];
                break;
            }
        }
        if (!moved || !moved.at || !moved.size) {
            clearPendingInsert();
            return;
        }

        const plannedCenterX = pendingInsertRect.x + pendingInsertRect.w / 2;
        const plannedCenterY = pendingInsertRect.y + pendingInsertRect.h / 2;
        const actualCenterX = moved.at[0] + moved.size[0] / 2;
        const actualCenterY = moved.at[1] + moved.size[1] / 2;
        const plannedInsideActual = plannedCenterX >= moved.at[0] && plannedCenterX <= moved.at[0] + moved.size[0] && plannedCenterY >= moved.at[1] && plannedCenterY <= moved.at[1] + moved.size[1];
        const actualInsidePlanned = actualCenterX >= pendingInsertRect.x && actualCenterX <= pendingInsertRect.x + pendingInsertRect.w && actualCenterY >= pendingInsertRect.y && actualCenterY <= pendingInsertRect.y + pendingInsertRect.h;

        if ((plannedInsideActual && actualInsidePlanned) || pendingInsertRounds >= 3) {
            clearPendingInsert();
            refreshWorkspaceData();
            return;
        }

        pendingInsertRounds++;
        const deltaX = plannedCenterX - actualCenterX;
        const deltaY = plannedCenterY - actualCenterY;
        const direction = Math.abs(deltaX) >= Math.abs(deltaY) ? (deltaX > 0 ? "r" : "l") : (deltaY > 0 ? "d" : "u");
        insertCorrectionDispatchProcess.exec(["hyprctl", "dispatch", "hl.dsp.window.move({ direction = \"" + direction + "\", window = \"address:" + pendingInsertAddress + "\" })"]);
    }

    onActiveChanged: {
        if (active) {
            syncFocusedWorkspace();
            refreshSoloTileRect();
            liveRefreshTimer.restart();
        } else {
            liveRefreshTimer.stop();
        }
    }
    Component.onCompleted: {
        controller.syncFocusedWorkspace();
        controller.refreshWorkspaceData();
        controller.refreshSoloTileRect();
    }

    Timer {
        id: liveRefreshTimer

        interval: 1200
        repeat: true
        onTriggered: controller.refreshWorkspaceData()
    }

    Timer {
        id: workspaceEventRefreshTimer

        interval: 80
        repeat: false
        onTriggered: controller.refreshWorkspaceData()
    }

    Connections {
        function onFocusedWorkspaceChanged() {
            controller.syncFocusedWorkspace();
            if (controller.active)
                workspaceEventRefreshTimer.restart();
        }

        function onRawEvent(event) {
            if (!controller.active || !event)
                return ;

            if (event.name === "workspace" || event.name === "focusedmon" || event.name === "createworkspace" || event.name === "destroyworkspace" || event.name === "movewindow" || event.name === "openwindow" || event.name === "closewindow")
                workspaceEventRefreshTimer.restart();
        }

        target: Hyprland
    }

    Process {
        id: workspaceProcess
        onExited: controller.parseWorkspaces(workspaceStdout.text)
        stdout: StdioCollector {
            id: workspaceStdout
            waitForEnd: true
        }
    }

    Process {
        id: activeWorkspaceProcess
        onExited: controller.parseActiveWorkspace(activeWorkspaceStdout.text)
        stdout: StdioCollector {
            id: activeWorkspaceStdout
            waitForEnd: true
        }
    }

    Process {
        id: clientsProcess
        onExited: controller.parseClients(clientsStdout.text)
        stdout: StdioCollector {
            id: clientsStdout
            waitForEnd: true
        }
    }

    Process {
        id: soloTileRectProcess
        onExited: controller.parseSoloTileRect(soloTileRectStdout.text)
        stdout: StdioCollector {
            id: soloTileRectStdout
            waitForEnd: true
        }
    }

    Process { id: switchWorkspaceProcess }
    Process { id: moveWindowProcess
        onExited: {
            if (controller.pendingPositionAddress.length > 0) {
                controller.positionWindowAtCoordinates(controller.pendingPositionAddress, controller.pendingPositionX, controller.pendingPositionY);
                controller.pendingPositionAddress = "";
                controller.pendingPositionX = 0;
                controller.pendingPositionY = 0;
            } else if (controller.pendingInsertAddress.length > 0) {
                insertCorrectionProcess.exec(["hyprctl", "-j", "clients"]);
            }
            controller.refreshWorkspaceData();
        }
    }
    Process { id: groupMoveProcess
        onExited: controller.refreshWorkspaceData()
    }
    Process { id: positionWindowProcess
        onExited: controller.refreshWorkspaceData()
    }
    // See runInsertCorrection()'s comment for why this loop exists.
    Process { id: insertCorrectionProcess
        onExited: controller.runInsertCorrection(insertCorrectionStdout.text)
        stdout: StdioCollector {
            id: insertCorrectionStdout
            waitForEnd: true
        }
    }
    Process { id: insertCorrectionDispatchProcess
        onExited: insertCorrectionProcess.exec(["hyprctl", "-j", "clients"])
    }
    Process { id: swapWindowProcess
        onExited: controller.refreshWorkspaceData()
    }
}

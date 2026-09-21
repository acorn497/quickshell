import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

PopupWindow {
    id: manager

    signal englishInputRequested()

    property bool open: false
    property real contentOpacity: open ? 1 : 0
    property var anchorWindow
    property color backgroundColor: "#92333F36"
    property color backgroundColorAlt: "#3A596756"
    property color borderColor: "#42FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color accentColor: "#8FEA63"
    property color accentTintColor: "#8FEA63"
    property color accentAltColor: "#78E6B0"
    property color cardColor: "#2F596351"
    property color mutedCardColor: "#283F4A3F"
    property color activeFillColor: "#52D8E7B0"
    property color offFillColor: "#28FFFFFF"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property string monoFamily: "SF Mono"
    property string iconFamily: "Symbols Nerd Font Mono"
    property int barRadius: 22
    property int textSize: 15
    property int previewScalePercent: 100
    property int previewCanvasOpacity: 22
    property int previewIconSize: 34
    property int defaultLauncherTab: 0
    property bool tileSwapEnabled: true
    property bool closeOnWorkspaceSwitch: true
    property bool windowDragEnabled: true
    property string tileSwapTargetMode: "overlap"
    property string motionLevel: "standard"
    property int selectedTab: 0
    property int selectedAppIndex: 0
    property int selectedFileIndex: 0
    property int currentWorkspaceId: 1
    property bool launcherRevealed: false
    // Stage-2 gate: launcherRevealed drives the workspacePanel/appLauncher
    // position move (stage 1, animationFastDuration); this flips true once
    // that settles, so the launcher fade/scale-in and inner content (stage
    // 2) start after, not with, it. Driven by launcherExpandTimer below —
    // Qt never emits finished for an animation owned by a Behavior, so
    // stage 2 can't be gated on a completion signal and instead rides a
    // timer tied to the same duration property that drives stage 1.
    property bool launcherExpanded: false
    // Eases independently of workspacePanel's own y/scale Behaviors so
    // appLauncher.y (built from both) settles in exactly
    // animationFastDuration with no follow-on Behavior of its own — see
    // appLauncher below.
    property real launcherGap: launcherRevealed ? 22 : 44

    Behavior on launcherGap {
        NumberAnimation {
            duration: manager.animationFastDuration
            easing.type: Tokens.easeStandard
        }
    }

    property int dragHoverWorkspaceId: -1
    property string draggingWindowAddress: ""
    property int draggingSourceWorkspaceId: -1
    property real dragTargetCanvasX: -1
    property real dragTargetCanvasY: -1
    property real dragTargetCanvasWidth: 1
    property real dragTargetCanvasHeight: 1
    // Recomputed live as the drag state above changes; the per-card ghost
    // overlays read this directly. See resolveDropPlan() for the shape.
    readonly property var dropPlan: draggingWindowAddress.length > 0 && dragHoverWorkspaceId > 0 && dragTargetCanvasX >= 0 ? resolveDropPlan(draggingWindowAddress, dragHoverWorkspaceId, dragTargetCanvasX, dragTargetCanvasY) : null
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
    property var filteredApplications: []
    property var fileResults: []
    property string appQuery: ""
    property bool applicationsReady: false
    property int applicationLoadAttempts: 0
    property bool fileSearchPending: false
    property string fileSearchQuery: ""
    readonly property int workspaceCount: 10
    readonly property int maxWindowPreviews: 4
    readonly property int panelRadius: Tokens.radiusCard
    readonly property int desiredWorkspacePanelWidth: Math.round(1032 * previewScalePercent / 100)
    readonly property int desiredWorkspacePanelHeight: Math.round(252 * previewScalePercent / 100)
    readonly property int desiredAppMenuWidth: 450
    readonly property int desiredAppMenuHeight: 468
    readonly property int availablePopupWidth: Math.max(1, Math.round(screenWidth() - 40))
    readonly property int availablePopupHeight: Math.max(1, Math.round(screenHeight() - 96))
    readonly property int desiredPopupWidth: Math.max(1100, desiredWorkspacePanelWidth + 68, desiredAppMenuWidth + 80)
    readonly property int desiredPopupHeight: Math.max(750, Math.round(24 + desiredWorkspacePanelHeight * 0.92 + 22 + desiredAppMenuHeight + 42))
    readonly property int popupWidth: Math.min(desiredPopupWidth, availablePopupWidth)
    readonly property int popupHeight: Math.min(desiredPopupHeight, availablePopupHeight)
    readonly property int workspacePanelWidth: Math.min(desiredWorkspacePanelWidth, Math.max(1, popupWidth - 32))
    readonly property int workspacePanelHeight: Math.min(desiredWorkspacePanelHeight, Math.max(1, Math.floor((popupHeight - 80) * 0.38)))
    readonly property int appMenuWidth: Math.min(desiredAppMenuWidth, Math.max(1, popupWidth - 32))
    readonly property int appMenuHeight: Math.min(desiredAppMenuHeight, Math.max(1, Math.floor(popupHeight - 24 - workspacePanelHeight * 0.92 - 22 - 24)))
    // Half the room the entrance overshoot needs, in px. The panel is inset by
    // this so that at the peak it grows out to exactly the window edge instead
    // of being clipped by the Wayland surface, which would square off the
    // rounded corners for those frames.
    readonly property int overshootRoom: Math.ceil(Math.max(popupWidth, popupHeight) * Tokens.modalOvershootRoom / 2)

    readonly property color previewOverlayColor: Qt.rgba(0, 0, 0, previewCanvasOpacity / 100)
    // Aliases kept for the existing call sites; the motion scale itself lives in
    // Tokens, which shell.qml drives from the user's motionLevel setting.
    readonly property int animationFastDuration: Tokens.durFast
    readonly property int animationMediumDuration: Tokens.durMedium
    readonly property int animationFadeDuration: Tokens.durFade

    function fontSize(offset) {
        return Math.max(11, textSize + offset);
    }

    // The switch to English is asynchronous, so text produced by the previous
    // engine can still reach the launcher. Anything outside printable ASCII in
    // that window is a leftover composition, never something the user queried.
    function latinOnly(value) {
        if (typeof value !== "string")
            return "";

        let result = "";
        for (let i = 0; i < value.length; i++) {
            const code = value.charCodeAt(i);
            if (code >= 0x20 && code <= 0x7E)
                result += value.charAt(i);
        }
        return result;
    }

    function latinTextForEvent(event) {
        if (event.key >= Qt.Key_A && event.key <= Qt.Key_Z) {
            const letter = String.fromCharCode(65 + event.key - Qt.Key_A);
            return event.modifiers & Qt.ShiftModifier ? letter : letter.toLowerCase();
        }
        if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9)
            return String.fromCharCode(48 + event.key - Qt.Key_0);
        return latinOnly(event.text || "");
    }

    function openManager() {
        // Requested before the popup is shown so the engine is already on
        // keyboard-us by the time the first keystroke arrives.
        englishInputRequested();
        launcherRevealed = false;
        initialCaptureInput.text = "";
        selectedTab = defaultLauncherTab;
        selectedAppIndex = 0;
        selectedFileIndex = 0;
        fileResults = [];
        appQuery = "";
        applicationLoadAttempts = 0;
        applicationsReady = false;
        fileSearchPending = false;
        fileSearchQuery = "";
        open = true;
        refreshWorkspaceData();
        refreshApplications();
        focusSearchTimer.restart();
    }

    function closeManager() {
        if (!open)
            return ;

        // The popup only unmaps (visible: open) rather than being destroyed,
        // so drag state left dangling here (e.g. Escape or a focus-grab loss
        // mid-drag) would otherwise survive to the next openManager() and
        // show a stuck ghost immediately on reopen.
        if (draggingWindowAddress.length > 0)
            cancelWindowDrag();

        launcherRevealed = false;
        open = false;
    }

    function toggle() {
        if (open)
            closeManager();
        else
            openManager();
    }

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

    function syncFocusedWorkspace() {
        const workspace = Hyprland.focusedWorkspace;
        if (workspace && typeof workspace.id === "number")
            currentWorkspaceId = workspace.id;

    }

    // Higher is better; -1 means "no match, exclude". Name matches rank
    // above generic-name matches, which rank above comment/id/keyword
    // matches, and within each an exact/prefix/word-start match beats a
    // plain substring — so "fire" surfaces "Firefox" before "Waveform
    // Editor" even though both merely contain the letters somewhere.
    function appMatchScore(app, query) {
        if (query.length === 0)
            return 0;

        const name = String(app.name || "").toLowerCase();
        if (name === query)
            return 100;

        if (name.indexOf(query) === 0)
            return 90;

        const words = name.split(/[\s\-_.]+/);
        for (let i = 0; i < words.length; i++) {
            if (words[i].length > 0 && words[i].indexOf(query) === 0)
                return 70;
        }
        if (name.indexOf(query) !== -1)
            return 50;

        const generic = String(app.genericName || "").toLowerCase();
        if (generic.indexOf(query) === 0)
            return 40;
        if (generic.indexOf(query) !== -1)
            return 25;

        const haystack = [app.comment || "", app.id || "", (app.keywords || []).join(" ")].join(" ").toLowerCase();
        return haystack.indexOf(query) !== -1 ? 10 : -1;
    }

    function refreshApplications() {
        const query = appQuery.toLowerCase().trim();
        const apps = DesktopEntries.applications.values || [];
        const scored = [];
        applicationLoadAttempts++;
        applicationsReady = apps.length > 0 || applicationLoadAttempts >= 12;
        for (let i = 0; i < apps.length; i++) {
            const app = apps[i];
            if (!app || app.noDisplay || !app.name)
                continue;

            const score = appMatchScore(app, query);
            if (score >= 0)
                scored.push({
                    "app": app,
                    "score": score,
                    "order": i
                });
        }
        // Stable by construction (ties keep DesktopEntries order) since the
        // index tiebreak is explicit rather than relying on sort stability.
        scored.sort(function(a, b) {
            return b.score - a.score || a.order - b.order;
        });
        filteredApplications = scored.slice(0, 42).map(function(entry) {
            return entry.app;
        });
        selectedAppIndex = Math.max(0, Math.min(selectedAppIndex, filteredApplications.length - 1));
    }

    function refreshFiles() {
        const query = appQuery.trim();

        selectedFileIndex = 0;
        fileResults = [];

        if (query.length < 2) {
            fileSearchPending = false;
            if (!fileSearchProcess.running)
                fileSearchQuery = "";
            return;
        }

        fileSearchPending = true;
        if (fileSearchProcess.running) {
            fileSearchTimer.restart();
            return;
        }

        fileSearchQuery = query;
        fileSearchProcess.exec(["/usr/bin/bash", "-lc", "find \"$HOME\" \\( -path \"$HOME/.cache\" -o -path \"$HOME/.local/share/Trash\" -o -path \"$HOME/.git\" \\) -prune -o -iname \"*$1*\" -print 2>/dev/null | head -n 40", "_", query]);
    }

    function parseFileResults(rawText) {
        const lines = String(rawText || "").split("\n").filter((line) => {
            return line.length > 0;
        });

        fileResults = lines.slice(0, 40);
        selectedFileIndex = Math.max(0, Math.min(selectedFileIndex, fileResults.length - 1));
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
        return anchorWindow && anchorWindow.screen ? Math.max(1, anchorWindow.screen.width) : 1920;
    }

    function screenHeight() {
        return anchorWindow && anchorWindow.screen ? Math.max(1, anchorWindow.screen.height) : 1080;
    }

    function previewX(client, cardWidth) {
        if (!client || !client.at)
            return 0;

        return Math.max(0, Math.min(cardWidth - 2, client.at[0] * (cardWidth / screenWidth())));
    }

    function previewY(client, cardHeight) {
        if (!client || !client.at)
            return 0;

        return Math.max(0, Math.min(cardHeight - 2, client.at[1] * (cardHeight / screenHeight())));
    }

    function previewWidth(client, cardWidth, x) {
        if (!client || !client.size)
            return Math.max(42, cardWidth * 0.46);

        const scaled = client.size[0] * (cardWidth / screenWidth());
        return Math.min(cardWidth - x, Math.max(16, scaled));
    }

    function previewHeight(client, cardHeight, y) {
        if (!client || !client.size)
            return Math.max(24, cardHeight * 0.42);

        const scaled = client.size[1] * (cardHeight / screenHeight());
        return Math.min(cardHeight - y, Math.max(12, scaled));
    }

    function focusToplevel(toplevel) {
        const client = clientForToplevel(toplevel);
        if (!client)
            return ;

        switchWorkspaceProcess.exec(["hyprctl", "dispatch", "hl.dsp.focus({ window = \"address:" + client.address + "\" })"]);
        closeManager();
    }

    function appInitial(name) {
        if (!name || name.length === 0)
            return "?";

        return name.charAt(0).toUpperCase();
    }

    function escapeMarkup(value) {
        return String(value || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    // Wraps the first case-insensitive occurrence of `query` in `text` with
    // a <font color> span. Used with Text.StyledText, which only parses a
    // safe markup subset, so escaping first is what keeps a query containing
    // "<" or "&" from being interpreted as markup.
    function highlightedLabel(text, query, matchColor) {
        const raw = String(text || "");
        const trimmedQuery = String(query || "").trim();
        if (trimmedQuery.length === 0)
            return escapeMarkup(raw);

        const index = raw.toLowerCase().indexOf(trimmedQuery.toLowerCase());
        if (index === -1)
            return escapeMarkup(raw);

        const before = escapeMarkup(raw.substring(0, index));
        const match = escapeMarkup(raw.substring(index, index + trimmedQuery.length));
        const after = escapeMarkup(raw.substring(index + trimmedQuery.length));
        return before + "<font color=\"" + matchColor + "\">" + match + "</font>" + after;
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

    function launchApp(app) {
        if (!app)
            return ;

        app.execute();
        closeManager();
    }

    function switchWorkspace(workspaceId) {
        currentWorkspaceId = workspaceId;
        switchWorkspaceProcess.exec(["hyprctl", "dispatch", "hl.dsp.focus({ workspace = " + workspaceId + " })"]);
        if (closeOnWorkspaceSwitch)
            closeManager();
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

    // ---- Drop planning -------------------------------------------------
    // resolveDropPlan() is the single source of truth for "what would
    // dropping this window here do, and exactly where would it land". The
    // ghost overlay (see the DropGhost component below) renders plan.rect;
    // finishWindowDrag() executes the very same plan. Deriving both from one
    // function guarantees what-you-see-is-where-it-lands by construction.

    function screenPointForCanvasPoint(canvasX, canvasY) {
        const canvasWidth = Math.max(1, dragTargetCanvasWidth);
        const canvasHeight = Math.max(1, dragTargetCanvasHeight);
        const ratioX = clamp(canvasX / canvasWidth, 0, 1);
        const ratioY = clamp(canvasY / canvasHeight, 0, 1);
        return {
            "x": ratioX * screenWidth(),
            "y": ratioY * screenHeight()
        };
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
        const fullCanvas = {
            "rect": {
                "x": 0,
                "y": 0,
                "w": screenW,
                "h": screenH
            },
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

    function resolveDropPlan(address, workspaceId, canvasX, canvasY) {
        if (!address || address.length === 0 || workspaceId <= 0 || canvasX < 0 || canvasY < 0)
            return null;

        const normalizedAddress = address.indexOf("0x") === 0 ? address : "0x" + address;
        const draggedClient = clientForAddress(normalizedAddress);
        const screenPoint = screenPointForCanvasPoint(canvasX, canvasY);

        if (draggedClient && draggedClient.floating) {
            const windowWidth = draggedClient.size ? draggedClient.size[0] : Math.round(screenWidth() * 0.48);
            const windowHeight = draggedClient.size ? draggedClient.size[1] : Math.round(screenHeight() * 0.48);
            const x = Math.round(clamp(screenPoint.x - windowWidth / 2, 0, Math.max(0, screenWidth() - windowWidth)));
            const y = Math.round(clamp(screenPoint.y - windowHeight / 2, 0, Math.max(0, screenHeight() - windowHeight)));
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
        const crossWorkspace = draggingSourceWorkspaceId > 0 && draggingSourceWorkspaceId !== workspaceId;
        const targetClient = tileSwapEnabled && !crossWorkspace ? clientAtScreenPoint(workspaceId, normalizedAddress, screenPoint.x, screenPoint.y) : null;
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

        const siblingClients = clientsForWorkspace(workspaceId).filter(function(client) {
            return client.address !== normalizedAddress;
        });
        const insertResult = dwindleInsertRect(siblingClients, screenPoint.x, screenPoint.y, screenWidth(), screenHeight());
        return {
            "kind": "insert",
            "rect": insertResult.rect,
            "targetClient": null,
            "reflow": insertResult.reflow
        };
    }

    function updateWindowDragTargetFromScene(sceneX, sceneY) {
        for (let i = 0; i < workspaceCount; i++) {
            const card = workspaceRepeater.itemAt(i);
            if (!card)
                continue;

            const cardPoint = card.mapFromItem(null, sceneX, sceneY);
            if (cardPoint.x < 0 || cardPoint.y < 0 || cardPoint.x > card.width || cardPoint.y > card.height)
                continue;

            const canvasPoint = card.canvasItem.mapFromItem(null, sceneX, sceneY);
            setWindowDragTarget(card.workspaceId, canvasPoint.x, canvasPoint.y, card.canvasItem.width, card.canvasItem.height);
            return card.workspaceId;
        }

        return -1;
    }

    function beginWindowDrag(address, sourceWorkspaceId, sceneX, sceneY) {
        // A new drag supersedes any insert correction still in flight.
        clearPendingInsert();
        draggingWindowAddress = address || "";
        draggingSourceWorkspaceId = sourceWorkspaceId;
        dragHoverWorkspaceId = -1;
        dragTargetCanvasX = -1;
        dragTargetCanvasY = -1;
        dragTargetCanvasWidth = 1;
        dragTargetCanvasHeight = 1;
        // clientData only self-refreshes on a timer/Hyprland-event listener
        // that's gated off while the manager is closed (see the Connections
        // block below), so it can be stale by however long the manager sat
        // closed plus however long ago openManager()'s own refresh was
        // fired (that one is async and not awaited). A drag's hover math
        // needs siblings data that's actually current, so force a refresh
        // right as the drag starts rather than waiting on the next tick.
        refreshWorkspaceData();
    }

    function updateWindowDrag(sceneX, sceneY) {
        updateWindowDragTargetFromScene(sceneX, sceneY);
    }

    function setWindowDragTarget(workspaceId, canvasX, canvasY, canvasWidth, canvasHeight) {
        if (draggingWindowAddress.length === 0)
            return;

        // Re-arm the same staleness guard as beginWindowDrag() whenever the
        // hover crosses into a *different* card: that card's clientData may
        // not have been touched since well before this drag started.
        if (dragHoverWorkspaceId !== workspaceId)
            refreshWorkspaceData();

        dragHoverWorkspaceId = workspaceId;
        dragTargetCanvasX = canvasX;
        dragTargetCanvasY = canvasY;
        dragTargetCanvasWidth = canvasWidth;
        dragTargetCanvasHeight = canvasHeight;
    }

    function clearWindowDragTarget(workspaceId) {
        if (dragHoverWorkspaceId === workspaceId)
            dragHoverWorkspaceId = -1;
    }

    function finishWindowDrag(address, sourceWorkspaceId, sceneX, sceneY) {
        const fallbackWorkspaceId = updateWindowDragTargetFromScene(sceneX, sceneY);
        const targetWorkspaceId = dragHoverWorkspaceId > 0 ? dragHoverWorkspaceId : fallbackWorkspaceId;
        const plan = targetWorkspaceId > 0 ? resolveDropPlan(address, targetWorkspaceId, dragTargetCanvasX, dragTargetCanvasY) : null;

        // Clear drag state now, before any dispatch below. Everything those
        // branches need (address, sourceWorkspaceId, targetWorkspaceId, plan)
        // is already captured in locals/params, so this doesn't change their
        // behaviour — but it means a JS exception thrown mid-dispatch (e.g. a
        // malformed plan) can no longer leave draggingWindowAddress set and
        // the ghost stuck on screen forever.
        cancelWindowDrag();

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

    function cancelWindowDrag() {
        dragHoverWorkspaceId = -1;
        draggingWindowAddress = "";
        draggingSourceWorkspaceId = -1;
        dragTargetCanvasX = -1;
        dragTargetCanvasY = -1;
        dragTargetCanvasWidth = 1;
        dragTargetCanvasHeight = 1;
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

    function revealLauncher(initialText) {
        if (!launcherRevealed) {
            launcherRevealed = true;
            // Opens stage 2 once stage 1 (the position move) has had time to
            // settle. See launcherExpandTimer for why this is a timer keyed
            // to animationFastDuration rather than an animation-finished signal.
            launcherExpandTimer.restart();
        }

        const seedText = latinOnly(initialText);
        if (seedText.length > 0)
            appQuery = seedText;

        searchInput.forceActiveFocus();
        searchInput.cursorPosition = searchInput.text.length;
    }

    // Wraps for any delta magnitude/sign (not just +-1): a plain single
    // "+ length" only guarantees a non-negative result when |delta| <=
    // length, which PageUp/PageDown steps can exceed on a short list.
    function wrapIndex(index, delta, length) {
        return ((index + delta) % length + length) % length;
    }

    function pageStep() {
        const viewport = selectedTab === 0 ? appScroll.height : fileScroll.height;
        return Math.max(1, Math.floor(viewport / (44 + Tokens.space1)));
    }

    function moveAppSelection(delta) {
        const results = selectedTab === 0 ? filteredApplications : fileResults;
        if (results.length === 0)
            return;

        if (selectedTab === 0) {
            selectedAppIndex = wrapIndex(selectedAppIndex, delta, filteredApplications.length);
            ensureSelectedAppVisible();
        } else {
            selectedFileIndex = wrapIndex(selectedFileIndex, delta, fileResults.length);
            ensureSelectedFileVisible();
        }
    }

    function launchSelectedApp() {
        if (selectedTab === 0 && filteredApplications.length > 0) {
            launchApp(filteredApplications[Math.max(0, Math.min(selectedAppIndex, filteredApplications.length - 1))]);
            return;
        }

        if (selectedTab === 1 && fileResults.length > 0)
            openFile(fileResults[Math.max(0, Math.min(selectedFileIndex, fileResults.length - 1))]);
    }

    function ensureSelectedAppVisible() {
        if (!launcherRevealed || selectedTab !== 0 || filteredApplications.length === 0)
            return;

        const rowTop = selectedAppIndex * (44 + Tokens.space1);
        const rowBottom = rowTop + 44;
        const viewportTop = appScroll.contentItem.contentY;
        const viewportBottom = viewportTop + appScroll.height;

        if (rowTop < viewportTop)
            appScroll.contentItem.contentY = rowTop;
        else if (rowBottom > viewportBottom)
            appScroll.contentItem.contentY = rowBottom - appScroll.height;
    }

    function ensureSelectedFileVisible() {
        if (!launcherRevealed || selectedTab !== 1 || fileResults.length === 0)
            return;

        const rowTop = selectedFileIndex * (44 + Tokens.space1);
        const rowBottom = rowTop + 44;
        const viewportTop = fileScroll.contentItem.contentY;
        const viewportBottom = viewportTop + fileScroll.height;

        if (rowTop < viewportTop)
            fileScroll.contentItem.contentY = rowTop;
        else if (rowBottom > viewportBottom)
            fileScroll.contentItem.contentY = rowBottom - fileScroll.height;
    }

    function fileName(path) {
        const parts = String(path || "").split("/");
        return parts.length > 0 ? parts[parts.length - 1] : String(path || "");
    }

    function parentPath(path) {
        const value = String(path || "");
        const index = value.lastIndexOf("/");
        return index > 0 ? value.substring(0, index) : value;
    }

    function openFile(path) {
        if (!path || path.length === 0)
            return;

        openFileProcess.exec(["xdg-open", path]);
        closeManager();
    }

    onAppQueryChanged: {
        selectedAppIndex = 0;
        refreshApplications();
        if (selectedTab === 1) {
            fileSearchPending = appQuery.trim().length >= 2;
            fileSearchTimer.restart();
        }

        ensureSelectedAppVisible();
        ensureSelectedFileVisible();
    }
    onSelectedTabChanged: {
        if (selectedTab === 1)
            fileSearchTimer.restart();

        searchInput.forceActiveFocus();
    }
    onLauncherRevealedChanged: {
        // Exit is still simultaneous (stage 1 + stage 2 collapse together),
        // so drop stage 2 immediately rather than waiting on the timer.
        if (!launcherRevealed) {
            launcherExpandTimer.stop();
            launcherExpanded = false;
        }
    }
    onOpenChanged: {
        if (open) {
            syncFocusedWorkspace();
            liveRefreshTimer.restart();
        } else {
            liveRefreshTimer.stop();
        }
    }
    Component.onCompleted: {
        syncFocusedWorkspace();
        refreshApplications();
        refreshWorkspaceData();
    }
    anchor.window: anchorWindow
    anchor.rect.x: anchorWindow && anchorWindow.screen ? Math.max(12, (anchorWindow.screen.width - implicitWidth) / 2) : 0
    anchor.rect.y: anchorWindow && anchorWindow.screen ? Math.max(12, Math.min(Math.max(82, (anchorWindow.screen.height - implicitHeight) / 2 - 34), anchorWindow.screen.height - implicitHeight - 12)) : 0
    implicitWidth: popupWidth
    implicitHeight: popupHeight
    color: "transparent"
    // Unmaps immediately on close instead of staying mapped through a QML
    // opacity fade — Hyprland's own fadePopupsOut (window-rules.lua /
    // look-and-feel.lua) now owns the exit animation, since only a real
    // unmap makes the compositor fade the popup's blur along with it.
    visible: open

    Timer {
        id: focusSearchTimer

        interval: 40
        repeat: false
        onTriggered: initialCaptureInput.forceActiveFocus()
    }

    Timer {
        interval: 160
        repeat: true
        running: manager.open && !manager.applicationsReady
        onTriggered: manager.refreshApplications()
    }

    Timer {
        id: liveRefreshTimer

        interval: 1200
        repeat: true
        onTriggered: manager.refreshWorkspaceData()
    }

    Timer {
        id: workspaceEventRefreshTimer

        interval: 80
        repeat: false
        onTriggered: manager.refreshWorkspaceData()
    }

    Timer {
        id: fileSearchTimer

        interval: 180
        repeat: false
        onTriggered: manager.refreshFiles()
    }

    Timer {
        id: launcherExpandTimer

        // Qt does not emit finished for an animation owned by a Behavior
        // (measured, not assumed), so stage 1's completion can't drive stage
        // 2 via a signal. interval is pinned to animationFastDuration — the
        // same property that drives workspacePanel's y/scale Behaviors and
        // launcherGap's Behavior above, i.e. stage 1's actual duration — so
        // this can't drift out of sync with it.
        interval: manager.animationFastDuration
        repeat: false
        onTriggered: manager.launcherExpanded = true
    }

    Connections {
        function onFocusedWorkspaceChanged() {
            manager.syncFocusedWorkspace();
            if (manager.open)
                workspaceEventRefreshTimer.restart();

        }

        function onRawEvent(event) {
            if (!manager.open || !event)
                return ;

            if (event.name === "workspace" || event.name === "focusedmon" || event.name === "createworkspace" || event.name === "destroyworkspace" || event.name === "movewindow" || event.name === "openwindow" || event.name === "closewindow")
                workspaceEventRefreshTimer.restart();

        }

        target: Hyprland
    }

    HyprlandFocusGrab {
        active: manager.open
        windows: [manager]
        onCleared: manager.closeManager()
    }

    Process {
        id: workspaceProcess

        onExited: manager.parseWorkspaces(workspaceStdout.text)

        stdout: StdioCollector {
            id: workspaceStdout

            waitForEnd: true
        }

    }

    Process {
        id: activeWorkspaceProcess

        onExited: manager.parseActiveWorkspace(activeWorkspaceStdout.text)

        stdout: StdioCollector {
            id: activeWorkspaceStdout

            waitForEnd: true
        }

    }

    Process {
        id: clientsProcess

        onExited: manager.parseClients(clientsStdout.text)

        stdout: StdioCollector {
            id: clientsStdout

            waitForEnd: true
        }

    }

    Process {
        id: switchWorkspaceProcess
    }

    Process {
        id: moveWindowProcess

        onExited: {
            if (manager.pendingPositionAddress.length > 0) {
                manager.positionWindowAtCoordinates(manager.pendingPositionAddress, manager.pendingPositionX, manager.pendingPositionY);
                manager.pendingPositionAddress = "";
                manager.pendingPositionX = 0;
                manager.pendingPositionY = 0;
            } else if (manager.pendingInsertAddress.length > 0) {
                insertCorrectionProcess.exec(["hyprctl", "-j", "clients"]);
            }

            manager.refreshWorkspaceData();
        }
    }

    Process {
        id: positionWindowProcess

        onExited: manager.refreshWorkspaceData()
    }

    // See runInsertCorrection()'s comment for why this loop exists.
    Process {
        id: insertCorrectionProcess

        onExited: manager.runInsertCorrection(insertCorrectionStdout.text)

        stdout: StdioCollector {
            id: insertCorrectionStdout

            waitForEnd: true
        }

    }

    Process {
        id: insertCorrectionDispatchProcess

        onExited: insertCorrectionProcess.exec(["hyprctl", "-j", "clients"])
    }

    Process {
        id: swapWindowProcess

        onExited: manager.refreshWorkspaceData()
    }

    Process {
        id: fileSearchProcess

        onExited: {
            if (manager.fileSearchQuery === manager.appQuery.trim()) {
                manager.parseFileResults(fileSearchStdout.text);
                manager.fileSearchPending = false;
            } else {
                fileSearchTimer.restart();
            }
        }

        stdout: StdioCollector {
            id: fileSearchStdout

            waitForEnd: true
        }

    }

    Process {
        id: openFileProcess
    }

    // Placement-preview tile for a drop plan's rect. Reuses previewX/Y/Width/
    // Height (the same scaling used for real window tiles) via a synthetic
    // {at, size} client, so the ghost is guaranteed to line up with the real
    // preview grid. Freezes its rect while fading out (via stickyRect) so a
    // plan going null doesn't snap the ghost back to the origin mid-fade.
    component DropGhost: Item {
        id: ghostRoot

        property var rect: null
        property real canvasWidth: 1
        property real canvasHeight: 1
        property color fillColor: manager.activeFillColor
        property color strokeColor: manager.accentColor
        property var stickyRect: null
        readonly property var ghostClient: stickyRect ? {
            "at": [stickyRect.x, stickyRect.y],
            "size": [stickyRect.w, stickyRect.h]
        } : null
        readonly property real ghostLeft: ghostClient ? manager.previewX(ghostClient, canvasWidth) : 0
        readonly property real ghostTop: ghostClient ? manager.previewY(ghostClient, canvasHeight) : 0
        readonly property real ghostWidth: ghostClient ? manager.previewWidth(ghostClient, canvasWidth, ghostLeft) : 0
        readonly property real ghostHeight: ghostClient ? manager.previewHeight(ghostClient, canvasHeight, ghostTop) : 0

        anchors.fill: parent
        z: 6
        visible: opacity > 0.001
        opacity: rect ? 1 : 0

        onRectChanged: {
            if (rect)
                stickyRect = rect;
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Tokens.durFast
                easing.type: Tokens.easeStandard
            }
        }

        Rectangle {
            x: ghostRoot.ghostLeft
            y: ghostRoot.ghostTop
            width: ghostRoot.ghostWidth
            height: ghostRoot.ghostHeight
            radius: Tokens.radiusChip
            color: ghostRoot.fillColor
            border.color: ghostRoot.strokeColor
            border.width: Tokens.borderThick

            Behavior on x {
                NumberAnimation {
                    duration: Tokens.durFast
                    easing.type: Tokens.easeStandard
                }
            }

            Behavior on y {
                NumberAnimation {
                    duration: Tokens.durFast
                    easing.type: Tokens.easeStandard
                }
            }

            Behavior on width {
                NumberAnimation {
                    duration: Tokens.durFast
                    easing.type: Tokens.easeStandard
                }
            }

            Behavior on height {
                NumberAnimation {
                    duration: Tokens.durFast
                    easing.type: Tokens.easeStandard
                }
            }
        }
    }

    Rectangle {
        id: panel

        anchors.fill: parent
        anchors.margins: manager.overshootRoom
        opacity: manager.contentOpacity
        // The overlay's own entrance, on durModalEnter. Distinct from
        // workspacePanel's scale below, which is a three-state property
        // (entrance / resting / shrunk once the launcher is revealed) running
        // on durFast and feeding appLauncher's y - that one keeps its own
        // shallower travel.
        scale: manager.open ? 1 : Tokens.scaleModalEnter
        transformOrigin: Item.Center
        color: "transparent"
        border.width: 0
        clip: true

        // NumberAnimation, not *Animator. These were render-thread Animators
        // for frame safety, but this is a PopupWindow: on an xdg-popup surface
        // the Animators snap to the settled value instead of interpolating,
        // because the render-thread node isn't ready when the surface maps
        // (measured 2026-09-01 on Settings, same surface type). The Animator
        // pattern is only correct on PowerLaunchpad, which is a PanelWindow.
        Behavior on opacity {
            NumberAnimation {
                duration: manager.open ? Tokens.durModalEnter : Tokens.durMedium
                easing.type: manager.open ? Tokens.easeStandard : Tokens.easeExit
            }
        }

        Behavior on scale {
            NumberAnimation {
                // Unconditional: `visible: open` unmaps the surface the instant
                // the flag flips, so the exit branch was never drawn - and
                // binding easing to the same flag that drives scale is an
                // unordered race that can hand the entrance the exit curve.
                duration: Tokens.durModalEnter
                easing.type: Tokens.easeEmphasis
                easing.overshoot: Tokens.overshootModal
            }
        }

        Item {
            id: contentLayer

            anchors.fill: parent
            enabled: manager.open
            focus: true

            Keys.onPressed: function(event) {
                if (manager.launcherRevealed)
                    return;

                if (event.key === Qt.Key_Escape) {
                    manager.closeManager();
                    event.accepted = true;
                    return;
                }

                if (event.key === Qt.Key_Shift || event.key === Qt.Key_Control || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta)
                    return;

                manager.revealLauncher(manager.latinTextForEvent(event));
                manager.englishInputRequested();
                event.accepted = true;
            }

            TextInput {
                id: initialCaptureInput

                width: 1
                height: 1
                x: 0
                y: 0
                opacity: 0
                visible: manager.open && !manager.launcherRevealed
                enabled: visible

                onTextEdited: {
                    const initialText = text;
                    text = "";
                    if (initialText.length === 0)
                        return;

                    manager.revealLauncher(initialText);
                    manager.englishInputRequested();
                }
                onPreeditTextChanged: {
                    if (preeditText.length === 0)
                        return;

                    manager.revealLauncher("");
                    manager.englishInputRequested();
                }
                Keys.onEscapePressed: manager.closeManager()
            }

            Rectangle {
                id: workspacePanel

                width: manager.workspacePanelWidth
                height: manager.workspacePanelHeight
                x: (parent.width - width) / 2
                y: !manager.open ? 138 : manager.launcherRevealed ? 24 : 118
                scale: !manager.open ? 0.98 : manager.launcherRevealed ? 0.92 : 1
                transformOrigin: Item.Center
                radius: manager.panelRadius
                color: manager.backgroundColor
                border.color: manager.borderColor
                border.width: Tokens.borderThick
                clip: true

                Behavior on y {
                    NumberAnimation {
                        duration: manager.animationFastDuration
                        easing.type: Tokens.easeStandard
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: manager.animationFastDuration
                        easing.type: Tokens.easeStandard
                    }
                }

                Grid {
                    id: workspaceGrid

                    anchors.fill: parent
                    anchors.margins: Tokens.space1
                    columns: 5
                    rows: 2
                    columnSpacing: Tokens.space1
                    rowSpacing: Tokens.space1

                    Repeater {
                        id: workspaceRepeater

                        model: manager.workspaceCount

                        Rectangle {
                            id: workspaceCard

                            required property int index
                            property alias canvasItem: workspaceCanvas
                            readonly property int workspaceId: index + 1
                            readonly property var workspaceInfo: manager.workspaceById(workspaceId)
                            readonly property var workspaceClients: manager.clientsForWorkspace(workspaceId)
                            readonly property bool activeWorkspace: workspaceId === manager.currentWorkspaceId
                            readonly property bool dropTarget: manager.dragHoverWorkspaceId === workspaceId
                            readonly property bool hovered: workspaceMouse.containsMouse && manager.draggingWindowAddress.length === 0
                            // This card's own slice of manager.dropPlan: the ghost
                            // only ever renders on the actually-hovered card.
                            readonly property var primaryDropPlan: dropTarget ? manager.dropPlan : null
                            // Stable identity model for the preview tiles: only reassigned when the
                            // membership of this card's preview set actually changes. The obvious
                            // binding — model: manager.toplevelsForWorkspace(...) — hands the
                            // Repeater a fresh array identity on every clientData refresh (~1.2s),
                            // destroying all delegates and thereby cancelling any in-flight drag.
                            property var slotModel: []

                            function refreshSlotModel() {
                                const next = manager.toplevelsForWorkspace(workspaceId);
                                if (!manager.sameToplevelSet(slotModel, next))
                                    slotModel = next;
                            }

                            width: (workspaceGrid.width - workspaceGrid.columnSpacing * 4) / 5
                            height: (workspaceGrid.height - workspaceGrid.rowSpacing) / 2
                            radius: Tokens.radiusChip
                            color: dropTarget || activeWorkspace ? manager.activeFillColor : hovered ? manager.backgroundColorAlt : manager.mutedCardColor
                            border.color: dropTarget ? manager.accentColor : activeWorkspace ? manager.borderColor : manager.softBorderColor
                            border.width: dropTarget ? Tokens.borderThick : activeWorkspace ? Tokens.borderThin : hovered ? Tokens.borderThin : 0
                            clip: manager.draggingWindowAddress.length === 0

                            Behavior on color {
                                ColorAnimation {
                                    duration: Tokens.durFast
                                    easing.type: Tokens.easeStandard
                                }
                            }

                            Behavior on border.color {
                                ColorAnimation {
                                    duration: Tokens.durFast
                                    easing.type: Tokens.easeStandard
                                }
                            }

                            DropArea {
                                anchors.fill: parent
                                enabled: manager.draggingWindowAddress.length > 0
                                z: 20
                                function updateTarget(drag) {
                                    const point = workspaceCanvas.mapFromItem(workspaceCard, drag.x, drag.y);
                                    manager.setWindowDragTarget(workspaceCard.workspaceId, point.x, point.y, workspaceCanvas.width, workspaceCanvas.height);
                                }
                                onEntered: function(drag) {
                                    updateTarget(drag);
                                }
                                onPositionChanged: function(drag) {
                                    updateTarget(drag);
                                }
                                onExited: {
                                    manager.clearWindowDragTarget(workspaceCard.workspaceId);
                                }
                            }

                            MouseArea {
                                id: workspaceMouse

                                // Explicitly stacked below workspaceCanvas (and the
                                // per-window LiveWindowPreview MouseAreas nested inside
                                // it). Both MouseAreas fully overlap here, and with tied
                                // (default) z values Qt Quick's hover/cursor arbitration
                                // between them is effectively undefined, letting this
                                // background MouseArea's static cursorShape win over the
                                // preview's own cursor (e.g. DragMoveCursor while
                                // dragging). Pinning it behind guarantees the topmost,
                                // more specific MouseArea always owns hover/cursor for
                                // the area it covers.
                                z: -1
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: manager.switchWorkspace(workspaceCard.workspaceId)
                            }

                            Component.onCompleted: refreshSlotModel()

                            Connections {
                                target: manager
                                function onClientDataChanged() { workspaceCard.refreshSlotModel(); }
                                function onAllToplevelsChanged() { workspaceCard.refreshSlotModel(); }
                            }

                            Rectangle {
                                visible: workspaceCard.activeWorkspace
                                z: 12
                                width: Math.min(34, parent.width - Tokens.space4)
                                height: 3
                                radius: height / 2
                                color: manager.accentColor

                                anchors {
                                    top: parent.top
                                    horizontalCenter: parent.horizontalCenter
                                    topMargin: Tokens.space1
                                }
                            }

                            Rectangle {
                                id: workspaceCanvas

                                readonly property real screenRatio: manager.screenWidth() / manager.screenHeight()
                                // Match the grid's inset inside every card as well, so
                                // previews never touch one pair of edges after aspect fitting.
                                readonly property real maxCanvasWidth: Math.max(1, parent.width - Tokens.space1 * 2)
                                readonly property real maxCanvasHeight: Math.max(1, parent.height - Tokens.space1 * 2)

                                width: Math.min(maxCanvasWidth, maxCanvasHeight * screenRatio)
                                height: Math.min(maxCanvasHeight, maxCanvasWidth / screenRatio)
                                anchors.centerIn: parent
                                radius: 4
                                color: manager.previewOverlayColor
                                border.width: 0

                                Repeater {
                                    model: workspaceCard.slotModel

                                    Item {
                                        id: previewSlot

                                        required property var modelData
                                        readonly property var client: manager.clientForToplevel(modelData)
                                        // While this card is the active drop target, prefer
                                        // the plan's predicted post-drop rect for this tile
                                        // (see resolveDropPlan()'s reflow field) over its
                                        // real geometry, so siblings visibly make room for
                                        // the ghost before the drop actually happens.
                                        readonly property var reflowEntry: workspaceCard.dropTarget && manager.dropPlan && client ? manager.dropPlan.reflow.find(function(entry) {
                                            return entry.address === client.address;
                                        }) : undefined
                                        readonly property var effectiveClient: reflowEntry ? {
                                            "at": [reflowEntry.rect.x, reflowEntry.rect.y],
                                            "size": [reflowEntry.rect.w, reflowEntry.rect.h]
                                        } : client
                                        readonly property real previewLeft: manager.previewX(effectiveClient, workspaceCanvas.width)
                                        readonly property real previewTop: manager.previewY(effectiveClient, workspaceCanvas.height)

                                        x: previewLeft
                                        y: previewTop
                                        width: manager.previewWidth(effectiveClient, workspaceCanvas.width, previewLeft)
                                        height: manager.previewHeight(effectiveClient, workspaceCanvas.height, previewTop)
                                        z: previewWindow.dragging ? 8 : 2

                                        // Reflow to a moved/resized tile once it settles
                                        // (workspace data refresh). Disabled during this
                                        // slot's own drag so it doesn't fight the live
                                        // MouseArea-driven follow of previewWindow.x/y.
                                        Behavior on x {
                                            enabled: !previewWindow.dragging
                                            NumberAnimation {
                                                duration: Tokens.durMedium
                                                easing.type: Tokens.easeStandard
                                            }
                                        }

                                        Behavior on y {
                                            enabled: !previewWindow.dragging
                                            NumberAnimation {
                                                duration: Tokens.durMedium
                                                easing.type: Tokens.easeStandard
                                            }
                                        }

                                        Behavior on width {
                                            enabled: !previewWindow.dragging
                                            NumberAnimation {
                                                duration: Tokens.durMedium
                                                easing.type: Tokens.easeStandard
                                            }
                                        }

                                        Behavior on height {
                                            enabled: !previewWindow.dragging
                                            NumberAnimation {
                                                duration: Tokens.durMedium
                                                easing.type: Tokens.easeStandard
                                            }
                                        }

                                        // Marks the vacated spot while the tile above is
                                        // being dragged elsewhere (previewWindow moves via
                                        // its own x/y offset, uncovering this).
                                        Rectangle {
                                            anchors.fill: parent
                                            visible: previewWindow.dragging
                                            radius: Tokens.radiusChip
                                            color: manager.offFillColor
                                            border.color: manager.softBorderColor
                                            border.width: Tokens.borderThin
                                        }

                                        LiveWindowPreview {
                                            id: previewWindow

                                            x: 0
                                            y: 0
                                            width: parent.width
                                            height: parent.height
                                            toplevel: previewSlot.modelData
                                            previewLive: manager.open
                                            draggable: manager.windowDragEnabled
                                            dragAddress: previewSlot.client ? previewSlot.client.address : ""
                                            dragWorkspaceId: previewSlot.client && previewSlot.client.workspace ? previewSlot.client.workspace.id : -1
                                            invalidTarget: manager.draggingWindowAddress.length > 0 && manager.dragHoverWorkspaceId <= 0
                                            iconSource: manager.clientIconSource(previewSlot.client)
                                            iconSize: manager.previewIconSize
                                            fallbackText: previewSlot.client ? previewSlot.client.class : ""
                                            fillColor: manager.cardColor
                                            hoverColor: manager.backgroundColorAlt
                                            borderColor: manager.softBorderColor
                                            overlayColor: manager.previewOverlayColor
                                            textColor: manager.textColor
                                            textFamily: manager.textFamily
                                            textSize: Tokens.textCaption
                                            onClicked: manager.focusToplevel(previewSlot.modelData)
                                            onDragStarted: function(address, sourceWorkspaceId, sceneX, sceneY) {
                                                manager.beginWindowDrag(address, sourceWorkspaceId, sceneX, sceneY);
                                            }
                                            onDragMoved: function(address, sourceWorkspaceId, sceneX, sceneY) {
                                                manager.updateWindowDrag(sceneX, sceneY);
                                            }
                                            onDragFinished: function(address, sourceWorkspaceId, sceneX, sceneY) {
                                                manager.finishWindowDrag(address, sourceWorkspaceId, sceneX, sceneY);
                                            }
                                            onDragCanceled: manager.cancelWindowDrag()
                                        }
                                    }

                                }

                                DropGhost {
                                    rect: workspaceCard.primaryDropPlan ? workspaceCard.primaryDropPlan.rect : null
                                    canvasWidth: workspaceCanvas.width
                                    canvasHeight: workspaceCanvas.height
                                    fillColor: Qt.rgba(manager.accentTintColor.r, manager.accentTintColor.g, manager.accentTintColor.b, 0.32)
                                    strokeColor: manager.accentColor
                                }

                            }

                            Text {
                                anchors.fill: parent
                                text: workspaceCard.workspaceId
                                color: workspaceCard.activeWorkspace ? manager.accentColor : manager.mutedTextColor
                                opacity: workspaceCard.workspaceClients.length > 0 ? 0 : workspaceCard.activeWorkspace ? 0.92 : 0.38
                                font.family: manager.titleFamily
                                font.weight: Tokens.weightTitle
                                font.pixelSize: Tokens.textHeading
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }

                        }

                    }

                }

            }

            Rectangle {
                visible: false
                width: parent.width
                x: (parent.width - width) / 2
                y: workspacePanel.y + workspacePanel.height + 18
                height: Tokens.borderThin
                color: manager.softBorderColor
                opacity: 0.7
            }

            Row {
                id: appLauncher

                width: manager.appMenuWidth
                x: (parent.width - width) / 2
                // Built entirely from already-eased sources (workspacePanel's
                // y/scale Behaviors, launcherGap's own Behavior, all pinned to
                // animationFastDuration) so this needs no Behavior of its own
                // and settles in exactly animationFastDuration.
                y: workspacePanel.y + workspacePanel.height * workspacePanel.scale + manager.launcherGap
                height: manager.appMenuHeight
                spacing: 0
                opacity: manager.launcherExpanded ? 1 : 0
                scale: manager.launcherExpanded ? 1 : 0.94
                enabled: manager.launcherRevealed

                Behavior on opacity {
                    NumberAnimation {
                        duration: manager.launcherRevealed ? manager.animationFadeDuration : manager.animationFastDuration
                        easing.type: manager.launcherRevealed ? Tokens.easeStandard : Tokens.easeExit
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: manager.launcherRevealed ? manager.animationMediumDuration : manager.animationFastDuration
                        easing.type: manager.launcherRevealed ? Tokens.easeStandard : Tokens.easeExit
                    }
                }

                Rectangle {
                    width: parent.width
                    height: parent.height
                    radius: manager.panelRadius
                    color: manager.backgroundColor
                    border.color: manager.borderColor
                    border.width: Tokens.borderThick
                    clip: true

                    Column {
                        anchors.fill: parent
                        anchors.margins: Tokens.padPanel
                        spacing: Tokens.space3

                        Rectangle {
                            id: searchBox

                            width: parent.width
                            // Same 44px row rhythm as the result rows below.
                            height: 44
                            opacity: manager.launcherExpanded ? 1 : 0
                            radius: Tokens.radiusRow
                            color: manager.mutedCardColor
                            border.color: searchInput.activeFocus ? manager.accentColor : manager.softBorderColor
                            border.width: Tokens.borderThin
                            transform: Translate {
                                y: manager.launcherExpanded ? 0 : Tokens.space2

                                Behavior on y {
                                    NumberAnimation {
                                        duration: Tokens.durMedium
                                        easing.type: Tokens.easeStandard
                                    }
                                }
                            }


                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Tokens.durMedium
                                    easing.type: Tokens.easeStandard
                                }
                            }

                            SvgIcon {
                                iconName: "search"
                                iconSize: Tokens.iconMedium
                                iconColor: manager.mutedTextColor
                                opacity: 0.7

                                anchors {
                                    left: parent.left
                                    leftMargin: Tokens.space4
                                    verticalCenter: parent.verticalCenter
                                }

                            }

                            TextInput {
                                id: searchInput

                                text: manager.appQuery
                                color: manager.textColor
                                selectionColor: manager.activeFillColor
                                selectedTextColor: manager.textColor
                                font.family: manager.textFamily
                                font.pixelSize: Tokens.textBodyLarge
                                clip: true
                                height: parent.height
                                verticalAlignment: TextInput.AlignVCenter
                                onTextChanged: manager.appQuery = text
                                Keys.onEscapePressed: manager.closeManager()
                                Keys.onUpPressed: {
                                    manager.moveAppSelection(-1);
                                }
                                Keys.onDownPressed: {
                                    manager.moveAppSelection(1);
                                }
                                Keys.onReturnPressed: {
                                    manager.launchSelectedApp();
                                }
                                Keys.onTabPressed: {
                                    manager.selectedTab = manager.selectedTab === 0 ? 1 : 0;
                                }
                                Keys.onBacktabPressed: {
                                    manager.selectedTab = manager.selectedTab === 0 ? 1 : 0;
                                }
                                // PageUp/PageDown have no dedicated Keys.onXPressed
                                // signal, so they're handled in the general handler;
                                // only claiming those two keys leaves everything else
                                // (including Up/Down/Return/Escape above) alone.
                                Keys.onPressed: function(event) {
                                    if (event.key === Qt.Key_PageDown) {
                                        manager.moveAppSelection(manager.pageStep());
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_PageUp) {
                                        manager.moveAppSelection(-manager.pageStep());
                                        event.accepted = true;
                                    }
                                }

                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    // Clears the search glyph: inset + icon + gap.
                                    leftMargin: Tokens.space4 + Tokens.iconMedium + Tokens.space3
                                    rightMargin: Tokens.space4
                                    verticalCenter: parent.verticalCenter
                                }

                            }

                            Text {
                                visible: searchInput.text.length === 0
                                text: manager.selectedTab === 0 ? "Search apps" : "Search files"
                                color: manager.mutedTextColor
                                opacity: 0.7
                                font.family: manager.textFamily
                                font.pixelSize: Tokens.textBodyLarge
                                height: parent.height
                                verticalAlignment: Text.AlignVCenter

                                anchors {
                                    left: searchInput.left
                                    verticalCenter: parent.verticalCenter
                                }

                            }

                        }

                        Row {
                            id: launcherTabs

                            width: parent.width
                            height: Tokens.controlMedium
                            opacity: manager.launcherExpanded ? 1 : 0
                            spacing: Tokens.space3
                            transform: Translate {
                                y: manager.launcherExpanded ? 0 : Tokens.space2

                                Behavior on y {
                                    NumberAnimation {
                                        duration: Tokens.durMedium
                                        easing.type: Tokens.easeStandard
                                    }
                                }
                            }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Tokens.durMedium
                                    easing.type: Tokens.easeStandard
                                }
                            }

                            Repeater {
                                model: [{
                                    "tab": 0,
                                    "icon": "layout-grid",
                                    "label": "Apps"
                                }, {
                                    "tab": 1,
                                    "icon": "folder",
                                    "label": "Files"
                                }]

                                Rectangle {
                                    required property var modelData
                                    readonly property bool selected: manager.selectedTab === modelData.tab

                                    width: (parent.width - parent.spacing) / 2
                                    height: parent.height
                                    radius: height / 2
                                    color: selected ? manager.activeFillColor : tabMouse.containsMouse ? manager.backgroundColorAlt : manager.mutedCardColor

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: Tokens.space2

                                        SvgIcon {
                                            iconName: modelData.icon
                                            iconSize: Tokens.iconMedium
                                            iconColor: selected ? manager.textColor : manager.mutedTextColor
                                            opacity: selected ? 1 : 0.76
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.label
                                            color: selected ? manager.textColor : manager.mutedTextColor
                                            opacity: selected ? 1 : 0.82
                                            font.family: manager.textFamily
                                            font.weight: selected ? Tokens.weightTitle : Tokens.weightEmphasis
                                            font.pixelSize: Tokens.textSmall
                                        }
                                    }

                                    MouseArea {
                                        id: tabMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: manager.selectedTab = parent.modelData.tab
                                    }

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Tokens.durFast
                                            easing.type: Tokens.easeStandard
                                        }

                                    }

                                }

                            }

                        }

                        ScrollView {
                            id: appScroll

                            // opacity-gated rather than a hard visible toggle so
                            // switching tabs crossfades instead of snapping.
                            visible: opacity > 0.001
                            width: parent.width
                            // The two Column gaps are the only vertical space
                            // outside the fixed search and tab rows.
                            height: parent.height - 44 - Tokens.controlMedium - Tokens.space3 * 2
                            opacity: manager.launcherExpanded && manager.selectedTab === 0 ? 1 : 0
                            clip: true
                            contentWidth: availableWidth
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                            transform: Translate {
                                y: manager.launcherExpanded ? 0 : Tokens.space3

                                Behavior on y {
                                    NumberAnimation {
                                        duration: Tokens.durMedium
                                        easing.type: Tokens.easeStandard
                                    }
                                }
                            }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Tokens.durMedium
                                    easing.type: Tokens.easeStandard
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: Tokens.space1

                                Item {
                                    width: parent.width
                                    height: visible ? appScroll.height : 0
                                    visible: manager.filteredApplications.length === 0

                                    Column {
                                        x: Math.round((parent.width - implicitWidth) / 2)
                                        y: Math.round((parent.height - implicitHeight) / 2)
                                        spacing: Tokens.space2

                                        SvgIcon {
                                            anchors.verticalCenter: undefined
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            iconName: manager.applicationsReady ? "search-x" : "layout-grid"
                                            iconSize: Tokens.iconLarge
                                            iconColor: manager.mutedTextColor
                                            opacity: 0.58
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: manager.applicationsReady ? "No apps found" : "Loading apps…"
                                            color: manager.textColor
                                            font.family: manager.textFamily
                                            font.weight: Tokens.weightEmphasis
                                            font.pixelSize: Tokens.textBody
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            visible: manager.applicationsReady
                                            text: manager.appQuery.trim().length > 0 ? "Try a different search" : "No applications available"
                                            color: manager.mutedTextColor
                                            opacity: 0.72
                                            font.family: manager.textFamily
                                            font.pixelSize: Tokens.textCaption
                                        }
                                    }
                                }

                                Repeater {
                                    model: manager.filteredApplications

                                    Rectangle {
                                        id: appRow

                                        required property var modelData
                                        required property int index
                                        readonly property bool selected: index === manager.selectedAppIndex

                                        width: parent.width
                                        // Shared list-row height across the shell (Tokens has no 44).
                                        height: 44
                                        radius: Tokens.radiusRow
                                        color: selected ? manager.activeFillColor : appMouse.containsMouse ? manager.mutedCardColor : "transparent"
                                        border.color: selected ? manager.borderColor : "transparent"
                                        border.width: selected ? Tokens.borderThin : 0

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: Tokens.space3
                                            anchors.rightMargin: Tokens.space3
                                            spacing: Tokens.space3

                                            Rectangle {
                                                width: Tokens.tileSmall
                                                height: Tokens.tileSmall
                                                radius: Tokens.radiusTile
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: manager.mutedCardColor

                                                IconImage {
                                                    id: appIcon

                                                    anchors.centerIn: parent
                                                    width: Tokens.iconLarge
                                                    height: Tokens.iconLarge
                                                    source: manager.appIconSource(appRow.modelData.icon)
                                                }

                                                Text {
                                                    anchors.centerIn: parent
                                                    visible: appIcon.source.length === 0 || appIcon.status === Image.Error
                                                    text: manager.appInitial(appRow.modelData.name)
                                                    color: manager.textColor
                                                    font.family: manager.titleFamily
                                                    font.weight: Tokens.weightTitle
                                                    font.pixelSize: Tokens.textBody
                                                }

                                            }

                                            Column {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - (Tokens.tileSmall + Tokens.space3)
                                                spacing: Tokens.space0

                                                Text {
                                                    width: parent.width
                                                    textFormat: Text.StyledText
                                                    text: manager.highlightedLabel(appRow.modelData.name, manager.appQuery, manager.accentColor)
                                                    color: manager.textColor
                                                    font.family: manager.textFamily
                                                    font.weight: Tokens.weightEmphasis
                                                    font.pixelSize: Tokens.textBody
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    width: parent.width
                                                    text: appRow.modelData.genericName || appRow.modelData.comment || appRow.modelData.id
                                                    color: manager.mutedTextColor
                                                    font.family: manager.textFamily
                                                    font.weight: Tokens.weightBody
                                                    font.pixelSize: Tokens.textCaption
                                                    elide: Text.ElideRight
                                                }

                                            }

                                        }

                                        MouseArea {
                                            id: appMouse

                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: manager.selectedAppIndex = appRow.index
                                            onClicked: manager.launchApp(appRow.modelData)
                                        }

                                        Behavior on color {
                                            ColorAnimation {
                                                duration: Tokens.durFast
                                                easing.type: Tokens.easeStandard
                                            }

                                        }

                                    }

                                }

                            }

                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AsNeeded
                                width: Tokens.space1

                                contentItem: Rectangle {
                                    implicitWidth: Tokens.space0
                                    radius: 1
                                    color: manager.softBorderColor
                                }

                                background: Item {
                                }

                            }

                        }

                        ScrollView {
                            id: fileScroll

                            // opacity-gated rather than a hard visible toggle so
                            // switching tabs crossfades instead of snapping.
                            visible: opacity > 0.001
                            width: parent.width
                            height: parent.height - 44 - Tokens.controlMedium - Tokens.space3 * 2
                            opacity: manager.launcherExpanded && manager.selectedTab === 1 ? 1 : 0
                            clip: true
                            contentWidth: availableWidth
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                            transform: Translate {
                                y: manager.launcherExpanded ? 0 : Tokens.space3

                                Behavior on y {
                                    NumberAnimation {
                                        duration: Tokens.durMedium
                                        easing.type: Tokens.easeStandard
                                    }
                                }
                            }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Tokens.durMedium
                                    easing.type: Tokens.easeStandard
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: Tokens.space1

                                Item {
                                    id: fileEmptyState

                                    readonly property string trimmedQuery: manager.appQuery.trim()

                                    width: parent.width
                                    height: visible ? fileScroll.height : 0
                                    visible: trimmedQuery.length < 2 || manager.fileResults.length === 0

                                    Column {
                                        x: Math.round((parent.width - implicitWidth) / 2)
                                        y: Math.round((parent.height - implicitHeight) / 2)
                                        spacing: Tokens.space2

                                        SvgIcon {
                                            anchors.verticalCenter: undefined
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            iconName: (manager.fileSearchPending || fileSearchProcess.running) && fileEmptyState.trimmedQuery.length >= 2 ? "search" : fileEmptyState.trimmedQuery.length < 2 ? "folder-open" : "search-x"
                                            iconSize: Tokens.iconLarge
                                            iconColor: manager.mutedTextColor
                                            opacity: 0.58
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: fileEmptyState.trimmedQuery.length < 2 ? "Search files" : manager.fileSearchPending || fileSearchProcess.running ? "Searching files…" : "No files found"
                                            color: manager.textColor
                                            font.family: manager.textFamily
                                            font.weight: Tokens.weightEmphasis
                                            font.pixelSize: Tokens.textBody
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: fileEmptyState.trimmedQuery.length < 2 ? "Type at least 2 characters" : manager.fileSearchPending || fileSearchProcess.running ? "Looking in your home folder" : "Try a different search"
                                            color: manager.mutedTextColor
                                            opacity: 0.72
                                            font.family: manager.textFamily
                                            font.pixelSize: Tokens.textCaption
                                        }
                                    }
                                }

                                Repeater {
                                    model: manager.fileResults

                                    Rectangle {
                                        id: fileRow

                                        required property string modelData
                                        required property int index
                                        readonly property bool selected: index === manager.selectedFileIndex

                                        width: parent.width
                                        // Shared list-row height across the shell (Tokens has no 44).
                                        height: 44
                                        radius: Tokens.radiusRow
                                        color: selected ? manager.activeFillColor : fileMouse.containsMouse ? manager.mutedCardColor : "transparent"
                                        border.color: selected ? manager.borderColor : "transparent"
                                        border.width: selected ? Tokens.borderThin : 0

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: Tokens.space3
                                            anchors.rightMargin: Tokens.space3
                                            spacing: Tokens.space3

                                            Rectangle {
                                                width: Tokens.tileSmall
                                                height: Tokens.tileSmall
                                                radius: Tokens.radiusTile
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: manager.mutedCardColor

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: manager.fileName(fileRow.modelData).indexOf(".") === -1 ? "F" : manager.fileName(fileRow.modelData).split(".").pop().charAt(0).toUpperCase()
                                                    color: manager.textColor
                                                    font.family: manager.titleFamily
                                                    font.weight: Tokens.weightTitle
                                                    font.pixelSize: Tokens.textBody
                                                }
                                            }

                                            Column {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - (Tokens.tileSmall + Tokens.space3)
                                                spacing: Tokens.space0

                                                Text {
                                                    width: parent.width
                                                    textFormat: Text.StyledText
                                                    text: manager.highlightedLabel(manager.fileName(fileRow.modelData), manager.appQuery, manager.accentColor)
                                                    color: manager.textColor
                                                    font.family: manager.textFamily
                                                    font.weight: Tokens.weightEmphasis
                                                    font.pixelSize: Tokens.textBody
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    width: parent.width
                                                    text: manager.parentPath(fileRow.modelData)
                                                    color: manager.mutedTextColor
                                                    font.family: manager.textFamily
                                                    font.weight: Tokens.weightBody
                                                    font.pixelSize: Tokens.textCaption
                                                    elide: Text.ElideMiddle
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: fileMouse

                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: manager.selectedFileIndex = fileRow.index
                                            onClicked: manager.openFile(fileRow.modelData)
                                        }

                                        Behavior on color {
                                            ColorAnimation {
                                                duration: Tokens.durFast
                                                easing.type: Tokens.easeStandard
                                            }
                                        }
                                    }
                                }
                            }

                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AsNeeded
                                width: Tokens.space1

                                contentItem: Rectangle {
                                    implicitWidth: Tokens.space0
                                    radius: 1
                                    color: manager.softBorderColor
                                }

                                background: Item {
                                }
                            }
                        }

                    }

                }

                Rectangle {
                    visible: false
                    width: 0
                    height: parent.height
                    radius: manager.panelRadius
                    color: manager.cardColor
                    border.color: manager.softBorderColor
                    border.width: Tokens.borderThin

                    Column {
                        anchors.fill: parent
                        anchors.margins: Tokens.padPanel
                        spacing: Tokens.space3

                        Text {
                            text: "Active Windows"
                            color: manager.textColor
                            font.family: manager.titleFamily
                            font.weight: Tokens.weightTitle
                            font.pixelSize: Tokens.textBodyLarge
                        }

                        Repeater {
                            model: manager.clientsForWorkspace(manager.currentWorkspaceId).slice(0, 6)

                            Rectangle {
                                required property var modelData

                                width: parent.width
                                // Shared list-row height across the shell (Tokens has no 44).
                                height: 44
                                radius: Tokens.radiusRow
                                color: manager.mutedCardColor

                                Column {
                                    spacing: Tokens.space0

                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        verticalCenter: parent.verticalCenter
                                        leftMargin: Tokens.space3
                                        rightMargin: Tokens.space3
                                    }

                                    Text {
                                        width: parent.width
                                        text: modelData.title || modelData.class
                                        color: manager.textColor
                                        font.family: manager.textFamily
                                        font.weight: Tokens.weightEmphasis
                                        font.pixelSize: Tokens.textBody
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        text: modelData.class
                                        color: manager.mutedTextColor
                                        font.family: manager.textFamily
                                        font.weight: Tokens.weightBody
                                        font.pixelSize: Tokens.textCaption
                                        elide: Text.ElideRight
                                    }

                                }

                            }

                        }

                        Item {
                            width: 1
                            height: 1
                        }

                        Text {
                            width: parent.width
                            text: "Super+X"
                            color: manager.mutedTextColor
                            font.family: manager.monoFamily
                            font.pixelSize: Tokens.textCaption
                            horizontalAlignment: Text.AlignRight
                        }

                    }

                }

            }

        }

    }

}

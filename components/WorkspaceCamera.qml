import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io

PanelWindow {
    id: camera

    required property var controller
    property bool open: false
    property bool windowDragEnabled: true
    property string wallpaperPath: ""
    property color backgroundColor: "#101713"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color accentColor: "#8FEA63"
    property color accentAltColor: "#78E6B0"
    property string monoFamily: "SF Mono"
    property string textFamily: ""
    property real overviewScale: 0.36
    property real cameraScale: 1
    // Hyprland's decoration:rounding in world px. Overlays drawn on a window
    // must scale it with the plate or their corners stop matching the window's.
    property real windowRounding: 5
    property real cameraX: 0
    // The surface starts below the bar's exclusive zone, so the world is
    // shifted up by that inset once; plates and clients use monitor-relative
    // coordinates, which makes the current plate line up with the real
    // desktop at scale 1.
    property real cameraY: -topInset
    property real bounceX: 0
    property int candidateWorkspaceId: 1
    property int originalWorkspaceId: 1
    property string selectedAddress: ""
    property bool followMovedWindow: false
    property string carryAddress: ""
    property int carrySourceWorkspaceId: -1
    property int carryTargetWorkspaceId: -1
    property int carryStartCandidateId: 1
    property string carryStartSelectedAddress: ""
    property bool keyboardCarry: false
    property real carryPointerX: 0
    property real carryPointerY: 0
    property real carryLocalX: 0
    property real carryLocalY: 0
    property var carryPlan: null
    property bool stickyCarry: false
    property var carrySourceRect: null
    property var markedAddresses: []
    property var carryAddresses: []
    property var carrySourceRects: []
    readonly property int carryCount: carryAddresses.length
    property string carryTitle: ""
    property string carryIconSource: ""
    property real carryGrabFx: 0.5
    property real carryGrabFy: 0.5
    property real carryHeldFactor: 1
    property real carryTilt: 0
    property real carryLastMoveMs: 0
    property bool carryMorphReady: false
    readonly property real carryRestFactor: 0.62
    readonly property real carryTiltMax: Tokens.motionLevel === "calm" ? 3 : 5
    readonly property bool carryStay: carryAddress.length > 0 && carryPlan !== null && carryPlan.kind === "stay"
    property string carryPlanKey: ""
    property int edgeDwellDirection: 0
    property real edgeDwellProgress: 0
    readonly property int edgeDwellDuration: 350 // Keep this dwell stable across motion preference changes.
    // Share of the surface width, on each side, where a carried window pans the camera.
    readonly property real edgeDwellZoneRatio: 0.15
    readonly property real edgeDwellZone: Math.max(Tokens.space6, width * edgeDwellZoneRatio)
    readonly property int panDuration: carryAddress.length > 0 && !keyboardCarry && edgeDwellDirection !== 0 ? edgeDwellDuration : Tokens.durSlow
    property bool closing: false
    property var pendingFocusToplevel: null
    property bool pluginAvailable: false
    property bool pluginModeSession: false
    property bool pluginEventReceived: false
    property bool pluginBackdropSupported: false
    property bool pluginDetectionPending: false
    property string pluginMonitorName: ""
    property bool suppressCandidatePan: false
    property var pluginCommandQueue: []
    property real animFromScale: 1
    property real animFromX: 0
    property real animFromY: 0
    property real animToScale: 1
    property real animToX: 0
    property real animToY: 0
    property real animStartMs: 0
    property int animDurationMs: 0
    property bool animRunning: false
    property string pluginState: "closed"
    // Strip contract: 10 plates W x H, x=(i-1)*(W+66), y=0; s0=0.36.
    // Strip=(10*W+9*66)*s0 x (H*s0+48); footer=space3+controlLarge.
    // The compositor draws it at (tx,ty), size=stripSize*s/s0; no topInset.
    property real workspaceGap: 66
    readonly property real stripScale: 0.36
    readonly property real stripFooter: Tokens.space3 + Tokens.controlLarge
    readonly property real stripWidth: (workspaceCount * screenWidth + (workspaceCount - 1) * workspaceGap) * stripScale
    readonly property real stripHeight: screenHeight * stripScale + stripFooter
    readonly property int workspaceCount: 10
    readonly property real screenWidth: controller.screenWidth()
    readonly property real screenHeight: controller.screenHeight()
    readonly property real screenOffsetX: controller.screen ? controller.screen.x : 0
    readonly property real screenOffsetY: controller.screen ? controller.screen.y : 0
    readonly property real viewportHeight: Math.max(1, height)
    readonly property real topInset: Math.max(0, screenHeight - height)
    // Prediction is only for pointer hit-testing and carry ghost placement.
    // Plate-attached graphics use the compositor camera directly.
    property real leadFrames: 2
    readonly property real leadMs: leadFrames * 1000 / (controller.screen && controller.screen.refreshRate > 0 ? controller.screen.refreshRate : 60)

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: Tokens.barHeight
    focusable: open
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-workspace-camera"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    // Fallback mode must stay opaque: the theme colours are translucent glass
    // tints, and the exit-zoom exception in CLAUDE.md relies on an opaque
    // camera. In plugin mode qscamera paints the plates and attached strip;
    // this surface carries input, the Follow chip and the carry ghost.
    readonly property color opaqueBackground: Qt.rgba(backgroundColor.r, backgroundColor.g, backgroundColor.b, 1)
    color: pluginModeSession ? "transparent" : opaqueBackground
    visible: open

    function plateX(workspaceId) {
        return (workspaceId - 1) * (screenWidth + workspaceGap);
    }

    function worldToSurface(workspaceId, x, y, w, h) {
        return {
            x: cameraX + bounceX + (plateX(workspaceId) + x) * cameraScale,
            y: cameraY + y * cameraScale,
            width: w * cameraScale,
            height: h * cameraScale
        };
    }

    function stopPluginAnimation() {
        animRunning = false;
    }

    function workspaceClients(workspaceId) {
        return controller.clientsForWorkspace(workspaceId);
    }

    function toplevelForClient(client) {
        if (!client || !client.address)
            return null;
        const address = String(client.address);
        const toplevels = controller.allToplevels || [];
        for (let i = 0; i < toplevels.length; i++) {
            if (controller.toplevelAddress(toplevels[i]) === address)
                return toplevels[i];
        }
        return null;
    }

    function setCandidate(workspaceId) {
        candidateWorkspaceId = Math.max(1, Math.min(workspaceCount, workspaceId));
        if (keyboardCarry) {
            carryTargetWorkspaceId = candidateWorkspaceId;
            carryLocalX = screenWidth * 0.7;
            carryLocalY = screenHeight * 0.6;
            updateCarryPlan();
            return;
        }
        const clients = workspaceClients(candidateWorkspaceId);
        let found = false;
        for (let i = 0; i < clients.length; i++) {
            if (clients[i].address === selectedAddress) {
                found = true;
                break;
            }
        }
        selectedAddress = found ? selectedAddress : clients.length > 0 ? clients[0].address : "";
    }

    // Target of the SUPER+digit bind while this layer is mapped (keybindings.lua).
    // A press that lands during the closing zoom must still switch workspaces.
    function selectWorkspace(workspaceId) {
        if (open && !closing)
            setCandidate(workspaceId);
        else
            controller.switchWorkspace(workspaceId);
    }

    function focusNextWindow(direction) {
        const clients = workspaceClients(candidateWorkspaceId);
        if (clients.length === 0) {
            selectedAddress = "";
            return;
        }
        let index = clients.findIndex(client => client.address === selectedAddress);
        if (index < 0)
            index = direction > 0 ? -1 : 0;
        index = (index + direction + clients.length) % clients.length;
        selectedAddress = clients[index].address;
    }

    function isMarked(address) {
        return markedAddresses.indexOf(address) >= 0;
    }

    function toggleMark(address) {
        if (!address || carryAddress.length > 0)
            return;
        const next = markedAddresses.slice();
        const index = next.indexOf(address);
        if (index >= 0)
            next.splice(index, 1);
        else
            next.push(address);
        markedAddresses = next;
    }

    function toggleMarkWorkspace(workspaceId) {
        if (carryAddress.length > 0)
            return;
        const addresses = workspaceClients(workspaceId).map(client => client.address).filter(address => !!address);
        if (addresses.length === 0)
            return;
        const allMarked = addresses.every(address => isMarked(address));
        const next = markedAddresses.slice();
        if (allMarked) {
            markedAddresses = next.filter(address => addresses.indexOf(address) < 0);
            return;
        }
        for (let i = 0; i < addresses.length; i++) {
            if (next.indexOf(addresses[i]) < 0)
                next.push(addresses[i]);
        }
        markedAddresses = next;
    }

    function clearMarks() {
        if (markedAddresses.length > 0)
            markedAddresses = [];
    }

    function sourceRectForClient(client, workspaceId) {
        const rect = client && client.fullscreen
            ? { x: 0, y: 0, w: screenWidth, h: screenHeight }
            : client && client.at && client.size
                ? { x: client.at[0] - screenOffsetX, y: client.at[1] - screenOffsetY, w: client.size[0], h: client.size[1] }
                : { x: screenWidth * 0.25, y: screenHeight * 0.25, w: screenWidth * 0.5, h: screenHeight * 0.5 };
        rect.workspaceId = client && client.workspace ? client.workspace.id : workspaceId;
        return rect;
    }

    function beginOverview() {
        if (open)
            return;
        clearMarks();
        overviewAnimation.stop();
        landingAnimation.stop();
        panAnimation.stop();
        closing = false;
        pluginModeSession = pluginAvailable;
        pluginState = "opening";
        pluginEventReceived = false;
        pluginBackdropSupported = false;
        pluginMonitorName = controller.screen ? String(controller.screen.name || "") : "";
        if (pluginMonitorName.length === 0 && Hyprland.focusedMonitor)
            pluginMonitorName = String(Hyprland.focusedMonitor.name || "");
        originalWorkspaceId = controller.currentWorkspaceId;
        candidateWorkspaceId = originalWorkspaceId;
        const clients = workspaceClients(candidateWorkspaceId);
        selectedAddress = clients.length > 0 ? clients[0].address : "";
        cameraScale = 1;
        cameraX = -plateX(originalWorkspaceId);
        cameraY = -topInset;
        overviewTargetX = width / 2 - (plateX(candidateWorkspaceId) + screenWidth / 2) * overviewScale;
        overviewTargetY = screenHeight * (1 - overviewScale) / 2 - topInset;
        open = true;
        controller.refreshWorkspaceData();
        refreshPluginAvailability();
        if (!roundingProcess.running)
            roundingProcess.exec(["hyprctl", "getoption", "decoration:rounding", "-j"]);
        if (pluginModeSession) {
            pluginOpenTimeout.restart();
            sendPluginCommand("open", originalWorkspaceId, Tokens.durModalEnter);
        }
        Qt.callLater(function() {
            if (camera.open) {
                keyHandler.forceActiveFocus();
                if (!pluginModeSession)
                    overviewAnimation.restart();
            }
        });
    }

    function toggle() {
        if (open) {
            if (closing)
                return;
            cameraHint.pressLabel("Super+R");
            clearCarry();
            land(candidateWorkspaceId, "");
        } else {
            beginOverview();
        }
    }

    // A held arrow key repeats every ~40ms and a touchpad scroll streams events, but every step
    // restarts the pan's ease-in-out from rest, so stepping faster than a pan stutters the camera.
    // Repeated input therefore steps at most once per pan, and a held key stops at the end
    // instead of bouncing off it on every repeat.
    property real lastPacedStepMs: 0
    property real scrollAccum: 0

    function pacedStep(direction, allowBounce) {
        const next = candidateWorkspaceId + direction;
        if ((next < 1 || next > workspaceCount) && !allowBounce)
            return true;
        const now = Date.now();
        if (now - lastPacedStepMs < panDuration * 0.85)
            return false;
        lastPacedStepMs = now;
        moveCandidate(direction);
        return true;
    }

    function keyStep(direction, autoRepeat) {
        if (autoRepeat) {
            pacedStep(direction, false);
            return;
        }
        lastPacedStepMs = Date.now();
        moveCandidate(direction);
    }

    // One wheel notch (120) is one step; a touchpad adds up its small deltas to the same distance.
    function scrollBy(delta) {
        if (Math.abs(delta) < 1)
            return;
        if (scrollAccum !== 0 && (scrollAccum < 0) !== (delta < 0))
            scrollAccum = 0;
        scrollAccum += delta;
        scrollIdle.restart();
        if (Math.abs(scrollAccum) >= 120 && pacedStep(scrollAccum < 0 ? 1 : -1, true))
            scrollAccum = 0;
    }

    function moveCandidate(direction) {
        const next = candidateWorkspaceId + direction;
        if (next < 1 || next > workspaceCount) {
            edgeBounce(direction);
            return;
        }
        setCandidate(next);
    }

    function surfacePointToPlate(x, y, includeFooter) {
        const worldX = (x - cameraX - bounceX) / cameraScale;
        const worldY = (y - cameraY) / cameraScale;
        const id = Math.floor(worldX / (screenWidth + workspaceGap)) + 1;
        const localX = worldX - plateX(id);
        const hitHeight = screenHeight + (includeFooter && pluginModeSession ? stripFooter / stripScale : 0);
        if (id < 1 || id > workspaceCount || localX < 0 || localX > screenWidth || worldY < 0 || worldY > hitHeight)
            return null;
        return { workspaceId: id, x: localX, y: worldY, footer: worldY > screenHeight };
    }

    function planKey(plan) {
        if (!plan)
            return "";
        let key = plan.kind + ":" + [plan.rect.x, plan.rect.y, plan.rect.w, plan.rect.h].join(",") + ":moving:" + (plan.moving ? plan.moving.length : 0);
        if (plan.targetClient)
            key += ":target:" + plan.targetClient.address;
        for (let i = 0; i < plan.reflow.length; i++)
            key += ":" + plan.reflow[i].address + ":" + [plan.reflow[i].rect.x, plan.reflow[i].rect.y, plan.reflow[i].rect.w, plan.reflow[i].rect.h].join(",");
        return key;
    }

    function updateCarryPlan() {
        if (carryAddress.length === 0 || carryTargetWorkspaceId < 1) {
            carryPlan = null;
            carryPlanKey = "";
            return;
        }
        const globalX = carryLocalX + screenOffsetX;
        const globalY = carryLocalY + screenOffsetY;
        const next = carryCount > 1
            ? controller.planGroupDrop(carryAddresses, carryTargetWorkspaceId)
            : controller.planDrop(carryAddress, carrySourceWorkspaceId, carryTargetWorkspaceId, globalX, globalY, carryGrabFx, carryGrabFy);
        if (!next) {
            carryPlan = null;
            carryPlanKey = "";
            return;
        }
        const nextKey = planKey(next);
        if (nextKey !== carryPlanKey) {
            carryPlan = next;
            carryPlanKey = nextKey;
        }
    }

    function beginCarry(address, workspaceId, sceneX, sceneY, keyboard, grabFx, grabFy, sticky) {
        if (!open || closing || address.length === 0)
            return;
        carryStartCandidateId = candidateWorkspaceId;
        carryStartSelectedAddress = selectedAddress;
        carryAddress = address;
        carrySourceWorkspaceId = workspaceId;
        carryTargetWorkspaceId = keyboard ? candidateWorkspaceId : workspaceId;
        keyboardCarry = keyboard;
        selectedAddress = address;
        carryPointerX = sceneX;
        carryPointerY = sceneY;
        carryLocalX = screenWidth * 0.7;
        carryLocalY = screenHeight * 0.6;
        const clients = workspaceClients(workspaceId);
        const client = clients.find(item => item.address === address);
        carrySourceRect = sourceRectForClient(client, workspaceId);
        const group = isMarked(address)
            ? [address].concat(markedAddresses.filter(item => item !== address && controller.clientForAddress(item) && controller.clientForAddress(item).workspace && controller.clientForAddress(item).workspace.id >= 1 && controller.clientForAddress(item).workspace.id <= workspaceCount))
            : [address];
        carryAddresses = group;
        carrySourceRects = group.map(item => {
            const member = controller.clientForAddress(item);
            return sourceRectForClient(member, member && member.workspace ? member.workspace.id : workspaceId);
        });
        carryTitle = group.length > 1 ? group.length + " windows" : client ? (client.title || client.class || "Window") : "Window";
        carryIconSource = client ? controller.clientIconSource(client) : "";
        carryGrabFx = keyboard ? 0.5 : Number.isFinite(grabFx) ? Math.max(0, Math.min(1, grabFx)) : 0.5;
        carryGrabFy = keyboard ? 0.5 : Number.isFinite(grabFy) ? Math.max(0, Math.min(1, grabFy)) : 0.5;
        stickyCarry = !keyboard && sticky === true;
        carryTilt = 0;
        carryLastMoveMs = Date.now();
        carryMorphReady = false;
        if (!keyboard) {
            const point = surfacePointToPlate(sceneX, sceneY);
            if (point) {
                carryTargetWorkspaceId = point.workspaceId;
                carryLocalX = point.x;
                carryLocalY = point.y;
            }
        }
        updateCarryPlan();
        carryLiftAnimation.restart();
        SoundService.play("carry-pick");
        Qt.callLater(function() { camera.carryMorphReady = camera.carryAddress.length > 0; });
    }

    function clearCarry() {
        carryAddress = "";
        carrySourceWorkspaceId = -1;
        carryTargetWorkspaceId = -1;
        keyboardCarry = false;
        carryPlan = null;
        carryPlanKey = "";
        stickyCarry = false;
        carrySourceRect = null;
        carryAddresses = [];
        carrySourceRects = [];
        carryTitle = "";
        carryIconSource = "";
        carryMorphReady = false;
        carryTilt = 0;
        carryLiftAnimation.stop();
        carryTiltRelax.stop();
        stopEdgeDwell();
    }

    function cancelCarry() {
        if (carryAddress.length === 0)
            return;
        clearCarry();
    }

    function finishPointerCarry(address, workspaceId, sceneX, sceneY) {
        if (carryAddress.length === 0 || keyboardCarry)
            return;
        carryPointerX = sceneX;
        carryPointerY = sceneY;
        const point = surfacePointToPlate(sceneX, sceneY);
        if (!point) {
            cancelCarry();
            return;
        }
        carryTargetWorkspaceId = point.workspaceId;
        carryLocalX = point.x;
        carryLocalY = point.y;
        updateCarryPlan();
        commitCarry();
    }

    function commitCarry() {
        if (carryAddress.length === 0 || !carryPlan)
            return;
        if (carryPlan.kind === "stay") {
            clearCarry();
            return;
        }
        const address = carryAddress;
        const addresses = carryAddresses.slice();
        const groupCarry = carryCount > 1;
        const sourceId = carrySourceWorkspaceId;
        const targetId = carryTargetWorkspaceId;
        const plan = carryPlan;
        const sourceClients = workspaceClients(sourceId);
        const carriedClient = sourceClients.find(client => client.address === address);
        const movedToplevel = carriedClient ? toplevelForClient(carriedClient) : null;
        if (groupCarry) {
            controller.executeGroupDrop(addresses, targetId);
            clearMarks();
        } else {
            controller.executeDrop(address, sourceId, targetId, plan);
        }
        SoundService.play("carry-drop");
        clearCarry();
        if (followMovedWindow) {
            candidateWorkspaceId = targetId;
            selectedAddress = address;
        } else {
            const returnWorkspaceId = Math.max(1, Math.min(workspaceCount, carryStartCandidateId));
            const returnClients = workspaceClients(returnWorkspaceId);
            const movedAddresses = addresses;
            const startAddressStillPresent = movedAddresses.indexOf(carryStartSelectedAddress) < 0
                && returnClients.some(client => client.address === carryStartSelectedAddress);
            const firstUnmovedClient = returnClients.find(client => movedAddresses.indexOf(client.address) < 0);
            candidateWorkspaceId = returnWorkspaceId;
            selectedAddress = startAddressStillPresent ? carryStartSelectedAddress : firstUnmovedClient ? firstUnmovedClient.address : "";
        }
        controller.refreshWorkspaceData();
        if (followMovedWindow)
            land(targetId, address, movedToplevel);
    }

    function retargetPointerCarry() {
        if (carryAddress.length === 0 || keyboardCarry)
            return;
        const point = surfacePointToPlate(carryPointerX, carryPointerY);
        if (!point) {
            carryPlan = null;
            carryPlanKey = "";
            return;
        }
        if (carryTargetWorkspaceId !== point.workspaceId) {
            carryTargetWorkspaceId = point.workspaceId;
            carryPlanKey = "";
        }
        carryLocalX = point.x;
        carryLocalY = point.y;
        updateCarryPlan();
    }

    function updatePointerCarry(sceneX, sceneY) {
        if (carryAddress.length === 0 || keyboardCarry)
            return;
        const now = Date.now();
        const elapsed = Math.max(1, now - carryLastMoveMs);
        const lean = carryGrabFy <= 0.5 ? 1 : -1;
        carryTilt = Math.max(-carryTiltMax, Math.min(carryTiltMax, (sceneX - carryPointerX) / elapsed * 16 * 0.35 * lean));
        carryLastMoveMs = now;
        carryTiltRelax.restart();
        carryPointerX = sceneX;
        carryPointerY = sceneY;
        retargetPointerCarry();
        updateEdgeDwell(sceneX);
    }

    function updateEdgeDwell(surfaceX) {
        const direction = surfaceX <= edgeDwellZone ? -1 : surfaceX >= width - edgeDwellZone ? 1 : 0;
        if (direction === edgeDwellDirection)
            return;
        stopEdgeDwell();
        if (direction !== 0 && carryAddress.length > 0 && !keyboardCarry) {
            edgeDwellDirection = direction;
            edgeDwellProgress = 0;
            edgeDwellTimer.start();
            edgeDwellProgressAnimation.restart();
        }
    }

    function stopEdgeDwell() {
        edgeDwellTimer.stop();
        edgeDwellProgressAnimation.stop();
        edgeDwellDirection = 0;
        edgeDwellProgress = 0;
    }

    function triggerEdgeDwell() {
        if (carryAddress.length === 0 || keyboardCarry || edgeDwellDirection === 0)
            return;
        // Step from the centred plate: the plate under an edge-held pointer
        // is already its neighbour, so stepping from it skips a workspace.
        const next = candidateWorkspaceId + edgeDwellDirection;
        if (next < 1 || next > workspaceCount) {
            edgeBounce(edgeDwellDirection);
            stopEdgeDwell();
            return;
        }
        candidateWorkspaceId = next;
        edgeDwellTimer.restart();
        edgeDwellProgressAnimation.restart();
    }

    function edgeBounce(direction) {
        if (pluginModeSession)
            return;
        boundaryBounce.stop();
        bounceX = 0;
        bounceSign = direction < 0 ? -1 : 1;
        boundaryBounce.start();
    }

    property int bounceSign: 1

    function land(workspaceId, address, preferredToplevel) {
        if (!open || closing)
            return;
        suppressCandidatePan = pluginModeSession;
        candidateWorkspaceId = workspaceId;
        suppressCandidatePan = false;
        selectedAddress = address || "";
        pendingFocusToplevel = null;
        // Dispatch at the start of the zoom so Hyprland changes behind the opaque camera.
        controller.switchWorkspace(candidateWorkspaceId);
        if (selectedAddress.length > 0 && preferredToplevel)
            pendingFocusToplevel = preferredToplevel;
        if (selectedAddress.length > 0 && !pendingFocusToplevel) {
            const clientList = workspaceClients(candidateWorkspaceId);
            for (let i = 0; i < clientList.length; i++) {
                if (clientList[i].address === selectedAddress) {
                    pendingFocusToplevel = toplevelForClient(clientList[i]);
                    break;
                }
            }
        }
        if (pendingFocusToplevel)
            focusAfterWorkspaceSwitch.restart();
        animateCloseTo(candidateWorkspaceId);
    }

    function closeToOriginal() {
        if (!open || closing)
            return;
        clearCarry();
        animateCloseTo(originalWorkspaceId);
    }

    function animateCloseTo(workspaceId) {
        clearMarks();
        overviewAnimation.stop();
        panAnimation.stop();
        landingWorkspaceId = workspaceId;
        landingTargetX = -plateX(landingWorkspaceId);
        closing = true;
        if (pluginModeSession)
            pluginState = "landing";
        if (pluginModeSession) {
            pluginCloseTimeout.restart();
            sendPluginCommand("land", landingWorkspaceId, Tokens.durModalEnter);
            return;
        }
        landingAnimation.restart();
    }

    function refreshPluginAvailability() {
        if (pluginDetectProcess.running) {
            pluginDetectionPending = true;
            return;
        }
        pluginDetectProcess.exec(["hyprctl", "plugin", "list", "-j"]);
    }

    function sendPluginCommand(name, workspaceId, duration) {
        const expression = name === "close"
            ? "hl.plugin.qscamera.close()"
            : "hl.plugin.qscamera." + name + "(" + workspaceId + ", " + duration + ")";
        if (name === "pan" || name === "land" || name === "close")
            pluginCommandQueue = pluginCommandQueue.filter(command => command.name !== "pan");
        pluginCommandQueue = pluginCommandQueue.concat([{ expression: expression, name: name, workspaceId: workspaceId, duration: duration }]);
        runNextPluginCommand();
    }

    function runNextPluginCommand() {
        if (pluginCommandProcess.running || pluginCommandQueue.length === 0)
            return;
        const command = pluginCommandQueue[0];
        pluginCommandQueue = pluginCommandQueue.slice(1);
        pluginCommandProcess.exec(["hyprctl", "eval", command.expression]);
    }

    function handlePluginEvent(event) {
        if (!event || event.name !== "qscamera" || !pluginModeSession || !open)
            return;
        const fields = String(event.data || "").split(",");
        if (fields.length < 5)
            return;
        const eventMonitor = fields[4];
        if (pluginMonitorName.length > 0 && eventMonitor !== pluginMonitorName)
            return;
        pluginBackdropSupported = fields[0] !== "closed" && fields.slice(13).includes("backdrop");
        pluginEventReceived = true;
        pluginOpenTimeout.stop();
        const scale = Number(fields[1]);
        const tx = Number(fields[2]);
        const ty = Number(fields[3]);
        if (Number.isFinite(scale) && Number.isFinite(tx) && Number.isFinite(ty)) {
            const state = fields[0];
            const previousState = pluginState;
            if (!(closing && state !== "closed"))
                pluginState = state;
            if (state === "landing")
                closing = true;
            if (["opening", "panning", "landing"].includes(state)) {
                if (fields.length >= 13) {
                    const segment = fields.slice(5, 13).map(Number);
                    if (segment.every(Number.isFinite)) {
                        const fromScale = segment[0];
                        const fromX = segment[1];
                        const fromY = segment[2] - topInset;
                        const toScale = segment[3];
                        const toX = segment[4];
                        const toY = segment[5] - topInset;
                        const duration = segment[6];
                        const elapsed = segment[7];
                        const epsilon = 0.01;
                        const sameSegment = Math.abs(animFromScale - fromScale) < epsilon
                            && Math.abs(animFromX - fromX) < epsilon
                            && Math.abs(animFromY - fromY) < epsilon
                            && Math.abs(animToScale - toScale) < epsilon
                            && Math.abs(animToX - toX) < epsilon
                            && Math.abs(animToY - toY) < epsilon
                            && animDurationMs === duration;
                        if (!sameSegment) {
                            animFromScale = fromScale;
                            animFromX = fromX;
                            animFromY = fromY;
                            animToScale = toScale;
                            animToX = toX;
                            animToY = toY;
                            animDurationMs = duration;
                            animStartMs = Date.now() - elapsed;
                            animRunning = duration > 0;
                            if (!animRunning) {
                                cameraScale = toScale;
                                cameraX = toX;
                                cameraY = toY;
                            }
                        }
                    }
                } else {
                    // Older plugins lack segment timing. Seed on state/target changes only.
                    const workspaceId = state === "opening" ? originalWorkspaceId
                        : state === "landing" ? landingWorkspaceId : candidateWorkspaceId;
                    const target = state === "landing"
                        ? { scale: 1, x: -(workspaceId - 1) * (screenWidth + workspaceGap), y: -topInset }
                        : { scale: overviewScale,
                            x: screenWidth / 2 - ((workspaceId - 1) * (screenWidth + workspaceGap) + screenWidth / 2) * overviewScale,
                            y: screenHeight * (1 - overviewScale) / 2 - topInset };
                    const duration = state === "panning" ? Tokens.durSlow : Tokens.durModalEnter;
                    const targetChanged = Math.abs(animToScale - target.scale) >= 0.01
                        || Math.abs(animToX - target.x) >= 0.01 || Math.abs(animToY - target.y) >= 0.01
                        || animDurationMs !== duration;
                    if (!animRunning || previousState !== state || targetChanged) {
                        animFromScale = scale;
                        animFromX = tx;
                        animFromY = ty - topInset;
                        animToScale = target.scale;
                        animToX = target.x;
                        animToY = target.y;
                        animDurationMs = duration;
                        animStartMs = Date.now();
                        animRunning = duration > 0;
                    }
                }
            } else if (state === "overview" || state === "closed") {
                stopPluginAnimation();
                cameraScale = scale;
                cameraX = tx;
                cameraY = ty - topInset;
            } else if (!animRunning) {
                cameraScale = scale;
                cameraX = tx;
                cameraY = ty - topInset;
            }
            bounceX = 0;
        }
        if (fields[0] === "closed") {
            stopPluginAnimation();
            pluginCloseTimeout.stop();
            clearCarry();
            pendingFocusToplevel = null;
            open = false;
            closing = false;
            pluginModeSession = false;
        }
    }

    function fallBackToQmlCamera() {
        if (!open || !pluginModeSession || pluginEventReceived)
            return;
        pluginModeSession = false;
        pluginAvailable = false;
        closing = false;
        sendPluginCommand("close", 0, 0);
        cameraScale = 1;
        cameraX = -plateX(originalWorkspaceId);
        cameraY = -topInset;
        overviewAnimation.restart();
    }

    property int landingWorkspaceId: 1

    onOpenChanged: {
        if (open)
            keyHandler.forceActiveFocus();
    }

    Component.onCompleted: refreshPluginAvailability()

    Connections {
        target: Hyprland
        function onRawEvent(event) { camera.handlePluginEvent(event); }
    }

    HyprlandFocusGrab {
        active: camera.open
        windows: [camera]
        onCleared: {
            camera.clearCarry();
            camera.closeToOriginal();
        }
    }

    Item {
        id: keyHandler
        anchors.fill: parent
        focus: camera.open
        Keys.onReleased: event => {
            if (!event.isAutoRepeat) {
                const releasedKey = event.key;
                Qt.callLater(function() { cameraHint.releaseKey(releasedKey); });
            }
        }
        Keys.onPressed: event => {
            // After the handler: marking rebuilds the hint's rows, which would
            // destroy the key that is mid-animation.
            const pressedKey = event.key;
            Qt.callLater(function() { cameraHint.pressKey(pressedKey); });
            if (event.key === Qt.Key_Escape) {
                event.accepted = true;
                if (camera.carryAddress.length > 0)
                    camera.cancelCarry();
                else if (camera.markedAddresses.length > 0)
                    camera.clearMarks();
                else
                    camera.closeToOriginal();
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
                event.accepted = true;
                camera.keyStep(-1, event.isAutoRepeat);
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
                event.accepted = true;
                camera.keyStep(1, event.isAutoRepeat);
            } else if (event.key === Qt.Key_Tab) {
                event.accepted = true;
                if (camera.carryAddress.length === 0)
                    camera.focusNextWindow(event.modifiers & Qt.ShiftModifier ? -1 : 1);
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true;
                if (camera.keyboardCarry)
                    camera.commitCarry();
                else if (camera.carryAddress.length === 0)
                    camera.land(camera.candidateWorkspaceId, camera.selectedAddress);
            } else if (camera.carryAddress.length === 0 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) && event.key === Qt.Key_M) {
                event.accepted = true;
                camera.toggleMark(camera.selectedAddress);
            } else if (camera.carryAddress.length === 0 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) && event.key === Qt.Key_A) {
                event.accepted = true;
                camera.toggleMarkWorkspace(camera.candidateWorkspaceId);
            } else if (!(event.modifiers & Qt.AltModifier) && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                event.accepted = true;
                camera.setCandidate(event.key - Qt.Key_0);
            } else if (!(event.modifiers & Qt.AltModifier) && event.key === Qt.Key_0) {
                event.accepted = true;
                camera.setCandidate(10);
            } else if (camera.windowDragEnabled && event.key === Qt.Key_Space) {
                event.accepted = true;
                if (camera.carryAddress.length > 0)
                    camera.cancelCarry();
                else {
                    let address = camera.selectedAddress;
                    let workspaceId = camera.candidateWorkspaceId;
                    if (camera.markedAddresses.length > 0) {
                        const markedAddress = camera.isMarked(address) ? address : camera.markedAddresses[0];
                        const markedClient = controller.clientForAddress(markedAddress);
                        if (markedClient && markedClient.workspace) {
                            address = markedAddress;
                            workspaceId = markedClient.workspace.id;
                        } else {
                            camera.clearMarks();
                        }
                    }
                    if (address.length > 0)
                        camera.beginCarry(address, workspaceId, camera.width / 2, camera.height / 2, true, 0.5, 0.5, false);
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: camera.opaqueBackground
        visible: !camera.pluginModeSession
    }

    WorkspaceBackdropContent {
        anchors.fill: parent
        wallpaperPath: camera.wallpaperPath
        backgroundColor: camera.backgroundColor
        visible: !camera.pluginModeSession
    }

    MouseArea {
        anchors.fill: parent
        enabled: camera.pluginModeSession && !camera.closing
        onClicked: mouse => {
            const point = camera.surfacePointToPlate(mouse.x, mouse.y, true);
            if (point && point.footer)
                mouse.modifiers & Qt.ControlModifier ? camera.toggleMarkWorkspace(point.workspaceId) : camera.land(point.workspaceId, "");
        }
    }

    Item {
        id: world
        x: camera.cameraX + camera.bounceX
        y: camera.cameraY
        width: camera.workspaceCount * (camera.screenWidth + camera.workspaceGap)
        height: camera.screenHeight
        scale: camera.cameraScale
        transformOrigin: Item.TopLeft

        Repeater {
            model: camera.workspaceCount

            delegate: Item {
                id: plate
                required property int index
                readonly property int workspaceId: index + 1
                readonly property var clients: camera.workspaceClients(workspaceId)

                x: camera.plateX(workspaceId)
                y: 0
                width: camera.screenWidth
                height: camera.screenHeight
                clip: true

                Image {
                    anchors.fill: parent
                    source: camera.wallpaperPath.length > 0 ? "file://" + camera.wallpaperPath : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: Math.max(1, Math.round(camera.screenWidth * (camera.controller.screen ? camera.controller.screen.devicePixelRatio : 1)))
                    sourceSize.height: Math.max(1, Math.round(camera.screenHeight * (camera.controller.screen ? camera.controller.screen.devicePixelRatio : 1)))
                    asynchronous: true
                    cache: true
                    visible: !camera.pluginModeSession
                }

                Rectangle {
                    anchors.fill: parent
                    color: camera.backgroundColor
                    opacity: 0.18
                    visible: !camera.pluginModeSession
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: camera.land(plate.workspaceId, "")
                }

                Repeater {
                    model: plate.clients

                    delegate: Item {
                        id: clientSlot
                        required property var modelData
                        readonly property var client: modelData
                        readonly property var target: camera.toplevelForClient(client)

                        x: client.fullscreen ? 0 : (client.at ? client.at[0] - camera.screenOffsetX : 0)
                        y: client.fullscreen ? 0 : (client.at ? client.at[1] - camera.screenOffsetY : 0)
                        width: client.fullscreen ? camera.screenWidth : (client.size ? client.size[0] : Tokens.tileMedium)
                        height: client.fullscreen ? camera.screenHeight : (client.size ? client.size[1] : Tokens.controlMedium)
                        z: client.fullscreen ? 100 : 1
                        visible: target !== null && width > 0 && height > 0

                        LiveWindowPreview {
                            id: livePreview
                            anchors.fill: parent
                            toplevel: clientSlot.target
                            previewLive: camera.open && !camera.pluginModeSession
                            interactive: true
                            draggable: camera.windowDragEnabled
                            moveWithDrag: false
                            dragAddress: clientSlot.client.address || ""
                            dragWorkspaceId: plate.workspaceId
                            showIconBadge: false
                            iconSource: camera.controller.clientIconSource(clientSlot.client)
                            fillColor: Qt.rgba(camera.backgroundColor.r, camera.backgroundColor.g, camera.backgroundColor.b, 0.14)
                            hoverColor: Qt.rgba(camera.backgroundColor.r, camera.backgroundColor.g, camera.backgroundColor.b, 0.19)
                            borderColor: Qt.rgba(camera.textColor.r, camera.textColor.g, camera.textColor.b, 0.19)
                            textColor: camera.textColor
                            inkColor: camera.textColor
                            opacity: camera.pluginModeSession ? 0 : camera.carryAddress === clientSlot.client.address ? 0.42 : 1
                            onClicked: modifiers => {
                                if (modifiers & Qt.ControlModifier)
                                    camera.toggleMark(clientSlot.client.address);
                                else
                                    camera.land(plate.workspaceId, clientSlot.client.address);
                            }
                            onDragStarted: (address, workspaceId, sceneX, sceneY) => camera.beginCarry(address, workspaceId, sceneX, sceneY, false, livePreview.pressFractionX, livePreview.pressFractionY, false)
                            onSecondaryClicked: (address, workspaceId, sceneX, sceneY) => {
                                if (camera.windowDragEnabled && camera.carryAddress.length === 0)
                                    camera.beginCarry(address, workspaceId, sceneX, sceneY, false, livePreview.pressFractionX, livePreview.pressFractionY, true);
                            }
                            onDragMoved: (address, workspaceId, sceneX, sceneY) => camera.updatePointerCarry(sceneX, sceneY)
                            onDragFinished: (address, workspaceId, sceneX, sceneY) => camera.finishPointerCarry(address, workspaceId, sceneX, sceneY)
                            onDragCanceled: camera.cancelCarry()
                        }

                    }
                }
            }
        }
    }

    Repeater {
        model: camera.workspaceCount

        delegate: Item {
            id: overlayPlate
            visible: !camera.pluginModeSession
            required property int index
            readonly property int workspaceId: index + 1
            readonly property var clients: camera.workspaceClients(workspaceId)

            Rectangle {
                readonly property var rect: camera.worldToSurface(overlayPlate.workspaceId, 0, 0, camera.screenWidth, camera.screenHeight)
                x: rect.x
                y: rect.y
                width: rect.width
                height: rect.height
                color: "transparent"
                border.width: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId || camera.candidateWorkspaceId === overlayPlate.workspaceId ? Tokens.borderThick : camera.controller.currentWorkspaceId === overlayPlate.workspaceId ? Tokens.borderThin : 0
                border.color: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId || camera.candidateWorkspaceId === overlayPlate.workspaceId ? camera.accentAltColor : camera.accentColor
                z: 306
            }

            Repeater {
                model: overlayPlate.clients
                delegate: Rectangle {
                    required property var modelData
                    readonly property var client: modelData
                    readonly property var target: camera.toplevelForClient(client)
                    readonly property real localX: client.fullscreen ? 0 : (client.at ? client.at[0] - camera.screenOffsetX : 0)
                    readonly property real localY: client.fullscreen ? 0 : (client.at ? client.at[1] - camera.screenOffsetY : 0)
                    readonly property real localWidth: client.fullscreen ? camera.screenWidth : (client.size ? client.size[0] : Tokens.tileMedium)
                    readonly property real localHeight: client.fullscreen ? camera.screenHeight : (client.size ? client.size[1] : Tokens.controlMedium)
                    readonly property var rect: camera.worldToSurface(overlayPlate.workspaceId, localX, localY, localWidth, localHeight)
                    x: rect.x
                    y: rect.y
                    width: rect.width
                    height: rect.height
                    visible: target !== null && localWidth > 0 && localHeight > 0 && camera.selectedAddress === client.address && camera.candidateWorkspaceId === overlayPlate.workspaceId && camera.carryAddresses.indexOf(client.address) < 0
                    color: "transparent"
                    border.width: Tokens.borderThick
                    border.color: camera.accentAltColor
                    radius: camera.windowRounding * camera.cameraScale
                    z: 301
                }
            }

            Repeater {
                model: overlayPlate.clients
                delegate: Rectangle {
                    required property var modelData
                    readonly property var client: modelData
                    readonly property var target: camera.toplevelForClient(client)
                    readonly property real localX: client.fullscreen ? 0 : (client.at ? client.at[0] - camera.screenOffsetX : 0)
                    readonly property real localY: client.fullscreen ? 0 : (client.at ? client.at[1] - camera.screenOffsetY : 0)
                    readonly property real localWidth: client.fullscreen ? camera.screenWidth : (client.size ? client.size[0] : Tokens.tileMedium)
                    readonly property real localHeight: client.fullscreen ? camera.screenHeight : (client.size ? client.size[1] : Tokens.controlMedium)
                    readonly property var rect: camera.worldToSurface(overlayPlate.workspaceId, localX, localY, localWidth, localHeight)
                    x: rect.x
                    y: rect.y
                    width: rect.width
                    height: rect.height
                    visible: target !== null && localWidth > 0 && localHeight > 0 && camera.markedAddresses.indexOf(client.address) >= 0 && camera.carryAddresses.indexOf(client.address) < 0
                    color: Qt.rgba(camera.accentColor.r, camera.accentColor.g, camera.accentColor.b, 0.14)
                    border.width: Tokens.borderThick
                    border.color: camera.accentColor
                    radius: camera.windowRounding * camera.cameraScale
                    z: 299
                }
            }

            Repeater {
                model: camera.carrySourceRects.filter(rect => rect.workspaceId === overlayPlate.workspaceId)
                delegate: Item {
                    id: carryOrigin
                    required property var modelData
                    readonly property var sourceRect: modelData
                    readonly property var rect: camera.worldToSurface(overlayPlate.workspaceId, sourceRect.x, sourceRect.y, sourceRect.w, sourceRect.h)
                    x: rect.x
                    y: rect.y
                    width: rect.width
                    height: rect.height
                    z: 300
                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(camera.backgroundColor.r, camera.backgroundColor.g, camera.backgroundColor.b, 0.55)
                    radius: camera.windowRounding * camera.cameraScale
                }
                Shape {
                    anchors.fill: parent
                    ShapePath {
                        fillColor: "transparent"
                        strokeWidth: Tokens.borderThick
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [4, 3]
                        strokeColor: camera.carryStay ? camera.accentAltColor : Qt.rgba(camera.textColor.r, camera.textColor.g, camera.textColor.b, 0.7)
                        PathRectangle {
                            x: Tokens.borderThick / 2
                            y: Tokens.borderThick / 2
                            width: carryOrigin.width - Tokens.borderThick
                            height: carryOrigin.height - Tokens.borderThick
                            radius: camera.windowRounding * camera.cameraScale
                        }
                    }
                }
            }
            }

            Rectangle {
                readonly property var targetClient: camera.carryPlan && camera.carryPlan.targetClient ? camera.carryPlan.targetClient : null
                readonly property var rect: targetClient ? camera.worldToSurface(overlayPlate.workspaceId, targetClient.at[0] - camera.screenOffsetX, targetClient.at[1] - camera.screenOffsetY, targetClient.size[0], targetClient.size[1]) : ({ x: 0, y: 0, width: 0, height: 0 })
                visible: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId && camera.carryPlan && camera.carryPlan.kind === "swap" && targetClient
                x: rect.x
                y: rect.y
                width: rect.width
                height: rect.height
                color: Qt.rgba(camera.accentAltColor.r, camera.accentAltColor.g, camera.accentAltColor.b, 0.2)
                border.width: Tokens.borderThick
                border.color: camera.accentAltColor
                radius: camera.windowRounding * camera.cameraScale
                z: 302
            }

            Rectangle {
                readonly property var plan: camera.carryPlan
                readonly property var rect: plan ? camera.worldToSurface(overlayPlate.workspaceId, plan.rect.x - camera.screenOffsetX, plan.rect.y - camera.screenOffsetY, plan.rect.w, plan.rect.h) : ({ x: 0, y: 0, width: 0, height: 0 })
                visible: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId && plan !== null && !camera.carryStay && plan.kind !== "group"
                x: rect.x
                y: rect.y
                width: rect.width
                height: rect.height
                color: Qt.rgba(camera.accentAltColor.r, camera.accentAltColor.g, camera.accentAltColor.b, 0.12)
                border.width: Tokens.borderThick
                border.color: camera.accentAltColor
                radius: camera.windowRounding * camera.cameraScale
                z: 303
            }

            Text {
                readonly property var plan: camera.carryPlan
                readonly property var rect: plan ? camera.worldToSurface(overlayPlate.workspaceId, plan.rect.x - camera.screenOffsetX, plan.rect.y - camera.screenOffsetY, plan.rect.w, plan.rect.h) : ({ x: 0, y: 0, width: 0, height: 0 })
                visible: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId && plan !== null && !camera.carryStay
                x: rect.x + Tokens.space2
                y: rect.y + Tokens.space2
                text: plan && plan.kind === "group" ? plan.moving.length + (plan.moving.length === 1 ? " window" : " windows") : Math.round(plan ? plan.rect.w : 0) + " × " + Math.round(plan ? plan.rect.h : 0)
                color: camera.textColor
                font.pixelSize: Tokens.textCaption
                font.family: camera.monoFamily
                padding: Tokens.space1
                z: 304
                Rectangle {
                    z: -1
                    anchors.fill: parent
                    color: Qt.rgba(camera.backgroundColor.r, camera.backgroundColor.g, camera.backgroundColor.b, 0.82)
                    radius: Tokens.radiusChip
                }
            }

            Repeater {
                model: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId && camera.carryPlan && !camera.carryStay ? camera.carryPlan.reflow : []
                delegate: Rectangle {
                    required property var modelData
                    readonly property var rect: camera.worldToSurface(overlayPlate.workspaceId, modelData.rect.x - camera.screenOffsetX, modelData.rect.y - camera.screenOffsetY, modelData.rect.w, modelData.rect.h)
                    x: rect.x
                    y: rect.y
                    width: rect.width
                    height: rect.height
                    color: "transparent"
                    border.width: Tokens.borderThin
                    border.color: Qt.rgba(camera.accentAltColor.r, camera.accentAltColor.g, camera.accentAltColor.b, 0.8)
                    radius: camera.windowRounding * camera.cameraScale
                    z: 305
                }
            }
        }
    }

    Rectangle {
        id: followChip
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Tokens.space3
        anchors.rightMargin: Tokens.space3
        width: followRow.implicitWidth + Tokens.space4
        height: Tokens.controlLarge
        radius: Tokens.radiusChip
        color: Qt.rgba(camera.backgroundColor.r, camera.backgroundColor.g, camera.backgroundColor.b, 0.78)
        border.width: Tokens.borderThin
        border.color: Qt.rgba(camera.textColor.r, camera.textColor.g, camera.textColor.b, 0.18)
        visible: camera.open
        z: 600

        Row {
            id: followRow
            anchors.centerIn: parent
            spacing: Tokens.space2
            Text {
                text: "Follow moved window"
                color: camera.textColor
                font.pixelSize: Tokens.textCaption
                anchors.verticalCenter: parent.verticalCenter
            }
            Rectangle {
                width: Tokens.controlSmall
                height: Tokens.space4
                radius: height / 2
                color: camera.followMovedWindow ? camera.accentAltColor : Qt.rgba(camera.textColor.r, camera.textColor.g, camera.textColor.b, 0.24)
                anchors.verticalCenter: parent.verticalCenter
                Rectangle {
                    width: Tokens.space3
                    height: width
                    radius: width / 2
                    y: (parent.height - height) / 2
                    x: camera.followMovedWindow ? parent.width - width - Tokens.space1 : Tokens.space1
                    color: camera.backgroundColor
                    Behavior on x { NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard } }
                }
            }
        }
        MouseArea { anchors.fill: parent; onClicked: camera.followMovedWindow = !camera.followMovedWindow }
    }

    WorkspaceCameraHint {
        id: cameraHint
        overview: camera
        anchors.right: parent.right
        anchors.rightMargin: Tokens.keyHintRightMargin
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.keyHintBottomMargin
        visible: camera.open && !camera.closing
        z: 600
    }

    Rectangle {
        visible: camera.carryAddress.length > 0 && camera.edgeDwellDirection !== 0
        width: Tokens.space1
        height: Tokens.space6 * 2 * camera.edgeDwellProgress
        x: camera.edgeDwellDirection < 0 ? 0 : parent.width - width
        y: (parent.height - height) / 2
        color: camera.accentAltColor
        opacity: camera.edgeDwellDirection === 0 ? 0 : 1
        z: 700
    }

    Item {
        id: carryGhost
        readonly property var shape: camera.carryPlan && camera.carryPlan.kind !== "stay" && camera.carryPlan.kind !== "group" ? camera.carryPlan.rect : camera.carrySourceRect
        property real shapeW: shape ? shape.w : 0
        property real shapeH: shape ? shape.h : 0
        readonly property real anchorX: camera.keyboardCarry ? camera.cameraX + (camera.plateX(camera.carryTargetWorkspaceId) + camera.carryLocalX) * camera.cameraScale + camera.bounceX : camera.carryPointerX
        readonly property real anchorY: camera.keyboardCarry ? camera.cameraY + camera.carryLocalY * camera.cameraScale : camera.carryPointerY
        visible: camera.carryAddress.length > 0 && shapeW > 0 && shapeH > 0
        width: shapeW * camera.cameraScale * camera.carryHeldFactor
        height: shapeH * camera.cameraScale * camera.carryHeldFactor
        x: anchorX - camera.carryGrabFx * width
        y: anchorY - camera.carryGrabFy * height
        z: 800
        transform: Rotation {
            origin.x: camera.carryGrabFx * carryGhost.width
            origin.y: camera.carryGrabFy * carryGhost.height
            angle: camera.carryTilt
        }
        Rectangle {
            visible: camera.carryCount > 1
            x: Tokens.space2
            y: Tokens.space2
            width: carryCard.width
            height: carryCard.height
            radius: carryCard.radius
            color: carryCard.color
            border.width: carryCard.border.width
            border.color: carryCard.border.color
            opacity: 0.5
        }
        Rectangle {
            visible: camera.carryCount > 1
            x: Tokens.space1
            y: Tokens.space1
            width: carryCard.width
            height: carryCard.height
            radius: carryCard.radius
            color: carryCard.color
            border.width: carryCard.border.width
            border.color: carryCard.border.color
            opacity: 0.75
        }
        Behavior on shapeW { enabled: camera.carryMorphReady; NumberAnimation { duration: Tokens.durMedium; easing.type: Tokens.easeStandard } }
        Behavior on shapeH { enabled: camera.carryMorphReady; NumberAnimation { duration: Tokens.durMedium; easing.type: Tokens.easeStandard } }
        RectangularShadow {
            anchors.fill: carryCard
            radius: carryCard.radius
            blur: Tokens.space5
            offset: Qt.vector2d(0, Tokens.space2)
            color: Qt.rgba(0, 0, 0, 0.5)
        }
        Rectangle {
            id: carryCard
            anchors.fill: parent
            radius: Math.max(Tokens.space1, camera.windowRounding * camera.cameraScale)
            color: Qt.rgba(camera.backgroundColor.r, camera.backgroundColor.g, camera.backgroundColor.b, 0.92)
            border.width: Tokens.borderThick
            border.color: camera.accentAltColor
        }
        Rectangle {
            id: carryCountBadge
            visible: camera.carryCount > 1
            height: Tokens.controlSmall
            width: Math.max(height, carryCountLabel.implicitWidth + Tokens.space2 * 2)
            radius: height / 2
            color: camera.accentAltColor
            x: carryGhost.width - width / 2
            y: -height / 2
            z: 2
            Text {
                id: carryCountLabel
                anchors.centerIn: parent
                text: String(camera.carryCount)
                color: camera.backgroundColor
                font.pixelSize: Tokens.textCaption
                font.weight: Font.DemiBold
            }
        }
        Column {
            anchors.centerIn: parent
            width: parent.width - Tokens.space3 * 2
            spacing: Tokens.space2
            IconImage {
                readonly property real fit: Math.min(carryGhost.width, carryGhost.height) * 0.4
                width: Math.max(Tokens.iconMedium, Math.min(Tokens.controlLarge + Tokens.space3, fit))
                height: width
                anchors.horizontalCenter: parent.horizontalCenter
                source: camera.carryIconSource
            }
            Text {
                width: parent.width
                visible: carryGhost.height >= Tokens.controlLarge * 3 && carryGhost.width >= Tokens.controlLarge * 3
                text: camera.carryTitle
                color: camera.textColor
                font.pixelSize: Tokens.textCaption
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }
    }

    MouseArea {
        id: stickyTracker
        anchors.fill: parent
        z: 750
        enabled: camera.stickyCarry && camera.carryAddress.length > 0
        visible: enabled
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        cursorShape: Qt.DragMoveCursor
        onPositionChanged: mouse => camera.updatePointerCarry(mouse.x, mouse.y)
        onPressed: mouse => camera.finishPointerCarry(camera.carryAddress, camera.carrySourceWorkspaceId, mouse.x, mouse.y)
    }

    Repeater {
        model: camera.workspaceCount

        delegate: Item {
            id: markerHost
            required property int index
            readonly property int workspaceId: index + 1
            readonly property var clients: camera.workspaceClients(workspaceId)
            readonly property real markerCenterX: camera.cameraX + (camera.plateX(workspaceId) + camera.screenWidth / 2) * camera.cameraScale + camera.bounceX
            readonly property real markerWidth: Tokens.space6 * 2 + Tokens.textBody + (clients.length * (Tokens.iconMedium + Tokens.space2))

            x: markerCenterX - width / 2
            y: camera.cameraY + camera.screenHeight * camera.cameraScale + Tokens.space3
            width: markerWidth
            height: Tokens.controlLarge
            visible: camera.open && !camera.pluginModeSession && x + width >= 0 && x <= parent.width
            z: 500

            Rectangle {
                anchors.fill: parent
                radius: Tokens.radiusChip
                color: Qt.rgba(camera.backgroundColor.r, camera.backgroundColor.g, camera.backgroundColor.b,
                               markerHost.workspaceId === camera.controller.currentWorkspaceId ? 0.44 : 0.38)
                border.width: markerHost.workspaceId === camera.candidateWorkspaceId ? Tokens.borderThick : Tokens.borderThin
                border.color: markerHost.workspaceId === camera.candidateWorkspaceId ? camera.accentAltColor : Qt.rgba(camera.textColor.r, camera.textColor.g, camera.textColor.b, 0.21)
            }

            Row {
                anchors.centerIn: parent
                spacing: Tokens.space2

                Text {
                    text: markerHost.workspaceId === 10 ? "0" : String(markerHost.workspaceId)
                    color: markerHost.workspaceId === camera.controller.currentWorkspaceId ? camera.accentColor : camera.textColor
                    font.family: camera.monoFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Font.DemiBold
                }

                Repeater {
                    model: markerHost.clients
                    delegate: Item {
                        required property var modelData
                        width: Tokens.iconMedium
                        height: width
                        IconImage {
                            anchors.fill: parent
                            source: camera.controller.clientIconSource(modelData)
                        }
                    }
                }

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: markerHost.clients.some(client => client.fullscreen)
                    iconName: "expand"
                    iconSize: Tokens.iconMedium
                    iconColor: camera.mutedTextColor
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: mouse => mouse.modifiers & Qt.ControlModifier ? camera.toggleMarkWorkspace(markerHost.workspaceId) : camera.land(markerHost.workspaceId, "")
            }
        }
    }

    // A pause in scrolling forgets the partial distance, so a later small scroll starts fresh.
    Timer {
        id: scrollIdle
        interval: Tokens.durSlow
        onTriggered: camera.scrollAccum = 0
    }

    Process {
        id: pluginDetectProcess
        onRunningChanged: {
            if (running)
                return;
            try {
                const entries = JSON.parse(pluginDetectStdout.text);
                camera.pluginAvailable = Array.isArray(entries) && entries.some(entry => entry && entry.name === "qscamera" && !String(entry.description || "").startsWith("DISABLED"));
            } catch (error) {
                camera.pluginAvailable = false;
            }
            if (camera.pluginDetectionPending) {
                camera.pluginDetectionPending = false;
                camera.refreshPluginAvailability();
            }
        }
        stdout: StdioCollector { id: pluginDetectStdout; waitForEnd: true }
    }

    Process {
        id: roundingProcess
        onRunningChanged: {
            if (running)
                return;
            try {
                const option = JSON.parse(roundingStdout.text);
                if (option && typeof option.int === "number" && Number.isFinite(option.int) && option.int >= 0)
                    camera.windowRounding = option.int;
            } catch (error) {
            }
        }
        stdout: StdioCollector { id: roundingStdout; waitForEnd: true }
    }

    Process {
        id: pluginCommandProcess
        onRunningChanged: {
            if (!running)
                camera.runNextPluginCommand();
        }
    }

    Timer {
        id: pluginOpenTimeout
        interval: Tokens.durSlow
        repeat: false
        onTriggered: camera.fallBackToQmlCamera()
    }

    Timer {
        id: pluginCloseTimeout
        interval: Tokens.durModalEnter + Tokens.durSlow
        repeat: false
        onTriggered: {
            if (camera.open && camera.pluginModeSession && camera.closing) {
                camera.clearCarry();
                camera.pendingFocusToplevel = null;
                camera.open = false;
                camera.closing = false;
                camera.pluginModeSession = false;
            }
        }
    }

    Timer {
        id: edgeDwellTimer
        interval: camera.edgeDwellDuration
        repeat: false
        onTriggered: camera.triggerEdgeDwell()
    }

    NumberAnimation {
        id: edgeDwellProgressAnimation
        target: camera
        property: "edgeDwellProgress"
        from: 0
        to: 1
        duration: camera.edgeDwellDuration
    }

    Timer {
        id: focusAfterWorkspaceSwitch
        // WorkspaceController reuses its dispatch process for focus and switch,
        // so let the workspace dispatch finish before issuing a chosen-window focus.
        interval: Tokens.durFast
        onTriggered: {
            if (camera.open && camera.pendingFocusToplevel)
                camera.controller.focusToplevel(camera.pendingFocusToplevel);
            camera.pendingFocusToplevel = null;
        }
    }

    // WheelHandler only sees one axis (vertical by default), so sideways scrolling needs its own.
    // Each takes the events its axis dominates; a diagonal touchpad scroll counts once.
    WheelHandler {
        enabled: camera.open
        onWheel: event => {
            if (Math.abs(event.angleDelta.y) >= Math.abs(event.angleDelta.x))
                camera.scrollBy(event.angleDelta.y);
            event.accepted = true;
        }
    }

    WheelHandler {
        enabled: camera.open
        orientation: Qt.Horizontal
        onWheel: event => {
            if (Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y))
                camera.scrollBy(event.angleDelta.x);
            event.accepted = true;
        }
    }

    property real overviewTargetX: 0
    property real overviewTargetY: -topInset
    property real landingTargetX: 0

    Behavior on carryTilt { NumberAnimation { duration: Tokens.durMedium; easing.type: Tokens.easeStandard } }
    Timer { id: carryTiltRelax; interval: 80; onTriggered: camera.carryTilt = 0 }
    SequentialAnimation {
        id: carryLiftAnimation
        NumberAnimation { target: camera; property: "carryHeldFactor"; from: 1; to: 1.04; duration: Math.max(1, Math.round(Tokens.durFast / 2)); easing.type: Tokens.easeStandard }
        NumberAnimation { target: camera; property: "carryHeldFactor"; to: camera.carryRestFactor; duration: Tokens.durSlow; easing.type: Tokens.easeInOut }
    }

    FrameAnimation {
        running: camera.open && camera.pluginModeSession && camera.animRunning
        onTriggered: {
            const progress = Math.max(0, Math.min(1, (Date.now() - camera.animStartMs + camera.leadMs) / camera.animDurationMs));
            const eased = progress < 0.5 ? 4 * progress * progress * progress : 1 - Math.pow(-2 * progress + 2, 3) / 2;
            camera.cameraScale = camera.animFromScale + (camera.animToScale - camera.animFromScale) * eased;
            camera.cameraX = camera.animFromX + (camera.animToX - camera.animFromX) * eased;
            camera.cameraY = camera.animFromY + (camera.animToY - camera.animFromY) * eased;
            if (progress >= 1) {
                camera.cameraScale = camera.animToScale;
                camera.cameraX = camera.animToX;
                camera.cameraY = camera.animToY;
                camera.animRunning = false;
            }
        }
    }

    ParallelAnimation {
        id: overviewAnimation
        NumberAnimation { target: camera; property: "cameraScale"; to: camera.overviewScale; duration: Tokens.durModalEnter; easing.type: Tokens.easeInOut }
        NumberAnimation { target: camera; property: "cameraX"; to: camera.overviewTargetX; duration: Tokens.durModalEnter; easing.type: Tokens.easeInOut }
        NumberAnimation { target: camera; property: "cameraY"; to: camera.overviewTargetY; duration: Tokens.durModalEnter; easing.type: Tokens.easeInOut }
    }

    ParallelAnimation {
        id: landingAnimation
        NumberAnimation { target: camera; property: "cameraScale"; to: 1; duration: Tokens.durModalEnter; easing.type: Tokens.easeInOut }
        NumberAnimation { target: camera; property: "cameraX"; to: camera.landingTargetX; duration: Tokens.durModalEnter; easing.type: Tokens.easeInOut }
        NumberAnimation { target: camera; property: "cameraY"; to: -camera.topInset; duration: Tokens.durModalEnter; easing.type: Tokens.easeInOut }
        onStarted: {
            camera.landingTargetX = -camera.plateX(camera.landingWorkspaceId);
        }
        onFinished: {
            camera.open = false;
            camera.closing = false;
        }
    }

    ParallelAnimation {
        id: panAnimation
        NumberAnimation { target: camera; property: "cameraX"; to: camera.overviewTargetX; duration: camera.panDuration; easing.type: Tokens.easeInOut }
        NumberAnimation { target: camera; property: "cameraY"; to: camera.overviewTargetY; duration: camera.panDuration; easing.type: Tokens.easeInOut }
    }

    SequentialAnimation {
        id: boundaryBounce
        NumberAnimation { target: camera; property: "bounceX"; to: camera.bounceSign * Tokens.space1; duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        NumberAnimation { target: camera; property: "bounceX"; to: 0; duration: Tokens.durFast; easing.type: Tokens.easeExit }
    }

    onCandidateWorkspaceIdChanged: {
        if (open && !closing) {
            overviewTargetX = width / 2 - (plateX(candidateWorkspaceId) + screenWidth / 2) * overviewScale;
            overviewTargetY = screenHeight * (1 - overviewScale) / 2 - topInset;
            if (pluginModeSession) {
                if (!suppressCandidatePan)
                    sendPluginCommand("pan", candidateWorkspaceId, panDuration);
            } else {
                panAnimation.restart();
            }
        }
    }

    // A panning camera slides plates under a stationary pointer without any
    // pointer event, so the carry target has to follow the camera itself.
    onCameraXChanged: retargetPointerCarry()
    onCameraScaleChanged: retargetPointerCarry()
}

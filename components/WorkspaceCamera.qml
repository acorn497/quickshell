import QtQuick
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
    property real overviewScale: 0.36
    property real cameraScale: 1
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
    property bool keyboardCarry: false
    property real carryPointerX: 0
    property real carryPointerY: 0
    property real carryLocalX: 0
    property real carryLocalY: 0
    property var carryPlan: null
    property string carryPlanKey: ""
    property int edgeDwellDirection: 0
    property real edgeDwellProgress: 0
    property real edgeDwellElapsed: 0
    readonly property int edgeDwellDuration: 350 // Keep this dwell stable across motion preference changes.
    property bool closing: false
    property var pendingFocusToplevel: null
    property bool pluginAvailable: false
    property bool pluginModeSession: false
    property bool pluginEventReceived: false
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

    function beginOverview() {
        if (open)
            return;
        overviewAnimation.stop();
        landingAnimation.stop();
        panAnimation.stop();
        closing = false;
        pluginModeSession = pluginAvailable;
        pluginState = "opening";
        pluginEventReceived = false;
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
        if (open)
            closeToOriginal();
        else
            beginOverview();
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
        let key = plan.kind + ":" + [plan.rect.x, plan.rect.y, plan.rect.w, plan.rect.h].join(",");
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
        const next = controller.planDrop(carryAddress, carrySourceWorkspaceId, carryTargetWorkspaceId, globalX, globalY);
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

    function beginCarry(address, workspaceId, sceneX, sceneY, keyboard) {
        if (!open || closing || address.length === 0)
            return;
        carryAddress = address;
        carrySourceWorkspaceId = workspaceId;
        carryTargetWorkspaceId = keyboard ? candidateWorkspaceId : workspaceId;
        keyboardCarry = keyboard;
        selectedAddress = address;
        carryPointerX = sceneX;
        carryPointerY = sceneY;
        carryLocalX = screenWidth * 0.7;
        carryLocalY = screenHeight * 0.6;
        if (!keyboard) {
            const point = surfacePointToPlate(sceneX, sceneY);
            if (point) {
                carryTargetWorkspaceId = point.workspaceId;
                carryLocalX = point.x;
                carryLocalY = point.y;
            }
        }
        updateCarryPlan();
    }

    function clearCarry() {
        carryAddress = "";
        carrySourceWorkspaceId = -1;
        carryTargetWorkspaceId = -1;
        keyboardCarry = false;
        carryPlan = null;
        carryPlanKey = "";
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
        const address = carryAddress;
        const sourceId = carrySourceWorkspaceId;
        const targetId = carryTargetWorkspaceId;
        const plan = carryPlan;
        const sourceClients = workspaceClients(sourceId);
        const carriedClient = sourceClients.find(client => client.address === address);
        const movedToplevel = carriedClient ? toplevelForClient(carriedClient) : null;
        controller.executeDrop(address, sourceId, targetId, plan);
        clearCarry();
        candidateWorkspaceId = targetId;
        selectedAddress = address;
        controller.refreshWorkspaceData();
        if (followMovedWindow)
            land(targetId, address, movedToplevel);
    }

    function updatePointerCarry(sceneX, sceneY) {
        if (carryAddress.length === 0 || keyboardCarry)
            return;
        carryPointerX = sceneX;
        carryPointerY = sceneY;
        const point = surfacePointToPlate(sceneX, sceneY);
        if (point) {
            if (carryTargetWorkspaceId !== point.workspaceId) {
                carryTargetWorkspaceId = point.workspaceId;
                carryPlanKey = "";
            }
            carryLocalX = point.x;
            carryLocalY = point.y;
            updateCarryPlan();
        } else {
            carryPlan = null;
            carryPlanKey = "";
        }
        updateEdgeDwell(sceneX);
    }

    function updateEdgeDwell(surfaceX) {
        const direction = surfaceX <= Tokens.space6 ? -1 : surfaceX >= width - Tokens.space6 ? 1 : 0;
        if (direction === edgeDwellDirection)
            return;
        stopEdgeDwell();
        if (direction !== 0 && carryAddress.length > 0 && !keyboardCarry) {
            edgeDwellDirection = direction;
            edgeDwellElapsed = 0;
            edgeDwellProgress = 0;
            edgeDwellTimer.start();
            edgeDwellTick.start();
        }
    }

    function stopEdgeDwell() {
        edgeDwellTimer.stop();
        edgeDwellTick.stop();
        edgeDwellDirection = 0;
        edgeDwellProgress = 0;
        edgeDwellElapsed = 0;
    }

    function triggerEdgeDwell() {
        if (carryAddress.length === 0 || keyboardCarry || edgeDwellDirection === 0)
            return;
        const direction = edgeDwellDirection;
        const next = carryTargetWorkspaceId + direction;
        if (next < 1 || next > workspaceCount) {
            edgeBounce(direction);
            stopEdgeDwell();
            return;
        }
        candidateWorkspaceId = next;
        carryTargetWorkspaceId = next;
        const point = surfacePointToPlate(carryPointerX, carryPointerY);
        carryLocalX = point ? point.x : screenWidth * 0.7;
        carryLocalY = point ? point.y : screenHeight * 0.6;
        carryPlanKey = "";
        updateCarryPlan();
        edgeDwellElapsed = 0;
        edgeDwellProgress = 0;
        edgeDwellTimer.restart();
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
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                event.accepted = true;
                if (camera.carryAddress.length > 0)
                    camera.cancelCarry();
                else
                    camera.closeToOriginal();
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
                event.accepted = true;
                camera.moveCandidate(-1);
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
                event.accepted = true;
                camera.moveCandidate(1);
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
            } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                event.accepted = true;
                camera.setCandidate(event.key - Qt.Key_0);
            } else if (event.key === Qt.Key_0) {
                event.accepted = true;
                camera.setCandidate(10);
            } else if (camera.windowDragEnabled && event.key === Qt.Key_Space) {
                event.accepted = true;
                if (camera.carryAddress.length > 0)
                    camera.cancelCarry();
                else if (camera.selectedAddress.length > 0)
                    camera.beginCarry(camera.selectedAddress, camera.candidateWorkspaceId, camera.width / 2, camera.height / 2, true);
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: camera.opaqueBackground
        visible: !camera.pluginModeSession
    }

    MouseArea {
        anchors.fill: parent
        enabled: camera.pluginModeSession && !camera.closing
        onClicked: mouse => {
            const point = camera.surfacePointToPlate(mouse.x, mouse.y, true);
            if (point && point.footer)
                camera.land(point.workspaceId, "");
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
                            fillColor: "#24101713"
                            hoverColor: "#30101713"
                            borderColor: "#30FFFFFF"
                            textColor: camera.textColor
                            opacity: camera.pluginModeSession ? 0 : camera.carryAddress === clientSlot.client.address ? 0.42 : 1
                            onClicked: camera.land(plate.workspaceId, clientSlot.client.address)
                            onDragStarted: (address, workspaceId, sceneX, sceneY) => camera.beginCarry(address, workspaceId, sceneX, sceneY, false)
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
                radius: Tokens.radiusChip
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
                    visible: target !== null && localWidth > 0 && localHeight > 0 && camera.selectedAddress === client.address && camera.candidateWorkspaceId === overlayPlate.workspaceId
                    color: "transparent"
                    border.width: Tokens.borderThick
                    border.color: camera.accentAltColor
                    radius: Tokens.radiusChip
                    z: 301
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
                radius: Tokens.radiusChip
                z: 302
            }

            Rectangle {
                readonly property var plan: camera.carryPlan
                readonly property var rect: plan ? camera.worldToSurface(overlayPlate.workspaceId, plan.rect.x - camera.screenOffsetX, plan.rect.y - camera.screenOffsetY, plan.rect.w, plan.rect.h) : ({ x: 0, y: 0, width: 0, height: 0 })
                visible: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId && plan !== null
                x: rect.x
                y: rect.y
                width: rect.width
                height: rect.height
                color: Qt.rgba(camera.accentAltColor.r, camera.accentAltColor.g, camera.accentAltColor.b, 0.12)
                border.width: Tokens.borderThick
                border.color: camera.accentAltColor
                radius: Tokens.radiusChip
                z: 303
            }

            Text {
                readonly property var plan: camera.carryPlan
                readonly property var rect: plan ? camera.worldToSurface(overlayPlate.workspaceId, plan.rect.x - camera.screenOffsetX, plan.rect.y - camera.screenOffsetY, plan.rect.w, plan.rect.h) : ({ x: 0, y: 0, width: 0, height: 0 })
                visible: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId && plan !== null
                x: rect.x + Tokens.space2
                y: rect.y + Tokens.space2
                text: Math.round(plan ? plan.rect.w : 0) + " × " + Math.round(plan ? plan.rect.h : 0)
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
                model: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId && camera.carryPlan ? camera.carryPlan.reflow : []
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
                    radius: Tokens.radiusChip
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

    Rectangle {
        visible: camera.carryAddress.length > 0 && camera.edgeDwellDirection !== 0
        width: Tokens.space1
        height: Tokens.space6 * 2 * camera.edgeDwellProgress
        x: camera.carryPointerX <= Tokens.space6 * 2 ? 0 : parent.width - width
        y: (parent.height - height) / 2
        color: camera.accentAltColor
        opacity: camera.edgeDwellDirection === 0 ? 0 : 1
        z: 700
    }

    Item {
        id: carryGhost
        visible: camera.carryAddress.length > 0
        width: Math.min(parent.width - Tokens.space4, Tokens.controlCenterWidth / 2)
        height: Tokens.controlLarge
        x: Math.max(Tokens.space2, Math.min(parent.width - width - Tokens.space2, (camera.keyboardCarry ? camera.cameraX + (camera.plateX(camera.carryTargetWorkspaceId) + camera.carryLocalX) * camera.cameraScale + camera.bounceX : camera.carryPointerX) + Tokens.space3))
        y: Math.max(Tokens.space2, Math.min(parent.height - height - Tokens.space2, (camera.keyboardCarry ? camera.cameraY + camera.carryLocalY * camera.cameraScale : camera.carryPointerY) + Tokens.space3))
        z: 800
        Rectangle {
            anchors.fill: parent
            radius: Tokens.radiusChip
            color: Qt.rgba(camera.backgroundColor.r, camera.backgroundColor.g, camera.backgroundColor.b, 0.94)
            border.width: Tokens.borderThick
            border.color: camera.accentAltColor
        }
        Row {
            anchors.fill: parent
            anchors.margins: Tokens.space2
            spacing: Tokens.space2
            IconImage {
                width: Tokens.iconMedium
                height: width
                anchors.verticalCenter: parent.verticalCenter
                source: {
                    const clients = camera.workspaceClients(camera.carrySourceWorkspaceId);
                    const client = clients.find(item => item.address === camera.carryAddress);
                    return client ? camera.controller.clientIconSource(client) : "";
                }
            }
            Text {
                width: parent.width - Tokens.iconMedium - parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    const clients = camera.workspaceClients(camera.carrySourceWorkspaceId);
                    const client = clients.find(item => item.address === camera.carryAddress);
                    return client ? (client.title || client.class || "Window") : "Window";
                }
                color: camera.textColor
                font.pixelSize: Tokens.textBody
                elide: Text.ElideRight
            }
        }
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
                color: markerHost.workspaceId === camera.controller.currentWorkspaceId ? "#70303A33" : "#60303A33"
                border.width: markerHost.workspaceId === camera.candidateWorkspaceId ? Tokens.borderThick : Tokens.borderThin
                border.color: markerHost.workspaceId === camera.candidateWorkspaceId ? camera.accentAltColor : "#35FFFFFF"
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
                onClicked: camera.land(markerHost.workspaceId, "")
            }
        }
    }

    Timer {
        id: wheelThrottle
        interval: Tokens.durMedium
        repeat: false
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

    Timer {
        id: edgeDwellTick
        interval: Tokens.durFast
        repeat: true
        onTriggered: {
            camera.edgeDwellElapsed = Math.min(camera.edgeDwellDuration, camera.edgeDwellElapsed + interval);
            camera.edgeDwellProgress = camera.edgeDwellElapsed / camera.edgeDwellDuration;
        }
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

    WheelHandler {
        enabled: camera.open
        onWheel: event => {
            if (wheelThrottle.running)
                return;
            const delta = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y;
            if (Math.abs(delta) < 1)
                return;
            wheelThrottle.start();
            camera.moveCandidate(delta < 0 ? 1 : -1);
            event.accepted = true;
        }
    }

    property real overviewTargetX: 0
    property real overviewTargetY: -topInset
    property real landingTargetX: 0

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
        NumberAnimation { target: camera; property: "cameraX"; to: camera.overviewTargetX; duration: Tokens.durSlow; easing.type: Tokens.easeInOut }
        NumberAnimation { target: camera; property: "cameraY"; to: camera.overviewTargetY; duration: Tokens.durSlow; easing.type: Tokens.easeInOut }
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
                    sendPluginCommand("pan", candidateWorkspaceId, Tokens.durSlow);
            } else {
                panAnimation.restart();
            }
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick.Shapes

PanelWindow {
    id: strip

    required property WorkspaceCamera camera
    screen: camera.screen
    WlrLayershell.namespace: "quickshell-workspace-strip"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; left: true }
    implicitWidth: Math.ceil(camera.stripWidth)
    implicitHeight: Math.ceil(camera.stripHeight)
    color: "transparent"
    mask: Region {}
    // Stays mapped through the landing so the plugin can fade it with the
    // zoom; qscamera never lets the normal renderer draw this namespace.
    visible: camera.open && camera.pluginModeSession && camera.pluginEventReceived

    // Static strip coordinates: camera.stripScale maps world units to pixels.
    // Only state changes repaint this surface; camera motion is compositor-owned.
    function worldRect(workspaceId, x, y, w, h) {
        return {
            x: (camera.plateX(workspaceId) + x) * camera.stripScale,
            y: y * camera.stripScale,
            width: w * camera.stripScale,
            height: h * camera.stripScale
        };
    }

    Repeater {
        model: camera.workspaceCount

        delegate: Item {
            id: overlayPlate
            required property int index
            readonly property int workspaceId: index + 1
            readonly property var clients: camera.workspaceClients(workspaceId)

            Rectangle {
                readonly property var rect: strip.worldRect(overlayPlate.workspaceId, 0, 0, camera.screenWidth, camera.screenHeight)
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
                    readonly property var rect: strip.worldRect(overlayPlate.workspaceId, localX, localY, localWidth, localHeight)
                    x: rect.x
                    y: rect.y
                    width: rect.width
                    height: rect.height
                    visible: target !== null && localWidth > 0 && localHeight > 0 && camera.selectedAddress === client.address && camera.candidateWorkspaceId === overlayPlate.workspaceId && camera.carryAddresses.indexOf(client.address) < 0
                    color: "transparent"
                    border.width: Tokens.borderThick
                    border.color: camera.accentAltColor
                    radius: camera.windowRounding * camera.stripScale
                    z: 301
                }
            }

            Repeater {
                model: camera.carrySourceRects.filter(r => r.workspaceId === overlayPlate.workspaceId)
                delegate: Item {
                    id: originPlate
                    required property var modelData
                    readonly property var rect: strip.worldRect(overlayPlate.workspaceId, modelData.x, modelData.y, modelData.w, modelData.h)
                    x: rect.x
                    y: rect.y
                    width: rect.width
                    height: rect.height
                    z: 300

                    Rectangle {
                        anchors.fill: parent
                        color: Qt.rgba(camera.backgroundColor.r, camera.backgroundColor.g, camera.backgroundColor.b, 0.55)
                        radius: camera.windowRounding * camera.stripScale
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
                                width: Math.max(0, originPlate.width - Tokens.borderThick)
                                height: Math.max(0, originPlate.height - Tokens.borderThick)
                                radius: camera.windowRounding * camera.stripScale
                            }
                        }
                    }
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
                    readonly property var rect: strip.worldRect(overlayPlate.workspaceId, localX, localY, localWidth, localHeight)
                    x: rect.x
                    y: rect.y
                    width: rect.width
                    height: rect.height
                    visible: target !== null && localWidth > 0 && localHeight > 0 && camera.markedAddresses.indexOf(client.address) >= 0 && camera.carryAddresses.indexOf(client.address) < 0
                    color: Qt.rgba(camera.accentColor.r, camera.accentColor.g, camera.accentColor.b, 0.14)
                    border.width: Tokens.borderThick
                    border.color: camera.accentColor
                    radius: camera.windowRounding * camera.stripScale
                    z: 299
                }
            }

            Rectangle {
                readonly property var targetClient: camera.carryPlan && camera.carryPlan.targetClient ? camera.carryPlan.targetClient : null
                readonly property var rect: targetClient ? strip.worldRect(overlayPlate.workspaceId, targetClient.at[0] - camera.screenOffsetX, targetClient.at[1] - camera.screenOffsetY, targetClient.size[0], targetClient.size[1]) : ({ x: 0, y: 0, width: 0, height: 0 })
                visible: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId && camera.carryPlan && camera.carryPlan.kind === "swap" && targetClient
                x: rect.x
                y: rect.y
                width: rect.width
                height: rect.height
                color: Qt.rgba(camera.accentAltColor.r, camera.accentAltColor.g, camera.accentAltColor.b, 0.2)
                border.width: Tokens.borderThick
                border.color: camera.accentAltColor
                radius: camera.windowRounding * camera.stripScale
                z: 302
            }

            Rectangle {
                readonly property var plan: camera.carryPlan
                readonly property var rect: plan ? strip.worldRect(overlayPlate.workspaceId, plan.rect.x - camera.screenOffsetX, plan.rect.y - camera.screenOffsetY, plan.rect.w, plan.rect.h) : ({ x: 0, y: 0, width: 0, height: 0 })
                visible: camera.carryAddress.length > 0 && camera.carryTargetWorkspaceId === overlayPlate.workspaceId && plan !== null && !camera.carryStay && plan.kind !== "group"
                x: rect.x
                y: rect.y
                width: rect.width
                height: rect.height
                color: Qt.rgba(camera.accentAltColor.r, camera.accentAltColor.g, camera.accentAltColor.b, 0.12)
                border.width: Tokens.borderThick
                border.color: camera.accentAltColor
                radius: camera.windowRounding * camera.stripScale
                z: 303
            }

            Text {
                readonly property var plan: camera.carryPlan
                readonly property var rect: plan ? strip.worldRect(overlayPlate.workspaceId, plan.rect.x - camera.screenOffsetX, plan.rect.y - camera.screenOffsetY, plan.rect.w, plan.rect.h) : ({ x: 0, y: 0, width: 0, height: 0 })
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
                    readonly property var rect: strip.worldRect(overlayPlate.workspaceId, modelData.rect.x - camera.screenOffsetX, modelData.rect.y - camera.screenOffsetY, modelData.rect.w, modelData.rect.h)
                    x: rect.x
                    y: rect.y
                    width: rect.width
                    height: rect.height
                    color: "transparent"
                    border.width: Tokens.borderThin
                    border.color: Qt.rgba(camera.accentAltColor.r, camera.accentAltColor.g, camera.accentAltColor.b, 0.8)
                    radius: camera.windowRounding * camera.stripScale
                    z: 305
                }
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
            readonly property real markerCenterX: (camera.plateX(workspaceId) + camera.screenWidth / 2) * camera.stripScale
            readonly property real markerWidth: Tokens.space6 * 2 + Tokens.textBody + (clients.length * (Tokens.iconMedium + Tokens.space2))

            x: markerCenterX - width / 2
            y: camera.screenHeight * camera.stripScale + Tokens.space3
            width: markerWidth
            height: Tokens.controlLarge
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
        }
    }

}

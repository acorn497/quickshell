import QtQuick
import ".."

ControlCenterCard {
    id: detailPage

    property var device: null
    property string deviceType: ""
    property string iconName: "bluetooth"
    property bool busy: false
    property bool actionEnabled: false
    readonly property var batteries: BluetoothBatteryService.batteriesFor(device)
    readonly property int reportedNoiseControl: BluetoothBatteryService.noiseControlFor(device)
    readonly property int displayedNoiseControl: pendingNoiseControl >= 0 ? pendingNoiseControl : reportedNoiseControl
    readonly property int noiseControlPendingTimeout: 3000
    property int pendingNoiseControl: -1
    signal actionRequested()

    function requestNoiseControl(mode) {
        if (mode === displayedNoiseControl) return;
        pendingNoiseControl = mode;
        pendingNoiseTimer.restart();
        BluetoothBatteryService.requestNoiseControl(device, mode);
    }

    onDeviceChanged: {
        pendingNoiseTimer.stop();
        pendingNoiseControl = -1;
    }
    onReportedNoiseControlChanged: {
        if (pendingNoiseControl >= 0 && reportedNoiseControl === pendingNoiseControl) {
            pendingNoiseTimer.stop();
            pendingNoiseControl = -1;
        }
    }

    Timer {
        id: pendingNoiseTimer
        interval: detailPage.noiseControlPendingTimeout
        repeat: false
        onTriggered: detailPage.pendingNoiseControl = -1
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: Tokens.padCard
        contentHeight: details.height
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: details
            width: parent.width
            spacing: Tokens.space3

            Item {
                width: parent.width
                height: Tokens.rowHeight

                SvgIcon {
                    id: glyph
                    anchors.left: parent.left
                    iconName: detailPage.iconName
                    iconSize: Tokens.tileSmall
                    iconColor: detailPage.device && detailPage.device.connected ? detailPage.host.accentColor : detailPage.host.mutedTextColor
                }

                Column {
                    anchors.left: glyph.right
                    anchors.leftMargin: Tokens.space3
                    anchors.right: action.left
                    anchors.rightMargin: Tokens.space3
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space0

                    Text {
                        width: parent.width
                        text: detailPage.device ? detailPage.device.name : ""
                        color: detailPage.host.textColor
                        font.family: detailPage.host.titleFamily
                        font.pixelSize: Tokens.textBodyLarge
                        font.weight: Tokens.weightTitle
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: detailPage.deviceType
                        color: detailPage.host.mutedTextColor
                        font.family: detailPage.host.textFamily
                        font.pixelSize: Tokens.textCaption
                        elide: Text.ElideRight
                    }
                }

                ControlCenterSmallButton {
                    id: action
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    host: detailPage.host
                    label: detailPage.busy ? (detailPage.device && detailPage.device.pairing ? "Pairing…" : "Working…")
                        : detailPage.device && detailPage.device.connected ? "Disconnect" : "Connect"
                    iconName: detailPage.device && detailPage.device.connected ? "x" : "circle-plus"
                    danger: detailPage.device !== null && detailPage.device.connected
                    accessibleName: label + " " + (detailPage.device ? detailPage.device.name : "")
                    enabled: detailPage.actionEnabled
                    onClicked: detailPage.actionRequested()
                }
            }

            DetailRow {
                width: parent.width
                label: "MAC address"
                value: detailPage.device ? detailPage.device.address : ""
            }
            DetailRow {
                width: parent.width
                label: "Connected"
                active: detailPage.device !== null && detailPage.device.connected
                value: active ? "Yes" : "No"
            }
            DetailRow {
                width: parent.width
                label: "Paired"
                active: detailPage.device !== null && detailPage.device.paired
                value: active ? "Yes" : "No"
            }
            DetailRow {
                width: parent.width
                label: "Trusted"
                active: detailPage.device !== null && detailPage.device.trusted
                value: active ? "Yes" : "No"
            }

            Column {
                width: parent.width
                visible: detailPage.reportedNoiseControl >= 0
                spacing: Tokens.space3

                Rectangle {
                    width: parent.width
                    height: Tokens.borderThin
                    color: detailPage.host.softBorderColor
                }
                ControlCenterSectionLabel {
                    width: parent.width
                    host: detailPage.host
                    label: "Noise control"
                }
                Row {
                    width: parent.width
                    spacing: Tokens.space2

                    Repeater {
                        model: [
                            { label: "Off", mode: 0 },
                            { label: "ANC", mode: 1 },
                            { label: "Adaptive", mode: 3 },
                            { label: "Ambient", mode: 2 }
                        ]

                        ControlCenterSmallButton {
                            required property var modelData
                            width: (parent.width - Tokens.space2 * 3) / 4
                            host: detailPage.host
                            label: modelData.label
                            accessibleName: "Noise control: " + modelData.label
                            selected: detailPage.displayedNoiseControl === modelData.mode
                            onClicked: detailPage.requestNoiseControl(modelData.mode)
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: Tokens.borderThin
                color: detailPage.host.softBorderColor
            }
            ControlCenterSectionLabel {
                width: parent.width
                host: detailPage.host
                label: "Batteries"
            }

            Repeater {
                model: detailPage.batteries

                Item {
                    id: batteryRow
                    required property var modelData
                    width: details.width
                    height: Tokens.rowHeightCompact

                    Text {
                        id: batteryLabel
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.3
                        text: batteryRow.modelData.label
                        color: detailPage.host.textColor
                        font.family: detailPage.host.textFamily
                        font.pixelSize: Tokens.textSmall
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        anchors.left: batteryLabel.right
                        anchors.leftMargin: Tokens.space3
                        anchors.right: chargingGlyph.visible ? chargingGlyph.left : percentage.left
                        anchors.rightMargin: Tokens.space3
                        anchors.verticalCenter: parent.verticalCenter
                        height: Tokens.borderThick
                        color: detailPage.host.panelOffFillColor
                        Rectangle {
                            width: parent.width * batteryRow.modelData.level
                            height: parent.height
                            color: percentage.levelColor
                        }
                    }
                    SvgIcon {
                        id: chargingGlyph
                        anchors.right: percentage.left
                        anchors.rightMargin: Tokens.space2
                        iconName: "plug-zap"
                        iconSize: Tokens.iconSmall
                        iconColor: percentage.levelColor
                        visible: batteryRow.modelData.charging === true
                    }
                    ControlCenterBatteryChip {
                        id: percentage
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        host: detailPage.host
                        level: batteryRow.modelData.level
                    }
                }
            }

            Text {
                width: parent.width
                visible: detailPage.batteries.length === 0
                text: "No battery reported"
                color: detailPage.host.mutedTextColor
                font.family: detailPage.host.textFamily
                font.pixelSize: Tokens.textSmall
            }
        }
    }

    component DetailRow: Item {
        property string label
        property string value
        property bool active: false
        height: Tokens.space5

        Text {
            anchors.left: parent.left
            anchors.right: rowValue.left
            anchors.rightMargin: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            text: parent.label
            color: detailPage.host.mutedTextColor
            font.family: detailPage.host.textFamily
            font.pixelSize: Tokens.textCaption
            elide: Text.ElideRight
        }
        Text {
            id: rowValue
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: parent.value
            color: parent.active ? detailPage.host.accentColor : detailPage.host.mutedTextColor
            font.family: detailPage.host.textFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
        }
    }
}

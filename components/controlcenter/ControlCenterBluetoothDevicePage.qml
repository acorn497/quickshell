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
    signal actionRequested()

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
                    accessibleName: label + " " + (detailPage.device ? detailPage.device.name : "")
                    enabled: detailPage.actionEnabled
                    onClicked: detailPage.actionRequested()
                }
            }

            DetailRow {
                width: parent.width
                label: "MAC address"
                value: detailPage.device ? detailPage.device.address : ""
                monospace: true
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
                        anchors.right: chargingGlyph.left
                        anchors.rightMargin: Tokens.space3
                        anchors.verticalCenter: parent.verticalCenter
                        height: Tokens.borderThick
                        color: detailPage.host.panelOffFillColor
                        Rectangle {
                            width: parent.width * batteryRow.modelData.level
                            height: parent.height
                            color: detailPage.host.accentColor
                        }
                    }
                    SvgIcon {
                        id: chargingGlyph
                        anchors.right: percentage.left
                        anchors.rightMargin: Tokens.space2
                        iconName: "plug-zap"
                        iconSize: Tokens.iconSmall
                        iconColor: detailPage.host.accentColor
                        visible: batteryRow.modelData.charging === true
                    }
                    Text {
                        id: percentage
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.rowHeightCompact
                        text: Math.round(batteryRow.modelData.level * 100) + "%"
                        color: detailPage.host.accentColor
                        horizontalAlignment: Text.AlignRight
                        font.family: detailPage.host.monoFamily
                        font.pixelSize: Tokens.textCaption
                        font.features: { "tnum": 1 }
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
        property bool monospace: false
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
            font.family: parent.monospace ? detailPage.host.monoFamily : detailPage.host.textFamily
            font.pixelSize: Tokens.textCaption
        }
    }
}

import QtQuick

Rectangle {
    id: battery

    property real percentage: 100
    property bool present: true
    property bool charging: false
    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color warningColor: "#F26D6D"
    property string textFamily: "SF Pro Text"
    readonly property real level: isFinite(percentage) ? Math.max(0, Math.min(1, percentage / 100)) : 0
    readonly property int displayedPercentage: Math.round(level * 100)
    readonly property color levelColor: displayedPercentage <= 15 && !charging ? warningColor : textColor

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    visible: present
    width: present ? contentRow.implicitWidth : 0
    height: 24
    color: "transparent"

    Row {
        id: contentRow

        anchors.centerIn: parent
        spacing: Tokens.space1

        Row {
            height: 24
            spacing: Tokens.space0
            anchors.verticalCenter: parent.verticalCenter

            Item {
                width: 24
                height: 13
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    id: batteryBody

                    x: 0
                    y: 1
                    width: 21
                    height: 11
                    radius: 2.5
                    color: "transparent"
                    border.width: Tokens.borderThin
                    border.color: battery.mutedTextColor

                    Rectangle {
                        x: 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: (batteryBody.width - 4) * battery.level
                        height: 7
                        radius: 1
                        color: battery.levelColor

                        Behavior on width {
                            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                        }
                    }
                }

                Rectangle {
                    x: 22
                    y: 4
                    width: 2
                    height: 5
                    radius: 1
                    color: battery.mutedTextColor
                }
            }

            AnimatedStatusIcon {
                active: battery.charging
                iconName: "zap"
                iconSize: 10
                slotWidth: 10
                iconColor: battery.textColor
                tooltipText: "Charging"
                tooltipTextColor: battery.textColor
                tooltipTextFamily: battery.textFamily
                height: 24
                barResizeDuration: 180
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Text {
            width: 26
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: battery.displayedPercentage + "%"
            color: battery.levelColor
            font.family: battery.textFamily
            font.weight: Tokens.weightEmphasis
            font.pixelSize: Tokens.textCaption
        }

    }

}

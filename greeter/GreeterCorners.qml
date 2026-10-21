import QtQuick
import Quickshell.Services.UPower

Item {
    id: root

    required property var backend
    required property real opacityProgress
    property color textColor: "#E7ECD8"
    property color mutedColor: "#9EE7ECD8"
    property color faintColor: "#66E7ECD8"
    property bool userMenuOpen: false
    property bool sessionMenuOpen: false

    opacity: opacityProgress

    function closeMenus() {
        userMenuOpen = false
        sessionMenuOpen = false
    }

    Item {
        id: leftGroup
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 32
        anchors.bottomMargin: 32
        width: 280
        height: 36

        Rectangle {
            id: userButton
            width: 148
            height: 36
            radius: 10
            color: userMouse.containsMouse ? "#10E7ECD8" : "transparent"

            Row {
                anchors.centerIn: parent
                spacing: 8
                Rectangle {
                    width: 24
                    height: 24
                    radius: 12
                    color: Qt.rgba(root.backend.accent.r, root.backend.accent.g, root.backend.accent.b, 0.12)
                    border.color: Qt.rgba(root.backend.accent.r, root.backend.accent.g, root.backend.accent.b, 0.4)
                    Text {
                        anchors.centerIn: parent
                        text: (root.backend.user || "?").charAt(0).toUpperCase()
                        color: root.backend.accent
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.backend.user
                    color: root.mutedColor
                    font.family: "SF Pro Text"
                    font.pixelSize: 12
                }
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "chevron-down"
                    tint: root.faintColor
                    iconSize: 14
                }
            }
            MouseArea {
                id: userMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.userMenuOpen = !root.userMenuOpen
                    root.sessionMenuOpen = false
                }
            }
        }

        Row {
            anchors.left: userButton.right
            anchors.leftMargin: 24
            anchors.verticalCenter: userButton.verticalCenter
            spacing: 6
            visible: UPower.displayDevice.isLaptopBattery
            Text {
                anchors.verticalCenter: parent.verticalCenter
                height: 16
                text: Math.round(UPower.displayDevice.percentage * 100) + "%"
                color: root.faintColor
                font.family: "SF Pro Text"
                font.pixelSize: 11
                font.features: { "tnum": 1 }
                verticalAlignment: Text.AlignVCenter
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 8
                radius: 2
                color: "transparent"
                border.color: root.faintColor
                Rectangle {
                    width: Math.max(1, (parent.width - 4) * UPower.displayDevice.percentage)
                    height: 4
                    radius: 1
                    anchors.left: parent.left
                    anchors.leftMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.faintColor
                }
            }
        }

    }

    Rectangle {
        id: userMenu
        visible: root.userMenuOpen
        anchors.left: leftGroup.left
        anchors.bottom: leftGroup.top
        anchors.bottomMargin: 8
        width: 208
        height: usersColumn.implicitHeight + 8
        radius: 14
        color: "#E6181B1C"
        border.color: "#24E7ECD8"
        Column {
            id: usersColumn
            anchors.fill: parent
            anchors.margins: 4
            Repeater {
                model: root.backend.users
                delegate: Rectangle {
                    required property string modelData
                    required property int index
                    width: 200
                    height: 32
                    radius: 8
                    color: rowMouse.containsMouse ? "#10E7ECD8" : "transparent"
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData
                        color: modelData === root.backend.user ? root.textColor : root.mutedColor
                        font.pixelSize: 12
                    }
                    Icon {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        visible: modelData === root.backend.user
                        name: "check"
                        tint: root.backend.accent
                        iconSize: 16
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.backend.chooseUser(modelData)
                            root.userMenuOpen = false
                        }
                    }
                }
            }
            Rectangle {
                width: 200
                height: 32
                radius: 8
                color: otherMouse.containsMouse ? "#10E7ECD8" : "transparent"
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Other user…"
                    color: root.mutedColor
                    font.pixelSize: 12
                }
                MouseArea {
                    id: otherMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.userMenuOpen = false
                        root.otherUserRequested()
                    }
                }
            }
        }
    }
    signal otherUserRequested()

    Row {
        id: rightGroup
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 32
        anchors.bottomMargin: 32
        height: 36
        spacing: 4

        Rectangle {
            id: sessionButton
            width: sessionRow.implicitWidth + 24
            height: 36
            radius: 10
            color: sessionMouse.containsMouse ? "#10E7ECD8" : "transparent"
            Row {
                id: sessionRow
                anchors.centerIn: parent
                spacing: 4
                Text {
                    text: root.backend.sessions[root.backend.sessionIndex] ? root.backend.sessions[root.backend.sessionIndex].name : "Hyprland"
                    color: root.faintColor
                    font.family: "SF Pro Text"
                    font.pixelSize: 12
                }
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "chevron-down"
                    tint: root.faintColor
                    iconSize: 14
                }
            }
            MouseArea {
                id: sessionMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.sessionMenuOpen = !root.sessionMenuOpen
                    root.userMenuOpen = false
                }
            }
        }
        Item {
            width: 9
            height: 36
            Rectangle {
                anchors.centerIn: parent
                width: 1
                height: 16
                color: "#24E7ECD8"
            }
        }
        Repeater {
            model: [{ icon: "power", tip: "Shut down", action: "poweroff" }, { icon: "rotate-cw", tip: "Restart", action: "reboot" }, { icon: "moon", tip: "Sleep", action: "suspend" }]
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: 36
                height: 36
                radius: 10
                color: powerMouse.containsMouse ? "#10E7ECD8" : "transparent"
                Icon {
                    anchors.centerIn: parent
                    name: modelData.icon
                    tint: powerMouse.containsMouse ? root.textColor : root.mutedColor
                    iconSize: 18
                }
                MouseArea {
                    id: powerMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.backend.power(modelData.action)
                }
                Rectangle {
                    visible: powerMouse.containsMouse
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.top
                    anchors.bottomMargin: 8
                    width: tipText.implicitWidth + 24
                    height: 28
                    radius: 8
                    color: "#E6181B1C"
                    border.color: "#24E7ECD8"
                    Text {
                        id: tipText
                        anchors.centerIn: parent
                        text: modelData.tip
                        color: root.textColor
                        font.pixelSize: 11
                    }
                }
            }
        }
    }

    Rectangle {
        visible: root.sessionMenuOpen
        anchors.right: rightGroup.right
        anchors.bottom: rightGroup.top
        anchors.bottomMargin: 8
        width: 208
        height: sessionColumn.implicitHeight + 8
        radius: 14
        color: "#E6181B1C"
        border.color: "#24E7ECD8"
        Column {
            id: sessionColumn
            anchors.fill: parent
            anchors.margins: 4
            Repeater {
                model: root.backend.sessions
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: 200
                    height: 32
                    radius: 8
                    color: sessionRowMouse.containsMouse ? "#10E7ECD8" : "transparent"
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.name
                        color: index === root.backend.sessionIndex ? root.textColor : root.mutedColor
                        font.pixelSize: 12
                    }
                    MouseArea {
                        id: sessionRowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.backend.sessionIndex = index
                            root.sessionMenuOpen = false
                        }
                    }
                }
            }
        }
    }
}

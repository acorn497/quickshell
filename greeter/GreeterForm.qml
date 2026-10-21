import QtQuick

Item {
    id: root

    required property var backend
    required property string password
    required property real opacityProgress
    property bool editableUser: false
    property color textColor: "#E7ECD8"
    property color mutedColor: "#9EE7ECD8"
    property color faintColor: "#66E7ECD8"
    property color warningColor: "#F0A27A"
    property color accent: "#8FEA63"
    property string userText: ""
    property bool typingRecently: false

    signal userAccepted(string name)

    Timer {
        id: caretIdle
        interval: 600
        onTriggered: root.typingRecently = false
    }

    onPasswordChanged: {
        root.typingRecently = true
        caretIdle.restart()
    }

    width: 360
    height: 254
    opacity: opacityProgress

    Text {
        width: parent.width
        height: 22
        visible: !root.editableUser
        text: root.backend.user
        horizontalAlignment: Text.AlignHCenter
        color: root.textColor
        font.family: "SF Pro Display"
        font.pixelSize: 17
        font.weight: Font.DemiBold
    }

    TextInput {
        id: usernameInput
        width: parent.width
        height: 22
        visible: root.editableUser
        text: root.userText
        horizontalAlignment: Text.AlignHCenter
        color: root.textColor
        font.family: "SF Pro Display"
        font.pixelSize: 17
        font.weight: Font.DemiBold
        onAccepted: root.userAccepted(text)
    }

    Item {
        id: passwordRow
        width: 280
        height: 25
        anchors.horizontalCenter: parent.horizontalCenter
        y: 34
        transform: Translate { id: shakeTransform }

        Row {
            x: (parent.width - width) / 2
            height: 24
            spacing: 8
            opacity: root.backend.phase === "authenticating" ? 0.5 : 1

            Behavior on x {
                NumberAnimation {
                    duration: 120
                    easing.type: Easing.OutCubic
                }
            }

            // The caret (and placeholder) slide with the row instead of jumping a dot's width.
            move: Transition {
                NumberAnimation {
                    properties: "x"
                    duration: 120
                    easing.type: Easing.OutCubic
                }
            }

            Repeater {
                model: 20
                Rectangle {
                    required property int index
                    readonly property bool shown: index < Math.min(root.password.length, 20)
                    width: 6
                    height: 6
                    anchors.verticalCenter: parent.verticalCenter
                    radius: 3
                    color: root.textColor
                    visible: shown
                    scale: shown ? 1 : 0.4
                    Behavior on scale {
                        NumberAnimation {
                            duration: 120
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            Rectangle {
                width: 2
                height: 16
                anchors.verticalCenter: parent.verticalCenter
                color: root.accent
                visible: root.backend.phase !== "lockout" && root.backend.phase !== "authenticating"
                opacity: 1
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: !root.typingRecently && root.backend.phase !== "lockout" && root.backend.phase !== "authenticating"
                    onRunningChanged: {
                        if (!running) {
                            caret.opacity = 1
                        }
                    }
                    NumberAnimation {
                        to: 0
                        duration: 550
                        easing.type: Easing.InOutSine
                    }
                    NumberAnimation {
                        to: 1
                        duration: 550
                        easing.type: Easing.InOutSine
                    }
                }
                id: caret
            }

            Text {
                visible: root.password.length === 0 && root.backend.phase === "idle"
                anchors.verticalCenter: parent.verticalCenter
                text: "Password"
                color: root.faintColor
                font.family: "SF Pro Text"
                font.pixelSize: 13
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.backend.phase === "lockout" ? 2 : 1
            color: root.backend.phase === "wrong" || root.backend.phase === "error" ? root.warningColor : root.accent
            opacity: root.password.length ? 0.7 : 0.35
        }

        Rectangle {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            width: parent.width * root.backend.lockoutFraction
            height: 2
            color: root.warningColor
            visible: root.backend.phase === "lockout"
        }
    }

    SequentialAnimation {
        running: root.backend.phase === "wrong"
        loops: 2
        NumberAnimation {
            target: shakeTransform
            property: "x"
            to: -6
            duration: 37
        }
        NumberAnimation {
            target: shakeTransform
            property: "x"
            to: 6
            duration: 75
        }
        NumberAnimation {
            target: shakeTransform
            property: "x"
            to: 0
            duration: 38
        }
    }

    Text {
        y: 70
        width: parent.width
        height: 16
        text: root.backend.statusText
        horizontalAlignment: Text.AlignHCenter
        color: root.backend.phase === "wrong" || root.backend.phase === "lockout" || root.backend.phase === "error" ? root.warningColor : root.mutedColor
        font.family: "SF Pro Text"
        font.pixelSize: 12
        elide: Text.ElideRight
    }

    Row {
        y: 94
        width: parent.width
        height: 16
        spacing: 4
        visible: root.backend.capsLock
        opacity: root.backend.capsLock ? 1 : 0

        Icon {
            name: "keyboard"
            tint: root.warningColor
            iconSize: 16
        }

        Text {
            text: "Caps Lock is on"
            color: root.warningColor
            font.family: "SF Pro Text"
            font.pixelSize: 11
        }
    }
}

import QtQuick

Rectangle {
    id: toggleSwitch

    signal toggled(bool checked)

    property bool checked: false
    property bool interactive: true
    property color onColor: "#328FEA63"
    property color offColor: "#20FFFFFF"
    property color knobColor: "#E7ECD8"

    width: 42
    height: 24
    radius: height / 2
    color: checked ? onColor : offColor
    border.width: 0

    Rectangle {
        width: 18
        height: 18
        radius: height / 2
        x: toggleSwitch.checked ? parent.width - width - 3 : 3
        color: toggleSwitch.knobColor

        anchors {
            verticalCenter: parent.verticalCenter
        }

        Behavior on x {
            NumberAnimation {
                duration: 120
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: toggleSwitch.interactive
        cursorShape: Qt.PointingHandCursor
        onClicked: toggleSwitch.toggled(!toggleSwitch.checked)
    }

    Behavior on color {
        ColorAnimation {
            duration: 120
            easing.type: Easing.OutCubic
        }
    }
}

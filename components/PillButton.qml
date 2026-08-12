import QtQuick

Rectangle {
    id: pillButton

    signal clicked()

    property string label: ""
    property bool selected: false
    property bool interactive: false
    property color selectedColor: "#328FEA63"
    property color backgroundColor: "#343D4739"
    property color selectedTextColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property string textFamily: "Manrope ExtraLight"
    property int textSize: Tokens.textSmall
    property int textWeight: Tokens.weightEmphasis

    implicitWidth: pillText.implicitWidth + 18
    // Every pill in settings is this tall; instances must not override it.
    implicitHeight: 28
    radius: height / 2
    color: selected ? selectedColor : backgroundColor
    border.width: 0

    Text {
        id: pillText

        anchors.centerIn: parent
        width: parent.width - 10
        text: pillButton.label
        color: pillButton.selected ? pillButton.selectedTextColor : pillButton.mutedTextColor
        font.family: pillButton.textFamily
        font.weight: pillButton.textWeight
        font.pixelSize: pillButton.textSize
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    MouseArea {
        anchors.fill: parent
        enabled: pillButton.interactive
        cursorShape: Qt.PointingHandCursor
        onClicked: pillButton.clicked()
    }

    Behavior on color {
        ColorAnimation {
            duration: 120
            easing.type: Easing.OutCubic
        }
    }
}

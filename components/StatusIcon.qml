import QtQuick

Text {
    id: statusIcon

    property color iconColor: "#A7B49F"
    property string iconFamily: "Symbols Nerd Font Mono"
    property int iconSize: 11

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    color: iconColor
    font.family: iconFamily
    font.pixelSize: iconSize
}

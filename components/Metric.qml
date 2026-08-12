import QtQuick

Row {
    id: metric

    property string icon: ""
    property string value: ""
    property color iconColor: "#A7B49F"
    property color textColor: "#E7ECD8"
    property string textFamily: "Manrope ExtraLight"
    property int iconSize: 11
    property int textSize: 15

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    spacing: 4

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: metric.icon
        color: metric.iconColor
        font.family: metric.textFamily
        font.weight: Font.Bold
        font.pixelSize: metric.iconSize
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: metric.value
        color: metric.textColor
        font.family: metric.textFamily
        font.weight: Font.Medium
        font.pixelSize: metric.textSize - 3
    }

}

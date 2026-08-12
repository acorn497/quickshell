import QtQuick

Item {
    id: divider

    property color dividerColor: "#33FFFFFF"
    property real horizontalMargin: 0

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    width: Tokens.borderThin + horizontalMargin * 2
    height: 20

    Rectangle {
        anchors.centerIn: parent
        width: Tokens.borderThin
        height: parent.height
        color: divider.dividerColor
    }
}

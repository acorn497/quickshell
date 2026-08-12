import QtQuick

Rectangle {
    id: card

    default property alias content: contentHost.data
    property color fillColor: "#463F493D"
    property color strokeColor: "transparent"
    property int strokeWidth: 0
    property int cardRadius: Tokens.radiusCard

    radius: cardRadius
    color: fillColor
    border.color: strokeColor
    border.width: strokeWidth

    Item {
        id: contentHost

        anchors.fill: parent
    }

}

import QtQuick

Text {
    id: date

    property string format: "dddd, MM/dd"
    property color textColor: "white"
    property string textFamily: "SF Pro Text"
    property int textSize: Tokens.textBody

    color: textColor
    font.family: textFamily
    font.weight: Tokens.weightBody
    font.pixelSize: textSize
    text: Qt.formatDateTime(new Date(), format)

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            date.text = Qt.formatDateTime(new Date(), date.format);
        }
    }

}

import QtQuick

Text {
    id: date

    property string format: "dddd, MM/dd"
    property color textColor: "white"
    property string textFamily: "SF Pro Text"
    property int textSize: Tokens.textBody
    // Opt-in: reserve width for the widest of the 7 weekday names in `format`,
    // so the label doesn't resize (and shove neighboring layout) as the day
    // rolls over. Off by default for usages that don't need a fixed slot.
    property bool fixedWeekdayWidth: false
    property real weekdayContentWidth: 0

    color: textColor
    font.family: textFamily
    font.weight: Tokens.weightBody
    font.pixelSize: textSize
    text: Qt.formatDateTime(new Date(), format)
    width: fixedWeekdayWidth ? Math.ceil(weekdayContentWidth) + leftPadding + rightPadding : implicitWidth

    TextMetrics {
        id: weekdayProbe
        font: date.font
    }

    function recomputeWeekdayWidth() {
        if (!fixedWeekdayWidth) {
            weekdayContentWidth = 0;
            return;
        }
        let widest = 0;
        for (let i = 0; i < 7; i++) {
            weekdayProbe.text = Qt.formatDateTime(new Date(2024, 0, 1 + i), format);
            widest = Math.max(widest, weekdayProbe.width);
        }
        weekdayContentWidth = widest;
    }

    Component.onCompleted: recomputeWeekdayWidth()
    onFormatChanged: recomputeWeekdayWidth()
    onFixedWeekdayWidthChanged: recomputeWeekdayWidth()
    onTextSizeChanged: recomputeWeekdayWidth()
    onTextFamilyChanged: recomputeWeekdayWidth()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            date.text = Qt.formatDateTime(new Date(), date.format);
        }
    }

}

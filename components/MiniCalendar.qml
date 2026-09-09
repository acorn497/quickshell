import QtQuick

// Month grid for the control center's left column.
//
// Read-only and always the current month, so there is no month label: the
// date line directly above it already names the day and the month, and a
// heading would be the third thing in that group saying the same thing.
//
// The row count follows the month (4-6) rather than being fixed at six. A
// fixed grid reserves a blank row for the ~7 months a year that do not need
// one, and that gap sits inside the block where it reads as an unfinished
// grid. Nothing below this moves as a result: the control center's left
// column pins its lower group to the bottom, so a short month only widens the
// gap between the two groups, which is where slack is supposed to go.
//
// Days outside the month are left blank rather than filled with the
// neighbouring month's numbers. At this size (a 26px column, 11px type) the
// extra digits read as part of the month rather than as context.
Item {
    id: calendar

    // Fed from the control center's 1s clock. Only the three integers below
    // are read out of it, so the 42-cell grid rebuilds when the month rolls
    // over, not once a second.
    property var date: new Date()

    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color faintTextColor: "#A7B49F"
    property color accentColor: "#8FEA63"
    property string textFamily: "SF Pro Text"

    readonly property int year: date.getFullYear()
    readonly property int month: date.getMonth()
    readonly property int today: date.getDate()

    readonly property real cellWidth: width / 7

    // Day 0 of the next month is the last day of this one.
    readonly property int leadingBlanks: new Date(year, month, 1).getDay()
    readonly property int daysInMonth: new Date(year, month + 1, 0).getDate()
    readonly property int weekRows: Math.ceil((leadingBlanks + daysInMonth) / 7)

    // Day of the month for each cell, 0 where the cell falls outside it.
    readonly property var cells: {
        const result = [];
        for (let i = 0; i < weekRows * 7; i++) {
            const day = i - leadingBlanks + 1;
            result.push(day >= 1 && day <= daysInMonth ? day : 0);
        }
        return result;
    }

    implicitHeight: Tokens.calendarRowHeight * (weekRows + 1)
    height: implicitHeight

    Row {
        id: weekdayRow

        width: parent.width
        height: Tokens.calendarRowHeight

        Repeater {
            model: ["S", "M", "T", "W", "T", "F", "S"]

            Text {
                required property var modelData
                required property int index

                width: calendar.cellWidth
                height: Tokens.calendarRowHeight
                text: modelData
                // A tier below the numbers they head: this row is a legend,
                // and at 11px it is already the same size as the data.
                color: calendar.faintTextColor
                font.family: calendar.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightEmphasis
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    Grid {
        anchors.top: weekdayRow.bottom
        width: parent.width
        columns: 7

        Repeater {
            model: calendar.cells

            Item {
                required property var modelData
                required property int index

                readonly property bool isToday: modelData === calendar.today
                readonly property bool isWeekend: index % 7 === 0 || index % 7 === 6

                width: calendar.cellWidth
                height: Tokens.calendarRowHeight

                // Tinted fill rather than a solid accent pill with knocked-out
                // text: the accent is user-derived (sampled from the
                // wallpaper), so there is no one foreground colour that is
                // guaranteed to stay legible on top of it.
                Rectangle {
                    anchors.centerIn: parent
                    width: Tokens.calendarRowHeight
                    height: Tokens.calendarRowHeight
                    radius: width / 2
                    visible: parent.isToday
                    color: Qt.rgba(calendar.accentColor.r, calendar.accentColor.g, calendar.accentColor.b, 0.22)
                }

                Text {
                    anchors.fill: parent
                    text: parent.modelData > 0 ? parent.modelData : ""
                    color: parent.isToday ? calendar.accentColor : parent.isWeekend ? calendar.faintTextColor : calendar.mutedTextColor
                    font.family: calendar.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: parent.isToday ? Tokens.weightTitle : Tokens.weightBody
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}

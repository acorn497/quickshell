import QtQuick

// Month grid for the control center's left column, browsable a month at a
// time.
//
// `date` is the live clock and never moves; `monthOffset` is where the user
// has browsed to. Keeping them separate is what lets "today" stay a property
// of the real date rather than of whatever is on screen - the marker is drawn
// only when the browsed month *is* the current one, so scrolling to next
// March does not light up the 9th.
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

    // Fed from the control center's 1s clock. Only the integers below are
    // read out of it, so the grid rebuilds when the month rolls over, not
    // once a second.
    property var date: new Date()

    // Months away from the current one. Reset by the control center each time
    // it opens - a panel that comes back showing last August because that is
    // where you left it three days ago is a bug, not a feature.
    property int monthOffset: 0

    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color faintTextColor: "#A7B49F"
    property color accentColor: "#8FEA63"
    property color accentTintColor: "#8FEA63"
    property color hoverColor: "#22FFFFFF"
    property string textFamily: "SF Pro Text"

    readonly property int todayYear: date.getFullYear()
    readonly property int todayMonth: date.getMonth()
    readonly property int today: date.getDate()

    // Normalising through a Date rather than by hand: month 12 and month -1
    // both roll the year, and doing that arithmetic inline is where off-by-one
    // year bugs live.
    readonly property var shown: new Date(todayYear, todayMonth + monthOffset, 1)
    readonly property int year: shown.getFullYear()
    readonly property int month: shown.getMonth()
    readonly property bool showingToday: monthOffset === 0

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

    function step(months) {
        monthOffset += months;
    }

    function returnToToday() {
        monthOffset = 0;
    }

    implicitHeight: Tokens.calendarHeaderHeight + Tokens.calendarRowHeight * (weekRows + 1)
    height: implicitHeight

    Item {
        id: header

        width: parent.width
        height: Tokens.calendarHeaderHeight

        NavButton {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: "chevron-left"
            onActivated: calendar.step(-1)
        }

        // Doubles as the way back to today, so browsing needs no third
        // control. Only offers it when there is somewhere to go back from -
        // otherwise it is a button that does nothing on the day you most
        // expect it to work.
        Text {
            id: monthLabel

            anchors.centerIn: parent
            text: Qt.formatDate(calendar.shown, calendar.showingToday ? "MMMM" : "MMMM yyyy").toUpperCase()
            // Lifts out of the faint tier while browsing: it is the only thing
            // saying the grid is not showing the current month.
            color: calendar.showingToday ? calendar.mutedTextColor : calendar.accentColor
            font.family: calendar.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightTitle
            font.letterSpacing: 0.4

            MouseArea {
                anchors.fill: parent
                anchors.margins: -Tokens.space1
                enabled: !calendar.showingToday
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: calendar.returnToToday()
            }
        }

        NavButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            iconName: "chevron-right"
            onActivated: calendar.step(1)
        }
    }

    Row {
        id: weekdayRow

        anchors.top: header.bottom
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

                readonly property bool isToday: calendar.showingToday && modelData === calendar.today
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
                    color: Qt.rgba(calendar.accentTintColor.r, calendar.accentTintColor.g, calendar.accentTintColor.b, 0.22)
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

    // Square hit target around a chevron. The icon is 14px but the target is
    // the header's full height - at a 26px column a 14px button is a miss
    // waiting to happen, and there is nothing else in this row to collide
    // with.
    component NavButton: Rectangle {
        id: navButton

        property string iconName: ""

        signal activated()

        width: Tokens.calendarHeaderHeight
        height: Tokens.calendarHeaderHeight
        radius: Tokens.radiusChip
        color: navMouse.containsMouse ? calendar.hoverColor : "transparent"

        Behavior on color {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        SvgIcon {
            anchors.centerIn: parent
            iconName: navButton.iconName
            iconSize: Tokens.iconSmall
            iconColor: navMouse.containsMouse ? calendar.textColor : calendar.faintTextColor
        }

        MouseArea {
            id: navMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: navButton.activated()
        }
    }
}

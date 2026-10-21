import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: timerPage

    property var host
    // Browsing another mode does not change the countdown shown elsewhere.
    property string selectedMode: "timer"

    readonly property bool pomodoro: selectedMode === "pomodoro"
    readonly property string countdownState: pomodoro ? TimerService.pomodoroState : TimerService.timerState
    readonly property int remainingSeconds: pomodoro ? TimerService.pomodoroRemainingSeconds : TimerService.timerRemainingSeconds
    readonly property int durationSeconds: pomodoro ? TimerService.pomodoroDurationSeconds : TimerService.timerDurationSeconds
    readonly property int elapsedSeconds: Math.max(0, durationSeconds - remainingSeconds)
    readonly property real deadline: pomodoro ? TimerService.pomodoroDeadline : TimerService.timerDeadline
    readonly property real activeProgress: Math.max(0, Math.min(1, elapsedSeconds / durationSeconds))
    readonly property bool breakPhase: pomodoro && TimerService.pomodoroPhase !== "focus"
    readonly property bool resting: countdownState === "idle" || countdownState === "finished"
    // The phase's own accent; idle and finished fall back to faint in activeTimerColor.
    readonly property color phaseColor: breakPhase ? host.tertiaryAccentColor : host.secondaryAccentColor
    readonly property color activeTimerColor: countdownState === "paused" ? host.mutedTextColor
        : resting ? host.faintTextColor : phaseColor
    // A completed cycle stays visible through its long break, then wraps.
    readonly property int completedSessions: TimerService.pomodoroPhase === "longBreak"
        ? TimerService.pomodoroCycleSessions : TimerService.pomodoroCompletedSessions % TimerService.pomodoroCycleSessions
    readonly property int currentSession: Math.min(completedSessions + 1, TimerService.pomodoroCycleSessions)
    // Fixed slot heights so the Today card is the only one that absorbs the remainder.
    readonly property int presetsCardHeight: Tokens.padCard * 2 + Tokens.space4 + Tokens.space2 + Tokens.tileSmall
    readonly property int cycleRowCount: pomodoro ? 3 : 2
    readonly property int flowCardHeight: Tokens.padCard * 2 + Tokens.space4 + Tokens.space2
        + cycleRowCount * Tokens.space4 + (cycleRowCount - 1) * Tokens.space1

    onVisibleChanged: {
        if (visible && TimerService.active)
            selectedMode = TimerService.activeMode;
    }

    // Quick-set chip: label stays textColor even while a countdown runs, which
    // SmallButton cannot do (it dims disabled buttons and fixes the label colour).
    component PresetButton: Rectangle {
        id: preset

        property string label
        property bool selected: false
        signal clicked()
        readonly property bool hovered: presetMouse.containsMouse

        implicitHeight: Tokens.tileSmall
        radius: Tokens.radiusChip
        // 0.18 fill / 0.6 hover border: accent glow tuned against the near-white primary accent.
        color: presetMouse.pressed ? timerPage.host.panelBackgroundAltColor
            : selected ? Qt.alpha(timerPage.host.secondaryAccentColor, 0.18)
            : hovered ? timerPage.host.panelMutedCardColor : "transparent"
        border.width: activeFocus ? Tokens.borderThick : Tokens.borderThin
        border.color: selected || activeFocus ? timerPage.host.secondaryAccentColor
            : hovered ? Qt.alpha(timerPage.host.secondaryAccentColor, 0.6) : timerPage.host.softBorderColor
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: clicked()

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                clicked();
                event.accepted = true;
            }
        }

        Text {
            anchors.centerIn: parent
            text: preset.label
            color: preset.selected ? timerPage.host.secondaryAccentColor : timerPage.host.textColor
            font.family: timerPage.host.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: preset.selected ? Tokens.weightTitle : Tokens.weightBody
            font.features: { "tnum": 1 }
        }

        MouseArea {
            id: presetMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                preset.forceActiveFocus(Qt.MouseFocusReason);
                preset.clicked();
            }
        }
    }

    // Faint caption over a value, as in the Overview readouts.
    component TodayStat: Column {
        property string caption
        property string value

        spacing: Tokens.space0

        Text {
            text: parent.caption
            color: timerPage.host.faintTextColor
            font.family: timerPage.host.textFamily
            font.pixelSize: Tokens.textCaption
        }

        Text {
            text: parent.value
            color: timerPage.host.textColor
            font.family: timerPage.host.textFamily
            font.pixelSize: Tokens.textBodyLarge
            font.weight: Tokens.weightTitle
            font.features: { "tnum": 1 }
        }
    }

    component ValueRow: Item {
        property string label
        property string value
        property color labelColor: timerPage.host.mutedTextColor
        property color valueColor: timerPage.host.textColor

        height: Tokens.space4

        Text {
            anchors.left: parent.left
            anchors.right: rowValue.left
            anchors.rightMargin: Tokens.space2
            text: parent.label
            color: parent.labelColor
            font.family: timerPage.host.textFamily
            font.pixelSize: Tokens.textCaption
            elide: Text.ElideRight
        }

        Text {
            id: rowValue

            anchors.right: parent.right
            text: parent.value
            color: parent.valueColor
            font.family: timerPage.host.textFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
        }
    }

    component StatReadout: Row {
        property string caption
        property string value

        spacing: Tokens.space1

        Text {
            text: parent.caption
            color: timerPage.host.faintTextColor
            font.family: timerPage.host.textFamily
            font.pixelSize: Tokens.textCaption
        }

        Text {
            text: parent.value
            color: timerPage.host.mutedTextColor
            font.family: timerPage.host.textFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
        }
    }

    ControlCenterPageHeader {
        id: pageHeader

        width: parent.width
        host: timerPage.host
        title: "Choose your flow"

        Row {
            spacing: Tokens.space1

            Repeater {
                model: ["timer", "pomodoro"]

                ControlCenterSmallButton {
                    required property string modelData

                    host: timerPage.host
                    label: modelData === "timer" ? "Timer" : "Pomodoro"
                    selected: timerPage.selectedMode === modelData
                    outlined: false
                    onClicked: timerPage.selectedMode = modelData
                }
            }
        }
    }

    Item {
        id: cards

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: pageHeader.bottom
        anchors.topMargin: Tokens.space3
        anchors.bottom: parent.bottom

        ControlCenterCard {
            id: timerCard

            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: timerSideColumn.left
            anchors.rightMargin: Tokens.space3
            host: timerPage.host

            Item {
                anchors.fill: parent
                anchors.margins: Tokens.padCard

                Item {
                    id: sessionHeader

                    width: parent.width
                    height: Tokens.space5

                    ControlCenterSectionLabel {
                        anchors.left: parent.left
                        anchors.right: statusChip.left
                        anchors.rightMargin: Tokens.space2
                        anchors.verticalCenter: parent.verticalCenter
                        host: timerPage.host
                        label: timerPage.pomodoro
                            ? "Session " + String(timerPage.currentSession).padStart(TimerService.timerTimeDigits, "0")
                                + " / " + String(TimerService.pomodoroCycleSessions).padStart(TimerService.timerTimeDigits, "0")
                            : "Timer"
                    }

                    Rectangle {
                        id: statusChip

                        anchors.right: parent.right
                        width: statusContents.implicitWidth + Tokens.space2 * 2
                        height: Tokens.space5
                        radius: Tokens.radiusChip
                        color: timerPage.host.panelMutedCardColor
                        border.color: timerPage.host.softBorderColor
                        border.width: Tokens.borderThin

                        Row {
                            id: statusContents

                            anchors.centerIn: parent
                            spacing: Tokens.space1

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Tokens.space1 + Tokens.space0
                                height: width
                                radius: width / 2
                                color: timerPage.countdownState === "idle" || timerPage.countdownState === "finished"
                                    ? timerPage.host.faintTextColor : timerPage.activeTimerColor
                            }

                            Text {
                                text: timerPage.countdownState === "running" ? "ACTIVE"
                                    : timerPage.countdownState === "paused" ? "PAUSED"
                                    : timerPage.countdownState === "finished" ? "DONE" : "READY"
                                color: timerPage.countdownState === "idle" || timerPage.countdownState === "finished"
                                    ? timerPage.host.mutedTextColor : timerPage.activeTimerColor
                                font.family: timerPage.host.textFamily
                                font.pixelSize: Tokens.textCaption
                            }
                        }
                    }
                }

                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: sessionHeader.bottom
                    anchors.topMargin: Tokens.space3
                    anchors.bottom: timerControls.top
                    anchors.bottomMargin: Tokens.space3

                    Shape {
                        id: timerOrbit

                        width: Math.min(Tokens.timerDialDiameter, parent.width, parent.height)
                        height: width
                        anchors.centerIn: parent
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeWidth: Tokens.timerRingStroke
                            strokeColor: timerPage.host.softBorderColor
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap

                            PathAngleArc {
                                centerX: timerOrbit.width / 2
                                centerY: timerOrbit.height / 2
                                radiusX: (timerOrbit.width - Tokens.timerRingStroke) / 2
                                radiusY: radiusX
                                startAngle: Tokens.timerRingStartAngle
                                sweepAngle: Tokens.timerRingSweepAngle
                            }
                        }

                        ShapePath {
                            strokeWidth: Tokens.timerRingStroke
                            strokeColor: timerPage.activeTimerColor
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap

                            PathAngleArc {
                                centerX: timerOrbit.width / 2
                                centerY: timerOrbit.height / 2
                                radiusX: (timerOrbit.width - Tokens.timerRingStroke) / 2
                                radiusY: radiusX
                                startAngle: Tokens.timerRingStartAngle
                                sweepAngle: Tokens.timerRingSweepAngle * timerPage.activeProgress
                            }
                        }
                    }

                    Column {
                        anchors.centerIn: timerOrbit
                        width: parent.width
                        spacing: Tokens.space2

                        Text {
                            width: parent.width
                            text: timerPage.pomodoro ? TimerService.phaseName(TimerService.pomodoroPhase) : "Countdown"
                            color: timerPage.resting ? timerPage.phaseColor : timerPage.activeTimerColor
                            font.family: timerPage.host.textFamily
                            font.pixelSize: Tokens.textCaption
                            font.weight: Tokens.weightTitle
                            horizontalAlignment: Text.AlignHCenter
                        }

                        Text {
                            width: parent.width
                            text: TimerService.formatTime(timerPage.remainingSeconds)
                            color: timerPage.host.textColor
                            font.family: timerPage.host.textFamily
                            font.pixelSize: Tokens.textDisplay
                            font.weight: Tokens.weightTitle
                            font.features: { "tnum": 1 }
                            horizontalAlignment: Text.AlignHCenter
                        }

                        Text {
                            width: parent.width
                            text: timerPage.countdownState === "paused" ? "Paused · take a breath"
                                : timerPage.countdownState === "finished" ? "Countdown complete"
                                : timerPage.countdownState === "idle" ? "Ready when you are"
                                : timerPage.breakPhase ? "Breathe. You earned it." : "Session in progress"
                            color: timerPage.host.faintTextColor
                            font.family: timerPage.host.textFamily
                            font.pixelSize: Tokens.textCaption
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }
                    }
                }

                Row {
                    id: timerControls

                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: timerFooter.top
                    anchors.bottomMargin: Tokens.space4
                    height: Tokens.controlLarge
                    spacing: Tokens.space2

                    ControlCenterSmallButton {
                        anchors.verticalCenter: parent.verticalCenter
                        host: timerPage.host
                        width: Tokens.space6 * 2
                        label: "−1m"
                        accessibleName: "Subtract one minute"
                        onClicked: timerPage.pomodoro ? TimerService.adjustPomodoroDuration(-1) : TimerService.adjustTimerDuration(-1)
                    }

                    ControlCenterSmallButton {
                        host: timerPage.host
                        width: Tokens.space6 * 3
                        height: parent.height
                        primary: true
                        label: timerPage.countdownState === "running" ? "Pause" : timerPage.countdownState === "paused" ? "Resume" : "Start"
                        iconName: timerPage.countdownState === "running" ? "pause" : "play"
                        onClicked: {
                            if (timerPage.pomodoro) {
                                if (TimerService.pomodoroState === "running")
                                    TimerService.pausePomodoro();
                                else
                                    TimerService.startPomodoro();
                            } else if (TimerService.timerState === "running") {
                                TimerService.pauseTimer();
                            } else {
                                TimerService.startTimer();
                            }
                        }
                    }

                    ControlCenterSmallButton {
                        anchors.verticalCenter: parent.verticalCenter
                        host: timerPage.host
                        label: "Reset"
                        iconName: "rotate-ccw"
                        onClicked: timerPage.pomodoro ? TimerService.resetPomodoro() : TimerService.resetTimer()
                    }

                    ControlCenterSmallButton {
                        anchors.verticalCenter: parent.verticalCenter
                        host: timerPage.host
                        width: Tokens.space6 * 2
                        label: "+1m"
                        accessibleName: "Add one minute"
                        onClicked: timerPage.pomodoro ? TimerService.adjustPomodoroDuration(1) : TimerService.adjustTimerDuration(1)
                    }
                }

                Item {
                    id: timerFooter

                    width: parent.width
                    height: Tokens.space4
                    anchors.bottom: parent.bottom

                    StatReadout {
                        anchors.left: parent.left
                        caption: "Elapsed"
                        value: TimerService.formatTime(timerPage.elapsedSeconds)
                    }

                    StatReadout {
                        anchors.right: parent.right
                        caption: "Ends at"
                        value: timerPage.countdownState === "running" && timerPage.deadline > 0
                            ? Qt.formatTime(new Date(timerPage.deadline), "HH:mm") : "—"
                    }
                }
            }
        }

        Column {
            id: timerSideColumn

            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Tokens.timerSidebarWidth
            spacing: Tokens.space3

            ControlCenterCard {
                width: parent.width
                height: timerPage.presetsCardHeight
                host: timerPage.host

                Column {
                    anchors.fill: parent
                    anchors.margins: Tokens.padCard
                    spacing: Tokens.space2

                    ControlCenterSectionLabel {
                        width: parent.width
                        host: timerPage.host
                        label: "Quick set"
                    }

                    Row {
                        id: presets

                        width: parent.width
                        spacing: Tokens.space2

                        Repeater {
                            model: [5, 15, 25, 45]

                            PresetButton {
                                required property int modelData

                                width: (presets.width - presets.spacing * 3) / 4
                                label: modelData + "m"
                                selected: !timerPage.pomodoro && TimerService.timerDurationSeconds === modelData * TimerService.secondsPerMinute
                                onClicked: {
                                    // A running countdown restarts with the new length.
                                    if (TimerService.timerState === "running")
                                        TimerService.restartWithPreset(modelData);
                                    else
                                        TimerService.setTimerPreset(modelData);
                                    timerPage.selectedMode = "timer";
                                }
                            }
                        }
                    }
                }
            }

            ControlCenterCard {
                width: parent.width
                height: timerPage.flowCardHeight
                host: timerPage.host

                Item {
                    anchors.fill: parent
                    anchors.margins: Tokens.padCard

                    Item {
                        id: flowHeader

                        width: parent.width
                        height: Tokens.space4

                        ControlCenterSectionLabel {
                            anchors.left: parent.left
                            anchors.right: sessionPills.left
                            anchors.rightMargin: Tokens.space2
                            anchors.verticalCenter: parent.verticalCenter
                            host: timerPage.host
                            label: timerPage.pomodoro ? "Flow cycle" : "Timing"
                            countText: timerPage.pomodoro
                                ? String(timerPage.completedSessions).padStart(TimerService.timerTimeDigits, "0")
                                    + " / " + String(TimerService.pomodoroCycleSessions).padStart(TimerService.timerTimeDigits, "0")
                                : ""
                        }

                        Row {
                            id: sessionPills

                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Tokens.space2
                            visible: timerPage.pomodoro

                            Repeater {
                                model: timerPage.pomodoro ? TimerService.pomodoroCycleSessions : 0

                                Rectangle {
                                    required property int index
                                    readonly property bool done: index < timerPage.completedSessions
                                    readonly property bool current: !done && index + 1 === timerPage.currentSession

                                    width: Tokens.space4
                                    height: width
                                    radius: Tokens.radiusChip
                                    color: done ? timerPage.host.panelActiveFillColor : "transparent"
                                    border.width: Tokens.borderThin
                                    border.color: current ? timerPage.phaseColor : timerPage.host.softBorderColor

                                    Text {
                                        anchors.centerIn: parent
                                        text: parent.done ? "✓" : parent.index + 1
                                        color: parent.done ? timerPage.host.accentColor : parent.current ? timerPage.phaseColor : timerPage.host.faintTextColor
                                        font.family: timerPage.host.textFamily
                                        font.pixelSize: Tokens.textCaption
                                        font.features: { "tnum": 1 }
                                    }
                                }
                            }
                        }
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: flowHeader.bottom
                        anchors.topMargin: Tokens.space2
                        spacing: Tokens.space1

                        ValueRow {
                            width: parent.width
                            label: timerPage.pomodoro ? "Focus" : "Duration"
                            value: timerPage.pomodoro ? TimerService.pomodoroFocusSeconds / TimerService.secondsPerMinute + " min"
                                : TimerService.formatDuration(timerPage.durationSeconds).toLowerCase()
                            labelColor: timerPage.pomodoro ? timerPage.host.secondaryAccentColor : timerPage.host.mutedTextColor
                        }

                        ValueRow {
                            width: parent.width
                            label: timerPage.pomodoro ? "Short break" : "Remaining"
                            value: timerPage.pomodoro ? String(TimerService.pomodoroShortBreakSeconds / TimerService.secondsPerMinute).padStart(TimerService.timerTimeDigits, "0") + " min"
                                : TimerService.formatTime(timerPage.remainingSeconds)
                            labelColor: timerPage.pomodoro ? timerPage.host.tertiaryAccentColor : timerPage.host.mutedTextColor
                        }

                        ValueRow {
                            width: parent.width
                            visible: timerPage.pomodoro
                            label: "Long break / every " + TimerService.pomodoroCycleSessions
                            value: TimerService.pomodoroLongBreakSeconds / TimerService.secondsPerMinute + " min"
                            labelColor: timerPage.host.tertiaryAccentColor
                        }
                    }
                }
            }

            ControlCenterCard {
                width: parent.width
                // Takes whatever the fixed slots leave, sharing the main card's baseline.
                height: timerSideColumn.height - timerPage.presetsCardHeight - timerPage.flowCardHeight - timerSideColumn.spacing * 2
                host: timerPage.host

                Item {
                    anchors.fill: parent
                    anchors.margins: Tokens.padCard

                    ControlCenterSectionLabel {
                        id: todayLabel

                        width: parent.width
                        host: timerPage.host
                        label: "Today"
                    }

                    Row {
                        id: alarmChoices

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        spacing: Tokens.space1

                        Repeater {
                            model: [
                                { id: "bell", name: "Bell" },
                                { id: "chime", name: "Chime" },
                                { id: "alarm", name: "Alarm" },
                                { id: "off", name: "Off" }
                            ]

                            ControlCenterSmallButton {
                                required property var modelData

                                width: (alarmChoices.width - alarmChoices.spacing * 3) / 4
                                host: timerPage.host
                                label: modelData.name
                                accessibleName: "Alarm sound: " + modelData.name
                                selected: Preferences.timerAlarmSound === modelData.id
                                onClicked: {
                                    Preferences.timerAlarmSound = modelData.id;
                                    if (modelData.id !== "off")
                                        SoundService.preview("timer-" + modelData.id);
                                }
                            }
                        }
                    }

                    Item {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: todayLabel.bottom
                        anchors.bottom: alarmChoices.top

                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width

                            TodayStat {
                                width: parent.width / 2
                                caption: "Sessions"
                                value: String(TimerService.todaySessions)
                            }

                            TodayStat {
                                width: parent.width / 2
                                caption: "Focus time"
                                value: TimerService.formatFocusTime(TimerService.todayFocusSeconds)
                            }
                        }
                    }
                }
            }
        }
    }
}

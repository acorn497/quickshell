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
    readonly property color activeTimerColor: countdownState === "paused" ? host.mutedTextColor
        : breakPhase ? host.secondaryAccentColor : host.accentColor
    // A completed cycle stays visible through its long break, then wraps.
    readonly property int completedSessions: TimerService.pomodoroPhase === "longBreak"
        ? TimerService.pomodoroCycleSessions : TimerService.pomodoroCompletedSessions % TimerService.pomodoroCycleSessions
    readonly property int currentSession: Math.min(completedSessions + 1, TimerService.pomodoroCycleSessions)
    readonly property int cycleDurationSeconds: TimerService.pomodoroCycleSessions * TimerService.pomodoroFocusSeconds
        + (TimerService.pomodoroCycleSessions - 1) * TimerService.pomodoroShortBreakSeconds + TimerService.pomodoroLongBreakSeconds

    onVisibleChanged: {
        if (visible && TimerService.active)
            selectedMode = TimerService.activeMode;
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
                            ? "SESSION " + String(timerPage.currentSession).padStart(TimerService.timerTimeDigits, "0")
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
                            text: timerPage.pomodoro ? TimerService.phaseName(TimerService.pomodoroPhase) : "COUNTDOWN"
                            color: timerPage.activeTimerColor
                            font.family: timerPage.host.textFamily
                            font.pixelSize: Tokens.textCaption
                            font.weight: Tokens.weightTitle
                            font.letterSpacing: Tokens.sectionLetterSpacing
                            horizontalAlignment: Text.AlignHCenter
                        }

                        Text {
                            width: parent.width
                            text: TimerService.formatTime(timerPage.remainingSeconds)
                            color: timerPage.host.textColor
                            font.family: timerPage.host.monoFamily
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
                        width: Tokens.tileSmall
                        label: "−"
                        accessibleName: "Subtract one minute"
                        outlined: false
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
                        width: Tokens.tileSmall
                        label: "+"
                        accessibleName: "Add one minute"
                        outlined: false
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
                        caption: "ELAPSED"
                        value: TimerService.formatTime(timerPage.elapsedSeconds)
                    }

                    StatReadout {
                        anchors.right: parent.right
                        caption: "ENDS AT"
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
                height: Tokens.timerPresetsHeight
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

                    Grid {
                        id: presets

                        width: parent.width
                        columns: 2
                        spacing: Tokens.space2

                        Repeater {
                            model: [5, 15, 25, 45]

                            ControlCenterSmallButton {
                                required property int modelData

                                width: (presets.width - presets.spacing) / presets.columns
                                host: timerPage.host
                                label: modelData + " min"
                                monospace: true
                                selected: !timerPage.pomodoro && TimerService.timerDurationSeconds === modelData * TimerService.secondsPerMinute
                                enabled: TimerService.timerState !== "running"
                                onClicked: {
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
                height: Tokens.timerCycleHeight
                host: timerPage.host

                Column {
                    anchors.fill: parent
                    anchors.margins: Tokens.padCard
                    spacing: Tokens.space2

                    Item {
                        width: parent.width
                        height: Tokens.space4

                        ControlCenterSectionLabel {
                            anchors.left: parent.left
                            anchors.right: cycleIcon.left
                            anchors.rightMargin: Tokens.space2
                            host: timerPage.host
                            label: timerPage.pomodoro ? "Flow cycle" : "Timing"
                        }

                        SvgIcon {
                            id: cycleIcon

                            anchors.right: parent.right
                            iconName: "timer"
                            iconSize: Tokens.iconSmall
                            iconColor: timerPage.host.faintTextColor
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: Tokens.space1

                        ValueRow {
                            width: parent.width
                            label: timerPage.pomodoro ? "Focus" : "Duration"
                            value: timerPage.pomodoro ? TimerService.pomodoroFocusSeconds / TimerService.secondsPerMinute + " min"
                                : TimerService.formatDuration(timerPage.durationSeconds).toLowerCase()
                            labelColor: timerPage.pomodoro ? timerPage.host.accentColor : timerPage.host.mutedTextColor
                        }

                        ValueRow {
                            width: parent.width
                            label: timerPage.pomodoro ? "Short break" : "Elapsed"
                            value: timerPage.pomodoro ? String(TimerService.pomodoroShortBreakSeconds / TimerService.secondsPerMinute).padStart(TimerService.timerTimeDigits, "0") + " min"
                                : TimerService.formatTime(timerPage.elapsedSeconds)
                            labelColor: timerPage.pomodoro ? timerPage.host.secondaryAccentColor : timerPage.host.mutedTextColor
                        }

                        ValueRow {
                            width: parent.width
                            label: timerPage.pomodoro ? "Long break / every " + TimerService.pomodoroCycleSessions : "Remaining"
                            value: timerPage.pomodoro ? TimerService.pomodoroLongBreakSeconds / TimerService.secondsPerMinute + " min"
                                : TimerService.formatTime(timerPage.remainingSeconds)
                            labelColor: timerPage.pomodoro ? timerPage.host.secondaryAccentColor : timerPage.host.mutedTextColor
                        }
                    }
                }
            }

            ControlCenterCard {
                width: parent.width
                // The final slot absorbs header rounding to share the main card's baseline.
                height: timerSideColumn.height - Tokens.timerPresetsHeight - Tokens.timerCycleHeight - timerSideColumn.spacing * 2
                host: timerPage.host

                Item {
                    anchors.fill: parent
                    anchors.margins: Tokens.padCard

                    Item {
                        id: sessionsHeader

                        width: parent.width
                        height: Tokens.space5

                        ControlCenterSectionLabel {
                            anchors.left: parent.left
                            anchors.right: sessionPills.left
                            anchors.rightMargin: Tokens.space2
                            anchors.verticalCenter: parent.verticalCenter
                            host: timerPage.host
                            label: timerPage.pomodoro ? "Sessions" : "Progress"
                            countText: timerPage.pomodoro ? "" : Math.round(timerPage.activeProgress * 100) + "%"
                        }

                        Row {
                            id: sessionPills

                            anchors.right: parent.right
                            spacing: Tokens.space2
                            visible: timerPage.pomodoro

                            Repeater {
                                model: timerPage.pomodoro ? TimerService.pomodoroCycleSessions : 0

                                Rectangle {
                                    required property int index
                                    readonly property bool done: index < timerPage.completedSessions
                                    readonly property bool current: !done && index + 1 === timerPage.currentSession

                                    width: Tokens.space5
                                    height: width
                                    radius: Tokens.radiusChip
                                    color: done ? timerPage.host.panelActiveFillColor : "transparent"
                                    border.width: Tokens.borderThin
                                    border.color: current ? timerPage.activeTimerColor : timerPage.host.softBorderColor

                                    Text {
                                        anchors.centerIn: parent
                                        text: parent.done ? "✓" : parent.index + 1
                                        color: parent.done ? timerPage.host.accentColor : parent.current ? timerPage.activeTimerColor : timerPage.host.faintTextColor
                                        font.family: timerPage.host.monoFamily
                                        font.pixelSize: Tokens.textCaption
                                        font.features: { "tnum": 1 }
                                    }
                                }
                            }
                        }
                    }

                    Row {
                        id: cycleProgress

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: sessionsHeader.bottom
                        anchors.topMargin: Tokens.space3
                        height: Tokens.space1
                        spacing: Tokens.space1
                        visible: timerPage.pomodoro

                        Repeater {
                            model: TimerService.pomodoroCycleSessions * 2

                            Rectangle {
                                required property int index
                                readonly property bool rest: index % 2 === 1
                                readonly property int session: Math.floor(index / 2)
                                readonly property int phaseSeconds: !rest ? TimerService.pomodoroFocusSeconds
                                    : session === TimerService.pomodoroCycleSessions - 1 ? TimerService.pomodoroLongBreakSeconds : TimerService.pomodoroShortBreakSeconds
                                readonly property bool complete: !rest ? session < timerPage.completedSessions
                                    : session < timerPage.completedSessions - (timerPage.breakPhase ? 1 : 0)
                                readonly property bool current: rest ? timerPage.breakPhase && session === timerPage.completedSessions - 1
                                    : !timerPage.breakPhase && session === timerPage.completedSessions

                                width: (cycleProgress.width - cycleProgress.spacing * (TimerService.pomodoroCycleSessions * 2 - 1)) * phaseSeconds / timerPage.cycleDurationSeconds
                                height: parent.height
                                radius: height / 2
                                color: timerPage.host.softBorderColor

                                Rectangle {
                                    width: parent.width * (parent.complete ? 1 : parent.current ? timerPage.activeProgress : 0)
                                    height: parent.height
                                    radius: parent.radius
                                    color: parent.rest ? timerPage.host.secondaryAccentColor : timerPage.countdownState === "paused" && parent.current ? timerPage.host.mutedTextColor : timerPage.host.accentColor
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: sessionsHeader.bottom
                        anchors.topMargin: Tokens.space3
                        height: Tokens.space1
                        radius: height / 2
                        visible: !timerPage.pomodoro
                        color: timerPage.host.softBorderColor

                        Rectangle {
                            width: parent.width * timerPage.activeProgress
                            height: parent.height
                            radius: parent.radius
                            color: timerPage.activeTimerColor
                        }
                    }

                    ValueRow {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        label: timerPage.pomodoro ? "COMPLETED" : "ELAPSED"
                        value: timerPage.pomodoro ? String(timerPage.completedSessions).padStart(TimerService.timerTimeDigits, "0")
                            + " / " + String(TimerService.pomodoroCycleSessions).padStart(TimerService.timerTimeDigits, "0")
                            : TimerService.formatTime(timerPage.elapsedSeconds)
                        labelColor: timerPage.host.faintTextColor
                        valueColor: timerPage.host.faintTextColor
                    }
                }
            }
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
            font.family: timerPage.host.monoFamily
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
            font.family: timerPage.host.monoFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
        }
    }
}

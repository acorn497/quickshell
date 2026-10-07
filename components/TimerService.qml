pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: timerService

    readonly property int secondsPerMinute: 60
    readonly property int millisecondsPerSecond: 1000
    readonly property int timerDefaultSeconds: 10 * secondsPerMinute
    readonly property int timerMaximumSeconds: 99 * secondsPerMinute
    readonly property int timerTimeDigits: 2
    readonly property int timerTickInterval: 200
    readonly property int pomodoroFocusSeconds: 25 * secondsPerMinute
    readonly property int pomodoroShortBreakSeconds: 5 * secondsPerMinute
    readonly property int pomodoroLongBreakSeconds: 15 * secondsPerMinute
    readonly property int pomodoroCycleSessions: 4

    // When both countdowns are active, expose the last one started/resumed.
    property string selectedMode: "timer"

    property int timerDurationSeconds: timerDefaultSeconds
    property int timerRemainingSeconds: timerDefaultSeconds
    property real timerDeadline: 0
    property string timerState: "idle"

    property string pomodoroPhase: "focus"
    property int pomodoroCompletedSessions: 0
    property int pomodoroRemainingSeconds: pomodoroFocusSeconds
    property real pomodoroDeadline: 0
    property string pomodoroState: "idle"
    property int pomodoroDurationAdjustmentSeconds: 0

    readonly property int pomodoroDurationSeconds: phaseDuration(pomodoroPhase) + pomodoroDurationAdjustmentSeconds

    readonly property bool timerActive: timerState === "running" || timerState === "paused"
    readonly property bool pomodoroActive: pomodoroState === "running" || pomodoroState === "paused"
    readonly property bool active: timerActive || pomodoroActive
    readonly property string activeMode: timerActive && pomodoroActive ? selectedMode
        : pomodoroActive ? "pomodoro" : timerActive ? "timer" : selectedMode
    readonly property bool running: activeMode === "timer" ? timerState === "running" : pomodoroState === "running"
    // Integers only change on whole-second boundaries, despite the 200ms tick.
    readonly property int remainingSeconds: activeMode === "timer" ? timerRemainingSeconds : pomodoroRemainingSeconds
    readonly property int totalSeconds: activeMode === "timer" ? timerDurationSeconds : pomodoroDurationSeconds
    // Elapsed fraction: 0 at the start, 1 at completion.
    readonly property real progress: Math.max(0, Math.min(1, 1 - remainingSeconds / totalSeconds))
    readonly property string label: activeMode === "timer" ? "Timer" : phaseName(pomodoroPhase)

    function formatTime(totalSeconds) {
        const safeSeconds = Math.max(0, Math.floor(totalSeconds));
        return String(Math.floor(safeSeconds / secondsPerMinute)).padStart(timerTimeDigits, "0") + ":" + String(safeSeconds % secondsPerMinute).padStart(timerTimeDigits, "0");
    }

    function formatDuration(totalSeconds) {
        const minutes = Math.round(totalSeconds / secondsPerMinute);
        return minutes + " MIN";
    }

    function phaseDuration(phase) {
        if (phase === "shortBreak")
            return pomodoroShortBreakSeconds;
        if (phase === "longBreak")
            return pomodoroLongBreakSeconds;
        return pomodoroFocusSeconds;
    }

    function phaseName(phase) {
        if (phase === "shortBreak")
            return "SHORT BREAK";
        if (phase === "longBreak")
            return "LONG BREAK";
        return "FOCUS";
    }

    function notify(title, body) {
        Quickshell.execDetached(["/usr/bin/notify-send", "-a", "Quickshell", title, body]);
    }

    function adjustTimerDuration(minutes) {
        if (timerState === "running")
            updateCountdowns();

        const counting = timerState === "running" || timerState === "paused";
        const elapsed = counting ? timerDurationSeconds - timerRemainingSeconds : 0;
        const duration = Math.max(secondsPerMinute, elapsed + 1, Math.min(timerMaximumSeconds, timerDurationSeconds + minutes * secondsPerMinute));
        const delta = duration - timerDurationSeconds;
        timerDurationSeconds = duration;
        timerRemainingSeconds = counting ? timerRemainingSeconds + delta : duration;
        if (timerState === "running")
            timerDeadline += delta * millisecondsPerSecond;
        else if (!counting) {
            timerDeadline = 0;
            timerState = "idle";
        }
    }

    // Adjust only this phase; the configured 25/5/15 cycle stays intact.
    function adjustPomodoroDuration(minutes) {
        if (pomodoroState === "running")
            updateCountdowns();

        const elapsed = pomodoroDurationSeconds - pomodoroRemainingSeconds;
        const duration = Math.max(secondsPerMinute, elapsed + 1, Math.min(timerMaximumSeconds, pomodoroDurationSeconds + minutes * secondsPerMinute));
        const delta = duration - pomodoroDurationSeconds;
        pomodoroDurationAdjustmentSeconds += delta;
        pomodoroRemainingSeconds += delta;
        if (pomodoroState === "running")
            pomodoroDeadline += delta * millisecondsPerSecond;
    }

    function setTimerPreset(minutes) {
        if (timerState === "running")
            return;

        timerDurationSeconds = minutes * secondsPerMinute;
        timerRemainingSeconds = timerDurationSeconds;
        timerDeadline = 0;
        timerState = "idle";
    }

    function startTimer() {
        if (timerState === "running")
            return;
        if (timerState === "finished" || timerRemainingSeconds <= 0)
            timerRemainingSeconds = timerDurationSeconds;

        selectedMode = "timer";
        timerDeadline = Date.now() + timerRemainingSeconds * millisecondsPerSecond;
        timerState = "running";
    }

    function pauseTimer() {
        timerRemainingSeconds = Math.max(0, Math.ceil((timerDeadline - Date.now()) / millisecondsPerSecond));
        if (timerRemainingSeconds <= 0) {
            finishTimer();
            return;
        }

        timerState = "paused";
    }

    function resetTimer() {
        timerRemainingSeconds = timerDurationSeconds;
        timerDeadline = 0;
        timerState = "idle";
    }

    function finishTimer() {
        timerRemainingSeconds = 0;
        timerState = "finished";
        notify("Timer finished", "Your " + formatDuration(timerDurationSeconds).toLowerCase() + " countdown is complete.");
    }

    function startPomodoro() {
        if (pomodoroState === "running")
            return;
        if (pomodoroRemainingSeconds <= 0)
            pomodoroRemainingSeconds = pomodoroDurationSeconds;

        selectedMode = "pomodoro";
        pomodoroDeadline = Date.now() + pomodoroRemainingSeconds * millisecondsPerSecond;
        pomodoroState = "running";
    }

    function pausePomodoro() {
        const now = Date.now();
        while (pomodoroState === "running" && pomodoroDeadline > 0 && pomodoroDeadline <= now)
            finishPomodoroPhase(pomodoroDeadline);
        pomodoroRemainingSeconds = Math.max(0, Math.ceil((pomodoroDeadline - now) / millisecondsPerSecond));
        pomodoroState = "paused";
    }

    function resetPomodoro() {
        pomodoroDurationAdjustmentSeconds = 0;
        pomodoroPhase = "focus";
        pomodoroCompletedSessions = 0;
        pomodoroRemainingSeconds = phaseDuration("focus");
        pomodoroDeadline = 0;
        pomodoroState = "idle";
    }

    function finishPomodoroPhase(completedAt) {
        const nextDeadline = Number.isFinite(completedAt) ? completedAt : pomodoroDeadline;
        pomodoroDurationAdjustmentSeconds = 0;
        if (pomodoroPhase === "focus") {
            pomodoroCompletedSessions++;
            pomodoroPhase = pomodoroCompletedSessions % pomodoroCycleSessions === 0 ? "longBreak" : "shortBreak";
            notify("Focus session complete", (pomodoroPhase === "longBreak" ? "Long" : "Short") + " break started. Your timer is still running.");
        } else {
            pomodoroPhase = "focus";
            notify("Break complete", "Your next focus session has started. Timer is still running.");
        }

        pomodoroRemainingSeconds = phaseDuration(pomodoroPhase);
        pomodoroDeadline = nextDeadline + pomodoroRemainingSeconds * millisecondsPerSecond;
        pomodoroRemainingSeconds = Math.max(0, Math.ceil((pomodoroDeadline - Date.now()) / millisecondsPerSecond));
        pomodoroState = "running";
    }

    function updateCountdowns() {
        const now = Date.now();
        if (timerState === "running") {
            timerRemainingSeconds = Math.max(0, Math.ceil((timerDeadline - now) / millisecondsPerSecond));
            if (timerRemainingSeconds === 0)
                finishTimer();
        }

        if (pomodoroState === "running") {
            pomodoroRemainingSeconds = Math.max(0, Math.ceil((pomodoroDeadline - now) / millisecondsPerSecond));
            if (pomodoroRemainingSeconds === 0)
                finishPomodoroPhase(pomodoroDeadline);
        }
    }

    Timer {
        interval: timerTickInterval
        repeat: true
        running: timerService.timerState === "running" || timerService.pomodoroState === "running"
        triggeredOnStart: true
        onTriggered: timerService.updateCountdowns()
    }
}

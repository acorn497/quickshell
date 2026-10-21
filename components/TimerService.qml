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

    // Local date the Today stats count for; the minute tick below keeps it
    // current so the readouts reset at midnight while the shell runs.
    property string todayKey: dateKey()
    readonly property bool statsCurrent: Preferences.timerStatsDate === todayKey
    readonly property int todaySessions: statsCurrent ? Preferences.timerStatsSessions : 0
    readonly property int todayFocusSeconds: statsCurrent ? Preferences.timerStatsFocusSeconds : 0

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

    // "1h 40m" / "25m" / "0m"; whole minutes, rounded down.
    function formatFocusTime(totalSeconds) {
        const minutes = Math.floor(Math.max(0, totalSeconds) / secondsPerMinute);
        const hours = Math.floor(minutes / 60);
        return hours > 0 ? hours + "h " + (minutes % 60) + "m" : minutes + "m";
    }

    function dateKey() {
        return Qt.formatDate(new Date(), "yyyy-MM-dd");
    }

    function recordFocusSession(seconds) {
        todayKey = dateKey();
        const sessions = todaySessions;
        const focusSeconds = todayFocusSeconds;
        Preferences.timerStatsDate = todayKey;
        Preferences.timerStatsSessions = sessions + 1;
        Preferences.timerStatsFocusSeconds = focusSeconds + Math.max(0, seconds);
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
            return "Short break";
        if (phase === "longBreak")
            return "Long break";
        return "Focus";
    }

    // The timer sound replaces the notification sound; with the alarm off the
    // notification keeps its own.
    function notify(title, body) {
        const args = ["/usr/bin/notify-send", "-a", "Quickshell"];
        if (Preferences.timerAlarmSound !== "off")
            args.push("-h", "boolean:suppress-sound:true");
        args.push(title, body);
        Quickshell.execDetached(args);
    }

    function playAlarm() {
        if (Preferences.timerAlarmSound !== "off")
            SoundService.play("timer-" + Preferences.timerAlarmSound);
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

    // Unlike setTimerPreset, also works on a running countdown: restarts it.
    function restartWithPreset(minutes) {
        timerDurationSeconds = minutes * secondsPerMinute;
        timerRemainingSeconds = timerDurationSeconds;
        timerDeadline = 0;
        timerState = "idle";
        startTimer();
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
        playAlarm();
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
        const finishedPhaseSeconds = pomodoroDurationSeconds;
        pomodoroDurationAdjustmentSeconds = 0;
        if (pomodoroPhase === "focus") {
            recordFocusSession(finishedPhaseSeconds);
            pomodoroCompletedSessions++;
            pomodoroPhase = pomodoroCompletedSessions % pomodoroCycleSessions === 0 ? "longBreak" : "shortBreak";
            notify("Focus session complete", (pomodoroPhase === "longBreak" ? "Long" : "Short") + " break started. Your timer is still running.");
        } else {
            pomodoroPhase = "focus";
            notify("Break complete", "Your next focus session has started. Timer is still running.");
        }

        playAlarm();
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
        interval: 60 * millisecondsPerSecond
        repeat: true
        running: true
        onTriggered: timerService.todayKey = timerService.dateKey()
    }

    Timer {
        interval: timerTickInterval
        repeat: true
        running: timerService.timerState === "running" || timerService.pomodoroState === "running"
        triggeredOnStart: true
        onTriggered: timerService.updateCountdowns()
    }
}

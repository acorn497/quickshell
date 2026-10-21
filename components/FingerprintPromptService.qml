pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Owns the fingerprint helper for the lifetime of the shell. The helper is
// kept separate from the view so requests can finish even when no prompt is open.
Singleton {
    id: root

    property bool suppressed: false
    property string _phase: "idle"
    property int _requestId: 0
    property string _command: ""
    property string _comm: ""
    property string _origin: ""
    property bool _trusted: false
    property int _timeoutMs: 0
    property int _triesLeft: 0
    property real _attemptStartedAt: 0
    property string _endReason: ""
    property string _hint: ""

    readonly property string phase: _phase
    readonly property int requestId: _requestId
    readonly property string command: _command
    readonly property string comm: _comm
    readonly property string origin: _origin
    readonly property bool trusted: _trusted
    readonly property int timeoutMs: _timeoutMs
    readonly property int triesLeft: _triesLeft
    readonly property real attemptStartedAt: _attemptStartedAt
    readonly property string endReason: _endReason
    readonly property string hint: _hint

    property bool _demoActive: false
    property string _demoScript: ""
    property int _demoId: 900000
    property int _demoStep: 0
    property bool _destroying: false

    function startHelper() {
        if (process.running) return;
        process.exec(["python3", Quickshell.shellDir + "/scripts/fingerprint-watch.py"]);
    }

    function endDemo() {
        demoTimer.stop();
        _demoActive = false;
    }

    function logEvent(message) {
        let detail = "[FingerprintPrompt] " + message.event + " id=" + message.id;
        if (message.event === "request") {
            const commandText = typeof message.command === "string" ? message.command : "";
            detail += " pid=" + (message.pid === null || typeof message.pid === "number" ? message.pid : "null")
                    + " comm=" + (typeof message.comm === "string" ? message.comm : "")
                    + " command=" + commandText.slice(0, 96)
                    + " origin=" + (typeof message.origin === "string" ? message.origin : "")
                    + " trusted=" + (message.trusted === true)
                    + " timeoutMs=" + message.timeoutMs
                    + " tries=" + message.tries
                    + " attempt=" + message.attempt;
        } else if (message.event === "resume") {
            detail += " attempt=" + message.attempt;
        } else if (message.event === "mismatch") {
            detail += " remaining=" + message.remaining;
        } else if (message.event === "hint") {
            detail += " status=" + message.status;
        } else if (message.event === "end") {
            detail += " reason=" + message.reason;
        }
        console.log(detail);
    }

    function handleEvent(message, fromHelper) {
        if (suppressed || !message || typeof message !== "object") return;
        if (typeof message.id !== "number" || !isFinite(message.id) || message.id < 0) return;
        const event = message.event;
        if (["request", "resume", "hint", "mismatch", "match", "end"].indexOf(event) < 0) return;
        if (event !== "request" && message.id !== _requestId) return;

        if (event === "request") {
            _hint = "";
            hintTimer.stop();
            if (fromHelper && _demoActive) endDemo();
        }
        logEvent(message);

        if (event === "request") {
            _requestId = message.id;
            _command = typeof message.command === "string" ? message.command : "";
            _comm = typeof message.comm === "string" ? message.comm : "";
            _origin = typeof message.origin === "string" ? message.origin : "";
            _trusted = message.trusted === true;
            _timeoutMs = typeof message.timeoutMs === "number" && isFinite(message.timeoutMs)
                    ? Math.max(0, message.timeoutMs) : 0;
            _triesLeft = typeof message.tries === "number" && isFinite(message.tries)
                    ? Math.max(0, message.tries) : 0;
            _attemptStartedAt = Date.now();
            _endReason = "";
            safetyTimer.stop();
            _phase = "waiting";
        } else {
            if (message.id !== _requestId) return;
            if (event === "resume") {
                _hint = "";
                hintTimer.stop();
                _attemptStartedAt = Date.now();
                _endReason = "";
                safetyTimer.stop();
                _phase = "waiting";
            } else if (event === "hint") {
                // Hints report a scan in progress and do not end the attempt.
                _hint = typeof message.status === "string" ? message.status : "";
                hintTimer.restart();
                _phase = "waiting";
            } else if (event === "mismatch") {
                _hint = "";
                hintTimer.stop();
                _triesLeft = typeof message.remaining === "number" && isFinite(message.remaining)
                        ? Math.max(0, message.remaining) : 0;
                safetyTimer.stop();
                _phase = "mismatch";
            } else if (event === "match") {
                _hint = "";
                hintTimer.stop();
                _endReason = "";
                _phase = "match";
                safetyTimer.restart();
            } else if (event === "end") {
                _hint = "";
                hintTimer.stop();
                _endReason = ["timeout", "exhausted", "cancelled", "error"].indexOf(message.reason) >= 0
                        ? message.reason : "error";
                _phase = "ended";
                safetyTimer.restart();
            }
        }
    }

    function parseLine(line) {
        let message;
        try { message = JSON.parse(line); } catch (_) { return; }
        handleEvent(message, true);
    }

    function cancel() {
        if (_demoActive) {
            endDemo();
            handleEvent({ event: "end", id: _requestId, reason: "cancelled" }, false);
            return;
        }
        if ((_phase === "waiting" || _phase === "mismatch") && process.running)
            process.write("cancel " + _requestId + "\n");
    }

    function acknowledge(id) {
        if (id !== _requestId || (_phase !== "match" && _phase !== "ended")) return;
        safetyTimer.stop();
        _phase = "idle";
    }

    function demo(script) {
        if (suppressed) return;
        endDemo();
        _demoScript = typeof script === "string" && script.length > 0 ? script : "match";
        _demoId += 1;
        _demoActive = true;
        _demoStep = 0;
        playDemoStep();
    }

    function playDemoStep() {
        if (!_demoActive || suppressed) return;
        if (_demoStep === 0) {
            let request = {
                event: "request",
                id: _demoId,
                pid: 1234,
                comm: "sudo",
                command: "sudo pacman -Syu",
                origin: "kitty · pts/3",
                trusted: true,
                timeoutMs: 5000,
                tries: 3,
                attempt: 1
            };
            if (_demoScript === "unknown") {
                request.pid = null;
                request.comm = "python3";
                request.trusted = false;
                request.command = "python3 /tmp/x.py";
                request.origin = "";
            }
            handleEvent(request, false);
            _demoStep = 1;
            demoTimer.interval = _demoScript === "timeout" ? 5000
                    : _demoScript === "unknown" ? 2500
                    : _demoScript === "mismatch" ? 1500
                    : _demoScript === "match" ? 1200 : 1800;
            demoTimer.restart();
            return;
        }

        if (_demoScript === "match" && _demoStep === 1) {
            handleEvent({ event: "hint", id: _demoId, status: "verify-finger-not-centered" }, false);
            _demoStep = 2;
            demoTimer.interval = 1500;
            demoTimer.restart();
        } else if (_demoScript === "mismatch" && _demoStep === 1) {
            handleEvent({ event: "mismatch", id: _demoId, remaining: 2 }, false);
            _demoStep = 2;
            demoTimer.interval = 900;
            demoTimer.restart();
        } else if (_demoScript === "mismatch" && _demoStep === 2) {
            handleEvent({ event: "resume", id: _demoId, attempt: 2 }, false);
            _demoStep = 3;
            demoTimer.interval = 1500;
            demoTimer.restart();
        } else {
            const terminal = _demoScript === "timeout"
                    ? { event: "end", id: _demoId, reason: "timeout" }
                    : _demoScript === "unknown"
                    ? { event: "end", id: _demoId, reason: "cancelled" }
                    : { event: "match", id: _demoId };
            endDemo();
            handleEvent(terminal, false);
        }
    }

    onSuppressedChanged: {
        if (suppressed) {
            endDemo();
            safetyTimer.stop();
            _hint = "";
            hintTimer.stop();
            _phase = "idle";
        }
    }

    Component.onCompleted: startHelper()
    Component.onDestruction: {
        _destroying = true;
        restartTimer.stop();
        stopTimer.stop();
        safetyTimer.stop();
        hintTimer.stop();
        demoTimer.stop();
        if (process.running) {
            process.signal(15);
            stopTimer.restart();
        }
    }

    Timer {
        id: restartTimer
        interval: 5000
        repeat: false
        onTriggered: root.startHelper()
    }

    Timer {
        id: stopTimer
        interval: 2000
        repeat: false
        onTriggered: { if (process.running) process.signal(9); }
    }

    Timer {
        id: safetyTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (root._phase === "match" || root._phase === "ended")
                root._phase = "idle";
        }
    }

    Timer {
        id: hintTimer
        interval: 3000
        repeat: false
        onTriggered: root._hint = ""
    }

    Timer {
        id: demoTimer
        interval: 0
        repeat: false
        onTriggered: root.playDemoStep()
    }

    Process {
        id: process
        stdinEnabled: true
        stdout: SplitParser { onRead: data => root.parseLine(data) }
        stderr: SplitParser { onRead: data => console.log("[FingerprintPrompt] " + data) }
        onExited: {
            stopTimer.stop();
            if (root._phase === "waiting" || root._phase === "mismatch")
                root.handleEvent({ event: "end", id: root._requestId, reason: "error" }, false);
            if (!root._destroying) restartTimer.restart();
        }
    }
}

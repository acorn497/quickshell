pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool running: false
    readonly property bool busy: actionProcess.running
    property string message: ""
    property bool watching: false
    property int previousWindowWidth: 0
    property int previousWindowHeight: 0
    property string lastOrientationMove: ""
    onRunningChanged: {
        if (!running) {
            previousWindowWidth = 0;
            previousWindowHeight = 0;
            lastOrientationMove = "";
        }
    }
    readonly property string statusText: busy ? (running ? "Stopping…" : "Starting…")
        : running ? "Mirroring" : message.length > 0 ? message : "Off"
    readonly property string scriptPath: Quickshell.shellDir + "/scripts/phone-mirror.sh"

    function refresh() {
        if (statusProcess.running || actionProcess.running)
            return;
        statusProcess.exec([scriptPath, "status", "--records"]);
    }

    function toggle() {
        if (busy)
            return;
        messageTimer.stop();
        actionProcess.exec([scriptPath, running ? "stop" : "start", "--records"]);
    }

    function refreshWindow() {
        if (!running || windowProcess.running)
            return;
        windowProcess.exec(["/usr/bin/sh", "-c", "hyprctl -j clients; printf '\\036'; hyprctl -j monitors"]);
    }

    function parseWindowSnapshot(rawText) {
        const parts = String(rawText || "").split("\u001e");
        if (parts.length !== 2)
            return;

        try {
            const clients = JSON.parse(parts[0]);
            const monitors = JSON.parse(parts[1]);
            if (!Array.isArray(clients) || !Array.isArray(monitors))
                return;

            const client = clients.find(item => item && item["class"] === "scrcpy" && item.title === "Galaxy S24");
            if (!client || !Array.isArray(client.at) || !Array.isArray(client.size)) {
                previousWindowWidth = 0;
                previousWindowHeight = 0;
                lastOrientationMove = "";
                return;
            }

            const monitor = monitors.find(item => item && item.id === client.monitor);
            if (!monitor || !isFinite(monitor.x) || !isFinite(monitor.y)
                    || !isFinite(monitor.width) || !isFinite(monitor.height))
                return;

            const width = Number(client.size[0]);
            const height = Number(client.size[1]);
            if (!(width > 0 && height > 0))
                return;

            const rotated = previousWindowWidth > 0 && previousWindowHeight > 0
                && (width !== previousWindowWidth || height !== previousWindowHeight);
            const startsLandscape = previousWindowWidth === 0 && width > height;
            previousWindowWidth = width;
            previousWindowHeight = height;
            if (rotated || startsLandscape)
                moveToBottomRight(client, monitor, width, height);
        } catch (error) {
            // Keep the last valid rectangle if a compositor snapshot is partial.
        }
    }

    function moveToBottomRight(client, monitor, width, height) {
        const address = String(client.address || "");
        if (!/^0x[0-9a-f]+$/i.test(address))
            return;

        const x = Math.round(Number(monitor.x) + Number(monitor.width) - width - 20);
        const y = Math.round(Number(monitor.y) + Number(monitor.height) - height - 20);
        const key = address + ":" + width + "x" + height + ":" + x + "," + y;
        if (key === lastOrientationMove)
            return;
        lastOrientationMove = key;
        moveWindowProcess.exec(["hyprctl", "dispatch", "hl.dsp.window.move({ x = \"" + x + "\", y = \"" + y + "\", window = \"address:" + address + "\" })"]);
    }

    Component.onCompleted: refresh()

    function parseStatus(rawText) {
        const lines = rawText.split("\n");
        if (lines.length > 0 && lines[lines.length - 1] === "")
            lines.pop();
        // RUNNING and SERIAL come first; later records (SCREEN_OFF) are
        // optional so an older script keeps working.
        if (lines.length < 2 || lines.length > 3 || !["RUNNING\tyes", "RUNNING\tno"].includes(lines[0])
                || !lines[1].startsWith("SERIAL\t")
                || (lines.length === 3 && !lines[2].startsWith("SCREEN_OFF\t")))
            return;
        running = lines[0] === "RUNNING\tyes";
    }

    function handleAction(rawText) {
        const lines = rawText.split("\n");
        if (lines.length && lines[lines.length - 1] === "")
            lines.pop();
        if (lines.length !== 1) {
            refresh();
            return;
        }
        const parts = lines[0].split("\t");
        if (parts.length < 2 || !["OK", "FAIL"].includes(parts[0])) {
            refresh();
            return;
        }
        if (parts[0] === "FAIL") {
            const text = parts.slice(1).join("\t");
            if (text.length > 0) {
                message = text;
                messageTimer.restart();
            }
        } else {
            messageTimer.stop();
            message = "";
        }
        refresh();
    }

    Timer {
        interval: 2000
        running: root.watching || root.running
        triggeredOnStart: true
        repeat: true
        onTriggered: root.refresh()
    }

    Timer {
        interval: 250
        running: root.running
        triggeredOnStart: true
        repeat: true
        onTriggered: root.refreshWindow()
    }

    Timer {
        id: messageTimer
        interval: 5000
        onTriggered: root.message = ""
    }

    Process {
        id: statusProcess
        command: [root.scriptPath, "status", "--records"]
        stdout: StdioCollector {
            onStreamFinished: root.parseStatus(text)
        }
    }

    Process {
        id: actionProcess
        command: [root.scriptPath]
        stdout: StdioCollector {
            onStreamFinished: root.handleAction(text)
        }
        onRunningChanged: {
            if (!running)
                root.refresh();
        }
    }

    Process {
        id: windowProcess
        command: ["/usr/bin/sh", "-c", "hyprctl -j clients; printf '\\036'; hyprctl -j monitors"]
        stdout: StdioCollector {
            onStreamFinished: root.parseWindowSnapshot(text)
        }
    }

    Process {
        id: moveWindowProcess
        command: ["hyprctl"]
    }
}

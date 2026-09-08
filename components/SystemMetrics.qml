pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Polled system metrics (CPU load/temp, memory/swap, brightness, uptime) for
// the control center. Everything is driven off one 1s Timer gated by
// `active`; nothing here reads a file or spawns a process while it's false,
// so leaving the control center closed costs nothing.
//
// Usage from any file: `SystemMetrics.cpuLoad`, `SystemMetrics.active = true`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    property bool active: false

    readonly property int pollIntervalMs: 1000

    property string uptimeText: ""
    property string userName: ""

    property real cpuLoad: 0
    property real cpuTemp: 0
    // Reflects whether the "Package id 0" coretemp sensor was found, not
    // whether /proc/stat could be read (that basically never fails).
    property bool cpuAvailable: false

    property real memoryUsed: 0
    property bool memoryAvailable: false
    property real swapUsed: 0
    property bool swapAvailable: false

    // Absolute KiB values (as read from /proc/meminfo) for a possible
    // numeric readout alongside the 0..1 fractions above.
    property real memoryTotalKb: 0
    property real memoryUsedKb: 0
    property real swapTotalKb: 0
    property real swapUsedKb: 0

    property real brightness: 0
    property bool brightnessAvailable: false

    function setBrightness(fraction) {
        if (!root.brightnessAvailable || setBrightnessProcess.running)
            return;

        const clamped = Math.max(0, Math.min(1, fraction));
        const percent = Math.round(clamped * 100);
        // Optimistic update: brightnessctl is near-instant but the next
        // poll tick is up to pollIntervalMs away, which reads as lag on a
        // slider bound directly to this property.
        root.brightness = clamped;
        setBrightnessProcess.exec(["/usr/bin/brightnessctl", "-d", root.backlightDevice, "set", percent + "%"]);
    }

    // ---- Internal sampling state --------------------------------------
    // /proc/stat is a cumulative counter; load needs a delta between two
    // samples, so the first sample after (re)activation must not emit.
    property bool cpuStatSampled: false
    property real cpuPrevIdle: 0
    property real cpuPrevTotal: 0

    property bool hwmonDiscovered: false
    property bool backlightDiscovered: false
    property string backlightDevice: ""

    onActiveChanged: {
        if (!root.active)
            return;

        // hwmon indices and the backlight symlink are stable for the life
        // of the boot, so discovery only needs to run once, on first use.
        if (!root.hwmonDiscovered)
            hwmonDiscoveryProcess.exec(["/usr/bin/bash", "-lc", "for d in /sys/class/hwmon/*; do [ \"$(cat \"$d/name\" 2>/dev/null)\" = coretemp ] || continue; for lbl in \"$d\"/temp*_label; do [ -f \"$lbl\" ] || continue; [ \"$(cat \"$lbl\")\" = \"Package id 0\" ] || continue; printf '%s\\n' \"${lbl%_label}_input\"; exit 0; done; done; exit 1"]);

        if (!root.backlightDiscovered)
            backlightDiscoveryProcess.exec(["/usr/bin/bash", "-lc", "for d in /sys/class/backlight/*; do [ -d \"$d\" ] || continue; printf '%s\\n' \"$d\"; exit 0; done; exit 1"]);

        if (root.userName.length === 0)
            whoamiProcess.exec(["/usr/bin/whoami"]);
    }

    Component.onCompleted: {
        const envUser = Quickshell.env("USER");
        root.userName = envUser ? String(envUser) : "";
    }

    Timer {
        id: pollTimer

        interval: root.pollIntervalMs
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    function poll() {
        uptimeFile.reload();
        root.parseUptime(uptimeFile.text());

        statFile.reload();
        root.parseCpuStat(statFile.text());

        meminfoFile.reload();
        root.parseMeminfo(meminfoFile.text());

        if (cpuTempFile.path.length > 0) {
            cpuTempFile.reload();
            root.parseCpuTemp(cpuTempFile.text());
        }

        if (brightnessFile.path.length > 0 && maxBrightnessFile.path.length > 0) {
            brightnessFile.reload();
            maxBrightnessFile.reload();
            root.parseBrightness(brightnessFile.text(), maxBrightnessFile.text());
        }
    }

    function parseUptime(text) {
        const seconds = Number(text.trim().split(/\s+/)[0]);
        if (!isFinite(seconds))
            return;

        const totalMinutes = Math.floor(seconds / 60);
        const days = Math.floor(totalMinutes / 1440);
        const hours = Math.floor((totalMinutes % 1440) / 60);
        const minutes = totalMinutes % 60;
        root.uptimeText = days > 0 ? `up ${days}d ${hours}h ${minutes}m` : `up ${hours}h ${minutes}m`;
    }

    function parseCpuStat(text) {
        const line = text.split("\n").find(function(candidate) {
            return candidate.startsWith("cpu ");
        });
        if (!line)
            return;

        const parts = line.trim().split(/\s+/);
        if (parts.length < 8)
            return;

        const user = Number(parts[1]);
        const nice = Number(parts[2]);
        const system = Number(parts[3]);
        const idle = Number(parts[4]);
        const iowait = Number(parts[5]);
        const irq = Number(parts[6]);
        const softirq = Number(parts[7]);
        const steal = parts.length > 8 ? Number(parts[8]) : 0;
        const idleAll = idle + iowait;
        const total = user + nice + system + idleAll + irq + softirq + steal;

        if (root.cpuStatSampled) {
            const totalDelta = total - root.cpuPrevTotal;
            const idleDelta = idleAll - root.cpuPrevIdle;
            if (totalDelta > 0)
                root.cpuLoad = Math.max(0, Math.min(1, (totalDelta - idleDelta) / totalDelta));
        }

        root.cpuPrevTotal = total;
        root.cpuPrevIdle = idleAll;
        root.cpuStatSampled = true;
    }

    function parseMeminfo(text) {
        const fields = {};
        for (const line of text.split("\n")) {
            const match = line.match(/^(\w+):\s+(\d+)/);
            if (match)
                fields[match[1]] = Number(match[2]);
        }

        if (fields.MemTotal > 0 && fields.MemAvailable !== undefined) {
            root.memoryTotalKb = fields.MemTotal;
            root.memoryUsedKb = Math.max(0, fields.MemTotal - fields.MemAvailable);
            root.memoryUsed = Math.max(0, Math.min(1, 1 - fields.MemAvailable / fields.MemTotal));
            root.memoryAvailable = true;
        } else {
            root.memoryAvailable = false;
        }

        // A machine with no swap configured must not read as "0% swap
        // used" - that's a live, animatable value. It has to read as
        // unavailable instead, same as a sensor that failed to parse.
        if (fields.SwapTotal > 0 && fields.SwapFree !== undefined) {
            root.swapTotalKb = fields.SwapTotal;
            root.swapUsedKb = Math.max(0, fields.SwapTotal - fields.SwapFree);
            root.swapUsed = Math.max(0, Math.min(1, 1 - fields.SwapFree / fields.SwapTotal));
            root.swapAvailable = true;
        } else {
            root.swapAvailable = false;
        }
    }

    function parseCpuTemp(text) {
        const milliDegrees = Number(text.trim());
        if (!isFinite(milliDegrees)) {
            root.cpuAvailable = false;
            return;
        }

        root.cpuTemp = milliDegrees / 1000;
        root.cpuAvailable = true;
    }

    function parseBrightness(brightnessText, maxText) {
        const current = Number(brightnessText.trim());
        const max = Number(maxText.trim());
        if (!isFinite(current) || !isFinite(max) || max <= 0) {
            root.brightnessAvailable = false;
            return;
        }

        root.brightness = Math.max(0, Math.min(1, current / max));
        root.brightnessAvailable = true;
    }

    FileView {
        id: uptimeFile

        path: "/proc/uptime"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: statFile

        path: "/proc/stat"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: meminfoFile

        path: "/proc/meminfo"
        blockLoading: true
        printErrors: false
    }

    // path stays empty (and the file untouched) until hwmonDiscoveryProcess
    // resolves it.
    FileView {
        id: cpuTempFile

        blockLoading: true
        printErrors: false
    }

    // paths stay empty until backlightDiscoveryProcess resolves a device.
    FileView {
        id: brightnessFile

        blockLoading: true
        printErrors: false
    }

    FileView {
        id: maxBrightnessFile

        blockLoading: true
        printErrors: false
    }

    Process {
        id: hwmonDiscoveryProcess

        onExited: function(exitCode) {
            root.hwmonDiscovered = true;
            const path = hwmonDiscoveryStdout.text.trim();
            if (exitCode === 0 && path.length > 0) {
                cpuTempFile.path = path;
                cpuTempFile.reload();
                root.parseCpuTemp(cpuTempFile.text());
            } else {
                root.cpuAvailable = false;
            }
        }

        stdout: StdioCollector {
            id: hwmonDiscoveryStdout
            waitForEnd: true
        }
    }

    Process {
        id: backlightDiscoveryProcess

        onExited: function(exitCode) {
            root.backlightDiscovered = true;
            const devicePath = backlightDiscoveryStdout.text.trim();
            if (exitCode === 0 && devicePath.length > 0) {
                root.backlightDevice = devicePath.split("/").pop();
                brightnessFile.path = devicePath + "/brightness";
                maxBrightnessFile.path = devicePath + "/max_brightness";
                brightnessFile.reload();
                maxBrightnessFile.reload();
                root.parseBrightness(brightnessFile.text(), maxBrightnessFile.text());
            } else {
                root.brightnessAvailable = false;
            }
        }

        stdout: StdioCollector {
            id: backlightDiscoveryStdout
            waitForEnd: true
        }
    }

    Process {
        id: setBrightnessProcess
    }

    Process {
        id: whoamiProcess

        onExited: function(exitCode) {
            if (exitCode === 0)
                root.userName = whoamiStdout.text.trim();
        }

        stdout: StdioCollector {
            id: whoamiStdout
            waitForEnd: true
        }
    }
}

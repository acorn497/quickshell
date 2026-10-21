pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Polled system metrics (CPU load/temp, memory/swap, brightness, uptime,
// disk/network throughput) for the control center.
//
// Two cadences, both 1s. The instantaneous readouts are gated by `active` and
// touch nothing at all while the control center is closed. Disk and network
// throughput are the exception and sample continuously - see sampleThroughput
// below for why a graph cannot be gated the way a number can.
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
    // Battery power is sampled with the control-center metrics, not UPower.
    property real batteryPowerW: 0
    property bool batteryPowerAvailable: false
    property bool batteryPowerCharging: false
    property bool batteryPowerFull: false
    property bool batteryPowerGraceAvailable: false
    readonly property int batteryPowerGraceMs: 3000
    readonly property real microUnitPowerDivisor: 1000000000000
    property bool batteryDiscovered: false
    property string batteryDirectory: ""
    property real batteryPowerLastValidMs: 0

    // ---- Disk / network throughput -------------------------------------
    // Both are cumulative kernel counters, so a rate needs a delta between
    // two samples against the wall-clock gap between them - pollIntervalMs
    // is the timer's request, not what it actually delivered under load.
    property real diskReadBps: 0
    property real diskWriteBps: 0
    property bool diskIoAvailable: false

    // Root filesystem fill level. Polled far more slowly than the rest
    // (diskUsageIntervalMs): it moves in minutes, not seconds, and unlike
    // everything else here it costs a process spawn rather than a /proc read.
    property real diskUsed: 0
    property real diskTotalBytes: 0
    property real diskUsedBytes: 0
    property bool diskUsageAvailable: false

    property real netRxBps: 0
    property real netTxBps: 0
    property bool netAvailable: false
    // Interface currently holding the default route. Resolved every poll, not
    // once: it changes when a VPN comes up or a cable is plugged in.
    //
    // Summing every non-loopback interface instead would double-count - a VPN
    // tunnel's bytes are also carried by the physical link underneath it, and
    // docker bridges/veths would pile on top of that again. Whichever
    // interface holds the default route is the one logical egress.
    property string netInterface: ""

    // Rolling windows for the sparklines, oldest first. Values are raw
    // bytes/sec; scaling is the graph's business, not this singleton's.
    readonly property int historyLength: 48
    property var diskHistory: []
    property var netHistory: []

    function pushSample(history, value) {
        // Reassignment (not push) is what emits the change signal for a
        // `property var` holding an array.
        const next = history.length >= root.historyLength ? history.slice(history.length - root.historyLength + 1) : history.slice();
        next.push(value);
        return next;
    }

    function setBrightness(fraction) {
        if (!root.brightnessAvailable)
            return;

        const clamped = Math.max(0, Math.min(1, fraction));
        // Optimistic update: brightnessctl is near-instant but the next
        // poll tick is up to pollIntervalMs away, which reads as lag on a
        // slider bound directly to this property.
        root.brightness = clamped;

        // A drag emits faster than brightnessctl can be spawned (~7ms per
        // run, measured). Dropping the requests that arrive mid-flight is
        // fine - only the newest position matters - but dropping them
        // outright loses the *last* one, which is the position the pointer
        // was released at, so the panel settles somewhere the slider is no
        // longer pointing. Hold the newest instead and flush it on exit.
        if (setBrightnessProcess.running) {
            root.pendingBrightness = clamped;
            return;
        }

        root.writeBrightness(clamped);
    }

    function writeBrightness(fraction) {
        setBrightnessProcess.exec(["/usr/bin/brightnessctl", "-d", root.backlightDevice, "set", Math.round(fraction * 100) + "%"]);
    }

    function refreshBrightness() {
        if (brightnessFile.path.length === 0 || maxBrightnessFile.path.length === 0)
            return;

        brightnessFile.reload();
        maxBrightnessFile.reload();
        root.parseBrightness(brightnessFile.text(), maxBrightnessFile.text());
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
    // Newest position requested while a brightnessctl run is in flight, or
    // -1 for none. Also suppresses the poll's readback: sysfs still holds
    // the pre-drag value until the queued write lands, and letting that
    // overwrite `brightness` snaps the slider backwards mid-drag.
    property real pendingBrightness: -1

    property bool diskDeviceDiscovered: false
    // Whole-disk name (e.g. "nvme0n1"), not the root partition: partition
    // rows in /proc/diskstats miss I/O to other partitions on the same
    // device, and the gauge is meant to describe the drive.
    property string diskDevice: ""
    property bool diskStatSampled: false
    property real diskPrevReadSectors: 0
    property real diskPrevWriteSectors: 0
    property real diskPrevMs: 0

    property bool netStatSampled: false
    property real netPrevRxBytes: 0
    property real netPrevTxBytes: 0
    property real netPrevMs: 0
    property string netPrevInterface: ""

    readonly property int diskUsageIntervalMs: 30000
    // /proc/diskstats reports in 512-byte sectors regardless of the device's
    // own logical block size - the kernel normalises it.
    readonly property int diskSectorBytes: 512

    onActiveChanged: {
        if (!root.active)
            return;

        // hwmon indices and the backlight symlink are stable for the life
        // of the boot, so discovery only needs to run once, on first use.
        if (!root.hwmonDiscovered)
            hwmonDiscoveryProcess.exec(["/usr/bin/bash", "-lc", "for d in /sys/class/hwmon/*; do [ \"$(cat \"$d/name\" 2>/dev/null)\" = coretemp ] || continue; for lbl in \"$d\"/temp*_label; do [ -f \"$lbl\" ] || continue; [ \"$(cat \"$lbl\")\" = \"Package id 0\" ] || continue; printf '%s\\n' \"${lbl%_label}_input\"; exit 0; done; done; exit 1"]);

        if (!root.batteryDiscovered && !batteryDiscoveryProcess.running)
            batteryDiscoveryProcess.exec(["/usr/bin/bash", "-c", "for d in /sys/class/power_supply/*; do [ -d \"$d\" ] || continue; [ \"$(cat \"$d/type\" 2>/dev/null)\" = Battery ] || continue; printf '%s\\n' \"$d\"; [ -f \"$d/power_now\" ] && printf 'power_now\\n' || printf 'current_now\\n'; exit 0; done; exit 1"]);

        if (root.userName.length === 0)
            whoamiProcess.exec(["/usr/bin/whoami"]);
    }

    Component.onCompleted: {
        const envUser = Quickshell.env("USER");
        root.userName = envUser ? String(envUser) : "";

        // Unlike the hwmon/whoami probes this does not wait for `active`.
        // `brightnessAvailable` gates both the slider's interactivity and
        // its value, so discovering on first open means the control center
        // opens onto a greyed-out slider reading 0% for as long as the
        // probe takes. `-c` rather than `-lc`: a login shell sources the
        // whole profile before running a two-line glob.
        backlightDiscoveryProcess.exec(["/usr/bin/bash", "-c", "for d in /sys/class/backlight/*; do [ -d \"$d\" ] || continue; printf '%s\\n' \"$d\"; exit 0; done; exit 1"]);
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

        root.refreshBrightness();

        if (root.batteryDirectory.length > 0) {
            if (batteryStatusFile.path.length > 0)
                batteryStatusFile.reload();
            if (batteryPowerFile.path.length > 0) {
                batteryPowerFile.reload();
            } else {
                if (batteryCurrentFile.path.length > 0)
                    batteryCurrentFile.reload();
                if (batteryVoltageFile.path.length > 0)
                    batteryVoltageFile.reload();
            }
            root.batteryPowerGraceAvailable = root.batteryPowerLastValidMs > 0
                && Date.now() - root.batteryPowerLastValidMs <= root.batteryPowerGraceMs;
        }
    }

    function parseBatteryPower(powerText, currentText, voltageText, statusText) {
        const status = statusText.trim();
        root.batteryPowerCharging = status === "Charging";
        root.batteryPowerFull = status === "Full";
        if (status.length === 0) {
            root.batteryPowerAvailable = false;
            return;
        }
        let watts = Number(powerText.trim()) / 1000000;
        if (!isFinite(watts) || powerText.trim().length === 0)
            watts = Math.abs(Number(currentText.trim())) * Number(voltageText.trim()) / root.microUnitPowerDivisor;
        if (!isFinite(watts) || watts <= 0 || status === "Full") {
            root.batteryPowerAvailable = false;
            return;
        }
        root.batteryPowerW = watts;
        root.batteryPowerAvailable = true;
        root.batteryPowerLastValidMs = Date.now();
        root.batteryPowerGraceAvailable = true;
    }

    // Throughput is sampled even while `active` is false, unlike everything
    // above. A graph is only worth showing if it already has a past when it
    // appears, and gating this would mean opening the control center to a
    // blank axis that takes historyLength seconds to say anything. The cost
    // is two small /proc reads per tick on a timer cadence the shell already
    // runs anyway for the clock.
    Timer {
        interval: root.pollIntervalMs
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.sampleThroughput()
    }

    function sampleThroughput() {
        routeFile.reload();
        netDevFile.reload();
        root.parseNetwork(routeFile.text(), netDevFile.text());

        if (!root.diskDeviceDiscovered && !diskDeviceDiscoveryProcess.running) {
            // PKNAME is empty when root sits directly on a whole device
            // rather than a partition, in which case the source's own
            // basename is already the diskstats row we want.
            diskDeviceDiscoveryProcess.exec(["/usr/bin/bash", "-lc", "src=$(findmnt -no SOURCE / 2>/dev/null) || exit 1; [ -n \"$src\" ] || exit 1; parent=$(lsblk -ndo PKNAME \"$src\" 2>/dev/null); printf '%s\\n' \"${parent:-$(basename \"$src\")}\""]);
            return;
        }

        if (root.diskDevice.length > 0) {
            diskStatsFile.reload();
            root.parseDiskStats(diskStatsFile.text());
        }
    }

    // Default-route interface, or "" if there is none (no network at all).
    // /proc/net/route lists destinations as little-endian hex, so the default
    // route is the row whose Destination is all zeroes; when several exist the
    // kernel prefers the lowest metric and so do we.
    function defaultRouteInterface(text) {
        const lines = text.split("\n");
        let best = "";
        let bestMetric = Infinity;
        for (let i = 1; i < lines.length; i++) {
            const parts = lines[i].trim().split(/\s+/);
            if (parts.length < 8 || parts[1] !== "00000000")
                continue;

            const metric = Number(parts[6]);
            if (isFinite(metric) && metric < bestMetric) {
                bestMetric = metric;
                best = parts[0];
            }
        }
        return best;
    }

    function parseNetwork(routeText, devText) {
        const iface = root.defaultRouteInterface(routeText);
        if (iface.length === 0) {
            root.netAvailable = false;
            root.netInterface = "";
            root.netStatSampled = false;
            root.netRxBps = 0;
            root.netTxBps = 0;
            root.netHistory = root.pushSample(root.netHistory, 0);
            return;
        }

        let rx = NaN;
        let tx = NaN;
        for (const line of devText.split("\n")) {
            // The name is colon-terminated and right-aligned into a fixed
            // column, so it can run flush against its own colon on long
            // interface names ("CloudflareWARP: 430855278").
            const match = line.match(/^\s*([^:\s]+):\s*(.*)$/);
            if (!match || match[1] !== iface)
                continue;

            const fields = match[2].trim().split(/\s+/);
            if (fields.length < 9)
                break;

            rx = Number(fields[0]);
            tx = Number(fields[8]);
            break;
        }

        if (!isFinite(rx) || !isFinite(tx)) {
            root.netAvailable = false;
            root.netStatSampled = false;
            return;
        }

        const now = Date.now();
        // A changed interface means the counters restart from that device's
        // own totals, so the first sample on it must not emit a delta.
        if (root.netStatSampled && root.netPrevInterface === iface) {
            const elapsed = (now - root.netPrevMs) / 1000;
            if (elapsed > 0) {
                // Counters wrap (and reset on interface down/up), which shows
                // up as a negative delta; report zero rather than a spike.
                root.netRxBps = Math.max(0, rx - root.netPrevRxBytes) / elapsed;
                root.netTxBps = Math.max(0, tx - root.netPrevTxBytes) / elapsed;
                root.netHistory = root.pushSample(root.netHistory, root.netRxBps + root.netTxBps);
                root.netAvailable = true;
            }
        }

        root.netInterface = iface;
        root.netPrevInterface = iface;
        root.netPrevRxBytes = rx;
        root.netPrevTxBytes = tx;
        root.netPrevMs = now;
        root.netStatSampled = true;
    }

    function parseDiskStats(text) {
        // Fields after major/minor/name: reads, reads_merged, sectors_read,
        // ms_reading, writes, writes_merged, sectors_written.
        let readSectors = NaN;
        let writeSectors = NaN;
        for (const line of text.split("\n")) {
            const parts = line.trim().split(/\s+/);
            if (parts.length < 10 || parts[2] !== root.diskDevice)
                continue;

            readSectors = Number(parts[5]);
            writeSectors = Number(parts[9]);
            break;
        }

        if (!isFinite(readSectors) || !isFinite(writeSectors)) {
            root.diskIoAvailable = false;
            root.diskStatSampled = false;
            return;
        }

        const now = Date.now();
        if (root.diskStatSampled) {
            const elapsed = (now - root.diskPrevMs) / 1000;
            if (elapsed > 0) {
                root.diskReadBps = Math.max(0, readSectors - root.diskPrevReadSectors) * root.diskSectorBytes / elapsed;
                root.diskWriteBps = Math.max(0, writeSectors - root.diskPrevWriteSectors) * root.diskSectorBytes / elapsed;
                root.diskHistory = root.pushSample(root.diskHistory, root.diskReadBps + root.diskWriteBps);
                root.diskIoAvailable = true;
            }
        }

        root.diskPrevReadSectors = readSectors;
        root.diskPrevWriteSectors = writeSectors;
        root.diskPrevMs = now;
        root.diskStatSampled = true;
    }

    function parseDiskUsage(text) {
        const parts = text.trim().split(/\s+/);
        const total = Number(parts[0]);
        const used = Number(parts[1]);
        if (!isFinite(total) || !isFinite(used) || total <= 0) {
            root.diskUsageAvailable = false;
            return;
        }

        root.diskTotalBytes = total;
        root.diskUsedBytes = used;
        root.diskUsed = Math.max(0, Math.min(1, used / total));
        root.diskUsageAvailable = true;
    }

    // "12.4 MB/s"-style rate, and the same scale for absolute sizes. Binary
    // units (1024) to match how the kernel counters and df -B1 are read
    // elsewhere in this file.
    function formatBytes(bytes, suffix) {
        if (!isFinite(bytes) || bytes < 0)
            return "–";

        const units = ["B", "KB", "MB", "GB", "TB"];
        let value = bytes;
        let unit = 0;
        while (value >= 1024 && unit < units.length - 1) {
            value /= 1024;
            unit++;
        }

        // One decimal only below 10, so the readout's width stays stable as
        // the value moves through a decade.
        const digits = unit === 0 ? 0 : value < 10 ? 1 : 0;
        return value.toFixed(digits) + " " + units[unit] + (suffix || "");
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

        root.brightnessAvailable = true;
        if (root.pendingBrightness >= 0 || setBrightnessProcess.running)
            return;

        root.brightness = Math.max(0, Math.min(1, current / max));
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

    FileView {
        id: routeFile

        path: "/proc/net/route"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: netDevFile

        path: "/proc/net/dev"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: diskStatsFile

        path: "/proc/diskstats"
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
        // reload() is asynchronous; blockLoading only waits for the first
        // load. Reading its old cache here would undo the slider's update.
        blockAllReads: true
        printErrors: false
    }

    FileView {
        id: maxBrightnessFile

        blockLoading: true
        blockAllReads: true
        printErrors: false
    }

    FileView {
        id: batteryPowerFile

        printErrors: false
        onLoaded: {
            const status = batteryStatusFile.text();
            if (status.trim().length === 0 && root.batteryPowerAvailable)
                return;
            root.parseBatteryPower(batteryPowerFile.text(), "", "", status);
        }
    }

    FileView {
        id: batteryCurrentFile

        printErrors: false
        onLoaded: {
            const status = batteryStatusFile.text();
            if (status.trim().length === 0 && root.batteryPowerAvailable)
                return;
            root.parseBatteryPower("", batteryCurrentFile.text(), batteryVoltageFile.text(), status);
        }
    }

    FileView {
        id: batteryVoltageFile

        printErrors: false
    }

    FileView {
        id: batteryStatusFile

        printErrors: false
    }

    Process {
        id: batteryDiscoveryProcess

        onExited: function(exitCode) {
            root.batteryDiscovered = true;
            const lines = batteryDiscoveryStdout.text.trim().split("\n");
            if (exitCode !== 0 || lines.length < 2) {
                root.batteryPowerAvailable = false;
                return;
            }
            root.batteryDirectory = lines[0];
            if (lines[1] === "power_now")
                batteryPowerFile.path = lines[0] + "/power_now";
            batteryCurrentFile.path = lines[0] + "/current_now";
            batteryVoltageFile.path = lines[0] + "/voltage_now";
            batteryStatusFile.path = lines[0] + "/status";
            root.poll();
        }
        stdout: StdioCollector {
            id: batteryDiscoveryStdout
            waitForEnd: true
        }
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
                root.refreshBrightness();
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
        id: diskDeviceDiscoveryProcess

        onExited: function(exitCode) {
            root.diskDeviceDiscovered = true;
            const device = diskDeviceDiscoveryStdout.text.trim();
            if (exitCode === 0 && device.length > 0) {
                root.diskDevice = device;
                diskStatsFile.reload();
                root.parseDiskStats(diskStatsFile.text());
            } else {
                root.diskIoAvailable = false;
            }
        }

        stdout: StdioCollector {
            id: diskDeviceDiscoveryStdout
            waitForEnd: true
        }
    }

    Timer {
        id: diskUsageTimer

        interval: root.diskUsageIntervalMs
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!diskUsageProcess.running)
                diskUsageProcess.exec(["/usr/bin/df", "-B1", "--output=size,used", "/"]);
        }
    }

    Process {
        id: diskUsageProcess

        onExited: function(exitCode) {
            if (exitCode !== 0) {
                root.diskUsageAvailable = false;
                return;
            }

            // Second line: df's header is always one row.
            const lines = diskUsageStdout.text.trim().split("\n");
            if (lines.length < 2) {
                root.diskUsageAvailable = false;
                return;
            }

            root.parseDiskUsage(lines[1]);
        }

        stdout: StdioCollector {
            id: diskUsageStdout
            waitForEnd: true
        }
    }

    Process {
        id: setBrightnessProcess

        stderr: StdioCollector {
            id: setBrightnessStderr
            waitForEnd: true
        }

        onExited: function(exitCode) {
            if (exitCode !== 0)
                console.warn("Failed to set brightness: " + setBrightnessStderr.text.trim());

            if (root.pendingBrightness < 0) {
                root.refreshBrightness();
                return;
            }

            const next = root.pendingBrightness;
            root.pendingBrightness = -1;
            root.writeBrightness(next);
        }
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

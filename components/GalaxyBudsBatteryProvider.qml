import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    required property var service
    readonly property var device: service.watchedDevice
    // deviceName is the remote name; name may be a user-assigned BlueZ alias.
    readonly property bool eligible: !!device && device.connected
        && /galaxy buds/i.test(String(device.name || "") + " " + String(device.deviceName || ""))
    readonly property string targetMac: eligible ? String(device.address) : ""
    property string processMac: ""
    property string publishedMac: ""
    property bool stopping: false
    property var retryAfter: ({})
    property string lastError: ""

    function clearEntries() {
        if (publishedMac.length > 0) {
            service.clearVendorBatteries(publishedMac);
            service.clearVendorNoiseControl(publishedMac);
        }
        publishedMac = "";
    }

    function reconcile() {
        if (process.running) {
            if (targetMac !== processMac && !stopping) {
                stopping = true;
                clearEntries();
                process.signal(15);
                stopTimer.restart();
            }
            return;
        }
        if (targetMac.length === 0) {
            retryTimer.stop();
            clearEntries();
            return;
        }
        const remaining = (retryAfter[targetMac] || 0) - Date.now();
        if (remaining > 0) {
            retryTimer.interval = Math.max(1, remaining);
            retryTimer.restart();
            return;
        }
        retryTimer.stop();
        processMac = targetMac;
        stopping = false;
        lastError = "";
        process.exec(["python3", Quickshell.shellDir + "/scripts/galaxy-buds-battery.py", processMac]);
    }

    function publish(line) {
        if (stopping || processMac !== targetMac || !eligible) return;
        let status;
        try { status = JSON.parse(line); } catch (_) { return; }
        if (!status || typeof status !== "object") return;
        if (typeof status.noiseControl === "number" && Number.isInteger(status.noiseControl)
                && status.noiseControl >= 0 && status.noiseControl <= 3) {
            publishedMac = processMac;
            service.setVendorNoiseControl(publishedMac, status.noiseControl);
            return;
        }
        const entries = [];
        for (const side of ["left", "right", "case"]) {
            const level = status[side];
            if (typeof level !== "number" || !isFinite(level) || level < 0 || level > 100) continue;
            entries.push({
                id: "galaxy-buds:" + service.normalizeMac(processMac) + ":" + side,
                label: side.charAt(0).toUpperCase() + side.slice(1),
                level: level / 100,
                charging: status[side + "Charging"],
                source: "galaxy-buds"
            });
        }
        publishedMac = processMac;
        service.setVendorBatteries(publishedMac, entries);
    }

    onTargetMacChanged: reconcile()
    Component.onCompleted: reconcile()
    Component.onDestruction: {
        clearEntries();
        if (process.running) process.signal(15);
    }

    Timer {
        id: retryTimer
        repeat: false
        onTriggered: root.reconcile()
    }

    Timer {
        id: stopTimer
        interval: 2000
        repeat: false
        onTriggered: { if (process.running && root.stopping) process.signal(9); }
    }

    Process {
        id: process
        stdinEnabled: true

        stdout: SplitParser {
            onRead: data => root.publish(data)
        }
        stderr: SplitParser {
            onRead: data => { root.lastError = data; }
        }
        onExited: {
            stopTimer.stop();
            root.clearEntries();
            if (!root.stopping) {
                root.retryAfter[root.processMac] = Date.now() + 30000;
                if (root.lastError.length > 0)
                    console.log("GalaxyBudsBatteryProvider: " + root.lastError);
            }
            root.processMac = "";
            root.stopping = false;
            Qt.callLater(root.reconcile);
        }
    }

    Connections {
        target: service
        function onNoiseControlRequested(mac, mode) {
            if (process.running && !root.stopping && service.normalizeMac(root.processMac) === mac)
                process.write("noise " + mode + "\n");
        }
    }
}

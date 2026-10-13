pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

// Locks the session when the chosen phone's classic link drops without either
// side terminating it, or its BLE adverts weaken past the limit or stop.
//
// Runs scripts/bluetooth-presence.py instead of reading Quickshell.Bluetooth
// because that API exposes neither BlueZ's disconnect reason nor the RSSI of
// a connected link. The settings live on shell.qml and are pushed in here.
Singleton {
    id: root

    property bool enabled: false
    property string deviceAddress: ""
    property bool bleEnabled: false
    property int bleThreshold: -65

    readonly property bool active: enabled && /^([0-9A-F]{2}:){5}[0-9A-F]{2}$/.test(deviceAddress.toUpperCase())
    property bool present: false
    property bool connected: false
    property bool rssiKnown: false
    property int rssi: 0
    property bool bleRssiKnown: false
    property int bleRssi: 0
    property bool bleArmed: false
    property string linkType: ""
    property bool far: false
    property bool armed: false
    property string lastDisconnectKind: ""
    property string lastError: ""
    property bool stopping: false

    signal away(string cause)

    function resetState() {
        present = false;
        connected = false;
        rssiKnown = false;
        rssi = 0;
        bleRssiKnown = false;
        bleRssi = 0;
        bleArmed = false;
        linkType = "";
        far = false;
        armed = false;
    }

    function scheduleRestart() {
        retryTimer.stop();
        restartTimer.restart();
    }

    function reconcile() {
        if (!active) {
            retryTimer.stop();
            if (process.running && !stopping) {
                stopping = true;
                process.signal(15);
                stopTimer.restart();
            } else if (!process.running) {
                resetState();
            }
            return;
        }
        if (process.running) {
            if (!stopping) {
                stopping = true;
                process.signal(15);
                stopTimer.restart();
            }
            return;
        }
        stopTimer.stop();
        stopping = false;
        resetState();
        lastError = "";
        const args = ["python3", Quickshell.shellDir + "/scripts/bluetooth-presence.py", deviceAddress.toUpperCase()];
        if (bleEnabled)
            args.push("--ble-threshold", String(bleThreshold));
        process.exec(args);
    }

    function parseLine(line) {
        let message;
        try { message = JSON.parse(line); } catch (_) { return; }
        if (!message || typeof message !== "object") return;
        if (message.event === "state") {
            present = message.present === true;
            connected = message.connected === true;
            rssiKnown = typeof message.rssi === "number" && isFinite(message.rssi);
            if (rssiKnown) rssi = message.rssi;
            bleRssiKnown = typeof message.ble_rssi === "number" && isFinite(message.ble_rssi);
            if (bleRssiKnown) bleRssi = message.ble_rssi;
            bleArmed = message.ble_armed === true;
            linkType = typeof message.link === "string" ? message.link : "";
            far = message.far === true;
            armed = message.armed === true;
            if (connected) lastDisconnectKind = "";
        } else if (message.event === "away") {
            if (message.cause === "link-lost") lastDisconnectKind = "lost";
            console.log("[PresenceLock] away cause=" + message.cause + " detail=" + JSON.stringify(message.detail || {}));
            if (typeof message.cause === "string") root.away(message.cause);
        } else if (message.event === "disconnected") {
            lastDisconnectKind = "intentional";
            console.log("[PresenceLock] disconnected reason=" + message.reason);
        }
    }

    function reconnectIfLost() {
        if (!active || connected || lastDisconnectKind !== "lost") return;
        const target = deviceAddress.toUpperCase();
        for (const device of Bluetooth.devices.values) {
            if (device && typeof device.address === "string" && device.address.toUpperCase() === target) {
                device.connect();
                return;
            }
        }
    }

    onActiveChanged: scheduleRestart()
    onDeviceAddressChanged: scheduleRestart()
    onBleEnabledChanged: scheduleRestart()
    onBleThresholdChanged: scheduleRestart()
    Component.onDestruction: {
        retryTimer.stop();
        if (process.running) process.signal(15);
    }

    Timer {
        id: restartTimer
        interval: 300
        repeat: false
        onTriggered: root.reconcile()
    }

    Timer {
        id: retryTimer
        interval: 5000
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
        stdout: SplitParser { onRead: data => root.parseLine(data) }
        stderr: SplitParser { onRead: data => { root.lastError = data; } }
        onExited: {
            stopTimer.stop();
            root.resetState();
            const wasStopping = root.stopping;
            root.stopping = false;
            if (root.active) {
                if (wasStopping) restartTimer.restart();
                else retryTimer.restart();
            }
        }
    }
}

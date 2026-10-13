pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

// Bluetooth devices: discovery, the paired/available list, and connecting.
//
// The radio's own state (available/enabled/statusText) is *pushed in* by
// ConnectivityService, which gets it free from the same connectivity-status.sh
// run that reports Wi-Fi and VPN. Re-reading it here would mean a second
// rfkill sweep every 3 seconds; having it arrive from there instead keeps
// every consumer reading one object for anything bluetooth.
//
// Usage from any file: `BluetoothService.devices`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter

    // Written by ConnectivityService.parseConnectivity(), not from here.
    property bool available: true
    property bool enabled: false
    property string statusText: "Checking"

    property var devices: []
    property string pairingPasskey: ""
    property bool pairingNeedsTyping: false

    // Set by whatever surface is showing the device picker. Unlike the
    // connectivity poll this list is expensive - one busctl tree plus four
    // property reads per device - so it only runs while something displays it.
    property bool scanning: false

    onScanningChanged: {
        if (!scanning && adapter && adapter.discovering)
            adapter.discovering = false;
    }

    function toggleRadio() {
        if (!toggleProcess.running)
            toggleProcess.exec(["/usr/bin/bash", "-lc", "rfkill \"$1\" bluetooth", "_", enabled ? "block" : "unblock"]);

    }

    function startDiscovery() {
        // BlueZ ends discovery when its requesting D-Bus client disconnects, so a one-shot busctl call cannot hold it.
        if (adapter && adapter.enabled)
            adapter.discovering = true;
        discoverySettleTimer.restart();
    }

    function refreshDevices() {
        if (!listProcess.running)
            listProcess.exec(["/usr/bin/bash", "-lc", "for dev in $(busctl tree org.bluez 2>/dev/null | awk '/\\/org\\/bluez\\/hci0\\/dev_/ {print $NF}' | grep -E '^/org/bluez/hci0/dev_[^/]+$' | sort -u); do name=$(gdbus call --system --dest org.bluez --object-path \"$dev\" --method org.freedesktop.DBus.Properties.Get org.bluez.Device1 Alias 2>/dev/null | sed -E \"s/^\\\\(<'//; s/'>,\\\\)$//\"); connected=$(busctl get-property org.bluez \"$dev\" org.bluez.Device1 Connected 2>/dev/null | awk '{print $2}'); paired=$(busctl get-property org.bluez \"$dev\" org.bluez.Device1 Paired 2>/dev/null | awk '{print $2}'); trusted=$(busctl get-property org.bluez \"$dev\" org.bluez.Device1 Trusted 2>/dev/null | awk '{print $2}'); printf 'btDevice\\t%s\\t%s\\t%s\\t%s\\t%s\\n' \"${connected:-false}\" \"${paired:-false}\" \"${trusted:-false}\" \"${name:-Bluetooth device}\" \"$dev\"; done"]);

    }

    function parseDevices(rawText) {
        devices = rawText.split("\n").filter(function(line) {
            return line.length > 0;
        }).map(function(line) {
            const parts = line.split("\t");
            return {
                "connected": parts.length > 1 && parts[1] === "true",
                "paired": parts.length > 2 && parts[2] === "true",
                "trusted": parts.length > 3 && parts[3] === "true",
                "name": parts.length > 4 ? parts[4] : "Bluetooth device",
                "path": parts.length > 5 ? parts.slice(5).join("\t") : ""
            };
        });
    }

    function connectDevice(path, connected, name) {
        if (actionProcess.running || pairProcess.running || path.length === 0)
            return ;

        ConnectivityService.actionStatus = connected ? "Disconnecting " + name : "Connecting " + name;
        if (connected)
            actionProcess.exec(["/usr/bin/bash", "-lc", "busctl call org.bluez \"$1\" org.bluez.Device1 Disconnect >/dev/null 2>&1 || true", "_", path]);
        else
            pairProcess.exec(["python3", Quickshell.shellDir + "/scripts/bluetooth-pair.py", path]);
    }

    Timer {
        interval: 3000
        running: root.scanning
        repeat: true
        onTriggered: root.refreshDevices()
    }

    // Discovery returns as soon as the adapter accepts the call, well before
    // anything has been found, so the list is re-read once shortly after.
    Timer {
        id: discoverySettleTimer

        interval: 1800
        repeat: false
        onTriggered: root.refreshDevices()
    }

    Process {
        id: toggleProcess

        onExited: {
            ConnectivityService.refreshConnectivity();
            root.refreshDevices();
        }
    }

    Process {
        id: listProcess

        onExited: root.parseDevices(listStdout.text)

        stdout: StdioCollector {
            id: listStdout

            waitForEnd: true
        }

    }

    Process {
        id: actionProcess

        onExited: {
            ConnectivityService.actionStatus = "";
            ConnectivityService.refreshConnectivity();
            root.refreshDevices();
        }
    }

    Process {
        id: pairProcess

        stdout: SplitParser {
            onRead: data => {
                try {
                    const event = JSON.parse(data);
                    if (event.event === "confirm") {
                        root.pairingPasskey = event.passkey;
                        root.pairingNeedsTyping = false;
                    } else if (event.event === "passkey") {
                        root.pairingPasskey = event.passkey;
                        root.pairingNeedsTyping = true;
                    } else if (event.event === "pin") {
                        root.pairingPasskey = event.pin;
                        root.pairingNeedsTyping = true;
                    } else if (event.event === "paired" || event.event === "connected") {
                        root.pairingPasskey = "";
                    } else if (event.event === "error") {
                        console.warn("[Bluetooth] " + event.stage + ": " + event.message);
                    }
                } catch (error) {
                    console.warn("[Bluetooth] invalid pairing event: " + error);
                }
            }
        }

        onExited: {
            root.pairingPasskey = "";
            root.pairingNeedsTyping = false;
            ConnectivityService.actionStatus = "";
            ConnectivityService.refreshConnectivity();
            root.refreshDevices();
        }
    }

}

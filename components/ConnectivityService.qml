pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Network reachability, Wi-Fi radio/association, and VPN state, plus the
// bluetooth *radio* state that arrives on the same poll.
//
// Named for the script rather than for Wi-Fi because one run of
// connectivity-status.sh reports wifi, vpn, network and bluetooth together:
// splitting Wi-Fi off into its own singleton would mean two singletons
// sharing one process, or two nmcli/rfkill sweeps every 3 seconds. Bluetooth
// *device* management (discovery, pairing, the device list) is a separate
// script and stays with whoever displays it.
//
// Usage from any file: `ConnectivityService.wifiEnabled`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    // Raised when a connection attempt turns out to need a passphrase, so a
    // password field can take focus. Carries no data - the prompt reads
    // wifiPasswordSsid/wifiPasswordError.
    signal wifiPasswordRequested()

    // False until the first poll lands. Status icons key off this so they
    // don't flash "disconnected" during startup.
    property bool ready: false

    property bool wifiEnabled: false
    property bool wifiConnected: false
    property string wifiStatusText: "Checking"
    property bool vpnActive: false
    property bool networkConnected: false
    property string networkStatusText: "Checking"

    // Set by whatever surface is showing the network picker. Gates the
    // rescan half of the poll so a closed panel costs one status read every
    // 3s instead of a full scan.
    property bool scanning: false

    property var wifiNetworks: []
    property string wifiListMessage: ""

    // Transient one-line feedback for the connectivity UI ("Connecting to
    // X", an error from nmcli). Cleared on a timer after a success.
    property string actionStatus: ""

    property string wifiPasswordSsid: ""
    property string wifiPasswordError: ""
    property string wifiPasswordPending: ""
    property bool wifiPasswordSubmitted: false
    property string wifiPendingSsid: ""

    readonly property bool wifiBusy: wifiActionProcess.running || wifiToggleProcess.running
    readonly property string wifiManagerPath: Quickshell.shellDir + "/scripts/wifi-manager.sh"

    function refreshConnectivity() {
        if (!connectivityProcess.running)
            connectivityProcess.exec([Quickshell.shellDir + "/scripts/connectivity-status.sh"]);

    }

    function parseConnectivity(rawText) {
        let nextWifiEnabled = false;
        let nextWifiConnected = false;
        let nextWifiStatusText = "Unavailable";
        let nextVpnActive = false;
        let nextNetworkConnected = false;
        let nextNetworkStatusText = "Offline";
        let nextBluetoothAvailable = false;
        let nextBluetoothEnabled = false;
        let nextBluetoothStatusText = "Unavailable";

        for (const line of rawText.trim().split("\n")) {
            if (line.length === 0)
                continue;

            const parts = line.split("\t");
            if (parts[0] === "wifi") {
                const radio = parts.length > 1 ? parts[1] : "unknown";
                const ssid = parts.length > 2 ? parts.slice(2).join("\t") : "";
                nextWifiEnabled = radio === "enabled";
                nextWifiConnected = nextWifiEnabled && ssid.length > 0;
                nextWifiStatusText = !nextWifiEnabled ? "Off" : nextWifiConnected ? ssid : "Not connected";
            } else if (parts[0] === "vpn") {
                nextVpnActive = parts.length > 1 && parts[1] === "active";
            } else if (parts[0] === "network") {
                const connectivity = parts.length > 1 ? parts[1] : "unknown";
                const connectionName = parts.length > 2 ? parts.slice(2).join("\t") : "";
                nextNetworkConnected = connectivity === "full" || connectivity === "limited" || connectivity === "portal";
                if (connectivity === "full")
                    nextNetworkStatusText = connectionName.length > 0 ? "Online via " + connectionName : "Online";
                else if (connectivity === "limited")
                    nextNetworkStatusText = "Limited connection";
                else if (connectivity === "portal")
                    nextNetworkStatusText = "Sign in required";
                else if (connectivity === "none")
                    nextNetworkStatusText = "Offline";
                else
                    nextNetworkStatusText = "Connection unknown";
            } else if (parts[0] === "bluetooth") {
                const state = parts.length > 1 ? parts[1] : "missing";
                nextBluetoothAvailable = state !== "missing";
                nextBluetoothEnabled = state === "enabled";
                nextBluetoothStatusText = parts.length > 2 ? parts.slice(2).join("\t") : nextBluetoothEnabled ? "Ready" : "Off";
            }
        }

        wifiEnabled = nextWifiEnabled;
        wifiConnected = nextWifiConnected;
        wifiStatusText = nextWifiStatusText;
        vpnActive = nextVpnActive;
        networkConnected = nextNetworkConnected;
        networkStatusText = nextNetworkStatusText;
        // Handed over rather than kept: this script reports the bluetooth
        // radio for free, but everything else bluetooth lives on the other
        // singleton and consumers should only have to look in one place.
        BluetoothService.available = nextBluetoothAvailable;
        BluetoothService.enabled = nextBluetoothEnabled;
        BluetoothService.statusText = nextBluetoothStatusText;
        ready = true;
    }

    function toggleWifi() {
        if (wifiBusy)
            return ;

        closeWifiPasswordPrompt();
        actionStatus = wifiEnabled ? "Turning Wi-Fi off" : "Turning Wi-Fi on";
        wifiToggleProcess.exec([wifiManagerPath, "radio", wifiEnabled ? "off" : "on"]);
    }

    function refreshWifiNetworks(rescan) {
        if (!wifiListProcess.running)
            wifiListProcess.exec([wifiManagerPath, "list", rescan ? "yes" : "no"]);

    }

    function parseWifiNetworks(rawText) {
        const networks = [];
        let message = "";
        for (const line of rawText.split("\n")) {
            if (line.length === 0)
                continue;

            const parts = line.split("\t");
            if (parts[0] === "NETWORK" && parts.length >= 7)
                networks.push({
                    "active": parts[1] === "yes",
                    "saved": parts[2] === "yes",
                    "secured": parts[3] === "yes",
                    "signal": parts[4],
                    "security": parts[5],
                    "ssid": parts.slice(6).join("\t")
                });
            else if (parts[0] === "RADIO" && parts[1] !== "enabled")
                message = "Wi-Fi is off";
            else if (parts[0] === "ERROR")
                message = parts.slice(1).join("\t");
        }
        // Only replace the array (and thus the Repeater's model identity) when
        // the scan actually changed something — a scan with no changes would
        // otherwise still swap in a new array every few seconds, destroying
        // and recreating every row delegate and making the list flicker.
        if (JSON.stringify(networks) !== JSON.stringify(wifiNetworks))
            wifiNetworks = networks;

        wifiListMessage = message;
    }

    function parseWifiResult(rawText) {
        const result = {
            "kind": "",
            "message": ""
        };
        for (const line of rawText.split("\n")) {
            if (line.length === 0)
                continue;

            const parts = line.split("\t");
            if (parts[0] === "OK" || parts[0] === "FAIL" || parts[0] === "NEEDPASS" || parts[0] === "ERROR") {
                result.kind = parts[0];
                result.message = parts.slice(1).join("\t");
            }
        }
        return result;
    }

    function handleWifiResult(rawText) {
        const result = parseWifiResult(rawText);
        const ssid = wifiPendingSsid;
        wifiPendingSsid = "";
        if (result.kind === "NEEDPASS") {
            // NetworkManager asked for a secret and nothing answered it, so the
            // panel collects the passphrase itself instead of leaning on an agent.
            actionStatus = "";
            openWifiPasswordPrompt(ssid.length > 0 ? ssid : wifiPasswordSsid, wifiPasswordSubmitted ? "Wrong password. Try again." : "");
        } else if (result.kind === "OK") {
            closeWifiPasswordPrompt();
            actionStatus = result.message;
            actionStatusTimer.restart();
        } else {
            const message = result.message.length > 0 ? result.message : "Wi-Fi action failed.";
            if (wifiPasswordSsid.length > 0)
                wifiPasswordError = message;
            else
                actionStatus = message;
        }
        refreshConnectivity();
        refreshWifiNetworks(false);
    }

    function openWifiPasswordPrompt(ssid, error) {
        if (ssid.length === 0)
            return ;

        wifiPasswordSsid = ssid;
        wifiPasswordError = error;
        wifiPasswordRequested();
    }

    function closeWifiPasswordPrompt() {
        wifiPasswordSsid = "";
        wifiPasswordError = "";
        wifiPasswordPending = "";
        wifiPasswordSubmitted = false;
    }

    function submitWifiPassword(password) {
        const ssid = wifiPasswordSsid;
        if (ssid.length === 0 || wifiBusy)
            return ;

        if (password.length === 0) {
            wifiPasswordError = "Enter the network password.";
            return ;
        }
        wifiPasswordError = "";
        wifiPasswordSubmitted = true;
        wifiPendingSsid = ssid;
        wifiPasswordPending = password;
        actionStatus = "Connecting to " + ssid;
        wifiActionProcess.stdinEnabled = true;
        wifiActionProcess.exec([wifiManagerPath, "connect", "--password", ssid]);
    }

    function connectWifi(network) {
        if (wifiBusy || !network || network.ssid.length === 0)
            return ;

        closeWifiPasswordPrompt();
        // A secured network without a profile always ends in a secret request,
        // so ask up front instead of burning an association attempt on it.
        if (!network.active && network.secured && !network.saved) {
            actionStatus = "";
            openWifiPasswordPrompt(network.ssid, "");
            return ;
        }
        wifiPendingSsid = network.ssid;
        actionStatus = (network.active ? "Disconnecting from " : "Connecting to ") + network.ssid;
        wifiActionProcess.stdinEnabled = false;
        wifiActionProcess.exec([wifiManagerPath, network.active ? "disconnect" : "connect", network.ssid]);
    }

    function forgetWifi(ssid) {
        if (wifiBusy || ssid.length === 0)
            return ;

        closeWifiPasswordPrompt();
        wifiPendingSsid = ssid;
        actionStatus = "Forgetting " + ssid;
        wifiActionProcess.stdinEnabled = false;
        wifiActionProcess.exec([wifiManagerPath, "forget", ssid]);
    }

    function openWifiEditor() {
        if (!utilityProcess.running)
            utilityProcess.exec(["/usr/bin/bash", "-lc", "command -v nm-connection-editor >/dev/null || { echo 'nm-connection-editor is not installed' >&2; exit 1; }; nm-connection-editor >/dev/null 2>&1 &"]);

    }

    // Unconditional, unlike SystemMetrics' gated poll: the top bar's
    // disconnected/VPN icons are driven off this and have to stay honest
    // while every panel is closed.
    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.refreshConnectivity();
            if (root.scanning)
                root.refreshWifiNetworks(false);

        }
    }

    Timer {
        id: actionStatusTimer

        interval: 2600
        repeat: false
        onTriggered: root.actionStatus = ""
    }

    Process {
        id: connectivityProcess

        onExited: root.parseConnectivity(connectivityStdout.text)

        stdout: StdioCollector {
            id: connectivityStdout

            waitForEnd: true
        }

    }

    Process {
        id: wifiToggleProcess

        onExited: root.handleWifiResult(wifiToggleStdout.text + "\n" + wifiToggleStderr.text)

        stdout: StdioCollector {
            id: wifiToggleStdout

            waitForEnd: true
        }

        stderr: StdioCollector {
            id: wifiToggleStderr

            waitForEnd: true
        }

    }

    Process {
        id: wifiListProcess

        onExited: root.parseWifiNetworks(wifiListStdout.text)

        stdout: StdioCollector {
            id: wifiListStdout

            waitForEnd: true
        }

    }

    Process {
        id: wifiActionProcess

        // The passphrase goes in on stdin so it never lands in the argument
        // list of a process anyone on the machine could read.
        onStarted: {
            if (root.wifiPasswordPending.length === 0)
                return ;

            write(root.wifiPasswordPending + "\n");
            root.wifiPasswordPending = "";
            stdinEnabled = false;
        }
        onExited: root.handleWifiResult(wifiActionStdout.text + "\n" + wifiActionStderr.text)

        stdout: StdioCollector {
            id: wifiActionStdout

            waitForEnd: true
        }

        stderr: StdioCollector {
            id: wifiActionStderr

            waitForEnd: true
        }

    }

    Process {
        id: utilityProcess

        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0)
                root.actionStatus = utilityStderr.text.trim().split("\n")[0];

        }

        stderr: StdioCollector {
            id: utilityStderr

            waitForEnd: true
        }

    }

}

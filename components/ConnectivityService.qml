pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

// Network reachability, Wi-Fi radio/association, and VPN state, plus the
// bluetooth *radio* state that arrives on the same status read.
//
// Named for the script rather than for Wi-Fi because one run of
// connectivity-status.sh reports wifi, vpn, network and bluetooth together:
// splitting Wi-Fi off into its own singleton would mean two singletons
// sharing one process, or two nmcli/rfkill sweeps. Bluetooth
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

    // False until the first status read lands. Status icons key off this so they
    // don't flash "disconnected" during startup.
    property bool ready: false
    property bool connectivityDirty: false
    readonly property var btAdapter: Bluetooth.defaultAdapter

    onBtAdapterChanged: Qt.callLater(() => connectivityDebounce.restart())

    Connections {
        target: Bluetooth.defaultAdapter
        ignoreUnknownSignals: true
        function onEnabledChanged() { connectivityDebounce.restart(); }
        function onStateChanged() { connectivityDebounce.restart(); }
    }

    property bool wifiEnabled: false
    property bool wifiConnected: false
    property string wifiStatusText: "Checking"
    property bool vpnActive: false
    property bool networkConnected: false
    property string networkStatusText: "Checking"

    // Set by whatever surface is showing the network picker. Gates the
    // Wi-Fi list scans run only while a network picker is open.
    property bool scanning: false

    property var wifiNetworks: []
    property alias wifiNetworkModel: wifiNetworkRows
    property string wifiListMessage: ""

    // Transient one-line feedback for the connectivity UI ("Connecting to
    // X", an error from nmcli). Cleared on a timer after a success.
    property string actionStatus: ""

    property bool wifiPasswordEnterprise: false
    property string wifiPasswordSsid: ""
    property string wifiPasswordBand: ""
    property string wifiPasswordError: ""
    property string wifiPasswordPending: ""
    property bool wifiPasswordSubmitted: false
    property string wifiPendingSsid: ""
    property string wifiPendingBand: ""
    property string wifiPendingAction: ""

    property var wifiLink: ({ connected: false, iface: "", ssid: "", band: "", frequency: "", channel: "", signalDbm: null, linkRate: null, security: "", ipv4: "" })
    property bool wifiLinkReady: false
    property var wifiSignalHistory: []
    readonly property int wifiSignalSampleCount: 60
    readonly property bool wifiScanBusy: wifiListProcess.running

    readonly property bool wifiBusy: wifiActionProcess.running || wifiToggleProcess.running
    readonly property string wifiManagerPath: Quickshell.shellDir + "/scripts/wifi-manager.sh"

    property bool apCapable: false
    property string apCapableCode: ""
    property string apMessage: ""
    property bool apActive: false
    property bool apRunning: false
    property string apSsid: ""
    property int apChannel: 0
    property int apClients: 0
    property bool apMismatch: false
    readonly property bool apBusy: apActionProcess.running
    property bool apStatusReady: false
    property bool apPassphraseVisible: false
    property string apPassphrase: ""
    readonly property string apManagerPath: Quickshell.shellDir + "/scripts/wifi-ap.sh"

    onScanningChanged: {
        // A reopened tab starts a new time window instead of joining samples
        // taken minutes apart into a misleading continuous signal trace.
        wifiSignalHistory = [];
        wifiLinkReady = false;
        if (scanning)
            refreshAp();
        else
            hideApPassphrase();
    }

    function wifiBand(frequency) {
        const mhz = Number(frequency);
        return mhz >= 57000 && mhz <= 71000 ? "60 GHz" : mhz >= 5925 && mhz <= 7125 ? "6 GHz"
            : mhz >= 4900 && mhz < 5925 ? "5 GHz" : mhz >= 2400 && mhz <= 2500 ? "2.4 GHz" : "";
    }

    // Empty for an unknown band so callers omit --band instead of pinning one.
    function wifiBandId(band) {
        return band === "2.4" ? "bg" : band === "5" ? "a" : "";
    }

    function wifiBandArgs(band) {
        const id = wifiBandId(band);
        return id.length > 0 ? ["--band", id] : [];
    }

    function wifiRowIdentity(network) {
        return network.ssid + "|" + network.band;
    }

    function refreshWifiLink() {
        if (scanning && !wifiLinkProcess.running)
            wifiLinkProcess.exec([Quickshell.shellDir + "/scripts/wifi-link-status.sh"]);
    }

    function refreshAp() {
        if (!apBusy && !apStatusProcess.running)
            apStatusProcess.exec(["bash", apManagerPath, "status"]);
    }

    function refreshApProbe() {
        if (!apProbeProcess.running)
            apProbeProcess.exec(["bash", apManagerPath, "active"]);
    }

    function parseApProbe(rawText) {
        const lines = rawText.split("\n");
        if (lines.length === 2 && lines[1] === "")
            lines.pop();
        if (lines.length !== 1 || !["ACTIVE\tyes", "ACTIVE\tno"].includes(lines[0]))
            return;
        apRunning = lines[0] === "ACTIVE\tyes";
    }

    function parseApStatus(rawText) {
        const fields = {};
        const allowedCodes = ["ok", "no-tools", "not-installed", "wifi-off", "not-connected", "band-5ghz", "no-ap-support"];
        for (const line of rawText.split("\n")) {
            if (line.length === 0)
                continue;
            const parts = line.split("\t");
            const key = parts[0];
            if (["CAPABLE", "ACTIVE", "SSID", "AP_CHANNEL", "STA_CHANNEL", "MISMATCH", "CLIENTS", "ADDR"].indexOf(key) < 0)
                continue;
            if (fields[key] !== undefined)
                return false;
            fields[key] = parts;
        }
        if (!fields.CAPABLE || fields.CAPABLE.length < 4 || !["yes", "no"].includes(fields.CAPABLE[1]) || !allowedCodes.includes(fields.CAPABLE[2]))
            return false;
        if (!fields.ACTIVE || fields.ACTIVE.length !== 2 || !["yes", "no"].includes(fields.ACTIVE[1]))
            return false;

        const nextActive = fields.ACTIVE[1] === "yes";
        let nextSsid = "";
        let nextChannel = 0;
        let nextClients = 0;
        let nextMismatch = false;
        if (nextActive) {
            if (!fields.SSID || fields.SSID.length < 2 || !fields.AP_CHANNEL || fields.AP_CHANNEL.length !== 2
                    || !fields.STA_CHANNEL || fields.STA_CHANNEL.length !== 2 || !fields.MISMATCH || fields.MISMATCH.length !== 2
                    || !fields.CLIENTS || fields.CLIENTS.length !== 2 || !fields.ADDR || fields.ADDR.length !== 2
                    || fields.ADDR[1].length === 0)
                return false;
            const channel = Number(fields.AP_CHANNEL[1]);
            const clients = Number(fields.CLIENTS[1]);
            if (!/^\d+$/.test(fields.AP_CHANNEL[1]) || !/^\d+$/.test(fields.STA_CHANNEL[1])
                    || !/^\d+$/.test(fields.CLIENTS[1]) || !Number.isInteger(channel) || channel < 1
                    || !Number.isInteger(Number(fields.STA_CHANNEL[1])) || Number(fields.STA_CHANNEL[1]) < 0
                    || !["yes", "no"].includes(fields.MISMATCH[1]) || !Number.isInteger(clients) || clients < 0)
                return false;
            nextSsid = fields.SSID.slice(1).join("\t");
            nextChannel = channel;
            nextClients = clients;
            nextMismatch = fields.MISMATCH[1] === "yes";
        } else if (["SSID", "AP_CHANNEL", "STA_CHANNEL", "MISMATCH", "CLIENTS", "ADDR"].some(key => fields[key] !== undefined)) {
            return false;
        }

        const wasActive = apActive;
        apCapable = fields.CAPABLE[1] === "yes";
        apCapableCode = fields.CAPABLE[2];
        apMessage = fields.CAPABLE.slice(3).join("\t");
        apActive = nextActive;
        apSsid = nextSsid;
        apChannel = nextChannel;
        apClients = nextClients;
        apMismatch = nextMismatch;
        apStatusReady = true;
        if (wasActive && !nextActive)
            hideApPassphrase();
        return true;
    }

    function toggleAp() {
        if (apBusy || (!apActive && !apCapable))
            return;
        actionStatusTimer.stop();
        actionStatus = "Waiting for authorization…";
        apActionProcess.exec(["bash", apManagerPath, apActive ? "stop" : "start"]);
    }

    function revealApPassphrase() {
        if (apPassphraseProcess.running || apPassphraseVisible)
            return;
        apPassphraseProcess.exec(["bash", apManagerPath, "config"]);
    }

    function hideApPassphrase() {
        apPassphraseHideTimer.stop();
        apPassphrase = "";
        apPassphraseVisible = false;
    }

    function handleApAction(rawText, exitCode) {
        let finalKind = "";
        let finalMessage = "";
        for (const line of rawText.split("\n")) {
            if (line.length === 0)
                continue;
            const parts = line.split("\t");
            if ((parts[0] === "OK" || parts[0] === "FAIL") && parts.length >= 2) {
                finalKind = parts[0];
                finalMessage = parts.slice(1).join("\t");
            }
        }
        actionStatus = finalKind.length > 0 && finalMessage.length > 0 ? finalMessage : "AP Mode command failed";
        actionStatusTimer.restart();
        if (exitCode === 0 && finalKind === "OK")
            apProbeRetryTimer.restart();
        Qt.callLater(() => {
            root.refreshAp();
            root.refreshApProbe();
        });
    }

    function handleApConfig(rawText, exitCode) {
        if (exitCode !== 0 || !apActive || !scanning)
            return;
        for (const line of rawText.split("\n")) {
            if (line.length === 0)
                continue;
            const parts = line.split("\t");
            if (parts[0] === "CONFIG" && parts.length >= 3) {
                apPassphrase = parts[parts.length - 1];
                apPassphraseVisible = true;
                apPassphraseHideTimer.restart();
                return;
            }
        }
    }

    function parseWifiLink(rawText) {
        if (!scanning)
            return;

        const fields = {};
        for (const line of rawText.split("\n")) {
            const split = line.indexOf("\t");
            if (split >= 0)
                fields[line.slice(0, split)] = line.slice(split + 1);
        }
        const numeric = value => value !== undefined && value.length > 0 && isFinite(Number(value)) ? Number(value) : null;
        const next = {
            connected: fields.CONNECTED === "yes", iface: fields.INTERFACE || "", ssid: fields.SSID || "",
            frequency: fields.FREQUENCY || "", channel: fields.CHANNEL || "", band: wifiBand(fields.FREQUENCY),
            signalDbm: numeric(fields.SIGNAL), linkRate: numeric(fields.RATE), security: fields.SECURITY || "", ipv4: fields.IPV4 || ""
        };
        const sameLink = wifiLink.iface === next.iface && wifiLink.ssid === next.ssid && wifiLink.connected === next.connected;
        wifiSignalHistory = (sameLink ? wifiSignalHistory : []).concat([next.connected ? next.signalDbm : null]).slice(-wifiSignalSampleCount);
        wifiLink = next;
        wifiLinkReady = true;
    }

    function refreshConnectivity() {
        if (connectivityProcess.running) {
            connectivityDirty = true;
            return;
        }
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
            if (parts[0] === "NETWORK" && parts.length >= 8)
                networks.push({
                    "active": parts[1] === "yes",
                    "saved": parts[2] === "yes",
                    "secured": parts[3] === "yes",
                    "signal": parts[4],
                    "security": parts[5],
                    "frequency": parts[6],
                    "band": Number(parts[6]) >= 2400 && Number(parts[6]) <= 2500 ? "2.4" : "5",
                    "ssid": parts.slice(7).join("\t")
                });
            else if (parts[0] === "RADIO" && parts[1] !== "enabled")
                message = "Wi-Fi is off";
            else if (parts[0] === "ERROR")
                message = parts.slice(1).join("\t");
        }
        // Connected network first; the rest keep scan order (stable partition).
        networks.splice(0, networks.length, ...networks.filter(n => n.active), ...networks.filter(n => !n.active));
        // Keep an in-flight row and its password field reachable if a scan
        // briefly loses that AP while NetworkManager is associating.
        if (wifiEnabled) {
            for (const old of wifiNetworks) {
                if (((old.ssid + "|" + old.band) === (wifiPendingSsid + "|" + wifiPendingBand) || (old.ssid + "|" + old.band) === (wifiPasswordSsid + "|" + wifiPasswordBand)) && !networks.some(n => wifiRowIdentity(n) === wifiRowIdentity(old)))
                    networks.push(Object.assign({}, old, { active: false, signal: "" }));
            }
        }
        if (JSON.stringify(networks) !== JSON.stringify(wifiNetworks))
            wifiNetworks = networks;

        // Update by row identity so signal changes do not destroy a focused password
        // editor or move an in-flight action onto another delegate.
        for (let i = wifiNetworkRows.count - 1; i >= 0; --i) {
            if (!networks.some(n => wifiRowIdentity(n) === wifiRowIdentity(wifiNetworkRows.get(i))))
                wifiNetworkRows.remove(i);
        }
        for (let i = 0; i < networks.length; ++i) {
            let existing = -1;
            for (let j = i; j < wifiNetworkRows.count; ++j) {
                if (wifiRowIdentity(wifiNetworkRows.get(j)) === wifiRowIdentity(networks[i])) {
                    existing = j;
                    break;
                }
            }
            if (existing < 0)
                wifiNetworkRows.insert(i, networks[i]);
            else {
                if (existing !== i)
                    wifiNetworkRows.move(existing, i, 1);
                wifiNetworkRows.set(i, networks[i]);
            }
        }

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
        const band = wifiPendingBand;
        wifiPendingSsid = "";
        wifiPendingBand = "";
        wifiPendingAction = "";
        if (result.kind === "NEEDPASS") {
            // NetworkManager asked for a secret and nothing answered it, so the
            // panel collects the passphrase itself instead of leaning on an agent.
            actionStatus = "";
            openWifiPasswordPrompt(ssid.length > 0 ? ssid : wifiPasswordSsid, band.length > 0 ? band : wifiPasswordBand, wifiPasswordSubmitted ? (wifiPasswordEnterprise ? "Sign-in failed. Check username and password." : "Wrong password. Try again.") : "");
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

    function isWifiEnterprise(network) {
        return !!network && (network.security || "").indexOf("802.1X") !== -1;
    }

    function openWifiPasswordPrompt(ssid, band, error) {
        if (ssid.length === 0)
            return ;

        wifiPasswordEnterprise = isWifiEnterprise(wifiNetworks.find(network => wifiRowIdentity(network) === (ssid + "|" + band)));
        wifiPasswordSsid = ssid;
        wifiPasswordBand = band;
        wifiPasswordError = error;
        wifiPasswordRequested();
    }

    function closeWifiPasswordPrompt() {
        wifiPasswordEnterprise = false;
        wifiPasswordSsid = "";
        wifiPasswordBand = "";
        wifiPasswordError = "";
        wifiPasswordPending = "";
        wifiPasswordSubmitted = false;
    }

    function submitWifiCredentials(identity, password) {
        const ssid = wifiPasswordSsid;
        const band = wifiPasswordBand;
        if (ssid.length === 0 || wifiBusy)
            return ;

        if (wifiPasswordEnterprise && identity.length === 0) {
            wifiPasswordError = "Enter your username.";
            return ;
        }
        if (password.length === 0) {
            wifiPasswordError = "Enter the network password.";
            return ;
        }
        wifiPasswordError = "";
        wifiPasswordSubmitted = true;
        wifiPendingSsid = ssid;
        wifiPendingBand = band;
        wifiPendingAction = "connect";
        wifiPasswordPending = wifiPasswordEnterprise ? identity + "\n" + password : password;
        actionStatus = "Connecting to " + ssid;
        wifiActionProcess.stdinEnabled = true;
        wifiActionProcess.exec([wifiManagerPath, "connect", wifiPasswordEnterprise ? "--enterprise" : "--password"].concat(wifiBandArgs(band), [ssid]));
    }

    function connectWifi(network) {
        if (wifiBusy || !network || network.ssid.length === 0)
            return ;

        closeWifiPasswordPrompt();
        // A secured network without a profile always ends in a secret request,
        // so ask up front instead of burning an association attempt on it.
        if (!network.active && (network.secured || isWifiEnterprise(network)) && !network.saved) {
            actionStatus = "";
            openWifiPasswordPrompt(network.ssid, network.band, "");
            return ;
        }
        wifiPendingSsid = network.ssid;
        wifiPendingBand = network.band;
        wifiPendingAction = network.active ? "disconnect" : "connect";
        actionStatus = (network.active ? "Disconnecting from " : "Connecting to ") + network.ssid;
        wifiActionProcess.stdinEnabled = false;
        wifiActionProcess.exec(network.active ? [wifiManagerPath, "disconnect", network.ssid] : [wifiManagerPath, "connect"].concat(wifiBandArgs(network.band), [network.ssid]));
    }

    function forgetWifi(ssid) {
        if (wifiBusy || ssid.length === 0)
            return ;

        closeWifiPasswordPrompt();
        wifiPendingSsid = ssid;
        wifiPendingBand = "";
        wifiPendingAction = "forget";
        actionStatus = "Forgetting " + ssid;
        wifiActionProcess.stdinEnabled = false;
        wifiActionProcess.exec([wifiManagerPath, "forget", ssid]);
    }

    function openWifiEditor() {
        if (!utilityProcess.running)
            utilityProcess.exec(["/usr/bin/bash", "-lc", "command -v nm-connection-editor >/dev/null || { echo 'nm-connection-editor is not installed' >&2; exit 1; }; nm-connection-editor >/dev/null 2>&1 &"]);

    }

    ListModel { id: wifiNetworkRows }

    Timer {
        interval: 1000
        running: root.scanning
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshWifiLink()
    }

    Timer {
        interval: 1000
        running: root.scanning
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshAp()
    }

    Timer {
        id: apPassphraseHideTimer
        interval: 15 * 1000
        repeat: false
        onTriggered: root.hideApPassphrase()
    }

    Process {
        id: wifiLinkProcess
        onExited: root.parseWifiLink(wifiLinkStdout.text)
        stdout: StdioCollector {
            id: wifiLinkStdout
            waitForEnd: true
        }
    }

    Process {
        id: apStatusProcess
        onExited: function(exitCode, exitStatus) {
            if (exitCode === 0 && !root.apBusy)
                root.parseApStatus(apStatusStdout.text);
        }
        stdout: StdioCollector {
            id: apStatusStdout
            waitForEnd: true
        }
    }

    Process {
        id: apProbeProcess
        onExited: function(exitCode, exitStatus) {
            if (exitCode === 0)
                root.parseApProbe(apProbeStdout.text);
        }
        stdout: StdioCollector {
            id: apProbeStdout
            waitForEnd: true
        }
    }

    Process {
        id: apActionProcess
        onExited: function(exitCode, exitStatus) {
            root.handleApAction(apActionStdout.text + "\n" + apActionStderr.text, exitCode);
        }
        stdout: StdioCollector {
            id: apActionStdout
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: apActionStderr
            waitForEnd: true
        }
    }

    Process {
        id: apPassphraseProcess
        onExited: function(exitCode, exitStatus) {
            root.handleApConfig(apPassphraseStdout.text, exitCode);
        }
        stdout: StdioCollector {
            id: apPassphraseStdout
            waitForEnd: true
        }
    }

    // nmcli monitor and Bluetooth adapter signals keep the top bar current.
    // This slow tick catches rfkill changes while bluetoothd is down and an
    // AP whose hostapd died.
    Timer {
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.refreshConnectivity();
            root.refreshApProbe();
        }
    }

    Timer {
        interval: 3000
        running: root.scanning
        repeat: true
        onTriggered: root.refreshWifiNetworks(false)
    }

    Timer {
        id: connectivityDebounce
        interval: 250
        repeat: false
        onTriggered: root.refreshConnectivity()
    }

    Timer {
        id: nmMonitorRetryTimer
        interval: 5000
        repeat: false
        onTriggered: nmMonitorProcess.running = true
    }

    Timer {
        id: apProbeRetryTimer
        interval: 2000
        repeat: false
        onTriggered: root.refreshApProbe()
    }

    Process {
        id: nmMonitorProcess
        command: ["nmcli", "monitor"]
        running: true
        stdout: SplitParser {
            onRead: connectivityDebounce.restart()
        }
        onExited: nmMonitorRetryTimer.restart()
    }

    Timer {
        id: actionStatusTimer

        interval: 2600
        repeat: false
        onTriggered: root.actionStatus = ""
    }

    Process {
        id: connectivityProcess

        onExited: {
            root.parseConnectivity(connectivityStdout.text);
            if (root.connectivityDirty) {
                root.connectivityDirty = false;
                root.refreshConnectivity();
            }
        }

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

        // Credentials go in on stdin so they never land in the argument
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

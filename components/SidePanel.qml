import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import "sidepanel"

PopupWindow {
    id: sidePanel

    signal englishInputFocusChanged(bool focused)
    signal wifiPasswordRequested()

    property bool open: false
    property bool closing: false
    property var anchorWindow
    property color backgroundColor: "#92333F36"
    property color backgroundColorAlt: "#3A596756"
    property color borderColor: "#42FFFFFF"
    property color softBorderColor: "#24FFFFFF"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color accentColor: "#8FEA63"
    property color accentAltColor: "#78E6B0"
    property color secondaryAccentColor: "#78E6B0"
    property color tertiaryAccentColor: "#D7A6FF"
    property color cardColor: "#2F596351"
    property color mutedCardColor: "#283F4A3F"
    property color activeFillColor: "#52D8E7B0"
    property color offFillColor: "#28FFFFFF"
    property color warningColor: "#F26D6D"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property int textSize: 15
    property int barRadius: Tokens.radiusBar
    property bool quietMode: false
    property bool composeMode: true
    property bool dockMode: false
    property real cpuAverageUsage: 0
    property var cpuPrevStats: ({
    })
    property real memoryUsage: 0
    property string memoryAvailableText: "0 GiB"
    property real batteryRemaining: 0
    property string batteryRemainingText: "N/A"
    property var currentTime: new Date()
    property string uptimeText: "UP FOR"
    property bool weatherAvailable: false
    property string weatherTemperatureText: ""
    property string weatherSummary: ""
    property string weatherLocation: ""
    property string weatherKind: ""
    property string weatherStatus: ""
    property bool weatherVideoEnabled: true
    property var weatherVideoModes: ({})
    property var weatherVideoPaths: ({})
    property string dynamicAccentMode: "tonal"
    property string dynamicAccentBaseColor: "#1F2A24"
    property string wallpaperTransitionType: "fade"
    property real wallpaperTransitionDuration: 0.7
    property int wallpaperTransitionFps: 60
    property string selectedLaunchPage: "main"
    property bool wallpaperMode: false
    property string wallpaperRoot: "/usr/share/wallpapers"
    property string wallpaperDir: wallpaperRoot
    property var wallpaperEntries: []
    property string wallpaperStatus: "Wallpaper"
    property string wallpaperViewMode: "favorites"
    property var favoriteWallpapers: []
    property var wallpaperPaletteCache: ({})
    property var wallpaperPaletteQueue: []
    property string wallpaperPalettePath: ""
    property bool wifiEnabled: false
    property bool wifiConnected: false
    property string wifiStatusText: "Checking"
    property bool connectivityReady: false
    property bool vpnActive: false
    property bool networkConnected: false
    property string networkStatusText: "Checking"
    property bool bluetoothEnabled: false
    property bool bluetoothAvailable: true
    property string bluetoothStatusText: "Checking"
    property string connectivityMode: ""
    property var wifiNetworks: []
    property var bluetoothDevices: []
    property var notificationExpandedGroups: ({})
    readonly property var trackedNotifications: notificationServer.trackedNotifications.values
    property string connectionActionStatus: ""
    property string wifiListMessage: ""
    property string wifiPasswordSsid: ""
    property string wifiPasswordError: ""
    property string wifiPasswordPending: ""
    property string wifiPendingSsid: ""
    property bool wifiPasswordSubmitted: false
    readonly property bool wifiBusy: wifiActionProcess.running || wifiToggleProcess.running
    readonly property string wifiManagerPath: Quickshell.shellDir + "/scripts/wifi-manager.sh"
    property var launchItems: [{
        "icon": "volume-2",
        "label": "Volume",
        "action": "volume"
    }, {
        "icon": "bell",
        "label": "Notifications",
        "action": "notifications"
    }, {
        "icon": "image",
        "label": "Wallpaper",
        "action": "wallpaper"
    }, {
        "icon": "activity",
        "label": "App Activity",
        "action": "activity"
    }]
    readonly property int panelWidth: 392
    readonly property int panelHeight: 676
    readonly property int launchpadWidth: 54
    readonly property int contentGap: Tokens.space3
    readonly property int cardRadius: Tokens.radiusCard
    readonly property int tileRadius: Tokens.radiusTile
    readonly property int railButtonSize: Tokens.controlLarge
    readonly property int slideOffset: panelWidth + 24
    readonly property real contentOpacity: open ? 1 : 0
    readonly property color panelBackgroundColor: backgroundColor
    readonly property color panelBackgroundAltColor: backgroundColorAlt
    readonly property color panelCardColor: cardColor
    readonly property color panelMutedCardColor: mutedCardColor
    readonly property color panelActiveFillColor: activeFillColor
    readonly property color panelOffFillColor: offFillColor
    readonly property color panelActiveBorderColor: borderColor

    signal settingsRequested()
    signal workspaceRequested()
    signal launchpadRequested()
    signal wallpaperSelected(string path)
    signal wallpaperFavoritesSelected(var paths)
    signal panelStateChanged(string page, string wallpaperDir, string wallpaperViewMode)
    signal notificationReceived(var notification)

    onDynamicAccentModeChanged: {
        wallpaperPaletteCache = {};
        wallpaperPaletteQueue = [];
        wallpaperPalettePath = "";
    }
    onSelectedLaunchPageChanged: {
        wallpaperMode = selectedLaunchPage === "wallpaper";
        panelStateChanged(selectedLaunchPage, wallpaperDir, wallpaperViewMode);
    }
    onWallpaperDirChanged: panelStateChanged(selectedLaunchPage, wallpaperDir, wallpaperViewMode)
    onWallpaperViewModeChanged: panelStateChanged(selectedLaunchPage, wallpaperDir, wallpaperViewMode)

    // Deprecated. Every offset from -4 down clamps to 11px, so the whole lower
    // half of the scale collapsed into one size. Side-panel pages now use the
    // explicit Tokens.text* roles instead; this stays only for callers outside
    // the side panel that have not been migrated yet.
    function fontSize(offset) {
        return Math.max(11, textSize + offset);
    }

    function toggle() {
        if (open) {
            closePanel();
            return ;
        }
        closeTimer.stop();
        closing = false;
        open = true;
        refreshProcess.exec(["/usr/bin/bash", "-lc", "printf 'hyprland'"]);
        refreshCpu();
        refreshConnectivity();
        refreshWeather();
        if (wallpaperMode)
            loadWallpaperDir(wallpaperDir);
        if (selectedLaunchPage === "activity")
            activityCanvas.refresh();
    }

    function closePanel() {
        if (!open)
            return ;

        closing = true;
        open = false;
        closeTimer.restart();
    }

    function runLaunchAction(item) {
        selectLaunchPage(item.action);
    }

    function selectLaunchPage(page) {
        selectedLaunchPage = page;
        connectivityMode = "";
        wallpaperMode = page === "wallpaper";
        if (wallpaperMode) {
            wallpaperViewMode = "favorites";
            loadWallpaperDir(wallpaperDir);
        }
    }

    function runCommand(command) {
        commandProcess.exec(["/usr/bin/bash", "-lc", command]);
        closePanel();
    }

    function openWallpaperBrowser() {
        connectivityMode = "";
        selectedLaunchPage = "wallpaper";
        wallpaperMode = true;
        wallpaperViewMode = "favorites";
        loadWallpaperDir(wallpaperDir);
    }

    function closeWallpaperBrowser() {
        selectedLaunchPage = "main";
        wallpaperMode = false;
    }

    function closeLaunchPage() {
        selectedLaunchPage = "main";
        wallpaperMode = false;
        connectivityMode = "";
    }

    function clamp01(value) {
        return Math.max(0, Math.min(1, value));
    }

    function nodeTitle(node) {
        if (!node)
            return "Unavailable";

        if (node.description && node.description.length > 0)
            return node.description;

        if (node.nickname && node.nickname.length > 0)
            return node.nickname;

        if (node.name && node.name.length > 0)
            return node.name;

        return "Audio";
    }

    function nodeSubtitle(node) {
        if (!node)
            return "No device";

        if (node.isStream)
            return node.properties && node.properties["application.name"] ? node.properties["application.name"] : "Application stream";

        return node.isSink ? "Output device" : "Input device";
    }

    function setNodeVolume(node, value) {
        if (!node || !node.audio)
            return;

        node.audio.volume = clamp01(value);
    }

    function toggleNodeMute(node) {
        if (!node || !node.audio)
            return;

        node.audio.muted = !node.audio.muted;
    }

    function cleanNotificationText(text) {
        if (!text)
            return "";

        return text.replace(/<[^>]*>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").trim();
    }

    function notificationActionText(action) {
        if (!action || typeof action.text !== "string")
            return "";

        return action.text.trim();
    }

    function visibleNotificationActions(notification) {
        const actions = notification && notification.actions ? notification.actions : [];
        const visibleActions = [];
        for (let i = 0; i < actions.length; i++) {
            if (notificationActionText(actions[i]).length > 0)
                visibleActions.push(actions[i]);
        }
        return visibleActions;
    }

    function notificationGroupKey(notification) {
        if (!notification)
            return "unknown";

        if (notification.desktopEntry && notification.desktopEntry.length > 0)
            return "desktop:" + notification.desktopEntry.toLowerCase();

        if (notification.appName && notification.appName.length > 0)
            return "app:" + notification.appName.toLowerCase();

        return "unknown";
    }

    function notificationAppName(notification) {
        return notification && notification.appName && notification.appName.length > 0 ? notification.appName : "Application";
    }

    function notificationGroups(notifications) {
        const values = notifications || [];
        const groups = [];
        const byKey = {};

        for (let i = 0; i < values.length; i++) {
            const notification = values[i];
            const key = notificationGroupKey(notification);
            if (!byKey[key]) {
                byKey[key] = {
                    "key": key,
                    "appName": notificationAppName(notification),
                    "notifications": []
                };
                groups.push(byKey[key]);
            }
            byKey[key].notifications.push(notification);
        }

        return groups;
    }

    function notificationGroupExpanded(key) {
        return !!notificationExpandedGroups[key];
    }

    function toggleNotificationGroup(key) {
        const next = Object.assign({}, notificationExpandedGroups);
        next[key] = !next[key];
        notificationExpandedGroups = next;
    }

    function loadWallpaperDir(path) {
        if (wallpaperListProcess.running)
            return ;

        wallpaperDir = path;
        wallpaperListProcess.exec(["/usr/bin/bash", "-lc", "{ find \"$1\" -mindepth 1 -maxdepth 1 -type d -printf 'D\\t%f\\t%p\\t0\\n' | sort -f -k2; find \"$1\" -mindepth 1 -maxdepth 1 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) -printf 'I\\t%f\\t%p\\t%s\\n' | sort -f -k2; }", "_", path]);
    }

    function parseWallpaperEntries(rawText) {
        wallpaperEntries = rawText.split("\n").filter(function(line) {
            return line.length > 0;
        }).map(function(line) {
            const parts = line.split("\t");
            return {
                "type": parts[0] === "D" ? "dir" : "image",
                "name": parts.length > 1 ? parts[1] : line,
                "path": parts.length > 2 ? parts[2] : "",
                "size": parts.length > 3 ? Number(parts[3]) : 0
            };
        });
        if (wallpaperEntries.length === 0)
            wallpaperStatus = "Empty folder";

    }

    function wallpaperEntryForPath(path) {
        return {
            "type": "image",
            "name": wallpaperName(path),
            "path": path,
            "size": 0
        };
    }

    function favoriteWallpaperEntries() {
        return (favoriteWallpapers || []).map(function(path) {
            return wallpaperEntryForPath(path);
        });
    }

    function wallpaperListModel() {
        return wallpaperViewMode === "favorites" ? favoriteWallpaperEntries() : wallpaperEntries;
    }

    function isFavoriteWallpaper(path) {
        const favorites = favoriteWallpapers || [];
        for (let i = 0; i < favorites.length; i++) {
            if (favorites[i] === path)
                return true;
        }
        return false;
    }

    function toggleFavoriteWallpaper(path) {
        if (!path || path.length === 0)
            return;

        const favorites = (favoriteWallpapers || []).slice();
        const index = favorites.indexOf(path);
        if (index >= 0)
            favorites.splice(index, 1);
        else
            favorites.unshift(path);

        wallpaperFavoritesSelected(favorites);
    }

    function wallpaperName(path) {
        const pieces = path.split("/");
        return pieces.length > 0 ? pieces[pieces.length - 1] : "Wallpaper";
    }

    function parentDir(path) {
        if (path === wallpaperRoot)
            return wallpaperRoot;

        const index = path.lastIndexOf("/");
        return index <= 0 ? wallpaperRoot : path.slice(0, index);
    }

    function wallpaperFolderLabel() {
        return wallpaperDir === wallpaperRoot ? "/usr/share/wallpapers" : wallpaperName(wallpaperDir);
    }

    function fileUrl(path) {
        return "file://" + encodeURI(path);
    }

    function fileSizeText(bytes) {
        if (!bytes || bytes <= 0)
            return "";

        if (bytes >= 1073741824)
            return (bytes / 1073741824).toFixed(1) + " GB";

        if (bytes >= 1048576)
            return (bytes / 1048576).toFixed(1) + " MB";

        if (bytes >= 1024)
            return Math.round(bytes / 1024) + " KB";

        return bytes + " B";
    }

    function wallpaperPaletteKey(path) {
        return dynamicAccentMode + "\t" + dynamicAccentBaseColor + "\t" + path;
    }

    function wallpaperPalette(path) {
        const key = wallpaperPaletteKey(path);
        return wallpaperPaletteCache && wallpaperPaletteCache[key] ? wallpaperPaletteCache[key] : {};
    }

    function queueWallpaperPalette(path) {
        if (!path || path.length === 0)
            return;

        const key = wallpaperPaletteKey(path);
        if (wallpaperPaletteCache[key])
            return;

        for (let i = 0; i < wallpaperPaletteQueue.length; i++) {
            if (wallpaperPaletteQueue[i] === path)
                return;
        }

        const nextQueue = wallpaperPaletteQueue.slice();
        nextQueue.push(path);
        wallpaperPaletteQueue = nextQueue;
        wallpaperPaletteTimer.restart();
    }

    function sampleNextWallpaperPalette() {
        if (wallpaperPaletteProcess.running || wallpaperPaletteQueue.length === 0)
            return;

        const nextQueue = wallpaperPaletteQueue.slice();
        wallpaperPalettePath = nextQueue.shift();
        wallpaperPaletteQueue = nextQueue;
        wallpaperPaletteProcess.exec(["/usr/bin/bash", "-lc", "\"$HOME/.config/quickshell/gaia-extract-accent.sh\" --preview --base \"$1\" --mode \"$2\" \"$3\"", "_", dynamicAccentBaseColor, dynamicAccentMode, wallpaperPalettePath]);
    }

    function parseWallpaperPalette(rawText) {
        const key = wallpaperPaletteKey(wallpaperPalettePath);
        const palette = {};

        for (const line of rawText.trim().split("\n")) {
            if (line.length === 0)
                continue;

            const parts = line.split("\t");
            const name = parts[0];
            const value = parts.length > 1 ? parts.slice(1).join("\t") : "";
            if (value.match(/^#[0-9A-Fa-f]{6}$/))
                palette[name] = value;
        }

        if (palette.accent) {
            const nextCache = Object.assign({}, wallpaperPaletteCache);
            nextCache[key] = palette;
            wallpaperPaletteCache = nextCache;
        }

        wallpaperPalettePath = "";
        wallpaperPaletteTimer.restart();
    }

    function wallpaperMetaText(entry, width, height) {
        const resolution = width > 0 && height > 0 ? Math.round(width) + "x" + Math.round(height) : "";
        const size = entry ? fileSizeText(entry.size) : "";
        if (resolution.length > 0 && size.length > 0)
            return resolution + " / " + size;

        return resolution.length > 0 ? resolution : size;
    }

    function selectWallpaper(path) {
        if (path.length === 0)
            return ;

        wallpaperStatus = wallpaperName(path);
        wallpaperSelected(path);
        const transitionType = wallpaperTransitionType.length > 0 ? wallpaperTransitionType : "fade";
        const transitionDuration = Math.max(0, Math.min(5, Number(wallpaperTransitionDuration) || 0.7));
        const transitionFps = Math.max(15, Math.min(240, Number(wallpaperTransitionFps) || 60));
        setWallpaperProcess.exec(["/usr/bin/bash", "-lc", "awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\" || (awww-daemon >/dev/null 2>&1 & sleep 0.3; awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\")", "_", path, transitionType, String(transitionDuration), String(transitionFps)]);
    }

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
        bluetoothAvailable = nextBluetoothAvailable;
        bluetoothEnabled = nextBluetoothEnabled;
        bluetoothStatusText = nextBluetoothStatusText;
        connectivityReady = true;
    }

    function toggleWifi() {
        if (wifiBusy)
            return ;

        closeWifiPasswordPrompt();
        connectionActionStatus = wifiEnabled ? "Turning Wi-Fi off" : "Turning Wi-Fi on";
        wifiToggleProcess.exec([wifiManagerPath, "radio", wifiEnabled ? "off" : "on"]);
    }

    function toggleBluetooth() {
        if (!bluetoothToggleProcess.running)
            bluetoothToggleProcess.exec(["/usr/bin/bash", "-lc", "rfkill \"$1\" bluetooth", "_", bluetoothEnabled ? "block" : "unblock"]);

    }

    function openConnectivityManager(mode) {
        wallpaperMode = false;
        connectivityMode = mode;
        connectionActionStatus = "";
        closeWifiPasswordPrompt();
        if (connectivityMode === "wifi") {
            refreshWifiNetworks(true);
        } else if (connectivityMode === "bluetooth") {
            startBluetoothDiscovery();
            refreshBluetoothDevices();
        }
    }

    function closeConnectivityManager() {
        connectivityMode = "";
        connectionActionStatus = "";
        closeWifiPasswordPrompt();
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
            connectionActionStatus = "";
            openWifiPasswordPrompt(ssid.length > 0 ? ssid : wifiPasswordSsid, wifiPasswordSubmitted ? "Wrong password. Try again." : "");
        } else if (result.kind === "OK") {
            closeWifiPasswordPrompt();
            connectionActionStatus = result.message;
            connectionStatusTimer.restart();
        } else {
            const message = result.message.length > 0 ? result.message : "Wi-Fi action failed.";
            if (wifiPasswordSsid.length > 0)
                wifiPasswordError = message;
            else
                connectionActionStatus = message;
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
        connectionActionStatus = "Connecting to " + ssid;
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
            connectionActionStatus = "";
            openWifiPasswordPrompt(network.ssid, "");
            return ;
        }
        wifiPendingSsid = network.ssid;
        connectionActionStatus = (network.active ? "Disconnecting from " : "Connecting to ") + network.ssid;
        wifiActionProcess.stdinEnabled = false;
        wifiActionProcess.exec([wifiManagerPath, network.active ? "disconnect" : "connect", network.ssid]);
    }

    function forgetWifi(ssid) {
        if (wifiBusy || ssid.length === 0)
            return ;

        closeWifiPasswordPrompt();
        wifiPendingSsid = ssid;
        connectionActionStatus = "Forgetting " + ssid;
        wifiActionProcess.stdinEnabled = false;
        wifiActionProcess.exec([wifiManagerPath, "forget", ssid]);
    }

    function openWifiEditor() {
        if (!utilityProcess.running)
            utilityProcess.exec(["/usr/bin/bash", "-lc", "command -v nm-connection-editor >/dev/null || { echo 'nm-connection-editor is not installed' >&2; exit 1; }; nm-connection-editor >/dev/null 2>&1 &"]);

    }

    function startBluetoothDiscovery() {
        if (!bluetoothDiscoveryProcess.running)
            bluetoothDiscoveryProcess.exec(["/usr/bin/bash", "-lc", "busctl call org.bluez /org/bluez/hci0 org.bluez.Adapter1 StartDiscovery >/dev/null 2>&1 || true"]);

    }

    function refreshBluetoothDevices() {
        if (!bluetoothListProcess.running)
            bluetoothListProcess.exec(["/usr/bin/bash", "-lc", "for dev in $(busctl tree org.bluez 2>/dev/null | awk '/\\/org\\/bluez\\/hci0\\/dev_/ {print $NF}' | grep -E '^/org/bluez/hci0/dev_[^/]+$' | sort -u); do name=$(gdbus call --system --dest org.bluez --object-path \"$dev\" --method org.freedesktop.DBus.Properties.Get org.bluez.Device1 Alias 2>/dev/null | sed -E \"s/^\\\\(<'//; s/'>,\\\\)$//\"); connected=$(busctl get-property org.bluez \"$dev\" org.bluez.Device1 Connected 2>/dev/null | awk '{print $2}'); paired=$(busctl get-property org.bluez \"$dev\" org.bluez.Device1 Paired 2>/dev/null | awk '{print $2}'); trusted=$(busctl get-property org.bluez \"$dev\" org.bluez.Device1 Trusted 2>/dev/null | awk '{print $2}'); printf 'btDevice\\t%s\\t%s\\t%s\\t%s\\t%s\\n' \"${connected:-false}\" \"${paired:-false}\" \"${trusted:-false}\" \"${name:-Bluetooth device}\" \"$dev\"; done"]);

    }

    function parseBluetoothDevices(rawText) {
        bluetoothDevices = rawText.split("\n").filter(function(line) {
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

    function connectBluetooth(path, connected, name) {
        if (bluetoothActionProcess.running || path.length === 0)
            return ;

        connectionActionStatus = connected ? "Disconnecting " + name : "Connecting " + name;
        bluetoothActionProcess.exec(["/usr/bin/bash", "-lc", "if [ \"$2\" = true ]; then busctl call org.bluez \"$1\" org.bluez.Device1 Disconnect >/dev/null 2>&1 || true; else busctl call org.bluez \"$1\" org.bluez.Device1 Pair >/dev/null 2>&1 || true; busctl call org.bluez \"$1\" org.freedesktop.DBus.Properties Set ssv org.bluez.Device1 Trusted b true >/dev/null 2>&1 || true; busctl call org.bluez \"$1\" org.bluez.Device1 Connect >/dev/null 2>&1; fi", "_", path, connected ? "true" : "false"]);
    }

    function refreshCpu() {
        if (!cpuProcess.running)
            cpuProcess.exec(["/usr/bin/bash", "-lc", "sed -n '/^cpu/p' /proc/stat; awk '{s=int($1); d=int(s/86400); s%=86400; h=int(s/3600); s%=3600; m=int(s/60); if (d > 0) printf \"uptime\\tUP FOR %dd %02dh %02dm\\n\", d, h, m; else printf \"uptime\\tUP FOR %02dh %02dm\\n\", h, m}' /proc/uptime; awk '/MemTotal:/ {total=$2} /MemAvailable:/ {avail=$2} END {if (total > 0) printf \"mem\\t%.1f\\t%.1f\\n\", (total-avail)*100/total, avail/1048576}' /proc/meminfo; for p in /sys/class/power_supply/*; do [ \"$(cat \"$p/type\" 2>/dev/null)\" = Battery ] || continue; cap=$(cat \"$p/capacity\" 2>/dev/null); if [ -n \"$cap\" ]; then printf 'battery\\t%s\\n' \"$cap\"; break; fi; now=$(cat \"$p/energy_now\" \"$p/charge_now\" 2>/dev/null | head -n1); full=$(cat \"$p/energy_full\" \"$p/charge_full\" 2>/dev/null | head -n1); if [ -n \"$now\" ] && [ -n \"$full\" ] && [ \"$full\" -gt 0 ]; then awk -v n=\"$now\" -v f=\"$full\" 'BEGIN {printf \"battery\\t%.0f\\n\", n*100/f}'; break; fi; done"]);

    }

    function parseCpuStat(rawText) {
        const nextStats = {
        };
        let activeUsageSum = 0;
        let activeUsageCount = 0;
        for (const line of rawText.trim().split("\n")) {
            const parts = line.trim().split(/\s+/);
            if (parts.length >= 3 && parts[0] === "mem") {
                memoryUsage = Number(parts[1]);
                memoryAvailableText = Number(parts[2]).toFixed(1) + " GiB";
                continue;
            }
            if (parts.length >= 2 && parts[0] === "uptime") {
                uptimeText = parts.slice(1).join(" ");
                continue;
            }
            if (parts.length >= 2 && parts[0] === "battery") {
                batteryRemaining = Math.max(0, Math.min(100, Number(parts[1])));
                batteryRemainingText = Math.round(batteryRemaining) + "%";
                continue;
            }
            if (parts.length < 8 || !parts[0].match(/^cpu[0-9]*$/))
                continue;

            const name = parts[0];
            const user = Number(parts[1]);
            const nice = Number(parts[2]);
            const system = Number(parts[3]);
            const idle = Number(parts[4]);
            const iowait = Number(parts[5]);
            const irq = Number(parts[6]);
            const softirq = Number(parts[7]);
            const steal = parts.length > 8 ? Number(parts[8]) : 0;
            const idleAll = idle + iowait;
            const total = user + nice + system + idle + iowait + irq + softirq + steal;
            const previous = cpuPrevStats[name];
            nextStats[name] = {
                "idle": idleAll,
                "total": total
            };
            if (!previous)
                continue;

            const totalDelta = total - previous.total;
            const idleDelta = idleAll - previous.idle;
            if (totalDelta <= 0)
                continue;

            const usage = Math.max(0, Math.min(100, (totalDelta - idleDelta) * 100 / totalDelta));
            if (name !== "cpu" && usage > 0) {
                activeUsageSum += usage;
                activeUsageCount += 1;
            }
        }
        if (activeUsageCount > 0)
            cpuAverageUsage = activeUsageSum / activeUsageCount;
        else if (Object.keys(cpuPrevStats).length > 0)
            cpuAverageUsage = 0;
        cpuPrevStats = nextStats;
    }

    function clockPart(format) {
        return Qt.formatDateTime(currentTime, format);
    }

    function weatherVideoSource() {
        let kind = weatherKind.length > 0 ? weatherKind : "cloud";
        const videoKey = kind;
        const customPath = weatherVideoPaths && weatherVideoPaths[videoKey] ? weatherVideoPaths[videoKey] : "";
        const mode = weatherVideoModes && weatherVideoModes[videoKey] ? weatherVideoModes[videoKey] : "default";
        if (mode === "custom" && customPath.length > 0)
            return customPath.charAt(0) === "/" ? "file://" + customPath : "file:///" + customPath;

        if (kind === "partly")
            kind = "cloud";
        return Qt.resolvedUrl("../assets/weather-video/" + kind + ".webm");
    }

    function weatherIconName() {
        switch (weatherKind) {
        case "clear":
            return "sun";
        case "partly":
            return "cloud-sun";
        case "fog":
            return "cloud-fog";
        case "rain":
            return "cloud-rain";
        case "snow":
            return "cloud-snow";
        case "storm":
            return "cloud-lightning";
        default:
            return "cloud";
        }
    }

    function refreshWeather() {
        if (!weatherProcess.running)
            weatherProcess.exec(["/home/hyprhyunwoo/.config/quickshell/scripts/local-weather.sh"]);

    }

    function parseWeather(rawText) {
        const lines = rawText.trim().split("\n").filter(function(line) {
            return line.length > 0;
        });
        const line = lines.length > 0 ? lines[lines.length - 1] : "";
        const parts = line.split("\t");
        if (parts.length >= 6 && parts[0] === "weather") {
            const temperature = Number(parts[1]);
            weatherAvailable = !isNaN(temperature);
            weatherTemperatureText = Math.round(temperature) + "°";
            weatherKind = parts[3].length > 0 ? parts[3] : "cloud";
            weatherSummary = parts[4];
            weatherLocation = parts.slice(5).join("\t");
            weatherStatus = "";
        } else {
            weatherAvailable = false;
            weatherTemperatureText = "";
            weatherKind = "";
            weatherSummary = "";
            weatherLocation = "";
            weatherStatus = parts.length > 1 ? parts.slice(1).join("\t") : "Weather unavailable";
        }
    }

    anchor.window: anchorWindow
    anchor.rect.x: anchorWindow && anchorWindow.screen ? anchorWindow.screen.width - implicitWidth : 0
    anchor.rect.y: 0
    implicitWidth: panelWidth + slideOffset
    implicitHeight: anchorWindow && anchorWindow.screen ? anchorWindow.screen.height : 1080
    color: "transparent"
    visible: open || closing
    HyprlandWindow.visibleMask: Region {
        x: Math.round(panel.x)
        y: Math.round(panel.y)
        width: Math.round(panel.width)
        height: Math.round(panel.height)
        radius: sidePanel.barRadius
    }
    BackgroundEffect.blurRegion: Region {
        x: Math.round(panel.x)
        y: Math.round(panel.y)
        width: Math.round(panel.width)
        height: Math.round(panel.height)
        radius: sidePanel.barRadius
    }

    Timer {
        id: closeTimer

        interval: 220
        repeat: false
        onTriggered: sidePanel.closing = false
    }

    Timer {
        id: cpuTimer

        interval: 1000
        running: true
        repeat: true
        onTriggered: sidePanel.refreshCpu()
    }

    Timer {
        id: connectivityTimer

        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            sidePanel.refreshConnectivity();
            if (sidePanel.connectivityMode === "wifi")
                sidePanel.refreshWifiNetworks(false);
            else if (sidePanel.connectivityMode === "bluetooth")
                sidePanel.refreshBluetoothDevices();
        }
    }

    Timer {
        id: connectionStatusTimer

        interval: 2600
        repeat: false
        onTriggered: sidePanel.connectionActionStatus = ""
    }

    Timer {
        id: bluetoothDiscoveryRefreshTimer

        interval: 1800
        repeat: false
        onTriggered: sidePanel.refreshBluetoothDevices()
    }

    Timer {
        id: clockTimer

        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: sidePanel.currentTime = new Date()
    }

    Timer {
        id: weatherTimer

        interval: 600000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: sidePanel.refreshWeather()
    }

    Timer {
        id: weatherStartupRefreshTimer

        interval: 12000
        running: true
        repeat: false
        onTriggered: sidePanel.refreshWeather()
    }

    NotificationServer {
        id: notificationServer

        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true
        onNotification: function(notification) {
            notification.tracked = true;
            if (!notification.lastGeneration)
                sidePanel.notificationReceived(notification);
        }
    }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    Process {
        id: commandProcess
    }

    Process {
        id: refreshProcess
    }

    Process {
        id: cpuProcess

        onExited: sidePanel.parseCpuStat(cpuStdout.text)

        stdout: StdioCollector {
            id: cpuStdout

            waitForEnd: true
        }

    }

    Process {
        id: wallpaperListProcess

        onExited: sidePanel.parseWallpaperEntries(wallpaperListStdout.text)

        stdout: StdioCollector {
            id: wallpaperListStdout

            waitForEnd: true
        }

    }

    Process {
        id: setWallpaperProcess
    }

    Timer {
        id: wallpaperPaletteTimer

        interval: 90
        repeat: false
        onTriggered: sidePanel.sampleNextWallpaperPalette()
    }

    Process {
        id: wallpaperPaletteProcess

        onExited: sidePanel.parseWallpaperPalette(wallpaperPaletteStdout.text + "\n" + wallpaperPaletteStderr.text)

        stdout: StdioCollector {
            id: wallpaperPaletteStdout

            waitForEnd: true
        }

        stderr: StdioCollector {
            id: wallpaperPaletteStderr

            waitForEnd: true
        }
    }

    Process {
        id: connectivityProcess

        onExited: sidePanel.parseConnectivity(connectivityStdout.text)

        stdout: StdioCollector {
            id: connectivityStdout

            waitForEnd: true
        }

    }

    Process {
        id: wifiToggleProcess

        onExited: sidePanel.handleWifiResult(wifiToggleStdout.text + "\n" + wifiToggleStderr.text)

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
        id: bluetoothToggleProcess

        onExited: {
            sidePanel.refreshConnectivity();
            sidePanel.refreshBluetoothDevices();
        }
    }

    Process {
        id: weatherProcess

        onExited: sidePanel.parseWeather(weatherStdout.text + "\n" + weatherStderr.text)

        stdout: StdioCollector {
            id: weatherStdout

            waitForEnd: true
        }

        stderr: StdioCollector {
            id: weatherStderr

            waitForEnd: true
        }

    }

    Process {
        id: utilityProcess

        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0)
                sidePanel.connectionActionStatus = utilityStderr.text.trim().split("\n")[0];

        }

        stderr: StdioCollector {
            id: utilityStderr

            waitForEnd: true
        }

    }

    Process {
        id: wifiListProcess

        onExited: sidePanel.parseWifiNetworks(wifiListStdout.text)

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
            if (sidePanel.wifiPasswordPending.length === 0)
                return ;

            write(sidePanel.wifiPasswordPending + "\n");
            sidePanel.wifiPasswordPending = "";
            stdinEnabled = false;
        }
        onExited: sidePanel.handleWifiResult(wifiActionStdout.text + "\n" + wifiActionStderr.text)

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
        id: bluetoothDiscoveryProcess

        onExited: bluetoothDiscoveryRefreshTimer.restart()
    }

    Process {
        id: bluetoothListProcess

        onExited: sidePanel.parseBluetoothDevices(bluetoothListStdout.text)

        stdout: StdioCollector {
            id: bluetoothListStdout

            waitForEnd: true
        }

    }

    Process {
        id: bluetoothActionProcess

        onExited: {
            sidePanel.connectionActionStatus = "";
            sidePanel.refreshConnectivity();
            sidePanel.refreshBluetoothDevices();
        }
    }

    HyprlandFocusGrab {
        active: sidePanel.open
        windows: [sidePanel]
        onCleared: sidePanel.closePanel()
    }

    Item {
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            color: "transparent"
            opacity: 0

            MouseArea {
                anchors.fill: parent
                enabled: sidePanel.open
                onClicked: sidePanel.closePanel()
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: 160
                    easing.type: Easing.OutCubic
                }

            }

        }

        Rectangle {
            id: panel

            width: sidePanel.panelWidth
            height: Math.min(sidePanel.panelHeight, parent.height - 48)
            x: sidePanel.open ? parent.width - width - 18 : parent.width + 12
            y: Math.round((parent.height - height) / 2)
            radius: sidePanel.barRadius
            color: sidePanel.panelBackgroundColor
            border.color: sidePanel.borderColor
            border.width: 2
            clip: true

            Item {
                anchors.fill: parent
                anchors.margins: Tokens.padPanel
                opacity: sidePanel.contentOpacity

                Item {
                    id: launchpad

                    width: sidePanel.launchpadWidth
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom

                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 1
                        color: sidePanel.softBorderColor
                        opacity: 0.58
                    }

                    Column {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.topMargin: Tokens.space2
                        spacing: Tokens.padPanel

                        Repeater {
                            model: sidePanel.launchItems

                            RailIconButton {
                                required property var modelData

                                iconName: modelData.icon
                                tooltipText: modelData.label
                                selected: modelData.action === sidePanel.selectedLaunchPage
                                onClicked: sidePanel.runLaunchAction(modelData)
                            }

                        }

                    }

                    RailIconButton {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Tokens.space2
                        anchors.horizontalCenter: parent.horizontalCenter
                        iconName: "rocket"
                        tooltipText: "Launchpad"
                        selected: false
                        onClicked: sidePanel.launchpadRequested()
                    }

                }

                SidePanelVolumePage {
                    id: volumeCanvas

                    anchors.left: launchpad.right
                    anchors.leftMargin: sidePanel.contentGap
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    panel: sidePanel
                    visible: sidePanel.selectedLaunchPage === "volume"
                }

                SidePanelNotificationsPage {
                    id: notificationsCanvas

                    anchors.left: launchpad.right
                    anchors.leftMargin: sidePanel.contentGap
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    panel: sidePanel
                    notifications: sidePanel.trackedNotifications
                    visible: sidePanel.selectedLaunchPage === "notifications"
                }

                SidePanelActivityPage {
                    id: activityCanvas

                    anchors.left: launchpad.right
                    anchors.leftMargin: sidePanel.contentGap
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    panel: sidePanel
                    visible: sidePanel.selectedLaunchPage === "activity"
                }

                SidePanelDashboardPage {
                    id: dashboard

                    anchors.left: launchpad.right
                    anchors.leftMargin: sidePanel.contentGap
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    panel: sidePanel
                    visible: sidePanel.selectedLaunchPage === "main" && !sidePanel.wallpaperMode && sidePanel.connectivityMode.length === 0
                }

                SidePanelConnectivityPage {
                    id: connectivityCanvas

                    anchors.left: launchpad.right
                    anchors.leftMargin: sidePanel.contentGap
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    panel: sidePanel
                    visible: sidePanel.connectivityMode.length > 0
                }

                SidePanelWallpaperPage {
                    id: wallpaperCanvas

                    anchors.left: launchpad.right
                    anchors.leftMargin: sidePanel.contentGap
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    panel: sidePanel
                    visible: sidePanel.wallpaperMode
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }

                }

            }

            Behavior on x {
                NumberAnimation {
                    duration: sidePanel.open ? 250 : 180
                    easing.type: sidePanel.open ? Easing.OutCubic : Easing.InCubic
                }

            }

            Behavior on opacity {
                NumberAnimation {
                    duration: 140
                    easing.type: Easing.OutCubic
                }

            }

        }

    }

    component RailIconButton: IconButton {
        buttonSize: sidePanel.railButtonSize
        cornerRadius: sidePanel.tileRadius
        iconSize: Tokens.iconLarge
        backgroundColor: "transparent"
        hoverColor: sidePanel.panelCardColor
        pressedColor: sidePanel.panelBackgroundAltColor
        selectedColor: sidePanel.panelActiveFillColor
        selectedBorderColor: "transparent"
        hoverBorderWidth: 0
        selectedBorderWidth: 0
        tooltipDirection: "right"
        tooltipBackgroundColor: sidePanel.panelBackgroundColor
        tooltipBorderColor: sidePanel.borderColor
        tooltipTextColor: sidePanel.textColor
        tooltipTextFamily: sidePanel.textFamily
    }

}

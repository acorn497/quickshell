import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import "sidepanel"

PopupWindow {
    id: sidePanel

    signal englishInputFocusChanged(bool focused)

    property bool open: false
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
    property string selectedLaunchPage: "notifications"
    // Which half of the connectivity page is showing, "wifi" or "bluetooth".
    // Purely this panel's navigation state — the radios, their status and the
    // Wi-Fi network list live in ConnectivityService.
    //
    // Never empty. It used to be cleared on leaving the page, purely so the
    // two scan gates below went quiet; connectivityVisible does that now, and
    // an empty value only created work - the page's every "wifi or bluetooth"
    // ternary fell to bluetooth, so it had to be refilled on entry, which
    // overwrote the restored mode before its binding had even evaluated.
    property string connectivityMode: "wifi"
    // Both scan gates. The page being *reachable* is not enough: the mode is
    // pushed in from persistence, so it can name a half while the panel is
    // closed or another page is showing.
    readonly property bool connectivityVisible: open && selectedLaunchPage === "connectivity"
    // Every page the rail can reach. With the dashboard gone there is no
    // landing page behind these, so Connectivity is promoted out of the
    // dashboard card it used to hang off - it is the only way into network
    // selection and bluetooth pairing.
    //
    // Wi-Fi and Bluetooth are one page in two modes, but they get a rail entry
    // each: the page has no mode switch of its own, so the Bluetooth half was
    // unreachable once the dashboard's pair of entry buttons went away and a
    // single "Connectivity" rail icon was all that was left. `mode` is what
    // marks an item as one of the two.
    property var launchItems: [{
        "icon": "bell",
        "label": "Notifications",
        "action": "notifications"
    }, {
        "icon": "wifi",
        "label": "Wi-Fi",
        "action": "connectivity",
        "mode": "wifi"
    }, {
        "icon": "bluetooth",
        "label": "Bluetooth",
        "action": "connectivity",
        "mode": "bluetooth"
    }, {
        "icon": "volume-2",
        "label": "Volume",
        "action": "volume"
    }]
    readonly property int panelWidth: 392
    readonly property int panelHeight: 676
    readonly property int launchpadWidth: 54
    readonly property int contentGap: Tokens.space3
    readonly property int cardRadius: Tokens.radiusCard
    readonly property int tileRadius: Tokens.radiusTile
    readonly property int railButtonSize: Tokens.controlLarge
    // Gap between the panel and the screen edge. The window used to be a
    // full panel-width wider to give the slide somewhere to come from,
    // which left ~400px of transparent window that swallowed clicks
    // instead of dismissing through the focus grab.
    readonly property int panelMargin: 18
    // How far the entrance overshoot reaches past the panel's resting bounds.
    // The 18px margin already leaves the window room for it; what needs it is
    // the mask/blur region below, which is sized from the unscaled panel.
    readonly property int overshootRoom: Math.ceil(Math.max(panelWidth, panelHeight) * Tokens.modalOvershootRoom / 2)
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
    signal panelStateChanged(string page)
    // Which half of the connectivity page the rail is on. Mirrored out for
    // persistence like panelStateChanged, so restoring "connectivity" doesn't
    // always land on Wi-Fi now that Bluetooth is its own rail destination.
    signal connectivityStateChanged(string mode)

    onSelectedLaunchPageChanged: panelStateChanged(selectedLaunchPage)
    onConnectivityModeChanged: connectivityStateChanged(connectivityMode)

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
        open = true;
        refreshProcess.exec(["/usr/bin/bash", "-lc", "printf 'hyprland'"]);
        refreshCpu();
        ConnectivityService.refreshConnectivity();
        WeatherService.refresh();
    }

    function closePanel() {
        if (!open)
            return ;

        open = false;
    }

    function runLaunchAction(item) {
        if (item.mode) {
            openConnectivityManager(item.mode);
            return ;
        }
        selectLaunchPage(item.action);
    }

    // Only for the pages that are not one of the connectivity halves - those
    // go through openConnectivityManager, which owns both the mode and the
    // rescan that entering the page should trigger.
    function selectLaunchPage(page) {
        selectedLaunchPage = page;
    }

    function runCommand(command) {
        commandProcess.exec(["/usr/bin/bash", "-lc", command]);
        closePanel();
    }

    // Back out of a page. The dashboard used to be behind every page; with it
    // gone there is nothing to return to, so the button closes the panel.
    function closeLaunchPage() {
        closePanel();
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

    function openConnectivityManager(mode) {
        selectedLaunchPage = "connectivity";
        connectivityMode = mode;
        ConnectivityService.actionStatus = "";
        ConnectivityService.closeWifiPasswordPrompt();
        if (connectivityMode === "wifi") {
            ConnectivityService.refreshWifiNetworks(true);
        } else if (connectivityMode === "bluetooth") {
            BluetoothService.startDiscovery();
            BluetoothService.refreshDevices();
        }
    }

    function closeConnectivityManager() {
        ConnectivityService.actionStatus = "";
        ConnectivityService.closeWifiPasswordPrompt();
        closePanel();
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

    anchor.window: anchorWindow
    anchor.rect.x: anchorWindow && anchorWindow.screen ? anchorWindow.screen.width - implicitWidth : 0
    anchor.rect.y: 0
    implicitWidth: panelWidth + panelMargin * 2
    implicitHeight: anchorWindow && anchorWindow.screen ? anchorWindow.screen.height : 1080
    color: "transparent"
    visible: open
    // Both regions are built from panel.width/height, which `scale` does not
    // change - so at the entrance overshoot the panel grows past its own mask
    // and the border is sheared off. Inflated by the peak instead. The extra
    // ring costs nothing at rest: the blur layer rule is alpha-masked
    // (ignore_alpha 0.01) and there is nothing drawn out there.
    HyprlandWindow.visibleMask: Region {
        x: Math.round(panel.x) - sidePanel.overshootRoom
        y: Math.round(panel.y) - sidePanel.overshootRoom
        width: Math.round(panel.width) + sidePanel.overshootRoom * 2
        height: Math.round(panel.height) + sidePanel.overshootRoom * 2
        radius: sidePanel.barRadius
    }
    BackgroundEffect.blurRegion: Region {
        x: Math.round(panel.x) - sidePanel.overshootRoom
        y: Math.round(panel.y) - sidePanel.overshootRoom
        width: Math.round(panel.width) + sidePanel.overshootRoom * 2
        height: Math.round(panel.height) + sidePanel.overshootRoom * 2
        radius: sidePanel.barRadius
    }

    // Bindings rather than an imperative sync in onConnectivityModeChanged:
    // the mode is now also pushed in from persistence, so it can be set while
    // the panel is closed or while another page is showing, and each of these
    // arms a poll (bluetooth's is a busctl tree plus four property reads per
    // device, every 3s). A binding covers every combination without a handler
    // on each of the three inputs.
    Binding {
        target: ConnectivityService
        property: "scanning"
        value: sidePanel.connectivityVisible && sidePanel.connectivityMode === "wifi"
        restoreMode: Binding.RestoreNone
    }

    Binding {
        target: BluetoothService
        property: "scanning"
        value: sidePanel.connectivityVisible && sidePanel.connectivityMode === "bluetooth"
        restoreMode: Binding.RestoreNone
    }

    Timer {
        id: cpuTimer

        interval: 1000
        running: true
        repeat: true
        onTriggered: sidePanel.refreshCpu()
    }

    Timer {
        id: clockTimer

        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: sidePanel.currentTime = new Date()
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
            x: sidePanel.panelMargin
            y: Math.round((parent.height - height) / 2)
            radius: sidePanel.barRadius
            color: sidePanel.panelBackgroundColor
            border.color: sidePanel.borderColor
            border.width: 2
            clip: true
            opacity: sidePanel.contentOpacity
            scale: sidePanel.open ? 1 : Tokens.scaleModalEnter
            transformOrigin: Item.Center

            Item {
                anchors.fill: parent
                anchors.margins: Tokens.padPanel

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
                                // Wi-Fi and Bluetooth share `action`, so the
                                // page alone would light both of them up.
                                selected: modelData.action === sidePanel.selectedLaunchPage && (!modelData.mode || modelData.mode === sidePanel.connectivityMode)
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
                    notifications: NotificationService.tracked
                    visible: sidePanel.selectedLaunchPage === "notifications"
                }

                SidePanelConnectivityPage {
                    id: connectivityCanvas

                    anchors.left: launchpad.right
                    anchors.leftMargin: sidePanel.contentGap
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    panel: sidePanel
                    visible: sidePanel.selectedLaunchPage === "connectivity"
                }

            }

            // NumberAnimation, not *Animator: this is a PopupWindow, and on an
            // xdg-popup surface the Animators snap instead of interpolating
            // (measured 2026-09-01, see the same note in Settings.qml).
            Behavior on opacity {
                NumberAnimation {
                    duration: sidePanel.open ? Tokens.durModalEnter : Tokens.durMedium
                    easing.type: sidePanel.open ? Tokens.easeStandard : Tokens.easeExit
                }

            }

            Behavior on scale {
                NumberAnimation {
                    // Unconditional: `visible: open` unmaps the surface the instant
                    // the flag flips, so the exit branch was never drawn - and
                    // binding easing to the same flag that drives scale is an
                    // unordered race that can hand the entrance the exit curve.
                    duration: Tokens.durModalEnter
                    easing.type: Tokens.easeEmphasis
                    easing.overshoot: Tokens.overshootModal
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

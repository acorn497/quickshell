import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import "controlcenter"

// Body of the expanded control center: the area below CenterBar's header
// row (that row fades out while open and this reclaims its 44px, see
// CenterBar.qml). A vertical icon rail (Overview/Notifications/Wi-Fi/
// Bluetooth/Volume) sits on the left edge; "Overview" is the original
// three-column dashboard (sized as fractions of the approved mockup,
// 190:270:164 out of 624 content px, so it reflows when maxExpandedWidth -
// or now, the rail - shrinks the width available to it) and the other four
// are the former side panel's pages, ported into components/controlcenter/
// - the side panel itself no longer exists.
//
// System metrics (CPU/memory/brightness) and Pipewire volume are Quickshell
// singletons/services read directly here - only per-instance data (weather,
// Wi-Fi/Bluetooth status) comes in as properties threaded through CenterBar.
// The ported pages read `host.*` for theme colors and a few shared
// functions (see the panelXxx aliases and clamp01/nodeTitle/etc. below) -
// that property is named `host` in those files because they used to be
// handed the side panel's own PopupWindow instead of this Item.
Item {
    id: controlCenter

    property color backgroundColor: "#80202A20"
    property color backgroundColorAlt: "#3A596756"
    property color borderColor: "#33FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color accentColor: "#8FEA63"
    property color accentTintColor: "#8FEA63"
    property color secondaryAccentColor: "#78E6B0"
    property color tertiaryAccentColor: "#D7A6FF"
    property color cardColor: "#2F596351"
    property color mutedCardColor: "#283F4A3F"
    property color activeFillColor: "#52D8E7B0"
    property color offFillColor: "#28FFFFFF"
    property color warningColor: "#F26D6D"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"

    // Compatibility surface for the ported controlcenter/*.qml pages, which
    // still expect the property names the old side panel exposed under
    // these exact names. Aliasing rather than renaming their call sites
    // keeps those files an near-verbatim port instead of a rewrite.
    readonly property color panelBackgroundColor: backgroundColor
    readonly property color panelBackgroundAltColor: backgroundColorAlt
    readonly property color panelCardColor: cardColor
    readonly property color panelMutedCardColor: mutedCardColor
    readonly property color panelActiveFillColor: activeFillColor
    readonly property color panelActiveBorderColor: borderColor

    function cardWash(base, alpha) {
        return Qt.tint(base, Qt.rgba(textColor.r, textColor.g, textColor.b, alpha))
    }
    readonly property color panelOffFillColor: offFillColor

    // Which Launch mode is showing. Owned by CenterBar and read here; pages
    // request changes through tabRequested so mode survives page switches.
    property string launchMode: "apps"

    // Which tab is showing. Owned by CenterBar (like controlCenterOpen) and
    // threaded down here, since it also drives the panel's own expanded
    // height (see expandedHeight in CenterBar.qml) - this Item only reads
    // it and requests changes via tabRequested, it never assigns it
    // directly (that would sever the binding CenterBar sets up).
    property string activeTab: "overview"
    // Which half of the "connectivity" tab is showing, "wifi" or
    // "bluetooth". Same ownership rule as activeTab.
    property string connectivityMode: "wifi"
    // Rail position of the current tab, counted in tabList's button order
    // (Overview, Launch, Notifications, Wi-Fi, Bluetooth, Volume, Timer). Must
    // match that order: tabIndicator slides to this slot, and the page enter
    // direction depends on whether it moved down or up.
    readonly property int tabOrder: activeTab === "launch" ? 1
        : activeTab === "notifications" ? 2
        : activeTab === "connectivity" ? (connectivityMode === "bluetooth" ? 4 : 3)
        : activeTab === "volume" ? 5
        : activeTab === "timer" ? 6
        : 0

    signal tabRequested(string tab, string mode)
    signal closeRequested()
    signal englishInputRequested()
    // Raised while the Wi-Fi password field has focus, so shell.qml can
    // force English input for the duration (mirrors Settings/WallpaperPicker/
    // LockScreen's identically-named signal).
    signal englishInputFocusChanged(bool focused)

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

    // Called by the ported pages instead of closing a popup - there is
    // nothing to close, so "back" just means switching back to Overview.
    function closeLaunchPage() {
        controlCenter.tabRequested("overview", "");
    }

    function closeConnectivityManager() {
        ConnectivityService.actionStatus = "";
        ConnectivityService.closeWifiPasswordPrompt();
        controlCenter.tabRequested("overview", "");
    }

    // Forces an immediate refresh the instant the connectivity tab becomes
    // visible or its mode flips, same as the old side panel's
    // openConnectivityManager() did on every rail click - the continuous
    // scanning Bindings below only keep an already-open page fresh, they
    // don't backfill the first read.
    function refreshConnectivityMode() {
        ConnectivityService.actionStatus = "";
        ConnectivityService.closeWifiPasswordPrompt();
        if (connectivityMode === "wifi")
            ConnectivityService.refreshWifiNetworks(true);
        else if (connectivityMode === "bluetooth") {
            BluetoothService.startDiscovery();
            BluetoothService.refreshDevices();
        }
    }

    onActiveTabChanged: {
        if (activeTab === "connectivity")
            refreshConnectivityMode();
    }
    onConnectivityModeChanged: {
        if (activeTab === "connectivity")
            refreshConnectivityMode();
    }

    // Both scan gates. Bindings rather than imperative sets in the handlers
    // above: `active` (the panel being open at all) also has to gate this,
    // and a Binding covers every combination of active/activeTab/
    // connectivityMode without a handler on each of the three.
    Binding {
        target: ConnectivityService
        property: "scanning"
        value: controlCenter.active && controlCenter.activeTab === "connectivity" && controlCenter.connectivityMode === "wifi"
        restoreMode: Binding.RestoreNone
    }

    Binding {
        target: BluetoothService
        property: "scanning"
        value: controlCenter.active && controlCenter.activeTab === "connectivity" && controlCenter.connectivityMode === "bluetooth"
        restoreMode: Binding.RestoreNone
    }

    property real batteryPercentage: 100
    property bool batteryCharging: false
    property string batteryTimeText: ""
    property string batteryDurationText: ""

    property bool weatherAvailable: false
    property string weatherTemperatureText: ""
    property string weatherSummary: ""
    property string weatherIconName: "cloud"

    property bool wifiEnabled: false
    property bool wifiConnected: false
    property string wifiStatusText: "Checking"
    property bool vpnActive: false
    property bool bluetoothEnabled: false
    property bool bluetoothAvailable: true
    property string bluetoothStatusText: "Checking"
    property var bluetoothDevices: []

    property var mprisPlayer: null

    signal wifiToggleRequested()
    signal bluetoothToggleRequested()
    signal powerRequested()

    readonly property real leftColumnFraction: 190 / 624
    readonly property real rightColumnFraction: 164 / 624

    readonly property int bluetoothConnectedCount: {
        let count = 0;
        const devices = bluetoothDevices || [];
        for (let i = 0; i < devices.length; i++) {
            if (devices[i] && devices[i].connected)
                count++;
        }
        return count;
    }

    readonly property var pwSink: Pipewire.defaultAudioSink
    readonly property bool pwHasSink: pwSink && pwSink.audio
    readonly property real pwVolume: pwHasSink ? Math.max(0, Math.min(1, pwSink.audio.volume)) : 0
    readonly property bool pwMuted: pwHasSink && pwSink.audio.muted

    // The volume keys play this sample from volume-step, so the slider should
    // sound like the thing it stands in for. Stepped at the same 5% the key
    // script moves in rather than fired per mouse event: a drag emits at the
    // pointer's event rate, which would machine-gun the sample. The elapsed
    // guard is what lets a fresh grab at the level it was left on still tick.
    readonly property int volumeFeedbackSteps: 20
    readonly property int volumeFeedbackGapMs: 400
    property int lastVolumeFeedbackStep: -1
    property real lastVolumeFeedbackAt: 0

    function playVolumeFeedback(value) {
        const step = Math.round(Math.max(0, Math.min(1, value)) * volumeFeedbackSteps);
        const now = Date.now();
        if (step === lastVolumeFeedbackStep && now - lastVolumeFeedbackAt < volumeFeedbackGapMs)
            return;

        lastVolumeFeedbackStep = step;
        lastVolumeFeedbackAt = now;
        SoundService.play("volume-change");
    }

    function mixColor(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
    }

    // Desaturated blend of accentColor toward mutedTextColor, used only for
    // on/off state cues (Wi-Fi/Bluetooth/VPN). Keeps "this is on" visually
    // distinct from the saturated accentColor/secondaryAccentColor/
    // tertiaryAccentColor trio used for data fills (gauge major/minor arcs,
    // sliders, player progress) so the same hue doesn't carry two meanings.
    readonly property color stateColor: mixColor(accentColor, mutedTextColor, 0.5)

    // Third text tier below textColor/mutedTextColor, for figures that are
    // context rather than content: uptime, desktop name, weekday initials,
    // the slow-moving companion figure on a throughput row. Two tiers had these
    // sitting at the same weight as the values they qualify, which is what
    // made every card read as equally important. Alpha rather than a mixed
    // colour so it stays correct over both the panel and a card fill.
    readonly property color faintTextColor: Qt.rgba(mutedTextColor.r, mutedTextColor.g, mutedTextColor.b, 0.6)

    // Mirrors CenterBar's controlCenterOpen. Only the calendar needs it, to
    // drop whatever month the user browsed to last time - reopening the panel
    // onto last August because that is where it was left is a bug.
    property bool active: false

    onActiveChanged: {
        if (active) {
            calendar.returnToToday();
        } else {
            // A panel closed mid-transition must not reopen faded or offset.
            tabEnterAnim.stop();
            tabPageShift.y = 0;
            tabViewport.opacity = 1;
        }
    }

    // Plays when a tab is switched while the panel is open. Only the enter
    // is animated - the outgoing page is hidden at once by its visible flag,
    // which keeps the page's own content from having to fade out too.
    // Standalone (not a Behavior) so `finished` stays usable; the reset in
    // onActiveChanged covers closing mid-run.
    ParallelAnimation {
        id: tabEnterAnim

        NumberAnimation { target: tabPageShift; property: "y"; to: 0; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
        NumberAnimation { target: tabViewport; property: "opacity"; to: 1; duration: Tokens.durMedium; easing.type: Tokens.easeStandard }
    }

    // Moving down the rail brings the new page up from below, moving up
    // brings it down from above. Panel closed: no animation, just record the
    // slot so the next switch measures its direction from the right place.
    onTabOrderChanged: {
        const from = tabViewport.shownTabOrder;
        tabViewport.shownTabOrder = tabOrder;
        if (!active || from === tabOrder)
            return;

        tabEnterAnim.stop();
        tabPageShift.y = (tabOrder > from ? 1 : -1) * Tokens.space3;
        tabViewport.opacity = 0;
        tabEnterAnim.start();
    }

    // SlidingClock takes the shared, second-aligned clock as its Date source.
    readonly property var nowTime: ClockService.now

    // Vertical rail (same idea as the old side panel's launchpad rail) +
    // the content area to its right. A rail spends width, not height, so
    // it does not compete with bodyRow's own tuned vertical math at all -
    // tabViewport gets the panel's full original height either way (see the
    // note on Tokens.controlCenterHeight), and bodyRow's three columns
    // reflow to the slightly narrower width the same way they already do on
    // a smaller monitor (leftColumnFraction etc. are fractions of
    // bodyRow.width, not fixed pixels).
    Row {
        id: contentRow

        anchors.fill: parent
        anchors.margins: Tokens.padPanel
        spacing: Tokens.controlCenterRailGap

        // Item, not a Column, so the tab list can anchor to the top while
        // Power sits pinned to the bottom - same shape as the old side
        // panel's own rail (tabs up top, launchpad button pinned to the
        // bottom, see components/sidepanel history). Power lives here
        // rather than in the QuickAction row now: it isn't a mode/session
        // toggle like the four tiles down there; it morphs the bar into the
        // power strip, so it reads more like "leaving this panel" than "a
        // setting inside it".
        Item {
            id: tabRail

            width: Tokens.controlCenterRailWidth
            height: parent.height

            // Underneath the buttons: TabButton no longer paints its own selected
            // fill, so this single rectangle slides between rail slots instead of
            // each button popping on and off. Its Behavior is off while the panel
            // is closed, so opening straight onto a tab (shortcut) snaps there
            // rather than sliding during the panel's own open animation.
            Rectangle {
                id: tabIndicator

                width: Tokens.controlCenterRailWidth
                height: Tokens.controlCenterRailWidth
                radius: Tokens.radiusChip
                color: controlCenter.activeFillColor
                border.color: controlCenter.panelActiveBorderColor
                border.width: Tokens.borderThin
                y: tabList.y + controlCenter.tabOrder * (Tokens.controlCenterRailWidth + tabList.spacing)

                Behavior on y {
                    enabled: controlCenter.active

                    NumberAnimation { duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
                }
            }

            Column {
                id: tabList

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Tokens.space1

                TabButton {
                    iconName: "layout-dashboard"
                    tooltipText: "Overview"
                    selected: controlCenter.activeTab === "overview"
                    onClicked: controlCenter.tabRequested("overview", "")
                }

                TabButton {
                    iconName: "search"
                    tooltipText: "Launch"
                    selected: controlCenter.activeTab === "launch"
                    onClicked: controlCenter.tabRequested("launch", "")
                }

                TabButton {
                    iconName: "bell"
                    tooltipText: "Notifications"
                    selected: controlCenter.activeTab === "notifications"
                    onClicked: controlCenter.tabRequested("notifications", "")
                }

                TabButton {
                    iconName: "wifi"
                    tooltipText: "Wi-Fi"
                    selected: controlCenter.activeTab === "connectivity" && controlCenter.connectivityMode === "wifi"
                    onClicked: controlCenter.tabRequested("connectivity", "wifi")
                }

                TabButton {
                    iconName: "bluetooth"
                    tooltipText: "Bluetooth"
                    selected: controlCenter.activeTab === "connectivity" && controlCenter.connectivityMode === "bluetooth"
                    onClicked: controlCenter.tabRequested("connectivity", "bluetooth")
                }

                TabButton {
                    iconName: "volume-2"
                    tooltipText: "Volume"
                    selected: controlCenter.activeTab === "volume"
                    onClicked: controlCenter.tabRequested("volume", "")
                }

                TabButton {
                    iconName: "timer"
                    tooltipText: "Timer / Pomodoro"
                    selected: controlCenter.activeTab === "timer"
                    onClicked: controlCenter.tabRequested("timer", "")
                }
            }

            TabButton {
                // No left/right anchors: IconButton (TabButton's base) sizes
                // itself from buttonSize, which is Tokens.controlCenterRailWidth
                // here - exactly tabRail's own width, same as how the tabList
                // buttons above sit flush without needing anchors either.
                anchors.bottom: parent.bottom
                iconName: "power"
                tooltipText: "Power"
                selected: false
                onClicked: controlCenter.powerRequested()
            }
        }

        Item {
            id: tabViewport

            width: parent.width - tabRail.width - contentRow.spacing
            height: parent.height
            // Last slot the page was shown for, so onTabOrderChanged can tell
            // which way the switch went. Assigned imperatively, never bound.
            property int shownTabOrder: 0
            transform: Translate { id: tabPageShift }

    Row {
        id: bodyRow

        anchors.fill: parent
        visible: controlCenter.activeTab === "overview"
        spacing: Tokens.space3

        // Not a plain Column: this column's content is shorter than the other
        // two, so stacking it from the top alone leaves the slack dangling as
        // one large gap at the bottom. The clock/date/calendar block stays top
        // aligned and everything else is pinned to the bottom, which puts the
        // slack between two groups that are already unrelated and lines the
        // lower edge up with the media panel and the sliders beside it.
        Item {
            id: leftColumn

            width: (bodyRow.width - bodyRow.spacing * 2) * controlCenter.leftColumnFraction
            height: parent.height

            Column {
                id: leftColumnTop

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Tokens.space3

                // Tight (negative) spacing so the date reads as attached to
                // the clock instead of floating at the column's default
                // space3 gap - the 42px display font carries enough internal
                // leading on its own that space0 alone still looks
                // disconnected.
                //
                // Left-aligned like the cards below it, but indented. Flush
                // against the column edge the 42px display font sits right on
                // the panel's own gutter and reads as falling out of it; the
                // cards below have padCard of their own before their text
                // starts, so this uses the same inset - an unindented (or
                // differently-indented) clock does not line up with
                // anything either. The date takes the same indent so the two
                // share a left edge.
                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.padCard
                    spacing: -Tokens.space1

                    SlidingClock {
                        time: controlCenter.nowTime
                        textColor: controlCenter.textColor
                        mutedTextColor: controlCenter.mutedTextColor
                        titleFamily: controlCenter.titleFamily
                    }

                    DateText {
                        format: "dddd, MM/dd"
                        textColor: controlCenter.mutedTextColor
                        textFamily: controlCenter.textFamily
                        textSize: Tokens.textBody
                    }
                }

                // Uncarded, unlike everything else in this column. It is the
                // same subject as the clock and date above it, and an outline
                // would break that group in half and put the month grid in
                // competition with the weather card instead.
                MiniCalendar {
                    id: calendar

                    width: parent.width
                    date: controlCenter.nowTime
                    textColor: controlCenter.textColor
                    mutedTextColor: controlCenter.mutedTextColor
                    faintTextColor: controlCenter.faintTextColor
                    accentColor: controlCenter.accentColor
                    accentTintColor: controlCenter.accentTintColor
                    hoverColor: controlCenter.offFillColor
                    textFamily: controlCenter.textFamily
                }
            }

            Column {
                id: leftColumnBottom

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: Tokens.space3

                // Bottom group rather than under the calendar: the calendar is
                // six week rows in some months and five in others, so anything
                // stacked below it moves by a row height between months. Down
                // here the whole group's feet are on the panel's baseline and
                // only the gap above it breathes.
                //
                // Sized to its content rather than to rowHeight + space4,
                // which left the card two thirds empty. The calendar needs
                // that height.
                SettingsCard {
                    width: parent.width
                    height: weatherContent.height + Tokens.padCard * 2
                    cardRadius: Tokens.radiusRow
                    fillColor: controlCenter.cardColor
                    strokeColor: controlCenter.softBorderColor
                    strokeWidth: Tokens.borderThin

                    // Top/left/right rather than fill: the card's height is
                    // this Row's height, so filling the card would be a loop.
                    Row {
                        id: weatherContent

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Tokens.padCard
                        spacing: Tokens.space2

                        SvgIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: controlCenter.weatherAvailable ? controlCenter.weatherIconName : "cloud"
                            iconSize: Tokens.iconLarge
                            iconColor: controlCenter.weatherAvailable ? controlCenter.textColor : controlCenter.faintTextColor
                        }

                        // One line, and no locality. It used to have a row of
                        // its own below the reading; at this column's width
                        // there is no share of one line that fits a place name
                        // next to a temperature and a condition, and a
                        // permanent "Uiseon…" says less than nothing. The
                        // height goes to the calendar above, which needs it.
                        Row {
                            width: parent.width - Tokens.iconLarge - parent.spacing
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Tokens.space1

                            Text {
                                id: weatherTempText

                                anchors.verticalCenter: parent.verticalCenter
                                text: controlCenter.weatherAvailable ? controlCenter.weatherTemperatureText : "—°"
                                color: controlCenter.weatherAvailable ? controlCenter.textColor : controlCenter.faintTextColor
                                font.family: controlCenter.textFamily
                                font.pixelSize: Tokens.textBody
                                font.weight: Tokens.weightTitle
                            }

                            Text {
                                id: weatherSummaryText

                                anchors.verticalCenter: parent.verticalCenter
                                // Capped so a long condition cannot push the
                                // locality out entirely - past that it elides
                                width: parent.width - weatherTempText.implicitWidth - parent.spacing
                                text: controlCenter.weatherAvailable ? controlCenter.weatherSummary : (WeatherService.status.length > 0 ? WeatherService.status : "Loading…")
                                color: controlCenter.weatherAvailable ? controlCenter.mutedTextColor : controlCenter.faintTextColor
                                font.family: controlCenter.textFamily
                                font.pixelSize: Tokens.textCaption
                                font.weight: Tokens.weightBody
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                SettingsCard {
                    width: parent.width
                    // The hidden session content still measures the two-line
                    // budget: activity must not push a six-week calendar up.
                    height: sessionContent.height + Tokens.padCard * 2
                    cardRadius: Tokens.radiusRow
                    fillColor: controlCenter.cardColor
                    strokeColor: controlCenter.softBorderColor
                    strokeWidth: Tokens.borderThin

                    Column {
                        id: sessionContent

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Tokens.padCard
                        spacing: Tokens.space0
                        opacity: TimerService.active ? 0 : 1

                        Row {
                            width: parent.width
                            height: sessionUser.implicitHeight

                            Text {
                                id: sessionUser

                                width: parent.width - sessionDesktop.implicitWidth
                                text: SystemMetrics.userName.length > 0 ? SystemMetrics.userName : "…"
                                color: controlCenter.textColor
                                font.family: controlCenter.textFamily
                                font.pixelSize: Tokens.textBody
                                font.weight: Tokens.weightEmphasis
                                elide: Text.ElideRight
                            }

                            Text {
                                id: sessionDesktop

                                text: "Hyprland"
                                color: controlCenter.faintTextColor
                                font.family: controlCenter.textFamily
                                font.pixelSize: Tokens.textCaption
                                font.weight: Tokens.weightBody
                                horizontalAlignment: Text.AlignRight
                            }
                        }

                        Text {
                            id: sessionUptime

                            width: parent.width
                            text: SystemMetrics.uptimeText
                            color: controlCenter.faintTextColor
                            font.family: controlCenter.textFamily
                            font.pixelSize: Tokens.textCaption
                            font.weight: Tokens.weightBody
                            elide: Text.ElideRight
                        }
                    }

                    Item {
                        id: activityContent

                        anchors.fill: parent
                        anchors.margins: Tokens.padCard
                        visible: TimerService.active

                        readonly property color activityColor: !TimerService.running ? controlCenter.mutedTextColor
                            : TimerService.activeMode === "pomodoro" && TimerService.pomodoroPhase !== "focus"
                                ? controlCenter.secondaryAccentColor : controlCenter.accentColor

                        Item {
                            id: activityHeading

                            width: parent.width
                            height: sessionUser.implicitHeight

                            Text {
                                anchors.left: parent.left
                                anchors.right: activityTime.left
                                anchors.rightMargin: Tokens.space1
                                anchors.verticalCenter: parent.verticalCenter
                                text: TimerService.label.toUpperCase()
                                color: controlCenter.mutedTextColor
                                font.family: controlCenter.textFamily
                                font.pixelSize: Tokens.textCaption
                                font.weight: Tokens.weightTitle
                                elide: Text.ElideRight
                            }

                            Text {
                                id: activityTime

                                anchors.right: parent.right
                                height: parent.height
                                text: TimerService.formatTime(TimerService.remainingSeconds)
                                color: activityContent.activityColor
                                font.family: controlCenter.textFamily
                                font.pixelSize: Tokens.textBody
                                font.weight: Tokens.weightEmphasis
                                font.features: { "tnum": 1 }
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        Item {
                            anchors.top: activityHeading.bottom
                            anchors.topMargin: Tokens.space0
                            width: parent.width
                            height: sessionUptime.implicitHeight

                            Rectangle {
                                id: activityTrack

                                width: parent.width
                                anchors.verticalCenter: parent.verticalCenter
                                height: Tokens.borderThick
                                radius: height / 2
                                color: controlCenter.offFillColor

                                Rectangle {
                                    width: parent.width * TimerService.progress
                                    height: parent.height
                                    radius: parent.radius
                                    color: activityContent.activityColor
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: TimerService.active
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: controlCenter.tabRequested("timer", "")
                    }
                }

                // Deliberately not Wi-Fi/Bluetooth: those already have full
                // toggle rows in the right column, and a second control for
                // the same state is how a panel starts disagreeing with
                // itself. Four modes/actions with no other quick UI anywhere
                // in the shell. Lock and Power used to live here too; Lock
                // was dropped (lock-screen is still reachable by its own
                // GlobalShortcut) and Power moved to the rail's own bottom
                // slot, next to the tabs rather than mixed in with these.
                // Item, not Row: a Row positions children itself, so there is
                // nowhere to apply per-tile rounding. Plain (width - spacing*3)/4
                // truncated (e.g. 38.9 -> 38), which left the row short of the
                // column's full width and its bottom 1px above every other
                // column's floor. Each tile below gets its own rounded x/width
                // computed from the real-valued size - the gaps stay exactly
                // tileGap and the leftover from rounding is absorbed by the
                // tile widths instead, so the last tile's right edge lands exactly on
                // `width` (the same edge the cards above end on) with no
                // half-pixel borders anywhere.
                Item {
                    id: quickActions

                    width: parent.width
                    height: tileSize

                    readonly property int tileGap: Tokens.space2
                    readonly property real rawTileSize: (width - tileGap * 3) / 4
                    readonly property int tileSize: Math.round(rawTileSize)
                    // Distance from one tile's x to the next tile's x.
                    readonly property real tileStep: rawTileSize + tileGap

                    readonly property int tile0X: 0
                    readonly property int tile1X: Math.round(tileStep)
                    readonly property int tile2X: Math.round(tileStep * 2)
                    readonly property int tile3X: Math.round(tileStep * 3)
                    readonly property int tile0W: tile1X - tile0X - tileGap
                    readonly property int tile1W: tile2X - tile1X - tileGap
                    readonly property int tile2W: tile3X - tile2X - tileGap
                    // Pinned to the row's own width rather than another
                    // rounded step, so this tile's right edge always lands
                    // exactly on the card edge above it.
                    readonly property int tile3W: width - tile3X

                    QuickAction {
                        x: quickActions.tile0X
                        width: quickActions.tile0W
                        iconName: "ban"
                        tooltipText: NotificationService.doNotDisturb ? "Do Not Disturb · on" : "Do Not Disturb"
                        active: NotificationService.doNotDisturb
                        // The one mode that suppresses something the user
                        // would otherwise have seen, so it gets the same red
                        // the panel uses for a low battery.
                        activeColor: controlCenter.warningColor
                        onActivated: NotificationService.toggleDoNotDisturb()
                    }

                    QuickAction {
                        x: quickActions.tile1X
                        width: quickActions.tile1W
                        iconName: "sunset"
                        tooltipText: NightLightService.enabled ? "Night Light · on" : "Night Light"
                        active: NightLightService.enabled
                        // Literally the shader's own multiply applied to the
                        // text colour, so the tile previews what the screen is
                        // about to look like instead of guessing an amber.
                        activeColor: NightLightService.tint(controlCenter.textColor)
                        onActivated: NightLightService.toggle()
                    }

                    QuickAction {
                        x: quickActions.tile2X
                        width: quickActions.tile2W
                        iconName: "eye-off"
                        tooltipText: PrivacyModeService.enabled ? "Privacy Mode · on" : "Privacy Mode"
                        active: PrivacyModeService.enabled
                        activeColor: controlCenter.secondaryAccentColor
                        onActivated: PrivacyModeService.toggle()
                    }

                    // The performance mode selector moved to Settings; this slot
                    // is the phone screen. The status poll only runs while the
                    // panel is open, so a closed panel costs nothing.
                    Binding {
                        target: PhoneMirrorService
                        property: "watching"
                        value: controlCenter.active
                    }

                    QuickAction {
                        x: quickActions.tile3X
                        width: quickActions.tile3W
                        iconName: "smartphone"
                        tooltipText: PhoneMirrorService.statusText === "Off" ? "Phone Screen" : "Phone Screen · " + PhoneMirrorService.statusText
                        active: PhoneMirrorService.running
                        activeColor: controlCenter.stateColor
                        onActivated: PhoneMirrorService.toggle()
                    }
                }
            }
        }

        // Two groups, not one list: everything under the SYSTEM label belongs
        // together and the media panel does not. A single uniform gap down the
        // whole column gave the label, the gauges, the graphs and the player
        // the same relationship to each other, so the eye had nothing to
        // group on. space4 marks the group boundary, space3 within it.
        Item {
            id: centerColumn

            width: bodyRow.width - leftColumn.width - rightColumn.width - bodyRow.spacing * 2
            height: parent.height

            Column {
                id: systemGroup

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Tokens.space3

                // No "SYSTEM" label above the gauges - CPU/MEM/DISK/NET are
                // each already labelled individually, so a group heading
                // above them said nothing a first glance wouldn't already
                // tell you (removed at the user's request, 2026-09-18).
                Row {
                    id: gaugesRow

                    anchors.horizontalCenter: parent.horizontalCenter
                    // Tightened from space5 so the bigger gauges (see the
                    // note on Tokens.gaugeDiameter) still fit centerColumn's
                    // width.
                    spacing: Tokens.space3

                    CircularGauge {
                        label: "CPU"
                        majorValue: SystemMetrics.cpuTemp
                        majorMax: 100
                        majorSuffix: "°"
                        majorArcLabel: "TEMP"
                        minorValue: SystemMetrics.cpuLoad * 100
                        minorMax: 100
                        minorSuffix: "%"
                        minorArcLabel: "USAGE"
                        available: SystemMetrics.cpuAvailable
                        diameter: Tokens.gaugeDiameter
                        majorColor: controlCenter.tertiaryAccentColor
                        minorColor: controlCenter.accentColor
                        trackColor: controlCenter.borderColor
                        textColor: controlCenter.textColor
                        mutedTextColor: controlCenter.mutedTextColor
                        textFamily: controlCenter.textFamily
                        titleFamily: controlCenter.titleFamily
                    }

                    CircularGauge {
                        label: "MEM"
                        majorValue: SystemMetrics.memoryUsed * 100
                        majorMax: 100
                        majorSuffix: "%"
                        majorArcLabel: "RAM"
                        minorValue: SystemMetrics.swapUsed * 100
                        minorMax: 100
                        minorSuffix: "%"
                        minorArcLabel: "SWAP"
                        available: SystemMetrics.memoryAvailable
                        diameter: Tokens.gaugeDiameter
                        majorColor: controlCenter.accentColor
                        minorColor: controlCenter.secondaryAccentColor
                        trackColor: controlCenter.borderColor
                        textColor: controlCenter.textColor
                        mutedTextColor: controlCenter.mutedTextColor
                        textFamily: controlCenter.textFamily
                        titleFamily: controlCenter.titleFamily
                    }
                }

                // Inset padCard on both sides, same rule as the left column's
                // clock (see its comment): uncarded text lines up with the
                // text inside the cards below it, and here that card is the
                // media panel, whose own content starts padCard in from its
                // edge. Without this the DISK/NET label started flush with
                // centerColumn's edge, a few px left of the media panel's text.
                Column {
                    x: Tokens.padCard
                    width: parent.width - Tokens.padCard * 2
                    spacing: Tokens.space2

                    MetricGraph {
                        width: parent.width
                        label: "DISK"
                        detail: SystemMetrics.diskUsageAvailable ? Math.round(SystemMetrics.diskUsed * 100) + "%" : ""
                        value: SystemMetrics.diskIoAvailable ? SystemMetrics.formatBytes(SystemMetrics.diskReadBps + SystemMetrics.diskWriteBps, "/s") : "–"
                        values: SystemMetrics.diskHistory
                        available: SystemMetrics.diskIoAvailable
                        // An idle NVMe still ticks over with journal and metadata
                        // writes; without a floor the axis rescales to those and
                        // draws them as if the disk were busy.
                        minimumScale: 4 * 1024 * 1024
                        lineColor: controlCenter.tertiaryAccentColor
                    }

                    MetricGraph {
                        width: parent.width
                        label: "NET"
                        detail: SystemMetrics.netInterface
                        value: SystemMetrics.netAvailable ? "↓ " + SystemMetrics.formatBytes(SystemMetrics.netRxBps, "") + "  ↑ " + SystemMetrics.formatBytes(SystemMetrics.netTxBps, "/s") : "–"
                        values: SystemMetrics.netHistory
                        available: SystemMetrics.netAvailable
                        minimumScale: 256 * 1024
                        lineColor: controlCenter.secondaryAccentColor
                    }
                }
            }

            // Share the slider card's baseline; the player keeps its track
            // details at the top and transport controls at the bottom.
            MediaCoverPanel {
                id: mediaLpPanel

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                // Anchored to centerColumn's own top (not systemGroup.bottom)
                // so topMargin can take the max of two candidates: the usual
                // card gap under the gauges/graphs, and leftColumnBottom's y.
                // leftColumn and centerColumn are both direct children of
                // bodyRow (a Row) and both have height: parent.height, so Row
                // cannot offset either one vertically - both sit at y=0,
                // which means leftColumnBottom.y (relative to leftColumn) is
                // already expressed in the same coordinate frame as this
                // margin (relative to centerColumn), no conversion needed.
                // Without the second candidate the media panel's top drifted
                // a few px above the weather card's top whenever the left
                // column's bottom group was taller than systemGroup + space3
                // alone would place it (measured live: weather top ~258 vs
                // media top ~251 before this fix; equal after, both ~257-260).
                // Holds with the weather card hidden too, and in five-/
                // six-week months - leftColumnBottom is bottom-anchored, so
                // its y never depends on the calendar above it.
                anchors.top: parent.top
                // systemGroup.bottom is an AnchorLine, not a coordinate - it
                // can only be used as another anchor's target (`anchors.top:
                // systemGroup.bottom`, the old binding), not in arithmetic.
                // y + height is the actual pixel bottom.
                // Keep the panel at its documented minimum height when the
                // left-column alignment point moves down.
                anchors.topMargin: Math.min(Math.max(systemGroup.y + systemGroup.height + Tokens.space3, leftColumnBottom.y), parent.height - Tokens.mediaPanelHeight)
                player: controlCenter.mprisPlayer
                active: controlCenter.active
                textColor: controlCenter.textColor
                mutedTextColor: controlCenter.mutedTextColor
                accentColor: controlCenter.accentColor
                accentTintColor: controlCenter.accentTintColor
                softBorderColor: controlCenter.softBorderColor
                cardColor: controlCenter.cardColor
                textFamily: controlCenter.textFamily
                playerTargetMode: PlayerTargetService.mode
                lyricsEnabled: true
                onPlayerTargetToggled: PlayerTargetService.cycle()
            }
        }

        // Same reasoning as the left column: status and toggles stay top
        // aligned and the slider pair is pinned to the bottom, so its feet
        // land on the same line as the media panel and the session card.
        Item {
            id: rightColumn

            width: (bodyRow.width - bodyRow.spacing * 2) * controlCenter.rightColumnFraction
            height: parent.height

            Column {
                id: rightColumnTop

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Tokens.space3

                // Inset the ring and readings by space2: the gauge's outer
                // arc starts at 0.08 * gaugeDiameter (9.44px), snapped to 8px.
                // A 56px ring with a 4px stroke makes the header 64px tall.
                // Reading boxes start at 0/14/30/44px within the ring, with
                // heights 12/14/12/12px and 2px gaps; missing estimates keep their box.
                Item {
                    id: batteryHeader

                    width: parent.width
                    height: contentTopInset + Tokens.space6 + Tokens.space5
                    readonly property int contentTopInset: Tokens.space2

                    property var batteryDevice: UPower.devices.values.find(function(device) {
                        return device.isLaptopBattery
                    })
                    readonly property real health: batteryDevice
                        ? batteryDevice.healthSupported
                            ? batteryDevice.healthPercentage
                            : batteryDevice.energyCapacity
                        : -1
                    readonly property bool standby: (UPower.displayDevice && UPower.displayDevice.state === UPowerDeviceState.Full) || SystemMetrics.batteryPowerFull
                    readonly property string powerState: standby ? "STB" : !UPower.onBattery ? "AC" : "BAT"
                    readonly property string powerStateLabel: standby ? "Fully Charged" : !UPower.onBattery ? "AC Connected" : "On Battery"
                    readonly property bool powerFresh: SystemMetrics.batteryPowerAvailable || SystemMetrics.batteryPowerGraceAvailable
                    readonly property string powerText: {
                        if (SystemMetrics.batteryDirectory.length === 0)
                            return "— W";
                        if (standby)
                            return "~0 W";
                        if (!powerFresh)
                            return "— W";
                        return (controlCenter.batteryCharging ? "+" : "") + SystemMetrics.batteryPowerW.toFixed(1) + " W";
                    }

                    BatteryRing {
                        id: batteryRing

                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.topMargin: batteryHeader.contentTopInset
                        width: batteryHeader.height - batteryHeader.contentTopInset
                        height: width
                        strokeWidth: Tokens.space1
                        percentage: controlCenter.batteryPercentage
                        charging: controlCenter.batteryCharging && !batteryHeader.standby
                        textColor: controlCenter.textColor
                        mutedTextColor: controlCenter.mutedTextColor
                        warningColor: controlCenter.warningColor
                        fillColor: controlCenter.accentColor
                        backgroundColor: controlCenter.backgroundColor
                        textFamily: controlCenter.textFamily
                        tooltipText: "Battery " + displayedPercentage + "% · "
                            + (batteryHeader.standby ? "Fully charged" : charging ? "Charging" : lowBattery ? "Low battery" : "On battery")
                            + (batteryHeader.health > 0 && batteryHeader.health <= 100
                                ? " · " + Math.round(batteryHeader.health) + "% health" : "")
                    }

                    Item {
                        id: batteryDetails

                        anchors.left: batteryRing.right
                        anchors.leftMargin: Tokens.space2
                        anchors.right: parent.right
                        anchors.top: batteryRing.top
                        height: batteryRing.height

                        BatteryReading {
                            width: parent.width
                            height: Tokens.space3
                            text: batteryHeader.powerStateLabel
                            color: batteryRing.lowBattery ? controlCenter.warningColor
                                : batteryHeader.standby ? controlCenter.faintTextColor
                                : batteryHeader.powerState === "AC" ? controlCenter.accentColor : controlCenter.mutedTextColor
                            font.pixelSize: Tokens.textCaption
                        }

                        BatteryReading {
                            y: Tokens.space3 + Tokens.space0
                            width: parent.width
                            height: Tokens.space3 + Tokens.space0
                            text: batteryHeader.powerText
                            font.pixelSize: Tokens.textBody
                        }

                        BatteryReading {
                            y: (Tokens.space3 + Tokens.space0) * 2 + Tokens.space0
                            width: parent.width
                            height: Tokens.space3
                            text: batteryHeader.standby ? "Ready" : controlCenter.batteryDurationText || "—"
                            color: batteryRing.lowBattery ? controlCenter.warningColor : controlCenter.textColor
                            font.pixelSize: Tokens.textSmall
                        }

                        BatteryReading {
                            y: parent.height - height
                            width: parent.width
                            height: Tokens.space3
                            text: batteryHeader.standby ? "" : batteryHeader.powerState === "AC" ? "to full" : "left"
                            color: batteryRing.lowBattery ? controlCenter.warningColor : controlCenter.faintTextColor
                            font.pixelSize: Tokens.textCaption
                            font.weight: Tokens.weightBody
                        }
                    }
                }

                ToggleRow {
                    width: parent.width
                    theme: controlCenter
                    iconName: controlCenter.wifiEnabled ? "wifi" : "wifi-off"
                    title: "Wi-Fi"
                    // Connected, the status is the network's name.
                    status: PrivacyModeService.enabled && controlCenter.wifiConnected ? "Connected" : controlCenter.wifiStatusText
                    active: controlCenter.wifiEnabled
                    onToggled: controlCenter.wifiToggleRequested()
                    onOpenRequested: controlCenter.tabRequested("connectivity", "wifi")
                }

                ToggleRow {
                    width: parent.width
                    theme: controlCenter
                    iconName: "bluetooth"
                    title: "Bluetooth"
                    status: controlCenter.bluetoothEnabled ? controlCenter.bluetoothConnectedCount + (controlCenter.bluetoothConnectedCount === 1 ? " device" : " devices") : "Off"
                    active: controlCenter.bluetoothEnabled
                    onToggled: controlCenter.bluetoothToggleRequested()
                    onOpenRequested: controlCenter.tabRequested("connectivity", "bluetooth")
                }
            }

            // Carded like the toggle rows above it. The bare sliders read as
            // two objects floating loose under the stack of cards rather than
            // as the third control in it, which is what made this column look
            // like it ran out partway down.
            //
            // Stretched between the toggles and the baseline rather than sized
            // by its own content. This column holds three things where the
            // left holds five, so whatever is left over lands here - and the
            // amount moves with the panel height; the battery header above
            // keeps a fixed height in every state. Chasing that with a fixed
            // track height left an 82px hole the first time and would need
            // retuning on every layout change; the sliders are the one control
            // here that simply gets better with height, so they take it.
            SettingsCard {
                id: sliderCard

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.top: rightColumnTop.bottom
                // Same space3 gap as every other card boundary in this
                // panel now - the extra breathing room around the sliders
                // lives in their own padCard inset below instead (was
                // padRow), not in a wider gap above the card.
                anchors.topMargin: Tokens.space3
                cardRadius: Tokens.radiusRow
                fillColor: controlCenter.cardColor
                strokeColor: controlCenter.softBorderColor
                strokeWidth: Tokens.borderThin

                Row {
                    id: sliderRow

                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space5

                    VerticalSlider {
                        availableHeight: sliderCard.height - Tokens.padCard * 2
                        iconName: AudioIcons.forLevel(controlCenter.pwVolume, controlCenter.pwMuted)
                        value: controlCenter.pwVolume
                        muted: controlCenter.pwMuted
                        fillColor: controlCenter.accentColor
                        trackColor: controlCenter.softBorderColor
                        textColor: controlCenter.textColor
                        textFamily: controlCenter.textFamily
                        interactive: controlCenter.pwHasSink
                        onMoved: function(v) {
                            if (!controlCenter.pwHasSink)
                                return;

                            controlCenter.pwSink.audio.volume = v;
                            controlCenter.playVolumeFeedback(v);
                        }
                    }

                    // Same color family as the volume slider above - both are
                    // "how much of this value is set", so they should read as
                    // the same kind of control and differ only by value, not
                    // by hue. tertiaryAccentColor stays reserved for gauge
                    // temperature instead of doing double duty here.
                    VerticalSlider {
                        availableHeight: sliderCard.height - Tokens.padCard * 2
                        iconName: "sun"
                        value: SystemMetrics.brightness
                        fillColor: controlCenter.accentColor
                        trackColor: controlCenter.softBorderColor
                        textColor: controlCenter.textColor
                        textFamily: controlCenter.textFamily
                        interactive: SystemMetrics.brightnessAvailable
                        onMoved: function(v) {
                            SystemMetrics.setBrightness(v);
                        }
                    }
                }
            }
        }
    }

            ControlCenterLaunchPage {
                anchors.fill: parent
                visible: controlCenter.activeTab === "launch"
                host: controlCenter
            }

            ControlCenterNotificationsPage {
                anchors.fill: parent
                visible: controlCenter.activeTab === "notifications"
                host: controlCenter
                notifications: NotificationService.tracked
            }

            ControlCenterConnectivityPage {
                anchors.fill: parent
                visible: controlCenter.activeTab === "connectivity" && controlCenter.connectivityMode === "wifi"
                host: controlCenter
            }

            ControlCenterBluetoothPage {
                anchors.fill: parent
                visible: controlCenter.activeTab === "connectivity" && controlCenter.connectivityMode === "bluetooth"
                host: controlCenter
            }

            ControlCenterVolumePage {
                anchors.fill: parent
                visible: controlCenter.activeTab === "volume"
                host: controlCenter
            }

            ControlCenterTimerPage {
                anchors.fill: parent
                visible: controlCenter.activeTab === "timer"
                host: controlCenter
            }
        }
    }

    // Icon-only square button, tooltip carries the label - same convention
    // as the old side panel's rail (RailIconButton), which this vertical
    // rail is a direct descendant of. A rail spends width, not height, so
    // it leaves the panel's original height untouched (see the note on
    // Tokens.controlCenterHeight) - the reason it is vertical at all rather
    // than a horizontal bar above bodyRow, which would have needed either
    // growing the panel or compressing bodyRow's own tuned column math.
    component TabButton: IconButton {
        buttonSize: Tokens.controlCenterRailWidth
        cornerRadius: Tokens.radiusChip
        iconSize: Tokens.iconMedium
        backgroundColor: "transparent"
        hoverColor: controlCenter.cardColor
        pressedColor: controlCenter.backgroundColorAlt
        // The tabRail indicator draws the selected fill and outline, so a
        // selected button only swaps its icon colour.
        selectedColor: "transparent"
        selectedBorderWidth: 0
        iconColor: controlCenter.mutedTextColor
        selectedIconColor: controlCenter.textColor
        // "right": the rail is the panel's left edge, so a tooltip opening
        // left would render off the panel (or off the monitor with a wide
        // enough label).
        tooltipDirection: "right"
        tooltipBackgroundColor: controlCenter.backgroundColor
        tooltipBorderColor: controlCenter.borderColor
        tooltipTextColor: controlCenter.textColor
        tooltipTextFamily: controlCenter.textFamily
    }

    // Two hit targets in one row. The icon badge is the on/off switch: its
    // own MouseArea emits `toggled`, which only requests the flip - actual
    // state comes back down through `active` once the async wifi/bluetooth
    // script resolves. Everywhere else on the card emits `openRequested`,
    // which opens the matching connectivity tab; the chevron is what tells
    // you that. The badge's MouseArea sits above the card-wide one, so a
    // click on the badge never also counts as a click on the card. On/off is
    // legible from the icon tint, the badge fill density, and the status text
    // color/title weight alone, so it still reads at a glance without a knob.
    // The card shell itself (fill/stroke) stays in the same quiet, translucent
    // language as the weather/session cards regardless of `active` - only the
    // content inside signals state, so this row doesn't out-shout the rest of
    // the panel just because it's on.
    component ToggleRow: SettingsCard {
        id: toggleRow

        property var theme
        property string iconName: ""
        property string title: ""
        property string status: ""
        property bool active: false

        signal toggled()
        signal openRequested()

        // Slightly shorter than Tokens.rowHeight (58) on purpose: the two
        // toggle rows were reading as heavier than the slider card beside
        // them, and the height freed up here becomes breathing room around
        // the sliders below instead (see sliderCard's own margin/padding).
        height: 50
        cardRadius: Tokens.radiusRow
        // Pointer anywhere on the card, badge included. Moving onto the badge
        // hands hover to badgeMouse, so the card alone would drop its hover.
        readonly property bool cardHovered: toggleMouse.containsMouse || badgeMouse.containsMouse
        fillColor: toggleMouse.pressed ? controlCenter.cardWash(theme.cardColor, 0.10) : cardHovered ? controlCenter.cardWash(theme.cardColor, 0.06) : theme.cardColor
        strokeColor: cardHovered ? theme.stateColor : theme.softBorderColor
        strokeWidth: Tokens.borderThin

        Behavior on fillColor {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Behavior on strokeColor {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        // Declared before the content so it sits underneath it; the content
        // has no mouse handlers of its own, so clicks outside the badge fall
        // through to it.
        MouseArea {
            id: toggleMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: toggleRow.openRequested()
        }

        Item {
            anchors.fill: parent
            anchors.margins: Tokens.padCard

            Rectangle {
                id: toggleBadge

                width: Tokens.tileSmall
                height: Tokens.tileSmall
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                radius: Tokens.radiusTile
                color: Qt.rgba(toggleRow.theme.stateColor.r, toggleRow.theme.stateColor.g, toggleRow.theme.stateColor.b, (toggleRow.active ? 0.24 : 0.1) + (badgeMouse.pressed ? 0.14 : badgeMouse.containsMouse ? 0.08 : 0))

                Behavior on color {
                    ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                }

                SvgIcon {
                    anchors.centerIn: parent
                    iconName: toggleRow.iconName
                    iconSize: Tokens.iconMedium
                    iconColor: toggleRow.active ? toggleRow.theme.stateColor : toggleRow.theme.mutedTextColor
                }

                MouseArea {
                    id: badgeMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: toggleRow.toggled()
                }
            }

            SvgIcon {
                id: toggleChevron

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                iconName: "chevron-right"
                iconSize: Tokens.iconSmall
                iconColor: toggleRow.theme.faintTextColor
            }

            // No knob to anchor against anymore - the text column now runs
            // all the way to the chevron, which is what actually fixes
            // the "Blueto…" / "us_gbsw…" truncation (more than any font
            // change would).
            Column {
                anchors.left: toggleBadge.right
                anchors.leftMargin: Tokens.space2
                anchors.right: toggleChevron.left
                anchors.rightMargin: Tokens.space1
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space0

                Text {
                    width: parent.width
                    text: toggleRow.title
                    color: toggleRow.theme.textColor
                    font.family: toggleRow.theme.textFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: toggleRow.active ? Tokens.weightTitle : Tokens.weightEmphasis
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: toggleRow.status
                    color: toggleRow.active ? toggleRow.theme.stateColor : toggleRow.theme.mutedTextColor
                    font.family: toggleRow.theme.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    elide: Text.ElideRight
                }
            }
        }
    }

    // Square icon tile in the quick-action strip. Sized by its parent Row so
    // the four of them divide the column exactly, rather than each carrying a
    // width that has to be kept in sync with the count.
    //
    // All of them are modes, so `active` has to read at 40px with no room for
    // a label. Same cue as ToggleRow: the tile
    // is the badge here, so the tint that lands on the badge there lands on
    // the tile fill.
    //
    // Unlike ToggleRow each mode brings its own `activeColor` rather than all
    // of them sharing stateColor. Two unlabelled tiles side by side that light
    // up in the same colour tell you *a* mode is on but not which one; the
    // colour is the only thing distinguishing them at a glance, so it has to
    // say something about the mode itself.
    component QuickAction: SettingsCard {
        id: quickAction

        property string iconName: ""
        property string tooltipText: ""
        property bool active: false
        property color activeColor: controlCenter.stateColor
        // Reserved for the one action that cannot be undone by clicking again.
        property bool danger: false

        signal activated()

        readonly property color restFillColor: active ? Qt.rgba(activeColor.r, activeColor.g, activeColor.b, 0.22) : controlCenter.cardColor
        // Lifted ~12% over plain textColor: these tiles are the only controls
        // on the panel with nothing but an icon to say what they do (no
        // label), so the glyph itself needs to read as "this is a control"
        // rather than blend in at the same weight as descriptive text.
        readonly property color restIconColor: Qt.lighter(controlCenter.textColor, 1.12)

        width: quickActions.tileSize
        height: quickActions.tileSize
        cardRadius: Tokens.radiusTile
        fillColor: quickActionMouse.pressed ? controlCenter.cardWash(restFillColor, 0.10) : quickActionMouse.containsMouse ? controlCenter.cardWash(restFillColor, 0.06) : restFillColor
        strokeColor: quickActionMouse.containsMouse ? (danger ? controlCenter.warningColor : activeColor) : active ? Qt.rgba(activeColor.r, activeColor.g, activeColor.b, 0.45) : controlCenter.softBorderColor
        strokeWidth: Tokens.borderThin

        Behavior on fillColor {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Behavior on strokeColor {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        SvgIcon {
            anchors.centerIn: parent
            iconName: quickAction.iconName
            iconSize: Tokens.iconMedium
            // Danger only colours on hover: a permanently red power button
            // would be the loudest thing in a panel full of quiet cards.
            iconColor: quickAction.danger && quickActionMouse.containsMouse ? controlCenter.warningColor : quickAction.active ? quickAction.activeColor : quickAction.restIconColor
        }

        MinimalTooltip {
            text: quickAction.tooltipText
            // Upward: these tiles sit on the panel's bottom edge.
            direction: "top"
            visible: quickActionMouse.containsMouse && text.length > 0
            backgroundColor: controlCenter.backgroundColor
            borderColor: controlCenter.borderColor
            textColor: controlCenter.textColor
            textFamily: controlCenter.textFamily
        }

        MouseArea {
            id: quickActionMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: quickAction.activated()
        }
    }

    // A throughput readout over its own rolling graph. Uncarded on purpose,
    // like the gauges above it: the sparkline's baseline already delimits the
    // row, and a card outline around each would out-weigh the CPU/MEM pair
    // these sit under.
    //
    // `detail` is the slow-moving companion figure (disk fill, interface
    // name) and `value` the live rate, so the row answers "how full" and
    // "how busy" without the two competing for the same slot.
    component MetricGraph: Column {
        id: metricGraph

        property string label: ""
        property string detail: ""
        property string value: ""
        property var values: []
        property bool available: true
        property real minimumScale: 1
        property color lineColor: controlCenter.accentColor

        spacing: Tokens.space0

        Row {
            width: parent.width
            spacing: Tokens.space1

            Text {
                id: metricGraphLabel

                text: metricGraph.label
                color: controlCenter.textColor
                font.family: controlCenter.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightTitle
                font.letterSpacing: 0.4
            }

            Text {
                id: metricGraphDetail

                text: metricGraph.detail
                color: controlCenter.faintTextColor
                font.family: controlCenter.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightBody
            }

            Text {
                // Takes whatever the two labels left behind rather than a
                // fixed share, so a long interface name shortens the rate
                // instead of overlapping it.
                width: parent.width - metricGraphLabel.implicitWidth - metricGraphDetail.implicitWidth - parent.spacing * 2
                text: metricGraph.value
                color: controlCenter.mutedTextColor
                font.family: controlCenter.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightBody
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
            }
        }

        Sparkline {
            width: parent.width
            height: Tokens.sparklineHeight
            values: metricGraph.values
            capacity: SystemMetrics.historyLength
            minimumScale: metricGraph.minimumScale
            available: metricGraph.available
            lineColor: metricGraph.lineColor
            baselineColor: controlCenter.softBorderColor
        }
    }

    // Fixed line boxes keep the reading grid independent of font leading.
    component BatteryReading: Text {
        id: reading

        FontMetrics {
            id: readingMetrics
            font: reading.font
        }

        color: controlCenter.textColor
        font.family: controlCenter.textFamily
        font.weight: Tokens.weightTitle
        baselineOffset: (height - readingMetrics.height) / 2 + readingMetrics.ascent
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    // Vertical fill track (volume/brightness). Drag or click anywhere in
    // the track to set `value` immediately - no separate thumb, matching
    // the flat style of the toggle rows above.
    //
    // The icon lives *inside* the bottom of the track and the reading sits
    // above it, rather than both hanging under the track as a caption row.
    // The track is the control; a caption beside it made the icon look like a
    // legend for a chart. That also lets the track be wide enough to be a
    // comfortable drag target without a 26px ribbon carrying a 14px glyph
    // underneath it.
    component VerticalSlider: Column {
        id: slider

        property string iconName: ""
        property real value: 0
        // Distinct from `value === 0`: a muted sink can sit at any volume
        // internally, and even at true zero the readout should say why
        // rather than look like a stuck/disconnected control.
        property bool muted: false
        property color fillColor: "#8FEA63"
        property color trackColor: "#22FFFFFF"
        property color textColor: "#E7ECD8"
        property string textFamily: "SF Pro Text"
        property bool interactive: true
        // What the enclosing card can give this control. The track takes
        // whatever is left after the readout above it, so the caller does not
        // have to know how tall that readout is.
        property int availableHeight: 0

        function readableOn(fill) {
            const lin = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
            const y = 0.2126 * lin(fill.r) + 0.7152 * lin(fill.g) + 0.0722 * lin(fill.b);
            return y > 0.30 ? Qt.darker(fill, 4) : "#F4FAEE";
        }

        signal moved(real value)

        spacing: Tokens.space2

        Text {
            id: sliderReadout

            width: Tokens.sliderTrackWidth
            horizontalAlignment: Text.AlignHCenter
            text: slider.muted ? "Muted" : Math.round(slider.value * 100) + "%"
            color: slider.textColor
            font.family: slider.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightEmphasis
            elide: Text.ElideRight
            opacity: slider.interactive ? 1 : 0.4
        }

        // Pill the track's layer is masked to. A sibling rather than a child:
        // it must not be part of the layer it is masking.
        Rectangle {
            id: trackMask

            width: Tokens.sliderTrackWidth
            height: track.height
            radius: width / 2
            visible: false
            layer.enabled: true
        }

        Rectangle {
            id: track

            // Fill height measured from the bottom, which is what decides
            // whether the icon below is sitting on the fill or on the empty
            // track - and therefore which colour it has to be to stay legible.
            readonly property real fillHeight: height * slider.value
            readonly property bool iconOnFill: fillHeight > Tokens.space3 + Tokens.iconMedium / 2

            anchors.horizontalCenter: parent.horizontalCenter
            width: Tokens.sliderTrackWidth
            height: Math.max(Tokens.sliderTrackHeight, slider.availableHeight - sliderReadout.height - slider.spacing)
            // Full pill. The cards around this are rounded rectangles, but a
            // track is a single continuous run rather than a container, and a
            // partial radius on something this narrow reads as a mistake.
            radius: width / 2
            color: trackMouse.containsMouse ? Qt.rgba(slider.trackColor.r, slider.trackColor.g, slider.trackColor.b, Math.min(1, slider.trackColor.a * 1.5)) : slider.trackColor
            opacity: slider.interactive ? 1 : 0.4
            // `clip: true` clips to the bounding RECT, not to the rounded
            // corners, so it cannot hold the fill inside the pill on its own -
            // below ~10% Qt clamps the fill's corner radius to half its own
            // height, which makes its bottom corners far squarer than the
            // track's and pushes them out past the outline. The layer mask
            // below is what actually confines it; the clip stays because the
            // mask only rounds what is already inside the layer's bounds.
            clip: true
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: trackMask
            }

            Behavior on color {
                ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: track.fillHeight
                radius: track.radius
                color: slider.fillColor

                Behavior on height {
                    NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                }
            }

            SvgIcon {
                // SvgIcon anchors itself to its parent's verticalCenter by
                // default; leaving that set alongside a bottom anchor is the
                // "cannot specify both" case Qt warns about and drops.
                anchors.verticalCenter: undefined
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.space3
                iconName: slider.iconName
                iconSize: Tokens.iconMedium
                // Flips as the fill passes the glyph's own midline: over the
                // accent fill the panel's light text colour has almost no
                // contrast left.
                iconColor: track.iconOnFill ? slider.readableOn(slider.fillColor) : slider.textColor

                Behavior on iconColor {
                    ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                }
            }

            MouseArea {
                id: trackMouse

                anchors.fill: parent
                hoverEnabled: true
                enabled: slider.interactive
                cursorShape: Qt.PointingHandCursor
                onPressed: function(mouse) {
                    slider.moved(Math.max(0, Math.min(1, 1 - mouse.y / height)));
                }
                onPositionChanged: function(mouse) {
                    if (pressed)
                        slider.moved(Math.max(0, Math.min(1, 1 - mouse.y / height)));
                }
            }
        }
    }
}

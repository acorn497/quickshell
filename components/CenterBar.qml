import QtQuick

Rectangle {
    id: centerBar

    signal notificationsRequested()
    signal controlCenterRequested()
    signal wifiToggleRequested()
    signal bluetoothToggleRequested()
    signal powerRequested()
    signal powerLockRequested()
    signal powerSleepRequested()
    signal powerSessionEndRequested(string label, string command)
    signal englishInputRequested()
    // Passed straight through from ControlCenter's Wi-Fi password field, the
    // same way Settings/WallpaperPicker/LockScreen's identically-named
    // signal reaches shell.qml.
    signal englishInputFocusChanged(bool focused)

    // Expanded state and geometry. Callers close other popups and flip
    // this before/after calling toggleControlCenter() (see shell.qml).
    property bool controlCenterOpen: false
    // Slid up out of its window (e.g. while the wallpaper board previews a photo full screen).
    property bool tuckedAway: false
    property bool powerMenuOpen: false
    // Published before powerMenuOpen flips, for the same reason as expanding.
    property bool powerMenuEntering: false
    property int powerMenuEnterDelay: 0
    property int powerMenuEnterDuration: 0
    // The polkit prompt. Follows PolkitService rather than being opened by a
    // caller; see syncAuthOpen().
    property bool authOpen: false
    property bool authHandoff: false
    property bool authEntering: false
    property int authEnterDelay: 0
    property int authEnterDuration: 0
    property var authResumeMenu: null
    property int launcherDefaultTab: 0
    // Which control-center tab is showing, and which half of "connectivity"
    // if that's the one. Owned here (like controlCenterOpen) rather than in
    // ControlCenter itself, since it also has to drive expandedHeight below.
    property string activeTab: "overview"
    property string connectivityMode: "wifi"
    property string launchMode: "apps"
    // Screen-derived caps so the expanded panel never exceeds the monitor;
    // shell.qml binds these from center.screen.
    property int maxExpandedWidth: Tokens.controlCenterWidth
    property int maxExpandedHeight: Tokens.controlCenterHeight
    readonly property int expandedWidth: Math.min(Tokens.controlCenterWidth, maxExpandedWidth)
    // Same height regardless of activeTab - see the note on
    // Tokens.controlCenterHeight for why Overview doesn't need its own,
    // smaller figure here.
    readonly property int expandedHeight: Math.min(Tokens.controlCenterHeight, maxExpandedHeight)

    property color backgroundColor: "#80202A20"
    property color borderColor: "#33FFFFFF"
    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color accentColor: "#8FEA63"
    property color accentAltColor: "#78E6B0"
    property color accentTintColor: "#8FEA63"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property int textSize: Tokens.textBodyLarge
    property int barRadius: Tokens.radiusBar
    property color segmentColor: "#1A9BEF7D"
    property color warningColor: "#F26D6D"
    // Palette for the expanded control-center body (tiles, toggle rows);
    // the header row above uses the props above instead.
    property color softBorderColor: "#22FFFFFF"
    property color cardColor: "#2F596351"
    property color activeFillColor: "#52D8E7B0"
    property color offFillColor: "#28FFFFFF"
    property color secondaryAccentColor: "#78E6B0"
    property color tertiaryAccentColor: "#D7A6FF"
    property string monoFamily: "monospace"
    property real batteryPercentage: 100
    property bool batteryPresent: true
    property bool batteryCharging: false
    property string batteryTimeText: ""
    property string batteryDurationText: ""
    property bool networkStatusReady: false
    property bool wifiDisconnected: false
    property bool vpnActive: false
    property real contentLeftPadding: Tokens.space3
    property real contentRightPadding: Tokens.space3
    property string promptShape: "none"
    property int promptResizeDuration: 0
    property bool promptTransition: false
    readonly property bool promptActive: promptShape !== "none"

    // ---- Control center (expanded body) data pass-through ------------------
    // sourced from sidePanel (a per-instance PopupWindow, not a singleton) so
    // it has to be threaded through shell.qml -> CenterBar -> ControlCenter.
    // System metrics and Pipewire are Quickshell singletons/services and are
    // read directly inside ControlCenter.qml instead - no plumbing needed.
    property bool weatherAvailable: false
    property string weatherTemperatureText: ""
    property string weatherSummary: ""
    property string weatherIconName: "cloud"
    property bool wifiEnabled: false
    property bool wifiConnected: false
    property string wifiStatusText: "Checking"
    property bool bluetoothEnabled: false
    property bool bluetoothAvailable: true
    property string bluetoothStatusText: "Checking"
    property var bluetoothDevices: []
    // MediaVinyl already resolves "prefer Spotify, else whatever is playing"
    // for the collapsed header disc; reuse that instead of re-implementing
    // player selection here.
    readonly property var mprisPlayer: mediaVinyl.player

    // Expanding and collapsing run on different curves and durations, but a
    // Behavior reads its animation's duration/easing at the instant the
    // animation starts. Binding those to controlCenterOpen would put them in
    // an unordered race with the width/height bindings the same flag drives,
    // so the direction is published here first, imperatively, and every
    // transition-timing binding below reads this instead.
    property bool expanding: false

    function setPromptShape(shape, durationMs, grow) {
        promptResizeDuration = durationMs;
        promptTransition = true;
        expanding = grow;
        promptShape = shape;
        promptResizeTimer.interval = durationMs;
        promptResizeTimer.restart();
    }

    Timer {
        id: promptResizeTimer
        interval: centerBar.promptResizeDuration
        onTriggered: centerBar.promptTransition = false
    }

    Timer {
        id: promptBlockTimer
        interval: Tokens.durBarCollapse
    }

    readonly property bool authSettled: !promptActive && !authOpen && !fingerprintPrompt.active
        && FingerprintPromptService.phase === "idle" && !PolkitService.active && !promptBlockTimer.running

    onAuthSettledChanged: {
        if (authSettled && authResumeMenu !== null)
            authResumeTimer.restart();
        else if (!authSettled)
            authResumeTimer.stop();
    }

    Timer {
        id: authResumeTimer
        // Let adjacent PAM requests reuse the folded bar without flashing a menu.
        interval: 150
        onTriggered: {
            if (!centerBar.authSettled)
                return;
            const menu = centerBar.authResumeMenu;
            centerBar.authResumeMenu = null;
            if (!menu)
                return;
            if (menu.kind === "power")
                centerBar.setPowerMenuOpen(true);
            else if (menu.kind === "controlCenter")
                centerBar.openControlCenterTab(menu.tab, menu.mode);
        }
    }

    function rememberMenuForAuth() {
        if (authResumeMenu !== null)
            return;
        if (controlCenterOpen) {
            const mode = activeTab === "connectivity" ? connectivityMode
                : activeTab === "launch" ? launchMode : "";
            authResumeMenu = { kind: "controlCenter", tab: activeTab, mode: mode };
        } else if (powerMenuOpen) {
            authResumeMenu = { kind: "power" };
        }
    }

    function forgetAuthResumeMenu() {
        authResumeMenu = null;
        authResumeTimer.stop();
    }

    function resumeMenuFromAuth() {
        const menu = authResumeMenu;
        authResumeMenu = null;
        authResumeTimer.stop();
        if (!menu)
            return;

        promptTransition = false;
        if (menu.kind === "controlCenter") {
            setActiveTab(menu.tab, menu.mode);
            overviewResetTimer.stop();
            expanding = true;
            promptShape = "none";
            promptResizeTimer.stop();
            controlCenterOpen = true;
        } else if (menu.kind === "power") {
            powerMenuEnterDelay = bodyExitDuration;
            powerMenuEnterDuration = Math.max(1, Tokens.durBarExpand - powerMenuEnterDelay);
            expanding = height < powerStrip.stripHeight;
            powerMenuEntering = true;
            promptShape = "none";
            promptResizeTimer.stop();
            powerMenuOpen = true;
        }
    }

    Connections {
        target: FingerprintPromptService

        function closeForFingerprintRequest() {
            const closedPanel = centerBar.controlCenterOpen || centerBar.powerMenuOpen;
            if (FingerprintPromptService.phase !== "idle"
                    && closedPanel)
                centerBar.rememberMenuForAuth();
            if (FingerprintPromptService.phase !== "idle" && centerBar.controlCenterOpen)
                centerBar.closeControlCenter();
            if (FingerprintPromptService.phase !== "idle" && centerBar.powerMenuOpen)
                centerBar.closePowerMenu();
            if (FingerprintPromptService.phase !== "idle" && closedPanel) {
                fingerprintPrompt.panelExitDuration = centerBar.bodyExitDuration;
                fingerprintPrompt.enterFromPanel = true;
                promptBlockTimer.stop();
            }
        }

        function onPhaseChanged() {
            closeForFingerprintRequest();
        }

        function onRequestIdChanged() {
            closeForFingerprintRequest();
        }
    }

    // A polkit request takes the bar over from the power strip and the control
    // center once it asks for typed input, and stays open while the request is
    // active. A fingerprint-first PAM stack keeps the bar on the fingerprint
    // prompt until polkit asks for the password (handOffToPolkit() then grows
    // that window straight into this prompt); later fingerprint requests
    // stay off screen (blocked below) while the reader works without it.
    function syncAuthOpen() {
        const open = PolkitService.active
            && (authOpen || (!promptActive && FingerprintPromptService.phase === "idle" && PolkitService.awaitingInput));
        if (open === authOpen)
            return;

        promptTransition = false;
        if (open) {
            authHandoff = false;
            const fromPanel = controlCenterOpen || powerMenuOpen;
            authEnterDelay = fromPanel ? bodyExitDuration : headerExitDuration;
            authEnterDuration = Math.max(1, (fromPanel ? Tokens.durBarCollapse : Tokens.durBarExpand) - authEnterDelay);
            expanding = !fromPanel;
            authEntering = true;
            authOpen = true;
            rememberMenuForAuth();
            if (powerMenuOpen) {
                powerMenuEntering = false;
                powerMenuOpen = false;
            }
            if (controlCenterOpen)
                setControlCenterOpen(false);
        } else {
            authHandoff = false;
            expanding = false;
            authEntering = false;
            authOpen = false;
            if (authResumeMenu !== null && FingerprintPromptService.phase === "idle"
                    && !fingerprintPrompt.active) {
                resumeMenuFromAuth();
            } else {
                promptBlockTimer.restart();
            }
        }
    }

    function handOffToPolkit(notice, durationMs) {
        if (!PolkitService.active)
            return;
        // The scanner window grows into the password prompt instead of folding back to the bar.
        authHandoff = true;
        authEntering = true;
        authEnterDelay = 0;
        authEnterDuration = durationMs;
        polkitPrompt.fallbackNotice = notice;
        rememberMenuForAuth();
        authOpen = true;
        if (powerMenuOpen) {
            powerMenuEntering = false;
            powerMenuOpen = false;
        }
        if (controlCenterOpen)
            setControlCenterOpen(false);
        setPromptShape("none", durationMs, true);
    }

    // A password the prompt handed over was accepted: fold into the same
    // verdict capsule a fingerprint match uses instead of collapsing to the bar.
    function playAuthSuccess() {
        if (!authOpen)
            return;
        if (!fingerprintPrompt.playPasswordVerdict(PolkitService.message))
            return;
        authHandoff = false;
        authEntering = false;
        authOpen = false;
    }

    onPromptActiveChanged: syncAuthOpen()
    Component.onCompleted: syncAuthOpen()

    Connections {
        target: PolkitService

        function onActiveChanged() {
            centerBar.syncAuthOpen();
        }

        function onAwaitingInputChanged() {
            centerBar.syncAuthOpen();
        }

        function onSucceededChanged() {
            if (PolkitService.succeeded)
                centerBar.playAuthSuccess();
        }
    }

    Connections {
        target: FingerprintPromptService

        function onPhaseChanged() {
            centerBar.syncAuthOpen();
        }
    }

    // Stage offsets for the transition, expressed as fractions of the bar's
    // own resize so retuning durBarResize (or overriding it from Settings >
    // Compositor) keeps the choreography proportional.
    readonly property int headerExitDuration: Math.round(Tokens.durBarExpand * 0.45)
    readonly property int bodyEnterDelay: Math.round(Tokens.durBarExpand * 0.4)
    readonly property int bodyEnterDuration: Tokens.durBarExpand - bodyEnterDelay
    readonly property int bodyExitDuration: Math.round(Tokens.durBarCollapse * 0.5)
    readonly property int headerReturnDelay: Math.round(Tokens.durBarCollapse * 0.55)
    readonly property int headerReturnDuration: Math.round(Tokens.durBarCollapse * 0.6)

    function setPowerMenuOpen(open) {
        if (open && (promptActive || authOpen || FingerprintPromptService.phase !== "idle"))
            return;
        if (open === powerMenuOpen)
            return;

        promptTransition = false;
        if (open) {
            const fromControlCenter = controlCenterOpen;
            // Wait for whatever currently occupies the band to clear: the
            // control-center body when shrinking down from it, the header row
            // when growing out of the collapsed bar.
            powerMenuEnterDelay = fromControlCenter ? bodyExitDuration : headerExitDuration;
            powerMenuEnterDuration = Math.max(1, (fromControlCenter ? Tokens.durBarCollapse : Tokens.durBarExpand) - powerMenuEnterDelay);
            expanding = !fromControlCenter;
            powerMenuEntering = true;
            powerMenuOpen = true;
            if (fromControlCenter)
                setControlCenterOpen(false);
        } else {
            promptBlockTimer.restart();
            expanding = false;
            powerMenuEntering = false;
            powerMenuOpen = false;
        }
    }
    function togglePowerMenu() { setPowerMenuOpen(!powerMenuOpen); }
    function closePowerMenu() { setPowerMenuOpen(false); }

    function setControlCenterOpen(open) {
        if (open && (promptActive || authOpen || FingerprintPromptService.phase !== "idle"))
            return;
        if (open === controlCenterOpen)
            return;
        if (open && powerMenuOpen) {
            powerMenuEntering = false;
            powerMenuOpen = false;
        }

        promptTransition = false;
        if (!open)
            promptBlockTimer.restart();
        expanding = open;
        controlCenterOpen = open;
        // Every open lands on Overview - this is a glance-first dashboard,
        // and whatever tab a previous session ended on is one click away
        // again via the tab bar. Deferred until the body has actually
        // finished fading out (bodyExitDuration) rather than set the instant
        // controlCenterOpen flips - the tab content's own visible bindings
        // key off activeTab regardless of fade progress, so setting it
        // synchronously swapped whatever tab was showing for Overview while
        // the body was still visibly fading out.
        if (!open)
            overviewResetTimer.restart();
        else
            overviewResetTimer.stop();
    }

    // See setControlCenterOpen's comment on the deferred reset.
    Timer {
        id: overviewResetTimer
        interval: centerBar.bodyExitDuration
        onTriggered: centerBar.activeTab = "overview"
    }

    function toggleControlCenter() {
        toggleControlCenterTab("overview", "");
    }

    function closeControlCenter() {
        setControlCenterOpen(false);
    }

    // Called by ControlCenter's own tab bar.
    function setActiveTab(tab, mode) {
        if (tab === "connectivity")
            connectivityMode = mode && mode.length > 0 ? mode : (connectivityMode || "wifi");
        if (tab === "launch")
            launchMode = mode && mode.length > 0 ? mode : (launcherDefaultTab === 1 ? "files" : "apps");

        activeTab = tab;
    }

    // Called by external triggers (the collapsed header's bell icon, the
    // notifications GlobalShortcut) that need to both land on a specific tab
    // and make sure the panel is actually open to show it.
    function openControlCenterTab(tab, mode) {
        setActiveTab(tab, mode);
        if (!controlCenterOpen)
            setControlCenterOpen(true);
    }

    // Called by GlobalShortcuts that own one specific tab (notifications,
    // network, bluetooth, volume): pressing the same shortcut again while
    // that tab is already showing closes the panel. Pressing it while a
    // different tab is showing just switches tabs - it does not close and
    // reopen, matching openControlCenterTab's existing switch behavior.
    function toggleControlCenterTab(tab, mode) {
        const resolvedMode = tab === "connectivity" ? (mode && mode.length > 0 ? mode : (connectivityMode || "wifi")) : mode;
        const onThisTab = controlCenterOpen && activeTab === tab
            && (tab !== "connectivity" || connectivityMode === resolvedMode)
            && (tab !== "launch" || ((launchMode === "clipboard") === (mode === "clipboard")));
        if (onThisTab)
            setControlCenterOpen(false);
        else
            openControlCenterTab(tab, mode);
    }

    // Gates SystemMetrics' polling Timer - it stays dormant while the
    // control center is collapsed.
    Binding {
        target: SystemMetrics
        property: "active"
        value: centerBar.controlCenterOpen
    }

    anchors.horizontalCenter: parent.horizontalCenter
    // y, not a transform: the window's input/blur masks and the wallpaper board's bar hole all read it.
    // The window starts at the screen top, so padRow is the gap above the bar and a negative y slides
    // it off screen. `tuck` runs 0 (home) .. 1 (above the screen): leaving, the bar dips a few px
    // before it shoots up (InBack); coming back it drops in past home and settles (OutBack).
    property real tuck: 0
    y: Tokens.padRow - tuck * (height + Tokens.padRow * 2)

    NumberAnimation {
        id: tuckAnim
        target: centerBar
        property: "tuck"
    }

    onTuckedAwayChanged: {
        tuckAnim.stop();
        tuckAnim.to = tuckedAway ? 1 : 0;
        tuckAnim.duration = Math.round(Tokens.durModalEnter * (tuckedAway ? 1.5 : 1.8));
        tuckAnim.easing.type = tuckedAway ? Easing.InBack : Easing.OutBack;
        tuckAnim.easing.overshoot = tuckedAway ? 1.2 : 0.9;
        tuckAnim.start();
    }

    // Put the bar straight back while something opaque (the wallpaper shutter) covers it.
    function snapHome() {
        tuckAnim.stop();
        tuck = 0;
    }
    width: promptShape === "window" ? fingerprintPrompt.windowWidth
        : promptShape === "capsule" ? fingerprintPrompt.capsuleWidth
        : authOpen ? polkitPrompt.stripWidth
        : powerMenuOpen ? powerStrip.stripWidth : controlCenterOpen ? expandedWidth : Math.ceil(contentRow.implicitWidth + contentLeftPadding + contentRightPadding)
    height: promptShape === "window" ? fingerprintPrompt.windowHeight
        : promptShape === "capsule" ? Tokens.barHeight
        : authOpen ? polkitPrompt.stripHeight
        : powerMenuOpen ? powerStrip.stripHeight : controlCenterOpen ? expandedHeight : Tokens.barHeight
    radius: promptShape === "window" || authOpen ? fingerprintPrompt.windowRadius : barRadius
    color: backgroundColor
    border.width: Tokens.borderThin + 0.5
    border.color: fingerprintPrompt.borderOverride ? fingerprintPrompt.borderOverrideColor : borderColor

    // Both dimensions on one curve, so the panel reads as a single surface
    // inflating rather than two edges racing each other. Only the expansion
    // carries the overshoot: applied to a collapse it would dip the bar
    // narrower/shorter than the header row it is settling back around, and
    // contentRow is not clipped, so the clock and battery would briefly hang
    // past the rounded edge. A collapse (and any idle width change while
    // collapsed) gets the plain decelerate instead.
    Behavior on width {
        NumberAnimation {
            duration: centerBar.promptTransition ? centerBar.promptResizeDuration
                : centerBar.expanding ? Tokens.durBarExpand : Tokens.durBarCollapse
            easing.type: centerBar.expanding ? Tokens.easeEmphasis : Tokens.easeStandard
            easing.overshoot: Tokens.overshootBar
        }
    }

    Behavior on height {
        NumberAnimation {
            duration: centerBar.promptTransition ? centerBar.promptResizeDuration
                : centerBar.expanding ? Tokens.durBarExpand : Tokens.durBarCollapse
            easing.type: centerBar.expanding ? Tokens.easeEmphasis : Tokens.easeStandard
            easing.overshoot: Tokens.overshootBar
        }
    }

    Behavior on radius {
        NumberAnimation {
            duration: centerBar.promptTransition ? centerBar.promptResizeDuration
                : centerBar.expanding ? Tokens.durBarExpand : Tokens.durBarCollapse
            easing.type: centerBar.expanding ? Tokens.easeEmphasis : Tokens.easeStandard
            easing.overshoot: Tokens.overshootBar
        }
    }

    // Sits behind contentRow so children's MouseAreas still win inside their
    // bounds. On the collapsed bar a click opens the control center. Once it
    // is open, a single click on empty space does nothing (it used to call
    // toggleControlCenter, which switched any other tab back to Overview),
    // and a double click closes it.
    MouseArea {
        // True when the first click of the current click pair opened the
        // panel, so the doubleClicked that follows it doesn't close it again.
        property bool clickOpenedPanel: false

        anchors.fill: parent
        enabled: !centerBar.promptActive && !centerBar.powerMenuOpen && !centerBar.authOpen
        onClicked: {
            clickOpenedPanel = !centerBar.controlCenterOpen;
            if (clickOpenedPanel)
                centerBar.controlCenterRequested();
        }
        onDoubleClicked: {
            if (!clickOpenedPanel && centerBar.controlCenterOpen)
                centerBar.closeControlCenter();
            clickOpenedPanel = false;
        }
    }

    Row {
        id: contentRow

        anchors.left: parent.left
        anchors.leftMargin: centerBar.contentLeftPadding
        anchors.top: parent.top
        // Pinned to the collapsed bar's vertical center regardless of the
        // rectangle's overall height, so the header row doesn't drift when
        // the control center expands downward.
        anchors.topMargin: Math.round((Tokens.barHeight - contentRow.implicitHeight) / 2)
        spacing: Tokens.space2
        // The expanded body reuses this same 44px header band, so the
        // collapsed-only controls (notifications, clock, media disc,
        // battery) fade out and stop accepting input rather than sitting
        // underneath/behind the control center content.
        opacity: centerBar.controlCenterOpen || centerBar.promptActive || centerBar.powerMenuOpen || centerBar.authOpen ? 0 : 1
        enabled: !centerBar.controlCenterOpen && !centerBar.promptActive && !centerBar.powerMenuOpen && !centerBar.authOpen

        // Staged against the bar's resize rather than sharing its duration:
        // on open the header clears out well before the body arrives, on
        // close it waits until the bar is nearly back to size. Running both
        // fades over the full resize (as this did) leaves header and body
        // sitting at ~50% each in the same 44px band for the middle of the
        // transition, which reads as a double exposure.
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation {
                    duration: centerBar.expanding ? 0 : centerBar.headerReturnDelay
                }

                NumberAnimation {
                    duration: centerBar.expanding ? centerBar.headerExitDuration : centerBar.headerReturnDuration
                    easing.type: Tokens.easeStandard
                }
            }
        }

        // Neighbours slide on the bar's own idle resize curve, so items
        // open and close their gap in step with the bar's width instead
        // of snapping into place while the edge is still animating.
        // A move can cancel an unfinished add transition when the status
        // icon, media disc and battery all appear in one tick. Finish the
        // fade here so its opacity cannot stay at 0 or mid-fade all session.
        move: Transition {
            NumberAnimation {
                properties: "x"
                duration: Tokens.durBarCollapse
                easing.type: Tokens.easeStandard
            }

            NumberAnimation {
                property: "opacity"
                to: 1
                duration: Math.round(Tokens.durBarCollapse * 0.6)
                easing.type: Tokens.easeStandard
            }
        }

        // A newly shown child (the media disc and its divider) would
        // otherwise appear at full opacity on top of neighbours that are
        // still sliding out of its way. AnimatedStatusIcon keeps its glyph
        // hidden until its slot has opened, so this is a no-op for those.
        add: Transition {
            SequentialAnimation {
                PropertyAction {
                    property: "opacity"
                    value: 0
                }

                PauseAnimation {
                    duration: Math.round(Tokens.durBarCollapse * 0.4)
                }

                NumberAnimation {
                    property: "opacity"
                    to: 1
                    duration: Math.round(Tokens.durBarCollapse * 0.6)
                    easing.type: Tokens.easeStandard
                }
            }
        }

        NotificationButton {
            // The only place Do Not Disturb is visible with every panel shut,
            // and toasts going quiet is otherwise indistinguishable from
            // nothing having arrived.
            iconName: NotificationService.doNotDisturb ? "bell-off" : "bell-ring"
            tooltipText: NotificationService.doNotDisturb ? "Notifications · Do Not Disturb" : "Notifications"
            hoverColor: centerBar.segmentColor
            pressedColor: Qt.rgba(centerBar.accentTintColor.r, centerBar.accentTintColor.g, centerBar.accentTintColor.b, 0.22)
            borderColor: centerBar.borderColor
            iconColor: centerBar.textColor
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            onClicked: centerBar.notificationsRequested()
        }

        AnimatedStatusIcon {
            active: centerBar.networkStatusReady && centerBar.wifiDisconnected
            iconName: "wifi-off"
            iconColor: centerBar.warningColor
            tooltipText: "Wi-Fi disconnected"
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            barResizeDuration: Tokens.durBarCollapse
            anchors.verticalCenter: parent.verticalCenter
        }

        AnimatedStatusIcon {
            active: centerBar.networkStatusReady && centerBar.vpnActive
            iconName: "shield-check"
            iconColor: centerBar.accentColor
            tooltipText: "VPN active"
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            barResizeDuration: Tokens.durBarCollapse
            anchors.verticalCenter: parent.verticalCenter
        }

        // The tooltip carries no SSID: tooltip text is auto-formatted and the
        // SSID is outside data. The SSID is shown in the Wi-Fi tab banner.
        AnimatedStatusIcon {
            active: ConnectivityService.apRunning
            iconName: "radio-tower"
            iconColor: centerBar.accentColor
            tooltipText: "AP Mode is on"
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            barResizeDuration: Tokens.durBarCollapse
            anchors.verticalCenter: parent.verticalCenter
        }

        // All that says privacy mode is on once the control center is closed.
        AnimatedStatusIcon {
            active: PrivacyModeService.enabled
            iconName: "eye-off"
            iconColor: centerBar.textColor
            tooltipText: "Privacy Mode is on"
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            barResizeDuration: Tokens.durBarCollapse
            anchors.verticalCenter: parent.verticalCenter
        }

        // Capture indicators: the only notice that something is listening
        // or watching, so they carry the warning colour and name the program.
        AnimatedStatusIcon {
            active: PrivacyService.micActive
            iconName: "mic"
            iconColor: centerBar.warningColor
            tooltipText: PrivacyService.summary("Microphone in use", PrivacyService.micApps)
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            barResizeDuration: Tokens.durBarCollapse
            anchors.verticalCenter: parent.verticalCenter
        }

        AnimatedStatusIcon {
            active: PrivacyService.cameraActive
            iconName: "video"
            iconColor: centerBar.warningColor
            tooltipText: PrivacyService.summary("Camera in use", PrivacyService.cameraApps)
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            barResizeDuration: Tokens.durBarCollapse
            anchors.verticalCenter: parent.verticalCenter
        }

        AnimatedStatusIcon {
            active: PrivacyService.screenActive
            iconName: "screen-share"
            iconColor: centerBar.warningColor
            tooltipText: PrivacyService.summary("Screen is being shared", PrivacyService.screenApps)
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            barResizeDuration: Tokens.durBarCollapse
            anchors.verticalCenter: parent.verticalCenter
        }

        AnimatedStatusIcon {
            active: TimerService.active
            iconName: "timer"
            // remainingSeconds is integral; the 200ms tick cannot relayout text.
            labelText: TimerService.remainingSeconds >= TimerService.secondsPerMinute
                ? Math.ceil(TimerService.remainingSeconds / TimerService.secondsPerMinute) + "m"
                : TimerService.formatTime(TimerService.remainingSeconds).replace(/^0/, "")
            iconColor: TimerService.running ? centerBar.accentColor : centerBar.mutedTextColor
            tooltipText: TimerService.label + (TimerService.running ? "" : " · Paused")
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            barResizeDuration: Tokens.durBarCollapse
            anchors.verticalCenter: parent.verticalCenter
        }

        Divider {
            dividerColor: centerBar.borderColor
        }

        Row {
            id: clockDateGroup

            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space1

            Clock {
                fixedWidth: true
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                format: "hh:mm"
                textColor: centerBar.textColor
                textFamily: centerBar.textFamily
                textSize: centerBar.textSize
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "•"
                color: centerBar.textColor
                font.family: centerBar.textFamily
                font.pixelSize: Tokens.textBody
            }

            DateText {
                id: dateText

                anchors.verticalCenter: parent.verticalCenter
                format: "dddd, MM/dd"
                textColor: centerBar.textColor
                textFamily: centerBar.textFamily
                textSize: Tokens.textBody
            }
        }

        Divider {
            dividerColor: centerBar.borderColor
        }

        MediaVinyl {
            id: mediaVinyl

            textColor: centerBar.textColor
            mutedTextColor: centerBar.mutedTextColor
            accentColor: centerBar.accentColor
            hoverColor: centerBar.segmentColor
            textFamily: centerBar.textFamily
            // The disc stays a dark, opaque puck: the bar background darkened and
            // made fully opaque so it reads as vinyl in every theme.
            discColor: Qt.rgba(centerBar.backgroundColor.r * 0.5, centerBar.backgroundColor.g * 0.5, centerBar.backgroundColor.b * 0.5, 1)
            discBorderColor: Qt.rgba(centerBar.textColor.r, centerBar.textColor.g, centerBar.textColor.b, 0.44)
            grooveColor: Qt.rgba(centerBar.mutedTextColor.r, centerBar.mutedTextColor.g, centerBar.mutedTextColor.b, 0.13)
            spindleBorderColor: Qt.rgba(centerBar.textColor.r, centerBar.textColor.g, centerBar.textColor.b, 0.63)
            pressOverlayColor: Qt.rgba(centerBar.backgroundColor.r * 0.2, centerBar.backgroundColor.g * 0.2, centerBar.backgroundColor.b * 0.2, 0.5)
            playGlyphColor: centerBar.textColor
        }

        Divider {
            visible: mediaVinyl.visible
            dividerColor: centerBar.borderColor
        }

        BatteryPill {
            percentage: centerBar.batteryPercentage
            present: centerBar.batteryPresent
            charging: centerBar.batteryCharging
            textColor: centerBar.textColor
            mutedTextColor: centerBar.mutedTextColor
            warningColor: centerBar.warningColor
            textFamily: centerBar.textFamily
        }

    }

    // Space that opens up below the header row as the bar expands. Clipped
    // and zero-height while collapsed so it never intercepts pointer input
    // outside the bar's own rectangle. The inset snaps between 0 and 44
    // rather than sliding, so the control center's content doesn't
    // additionally rise from below the header band on open - it's already
    // revealed by the header's own opacity fade and the bar's width/height
    // growth, and animating the inset on top of that was a second,
    // redundant motion.
    Item {
        id: bodyViewport

        // Snapped, but not at the same moment in both directions. On close
        // the bar is still near full height when controlCenterOpen flips, so
        // insetting immediately drops the still-opaque body 44px in a single
        // frame and shears its bottom off against the bar's edge. Held at 0
        // until the body has finished fading instead. Opening needs no such
        // delay: the body sits at opacity 0 until bodyEnterDelay, long after
        // the inset has settled.
        property real topInset: centerBar.controlCenterOpen ? 0 : Tokens.barHeight

        anchors.top: parent.top
        anchors.topMargin: topInset
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: height > 0 && !centerBar.promptActive
        clip: true

        Behavior on topInset {
            SequentialAnimation {
                PauseAnimation {
                    duration: centerBar.expanding ? 0 : centerBar.bodyExitDuration
                }

                // Sets the target outright - the inset must not interpolate,
                // only wait its turn.
                PropertyAction {
                }
            }
        }

        ControlCenter {
            // Laid out once at the final size and revealed by the viewport's
            // clip instead of filling a container that is still animating:
            // the three columns are fractions of their parent's width, so
            // tracking the growing bar relayouts the whole body - and
            // re-elides every label in it - on every frame of the resize.
            // Centred horizontally to match the bar's own centre anchor so
            // the reveal opens outward from the middle.
            x: Math.round((bodyViewport.width - width) / 2)
            y: 0
            width: centerBar.expandedWidth
            // The whole expanded height, not minus barHeight. This sits at
            // y 0 - the header row it replaces has faded out and reclaimed
            // its 44px, so subtracting that again left the body 44px short of
            // the bar's lower edge and put a second, empty gutter under the
            // columns' feet.
            height: centerBar.expandedHeight
            active: centerBar.controlCenterOpen && !centerBar.promptActive
            backgroundColor: centerBar.backgroundColor
            borderColor: centerBar.borderColor
            softBorderColor: centerBar.softBorderColor
            textColor: centerBar.textColor
            mutedTextColor: centerBar.mutedTextColor
            accentColor: centerBar.accentColor
            accentTintColor: centerBar.accentTintColor
            secondaryAccentColor: centerBar.secondaryAccentColor
            tertiaryAccentColor: centerBar.tertiaryAccentColor
            cardColor: centerBar.cardColor
            activeFillColor: centerBar.activeFillColor
            offFillColor: centerBar.offFillColor
            warningColor: centerBar.warningColor
            textFamily: centerBar.textFamily
            titleFamily: centerBar.titleFamily
            batteryPercentage: centerBar.batteryPercentage
            batteryCharging: centerBar.batteryCharging
            batteryTimeText: centerBar.batteryTimeText
            batteryDurationText: centerBar.batteryDurationText
            weatherAvailable: centerBar.weatherAvailable
            weatherTemperatureText: centerBar.weatherTemperatureText
            weatherSummary: centerBar.weatherSummary
            weatherIconName: centerBar.weatherIconName
            wifiEnabled: centerBar.wifiEnabled
            wifiConnected: centerBar.wifiConnected
            wifiStatusText: centerBar.wifiStatusText
            vpnActive: centerBar.networkStatusReady && centerBar.vpnActive
            bluetoothEnabled: centerBar.bluetoothEnabled
            bluetoothAvailable: centerBar.bluetoothAvailable
            bluetoothStatusText: centerBar.bluetoothStatusText
            bluetoothDevices: centerBar.bluetoothDevices
            mprisPlayer: centerBar.mprisPlayer
            activeTab: centerBar.activeTab
            connectivityMode: centerBar.connectivityMode
            launchMode: centerBar.launchMode
            onTabRequested: function(tab, mode) { centerBar.setActiveTab(tab, mode); }
            onCloseRequested: centerBar.closeControlCenter()
            onEnglishInputRequested: centerBar.englishInputRequested()
            onEnglishInputFocusChanged: function(focused) { centerBar.englishInputFocusChanged(focused); }
            // Enters slightly undersized so it settles into the panel with
            // it rather than appearing already parked. Nothing binds to
            // either property, so both are safe to animate.
            opacity: centerBar.controlCenterOpen ? 1 : 0
            scale: centerBar.controlCenterOpen ? 1 : 0.96
            // The fade takes bodyExitDuration and the viewport now stays
            // open under it for just as long, so without this the body would
            // keep taking clicks while it is on its way out - and the header
            // row underneath re-enables the moment the flag flips.
            enabled: centerBar.controlCenterOpen && !centerBar.promptActive
            transformOrigin: Item.Center
            onWifiToggleRequested: centerBar.wifiToggleRequested()
            onBluetoothToggleRequested: centerBar.bluetoothToggleRequested()
            onPowerRequested: centerBar.powerRequested()

            // Held back until the panel has grown far enough to have room
            // for it, then given the rest of the expansion to land. On close
            // it leaves immediately and faster than the bar collapses, so
            // the body is gone before the header comes back to the band it
            // shares with it.
            Behavior on opacity {
                SequentialAnimation {
                    PauseAnimation {
                        duration: centerBar.expanding ? centerBar.bodyEnterDelay : 0
                    }

                    NumberAnimation {
                        duration: centerBar.expanding ? centerBar.bodyEnterDuration : centerBar.bodyExitDuration
                        easing.type: Tokens.easeStandard
                    }
                }
            }

            Behavior on scale {
                SequentialAnimation {
                    PauseAnimation {
                        duration: centerBar.expanding ? centerBar.bodyEnterDelay : 0
                    }

                    NumberAnimation {
                        duration: centerBar.expanding ? centerBar.bodyEnterDuration : centerBar.bodyExitDuration
                        easing.type: Tokens.easeStandard
                    }
                }
            }
        }
    }

    PowerStrip {
        id: powerStrip

        anchors.fill: parent
        shown: centerBar.powerMenuOpen
        entering: centerBar.powerMenuEntering
        enterDelay: centerBar.powerMenuEnterDelay
        enterDuration: centerBar.powerMenuEnterDuration
        exitDuration: centerBar.bodyExitDuration
        textColor: centerBar.textColor
        mutedTextColor: centerBar.mutedTextColor
        accentColor: centerBar.accentColor
        accentAltColor: centerBar.accentAltColor
        secondaryAccentColor: centerBar.secondaryAccentColor
        tertiaryAccentColor: centerBar.tertiaryAccentColor
        dangerColor: centerBar.warningColor
        borderColor: centerBar.borderColor
        softBorderColor: centerBar.softBorderColor
        hoverFillColor: centerBar.cardColor
        activeFillColor: centerBar.activeFillColor
        pressedFillColor: centerBar.offFillColor
        textFamily: centerBar.textFamily
        titleFamily: centerBar.titleFamily
        onCloseRequested: centerBar.closePowerMenu()
        onLockRequested: centerBar.powerLockRequested()
        onSleepRequested: centerBar.powerSleepRequested()
        onSessionEndRequested: function(label, command) { centerBar.powerSessionEndRequested(label, command); }
        // A tile widening must not inherit the overshoot curve the bar opened
        // with: the tiles animate on durBarCollapse / easeStandard, and the
        // bar's width Behavior has to pick the same pair to stay flush with
        // them. Emitted before stripWidth moves, like every other flag a
        // Behavior reads at its start.
        onResizeRequested: {
            if (centerBar.powerMenuOpen)
                centerBar.expanding = false;
        }
    }

    PolkitPrompt {
        id: polkitPrompt

        anchors.fill: parent
        shown: centerBar.authOpen
        handoff: centerBar.authHandoff
        entering: centerBar.authEntering
        enterDelay: centerBar.authEnterDelay
        enterDuration: centerBar.authEnterDuration
        exitDuration: centerBar.bodyExitDuration
        textColor: centerBar.textColor
        mutedTextColor: centerBar.mutedTextColor
        accentColor: centerBar.accentColor
        warningColor: centerBar.warningColor
        softBorderColor: centerBar.softBorderColor
        fieldColor: centerBar.offFillColor
        hoverFillColor: centerBar.cardColor
        textFamily: centerBar.textFamily
        titleFamily: centerBar.titleFamily
        onInputFocusChanged: function(focused) { centerBar.englishInputFocusChanged(focused); }
    }

    FingerprintPrompt {
        id: fingerprintPrompt

        anchors.fill: parent
        clip: true
        blocked: centerBar.controlCenterOpen || centerBar.powerMenuOpen || centerBar.authOpen || promptBlockTimer.running
        headerExitDuration: centerBar.headerExitDuration
        textColor: centerBar.textColor
        mutedTextColor: centerBar.mutedTextColor
        accentColor: centerBar.accentColor
        warningColor: centerBar.warningColor
        borderColor: centerBar.borderColor
        textFamily: centerBar.textFamily
        monoFamily: centerBar.monoFamily
        titleFamily: centerBar.titleFamily
        onShapeRequested: function(shape, durationMs, grow) {
            if (shape === "none" && fingerprintPrompt.view === "leaving"
                    && centerBar.authResumeMenu !== null && !centerBar.authOpen && !PolkitService.active) {
                centerBar.resumeMenuFromAuth();
            } else {
                centerBar.setPromptShape(shape, durationMs, grow);
            }
        }
        onHandoffRequested: function(notice, durationMs) {
            centerBar.handOffToPolkit(notice, durationMs);
        }
    }

}

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: lockPreview

    property var source
    signal englishInputFocusChanged(bool focused)
    signal authFailed()
    signal unlockRetractRequested()
    readonly property bool fadeCoveredEntry: false
    function requestLiveUnlock() { return false; }

    property int failedAttempts: 0
    property string lockReason: "preview"
    property real lockedAt: 0
    property string primaryScreenName: ""
    property real lockoutUntil: 0
    readonly property bool lockoutPermanent: false
    readonly property int failDeny: 3
    property int recentFailures: 0
    onAuthFailed: {
        failedAttempts++;
        recentFailures++;
        if (recentFailures >= failDeny) {
            lockout = true;
            lockoutUntil = Date.now() + 30000;
            errorMessage = "Account locked";
        }
    }

    function setPrimaryScreen(name) {}

    function dismissWelcome() {
        finishUnlock();
    }

    property color backgroundColor: source ? source.backgroundColor : "#92333F36"
    property color borderColor: source ? source.borderColor : "#42FFFFFF"
    property color softBorderColor: source ? source.softBorderColor : "#22FFFFFF"
    property color textColor: source ? source.textColor : "#F4FAEE"
    property color mutedTextColor: source ? source.mutedTextColor : "#C8D9C1"
    property color accentColor: source ? source.accentColor : "#8FEA63"
    property color accentTintColor: source ? source.accentTintColor : "#8FEA63"
    property color warningColor: source ? source.warningColor : "#F26D6D"
    property string textFamily: source ? source.textFamily : "SF Pro Text"
    property string titleFamily: source ? source.titleFamily : "Google Sans"
    property string username: source ? source.username : ""
    property string lastWallpaperPath: source ? source.lastWallpaperPath : ""
    property bool slowAuth: false
    property bool lockout: false
    property bool lowBattery: false
    property bool charging: false
    property bool fakeTrack: false
    property bool slowMotion: false
    readonly property real motionScale: slowMotion ? 4 : 1
    onMotionScaleChanged: {
        if (lockState === "unlocking")
            unlockMotionScale = Math.max(unlockMotionScale, motionScale);
    }
    readonly property var mediaPlayer: fakeTrack ? fakePlayer : PlayerTargetService.player
    property real batteryPercentage: lowBattery ? 12 : charging ? 64 : source ? source.batteryPercentage : -1
    property bool batteryPresent: lowBattery || charging || (source ? source.batteryPresent : false)
    property bool batteryCharging: charging || (!lowBattery && (source ? source.batteryCharging : false))

    function toggleScenario(index) {
        idleTimerRestart();
        switch (index) {
        case 0: slowAuth = !slowAuth; break;
        case 1:
            if (lockState === "unlocking")
                return;
            lockout = !lockout;
            lockoutUntil = lockout ? Date.now() + 30000 : 0;
            recentFailures = lockout ? failDeny : 0;
            errorMessage = "";
            if (lockout) {
                cancelPasswordForm();
                requestUnlockForm();
            }
            break;
        case 2:
            lowBattery = !lowBattery;
            if (lowBattery) charging = false;
            break;
        case 3:
            charging = !charging;
            if (charging) lowBattery = false;
            break;
        case 4: fakeTrack = !fakeTrack; break;
        case 5: slowMotion = !slowMotion; break;
        }
    }

    QtObject {
        id: fakePlayer
        property int trackIndex: 0
        readonly property var titles: ["Midnight Drive", "Morning Light", "After the Rain"]
        readonly property string trackTitle: titles[trackIndex]
        readonly property string trackArtist: "Preview Ensemble"
        readonly property string trackAlbum: "Lock Sessions"
        readonly property string trackArtUrl: ""
        readonly property string uniqueId: "lock-preview-" + trackIndex
        property bool isPlaying: true
        readonly property real length: 215
        readonly property bool lengthSupported: true
        property real position: 0
        readonly property bool positionSupported: true
        readonly property bool canSeek: true
        readonly property bool canGoNext: true
        readonly property bool canGoPrevious: true
        readonly property bool canTogglePlaying: true

        function togglePlaying() { isPlaying = !isPlaying; }
        function next() {
            trackIndex = (trackIndex + 1) % titles.length;
            position = 0;
        }
        function previous() {
            trackIndex = (trackIndex + titles.length - 1) % titles.length;
            position = 0;
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: lockPreview.windowOpen && lockPreview.fakeTrack && fakePlayer.isPlaying
        onTriggered: {
            if (fakePlayer.position + 1 >= fakePlayer.length)
                fakePlayer.next();
            else
                fakePlayer.position++;
        }
    }

    readonly property int idleTimeoutMs: idleTimer.interval
    property real idleRestartedAt: 0
    property int authTimeoutMs: 8000
    // Drive the timer explicitly; restart()/stop() would break a running binding.
    onLockStateChanged: idleTimerRestart()

    property string lockState: "idle"
    property bool curtainRevealed: false
    property string errorMessage: ""
    property string desktopSnapshotPath: ""
    property bool windowOpen: false
    property var activeCapture: null
    property string capturePath: ""
    property string pendingResponse: ""
    // Keep the backstop long enough even if slow motion is switched off mid-retract.
    property real unlockMotionScale: 1

    function toggle() {
        if (lockState !== "idle") {
            finishUnlock();
            return;
        }

        failedAttempts = 0;
        recentFailures = 0;
        lockoutUntil = 0;
        lockout = false;
        lockReason = "preview";
        lockedAt = Date.now();
        errorMessage = "";
        curtainRevealed = false;
        desktopSnapshotPath = "";
        lockState = "locked-welcome";
        // Capture before mapping; PPM avoids PNG compression (~130ms vs ~20–35ms).
        // A unique source path also prevents QML from reusing a previous image.
        const runtimeDir = Quickshell.env("XDG_RUNTIME_DIR") || "/tmp";
        capturePath = runtimeDir + "/quickshell-lockpreview-" + Date.now() + ".ppm";
        activeCapture = snapshotComponent.createObject(lockPreview, { targetPath: capturePath });
        activeCapture.exec(["/usr/bin/grim", "-t", "ppm", capturePath]);
        snapshotBackstop.restart();
    }

    function showWindow() {
        if (lockState === "idle" || windowOpen)
            return;
        snapshotBackstop.stop();
        windowOpen = true;
    }

    function finishUnlock() {
        if (lockState === "idle")
            return;
        snapshotBackstop.stop();
        fakeAuthTimer.stop();
        authTimeoutTimer.stop();
        unlockBackstop.stop();
        idleTimer.stop();
        windowOpen = false;
        lockState = "idle";
        englishInputFocusChanged(false);
        // A capture owns its path so a late exit cannot reopen a newer cycle.
        const capture = activeCapture;
        activeCapture = null;
        if (capture) {
            if (capture.running)
                capture.running = false;
            else
                capture.destroy();
        }
        cleanupSnapshot(capturePath);
        capturePath = "";
        desktopSnapshotPath = "";
        pendingResponse = "";
        errorMessage = "";
        curtainRevealed = false;
        slowAuth = false;
        lockout = false;
        lockoutUntil = 0;
        recentFailures = 0;
        lowBattery = false;
        charging = false;
        fakeTrack = false;
        slowMotion = false;
        unlockMotionScale = 1;
        fakePlayer.trackIndex = 0;
        fakePlayer.position = 0;
        fakePlayer.isPlaying = true;
    }

    function cleanupSnapshot(path) {
        if (path.length === 0)
            return;
        // Close and a cancelled capture's exit can both request deletion.
        const cleanup = cleanupComponent.createObject(lockPreview);
        cleanup.exec(["rm", "-f", path]);
    }

    function requestUnlockForm() {
        if (lockState !== "locked-welcome" && lockState !== "locked-password-faded")
            return;
        errorMessage = "";
        lockState = "locked-password";
    }

    function cancelPasswordForm() {
        fakeAuthTimer.stop();
        authTimeoutTimer.stop();
        pendingResponse = "";
        errorMessage = "";
        lockState = "locked-welcome";
    }

    function submitPassword(text) {
        if (lockState !== "locked-password")
            return;
        if (!lockoutPermanent && lockoutUntil > Date.now())
            return;
        pendingResponse = text;
        errorMessage = "";
        lockState = "authenticating";
        authTimeoutTimer.restart();
        if (!slowAuth)
            fakeAuthTimer.restart();
    }

    function idleTimerRestart() {
        idleRestartedAt = Date.now();
        if (lockState === "locked-welcome" || lockState === "locked-password")
            idleTimer.restart();
        else
            idleTimer.stop();
    }

    Component {
        id: snapshotComponent
        Process {
            id: capture
            property string targetPath: ""
            onExited: function(exitCode) {
                if (lockPreview.activeCapture === capture) {
                    if (exitCode === 0 && !lockPreview.windowOpen)
                        lockPreview.desktopSnapshotPath = targetPath;
                    lockPreview.activeCapture = null;
                    lockPreview.showWindow();
                } else {
                    lockPreview.cleanupSnapshot(targetPath);
                }
                destroy();
            }
        }
    }

    Component {
        id: cleanupComponent
        Process {
            onExited: destroy()
        }
    }

    Timer {
        id: snapshotBackstop
        interval: 1000
        onTriggered: lockPreview.showWindow()
    }

    Timer {
        id: idleTimer
        interval: 10000
        onTriggered: {
            if (lockPreview.lockState === "locked-welcome" || lockPreview.lockState === "locked-password")
                lockPreview.lockState = "locked-password-faded";
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: lockPreview.lockoutUntil > 0
        onTriggered: {
            if (Date.now() >= lockPreview.lockoutUntil) {
                // Match the real controller's finite-lockout notice cleanup.
                if (lockPreview.errorMessage === "Account locked" || lockPreview.errorMessage === "Too many attempts")
                    lockPreview.errorMessage = "";
                lockPreview.lockoutUntil = 0;
                lockPreview.lockout = false;
                lockPreview.recentFailures = 0;
            }
        }
    }

    Timer {
        id: fakeAuthTimer
        interval: 1200
        onTriggered: {
            if (lockPreview.lockState !== "authenticating")
                return;
            authTimeoutTimer.stop();
            if (lockPreview.pendingResponse === "fail") {
                lockPreview.errorMessage = "Incorrect password";
                lockPreview.lockState = "locked-password";
                lockPreview.authFailed();
            } else {
                lockPreview.recentFailures = 0;
                lockPreview.lockoutUntil = 0;
                lockPreview.lockout = false;
                lockPreview.unlockMotionScale = lockPreview.motionScale;
                lockPreview.lockState = "unlocking";
                unlockBackstop.restart();
            }
            lockPreview.pendingResponse = "";
        }
    }

    Timer {
        id: authTimeoutTimer
        interval: lockPreview.authTimeoutMs
        onTriggered: {
            if (lockPreview.lockState !== "authenticating")
                return;
            fakeAuthTimer.stop();
            lockPreview.errorMessage = "Authentication timed out, try again";
            lockPreview.lockState = "locked-password";
            lockPreview.authFailed();
            lockPreview.pendingResponse = "";
        }
    }

    Timer {
        id: unlockBackstop
        interval: 1600 * Math.max(lockPreview.motionScale, lockPreview.unlockMotionScale)
        onTriggered: lockPreview.finishUnlock()
    }

    // Destroy the window and its one-shot reveal timers at the end of every cycle.
    LazyLoader {
        active: lockPreview.windowOpen
        PanelWindow {
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-lock-preview"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "black"

            LockSurfaceContent {
                anchors.fill: parent
                lock: lockPreview
            }

            Rectangle {
                id: previewPill
                z: 100
                anchors.top: parent.top
                // Move below the clock when centering the pill would reach its column.
                anchors.topMargin: parent.width >= width + 2 * (Tokens.space6 + Tokens.textDisplay * 8)
                    ? Tokens.space3
                    : Tokens.space6 + Tokens.textDisplay + Tokens.textBodyLarge + Tokens.textCaption + Tokens.space3 * 2
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(pillMetrics.advanceWidth + Tokens.padRow * 16 + Tokens.space2 * 8,
                    parent.width - Tokens.space6 * 2)
                height: previewControls.implicitHeight + Tokens.space2 * 2
                radius: Tokens.radiusRow
                color: lockPreview.backgroundColor
                border.color: lockPreview.borderColor
                border.width: Tokens.borderThin

                // Consume blank space and hover too, so the faded-state catcher stays asleep.
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPressed: lockPreview.idleTimerRestart()
                }

                TextMetrics {
                    id: pillMetrics
                    font.family: lockPreview.textFamily
                    font.pixelSize: Tokens.textSmall
                    font.weight: Tokens.weightEmphasis
                    text: previewLabel.text + "Slow auth Lockout Low battery Charging Fake track Slow motion Close"
                }

                Flow {
                    id: previewControls
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: Tokens.space2
                    spacing: Tokens.space2

                    Text {
                        id: previewLabel
                        height: Tokens.controlMedium
                        verticalAlignment: Text.AlignVCenter
                        text: "Lock preview · fail = error"
                        color: lockPreview.textColor
                        font.family: lockPreview.textFamily
                        font.pixelSize: Tokens.textSmall
                        font.weight: Tokens.weightEmphasis
                    }

                    Repeater {
                        model: ["Slow auth", "Lockout", "Low battery", "Charging", "Fake track", "Slow motion", "Close"]
                        delegate: Rectangle {
                            id: scenarioChip
                            required property int index
                            required property string modelData
                            readonly property bool selected: index === 0 ? lockPreview.slowAuth
                                : index === 1 ? lockPreview.lockout
                                : index === 2 ? lockPreview.lowBattery
                                : index === 3 ? lockPreview.charging
                                : index === 4 ? lockPreview.fakeTrack
                                : index === 5 ? lockPreview.slowMotion : false
                            width: chipLabel.implicitWidth + Tokens.padRow * 2
                            height: Tokens.controlMedium
                            radius: Tokens.radiusRow
                            color: selected
                                ? Qt.rgba(lockPreview.accentTintColor.r, lockPreview.accentTintColor.g,
                                    lockPreview.accentTintColor.b, chipMouse.containsMouse ? 0.28 : 0.18)
                                : chipMouse.containsMouse ? lockPreview.softBorderColor : "transparent"
                            border.color: selected ? lockPreview.accentColor : lockPreview.borderColor
                            border.width: Tokens.borderThin

                            Text {
                                id: chipLabel
                                anchors.centerIn: parent
                                text: scenarioChip.modelData
                                color: scenarioChip.selected || scenarioChip.index === 6
                                    ? lockPreview.accentColor : lockPreview.textColor
                                font.family: lockPreview.textFamily
                                font.pixelSize: Tokens.textSmall
                                font.weight: Tokens.weightEmphasis
                            }
                            MouseArea {
                                id: chipMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (scenarioChip.index === 6)
                                        lockPreview.finishUnlock();
                                    else
                                        lockPreview.toggleScenario(scenarioChip.index);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

import QtQuick
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects

// Controller contract (real lock and preview): lockState, username, errorMessage,
// curtainRevealed (written here), desktopSnapshotPath, lastWallpaperPath;
// failedAttempts, lockReason, lockedAt (epoch milliseconds), primaryScreenName;
// idleTimeoutMs, idleRestartedAt (epoch milliseconds), authTimeoutMs;
// lockoutUntil (epoch ms, 0 = none), lockoutPermanent, failDeny, recentFailures;
// Only finite lockoutUntil deadlines disable input; permanent notices still allow PAM.
// backgroundColor, borderColor, softBorderColor, textColor, mutedTextColor,
// accentColor, accentTintColor, warningColor, textFamily, titleFamily;
// batteryPercentage, batteryPresent, batteryCharging; mediaPlayer (MPRIS-compatible),
// motionScale (visual durations only; logic deadlines remain in real time).
// fadeCoveredEntry (covered entry UI fades on the next tick); requestLiveUnlock()
// returns true while the compositor unlock handshake owns the transition;
// unlockRetractRequested() signals all surfaces to run the original retract.
// Functions: requestUnlockForm(), cancelPasswordForm(), submitPassword(text),
// finishUnlock(), idleTimerRestart(), dismissWelcome(), setPrimaryScreen(name).
// Signals: englishInputFocusChanged(bool focused), authFailed() (once per failure).
// Real lock additionally emits unlockedAfterFailures(int count, real lockedAt).
// Create fresh content per cycle: revealFired and the reveal timers are one-shot.
Item {
    id: surfaceContent

    required property var lock
    // The compositor moves the complete pre-lock texture. This copy only
    // paints; the secure surface alone owns input and lock transitions.
    property bool compositorCurtain: false
    readonly property bool backdropReady: curtainBackdrop.ready
    enabled: !compositorCurtain
    property bool isPrimarySurface: true
    property string screenName: ""
    property real infoNow: Date.now()
    property string welcomeGreeting: greetingForHour(new Date().getHours())
    property real lockoutNow: Date.now()
    readonly property bool finiteLockout: !lock.lockoutPermanent && lock.lockoutUntil > lockoutNow
    readonly property bool passwordLayout: lock.lockState !== "locked-welcome" && lock.lockState !== "idle"
    readonly property string greetingText: welcomeGreeting + (lock.username.length > 0 ? ", " + lock.username + "!" : "!")
    readonly property string countdownText: {
        const seconds = Math.max(0, Math.ceil((lock.lockoutUntil - lockoutNow) / 1000));
        return Math.floor(seconds / 60) + ":" + (seconds % 60 < 10 ? "0" : "") + seconds % 60;
    }
    // Keep text and warning kind together; sibling bindings may update in any order.
    readonly property var status: {
        const kind = lock.lockoutPermanent ? "permanent" : finiteLockout ? "lockout"
            : lock.errorMessage.length > 0 ? "error" : "prompt";
        const text = kind === "permanent" ? "Account locked · faillock --reset to unlock"
            : kind === "lockout" ? "Too many attempts · try again in " + countdownText
            : kind === "error" ? lock.errorMessage : "Password for " + lock.username;
        return { kind: kind, text: text };
    }

    function enterAction() {
        enterShortcut.press(0, 1);
        if (lock.lockState === "locked-welcome" || lock.lockState === "locked-password-faded")
            lock.requestUnlockForm();
        else if (lock.lockState === "locked-password")
            lock.submitPassword(passwordField.text);
    }

    function escapeAction() {
        escapeShortcut.press(0, 1);
        if (lock.lockState === "locked-welcome")
            lock.dismissWelcome();
        else if (lock.lockState === "locked-password-faded")
            lock.cancelPasswordForm();
        else if (lock.lockState === "locked-password" || lock.lockState === "authenticating")
            lock.cancelPasswordForm();
    }

    Timer {
        interval: 1000
        repeat: true
        running: surfaceContent.finiteLockout
        onTriggered: surfaceContent.lockoutNow = Date.now()
    }

    function greetingForHour(hour) {
        if (hour >= 5 && hour < 12)
            return "Good morning";
        if (hour >= 12 && hour < 18)
            return "Good afternoon";
        if (hour >= 18 && hour < 22)
            return "Good evening";
        return "Welcome back";
    }

    function lockInfo() {
        const minutes = Math.max(0, Math.floor((infoNow - lock.lockedAt) / 60000));
        const elapsed = minutes < 1 ? "just now" : minutes < 60 ? minutes + " min ago"
            : Math.floor(minutes / 60) + " h " + (minutes % 60) + " min ago";
        const reason = lock.lockReason === "lid" ? "Lid closed"
            : lock.lockReason === "power-menu" ? "From power menu"
            : lock.lockReason === "preview" ? "Preview" : "";
        return "Locked " + Qt.formatTime(new Date(lock.lockedAt), "HH:mm") + " · " + elapsed
            + (reason.length > 0 ? " · " + reason : "");
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: surfaceContent.infoNow = Date.now()
    }

    Connections {
        target: lock
        function onLockoutUntilChanged() { surfaceContent.lockoutNow = Date.now(); }
        function onLockStateChanged() {
            if (lock.lockState === "locked-welcome")
                surfaceContent.welcomeGreeting = surfaceContent.greetingForHour(new Date().getHours());
        }
    }

    // A secondary surface receives keys only to transfer the card; its
    // welcome catcher and password field below never take focus there.
    focus: !isPrimarySurface
    Keys.onPressed: function(event) {
        if (!isPrimarySurface) {
            lock.setPrimaryScreen(screenName);
            event.accepted = true;
        }
    }

    Item {
        id: welcomeKeyCatcher
        anchors.fill: parent
        enabled: surfaceContent.isPrimarySurface
            && (lock.lockState === "locked-welcome" || lock.lockState === "locked-password-faded")
        focus: enabled
        onActiveFocusChanged: lock.englishInputFocusChanged(activeFocus)
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                escapeShortcut.press(0, 1);
                lock.dismissWelcome();
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                surfaceContent.enterAction();
            } else if (event.text.length > 0 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                       && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
                // The state-change connection clears the field synchronously.
                lock.requestUnlockForm();
                passwordField.text = event.text;
                passwordField.cursorPosition = passwordField.text.length;
            } else {
                return;
            }
            event.accepted = true;
        }
    }

    // Disabled password fields cannot receive Escape; keep cancellation available.
    Item {
        enabled: surfaceContent.isPrimarySurface && (lock.lockState === "authenticating"
            || (lock.lockState === "locked-password" && surfaceContent.finiteLockout))
        focus: enabled
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                surfaceContent.escapeAction();
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                surfaceContent.enterAction();
            } else {
                return;
            }
            event.accepted = true;
        }
    }
    anchors.fill: parent

    // ---- reusable UI atoms ----
    component Avatar: Rectangle {
        id: avatarRoot

        property color accentColor
        property color accentTintColor
        property string username: ""
        property string fontFamily
        property bool success: false
        property real motionScale: 1
        property real successDuration: 300 * motionScale
        readonly property real checkDelay: Math.min(Tokens.durFast * 4 / 3 * motionScale, successDuration)
        property real checkProgress: 0

        onSuccessChanged: {
            if (success)
                successMorph.restart();
        }

        width: Tokens.tileMedium
        height: Tokens.tileMedium
        radius: width / 2
        color: Qt.rgba(accentTintColor.r, accentTintColor.g, accentTintColor.b, 0.18)
        border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.4)
        border.width: Tokens.borderThin

        Text {
            id: avatarInitial
            anchors.centerIn: parent
            text: avatarRoot.username.length > 0 ? avatarRoot.username[0].toUpperCase() : "?"
            color: avatarRoot.accentColor
            font.family: avatarRoot.fontFamily
            font.pixelSize: Tokens.textTitle
            font.weight: Tokens.weightTitle
        }

        Shape {
            id: successCheck
            width: avatarRoot.width * 0.45
            height: width
            x: (avatarRoot.width - width) / 2
            y: (avatarRoot.height - height) / 2
            visible: avatarRoot.checkProgress > 0
            ShapePath {
                strokeWidth: Tokens.borderThick + Tokens.borderThin / 2
                strokeColor: avatarRoot.accentColor
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                trim.end: avatarRoot.checkProgress
                startX: successCheck.width * 0.02
                startY: successCheck.height * 0.5
                PathLine { x: successCheck.width * 0.32; y: successCheck.height * 0.8 }
                PathLine { x: successCheck.width * 0.98; y: successCheck.height * 0.18 }
            }
        }

        ParallelAnimation {
            id: successMorph
            NumberAnimation {
                target: avatarInitial
                property: "opacity"
                to: 0
                duration: Math.min(Tokens.durModalEnter * 2 / 3 * avatarRoot.motionScale, avatarRoot.successDuration)
                easing.type: Tokens.easeStandard
            }
            NumberAnimation {
                target: avatarInitial
                property: "scale"
                to: 0.6
                duration: Math.min(Tokens.durModalEnter * 2 / 3 * avatarRoot.motionScale, avatarRoot.successDuration)
                easing.type: Tokens.easeStandard
            }
            SequentialAnimation {
                PauseAnimation { duration: avatarRoot.checkDelay }
                NumberAnimation {
                    target: avatarRoot
                    property: "checkProgress"
                    from: 0
                    to: 1
                    duration: avatarRoot.successDuration - avatarRoot.checkDelay
                    easing.type: Tokens.easeStandard
                }
            }
        }
    }

    component MovingRow: Item {
        id: movingRow
        readonly property real motionScale: surfaceContent.lock.motionScale
        property bool active: false
        property int direction: 1
        property int rowIndex: 0
        property real entryDelay: 0
        property bool ready: false
        property real slideOffset: 0
        opacity: 0
        enabled: active && opacity > 0
        transform: Translate { x: movingRow.slideOffset }
        Component.onCompleted: {
            opacity = active ? 1 : 0;
            slideOffset = active ? 0 : direction * Tokens.space3;
            ready = true;
        }
        onActiveChanged: {
            if (!ready)
                return;
            rowMotion.stop();
            rowMotion.start();
        }
        SequentialAnimation {
            id: rowMotion
            PauseAnimation {
                duration: (movingRow.active ? movingRow.entryDelay : 0)
                    + (movingRow.active ? movingRow.rowIndex : 2 - movingRow.rowIndex)
                    * Tokens.durModalEnter / 6 * movingRow.motionScale
            }
            ParallelAnimation {
                NumberAnimation {
                    target: movingRow
                    property: "slideOffset"
                    to: movingRow.active ? 0 : movingRow.direction * Tokens.space3
                    duration: Tokens.durModalEnter * movingRow.motionScale
                    easing.type: Tokens.easeInOut
                }
                NumberAnimation {
                    target: movingRow
                    property: "opacity"
                    to: movingRow.active ? 1 : 0
                    duration: Tokens.durSlow * movingRow.motionScale
                    easing.type: Tokens.easeInOut
                }
            }
        }
    }

    // tryReveal() is the single idempotent gate: it's called from a
    // min-delay timer, a max-fallback timer, and both images'
    // onStatusChanged, and only ever fires the reveal once
    // (revealFired guard). minDelayTimer avoids a jarring instant-pop
    // reveal when both images happen to already be cached/ready;
    // maxFallbackTimer guarantees the lock UI never hangs even if
    // grim fails or the wallpaper file is missing/corrupt.
    property bool revealFired: false
    property bool coveredElementsReady: false
    readonly property bool elementsRevealed: compositorCurtain || (lock.curtainRevealed
        && (!lock.fadeCoveredEntry || coveredElementsReady))
    Component.onCompleted: {
        if (lock.fadeCoveredEntry)
            Qt.callLater(function() { surfaceContent.coveredElementsReady = true; });
    }

    function tryReveal() {
        if (compositorCurtain || revealFired)
            return;

        // Empty source (wallpaper unset, or snapshot not written by
        // grim yet) counts as "ready" — we never block the reveal
        // waiting on the desktop snapshot specifically, since it
        // arrives asynchronously and may still be empty at this
        // point. Error also counts as ready-enough: a failed decode
        // shouldn't hang the lock UI either, that's what
        // maxFallbackTimer is a backstop for anyway.
        function settled(img) {
            return img.source.toString().length === 0 || img.status === Image.Ready || img.status === Image.Error;
        }

        const readyNow = minDelayTimer.elapsed && settled(curtainBackdrop.image) && settled(desktopSnapshot);
        if (!readyNow && !maxFallbackTimer.elapsed)
            return;

        revealFired = true;
        curtain.armed = true;
        curtain.y = 0;
        lock.curtainRevealed = true;
    }

    Timer {
        id: minDelayTimer
        property bool elapsed: false
        interval: 120
        running: !surfaceContent.compositorCurtain
        onTriggered: {
            elapsed = true;
            surfaceContent.tryReveal();
        }
    }

    Timer {
        id: maxFallbackTimer
        property bool elapsed: false
        interval: 600
        running: !surfaceContent.compositorCurtain
        onTriggered: {
            elapsed = true;
            surfaceContent.tryReveal();
        }
    }

    // Always opaque, including a restored lock with no snapshot/wallpaper.
    Rectangle {
        anchors.fill: parent
        color: "#202820"
    }

    FastBlur {
        anchors.fill: parent
        source: curtainBackdrop.image
        radius: 64
    }
    Rectangle {
        anchors.fill: parent
        color: "#40000000"
    }

    // ---- curtain: blurred wallpaper sliding down once the lock is confirmed ----
    Item {
        id: curtain

        property bool armed: false
        property bool startsCovered: false

        // NOT anchors.fill: parent — anchors take precedence over an
        // explicit `y` binding in QML, so with anchors.fill the `y:
        // -height` below (and tryReveal's imperative `curtain.y = 0`)
        // would be silently overridden and the curtain would sit
        // permanently at y=0. Explicit geometry instead; children
        // below still use anchors.fill: parent relative to curtain,
        // which is unaffected since width/height are set here.
        x: 0
        width: parent.width
        height: parent.height
        clip: true

        LockBackdrop {
            id: curtainBackdrop
            anchors.fill: parent
            wallpaperPath: lock.lastWallpaperPath
            onReadyChanged: surfaceContent.tryReveal()
        }

        // Lock windows start at 0x0. Keep covered entry at y=0 as their
        // height arrives, independently of later controller state changes.
        y: startsCovered ? 0 : -height
        Component.onCompleted: {
            if (surfaceContent.compositorCurtain || lock.curtainRevealed) {
                surfaceContent.revealFired = true;
                startsCovered = true;
            }
        }

        Behavior on y {
            enabled: curtain.armed
            NumberAnimation {
                duration: 720 * lock.motionScale
                easing.type: Tokens.easeInOut
            }
        }
    }

    // Explicit animation (not the Behavior above) for the retract,
    // specifically so it has a real completion signal to release the
    // lock from — see the comment on unlockTimer in the outer Scope
    // for why a wall-clock timer alone was wrong here. `finished`
    // (not `stopped`) is used deliberately: `stopped` also fires on
    // interruption, `finished` only fires when the animation
    // actually ran to completion.
    NumberAnimation {
        id: retractAnim

        target: curtain
        property: "y"
        to: -curtain.height
        duration: 720 * lock.motionScale
        easing.type: Tokens.easeInOut
        onFinished: {
            console.log("[LockScreen] retractAnim finished, releasing lock");
            lock.finishUnlock();
        }
    }

    // The ring's success fill completes in 300ms before the 500ms beat;
    // unlockTimer (1600ms) and the preview's scaled unlockBackstop both
    // still exceed the beat plus the 720ms retract.
    Timer {
        id: successBeatTimer

        interval: 500 * lock.motionScale
        repeat: false
        onTriggered: {
            if (lock.lockState !== "unlocking")
                return;

            if (lock.requestLiveUnlock())
                return;
            surfaceContent.startRetract();
        }
    }

    function startRetract() {
        if (compositorCurtain || lock.lockState !== "unlocking" || retractAnim.running)
            return;
        console.log("[LockScreen] starting curtain retract");
        lock.curtainRevealed = false;
        // A Behavior and a direct Animation targeting the same
        // property fight each other, so disarm the entry
        // Behavior before driving y explicitly. If the entry
        // slide is still mid-flight, retractAnim just starts
        // from whatever y it's currently at — no special-casing
        // needed.
        curtain.armed = false;
        retractAnim.start();
    }

    // Reverse of the entry slide, on successful auth. Connections on the
    // controller (not WlSessionLockSurface.visible!) is safe — it's
    // specifically WlSessionLockSurface.visible that segfaults.
    Connections {
        target: lock
        function onUnlockRetractRequested() { surfaceContent.startRetract(); }
        function onLockStateChanged() {
            if (surfaceContent.compositorCurtain)
                return;
            if (lock.lockState === "unlocking") {
                successBeatTimer.start();
                return;
            }
            successBeatTimer.stop();
            // The unlock was cancelled by a lock request: cover the screen
            // again at once. stop() does not emit finished, so the lock is
            // not released. On "idle" the surface is going away anyway.
            if (lock.lockState !== "idle" && retractAnim.running) {
                retractAnim.stop();
                curtain.y = 0;
            }
        }
    }

    // ---- desktop snapshot: the screen as it looked right before locking.
    // Pinned to curtain's bottom edge (y: curtain.y + curtain.height) so
    // it's pushed down and off the bottom in lockstep with the curtain
    // sliding in from the top — no gap or overlap between the two at any
    // point in the animation, since it just rides curtain's own motion
    // instead of running a separate synchronized animation. ----
    Image {
        id: desktopSnapshot

        anchors.left: parent.left
        anchors.right: parent.right
        height: parent.height
        y: curtain.y + curtain.height
        // Curtain position already carries the 720ms easing in both directions.
        transform: Scale {
            origin.x: desktopSnapshot.width / 2
            origin.y: desktopSnapshot.height / 2
            xScale: Tokens.scaleModalEnter + (1 - Tokens.scaleModalEnter)
                * Math.max(0, Math.min(1, -curtain.y / Math.max(1, curtain.height)))
            yScale: xScale
        }
        source: lock.desktopSnapshotPath.length > 0 ? "file://" + lock.desktopSnapshotPath : ""
        fillMode: Image.PreserveAspectCrop
        // Synchronous on purpose: the lock now only engages (see
        // engageLock()) after desktopSnapshotPath is already set, so
        // this decode happens during surface creation, before
        // anything is composited. A blocking decode of one
        // screen-sized ppm is cheap insurance
        // that the very first composited frame already shows the
        // desktop image at y=0 (indistinguishable from the real
        // desktop) instead of a blank/loading frame. wallpaperSource
        // stays async since it's offscreen behind the curtain until
        // the reveal, which already gates on its status.
        asynchronous: false
        cache: false
        sourceSize.width: width
        sourceSize.height: height
        onStatusChanged: surfaceContent.tryReveal()
    }

    // background click/hover catcher for the idle-fade wake, sitting
    // BELOW the card in z-order (declared before it) so clicks on the
    // card still reach the card's own buttons first.
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        propagateComposedEvents: true
        onPositionChanged: {
            if (!surfaceContent.isPrimarySurface)
                return;
            lock.idleTimerRestart();
            // Waking from the faded state goes back to the welcome
            // card, not straight into the password form — the user
            // has to press Unlock again, same as a fresh engage().
            if (lock.lockState === "locked-password-faded")
                lock.cancelPasswordForm();
        }
        onPressed: function (mouse) {
            if (!surfaceContent.isPrimarySurface) {
                lock.setPrimaryScreen(surfaceContent.screenName);
                mouse.accepted = true;
                return;
            }
            lock.idleTimerRestart();
            if (lock.lockState === "locked-password-faded")
                lock.cancelPasswordForm();

            mouse.accepted = false;
        }
    }

    // Passive tap tracking also catches input consumed by the card or media controls.
    TapHandler {
        enabled: surfaceContent.isPrimarySurface && lock.lockState === "locked-password"
        onPressedChanged: {
            if (pressed)
                lock.idleTimerRestart();
        }
    }

    // ---- clock + date, top left ----
    Column {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: Tokens.space6
        spacing: Tokens.space1
        transform: Translate { y: lock.lockState === "unlocking" ? curtain.y : 0 }
        opacity: lock.lockState === "unlocking" || surfaceContent.elementsRevealed ? 1 : 0

        Behavior on opacity {
            enabled: lock.lockState !== "unlocking"
            NumberAnimation {
                duration: Tokens.durSlow * lock.motionScale
                easing.type: Tokens.easeStandard
            }
        }

        Clock {
            format: "hh:mm"
            textColor: lock.textColor
            textFamily: lock.titleFamily
            textSize: Tokens.textDisplay
        }

        DateText {
            format: "dddd, MMMM d"
            textColor: lock.mutedTextColor
            textFamily: lock.textFamily
            textSize: Tokens.textBodyLarge
        }

        Text {
            text: surfaceContent.lockInfo()
            color: lock.mutedTextColor
            opacity: 0.58
            font.family: lock.textFamily
            font.pixelSize: Tokens.textCaption
        }
    }

    // ---- battery status, bottom left. Same BatteryPill used in the
    // collapsed bar header, not the dashboard's BatteryGauge chip -
    // BatteryPill self-anchors anchors.verticalCenter to its parent,
    // so that has to be cleared before anchors.bottom is set here or
    // the two anchor lines fight (same trap as SvgIcon). ----
    BatteryPill {
        id: lockBattery

        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.space6
        anchors.verticalCenter: undefined
        transform: Translate { y: lock.lockState === "unlocking" ? curtain.y : 0 }
        opacity: lock.lockState === "unlocking" || surfaceContent.elementsRevealed ? 1 : 0
        percentage: lock.batteryPercentage
        present: lock.batteryPresent
        charging: lock.batteryCharging
        textColor: lock.textColor
        mutedTextColor: lock.mutedTextColor
        warningColor: lock.warningColor
        textFamily: lock.textFamily

        Behavior on opacity {
            enabled: lock.lockState !== "unlocking"
            NumberAnimation {
                duration: Tokens.durSlow * lock.motionScale
                easing.type: Tokens.easeStandard
            }
        }
    }

    // ---- now playing, bottom center. Gated on an actual track
    // (rather than always showing MediaLpPanel's own "Your next
    // record" empty state, which reads fine parked in the control
    // center but is clutter on a glance-first lock screen) ----
    MediaLpPanel {
        id: lockMediaPanel

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.space6
        width: 380
        visible: surfaceContent.isPrimarySurface && hasTrack
        transform: Translate { y: lock.lockState === "unlocking" ? curtain.y : 0 }
        opacity: lock.lockState === "unlocking" || surfaceContent.elementsRevealed ? 1 : 0
        player: lock.mediaPlayer
        active: surfaceContent.elementsRevealed || lock.lockState === "unlocking"
        lyricsEnabled: true
        textColor: lock.textColor
        mutedTextColor: lock.mutedTextColor
        accentColor: lock.accentColor
        accentTintColor: lock.accentTintColor
        softBorderColor: lock.softBorderColor
        cardColor: lock.backgroundColor
        textFamily: lock.textFamily

        Behavior on opacity {
            enabled: lock.lockState !== "unlocking"
            NumberAnimation {
                duration: Tokens.durSlow * lock.motionScale
                easing.type: Tokens.easeStandard
            }
        }
    }

    Row {
        id: shortcutHints
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.space6
        spacing: Tokens.space2
        visible: surfaceContent.isPrimarySurface
        readonly property bool showCancel: lock.lockState !== "locked-welcome"
            && lock.lockState !== "locked-password-faded" && lock.lockState !== "idle"
        readonly property bool showCountdown: showCancel && surfaceContent.finiteLockout
        transform: Translate { y: lock.lockState === "unlocking" ? curtain.y : 0 }
        opacity: (lock.lockState === "unlocking" || (surfaceContent.elementsRevealed
            && lock.lockState !== "locked-password-faded") ? 1 : 0)
            * (lock.lockState === "authenticating" ? Tokens.disabledControlOpacity : 1)
        enabled: opacity > 0.05 && lock.lockState !== "unlocking"
        Behavior on opacity {
            enabled: lock.lockState !== "unlocking"
            NumberAnimation { duration: Tokens.durSlow * lock.motionScale; easing.type: Tokens.easeExit }
        }

        Item {
            visible: shortcutHints.showCancel
            implicitWidth: escapeHint.implicitWidth
            implicitHeight: escapeHint.implicitHeight
            Row {
                id: escapeHint
                spacing: Tokens.space1
                ShortcutHintKey {
                    id: escapeShortcut
                    text: "Esc"
                    hintColor: lock.mutedTextColor
                    hintFontFamily: lock.textFamily
                    hintOutlineColor: lock.backgroundColor
                }
                Text {
                    text: "cancel"
                    color: lock.mutedTextColor
                    font.family: lock.textFamily
                    font.pixelSize: Tokens.textCaption
                    style: Text.Outline
                    styleColor: lock.backgroundColor
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: surfaceContent.escapeAction()
            }
        }
        Text {
            visible: shortcutHints.showCancel
            text: "·"
            color: lock.mutedTextColor
            font.family: lock.textFamily
            font.pixelSize: Tokens.textCaption
            style: Text.Outline
            styleColor: lock.backgroundColor
        }
        Item {
            visible: !shortcutHints.showCountdown
            implicitWidth: enterHint.implicitWidth
            implicitHeight: enterHint.implicitHeight
            Row {
                id: enterHint
                spacing: Tokens.space1
                ShortcutHintKey {
                    id: enterShortcut
                    text: "Enter"
                    hintColor: lock.mutedTextColor
                    hintFontFamily: lock.textFamily
                    hintOutlineColor: lock.backgroundColor
                }
                Text {
                    text: "unlock"
                    color: lock.mutedTextColor
                    font.family: lock.textFamily
                    font.pixelSize: Tokens.textCaption
                    style: Text.Outline
                    styleColor: lock.backgroundColor
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: surfaceContent.enterAction()
            }
        }
        Text {
            visible: shortcutHints.showCountdown
            text: "try again in " + surfaceContent.countdownText
            color: lock.warningColor
            font.family: lock.textFamily
            font.pixelSize: Tokens.textCaption
            style: Text.Outline
            styleColor: lock.backgroundColor
        }
    }

    // ---- unlock card, right side ----
    Rectangle {
        id: card
        visible: surfaceContent.isPrimarySurface
        readonly property bool passwordLayout: surfaceContent.passwordLayout
        readonly property real layoutDuration: Tokens.durModalEnter * lock.motionScale
        readonly property real welcomeExitDuration: (Tokens.durModalEnter / 3
            + Math.max(Tokens.durModalEnter, Tokens.durSlow)) * lock.motionScale
        readonly property real welcomeHeight: welcomeColumn.implicitHeight + Tokens.padPanel * 2
        readonly property real passwordHeight: passwordColumn.implicitHeight + Tokens.padPanel * 2
        readonly property real targetHeight: passwordLayout ? passwordHeight : welcomeHeight
        property real layoutHeight: 0
        property bool layoutReady: false

        Component.onCompleted: {
            layoutHeight = targetHeight;
            layoutReady = true;
        }
        onTargetHeightChanged: {
            if (layoutReady)
                cardResize.restart();
        }

        width: 320
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: Tokens.space6
        // Centre the animated height so both edges move together in either direction.
        height: layoutHeight
        radius: Tokens.radiusCard
        color: lock.backgroundColor
        border.color: lock.borderColor
        border.width: Tokens.borderThick
        opacity: lock.lockState === "unlocking" || (surfaceContent.elementsRevealed && lock.lockState !== "locked-password-faded") ? 1 : 0
        scale: lock.lockState === "unlocking" || surfaceContent.elementsRevealed ? 1 : Tokens.scaleModalEnter
        // Disabled while faded so clicks land on the background catcher
        // (just wakes the card) instead of hitting invisible buttons.
        enabled: opacity > 0.05

        // Shake feedback on a failed attempt. A `transform` offset,
        // not `card.x` directly - card's x is a continuous binding
        // from anchors.right/rightMargin above, and animating x would
        // silently sever that binding the instant the animation's
        // first frame writes to it (same class of trap as the
        // curtain's anchors-vs-y note above). transform applies
        // after layout and never touches x, so it can't conflict.
        transform: Translate {
            id: cardShakeOffset
            y: lock.lockState === "unlocking" ? curtain.y : 0
        }

        SequentialAnimation {
            id: cardShakeAnim
            NumberAnimation { target: cardShakeOffset; property: "x"; to: -10; duration: 60 * lock.motionScale; easing.type: Tokens.easeStandard }
            NumberAnimation { target: cardShakeOffset; property: "x"; to: 10; duration: 60 * lock.motionScale; easing.type: Tokens.easeStandard }
            NumberAnimation { target: cardShakeOffset; property: "x"; to: -6; duration: 60 * lock.motionScale; easing.type: Tokens.easeStandard }
            NumberAnimation { target: cardShakeOffset; property: "x"; to: 6; duration: 60 * lock.motionScale; easing.type: Tokens.easeStandard }
            NumberAnimation { target: cardShakeOffset; property: "x"; to: 0; duration: 60 * lock.motionScale; easing.type: Tokens.easeStandard }
        }

        Connections {
            target: lock
            function onAuthFailed() {
                cardShakeAnim.restart();
            }
        }

        Behavior on opacity {
            enabled: lock.lockState !== "unlocking"
            NumberAnimation {
                duration: Tokens.durSlow * lock.motionScale
                easing.type: Tokens.easeExit
            }
        }

        Behavior on scale {
            enabled: lock.lockState !== "unlocking"
            NumberAnimation {
                duration: Tokens.durMedium * lock.motionScale
                easing.type: Tokens.easeStandard
            }
        }

        // Leave before shrinking; grow before welcoming. Restarting captures
        // the current height, including when Escape interrupts either phase.
        SequentialAnimation {
            id: cardResize
            PauseAnimation { duration: card.passwordLayout ? card.welcomeExitDuration : 0 }
            NumberAnimation {
                target: card
                property: "layoutHeight"
                to: card.targetHeight
                duration: card.layoutDuration
                easing.type: Tokens.easeInOut
            }
        }

        Item {
            id: cardContent
            anchors.fill: parent
            anchors.margins: Tokens.borderThick
            clip: true
        }

        Avatar {
            id: avatar
            z: 1
            x: surfaceContent.passwordLayout ? Tokens.padPanel : (card.width - width) / 2
            y: Tokens.padPanel + (surfaceContent.passwordLayout ? passwordHeader.y
                + (passwordHeader.height - height) / 2 : 0)
            accentColor: lock.accentColor
            accentTintColor: lock.accentTintColor
            username: lock.username
            fontFamily: lock.titleFamily
            success: lock.lockState === "unlocking"
            motionScale: lock.motionScale
            successDuration: 300 * lock.motionScale

            Behavior on x {
                NumberAnimation { duration: card.layoutDuration; easing.type: Tokens.easeInOut }
            }
            Behavior on y {
                NumberAnimation { duration: card.layoutDuration; easing.type: Tokens.easeInOut }
            }

            Item {
                id: authRing
                anchors.centerIn: parent
                width: parent.width + 2 * (Tokens.space1 + Tokens.borderThick)
                height: width
                readonly property real arcRadius: (width - Tokens.borderThick) / 2
                // Clock degrees are unwrapped: zero is twelve, positive is clockwise.
                property real tail: 0
                property real head: 8
                property color ringColor: lock.accentColor
                property real ringWidth: Tokens.borderThick
                property real ringOpacity: 0
                property real ringScale: 1
                property real haloProgress: 1
                property real trackOpacity: 0
                property string mode: "hidden"
                property var origin: ({})
                property real visualTime: 0
                property real visualScale: 1
                property real lastReal: Date.now()
                property real modeStarted: 0
                property real authStartedAt: 0
                property real spinnerOrigin: 0
                property real timeoutTail: 0
                property real idleDeadline: 0
                property real idleTail: 0
                property bool moving: false
                property int nextTick: 0
                property real nextTickAngle: 0
                scale: ringScale

                function clamp(value) { return Math.max(0, Math.min(1, value)); }
                function outCubic(t) { return 1 - Math.pow(1 - t, 3); }
                function inCubic(t) { return t * t * t; }
                function inOutCubic(t) {
                    return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
                }
                function mix(a, b, t) { return a + (b - a) * t; }
                function mixColor(a, b, t) {
                    return Qt.rgba(mix(a.r, b.r, t), mix(a.g, b.g, t),
                        mix(a.b, b.b, t), mix(a.a, b.a, t));
                }
                function nextClock(angle) { return Math.ceil(angle / 360) * 360; }
                function begin(nextMode) {
                    origin = { tail: tail, head: head, color: ringColor,
                        width: ringWidth, opacity: ringOpacity, scale: ringScale,
                        track: trackOpacity, halo: haloProgress };
                    modeStarted = visualTime;
                    mode = nextMode;
                }
                function blend(t, targetTail, targetHead, color, opacity, track) {
                    tail = mix(origin.tail, targetTail, t);
                    head = mix(origin.head, targetHead, t);
                    ringColor = mixColor(origin.color, color, t);
                    ringWidth = mix(origin.width, Tokens.borderThick, t);
                    ringOpacity = mix(origin.opacity, opacity, t);
                    ringScale = mix(origin.scale, 1, t);
                    trackOpacity = mix(origin.track, track, t);
                    haloProgress = mix(origin.halo, 1, t);
                }
                function enterAuth() {
                    if (ringOpacity === 0) {
                        tail = nextClock(tail);
                        head = tail + 8;
                        ringScale = 0.92;
                    }
                    spinnerOrigin = Math.max(tail, head - 18);
                    begin("auth");
                }
                function selectMode(realNow) {
                    if (mode === "failure")
                        return;
                    if (lock.lockState === "authenticating") {
                        if (mode !== "auth" && mode !== "timeout")
                            enterAuth();
                    } else if (lock.lockState === "unlocking") {
                        if (mode !== "success")
                            begin("success");
                    } else if (lock.lockState === "locked-password"
                        && idleDeadline > realNow && idleDeadline - realNow <= 3000) {
                        if (mode !== "idle") {
                            idleTail = nextClock(Math.max(tail, head));
                            if (ringOpacity === 0) {
                                tail = idleTail;
                                head = tail + 360 * clamp((idleDeadline - realNow) / 3000);
                            }
                            begin("idle");
                        }
                    } else if (mode !== "hidden" && mode !== "fade") {
                        begin("fade");
                    }
                }
                function render(realNow) {
                    const age = visualTime - modeStarted;
                    if (mode === "auth") {
                        const cycle = age / 1333;
                        const phase = cycle - Math.floor(cycle);
                        const base = spinnerOrigin + age * 360 / 1600 + Math.floor(cycle) * 242;
                        const spinnerTail = base + (phase < 0.5 ? 0 : 242 * inOutCubic((phase - 0.5) * 2));
                        const spinnerHead = base + 18 + (phase < 0.5 ? 242 * inOutCubic(phase * 2) : 242);
                        blend(outCubic(clamp(age / 220)), spinnerTail, spinnerHead, lock.accentColor, 1, 0.35);
                        if (realNow - authStartedAt >= 2000) {
                            // Clear both endpoints so retargeting a twelve-o'clock seam never rewinds.
                            timeoutTail = nextClock(Math.max(tail, head));
                            begin("timeout");
                        }
                    } else if (mode === "timeout") {
                        const progress = clamp((realNow - authStartedAt - 2000) / Math.max(1, lock.authTimeoutMs - 2000));
                        blend(inOutCubic(clamp(age / 450)), timeoutTail,
                            timeoutTail + progress * 360, lock.mutedTextColor, 1, 1);
                    } else if (mode === "success") {
                        const fill = outCubic(clamp(age / 300));
                        blend(fill, origin.tail, origin.tail + 360, lock.accentColor, 1, 0);
                        if (age >= 300) {
                            const pulse = age - 300;
                            ringWidth = Tokens.borderThick + 1.5 * (pulse < 150
                                ? outCubic(clamp(pulse / 150)) : 1 - inOutCubic(clamp((pulse - 150) / 150)));
                            haloProgress = outCubic(clamp(pulse / 420));
                        }
                    } else if (mode === "failure") {
                        const close = outCubic(clamp(age / 160));
                        blend(close, origin.tail, origin.tail + 360, lock.warningColor, 1, origin.track);
                        if (age >= 380) {
                            const drain = inCubic(clamp((age - 380) / 380));
                            tail = mix(origin.tail, origin.tail + 360, drain);
                            ringOpacity = 1 - drain;
                            trackOpacity = origin.track * (1 - drain);
                        }
                        if (age >= 760) {
                            mode = "hidden";
                            selectMode(realNow);
                        }
                    } else if (mode === "idle") {
                        const remaining = Math.max(0, idleDeadline - realNow);
                        blend(outCubic(clamp(age / 180)), idleTail,
                            idleTail + 360 * clamp(remaining / 3000), lock.mutedTextColor, 1, 0);
                        ringOpacity *= clamp(remaining / 300);
                        if (remaining === 0)
                            mode = "hidden";
                    } else if (mode === "fade") {
                        const fade = outCubic(clamp(age / 140));
                        ringOpacity = origin.opacity * (1 - fade);
                        trackOpacity = origin.track * (1 - fade);
                        if (age >= 140) {
                            haloProgress = 1;
                            mode = "hidden";
                        }
                    }
                }
                function sample(realNow) {
                    if (moving)
                        visualTime += Math.max(0, realNow - lastReal) / Math.max(0.01, visualScale);
                    lastReal = realNow;
                    render(realNow);
                    for (let i = 0; i < tickPool.count; ++i) {
                        const segment = tickPool.itemAt(i);
                        if (segment)
                            segment.updateTick(visualTime);
                    }
                }
                function wake() {
                    let liveTick = false;
                    for (let i = 0; i < tickPool.count; ++i) {
                        const segment = tickPool.itemAt(i);
                        liveTick = liveTick || (segment !== null && segment.live);
                    }
                    moving = mode === "auth" || mode === "timeout" || mode === "failure"
                        || mode === "fade" || mode === "idle"
                        || (mode === "success" && visualTime - modeStarted < 720) || liveTick;
                }
                function armIdle(realNow) {
                    idleWake.stop();
                    idleDeadline = lock.idleRestartedAt + lock.idleTimeoutMs;
                    if (lock.lockState === "locked-password" && idleDeadline - realNow > 3000) {
                        idleWake.interval = Math.max(1, Math.ceil(idleDeadline - realNow - 3000));
                        idleWake.start();
                    }
                }
                function syncLockState() {
                    const realNow = Date.now();
                    sample(realNow);
                    if (lock.lockState === "authenticating")
                        authStartedAt = realNow;
                    armIdle(realNow);
                    selectMode(realNow);
                    wake();
                }
                function idleChanged() {
                    const realNow = Date.now();
                    sample(realNow);
                    armIdle(realNow);
                    selectMode(realNow);
                    wake();
                }
                function tick() {
                    const realNow = Date.now();
                    sample(realNow);
                    selectMode(realNow);
                    const segment = tickPool.itemAt(nextTick);
                    if (segment) {
                        segment.flash(nextTickAngle, visualTime);
                        nextTick = (nextTick + 1) % tickPool.count;
                        nextTickAngle = (nextTickAngle + 37) % 360;
                    }
                    wake();
                }

                Component.onCompleted: {
                    visualScale = lock.motionScale;
                    syncLockState();
                }
                FrameAnimation {
                    running: authRing.moving
                    onTriggered: {
                        const realNow = Date.now();
                        authRing.sample(realNow);
                        authRing.selectMode(realNow);
                        authRing.wake();
                    }
                }
                // Wake only for the final idle window; no frames run during a quiet password form.
                Timer {
                    id: idleWake
                    repeat: false
                    onTriggered: authRing.idleChanged()
                }
                Connections {
                    target: lock
                    function onLockStateChanged() { authRing.syncLockState(); }
                    function onIdleRestartedAtChanged() { authRing.idleChanged(); }
                    function onIdleTimeoutMsChanged() { authRing.idleChanged(); }
                    function onMotionScaleChanged() {
                        authRing.sample(Date.now());
                        authRing.visualScale = lock.motionScale;
                        authRing.wake();
                    }
                    function onAuthFailed() {
                        authRing.sample(Date.now());
                        authRing.begin("failure");
                        authRing.wake();
                    }
                }

                Shape {
                    anchors.fill: parent
                    opacity: authRing.ringOpacity * authRing.trackOpacity
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: Tokens.borderThick
                        strokeColor: lock.softBorderColor
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: authRing.width / 2
                            centerY: authRing.height / 2
                            radiusX: authRing.arcRadius
                            radiusY: authRing.arcRadius
                            startAngle: -90
                            sweepAngle: 360
                        }
                    }
                }
                Shape {
                    anchors.fill: parent
                    visible: authRing.head - authRing.tail >= 0.5
                    opacity: authRing.ringOpacity * authRing.clamp((authRing.head - authRing.tail) / 6)
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: authRing.ringWidth
                        strokeColor: authRing.ringColor
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: authRing.width / 2
                            centerY: authRing.height / 2
                            radiusX: authRing.arcRadius
                            radiusY: authRing.arcRadius
                            startAngle: authRing.tail - 90
                            sweepAngle: authRing.head - authRing.tail
                        }
                    }
                }
                Shape {
                    anchors.centerIn: parent
                    width: parent.width + 2 * Tokens.space2
                    height: width
                    opacity: authRing.ringOpacity * 0.45 * (1 - authRing.haloProgress)
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: Tokens.borderThick
                        strokeColor: lock.accentColor
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: authRing.width / 2 + Tokens.space2
                            centerY: authRing.height / 2 + Tokens.space2
                            radiusX: authRing.arcRadius + 6 * authRing.haloProgress
                            radiusY: authRing.arcRadius + 6 * authRing.haloProgress
                            startAngle: -90
                            sweepAngle: 360
                        }
                    }
                }
                Repeater {
                    id: tickPool
                    model: 4
                    delegate: Shape {
                        id: tickSegment
                        anchors.fill: parent
                        property real position: 0
                        property real born: 0
                        property real tickTail: 0
                        property real tickSweep: 0
                        property real strength: 0
                        property bool live: false
                        visible: tickSweep >= 0.5
                        opacity: authRing.mode === "hidden" && lock.lockState === "locked-password"
                            ? strength * authRing.clamp(tickSweep / 6) : 0
                        preferredRendererType: Shape.CurveRenderer

                        function flash(angle, time) {
                            position = angle;
                            born = time;
                            live = true;
                            updateTick(time);
                        }
                        function updateTick(time) {
                            if (!live)
                                return;
                            const age = time - born;
                            const grow = authRing.outCubic(authRing.clamp(age / 110));
                            tickTail = position + 5 * grow;
                            tickSweep = 16 * grow;
                            strength = 0.9 * (age < 110 ? grow
                                : 1 - authRing.outCubic(authRing.clamp((age - 110) / 280)));
                            if (age >= 390)
                                live = false;
                        }
                        ShapePath {
                            strokeWidth: Tokens.borderThick
                            strokeColor: lock.accentColor
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            PathAngleArc {
                                centerX: authRing.width / 2
                                centerY: authRing.height / 2
                                radiusX: authRing.arcRadius
                                radiusY: authRing.arcRadius
                                startAngle: tickSegment.tickTail - 90
                                sweepAngle: tickSegment.tickSweep
                            }
                        }
                    }
                }
            }
        }

        Column {
            id: welcomeColumn
            parent: cardContent
            anchors.top: parent.top
            anchors.topMargin: Tokens.padPanel - Tokens.borderThick
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - (Tokens.padPanel - Tokens.borderThick) * 2
            spacing: Tokens.space3

            Item { width: parent.width; height: Tokens.tileMedium }

            MovingRow {
                width: parent.width
                implicitHeight: welcomeTitle.implicitHeight
                active: !surfaceContent.passwordLayout
                entryDelay: card.layoutDuration
                direction: -1
                rowIndex: 0
                Text {
                    id: welcomeTitle
                    width: parent.width
                    text: surfaceContent.greetingText
                    color: lock.textColor
                    font.family: lock.titleFamily
                    font.pixelSize: Tokens.textTitle
                    font.weight: Tokens.weightTitle
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            MovingRow {
                width: parent.width
                implicitHeight: welcomeDescription.implicitHeight
                active: !surfaceContent.passwordLayout
                entryDelay: card.layoutDuration
                direction: -1
                rowIndex: 1
                Text {
                    id: welcomeDescription
                    width: parent.width
                    text: "Type to unlock"
                    color: lock.mutedTextColor
                    font.family: lock.textFamily
                    font.pixelSize: Tokens.textSmall
                    horizontalAlignment: Text.AlignHCenter
                    maximumLineCount: 1
                }
            }

            MovingRow {
                width: parent.width
                implicitHeight: Tokens.controlLarge
                active: !surfaceContent.passwordLayout
                entryDelay: card.layoutDuration
                direction: -1
                rowIndex: 2
                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusRow
                    color: Qt.rgba(lock.accentTintColor.r, lock.accentTintColor.g,
                        lock.accentTintColor.b, unlockMouse.containsMouse ? 0.28 : 0.18)
                    border.color: lock.accentColor
                    border.width: Tokens.borderThin
                    Behavior on color { ColorAnimation { duration: Tokens.durFast * lock.motionScale } }
                    Row {
                        anchors.centerIn: parent
                        spacing: Tokens.space1
                        SvgIcon { iconName: "lock"; iconSize: Tokens.iconSmall; iconColor: lock.accentColor }
                        Text {
                            text: "Unlock"
                            color: lock.accentColor
                            font.family: lock.textFamily
                            font.pixelSize: Tokens.textBody
                            font.weight: Tokens.weightEmphasis
                        }
                    }
                    MouseArea {
                        id: unlockMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: surfaceContent.enterAction()
                    }
                }
            }
        }

        Column {
            id: passwordColumn
            parent: cardContent
            anchors.top: parent.top
            anchors.topMargin: Tokens.padPanel - Tokens.borderThick
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - (Tokens.padPanel - Tokens.borderThick) * 2
            spacing: Tokens.space2

            MovingRow {
                id: passwordHeader
                width: parent.width
                implicitHeight: Math.max(Tokens.tileMedium, passwordIdentity.implicitHeight)
                active: surfaceContent.passwordLayout
                rowIndex: 0
                Column {
                    id: passwordIdentity
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.tileMedium + Tokens.space3
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space1
                    Text {
                        width: parent.width
                        text: surfaceContent.welcomeGreeting
                        color: lock.mutedTextColor
                        font.family: lock.textFamily
                        font.pixelSize: Tokens.textCaption
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                    Text {
                        width: parent.width
                        text: lock.username
                        color: lock.textColor
                        font.family: lock.titleFamily
                        font.pixelSize: Tokens.textBodyLarge
                        font.weight: Tokens.weightTitle
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }

            MovingRow {
                width: parent.width
                implicitHeight: Tokens.iconMedium
                active: surfaceContent.passwordLayout
                rowIndex: 1

                Item {
                    id: statusText
                    anchors.left: parent.left
                    anchors.right: attemptDots.left
                    anchors.rightMargin: attemptDots.width > 0 ? Tokens.space2 : 0
                    height: parent.height
                    property var desiredStatus: surfaceContent.status
                    property var displayedStatus: ({ kind: "prompt", text: "" })
                    property var previousStatusData: ({ kind: "prompt", text: "" })
                    property bool ready: false
                    Component.onCompleted: {
                        displayedStatus = desiredStatus;
                        ready = true;
                    }
                    onDesiredStatusChanged: {
                        if (!ready)
                            return;
                        const changed = displayedStatus.kind !== desiredStatus.kind
                            || (desiredStatus.kind === "error" && displayedStatus.text !== desiredStatus.text);
                        // Countdown ticks replace the text without restarting an active fade.
                        if (!changed) {
                            displayedStatus = desiredStatus;
                            return;
                        }
                        previousStatusData = displayedStatus;
                        displayedStatus = desiredStatus;
                        previousStatus.opacity = 1;
                        currentStatus.opacity = 0;
                        statusCrossfade.restart();
                    }
                    Text {
                        id: previousStatus
                        anchors.fill: parent
                        text: statusText.previousStatusData.text
                        color: statusText.previousStatusData.kind !== "prompt" ? lock.warningColor : lock.mutedTextColor
                        font.family: lock.textFamily
                        font.features: { "tnum": 1 }
                        font.pixelSize: Tokens.textCaption
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        opacity: 0
                    }
                    Text {
                        id: currentStatus
                        anchors.fill: parent
                        text: statusText.displayedStatus.text
                        color: statusText.displayedStatus.kind !== "prompt" ? lock.warningColor : lock.mutedTextColor
                        font.family: lock.textFamily
                        font.features: { "tnum": 1 }
                        font.pixelSize: Tokens.textCaption
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                    ParallelAnimation {
                        id: statusCrossfade
                        NumberAnimation { target: previousStatus; property: "opacity"; to: 0; duration: Tokens.durFast * lock.motionScale }
                        NumberAnimation { target: currentStatus; property: "opacity"; to: 1; duration: Tokens.durFast * lock.motionScale }
                    }
                }
                Row {
                    id: attemptDots
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space1
                    Repeater {
                        model: lock.recentFailures > 0 && !lock.lockoutPermanent ? Math.max(0, lock.failDeny) : 0
                        delegate: Rectangle {
                            required property int index
                            width: Tokens.space1
                            height: width
                            radius: width / 2
                            color: index < lock.recentFailures ? lock.warningColor : lock.softBorderColor
                        }
                    }
                }
            }

            MovingRow {
                width: parent.width
                implicitHeight: Tokens.controlMedium
                active: surfaceContent.passwordLayout
                rowIndex: 2
                Rectangle {
                    id: passwordBox
                    anchors.fill: parent
                    radius: Tokens.radiusTile
                    color: lock.softBorderColor
                    border.color: lock.softBorderColor
                    border.width: Tokens.borderThin
                    opacity: surfaceContent.finiteLockout ? Tokens.disabledControlOpacity : 1
                    Behavior on opacity { NumberAnimation { duration: Tokens.durFast * lock.motionScale } }
                    TextInput {
                        id: passwordField
                        anchors.fill: parent
                        anchors.leftMargin: Tokens.padRow
                        anchors.rightMargin: Tokens.padRow
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        color: "transparent"
                        selectionColor: "transparent"
                        selectedTextColor: "transparent"
                        cursorVisible: false
                        cursorDelegate: Item { visible: false }
                        font.family: lock.textFamily
                        font.pixelSize: Tokens.textBody
                        clip: true
                        selectByMouse: true
                        enabled: surfaceContent.isPrimarySurface && lock.lockState === "locked-password"
                            && !surfaceContent.finiteLockout
                        focus: enabled
                        property int previousLength: 0
                        property string previousLockState: ""
                        property bool silentClear: false
                        property bool stateEntryClear: false
                        Component.onCompleted: previousLockState = lock.lockState
                        onTextChanged: {
                            lock.idleTimerRestart();
                            if (text.length > previousLength && lock.lockState === "locked-password")
                                authRing.tick();
                            passwordDots.changeLength(previousLength, text.length, silentClear, stateEntryClear);
                            previousLength = text.length;
                        }
                        Keys.onPressed: function(event) {
                            lock.idleTimerRestart();
                            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                enterShortcut.press(0, 1);
                                lock.submitPassword(text);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Escape) {
                                escapeShortcut.press(0, 1);
                                lock.cancelPasswordForm();
                                event.accepted = true;
                            } else {
                                event.accepted = false;
                            }
                        }
                        onActiveFocusChanged: lock.englishInputFocusChanged(activeFocus)
                        Connections {
                            target: lock
                            function onLockStateChanged() {
                                const silent = passwordField.previousLockState === "locked-welcome"
                                    || passwordField.previousLockState === "locked-password-faded"
                                    || passwordField.previousLockState === "idle";
                                passwordField.previousLockState = lock.lockState;
                                if (lock.lockState === "locked-password") {
                                    passwordField.silentClear = silent;
                                    passwordField.stateEntryClear = true;
                                    if (silent)
                                        passwordDots.reset();
                                    passwordField.text = "";
                                    passwordField.stateEntryClear = false;
                                    passwordField.silentClear = false;
                                }
                            }
                        }
                        Text {
                            anchors.fill: parent
                            text: "Password"
                            color: lock.mutedTextColor
                            font.family: lock.textFamily
                            font.pixelSize: Tokens.textBody
                            verticalAlignment: Text.AlignVCenter
                            opacity: parent.text.length === 0 && !passwordDots.hasInk ? 0.58 : 0
                            visible: opacity > 0
                        }
                    }

                    Item {
                        id: passwordDots
                        anchors.fill: parent
                        clip: true
                        readonly property real dotDiameter: Tokens.space2
                        readonly property real dotPitch: dotDiameter + Tokens.space1
                        readonly property int capacity: Math.max(0,
                            Math.floor((width - 2 * Tokens.padRow - Tokens.borderThick) / dotPitch))
                        readonly property int dotCount: Math.min(passwordField.text.length, capacity)
                        readonly property bool hasInk: {
                            for (let i = 0; i < dotPool.count; ++i) {
                                const dot = dotPool.itemAt(i);
                                if (dot && dot.opacity > 0)
                                    return true;
                            }
                            return false;
                        }

                        function reset() {
                            for (let i = 0; i < dotPool.count; ++i) {
                                const dot = dotPool.itemAt(i);
                                if (dot)
                                    dot.reset();
                            }
                        }
                        function changeLength(oldLength, newLength, silent, stateClear) {
                            if (silent) {
                                reset();
                                return;
                            }
                            const oldCount = Math.min(oldLength, capacity);
                            const newCount = Math.min(newLength, capacity);
                            const wipe = oldLength - newLength > 1 || stateClear;
                            for (let i = 0; i < dotPool.count; ++i) {
                                const dot = dotPool.itemAt(i);
                                if (!dot)
                                    continue;
                                if (i < newCount) {
                                    if (i >= oldCount || dot.removing)
                                        dot.pop();
                                } else if (i < oldCount) {
                                    dot.remove(wipe ? (oldCount - 1 - i) * Tokens.durFast / 5 : 0, wipe);
                                }
                            }
                        }

                        Repeater {
                            id: dotPool
                            model: passwordDots.capacity
                            delegate: Rectangle {
                                id: passwordDot
                                required property int index
                                property real removalDelay: 0
                                property real removalDuration: Tokens.durFast
                                property bool removing: false
                                x: Tokens.padRow + index * passwordDots.dotPitch
                                anchors.verticalCenter: parent.verticalCenter
                                width: passwordDots.dotDiameter
                                height: width
                                radius: width / 2
                                color: lock.textColor
                                scale: 0
                                opacity: 0
                                Component.onCompleted: {
                                    if (index < passwordDots.dotCount) {
                                        scale = 1;
                                        opacity = 1;
                                    }
                                }

                                function reset() {
                                    dotPop.stop();
                                    dotRemoval.stop();
                                    removing = false;
                                    scale = 0;
                                    opacity = 0;
                                }
                                function pop() {
                                    reset();
                                    opacity = 1;
                                    dotPop.start();
                                }
                                function remove(delay, wipe) {
                                    dotPop.stop();
                                    dotRemoval.stop();
                                    removing = true;
                                    removalDelay = delay * lock.motionScale;
                                    removalDuration = Tokens.durFast * (wipe ? 1 : 0.9) * lock.motionScale;
                                    dotRemoval.start();
                                }
                                SequentialAnimation {
                                    id: dotPop
                                    NumberAnimation {
                                        target: passwordDot
                                        property: "scale"
                                        from: 0
                                        to: 1.15
                                        duration: Tokens.durFast * lock.motionScale
                                        easing.type: Tokens.easeStandard
                                    }
                                    NumberAnimation {
                                        target: passwordDot
                                        property: "scale"
                                        to: 1
                                        duration: Tokens.durFast * 0.8 * lock.motionScale
                                        easing.type: Tokens.easeInOut
                                    }
                                }
                                SequentialAnimation {
                                    id: dotRemoval
                                    PauseAnimation { duration: passwordDot.removalDelay }
                                    ParallelAnimation {
                                        NumberAnimation {
                                            target: passwordDot
                                            property: "scale"
                                            to: 0
                                            duration: passwordDot.removalDuration
                                            easing.type: Tokens.easeStandard
                                        }
                                        NumberAnimation {
                                            target: passwordDot
                                            property: "opacity"
                                            to: 0
                                            duration: passwordDot.removalDuration
                                            easing.type: Tokens.easeStandard
                                        }
                                    }
                                    onFinished: passwordDot.removing = false
                                }
                            }
                        }
                    }

                    Rectangle {
                        id: passwordCaret
                        readonly property bool awake: passwordField.activeFocus && passwordField.enabled
                        readonly property int dotCount: passwordDots.dotCount
                        property real breathOpacity: 1
                        x: Tokens.padRow + dotCount * passwordDots.dotPitch
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.borderThick
                        height: passwordBox.height - 2 * Tokens.space2
                        color: lock.accentColor
                        visible: awake
                        opacity: breathOpacity
                        onAwakeChanged: restartBreathing()
                        onDotCountChanged: restartBreathing()

                        function restartBreathing() {
                            caretBreathing.stop();
                            breathOpacity = 1;
                            if (awake)
                                caretBreathing.start();
                        }
                        Behavior on x {
                            NumberAnimation { duration: Tokens.durFast * lock.motionScale; easing.type: Tokens.easeStandard }
                        }
                        SequentialAnimation {
                            id: caretBreathing
                            loops: Animation.Infinite
                            NumberAnimation {
                                target: passwordCaret
                                property: "breathOpacity"
                                to: 0.35
                                duration: 800 * lock.motionScale
                                easing.type: Easing.InOutSine
                            }
                            NumberAnimation {
                                target: passwordCaret
                                property: "breathOpacity"
                                to: 1
                                duration: 800 * lock.motionScale
                                easing.type: Easing.InOutSine
                            }
                        }
                    }

                    Shape {
                        id: passwordFocusBorder
                        anchors.fill: parent
                        anchors.margins: Tokens.borderThin / 2
                        readonly property bool focused: passwordField.activeFocus && passwordField.enabled
                        readonly property real cornerRadius: Math.max(0,
                            Math.min(Tokens.radiusTile - Tokens.borderThin / 2, width / 2, height / 2))
                        property real drawProgress: 0
                        property bool ready: false
                        opacity: 0
                        visible: opacity > 0 && !surfaceContent.finiteLockout
                        onFocusedChanged: {
                            if (ready)
                                updateFocus();
                        }
                        Component.onCompleted: {
                            ready = true;
                            updateFocus();
                        }
                        function updateFocus() {
                            borderDraw.stop();
                            borderFade.stop();
                            if (focused) {
                                opacity = 1;
                                drawProgress = 0;
                                borderDraw.start();
                            } else {
                                borderFade.start();
                            }
                        }
                        NumberAnimation {
                            id: borderDraw
                            target: passwordFocusBorder
                            property: "drawProgress"
                            from: 0
                            to: 1
                            duration: (Tokens.durModalEnter + Tokens.durMedium) * lock.motionScale
                            easing.type: Tokens.easeInOut
                        }
                        NumberAnimation {
                            id: borderFade
                            target: passwordFocusBorder
                            property: "opacity"
                            to: 0
                            duration: Tokens.durFast * lock.motionScale
                        }
                        ShapePath {
                            strokeWidth: Tokens.borderThin
                            strokeColor: lock.accentColor
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin
                            trim.end: passwordFocusBorder.drawProgress
                            startX: passwordFocusBorder.cornerRadius
                            startY: 0
                            PathLine { x: passwordFocusBorder.width - passwordFocusBorder.cornerRadius; y: 0 }
                            PathArc {
                                x: passwordFocusBorder.width; y: passwordFocusBorder.cornerRadius
                                radiusX: passwordFocusBorder.cornerRadius; radiusY: radiusX
                                direction: PathArc.Clockwise
                            }
                            PathLine { x: passwordFocusBorder.width; y: passwordFocusBorder.height - passwordFocusBorder.cornerRadius }
                            PathArc {
                                x: passwordFocusBorder.width - passwordFocusBorder.cornerRadius; y: passwordFocusBorder.height
                                radiusX: passwordFocusBorder.cornerRadius; radiusY: radiusX
                                direction: PathArc.Clockwise
                            }
                            PathLine { x: passwordFocusBorder.cornerRadius; y: passwordFocusBorder.height }
                            PathArc {
                                x: 0; y: passwordFocusBorder.height - passwordFocusBorder.cornerRadius
                                radiusX: passwordFocusBorder.cornerRadius; radiusY: radiusX
                                direction: PathArc.Clockwise
                            }
                            PathLine { x: 0; y: passwordFocusBorder.cornerRadius }
                            PathArc {
                                x: passwordFocusBorder.cornerRadius; y: 0
                                radiusX: passwordFocusBorder.cornerRadius; radiusY: radiusX
                                direction: PathArc.Clockwise
                            }
                        }
                    }
                }
            }
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import Qt5Compat.GraphicalEffects

// Native session lock screen (ext-session-lock-v1 via WlSessionLock + PAM via
// PamContext, config "hyprlock" — reuses the already-vetted PAM stack rather
// than defining a new service file). See
// /home/hyprhyunwoo/.claude/plans/8-12-memoized-lightning.md for the full
// design/verification notes.
//
// Root is a Scope, NOT WlSessionLock — confirmed by runtime testing (see
// "pam is not defined" / "idleTimer is not defined" ReferenceErrors that
// occurred even from functions lexically defined right next to those ids).
// WlSessionLockSurface's content is instantiated in an isolated per-screen
// scope that can only see ids OUTSIDE of WlSessionLock's own child list —
// anything declared as a direct child of WlSessionLock (PamContext, Timers,
// etc.) becomes unreachable from inside the surface, no matter how it's
// referenced. This matches the official quickshell-examples/lockscreen
// pattern: WlSessionLock and its LockContext (PAM/state) are siblings under
// a common root, never one nested inside the other.
Scope {
    id: lockScreen

    // Same convention as Settings/CenterBar: shell.qml forwards this to
    // root.setQuickshellInputFocused() so the password field always types in
    // English regardless of the active input method.
    signal englishInputFocusChanged(bool focused)

    // ---- reusable UI atoms ----
    // Circular initial-letter avatar, shared between welcomeColumn and
    // passwordColumn so the exact same visual (size, position, styling)
    // anchors both states — only the content below it should appear to
    // change on the welcome -> password transition, not the avatar itself.
    // Inline components can't see ids from the enclosing document, so every
    // themed value comes in as an explicit property instead of reaching for
    // lockScreen.* directly.
    component Avatar: Rectangle {
        id: avatarRoot

        property color accentColor
        property color accentTintColor
        property string username: ""
        property string fontFamily

        width: Tokens.tileMedium
        height: Tokens.tileMedium
        radius: width / 2
        color: Qt.rgba(accentTintColor.r, accentTintColor.g, accentTintColor.b, 0.18)
        border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.4)
        border.width: Tokens.borderThin

        Text {
            anchors.centerIn: parent
            text: avatarRoot.username.length > 0 ? avatarRoot.username[0].toUpperCase() : "?"
            color: avatarRoot.accentColor
            font.family: avatarRoot.fontFamily
            font.pixelSize: Tokens.textTitle
            font.weight: Tokens.weightTitle
        }
    }

    // ---- theme (bound from shell.qml, same convention as PowerConfirmation/PowerLaunchpad) ----
    property color backgroundColor: "#92333F36"
    property color borderColor: "#42FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color accentColor: "#8FEA63"
    property color accentTintColor: "#8FEA63"
    property color warningColor: "#F26D6D"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property string lastWallpaperPath: ""

    // ---- battery (sourced from shell.qml's UPower-backed root.systemBattery*, same convention as CenterBar) ----
    property real batteryPercentage: -1
    property bool batteryPresent: false
    property bool batteryCharging: false
    property string batteryTimeText: ""

    // ---- state machine: idle -> locked-welcome -> locked-password (<-> locked-password-faded) -> authenticating -> unlocking -> idle ----
    property string lockState: "idle"
    property string username: ""
    property string errorMessage: ""
    property bool curtainRevealed: false
    // Captured at submit time and consumed reactively from PamContext's
    // onPamMessage — matches the official quickshell-examples/lockscreen
    // pattern (LockContext.qml), where respond() is only ever called from
    // inside onPamMessage once responseRequired is actually true, instead of
    // racing a synchronous check against a pre-started PAM session.
    property string pendingResponse: ""
    // Snapshot of the desktop as it looked right before locking — the
    // "user's working screen" layer that gets pushed down and off the
    // bottom as the blurred lock background slides down from the top.
    // Cleared while a fresh capture is pending so a stale frame never shows.
    property string desktopSnapshotPath: ""
    // Guards sessionLock.locked = true from firing twice in one lock cycle —
    // it can be reached from either snapshotProcess.onExited or
    // lockEngageSafetyTimer, whichever gets there first. Reset at the top of
    // every engage().
    property bool lockEngagedThisCycle: false
    // Mirrors lockEngagedThisCycle for the other end of the cycle — guards
    // finishUnlock() from running twice (retractAnim.onFinished and the
    // unlockTimer backstop can both reach it).
    property bool lockReleasedThisCycle: false

    function engage() {
        console.log("[LockScreen] engage() lockState=" + lockState);
        if (lockState !== "idle")
            return;

        errorMessage = "";
        curtainRevealed = false;
        lockEngagedThisCycle = false;
        lockReleasedThisCycle = false;
        // A previous lock cycle may have ended (unlockTimer) without ever
        // clearing its file if the app quit mid-lock, or a stale path could
        // still be sitting here from a race — belt-and-suspenders cleanup
        // before we overwrite the property with a fresh one below.
        cleanupSnapshot(desktopSnapshotPath);
        desktopSnapshotPath = "";
        // Captured before `locked` flips, while the real desktop is still
        // the thing being composited. A fresh timestamped path every time —
        // reusing one path would keep the same Image `source` string across
        // lock attempts, and QML doesn't reload an unchanged source even
        // though the file on disk changed underneath it. Written under
        // XDG_RUNTIME_DIR (mode 0700, per-user) instead of world-readable
        // /tmp — this is a screenshot of the live desktop, potentially
        // sensitive.
        //
        // `-t ppm`: sessionLock.locked doesn't flip until this process exits
        // (see engageLock() below), so grim's own runtime sits directly in
        // front of the actual session lock. Measured on this machine
        // (1920x1080): default PNG ~130ms, almost all of it libpng's zlib
        // deflate; `-t ppm` (uncompressed) ~20-35ms. The 6MB-vs-580KB size
        // difference is irrelevant here — runtimeDir is tmpfs, and the file
        // is deleted right after unlock. Qt decodes ppm via a built-in
        // QImageIOHandler, no imageformats plugin required.
        const runtimeDir = Quickshell.env("XDG_RUNTIME_DIR") || "/tmp";
        snapshotProcess.targetPath = runtimeDir + "/quickshell-lockscreen-" + Date.now() + ".ppm";
        snapshotProcess.exec(["/usr/bin/grim", "-t", "ppm", snapshotProcess.targetPath]);
        // `locked = true` is deliberately NOT set here — see engageLock().
        // Setting it immediately composited the (black) surface before grim
        // had produced a snapshot, and desktopSnapshot's async decode meant
        // the image took a few more frames on top of that: a visible black
        // flash between click and content. Deferring to onExited (with this
        // timer as a backstop) means the surface isn't shown at all until
        // there's something other than black to show on its first frame.
        lockEngageSafetyTimer.restart();
        lockState = "locked-welcome";
    }

    // Single idempotent path to actually engaging the Wayland session lock,
    // called from snapshotProcess.onExited (the common case) or
    // lockEngageSafetyTimer (grim hung or is missing — locking must never
    // silently fail to happen just because the snapshot did).
    function engageLock() {
        if (lockEngagedThisCycle)
            return;

        lockEngagedThisCycle = true;
        lockEngageSafetyTimer.stop();
        sessionLock.locked = true;
    }

    // Single idempotent path to actually releasing the Wayland session lock,
    // mirroring engageLock(). Called from retractAnim.onFinished (the common
    // case — the curtain has visibly finished sliding back up) or
    // unlockTimer (backstop: the animation never finished for some reason —
    // surface torn down early, animation object gone, etc.). Whichever gets
    // there first wins.
    function finishUnlock() {
        if (lockReleasedThisCycle)
            return;

        lockReleasedThisCycle = true;
        unlockTimer.stop();
        console.log("[LockScreen] finishUnlock()");
        // Release the lock and settle the state machine FIRST — only then
        // touch the snapshot. Clearing desktopSnapshotPath flips
        // desktopSnapshot's source to "", which would blank the image while
        // it's still the thing on screen if done before the surface is torn
        // down.
        sessionLock.locked = false;
        lockState = "idle";
        cleanupSnapshot(desktopSnapshotPath);
        desktopSnapshotPath = "";
    }

    // Best-effort deletion of a grim snapshot once nothing needs it anymore
    // (superseded by a new capture, or the lock has ended). Fire-and-forget:
    // a failed rm just leaves one stray file under XDG_RUNTIME_DIR, which is
    // still per-user/mode-0700 and gets cleared on logout/reboot anyway.
    function cleanupSnapshot(path) {
        if (path.length === 0)
            return;
        cleanupProcess.exec(["rm", "-f", path]);
    }

    function requestUnlockForm() {
        console.log("[LockScreen] requestUnlockForm() lockState=" + lockState);
        if (lockState !== "locked-welcome" && lockState !== "locked-password-faded")
            return;

        errorMessage = "";
        lockState = "locked-password";
    }

    function cancelPasswordForm() {
        console.log("[LockScreen] cancelPasswordForm() lockState=" + lockState);
        pamTimeoutTimer.stop();
        pam.abort();
        errorMessage = "";
        lockState = "locked-welcome";
    }

    function submitPassword(text) {
        console.log("[LockScreen] submitPassword() lockState=" + lockState + " textLen=" + text.length);
        if (lockState !== "locked-password")
            return;

        lockState = "authenticating";
        pendingResponse = text;
        pam.user = username;
        console.log("[LockScreen] calling pam.start() for user=" + username);
        const started = pam.start();
        console.log("[LockScreen] pam.start() returned " + started);
        pamTimeoutTimer.restart();
    }

    Process {
        id: whoamiProcess

        command: ["/usr/bin/whoami"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: lockScreen.username = text.trim()
        }
    }

    Process {
        id: snapshotProcess

        property string targetPath: ""

        onExited: function (exitCode) {
            console.log("[LockScreen] grim snapshot exited=" + exitCode);
            if (exitCode === 0)
                lockScreen.desktopSnapshotPath = targetPath;
            // Lock either way — a failed/missing grim must not block the
            // actual session lock, it just means desktopSnapshot stays
            // sourceless (tryReveal's empty-source check already treats
            // that as fine, no flash-avoidance benefit either way).
            lockScreen.engageLock();
        }
    }

    // Backstop for engage(): if grim hangs (or /usr/bin/grim is missing and
    // never emits exited at all), the lock must still engage. 1s is well
    // past a normal grim capture (~150ms observed) but short enough that a
    // genuine hang doesn't leave the desktop unlocked-but-clicked for long.
    Timer {
        id: lockEngageSafetyTimer

        interval: 1000
        onTriggered: lockScreen.engageLock()
    }

    // Reused for every deletion — cleanupSnapshot() calls are never
    // concurrent in practice (engage() and unlockTimer don't overlap), so
    // one Process instance is enough.
    Process {
        id: cleanupProcess
    }

    PamContext {
        id: pam

        config: "hyprlock"

        onPamMessage: {
            console.log("[LockScreen] onPamMessage message=\"" + message + "\" isError=" + messageIsError + " responseRequired=" + responseRequired + " responseVisible=" + responseVisible);
            if (responseRequired)
                respond(lockScreen.pendingResponse);
        }

        onCompleted: function (result) {
            console.log("[LockScreen] pam.onCompleted result=" + result);
            pamTimeoutTimer.stop();
            if (result === PamResult.Success) {
                lockScreen.lockState = "unlocking";
                unlockTimer.start();
            } else {
                lockScreen.errorMessage = result === PamResult.MaxTries ? "Too many attempts" : "Incorrect password";
                lockScreen.lockState = "locked-password";
            }
            lockScreen.pendingResponse = "";
        }

        onError: function (error) {
            console.log("[LockScreen] pam.onError error=" + error);
            pamTimeoutTimer.stop();
            lockScreen.errorMessage = "Authentication error, try again";
            lockScreen.lockState = "locked-password";
            lockScreen.pendingResponse = "";
        }
    }

    // Defensive timeout: if PAM never calls completed()/error() after
    // start(), the "authenticating" state would otherwise hang forever with
    // no way out except cancelling the whole lock. Abort and surface an
    // error instead.
    Timer {
        id: pamTimeoutTimer

        interval: 8000
        onTriggered: {
            console.log("[LockScreen] PAM timeout — no response after 8s, aborting");
            pam.abort();
            lockScreen.errorMessage = "Authentication timed out, try again";
            lockScreen.lockState = "locked-password";
            lockScreen.pendingResponse = "";
        }
    }

    // NOT the primary release path anymore — that's retractAnim.onFinished
    // (inside WlSessionLockSurface), which fires when the curtain-retract
    // animation has genuinely completed. Racing a wall-clock timer against
    // an animation's actual duration was the original bug here: any delay
    // between lockState flipping to "unlocking" and the render loop actually
    // picking up the first animated frame (PAM completion work, frame
    // scheduling, whatever) meant this timer could fire while the slide was
    // still mid-flight, and locked = false tore the surface down wherever
    // the curtain happened to be. Now this is purely a backstop for "the
    // animation never finished" (surface gone, animation object destroyed,
    // etc.) — 1600ms is comfortably past the 720ms slide.
    //
    // Setting `locked = false` (in finishUnlock()) is the whole unlock call
    // — no separate `.unlock()` — matching the official
    // quickshell-examples/lockscreen pattern. Calling `.unlock()` threw
    // "Property 'unlock' ... is not a function" at runtime despite being
    // listed in the qmltypes.
    Timer {
        id: unlockTimer

        interval: 1600
        onTriggered: {
            console.log("[LockScreen] unlockTimer backstop fired — retractAnim never finished in time");
            lockScreen.finishUnlock();
        }
    }

    Timer {
        id: idleTimer

        interval: 10000
        running: lockScreen.lockState === "locked-password"
        onTriggered: lockScreen.lockState = "locked-password-faded"
    }

    WlSessionLock {
        id: sessionLock

        locked: false

        WlSessionLockSurface {
            id: lockSurface

            color: "black"

            // Reading/subscribing to lockSurface.visible (directly, and via
            // Connections) reproducibly crashed quickshell itself (SIGSEGV,
            // confirmed via coredumpctl — the fault is inside quickshell's
            // own compiled code, not our QML). That crash was specific to
            // WlSessionLockSurface.visible; watching Image.status below is a
            // different, ordinary QML property and is fine.
            //
            // tryReveal() is the single idempotent gate: it's called from a
            // min-delay timer, a max-fallback timer, and both images'
            // onStatusChanged, and only ever fires the reveal once
            // (revealFired guard). minDelayTimer avoids a jarring instant-pop
            // reveal when both images happen to already be cached/ready;
            // maxFallbackTimer guarantees the lock UI never hangs even if
            // grim fails or the wallpaper file is missing/corrupt.
            property bool revealFired: false

            function tryReveal() {
                if (revealFired)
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

                const readyNow = minDelayTimer.elapsed && settled(wallpaperSource) && settled(desktopSnapshot);
                if (!readyNow && !maxFallbackTimer.elapsed)
                    return;

                revealFired = true;
                curtain.armed = true;
                curtain.y = 0;
                lockScreen.curtainRevealed = true;
            }

            Timer {
                id: minDelayTimer
                property bool elapsed: false
                interval: 120
                running: true
                onTriggered: {
                    elapsed = true;
                    lockSurface.tryReveal();
                }
            }

            Timer {
                id: maxFallbackTimer
                property bool elapsed: false
                interval: 600
                running: true
                onTriggered: {
                    elapsed = true;
                    lockSurface.tryReveal();
                }
            }

            // ---- curtain: blurred wallpaper sliding down once the lock is confirmed ----
            Item {
                id: curtain

                property bool armed: false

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

                Image {
                    id: wallpaperSource

                    anchors.fill: parent
                    source: lockScreen.lastWallpaperPath.length > 0 ? "file://" + lockScreen.lastWallpaperPath : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: false
                    // Wallpapers can be huge (e.g. 8000x4500) — decoding at
                    // full resolution just to blur it away was slow enough
                    // that the reveal animation finished before any image
                    // content ever appeared. Cap decode size to the surface.
                    sourceSize.width: curtain.width
                    sourceSize.height: curtain.height
                    onStatusChanged: lockSurface.tryReveal()
                }

                FastBlur {
                    anchors.fill: wallpaperSource
                    source: wallpaperSource
                    radius: 64
                }

                Rectangle {
                    anchors.fill: parent
                    color: "#40000000"
                }

                // Plain initial value — not tied to curtainRevealed. Flipped
                // to 0 imperatively by tryReveal() above, which is what
                // actually drives the animation now.
                y: -height

                Behavior on y {
                    enabled: curtain.armed
                    NumberAnimation {
                        duration: 720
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
                duration: 720
                easing.type: Tokens.easeInOut
                onFinished: {
                    console.log("[LockScreen] retractAnim finished, releasing lock");
                    lockScreen.finishUnlock();
                }
            }

            // Reverse of the entry slide, on successful auth. Connections on
            // lockScreen itself (not lockSurface.visible!) is safe —
            // lockScreen's id is reachable from inside the surface; it's
            // specifically WlSessionLockSurface.visible that segfaults.
            Connections {
                target: lockScreen
                function onLockStateChanged() {
                    if (lockScreen.lockState !== "unlocking")
                        return;

                    console.log("[LockScreen] starting curtain retract");
                    lockScreen.curtainRevealed = false;
                    // A Behavior and a direct Animation targeting the same
                    // property fight each other, so disarm the entry
                    // Behavior before driving y explicitly. If the entry
                    // slide is still mid-flight, retractAnim just starts
                    // from whatever y it's currently at — no special-casing
                    // needed.
                    curtain.armed = false;
                    retractAnim.start();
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
                source: lockScreen.desktopSnapshotPath.length > 0 ? "file://" + lockScreen.desktopSnapshotPath : ""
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
                onStatusChanged: lockSurface.tryReveal()
            }

            // background click/hover catcher for the idle-fade wake, sitting
            // BELOW the card in z-order (declared before it) so clicks on the
            // card still reach the card's own buttons first.
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                propagateComposedEvents: true
                onPositionChanged: {
                    lockScreen.idleTimerRestart();
                    // Waking from the faded state goes back to the welcome
                    // card, not straight into the password form — the user
                    // has to press Unlock again, same as a fresh engage().
                    if (lockScreen.lockState === "locked-password-faded")
                        lockScreen.cancelPasswordForm();
                }
                onPressed: function (mouse) {
                    lockScreen.idleTimerRestart();
                    if (lockScreen.lockState === "locked-password-faded")
                        lockScreen.cancelPasswordForm();

                    mouse.accepted = false;
                }
            }

            // ---- clock + date, top left ----
            Column {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.margins: Tokens.space6
                spacing: Tokens.space1
                opacity: lockScreen.curtainRevealed ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Tokens.durSlow
                        easing.type: Tokens.easeStandard
                    }
                }

                Clock {
                    format: "hh:mm"
                    textColor: lockScreen.textColor
                    textFamily: lockScreen.titleFamily
                    textSize: Tokens.textDisplay
                }

                DateText {
                    format: "dddd, MMMM d"
                    textColor: lockScreen.mutedTextColor
                    textFamily: lockScreen.textFamily
                    textSize: Tokens.textBodyLarge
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
                opacity: lockScreen.curtainRevealed ? 1 : 0
                percentage: lockScreen.batteryPercentage
                present: lockScreen.batteryPresent
                charging: lockScreen.batteryCharging
                textColor: lockScreen.textColor
                mutedTextColor: lockScreen.mutedTextColor
                warningColor: lockScreen.warningColor
                textFamily: lockScreen.textFamily

                Behavior on opacity {
                    NumberAnimation {
                        duration: Tokens.durSlow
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

                readonly property bool hasTrack: !!PlayerTargetService.player && !!PlayerTargetService.player.trackTitle

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.space6
                width: 380
                visible: hasTrack
                opacity: lockScreen.curtainRevealed ? 1 : 0
                player: PlayerTargetService.player
                active: lockScreen.curtainRevealed
                textColor: lockScreen.textColor
                mutedTextColor: lockScreen.mutedTextColor
                accentColor: lockScreen.accentColor
                accentTintColor: lockScreen.accentTintColor
                softBorderColor: lockScreen.softBorderColor
                cardColor: lockScreen.backgroundColor
                textFamily: lockScreen.textFamily

                Behavior on opacity {
                    NumberAnimation {
                        duration: Tokens.durSlow
                        easing.type: Tokens.easeStandard
                    }
                }
            }

            // ---- unlock card, right side ----
            Rectangle {
                id: card

                width: 320
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: Tokens.space6
                // Both columns compute implicitHeight even while invisible
                // (visible: false only hides painting, not layout), so this
                // stays constant across every lockState instead of resizing
                // the card as the user moves welcome -> password -> auth.
                height: Math.max(welcomeColumn.implicitHeight, passwordColumn.implicitHeight) + Tokens.padPanel * 2
                radius: Tokens.radiusCard
                color: lockScreen.backgroundColor
                border.color: lockScreen.borderColor
                border.width: Tokens.borderThick
                opacity: lockScreen.curtainRevealed && lockScreen.lockState !== "locked-password-faded" ? 1 : 0
                scale: lockScreen.curtainRevealed ? 1 : 0.96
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
                }

                SequentialAnimation {
                    id: cardShakeAnim
                    NumberAnimation { target: cardShakeOffset; property: "x"; to: -10; duration: 60; easing.type: Tokens.easeStandard }
                    NumberAnimation { target: cardShakeOffset; property: "x"; to: 10; duration: 60; easing.type: Tokens.easeStandard }
                    NumberAnimation { target: cardShakeOffset; property: "x"; to: -6; duration: 60; easing.type: Tokens.easeStandard }
                    NumberAnimation { target: cardShakeOffset; property: "x"; to: 6; duration: 60; easing.type: Tokens.easeStandard }
                    NumberAnimation { target: cardShakeOffset; property: "x"; to: 0; duration: 60; easing.type: Tokens.easeStandard }
                }

                Connections {
                    target: lockScreen
                    function onErrorMessageChanged() {
                        if (lockScreen.errorMessage.length > 0)
                            cardShakeAnim.restart();
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Tokens.durSlow
                        easing.type: Tokens.easeExit
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Tokens.durMedium
                        easing.type: Tokens.easeStandard
                    }
                }

                Behavior on height {
                    NumberAnimation {
                        duration: Tokens.durMedium
                        easing.type: Tokens.easeStandard
                    }
                }

                Column {
                    id: welcomeColumn

                    // Both columns hang from the card's top edge rather than
                    // centering: the card is sized to the taller one, so
                    // centering would drop the shorter column's avatar lower
                    // and make it jump on the welcome -> password transition.
                    anchors.top: parent.top
                    anchors.topMargin: Tokens.padPanel
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - Tokens.padPanel * 2
                    spacing: Tokens.space3
                    visible: lockScreen.lockState === "locked-welcome"

                    Avatar {
                        anchors.horizontalCenter: parent.horizontalCenter
                        accentColor: lockScreen.accentColor
                        accentTintColor: lockScreen.accentTintColor
                        username: lockScreen.username
                        fontFamily: lockScreen.titleFamily
                    }

                    Text {
                        width: parent.width
                        text: "Welcome back" + (lockScreen.username.length > 0 ? ", " + lockScreen.username + "!" : "!")
                        color: lockScreen.textColor
                        font.family: lockScreen.titleFamily
                        font.pixelSize: Tokens.textTitle
                        font.weight: Tokens.weightTitle
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        width: parent.width
                        text: "Enter your password to unlock this desktop session."
                        color: lockScreen.mutedTextColor
                        font.family: lockScreen.textFamily
                        font.pixelSize: Tokens.textSmall
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                    }

                    Rectangle {
                        width: parent.width
                        height: Tokens.controlLarge
                        radius: Tokens.radiusRow
                        color: Qt.rgba(lockScreen.accentTintColor.r, lockScreen.accentTintColor.g, lockScreen.accentTintColor.b, unlockMouse.containsMouse ? 0.28 : 0.18)
                        border.color: lockScreen.accentColor
                        border.width: Tokens.borderThin

                        Behavior on color {
                            ColorAnimation {
                                duration: Tokens.durFast
                            }
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: Tokens.space1

                            SvgIcon {
                                iconName: "lock"
                                iconSize: Tokens.iconSmall
                                iconColor: lockScreen.accentColor
                            }

                            Text {
                                text: "Unlock"
                                color: lockScreen.accentColor
                                font.family: lockScreen.textFamily
                                font.pixelSize: Tokens.textBody
                                font.weight: Tokens.weightEmphasis
                            }
                        }

                        MouseArea {
                            id: unlockMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: lockScreen.requestUnlockForm()
                        }
                    }
                }

                Column {
                    id: passwordColumn

                    anchors.top: parent.top
                    anchors.topMargin: Tokens.padPanel
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - Tokens.padPanel * 2
                    spacing: Tokens.space2
                    visible: lockScreen.lockState === "locked-password" || lockScreen.lockState === "authenticating"

                    Avatar {
                        anchors.horizontalCenter: parent.horizontalCenter
                        accentColor: lockScreen.accentColor
                        accentTintColor: lockScreen.accentTintColor
                        username: lockScreen.username
                        fontFamily: lockScreen.titleFamily
                    }

                    Row {
                        id: passwordLabelRow

                        width: parent.width
                        spacing: Tokens.space1

                        SvgIcon {
                            id: passwordLabelIcon

                            iconName: "lock"
                            iconSize: Tokens.iconSmall
                            iconColor: lockScreen.mutedTextColor
                            anchors.verticalCenter: parent.verticalCenter
                            // Hidden (not faded) during errors, matching the no-exit-fade
                            // convention: the error message fully replaces icon + username.
                            visible: lockScreen.errorMessage.length === 0
                        }

                        Text {
                            width: passwordLabelRow.width - (passwordLabelIcon.visible ? passwordLabelIcon.width + passwordLabelRow.spacing : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            text: lockScreen.errorMessage.length > 0
                                ? lockScreen.errorMessage
                                : (lockScreen.username.length > 0 ? "Password for " + lockScreen.username : "Password")
                            color: lockScreen.errorMessage.length > 0 ? lockScreen.warningColor : lockScreen.mutedTextColor
                            font.family: lockScreen.textFamily
                            font.pixelSize: Tokens.textCaption
                            font.weight: Tokens.weightBody

                            Behavior on color {
                                ColorAnimation {
                                    duration: Tokens.durFast
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: Tokens.controlMedium
                        radius: Tokens.radiusTile
                        color: lockScreen.softBorderColor
                        border.color: passwordField.activeFocus ? lockScreen.accentColor : lockScreen.softBorderColor
                        border.width: Tokens.borderThin

                        TextInput {
                            id: passwordField

                            anchors.fill: parent
                            anchors.leftMargin: Tokens.padRow
                            anchors.rightMargin: Tokens.padRow
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: TextInput.Password
                            color: lockScreen.textColor
                            selectionColor: lockScreen.accentColor
                            selectedTextColor: lockScreen.textColor
                            font.family: lockScreen.textFamily
                            font.pixelSize: Tokens.textBody
                            clip: true
                            selectByMouse: true
                            enabled: lockScreen.lockState === "locked-password"
                            focus: lockScreen.lockState === "locked-password"
                            onTextChanged: lockScreen.idleTimerRestart()
                            onAccepted: lockScreen.submitPassword(text)
                            onActiveFocusChanged: lockScreen.englishInputFocusChanged(activeFocus)
                            Keys.onEscapePressed: lockScreen.cancelPasswordForm()

                            // Clear on every (re-)entry into locked-password, which
                            // covers both the initial welcome->password transition
                            // and returning here after a failed PAM attempt.
                            Connections {
                                target: lockScreen
                                function onLockStateChanged() {
                                    if (lockScreen.lockState === "locked-password")
                                        passwordField.text = "";
                                }
                            }

                            Text {
                                anchors.fill: parent
                                text: "Password"
                                color: lockScreen.mutedTextColor
                                font.family: lockScreen.textFamily
                                font.pixelSize: Tokens.textBody
                                verticalAlignment: Text.AlignVCenter
                                opacity: parent.text.length === 0 ? 0.58 : 0
                                visible: opacity > 0
                            }
                        }
                    }

                    Row {
                        width: parent.width
                        height: Tokens.controlMedium
                        spacing: Tokens.space2

                        Rectangle {
                            width: (parent.width - parent.spacing) / 2
                            height: parent.height
                            radius: Tokens.radiusRow
                            color: cancelMouse.containsMouse ? lockScreen.softBorderColor : "transparent"
                            border.color: lockScreen.softBorderColor
                            border.width: Tokens.borderThin

                            Behavior on color {
                                ColorAnimation {
                                    duration: Tokens.durFast
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "Cancel"
                                color: lockScreen.textColor
                                font.family: lockScreen.textFamily
                                font.pixelSize: Tokens.textBody
                                font.weight: Tokens.weightEmphasis
                            }

                            MouseArea {
                                id: cancelMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: lockScreen.cancelPasswordForm()
                            }
                        }

                        Rectangle {
                            width: (parent.width - parent.spacing) / 2
                            height: parent.height
                            radius: Tokens.radiusRow
                            color: Qt.rgba(lockScreen.accentTintColor.r, lockScreen.accentTintColor.g, lockScreen.accentTintColor.b, unlockSubmitMouse.containsMouse ? 0.28 : 0.18)
                            border.color: lockScreen.accentColor
                            border.width: Tokens.borderThin

                            Behavior on color {
                                ColorAnimation {
                                    duration: Tokens.durFast
                                }
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: Tokens.space1

                                // Only real motion in the whole authenticating
                                // state otherwise - the PAM round trip is a
                                // couple hundred ms of an otherwise frozen
                                // screen without this.
                                SvgIcon {
                                    iconName: "refresh-cw"
                                    iconSize: Tokens.iconSmall
                                    iconColor: lockScreen.accentColor
                                    visible: lockScreen.lockState === "authenticating"

                                    RotationAnimation on rotation {
                                        running: lockScreen.lockState === "authenticating"
                                        loops: Animation.Infinite
                                        from: 0
                                        to: 360
                                        duration: 900
                                    }
                                }

                                Text {
                                    text: lockScreen.lockState === "authenticating" ? "Unlocking" : "Unlock →"
                                    color: lockScreen.accentColor
                                    font.family: lockScreen.textFamily
                                    font.pixelSize: Tokens.textBody
                                    font.weight: Tokens.weightEmphasis
                                }
                            }

                            MouseArea {
                                id: unlockSubmitMouse

                                anchors.fill: parent
                                enabled: lockScreen.lockState === "locked-password"
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: lockScreen.submitPassword(passwordField.text)
                            }
                        }
                    }
                }
            }
        }
    }

    // Exposed because `idleTimer` itself (a child of this Scope) is not
    // reachable by bare id from inside WlSessionLockSurface's content — see
    // the top-of-file note. Routing through a lockScreen-level function
    // works because lockScreen's own id IS reachable there.
    function idleTimerRestart() {
        idleTimer.restart();
    }
}

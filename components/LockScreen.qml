import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

// Native session lock screen (ext-session-lock-v1 via WlSessionLock + PAM via
// PamContext; the service file is chosen in passwordPamConfig()). See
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

    // Reloadable children are restored in declaration order in Quickshell
    // 0.3.1. Keep this BEFORE sessionLock: its locked binding must have the
    // restored target before WlSessionLock adopts the old lock manager.
    PersistentProperties {
        id: lockPersistence
        reloadableId: "quickshell-session-lock-state"

        property bool lockHeld: false
        property bool lockPending: false
        // The compositor confirmed the held lock at some point. Kept across a
        // reload, where the new WlSessionLock may not report secure again.
        property bool lockConfirmed: false
        property real lockedAt: 0
        property int failedAttempts: 0
        property real lockoutUntil: 0
        property bool lockoutPermanent: false
        property int recentFailures: 0
        property bool faillockTallyKnown: false
        property bool pamLockoutReported: false
        property string lockReason: "shortcut"
        property string primaryScreenName: ""
        // Retain the path for display/cleanup, but never capture again on
        // restore. The opaque surface also works if the file disappeared.
        property string desktopSnapshotPath: ""

        // loaded runs after all properties are copied (also on first load).
        onLoaded: lockScreen.restoreLockState()
    }

    // Same convention as Settings/CenterBar: shell.qml forwards this to
    // root.setQuickshellInputFocused() so the password field always types in
    // English regardless of the active input method.
    signal englishInputFocusChanged(bool focused)
    signal authFailed()
    signal unlockedAfterFailures(int count, real lockedAt)

    property alias failedAttempts: lockPersistence.failedAttempts
    property alias lockReason: lockPersistence.lockReason
    property alias lockedAt: lockPersistence.lockedAt
    property alias primaryScreenName: lockPersistence.primaryScreenName
    readonly property bool primaryScreenPresent: {
        if (primaryScreenName === "")
            return false;
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === primaryScreenName)
                return true;
        }
        return false;
    }
    onAuthFailed: {
        failedAttempts++;
        refreshFaillock();
    }

    property alias lockoutUntil: lockPersistence.lockoutUntil
    property alias lockoutPermanent: lockPersistence.lockoutPermanent
    property int failDeny: 3
    property alias recentFailures: lockPersistence.recentFailures
    property int failInterval: 900
    property int failUnlockTime: 600
    property alias faillockTallyKnown: lockPersistence.faillockTallyKnown
    property bool faillockRefreshQueued: false
    property int faillockGeneration: 0
    property alias pamLockoutReported: lockPersistence.pamLockoutReported

    function parseFaillockConfig(output) {
        let options = { deny: 3, fail_interval: 900, unlock_time: 600 };
        const overrides = {};
        const lines = output.split(/\r?\n/);
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].replace(/#.*/, "").trim();
            if (/\bpam_faillock\.so\b/.test(line)) {
                const args = line.match(/\b(?:deny|fail_interval|unlock_time)=\S+/g) || [];
                for (let j = 0; j < args.length; j++) {
                    const pair = args[j].split("=");
                    overrides[pair[0]] = pair[1];
                }
            } else {
                const pair = line.match(/^(deny|fail_interval|unlock_time)\s*=\s*(\S+)\s*$/);
                if (pair)
                    options[pair[1]] = pair[2];
            }
        }
        for (const key in overrides)
            options[key] = overrides[key];
        for (const key in options) {
            const value = String(options[key]);
            if (key === "unlock_time" && value.toLowerCase() === "never")
                options[key] = 0;
            else if (/^\d+$/.test(value) && Number(value) <= 2147483647)
                options[key] = Number(value);
            else
                options[key] = key === "deny" ? 3 : key === "fail_interval" ? 900 : 600;
        }
        failDeny = options.deny;
        failInterval = options.fail_interval;
        failUnlockTime = options.unlock_time;
    }

    function refreshFaillock() {
        if (username.length === 0)
            return;
        if (faillockProcess.running) {
            faillockRefreshQueued = true;
            return;
        }
        faillockProcess.generation = faillockGeneration;
        faillockProcess.exec(["faillock", "--user", username]);
    }

    function applyFaillock(output, succeeded) {
        const now = Date.now();
        let count = 0;
        let latest = 0;
        let valid = succeeded;
        let sawUser = false;
        const lines = output.split(/\r?\n/);
        for (let i = 0; i < lines.length && valid; i++) {
            const line = lines[i].trim();
            if (line.length === 0 || /^When\s+Type\s+Source\s+Valid$/.test(line))
                continue;
            if (line === username + ":") {
                sawUser = true;
                continue;
            }
            const entry = line.match(/^(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2}):(\d{2})\s+\S+\s+(.+)$/);
            if (!entry) {
                valid = false;
                break;
            }
            const date = new Date(Number(entry[1]), Number(entry[2]) - 1, Number(entry[3]),
                Number(entry[4]), Number(entry[5]), Number(entry[6]));
            const time = date.getTime();
            // Reject normalized dates and future records; never invent a blocking deadline.
            if (!isFinite(time) || time > now
                || Qt.formatDateTime(date, "yyyy-MM-dd HH:mm:ss") !== entry.slice(1, 4).join("-") + " " + entry.slice(4, 7).join(":")) {
                valid = false;
                break;
            }
            // Invalid entries have a blank Valid column; only a final V counts.
            if (/(^|\s)V$/.test(entry[7]) && time >= now - failInterval * 1000) {
                count++;
                latest = Math.max(latest, time);
            }
        }
        valid = valid && sawUser;
        recentFailures = valid ? count : 0;
        faillockTallyKnown = valid && failDeny > 0 && count >= failDeny;
        lockoutPermanent = faillockTallyKnown && failUnlockTime === 0;
        const deadline = latest + failUnlockTime * 1000;
        lockoutUntil = faillockTallyKnown && !lockoutPermanent && deadline > now ? deadline : 0;
        if (lockoutPermanent || lockoutUntil > now)
            errorMessage = "Account locked";
        else if (errorMessage === "Account locked" && !pamLockoutReported)
            errorMessage = "";
    }

    function notePamLockout(message) {
        // This stack also sends preauth notices as informational messages (isError=false).
        if (/account is locked/i.test(message)) {
            pamLockoutReported = true;
            errorMessage = "Account locked";
            if (failDeny > 0)
                recentFailures = Math.max(recentFailures, failDeny);
            if (failUnlockTime === 0)
                lockoutPermanent = true;
        }
        const minutes = message.match(/\((\d+) minutes? left to unlock\)/i);
        if (pamLockoutReported && minutes && !faillockTallyKnown && !lockoutPermanent) {
            const remaining = Number(minutes[1]);
            if (isFinite(remaining) && remaining > 0 && remaining <= 2147483647)
                lockoutUntil = Date.now() + remaining * 60000;
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: lockScreen.lockoutUntil > 0 && !lockScreen.lockoutPermanent
        onTriggered: {
            if (Date.now() >= lockScreen.lockoutUntil) {
                // Clear finite-lockout notices before exposing the password prompt.
                if (lockScreen.errorMessage === "Account locked" || lockScreen.errorMessage === "Too many attempts")
                    lockScreen.errorMessage = "";
                lockScreen.pamLockoutReported = false;
                lockScreen.lockoutUntil = 0;
                lockScreen.refreshFaillock();
            }
        }
    }

    Process {
        id: faillockConfigProcess
        command: ["/usr/bin/cat", "/etc/security/faillock.conf", "/etc/pam.d/system-auth"]
        running: true
        stdout: StdioCollector { id: faillockConfigOutput }
        onExited: function(exitCode) {
            lockScreen.parseFaillockConfig(exitCode === 0 ? faillockConfigOutput.text : "");
            if (lockScreen.lockState === "locked-password")
                lockScreen.refreshFaillock();
        }
    }

    Process {
        id: faillockProcess
        property int generation: 0
        stdout: StdioCollector { id: faillockOutput }
        onExited: function(exitCode) {
            if (generation === lockScreen.faillockGeneration)
                lockScreen.applyFaillock(faillockOutput.text, exitCode === 0);
            if (lockScreen.faillockRefreshQueued) {
                lockScreen.faillockRefreshQueued = false;
                lockScreen.refreshFaillock();
            }
        }
    }

    function setPrimaryScreen(name) {
        primaryScreenName = name;
    }

    function dismissWelcome() {}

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
    readonly property var mediaPlayer: PlayerTargetService.player
    readonly property real motionScale: 1

    // ---- battery (sourced from shell.qml's UPower-backed root.systemBattery*, same convention as CenterBar) ----
    property real batteryPercentage: -1
    property bool batteryPresent: false
    property bool batteryCharging: false
    property string batteryTimeText: ""

    // ---- state machine: idle -> locked-welcome / locked-password -> locked-password-faded -> authenticating -> unlocking -> idle ----
    readonly property int idleTimeoutMs: idleTimer.interval
    property real idleRestartedAt: 0
    readonly property int authTimeoutMs: pamTimeoutTimer.interval
    onLockStateChanged: {
        if (lockState === "locked-welcome" || lockState === "locked-password") {
            idleRestartedAt = Date.now();
            // Drive this timer explicitly; restart()/stop() would break a running binding.
            idleTimer.restart();
            if (lockState === "locked-password")
                refreshFaillock();
        } else {
            idleTimer.stop();
        }
    }

    property string lockState: "idle"
    property string username: ""
    onUsernameChanged: {
        if (lockState === "locked-password")
            refreshFaillock();
    }
    property string errorMessage: ""
    property bool curtainRevealed: false
    // Captured at submit time and consumed reactively from PamContext's
    // onPamMessage — matches the official quickshell-examples/lockscreen
    // pattern (LockContext.qml), where respond() is only ever called from
    // inside onPamMessage once responseRequired is actually true, instead of
    // racing a synchronous check against a pre-started PAM session.
    property string pendingResponse: ""
    property bool authAttemptPending: false
    // A PAM run can emit both onError and onCompleted, so the settle timer and
    // active guard retire it once. Mismatches are capped per lock cycle because
    // every restart is a fresh max-tries=1 conversation with no other guess bound.
    property bool fingerprintEnabled: true
    property int fingerprintMismatches: 0
    property int fingerprintErrors: 0
    property real fingerprintStartedAt: 0
    property bool fingerprintRunActive: false
    readonly property int fingerprintMaxMismatches: 5
    readonly property int fingerprintMaxErrors: 10
    readonly property bool fingerprintWanted: fingerprintEnabled && lockEngagedThisCycle && username.length > 0
        && (lockState === "locked-welcome" || lockState === "locked-password"
            || lockState === "locked-password-faded" || lockState === "authenticating")
        && fingerprintMismatches < fingerprintMaxMismatches && fingerprintErrors < fingerprintMaxErrors
    onFingerprintWantedChanged: syncFingerprint()
    // Snapshot of the desktop as it looked right before locking — the
    // "user's working screen" layer that gets pushed down and off the
    // bottom as the blurred lock background slides down from the top.
    // Cleared while a fresh capture is pending so a stale frame never shows.
    property alias desktopSnapshotPath: lockPersistence.desktopSnapshotPath
    // Guards engageLock() from firing twice in one lock cycle —
    // it can be reached from either snapshotProcess.onExited or
    // lockEngageSafetyTimer, whichever gets there first. Reset at the top of
    // every engage().
    property bool lockEngagedThisCycle: false
    // Mirrors lockEngagedThisCycle for the other end of the cycle — guards
    // finishUnlock() from running twice (retractAnim.onFinished and the
    // unlockTimer backstop can both reach it).
    property bool lockReleasedThisCycle: false
    // The compositor's confirmation that every screen is covered. Whatever
    // must not happen on an unlocked session keys off this, not off the
    // request (lockEngagedThisCycle).
    readonly property bool lockSecure: sessionLock.secure || lockPersistence.lockConfirmed
    // What scripts/session-lock.sh reads over IPC.
    readonly property string brokerState: lockState === "idle" ? "unlocked"
        : lockState === "unlocking" ? "unlocking"
        : lockEngagedThisCycle && lockSecure ? "secure" : "locking"

    // State shared with scripts/session-lock.sh (see its header). The intent
    // file is what lets a new process lock again after the old one died
    // holding or requesting the lock; the fallback file says hyprlock has the
    // session and this shell must not lock on top of it.
    readonly property string lockRuntimeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/quickshell-lock"
    readonly property string instanceSignature: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "unknown"

    // The shell's own service file once it is installed (source:
    // pam/quickshell-lock, root has to put it there), else the hyprlock
    // package's, which is the same single line. A name that does not exist
    // would not fail loudly: PAM falls back to "other", which denies.
    function passwordPamConfig() {
        pamServiceFile.reload();
        return pamServiceFile.text().length > 0 ? "quickshell-lock" : "hyprlock";
    }

    function intentPending() {
        intentFile.reload();
        return intentFile.text().trim() === instanceSignature;
    }

    function fallbackHeld() {
        fallbackFile.reload();
        return fallbackFile.text().trim().length > 0;
    }

    function syncFingerprint() {
        if (fingerprintWanted) {
            if (!fingerprintRunActive && !fingerprintRetryTimer.running)
                startFingerprint();
        } else {
            fingerprintRetryTimer.stop();
            fingerprintSettleTimer.stop();
            if (fingerprintRunActive) {
                fingerprintRunActive = false;
                fingerprintPam.abort();
            }
        }
    }

    function startFingerprint() {
        fingerprintPam.user = username;
        fingerprintStartedAt = Date.now();
        fingerprintRunActive = true;
        // A failed start is retired by the settle timer, not here: this runs inside
        // fingerprintWanted's change handler and must not write its inputs.
        if (!fingerprintPam.start())
            fingerprintSettleTimer.restart();
    }

    function finishFingerprintRun(kind) {
        const elapsed = Date.now() - fingerprintStartedAt;
        if (kind === "success") {
            if (!fingerprintWanted)
                return;
            if (lockState === "authenticating") {
                authAttemptPending = false;
                pamTimeoutTimer.stop();
                pam.abort();
                pendingResponse = "";
            }
            errorMessage = "";
            lockState = "unlocking";
            unlockTimer.start();
            console.log("[LockScreen] fingerprint matched");
        } else if (kind === "mismatch") {
            if (elapsed >= 28000) {
                kind = "error";
            } else {
                fingerprintMismatches++;
                fingerprintErrors = 0;
                errorMessage = fingerprintMismatches >= fingerprintMaxMismatches
                    ? "Fingerprint disabled, use your password" : "Fingerprint not recognized";
                authFailed();
                if (fingerprintWanted) {
                    fingerprintRetryTimer.interval = 800;
                    fingerprintRetryTimer.restart();
                }
                return;
            }
        }
        if (kind === "error") {
            if (elapsed >= 5000)
                fingerprintErrors = 0;
            else
                fingerprintErrors++;
            if (fingerprintWanted) {
                fingerprintRetryTimer.interval = elapsed >= 5000 ? 200 : 2000;
                fingerprintRetryTimer.restart();
            }
        }
    }

    property bool pluginAvailable: false
    property bool restoredLockNeedsSlideEnd: false
    onPluginAvailableChanged: {
        if (pluginAvailable && restoredLockNeedsSlideEnd) {
            restoredLockNeedsSlideEnd = false;
            endLiveSlide();
        }
    }
    property bool fadeCoveredEntry: false
    property bool curtainBackdropReady: false
    property string slidePhase: "idle"
    property string slideMonitorName: ""
    property bool unlockSlideAttempted: false
    property bool unlockSlidePending: false
    property bool unlockSlideFallback: false
    signal unlockRetractRequested()

    readonly property bool preLockSlide: slidePhase === "preparing" || slidePhase === "await-locking"
        || slidePhase === "locking" || slidePhase === "holding"
    readonly property var curtainScreen: {
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === primaryScreenName)
                return screens[i];
        }
        return screens.length > 0 ? screens[0] : null;
    }

    function interactiveReason(reason) {
        // Unknown/idle/suspend reasons always take the existing immediate path.
        return reason === "shortcut" || reason === "power-menu";
    }

    function sendSlideCommand(name) {
        console.log("[LockScreen] command " + name + " phase=" + slidePhase);
        slideCommandProcess.exec(["hyprctl", "eval", "hl.plugin.qscamera." + name
            + "(" + Math.round(720 * motionScale) + ")"]);
    }

    function endLiveSlide() {
        if (slideCommandProcess.running)
            slideCommandProcess.running = false;
        if (slideEndProcess.running)
            slideEndProcess.running = false;
        slideEndProcess.exec(["hyprctl", "eval", "hl.plugin.qscamera.slide_end()"]);
    }

    function startLockSlide() {
        if (slidePhase !== "preparing" || lockEngagedThisCycle
            || (!curtainMapTimer.elapsed && !curtainReadyTimer.elapsed))
            return;
        curtainReadyTimer.stop();
        curtainMapTimer.stop();
        slidePhase = "await-locking";
        slideAckTimer.restart();
        sendSlideCommand("slide_lock");
    }

    function fallbackLockSlide(reason) {
        if (!preLockSlide || lockEngagedThisCycle)
            return;
        console.log("[LockScreen] slide lock fallback: " + reason);
        curtainReadyTimer.stop();
        curtainMapTimer.stop();
        slideAckTimer.stop();
        slidePhase = "idle";
        fadeCoveredEntry = false;
        endLiveSlide();
        // Keep the original engage deadline; a fallback must never buy time.
        beginSnapshot();
    }

    function requestLiveUnlock() {
        if (unlockSlideAttempted)
            return !unlockSlideFallback;
        if (!pluginAvailable || lockState !== "unlocking")
            return false;
        unlockSlideAttempted = true;
        unlockSlidePending = true;
        const monitor = Hyprland.focusedMonitor;
        slideMonitorName = monitor ? monitor.name : primaryScreenName;
        slidePhase = "await-armed";
        slideAckTimer.restart();
        sendSlideCommand("slide_unlock");
        return true;
    }

    function fallbackUnlockSlide(reason) {
        if (!unlockSlidePending || lockState !== "unlocking")
            return;
        console.log("[LockScreen] slide unlock fallback: " + reason);
        unlockSlidePending = false;
        unlockSlideFallback = true;
        slidePhase = "idle";
        slideAckTimer.stop();
        endLiveSlide();
        unlockRetractRequested();
    }

    function handleSlideEvent(event) {
        if (!event || event.name !== "qsslide")
            return;
        const fields = String(event.data || "").split(",");
        if (fields.length < 3 || !Number.isFinite(Number(fields[1])))
            return;
        const state = fields[0];
        if (fields[2] !== "" && slideMonitorName !== "" && fields[2] !== slideMonitorName)
            return;
        console.log("[LockScreen] qsslide " + fields.join(",") + " phase=" + slidePhase);
        if (state === "failed") {
            if (unlockSlidePending)
                fallbackUnlockSlide(fields[3] || "failed");
            else
                fallbackLockSlide(fields[3] || "failed");
        } else if (state === "locking" && slidePhase === "await-locking") {
            slideAckTimer.stop();
            slidePhase = "locking";
        } else if (state === "covered" && (slidePhase === "locking" || slidePhase === "await-locking")) {
            slideAckTimer.stop();
            curtainRevealed = true;
            fadeCoveredEntry = false;
            engageLock();
        } else if (state === "armed" && unlockSlidePending && lockState === "unlocking") {
            slideAckTimer.stop();
            unlockSlidePending = false;
            slidePhase = "unlocking";
            finishUnlock();
        } else if (state === "done") {
            if (slidePhase === "locking")
                fallbackLockSlide("ended-before-covered");
            else if (unlockSlidePending)
                fallbackUnlockSlide("ended-before-armed");
            else if (slidePhase === "unlocking")
                slidePhase = "idle";
        }
    }

    Timer {
        id: curtainMapTimer
        property bool elapsed: false
        interval: 32
        onTriggered: {
            elapsed = true;
            if (lockScreen.curtainBackdropReady)
                lockScreen.startLockSlide();
        }
    }
    Timer {
        id: curtainReadyTimer
        property bool elapsed: false
        interval: 120
        onTriggered: {
            elapsed = true;
            console.log("[LockScreen] curtain ready deadline");
            lockScreen.startLockSlide();
        }
    }
    Timer {
        id: slideAckTimer
        interval: 150
        onTriggered: {
            if (lockScreen.unlockSlidePending)
                lockScreen.fallbackUnlockSlide("armed-timeout");
            else
                lockScreen.fallbackLockSlide("locking-timeout");
        }
    }
    Process { id: slideCommandProcess }
    Process { id: slideEndProcess }
    Connections {
        target: Hyprland
        function onRawEvent(event) { lockScreen.handleSlideEvent(event); }
    }
    LazyLoader {
        active: lockScreen.preLockSlide
        LockCurtainLayer {
            id: preLockCurtain
            screen: lockScreen.curtainScreen
            lock: lockScreen
            // Give the mapped surface a tick to commit a buffer even on a cache hit.
            onBackdropReadyChanged: {
                lockScreen.curtainBackdropReady = preLockCurtain.backdropReady;
                if (preLockCurtain.backdropReady)
                    Qt.callLater(lockScreen.startLockSlide);
            }
            Component.onCompleted: {
                lockScreen.curtainBackdropReady = preLockCurtain.backdropReady;
                if (preLockCurtain.backdropReady)
                    Qt.callLater(lockScreen.startLockSlide);
            }
        }
    }

    function restoreLockState() {
        // A reload during the pre-lock interval must also fail closed.
        if (lockPersistence.lockPending) {
            lockPersistence.lockHeld = true;
            lockPersistence.lockPending = false;
        }
        if (!lockPersistence.lockHeld) {
            // Deferred: on a first load this runs before the objects declared
            // further down exist.
            Qt.callLater(lockScreen.lockFromIntent);
            return;
        }

        console.log("[LockScreen] restore held lock");
        adoptHeldLock();
    }

    // Locks again after a previous instance died holding or requesting the
    // lock. No snapshot and no reveal: the compositor is already showing its
    // "lockscreen died" page, or is about to be covered for the first time.
    function lockFromIntent() {
        if (lockPersistence.lockHeld || lockState !== "idle" || !intentPending() || fallbackHeld())
            return;

        console.log("[LockScreen] lock intent left by a previous instance; locking");
        failedAttempts = 0;
        lockReason = "restore";
        lockedAt = Date.now();
        primaryScreenName = "";
        lockPersistence.lockConfirmed = false;
        lockPersistence.lockHeld = true;
        adoptHeldLock();
        secureWatchdog.ticks = 0;
        secureWatchdog.restart();
    }

    function adoptHeldLock() {
        curtainReadyTimer.stop();
        curtainMapTimer.stop();
        slideAckTimer.stop();
        slidePhase = "idle";
        fadeCoveredEntry = false;
        // An old unlock arm must not survive fresh authentication on reload.
        restoredLockNeedsSlideEnd = !pluginAvailable;
        if (pluginAvailable)
            endLiveSlide();

        // A PAM conversation/password and an authenticated unlock animation
        // belong to the old generation. Require fresh authentication, even
        // if the reload interrupted "authenticating" or "unlocking".
        lockEngageSafetyTimer.stop();
        unlockTimer.stop();
        pamTimeoutTimer.stop();
        idleTimer.stop();
        authAttemptPending = false;
        fingerprintMismatches = 0;
        fingerprintErrors = 0;
        pendingResponse = "";
        lockState = "locked-welcome";
        lockEngagedThisCycle = true;
        lockReleasedThisCycle = false;
        errorMessage = lockoutPermanent || lockoutUntil > Date.now() || pamLockoutReported
            ? "Account locked" : "";
        // New surfaces start with the curtain covering the snapshot, rather
        // than replaying the pre-lock desktop/reveal animation.
        curtainRevealed = true;
    }

    function engage(reason) {
        idleTimer.stop();
        console.log("[LockScreen] engage() lockState=" + lockState);
        if (lockState !== "idle") {
            if (lockState === "unlocking" && !lockReleasedThisCycle) {
                cancelUnlock(reason);
                return;
            }
            if (!interactiveReason(reason) && preLockSlide && !lockEngagedThisCycle) {
                lockReason = reason || "shortcut";
                fallbackLockSlide("immediate-lock-reason");
            }
            return;
        }

        if (fallbackHeld()) {
            console.log("[LockScreen] hyprlock holds the session; not locking");
            return;
        }
        // The broker asking on behalf of a shell that stopped while locked.
        if (reason === "restore") {
            lockFromIntent();
            return;
        }
        // Written before anything can go wrong, emptied only in finishUnlock().
        intentFile.setText(instanceSignature);
        lockPersistence.lockConfirmed = false;

        // The deadline includes surface preparation, IPC and animation.
        lockEngageSafetyTimer.restart();
        authAttemptPending = false;
        failedAttempts = 0;
        fingerprintMismatches = 0;
        fingerprintErrors = 0;
        lockReason = reason || "shortcut";
        lockedAt = Date.now();
        const focusedMonitor = Hyprland.focusedMonitor;
        primaryScreenName = focusedMonitor ? focusedMonitor.name : "";
        errorMessage = "";
        curtainRevealed = false;
        lockEngagedThisCycle = false;
        lockReleasedThisCycle = false;
        fadeCoveredEntry = false;
        unlockSlideAttempted = unlockSlidePending = unlockSlideFallback = false;
        slidePhase = "idle";
        // A previous lock cycle may have ended (unlockTimer) without ever
        // clearing its file if the app quit mid-lock, or a stale path could
        // still be sitting here from a race — belt-and-suspenders cleanup
        // before we overwrite the property with a fresh one below.
        cleanupSnapshot(desktopSnapshotPath);
        desktopSnapshotPath = "";
        lockState = "locked-welcome";
        if (pluginAvailable && interactiveReason(lockReason) && curtainScreen) {
            lockPersistence.lockPending = true;
            curtainBackdropReady = false;
            curtainMapTimer.elapsed = false;
            curtainReadyTimer.elapsed = false;
            curtainMapTimer.restart();
            console.log("[LockScreen] preparing live lock slide reason=" + lockReason);
            slideMonitorName = primaryScreenName;
            slidePhase = "preparing";
            curtainReadyTimer.restart();
        } else {
            beginSnapshot();
        }
    }

    // A lock request during the unlock animation wins. The lock is still
    // held (finishUnlock() has not run), so the authenticated unlock is
    // dropped and the next one needs fresh authentication. Ignoring the
    // request instead let a lid closed right after typing the password
    // suspend a session that unlocked itself a moment later.
    function cancelUnlock(reason) {
        console.log("[LockScreen] lock requested while unlocking; unlock cancelled");
        unlockTimer.stop();
        slideAckTimer.stop();
        // slide_unlock may already have armed the plugin for this unlock.
        if (unlockSlideAttempted)
            endLiveSlide();
        unlockSlideAttempted = unlockSlidePending = unlockSlideFallback = false;
        slidePhase = "idle";
        lockReason = reason || "shortcut";
        errorMessage = "";
        curtainRevealed = true;
        lockState = "locked-welcome";
    }

    function beginSnapshot() {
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
    }

    // Single idempotent path to actually engaging the Wayland session lock,
    // called from snapshotProcess.onExited (the common case) or
    // lockEngageSafetyTimer (grim hung or is missing — locking must never
    // silently fail to happen just because the snapshot did).
    function engageLock() {
        if (lockEngagedThisCycle || lockState === "idle" || lockState === "unlocking")
            return;

        lockEngageSafetyTimer.stop();
        curtainReadyTimer.stop();
        curtainMapTimer.stop();
        slideAckTimer.stop();
        if (preLockSlide) {
            console.log("[LockScreen] engaging covered lock phase=" + slidePhase);
            curtainRevealed = true;
            fadeCoveredEntry = false;
            slidePhase = "holding";
        }
        // Only engageLock()/finishUnlock() write the persisted target during
        // normal operation. Keep sessionLock's declarative binding intact.
        lockPersistence.lockHeld = true;
        lockPersistence.lockPending = false;
        lockEngagedThisCycle = true;
        secureWatchdog.ticks = 0;
        secureWatchdog.restart();
        console.log("[LockScreen] session lock requested");
    }

    // The compositor never confirmed the request: another locker (hyprlock)
    // holds the session, or it was refused. Staying "locked" with no surface
    // on screen would swallow every later lock request.
    // The intent file is left alone: whoever does hold the session empties
    // it on unlock, and until then a restart should still end up locked.
    function abandonUnconfirmedLock() {
        if (lockSecure || !lockEngagedThisCycle || lockState === "idle" || lockState === "unlocking")
            return;

        console.log("[LockScreen] lock never confirmed by the compositor; standing down");
        lockEngageSafetyTimer.stop();
        pamTimeoutTimer.stop();
        idleTimer.stop();
        authAttemptPending = false;
        pendingResponse = "";
        if (slidePhase !== "idle") {
            slidePhase = "idle";
            endLiveSlide();
        }
        lockPersistence.lockHeld = false;
        lockPersistence.lockPending = false;
        lockState = "idle";
        cleanupSnapshot(desktopSnapshotPath);
        desktopSnapshotPath = "";
    }

    // Single idempotent path to actually releasing the Wayland session lock,
    // mirroring engageLock(). Called from retractAnim.onFinished (the common
    // case — the curtain has visibly finished sliding back up) or
    // unlockTimer (backstop: the animation never finished for some reason —
    // surface torn down early, animation object gone, etc.). Whichever gets
    // there first wins.
    function finishUnlock() {
        if (lockReleasedThisCycle || lockState !== "unlocking")
            return;

        const notifyFailures = lockState === "unlocking" && failedAttempts > 0;
        lockReleasedThisCycle = true;
        slideAckTimer.stop();
        if (unlockSlidePending) {
            unlockSlidePending = false;
            slidePhase = "idle";
            endLiveSlide();
        }
        unlockTimer.stop();
        lockEngageSafetyTimer.stop();
        idleTimer.stop();
        console.log("[LockScreen] finishUnlock()");
        // Release the lock and settle the state machine FIRST — only then
        // touch the snapshot. Clearing desktopSnapshotPath flips
        // desktopSnapshot's source to "", which would blank the image while
        // it's still the thing on screen if done before the surface is torn
        // down.
        lockPersistence.lockHeld = false;
        lockPersistence.lockConfirmed = false;
        lockState = "idle";
        // After the release, not before: dying in between must leave an
        // unlocked session that locks again, not a locked one nobody restores.
        intentFile.setText("");
        if (notifyFailures)
            unlockedAfterFailures(failedAttempts, lockedAt);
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

        fingerprintErrors = 0;
        errorMessage = "";
        lockState = "locked-password";
        syncFingerprint();
    }

    function cancelPasswordForm() {
        console.log("[LockScreen] cancelPasswordForm() lockState=" + lockState);
        authAttemptPending = false;
        pamTimeoutTimer.stop();
        pam.abort();
        errorMessage = "";
        lockState = "locked-welcome";
    }

    function submitPassword(text) {
        console.log("[LockScreen] submitPassword() lockState=" + lockState + " textLen=" + text.length);
        if (lockState !== "locked-password")
            return;

        if (!lockoutPermanent && lockoutUntil > Date.now())
            return;

        pamLockoutReported = false;
        authAttemptPending = true;
        lockState = "authenticating";
        pendingResponse = text;
        pam.user = username;
        pam.config = passwordPamConfig();
        console.log("[LockScreen] calling pam.start() for user=" + username + " config=" + pam.config);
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
            if (lockScreen.lockState === "idle" || lockScreen.lockState === "unlocking") {
                lockScreen.cleanupSnapshot(targetPath);
                return;
            }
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
        onTriggered: {
            console.log("[LockScreen] lockEngageSafetyTimer backstop phase=" + lockScreen.slidePhase);
            lockScreen.engageLock();
        }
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
            lockScreen.notePamLockout(message);
            if (responseRequired)
                respond(lockScreen.pendingResponse);
        }

        onCompleted: function (result) {
            console.log("[LockScreen] pam.onCompleted result=" + result);
            if (!lockScreen.authAttemptPending || lockScreen.lockState !== "authenticating")
                return;
            lockScreen.authAttemptPending = false;
            pamTimeoutTimer.stop();
            if (result === PamResult.Success) {
                lockScreen.faillockGeneration++;
                lockScreen.faillockRefreshQueued = false;
                lockScreen.lockoutUntil = 0;
                lockScreen.lockoutPermanent = false;
                lockScreen.recentFailures = 0;
                lockScreen.faillockTallyKnown = false;
                lockScreen.lockState = "unlocking";
                unlockTimer.start();
            } else {
                lockScreen.errorMessage = lockScreen.pamLockoutReported ? "Account locked"
                    : result === PamResult.MaxTries ? "Too many attempts" : "Incorrect password";
                lockScreen.lockState = "locked-password";
                lockScreen.authFailed();
            }
            lockScreen.pendingResponse = "";
        }

        onError: function (error) {
            console.log("[LockScreen] pam.onError error=" + error);
            if (!lockScreen.authAttemptPending || lockScreen.lockState !== "authenticating")
                return;
            lockScreen.authAttemptPending = false;
            pamTimeoutTimer.stop();
            lockScreen.errorMessage = lockScreen.pamLockoutReported ? "Account locked" : "Authentication error, try again";
            lockScreen.lockState = "locked-password";
            lockScreen.authFailed();
            lockScreen.pendingResponse = "";
        }
    }

    PamContext {
        id: fingerprintPam
        configDirectory: Quickshell.shellDir + "/pam"
        config: "fprint"
        onPamMessage: console.log("[LockScreen] fingerprint message=\"" + message + "\"")
        onCompleted: function (result) {
            fingerprintSettleTimer.stop();
            if (!lockScreen.fingerprintRunActive)
                return;
            lockScreen.fingerprintRunActive = false;
            const kind = result === PamResult.Success ? "success"
                : result === PamResult.Failed || result === PamResult.MaxTries ? "mismatch" : "error";
            lockScreen.finishFingerprintRun(kind);
        }
        onError: function (error) {
            console.log("[LockScreen] fingerprint error=" + error);
            if (lockScreen.fingerprintRunActive)
                fingerprintSettleTimer.restart();
        }
    }
    Timer {
        id: fingerprintRetryTimer
        repeat: false
        onTriggered: if (lockScreen.fingerprintWanted && !lockScreen.fingerprintRunActive) lockScreen.startFingerprint()
    }
    Timer {
        id: fingerprintSettleTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (lockScreen.fingerprintRunActive) {
                lockScreen.fingerprintRunActive = false;
                lockScreen.finishFingerprintRun("error");
            }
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
            if (!lockScreen.authAttemptPending || lockScreen.lockState !== "authenticating")
                return;
            // Abort can emit callbacks; retire the attempt before calling it.
            lockScreen.authAttemptPending = false;
            pam.abort();
            lockScreen.errorMessage = lockScreen.pamLockoutReported ? "Account locked" : "Authentication timed out, try again";
            lockScreen.lockState = "locked-password";
            lockScreen.authFailed();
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
        onTriggered: {
            if (lockScreen.lockState === "locked-welcome" || lockScreen.lockState === "locked-password")
                lockScreen.lockState = "locked-password-faded";
        }
    }

    WlSessionLock {
        id: sessionLock

        reloadableId: "quickshell-session-lock"
        locked: lockPersistence.lockHeld
        onSecureStateChanged: {
            if (sessionLock.secure)
                lockPersistence.lockConfirmed = true;
            if (sessionLock.secure && lockScreen.slidePhase === "holding") {
                console.log("[LockScreen] session lock secure; unmapping curtain layer");
                lockScreen.slidePhase = "idle";
                lockScreen.endLiveSlide();
            }
        }

        WlSessionLockSurface {
            id: lockSurface

            color: "black"

            // Reading/subscribing to lockSurface.visible (directly, and via
            // Connections) reproducibly crashed quickshell itself (SIGSEGV,
            // confirmed via coredumpctl — the fault is inside quickshell's
            // own compiled code, not our QML). That crash was specific to
            // WlSessionLockSurface.visible; watching Image.status below is a
            // different, ordinary QML property and is fine.
            LockSurfaceContent {
                anchors.fill: parent
                lock: lockScreen
                // Single-screen short-circuit MUST avoid reading lockSurface.screen:
                // lock-surface properties have caused native crashes here.
                // When in doubt every surface shows the card; two cards beat zero.
                isPrimarySurface: Quickshell.screens.length <= 1 || !lockScreen.primaryScreenPresent || screenName === "" || screenName === lockScreen.primaryScreenName
                screenName: Quickshell.screens.length <= 1 ? "" : (lockSurface.screen ? lockSurface.screen.name : "")
            }
        }
    }

    // Emptied, never deleted, by both sides: FileView keeps returning the old
    // contents of a file that is gone (measured on 0.3.2), while an emptied or
    // rewritten one reads correctly after reload().
    FileView {
        id: intentFile

        path: lockScreen.lockRuntimeDir + "/intent"
        blockLoading: true
        blockWrites: true
        printErrors: false
    }

    FileView {
        id: fallbackFile

        path: lockScreen.lockRuntimeDir + "/fallback"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: pamServiceFile

        path: "/etc/pam.d/quickshell-lock"
        blockLoading: true
        printErrors: false
    }

    // Hyprland confirms an accepted lock within 5s at the latest. Counted in
    // short ticks instead of one 6s interval: a suspend in the middle then
    // costs a single tick, so a lock confirmed right after resume is never
    // taken for a refused one.
    Timer {
        id: secureWatchdog

        property int ticks: 0

        interval: 500
        repeat: true
        onTriggered: {
            if (lockScreen.lockSecure || !lockScreen.lockEngagedThisCycle || lockScreen.lockState === "idle") {
                stop();
                return;
            }
            if (++ticks < 12)
                return;
            stop();
            lockScreen.abandonUnconfirmedLock();
        }
    }

    // Exposed because `idleTimer` itself (a child of this Scope) is not
    // reachable by bare id from inside WlSessionLockSurface's content — see
    // the top-of-file note. Routing through a lockScreen-level function
    // works because lockScreen's own id IS reachable there.
    function idleTimerRestart() {
        idleRestartedAt = Date.now();
        if (lockState === "locked-welcome" || lockState === "locked-password")
            idleTimer.restart();
        else
            idleTimer.stop();
    }
}

import QtQuick
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects

Item {
    id: fingerprintPrompt

    signal shapeRequested(string shape, int durationMs, bool grow)
    signal handoffRequested(string notice, int durationMs)

    readonly property int windowWidth: 520 // Scanner window width in pixels.
    readonly property int windowHeight: 96 // Scanner window height in pixels.
    readonly property int capsuleWidth: 520 // Verdict capsule width in pixels.
    readonly property int windowRadius: Tokens.radiusPanel // Rounded scanner window radius.
    readonly property int openingDuration: 390 // Window entrance duration.
    readonly property int windowMinimumDuration: 250 // Minimum readable scan window time.
    readonly property int artTransitionDuration: 230 // Fingerprint size and position transition.
    readonly property int textFadeDuration: 150 // Prompt copy fade duration.
    readonly property int textMoveDuration: 210 // Prompt copy position duration.
    readonly property int artRevealDelay: 0 // Art reveal starts with the prompt copy.
    readonly property int artRevealDuration: 200 // Art reveal duration.
    readonly property int artFadeDuration: 170 // Art opacity transition.
    readonly property int contentHandoffDuration: 70 // Must clear window content before capsule content appears.
    readonly property int foldDuration: 225 // Verdict capsule fold duration.
    readonly property int foldCapsuleRevealDuration: Math.round(foldDuration / 3) // Must reserve the fold's final third for capsule copy.
    readonly property int matchWipeDuration: 430 // Success wipe duration.
    readonly property int matchHoldDuration: 1200 // Match answer hold duration.
    readonly property int mismatchHoldDuration: 800 // Keeps the mismatch line readable before the next attempt.
    readonly property int mismatchFlashDuration: 460 // Warning border flash duration.
    readonly property int reopenDuration: 260 // Window reopen for a follow-up request.
    readonly property int verdictIconDelay: 35 // Verdict icon reveal delay.
    readonly property int verdictIconDuration: 130 // Verdict icon fade duration.
    readonly property int verdictIconScaleDuration: 190 // Verdict icon scale duration.
    readonly property int closeFadeDuration: 120 // Close button fade duration.
    readonly property int endHoldDuration: 1400 // Timeout and exhausted answer hold.
    readonly property int handoffHoldDuration: 700 // Failure line hold before a polkit handoff; the password prompt repeats the reason.
    readonly property int handoffDuration: 320 // Bar grows from the scanner window into the password prompt.
    readonly property int leaveDuration: 340 // Prompt exit duration.
    readonly property int leaveFadeDuration: Math.round(leaveDuration * 0.6) // Content must be gone before the bar finishes shrinking.
    readonly property int leaveCopyFadeDuration: Math.round(leaveDuration * 0.5) // Must clear capsule copy within the first 60% of exit.
    readonly property int ringRefillDuration: 280 // Ring sweep back to full when a new attempt starts.
    readonly property int nextTickDuration: 1 // Defers sequencing to the next event-loop turn.
    readonly property real artLitOpacity: 0.9 // Lit art opacity.
    readonly property real ringStrokeWidth: 3 // Countdown ring stroke width in pixels.
    readonly property real ringStrokeScale: ringStrokeWidth / windowArtSize // Scale the ring stroke with the art box.
    readonly property real ringTrackAlpha: 0.16 // Keep the drained countdown ring visible.
    readonly property real countdownLowFraction: 0.15 // Battery ring low state threshold.
    readonly property int normalBreathDuration: 1650 // Trusted fingerprint breathing duration.
    readonly property int unknownBreathDuration: 840 // Unknown requester breathing duration.
    readonly property int unknownPulseDuration: 900 // Unknown requester warning pulse duration.
    readonly property real breathScale: 1.03 // Fingerprint breathing scale.
    readonly property int glyphSize: 34 // Fingerprint glyph size in pixels.
    readonly property real glyphRevealScale: 0.92 // Fingerprint glyph entrance scale.
    readonly property real checkMarkBoxSize: 16 // Must keep the check path in its 16px coordinate box.
    readonly property real checkMarkStrokeWidth: 2 // Must keep the check stroke at 2px before scaling.
    readonly property real checkMarkStartX: 3.5 // Must keep the first check point at x=3.5.
    readonly property real checkMarkStartY: 8.5 // Must keep the first check point at y=8.5.
    readonly property real checkMarkMiddleX: 6.8 // Must keep the middle check point at x=6.8.
    readonly property real checkMarkMiddleY: 11.8 // Must keep the middle check point at y=11.8.
    readonly property real checkMarkEndX: 12.8 // Must keep the final check point at x=12.8.
    readonly property real checkMarkEndY: 4.8 // Must keep the final check point at y=4.8.
    readonly property color successTextColor: "#FFFFFF" // Text and check mark over the success fill.
    readonly property color successColor: "#8FEA63" // Match verdict stays green regardless of the wallpaper accent.
    readonly property real mismatchFlashBaseAlpha: 0.35 // Warning border resting alpha.
    readonly property real mismatchFlashRangeAlpha: 0.5 // Warning border pulse range.
    readonly property real unknownBorderMinAlpha: 0.64 // Warning border pulse low alpha.
    readonly property real unknownBorderPulseAlpha: 0.08 // Warning border pulse range.
    readonly property real warningFlashBaseLevel: 0.4 // Warning flash resting level.
    readonly property real warningFlashLowLevel: 0.25 // Warning flash dim level.
    readonly property real warningFlashPeakLevel: 1 // Warning flash peak level.
    readonly property real wipeAlpha: 0.48 // Success wipe opacity.
    readonly property int windowArtSize: 64 // Fingerprint footprint in the scanner window.
    readonly property int capsuleArtSize: 28 // Fingerprint footprint in the verdict capsule.
    readonly property int windowArtX: 16 // Fingerprint left inset in the scanner window.
    readonly property int windowArtY: 16 // Fingerprint top inset in the scanner window.
    readonly property int capsuleArtX: 16 // Fingerprint left inset in the verdict capsule.
    readonly property int capsuleArtY: 8 // Fingerprint top inset in the verdict capsule.
    readonly property int windowCopyLeft: 96 // Copy left edge in the scanner window.
    readonly property int windowCopyRight: 44 // Copy right inset in the scanner window.
    readonly property int windowCopySlideOffset: 10 // Scanner copy exit offset.
    readonly property int capsuleCopyLeft: 58 // Copy left edge in the verdict capsule.
    readonly property int capsuleCopyRight: 52 // Copy right inset in the verdict capsule.
    readonly property int capsuleCopySlideOffset: 12 // Capsule copy entrance offset.
    readonly property int closeButtonInset: Tokens.space2 // Close button inset.
    readonly property int capsuleRadius: Tokens.radiusBar // Rounded verdict capsule radius.

    property bool blocked: false
    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color accentColor: "#8FEA63"
    property color warningColor: "#F26D6D"
    property color borderColor: "#33FFFFFF"
    property string textFamily: "SF Pro Text"
    property string monoFamily: "monospace"
    property string titleFamily: "Google Sans"
    property string polkitMessage: ""
    property bool passwordVerdict: false
    property string view: "hidden"
    property string verdictKind: ""
    property int shownRequestId: 0
    property real countdownFraction: 1
    property real glyphBreath: 1
    property int headerExitDuration: 0
    property bool enterFromPanel: false
    property int panelExitDuration: 0
    property bool openingFromPanel: false
    property real artRevealProgress: 0
    property real windowContentOpacity: 0
    property real wipeProgress: 0
    property real matchFillOpacity: 1
    property real warningFlashLevel: warningFlashBaseLevel
    property real unknownPulseLevel: 0.5
    property real iconRevealProgress: 0
    property real verdictIconScale: 0.55
    property int windowStartedAt: 0
    property bool mismatchPresented: false
    property bool mismatchPending: false
    property bool capsuleCopyVisible: false

    readonly property bool active: view !== "hidden"
    // The watcher reports polkit's PAM fingerprint request under this truncated helper comm.
    readonly property bool polkitMode: passwordVerdict || FingerprintPromptService.comm === "polkit-agent-he"
    readonly property bool borderOverride: !passwordVerdict && active && view !== "leaving" && view !== "handoff"
        && (!FingerprintPromptService.trusted || failureWarning)
    readonly property color borderOverrideColor: !FingerprintPromptService.trusted
        ? Qt.rgba(warningColor.r, warningColor.g, warningColor.b,
                  unknownBorderMinAlpha + unknownPulseLevel * unknownBorderPulseAlpha)
        : Qt.rgba(warningColor.r, warningColor.g, warningColor.b,
                  mismatchFlashBaseAlpha + warningFlashLevel * mismatchFlashRangeAlpha)
    readonly property bool windowContentVisible: view === "opening" || view === "window"
        || view === "reopening" || view === "failed"
    readonly property bool artWindowSized: windowContentVisible || view === "hidden" || view === "handoff"
    readonly property bool failureWarning: view === "failed" && verdictKind !== "timeout"
    readonly property string failureText: verdictKind === "mismatch"
        ? (FingerprintPromptService.triesLeft > 0
           ? "Not recognized · " + FingerprintPromptService.triesLeft
             + (FingerprintPromptService.triesLeft === 1 ? " try left" : " tries left")
           : "Not recognized")
        : verdictKind === "exhausted" ? (polkitMode ? "Not recognized · use your password" : "Fingerprint failed · password in terminal")
        : verdictKind === "timeout" ? (polkitMode ? "Timed out · use your password" : "Timed out · password in terminal") : ""
    readonly property color ringColor: (!FingerprintPromptService.trusted || countdownLow || failureWarning) ? warningColor : accentColor
    readonly property color glyphColor: (!FingerprintPromptService.trusted || failureWarning) ? warningColor : textColor
    readonly property bool countdownLow: FingerprintPromptService.timeoutMs > 0
        && countdownFraction <= countdownLowFraction
    readonly property string hintText: {
        const status = FingerprintPromptService.hint;
        if (status === "") return "";
        if (status === "verify-swipe-too-short") return "Too quick · hold a little longer";
        if (status === "verify-finger-not-centered") return "Center your finger";
        if (status === "verify-remove-and-retry") return "Lift and touch again";
        return "Try again";
    }

    visible: active
    enabled: active && view !== "leaving"
    opacity: view === "leaving" ? 0 : 1

    onViewChanged: {
        if (view !== "opening")
            openingFromPanel = false;
    }

    Behavior on opacity {
        NumberAnimation { duration: fingerprintPrompt.leaveFadeDuration; easing.type: Tokens.easeStandard }
    }

    function startIfNeeded() {
        if (view !== "hidden" || blocked || FingerprintPromptService.phase === "idle")
            return;

        shownRequestId = FingerprintPromptService.requestId;
        if (PolkitService.message.length > 0)
            polkitMessage = PolkitService.message;
        mismatchPresented = false;
        mismatchPending = FingerprintPromptService.phase === "mismatch";
        startCountdown(false);
        enterOpening();
    }

    function playPasswordVerdict(message) {
        if (view !== "hidden")
            return false;

        passwordVerdict = true;
        if (message.length > 0)
            polkitMessage = message;
        enterFolding("match");
        return true;
    }

    function scheduleAdvance(durationMs) {
        sequenceTimer.stop();
        sequenceTimer.interval = Math.max(nextTickDuration, durationMs);
        sequenceTimer.restart();
    }

    function capsuleColorAt(x, fallbackColor) {
        return verdictKind === "match" && wipeProgress >= x / capsuleWidth
            ? successTextColor : fallbackColor;
    }

    SequentialAnimation {
        id: countdownAnimation

        NumberAnimation {
            id: countdownRefillStep
            target: fingerprintPrompt
            property: "countdownFraction"
            easing.type: Tokens.easeStandard
        }
        NumberAnimation {
            id: countdownDrainStep
            target: fingerprintPrompt
            property: "countdownFraction"
            to: 0
            easing.type: Easing.Linear
        }
    }

    function startCountdown(refill) {
        countdownAnimation.stop();
        const timeoutMs = FingerprintPromptService.timeoutMs;
        if (timeoutMs <= 0) {
            countdownFraction = 1;
            return;
        }

        const elapsed = Math.max(0, Date.now() - FingerprintPromptService.attemptStartedAt);
        const remaining = Math.max(0, timeoutMs - elapsed);
        const refillMs = refill ? Math.min(ringRefillDuration, remaining) : 0;
        if (!refill)
            countdownFraction = remaining / timeoutMs;
        countdownRefillStep.to = (remaining - refillMs) / timeoutMs;
        countdownRefillStep.duration = refillMs;
        countdownDrainStep.duration = remaining - refillMs;
        countdownAnimation.start();
    }

    function freezeCountdown() {
        countdownAnimation.stop();
    }

    function artOpacity() {
        if (view === "hidden" || view === "leaving" || view === "verdict" || view === "handoff")
            return 0;

        return view === "opening" ? artLitOpacity * artRevealProgress : artLitOpacity;
    }

    function enterOpening() {
        openingFromPanel = enterFromPanel;
        enterFromPanel = false;
        shapeRequested("window", openingDuration, !openingFromPanel);
        artRevealProgress = 0;
        glyphBreath = 1;
        wipeProgress = 0;
        matchFillOpacity = 1;
        capsuleCopyVisible = false;
        view = "opening";
        windowContentOpacity = 1;
        artRevealAnimation.restart();
        scheduleAdvance(openingDuration);
    }

    function enterWindow() {
        openingFromPanel = false;
        view = "window";
        windowStartedAt = Date.now();
        scheduleAdvance(windowMinimumDuration);
    }

    function enterFolding(kind) {
        freezeCountdown();
        verdictKind = kind;
        shapeRequested("capsule", foldDuration, false);
        view = "folding";
        windowContentOpacity = 0;
        capsuleCopyVisible = false;
        capsuleRevealTimer.interval = foldDuration - foldCapsuleRevealDuration;
        capsuleRevealTimer.restart();
        scheduleAdvance(foldDuration);
    }

    function enterVerdict() {
        capsuleRevealTimer.stop();
        view = "verdict";
        windowContentOpacity = 0;
        capsuleCopyVisible = true;
        wipeProgress = 0;
        matchFillOpacity = 1;
        warningFlashLevel = warningFlashBaseLevel;
        iconRevealProgress = 0;
        verdictIconScale = 0.55;
        startVerdictAnimations();

        scheduleAdvance(matchHoldDuration);
    }

    function startVerdictAnimations() {
        verdictIconAnimation.stop();
        matchWipeAnimation.stop();
        mismatchFlashAnimation.stop();
        verdictIconAnimation.restart();
        matchWipeAnimation.restart();
    }

    function enterFailed(kind) {
        const alreadyFlagged = view === "failed" && verdictKind === "mismatch" && kind === "exhausted";
        freezeCountdown();
        if (kind === "timeout")
            countdownFraction = 0;
        verdictKind = kind;
        view = "failed";
        if (kind !== "timeout" && !alreadyFlagged) {
            mismatchFlashAnimation.stop();
            warningFlashLevel = warningFlashBaseLevel;
            mismatchFlashAnimation.restart();
        }
        scheduleAdvance(kind === "mismatch" ? mismatchHoldDuration
            : polkitMode ? handoffHoldDuration : endHoldDuration);
    }

    function enterHandoff() {
        freezeCountdown();
        capsuleRevealTimer.stop();
        verdictIconAnimation.stop();
        matchWipeAnimation.stop();
        mismatchFlashAnimation.stop();
        view = "handoff";
        const notice = verdictKind === "timeout"
            ? "Fingerprint timed out · enter your password"
            : "Fingerprint not recognized · enter your password";
        handoffRequested(notice, handoffDuration);
        scheduleAdvance(handoffDuration);
    }

    function enterReopening() {
        capsuleRevealTimer.stop();
        shapeRequested("window", reopenDuration, true);
        startCountdown(false);
        view = "reopening";
        capsuleCopyVisible = false;
        windowContentOpacity = 1;
        scheduleAdvance(reopenDuration);
    }

    function enterLeaving() {
        freezeCountdown();
        capsuleRevealTimer.stop();
        verdictIconAnimation.stop();
        matchWipeAnimation.stop();
        mismatchFlashAnimation.stop();
        view = "leaving";
        windowContentOpacity = 0;
        capsuleCopyVisible = false;
        matchFillOpacity = 0;
        shapeRequested("none", leaveDuration, false);
        scheduleAdvance(leaveDuration);
    }

    function enterHidden() {
        freezeCountdown();
        const acknowledgedId = shownRequestId;
        const wasPasswordVerdict = passwordVerdict;
        view = "hidden";
        verdictKind = "";
        capsuleCopyVisible = false;
        windowContentOpacity = 0;
        if (wasPasswordVerdict)
            passwordVerdict = false;
        else
            FingerprintPromptService.acknowledge(acknowledgedId);
        startIfNeeded();
    }

    function advance() {
        const phase = FingerprintPromptService.phase;
        const reason = FingerprintPromptService.endReason;

        if (view === "hidden") {
            startIfNeeded();
        } else if (view === "opening") {
            enterWindow();
        } else if (view === "window") {
            if (phase === "idle") {
                enterLeaving();
            } else if (Date.now() - windowStartedAt < windowMinimumDuration
                       && (mismatchPending || phase === "match" || phase === "mismatch" || phase === "ended")) {
                scheduleAdvance(windowMinimumDuration - (Date.now() - windowStartedAt));
            } else if (mismatchPending && !mismatchPresented && (phase === "waiting" || phase === "mismatch")) {
                mismatchPending = false;
                mismatchPresented = true;
                enterFailed("mismatch");
            } else if (phase === "waiting" || (phase === "mismatch" && mismatchPresented)) {
                return;
            } else if (phase === "match") {
                enterFolding("match");
            } else if (phase === "mismatch") {
                mismatchPresented = true;
                enterFailed("mismatch");
            } else if (phase === "ended" && (reason === "timeout" || reason === "exhausted")) {
                enterFailed(reason);
            } else if (phase === "ended") {
                enterLeaving();
            }
        } else if (view === "folding") {
            if (passwordVerdict)
                enterVerdict();
            else if (phase === "match")
                enterVerdict();
            else if (phase === "waiting" || phase === "mismatch")
                enterReopening();
            else
                enterLeaving();
        } else if (view === "verdict") {
            if (passwordVerdict)
                enterLeaving();
            else if (phase === "waiting" || phase === "mismatch")
                enterReopening();
            else
                enterLeaving();
        } else if (view === "failed") {
            if (phase === "waiting") {
                enterWindow();
                if (!countdownAnimation.running)
                    startCountdown(true);
            } else if (phase === "match") {
                enterFolding("match");
            } else if (phase === "mismatch") {
                if (verdictKind === "mismatch" && !mismatchPending)
                    return;
                mismatchPending = false;
                mismatchPresented = true;
                enterFailed("mismatch");
            } else if (phase === "ended" && (reason === "timeout" || reason === "exhausted")
                       && verdictKind !== reason) {
                enterFailed(reason);
            } else {
                if (polkitMode && PolkitService.active
                        && (verdictKind === "exhausted" || verdictKind === "timeout"))
                    enterHandoff();
                else
                    enterLeaving();
            }
        } else if (view === "handoff") {
            enterHidden();
        } else if (view === "reopening") {
            enterWindow();
        } else if (view === "leaving") {
            enterHidden();
        }
    }

    Connections {
        target: FingerprintPromptService

        function onPhaseChanged() {
            if (fingerprintPrompt.passwordVerdict)
                return;
            if (FingerprintPromptService.phase === "mismatch")
                fingerprintPrompt.mismatchPending = true;

            if (FingerprintPromptService.phase !== "waiting")
                fingerprintPrompt.freezeCountdown();

            if (fingerprintPrompt.view === "hidden") {
                fingerprintPrompt.startIfNeeded();
                return;
            }

            if (FingerprintPromptService.phase === "waiting") {
                fingerprintPrompt.mismatchPresented = false;
                if (fingerprintPrompt.view === "window" && !fingerprintPrompt.mismatchPending)
                    fingerprintPrompt.startCountdown(true);
            }

            if (fingerprintPrompt.view === "window" && FingerprintPromptService.phase !== "waiting") {
                const remaining = fingerprintPrompt.windowMinimumDuration
                    - (Date.now() - fingerprintPrompt.windowStartedAt);
                fingerprintPrompt.scheduleAdvance(remaining > 0 ? remaining : fingerprintPrompt.nextTickDuration);
            }

            if (fingerprintPrompt.view === "failed") {
                if (FingerprintPromptService.phase === "waiting") {
                    // The reader is live again; the failure line stays for its hold.
                    fingerprintPrompt.startCountdown(true);
                    if (!sequenceTimer.running)
                        fingerprintPrompt.scheduleAdvance(fingerprintPrompt.nextTickDuration);
                } else {
                    fingerprintPrompt.scheduleAdvance(fingerprintPrompt.nextTickDuration);
                }
            }
        }

        function onRequestIdChanged() {
            if (fingerprintPrompt.passwordVerdict)
                return;
            if (PolkitService.message.length > 0)
                fingerprintPrompt.polkitMessage = PolkitService.message;
            if (fingerprintPrompt.view === "hidden") {
                fingerprintPrompt.startIfNeeded();
            } else if (fingerprintPrompt.view !== "leaving") {
                fingerprintPrompt.shownRequestId = FingerprintPromptService.requestId;
                fingerprintPrompt.mismatchPresented = false;
                fingerprintPrompt.mismatchPending = FingerprintPromptService.phase === "mismatch";
                if (fingerprintPrompt.view === "window") {
                    fingerprintPrompt.windowStartedAt = Date.now();
                    fingerprintPrompt.startCountdown(true);
                }
                else if (fingerprintPrompt.view === "opening" || fingerprintPrompt.view === "reopening")
                    fingerprintPrompt.startCountdown(false);
            }
        }
    }

    Connections {
        target: PolkitService

        function onMessageChanged() {
            if (PolkitService.message.length > 0)
                fingerprintPrompt.polkitMessage = PolkitService.message;
        }
    }

    onBlockedChanged: startIfNeeded()
    Component.onCompleted: startIfNeeded()

    Timer {
        id: sequenceTimer
        interval: fingerprintPrompt.nextTickDuration
        repeat: false
        onTriggered: fingerprintPrompt.advance()
    }

    Timer {
        id: capsuleRevealTimer
        interval: fingerprintPrompt.nextTickDuration
        repeat: false
        onTriggered: fingerprintPrompt.capsuleCopyVisible = true
    }

    SequentialAnimation {
        id: artRevealAnimation

        PauseAnimation { duration: fingerprintPrompt.artRevealDelay }
        NumberAnimation {
            target: fingerprintPrompt
            property: "artRevealProgress"
            to: 1
            duration: fingerprintPrompt.artRevealDuration
            easing.type: Tokens.easeStandard
        }
    }

    SequentialAnimation {
        id: matchWipeAnimation

        NumberAnimation {
            target: fingerprintPrompt
            property: "wipeProgress"
            from: 0
            to: 1
            duration: fingerprintPrompt.matchWipeDuration
            easing.type: Tokens.easeStandard
        }
    }

    SequentialAnimation {
        id: verdictIconAnimation

        PauseAnimation { duration: fingerprintPrompt.verdictIconDelay }
        ParallelAnimation {
            NumberAnimation {
                target: fingerprintPrompt
                property: "iconRevealProgress"
                to: 1
                duration: fingerprintPrompt.verdictIconDuration
                easing.type: Tokens.easeStandard
            }
            NumberAnimation {
                target: fingerprintPrompt
                property: "verdictIconScale"
                to: 1
                duration: fingerprintPrompt.verdictIconScaleDuration
                easing.type: Tokens.easeEmphasis
                easing.overshoot: Tokens.overshootBar
            }
        }
    }

    SequentialAnimation {
        id: mismatchFlashAnimation

        NumberAnimation { target: fingerprintPrompt; property: "warningFlashLevel"; to: fingerprintPrompt.warningFlashPeakLevel; duration: fingerprintPrompt.mismatchFlashDuration / 4; easing.type: Tokens.easeInOut }
        NumberAnimation { target: fingerprintPrompt; property: "warningFlashLevel"; to: fingerprintPrompt.warningFlashLowLevel; duration: fingerprintPrompt.mismatchFlashDuration / 4; easing.type: Tokens.easeInOut }
        NumberAnimation { target: fingerprintPrompt; property: "warningFlashLevel"; to: fingerprintPrompt.warningFlashPeakLevel; duration: fingerprintPrompt.mismatchFlashDuration / 4; easing.type: Tokens.easeInOut }
        NumberAnimation { target: fingerprintPrompt; property: "warningFlashLevel"; to: fingerprintPrompt.warningFlashBaseLevel; duration: fingerprintPrompt.mismatchFlashDuration / 4; easing.type: Tokens.easeInOut }
    }

    SequentialAnimation {
        running: fingerprintPrompt.view === "window" && FingerprintPromptService.phase === "waiting"
        loops: Animation.Infinite
        NumberAnimation {
            target: fingerprintPrompt
            property: "glyphBreath"
            to: fingerprintPrompt.breathScale
            duration: FingerprintPromptService.trusted
                ? fingerprintPrompt.normalBreathDuration : fingerprintPrompt.unknownBreathDuration
            easing.type: Tokens.easeInOut
        }
        NumberAnimation {
            target: fingerprintPrompt
            property: "glyphBreath"
            to: 1
            duration: FingerprintPromptService.trusted
                ? fingerprintPrompt.normalBreathDuration : fingerprintPrompt.unknownBreathDuration
            easing.type: Tokens.easeInOut
        }
    }

    SequentialAnimation {
        running: fingerprintPrompt.view === "window" && FingerprintPromptService.phase === "waiting"
            && !FingerprintPromptService.trusted
        loops: Animation.Infinite
        NumberAnimation {
            target: fingerprintPrompt
            property: "unknownPulseLevel"
            to: 1
            duration: fingerprintPrompt.unknownPulseDuration / 2
            easing.type: Tokens.easeInOut
        }
        NumberAnimation {
            target: fingerprintPrompt
            property: "unknownPulseLevel"
            to: 0
            duration: fingerprintPrompt.unknownPulseDuration / 2
            easing.type: Tokens.easeInOut
        }
    }

    Item {
        id: wipeLayer

        anchors.fill: parent
        visible: fingerprintPrompt.verdictKind === "match"
            && (fingerprintPrompt.view === "verdict" || fingerprintPrompt.view === "leaving")
        layer.enabled: true
        layer.effect: OpacityMask { maskSource: capsuleMask }

        Rectangle {
            width: wipeLayer.width * fingerprintPrompt.wipeProgress
            height: wipeLayer.height
            color: Qt.rgba(fingerprintPrompt.successColor.r, fingerprintPrompt.successColor.g,
                           fingerprintPrompt.successColor.b,
                           fingerprintPrompt.wipeAlpha * fingerprintPrompt.matchFillOpacity)
        }
    }

    Behavior on windowContentOpacity {
        SequentialAnimation {
            PauseAnimation {
                duration: fingerprintPrompt.view === "opening"
                    ? fingerprintPrompt.openingFromPanel ? fingerprintPrompt.panelExitDuration : fingerprintPrompt.headerExitDuration
                    : fingerprintPrompt.view === "reopening"
                        ? fingerprintPrompt.reopenDuration - fingerprintPrompt.contentHandoffDuration : 0
            }
            NumberAnimation {
                duration: fingerprintPrompt.view === "opening"
                    ? fingerprintPrompt.textFadeDuration : fingerprintPrompt.contentHandoffDuration
                easing.type: Tokens.easeStandard
            }
        }
    }

    Behavior on matchFillOpacity {
        NumberAnimation {
            duration: fingerprintPrompt.view === "leaving" ? fingerprintPrompt.leaveDuration : 0
            easing.type: Tokens.easeStandard
        }
    }

    Rectangle {
        id: capsuleMask

        anchors.fill: parent
        radius: fingerprintPrompt.capsuleRadius
        color: "white"
        visible: false
        layer.enabled: true
    }

    Item {
        id: artLayer

        anchors.fill: fingerprintArt
        opacity: fingerprintPrompt.windowContentOpacity

        Shape {
            anchors.fill: artLayer
            preferredRendererType: Shape.CurveRenderer
            opacity: fingerprintPrompt.artOpacity()
            Behavior on opacity {
                enabled: fingerprintPrompt.view !== "opening"
                NumberAnimation { duration: fingerprintPrompt.artFadeDuration; easing.type: Tokens.easeStandard }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(fingerprintPrompt.textColor.r, fingerprintPrompt.textColor.g,
                                     fingerprintPrompt.textColor.b, fingerprintPrompt.ringTrackAlpha)
                strokeWidth: artLayer.width * fingerprintPrompt.ringStrokeScale
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: artLayer.width / 2
                    centerY: artLayer.height / 2
                    radiusX: (artLayer.width - artLayer.width * fingerprintPrompt.ringStrokeScale) / 2
                    radiusY: (artLayer.width - artLayer.width * fingerprintPrompt.ringStrokeScale) / 2
                    startAngle: 270
                    sweepAngle: 360
                }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: fingerprintPrompt.ringColor
                strokeWidth: artLayer.width * fingerprintPrompt.ringStrokeScale
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: artLayer.width / 2
                    centerY: artLayer.height / 2
                    radiusX: (artLayer.width - artLayer.width * fingerprintPrompt.ringStrokeScale) / 2
                    radiusY: (artLayer.width - artLayer.width * fingerprintPrompt.ringStrokeScale) / 2
                    startAngle: 270
                    sweepAngle: fingerprintPrompt.countdownFraction * 360
                }
            }
        }

        Item {
            id: glyphGroup

            anchors.centerIn: parent
            width: fingerprintPrompt.glyphSize
            height: fingerprintPrompt.glyphSize
            opacity: fingerprintPrompt.artOpacity()
            scale: artLayer.width / fingerprintPrompt.windowArtSize * fingerprintPrompt.glyphBreath
                * (fingerprintPrompt.glyphRevealScale
                   + (1 - fingerprintPrompt.glyphRevealScale) * fingerprintPrompt.artRevealProgress)
            Behavior on opacity {
                enabled: fingerprintPrompt.view !== "opening"
                NumberAnimation { duration: fingerprintPrompt.artFadeDuration; easing.type: Tokens.easeStandard }
            }

            SvgIcon {
                anchors.verticalCenter: undefined
                anchors.centerIn: parent
                iconName: "fingerprint"
                iconSize: fingerprintPrompt.glyphSize
                iconColor: fingerprintPrompt.glyphColor
            }
        }
    }

    Item {
        id: fingerprintArt

        x: fingerprintPrompt.artWindowSized ? fingerprintPrompt.windowArtX : fingerprintPrompt.capsuleArtX
        y: fingerprintPrompt.artWindowSized ? fingerprintPrompt.windowArtY : fingerprintPrompt.capsuleArtY
        width: fingerprintPrompt.artWindowSized ? fingerprintPrompt.windowArtSize : fingerprintPrompt.capsuleArtSize
        height: width
        visible: fingerprintPrompt.active

        Behavior on x { NumberAnimation { duration: fingerprintPrompt.artTransitionDuration; easing.type: Tokens.easeStandard } }
        Behavior on y { NumberAnimation { duration: fingerprintPrompt.artTransitionDuration; easing.type: Tokens.easeStandard } }
        Behavior on width { NumberAnimation { duration: fingerprintPrompt.artTransitionDuration; easing.type: Tokens.easeStandard } }

        Shape {
            anchors.centerIn: parent
            width: fingerprintPrompt.checkMarkBoxSize
            height: fingerprintPrompt.checkMarkBoxSize
            scale: Tokens.iconLarge / fingerprintPrompt.checkMarkBoxSize * fingerprintPrompt.verdictIconScale
            opacity: fingerprintPrompt.view === "verdict" && fingerprintPrompt.verdictKind === "match"
                ? fingerprintPrompt.iconRevealProgress : 0
            ShapePath {
                strokeColor: fingerprintPrompt.capsuleColorAt(
                    fingerprintPrompt.capsuleArtX + fingerprintPrompt.capsuleArtSize / 2,
                    fingerprintPrompt.successColor)
                strokeWidth: fingerprintPrompt.checkMarkStrokeWidth
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathMove {
                    x: fingerprintPrompt.checkMarkStartX
                    y: fingerprintPrompt.checkMarkStartY
                }
                PathLine {
                    x: fingerprintPrompt.checkMarkMiddleX
                    y: fingerprintPrompt.checkMarkMiddleY
                }
                PathLine {
                    x: fingerprintPrompt.checkMarkEndX
                    y: fingerprintPrompt.checkMarkEndY
                }
            }
        }
    }

    Column {
        id: windowCopy

        x: fingerprintPrompt.windowCopyLeft
            + (fingerprintPrompt.windowContentVisible ? 0 : fingerprintPrompt.windowCopySlideOffset)
        width: Math.max(0, parent.width - fingerprintPrompt.windowCopyLeft - fingerprintPrompt.windowCopyRight
                        - (fingerprintPrompt.windowContentVisible ? 0 : fingerprintPrompt.windowCopySlideOffset))
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space1
        opacity: fingerprintPrompt.windowContentOpacity
        visible: fingerprintPrompt.view !== "handoff"
        Behavior on x { NumberAnimation { duration: fingerprintPrompt.textMoveDuration; easing.type: Tokens.easeStandard } }

        Text {
            width: windowCopy.width
            text: "Authentication required"
            visible: fingerprintPrompt.polkitMode
            color: fingerprintPrompt.textColor
            font.family: fingerprintPrompt.titleFamily
            font.pixelSize: Tokens.textBody
            font.weight: Tokens.weightTitle
            elide: Text.ElideRight
        }

        Text {
            width: windowCopy.width
            text: fingerprintPrompt.polkitMessage
            visible: fingerprintPrompt.polkitMode
            textFormat: Text.PlainText
            color: fingerprintPrompt.mutedTextColor
            font.family: fingerprintPrompt.textFamily
            font.pixelSize: Tokens.textSmall
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Text {
            width: windowCopy.width
            text: "Unknown requester"
            visible: !fingerprintPrompt.polkitMode && !FingerprintPromptService.trusted
            color: fingerprintPrompt.warningColor
            font.family: fingerprintPrompt.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightTitle
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 0.6
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        Text {
            width: windowCopy.width
            text: FingerprintPromptService.command
            visible: !fingerprintPrompt.polkitMode && (FingerprintPromptService.trusted || FingerprintPromptService.command.length > 0)
            color: fingerprintPrompt.textColor
            font.family: fingerprintPrompt.monoFamily
            font.pixelSize: Tokens.textBody
            font.weight: Tokens.weightEmphasis
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        Text {
            width: windowCopy.width
            text: FingerprintPromptService.origin
            visible: !fingerprintPrompt.polkitMode && FingerprintPromptService.origin.length > 0
            color: fingerprintPrompt.mutedTextColor
            font.family: fingerprintPrompt.monoFamily
            font.pixelSize: Tokens.textCaption
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        Text {
            width: windowCopy.width
            text: fingerprintPrompt.view === "failed" ? fingerprintPrompt.failureText : fingerprintPrompt.hintText !== "" ? fingerprintPrompt.hintText : "Touch the power button"
            color: !FingerprintPromptService.trusted || fingerprintPrompt.failureWarning ? fingerprintPrompt.warningColor
                : fingerprintPrompt.view === "failed" || fingerprintPrompt.hintText !== "" ? fingerprintPrompt.textColor : fingerprintPrompt.mutedTextColor
            font.family: fingerprintPrompt.textFamily
            font.pixelSize: Tokens.textSmall
            topPadding: Tokens.space0
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }

    Column {
        id: capsuleCopy

        x: fingerprintPrompt.capsuleCopyLeft
            + (fingerprintPrompt.capsuleCopyVisible ? 0 : fingerprintPrompt.capsuleCopySlideOffset)
        width: Math.max(0, parent.width - fingerprintPrompt.capsuleCopyLeft - fingerprintPrompt.capsuleCopyRight)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space0
        opacity: fingerprintPrompt.capsuleCopyVisible ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: fingerprintPrompt.view === "folding" ? fingerprintPrompt.foldCapsuleRevealDuration
                    : fingerprintPrompt.view === "leaving" ? fingerprintPrompt.leaveCopyFadeDuration
                    : fingerprintPrompt.view === "reopening" ? fingerprintPrompt.contentHandoffDuration
                    : fingerprintPrompt.textFadeDuration
                easing.type: Tokens.easeStandard
            }
        }
        Behavior on x { NumberAnimation { duration: fingerprintPrompt.textMoveDuration; easing.type: Tokens.easeEmphasis; easing.overshoot: Tokens.overshootBar } }

        Text {
            width: capsuleCopy.width
            text: fingerprintPrompt.polkitMode
                ? (fingerprintPrompt.polkitMessage.length > 0 ? fingerprintPrompt.polkitMessage : "Authentication required")
                : FingerprintPromptService.command
            color: fingerprintPrompt.capsuleColorAt(fingerprintPrompt.capsuleCopyLeft,
                                                      fingerprintPrompt.textColor)
            font.family: fingerprintPrompt.polkitMode ? fingerprintPrompt.textFamily : fingerprintPrompt.monoFamily
            font.pixelSize: Tokens.textBody
            font.weight: Tokens.weightEmphasis
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        Text {
            width: capsuleCopy.width
            text: fingerprintPrompt.verdictSubtitle
            color: fingerprintPrompt.capsuleColorAt(fingerprintPrompt.capsuleCopyLeft,
                                                      fingerprintPrompt.textColor)
            font.family: fingerprintPrompt.textFamily
            font.pixelSize: Tokens.textCaption
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }

    readonly property string verdictSubtitle: verdictKind === "match"
        ? (polkitMode ? "Verified" : FingerprintPromptService.origin.length > 0 ? "Verified · " + FingerprintPromptService.origin : "Verified") : ""

    MouseArea {
        anchors.right: parent.right
        anchors.rightMargin: fingerprintPrompt.closeButtonInset
        anchors.top: parent.top
        anchors.topMargin: fingerprintPrompt.closeButtonInset
        width: Tokens.controlSmall
        height: Tokens.controlSmall
        visible: fingerprintPrompt.active && fingerprintPrompt.view !== "handoff"
        enabled: fingerprintPrompt.active && fingerprintPrompt.view !== "leaving" && fingerprintPrompt.view !== "handoff"
        opacity: fingerprintPrompt.view === "leaving" ? 0 : 1
        onClicked: fingerprintPrompt.polkitMode ? PolkitService.cancel() : FingerprintPromptService.cancel()

        Behavior on opacity { NumberAnimation { duration: fingerprintPrompt.closeFadeDuration; easing.type: Tokens.easeStandard } }

        SvgIcon {
            anchors.verticalCenter: undefined
            anchors.centerIn: parent
            iconName: "x"
            iconSize: Tokens.iconSmall
            iconColor: fingerprintPrompt.mutedTextColor
        }
    }
}

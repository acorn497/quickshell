import QtQuick
import Quickshell
import Quickshell.Hyprland

PopupWindow {
    id: toast

    property var anchorWindow
    property color backgroundColor: "#E6333F36"
    property color borderColor: "#42FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color accentColor: "#8FEA63"
    property color activeFillColor: "#52D8E7B0"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property int textSize: Tokens.textBodyLarge
    property int barRadius: Tokens.radiusBar
    property int bottomMargin: 108
    property int stackSpacing: Tokens.space3
    property bool systemNotificationVisible: false
    property int systemNotificationHeight: 48

    property string mode: "input"
    property string inputMethodId: "keyboard-us"
    property string subtitleText: ""
    property real level: 0
    property real brightnessLevel: 0
    property bool muted: false
    property bool shown: false
    property real cardOpacity: 0
    property real cardScale: Tokens.scaleModalEnter

    readonly property real targetBottomMargin: systemNotificationVisible ? bottomMargin + systemNotificationHeight + stackSpacing : bottomMargin
    property real animatedBottomMargin: targetBottomMargin
    readonly property string languageName: inputMethodId === "hangul" ? "Korean" : inputMethodId === "keyboard-us" ? "English" : inputMethodId.replace(/^keyboard-/, "").replace(/[-_]/g, " ")
    readonly property string volumeIconName: AudioIcons.forLevel(level, muted)
    readonly property string iconName: mode === "input" ? "keyboard" : mode === "brightness" ? "sun" : mode === "workspace" ? "layout-grid" : volumeIconName
    readonly property string valueText: mode === "input" ? languageName : mode === "workspace" ? "Switched to workspace " + workspaceTo : muted ? "Muted" : Math.round(level * 100) + "%"
    readonly property real displayedLevel: muted ? 0 : Math.max(0, Math.min(1, level))
    readonly property bool hasSubtitle: mode === "input" && subtitleText.length > 0
    readonly property int contentPadding: Tokens.space2
    readonly property int contentSpacing: Tokens.space2
    readonly property int desiredWidth: contentPadding + 24 + contentSpacing + Math.ceil(inputLabels.implicitWidth) + contentPadding
    readonly property int inputToastHeight: Math.max(38, Math.ceil(inputLabels.implicitHeight) + contentPadding * 2)

    property int workspaceFrom: 1
    property int workspaceTo: 1
    // 0-based slot indices of the pill's two ends; the pill spans min..max.
    property real pillHead: 0
    property real pillTail: 0
    // Slot holding the wide dot's extra width. Fractional while it moves, so
    // the extra is shared between two neighbours and the row slides instead
    // of jumping.
    property real pillWide: 0
    readonly property int dotSize: Tokens.space1 + Tokens.space0
    // One tight gap everywhere; the current dot is wider instead of the gaps
    // around it, so it pushes its neighbours over rather than overlapping.
    readonly property int dotGap: Tokens.space1
    readonly property int dotWideExtra: Tokens.space3
    readonly property int dotsWidth: dotSize * 10 + dotGap * 9 + dotWideExtra

    function dotExtra(i) {
        return dotWideExtra * Math.max(0, 1 - Math.abs(i - pillWide));
    }

    function dotLeft(i) {
        let x = i * (dotSize + dotGap);
        for (let j = 0; j < i; j++)
            x += dotExtra(j);
        return x;
    }

    function dotRight(i) {
        return dotLeft(i) + dotSize + dotExtra(i);
    }

    // Pill ends are fractional slot indices; interpolate between slot edges.
    function dotEdge(t, rightEdge) {
        const a = Math.floor(t);
        const b = Math.ceil(t);
        const from = rightEdge ? dotRight(a) : dotLeft(a);
        const to = rightEdge ? dotRight(b) : dotLeft(b);
        return from + (to - from) * (t - a);
    }
    readonly property int workspaceWidth: contentPadding + 24 + contentSpacing + dotsWidth + Tokens.padRow + Math.ceil(levelLabel.implicitWidth) + contentPadding

    function reveal() {
        const alreadyVisible = shown && cardOpacity > 0;
        hideTimer.stop();
        fadeOutAnimation.stop();
        introAnimation.stop();
        shown = true;
        if (alreadyVisible) {
            cardOpacity = 1;
            cardScale = 1;
            hideTimer.restart();
            return;
        }
        cardOpacity = 0;
        cardScale = Tokens.scaleModalEnter;
        introAnimation.start();
    }

    function showInputMethod(id) {
        const nextId = id ? id.trim() : "";
        if (nextId.length === 0)
            return;

        workspacePillAnimation.stop();
        mode = "input";
        subtitleText = "";
        inputMethodId = nextId;
        reveal();
    }

    function showAutomaticInputMethod(id) {
        const nextId = id ? id.trim() : "";
        if (nextId.length === 0)
            return;

        workspacePillAnimation.stop();
        mode = "input";
        subtitleText = "Automatically changed input language.";
        inputMethodId = nextId;
        reveal();
    }

    function showVolume(value, isMuted) {
        workspacePillAnimation.stop();
        mode = "volume";
        subtitleText = "";
        level = Math.max(0, Math.min(1, value));
        muted = isMuted;
        reveal();
    }

    function showBrightness(value) {
        workspacePillAnimation.stop();
        mode = "brightness";
        subtitleText = "";
        level = Math.max(0, Math.min(1, value));
        // Drives the sun's angle, and is kept separate from `level` so a
        // volume toast in between doesn't wind the icon to the volume's angle
        // behind the scenes.
        brightnessLevel = level;
        muted = false;
        reveal();
    }

    // Shows the workspace readout and runs the pill "worm" from the old slot to
    // the new one. A fresh switch waits a beat so the card is seen on the old
    // workspace first; a rapid repeat continues from wherever the pill is now.
    function showWorkspace(from, to) {
        const nextFrom = Math.max(1, Math.min(10, Math.round(from)));
        const nextTo = Math.max(1, Math.min(10, Math.round(to)));
        const wasShowingWorkspace = shown && cardOpacity > 0 && mode === "workspace";
        workspaceFrom = nextFrom;
        workspaceTo = nextTo;
        mode = "workspace";
        subtitleText = "";

        workspacePillAnimation.stop();
        const target = nextTo - 1;
        if (wasShowingWorkspace) {
            // The animation always moves pillHead first, so it has to be the end
            // nearer the destination; otherwise the stretch would cover the
            // whole span in the wrong direction.
            if (Math.abs(pillTail - target) < Math.abs(pillHead - target)) {
                const nearer = pillTail;
                pillTail = pillHead;
                pillHead = nearer;
            }
            workspacePillAnimation.pause = 0;
        } else {
            pillHead = nextFrom - 1;
            pillTail = nextFrom - 1;
            pillWide = nextFrom - 1;
            workspacePillAnimation.pause = Tokens.durMedium;
        }
        workspacePillAnimation.target = target;
        workspacePillAnimation.start();
        reveal();
    }

    anchor.window: anchorWindow
    anchor.rect.x: anchorWindow && anchorWindow.screen ? Math.round((anchorWindow.screen.width - implicitWidth) / 2) : 0
    anchor.rect.y: anchorWindow && anchorWindow.screen ? Math.round(anchorWindow.screen.height - implicitHeight - animatedBottomMargin) : 0
    implicitWidth: mode === "input" ? desiredWidth : mode === "workspace" ? workspaceWidth : 220
    implicitHeight: mode === "input" ? inputToastHeight : 38
    grabFocus: false
    color: "transparent"
    visible: shown

    // Stacking shuffle when a second toast replaces this one.
    Behavior on animatedBottomMargin {
        NumberAnimation { duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
    }

    mask: Region {
        x: 0
        y: 0
        width: toast.implicitWidth
        height: toast.implicitHeight
        radius: card.radius
    }

    HyprlandWindow.visibleMask: Region {
        x: 0
        y: 0
        width: toast.implicitWidth
        height: toast.implicitHeight
        radius: card.radius
    }

    Rectangle {
        id: card

        anchors.fill: parent
        radius: Math.max(Tokens.radiusTile, toast.barRadius - 12)
        color: toast.backgroundColor
        border.color: toast.borderColor
        border.width: Tokens.borderThick
        opacity: toast.cardOpacity
        scale: toast.cardScale

        Rectangle {
            id: iconSurface

            width: 24
            height: 24
            anchors.left: parent.left
            anchors.leftMargin: toast.contentPadding
            anchors.verticalCenter: parent.verticalCenter
            radius: Tokens.radiusChip
            color: toast.activeFillColor
            border.color: toast.softBorderColor
            border.width: Tokens.borderThin

            SvgIcon {
                id: settingIcon

                anchors.centerIn: parent
                iconName: toast.iconName
                iconColor: toast.textColor
                iconSize: Tokens.iconSmall
                visible: toast.mode !== "brightness"
            }

            // The sun is its own item rather than a rotation on settingIcon:
            // the angle has to survive the toast being reused for volume or
            // input in between, and a shared icon would either carry the tilt
            // onto those glyphs or spin back to zero while they are on screen.
            SvgIcon {
                id: brightnessIcon

                anchors.centerIn: parent
                iconName: "sun"
                iconColor: toast.textColor
                iconSize: Tokens.iconSmall
                visible: toast.mode === "brightness"
                // A full turn across the whole range, so the brightness keys'
                // 5% step is 18 degrees - the old level*90 mapping made it 4.5
                // and the icon read as static. Direction comes for free: up
                // turns right, down turns left.
                rotation: toast.brightnessLevel * 360
                transformOrigin: Item.Center

                Behavior on rotation {
                    NumberAnimation { duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
                }
            }
        }

        Item {
            id: content

            anchors.left: iconSurface.right
            anchors.leftMargin: toast.contentSpacing
            anchors.right: parent.right
            anchors.rightMargin: toast.contentPadding
            anchors.top: parent.top
            anchors.bottom: parent.bottom

            Column {
                id: inputLabels

                visible: toast.mode === "input"
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: toast.hasSubtitle ? Tokens.space0 : 0

                Text {
                    id: valueLabel

                    text: toast.valueText
                    color: toast.textColor
                    font.family: toast.titleFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightTitle
                }

                Text {
                    id: detailLabel

                    visible: toast.hasSubtitle
                    text: toast.subtitleText
                    color: toast.mutedTextColor
                    font.family: toast.textFamily
                    font.pixelSize: Tokens.textCaption
                }
            }

            Text {
                id: levelLabel

                visible: toast.mode !== "input"
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                text: toast.valueText
                color: toast.textColor
                font.family: toast.titleFamily
                font.pixelSize: Tokens.textBody
                font.weight: Tokens.weightTitle
                verticalAlignment: Text.AlignVCenter
            }

            Item {
                id: workspaceDots

                visible: toast.mode === "workspace"
                width: toast.dotsWidth
                height: toast.dotSize
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: 10

                    Rectangle {
                        x: toast.dotLeft(index)
                        anchors.verticalCenter: parent.verticalCenter
                        width: toast.dotSize + toast.dotExtra(index)
                        height: toast.dotSize
                        radius: height / 2
                        color: Qt.alpha(toast.mutedTextColor, 0.4)
                    }
                }

                Rectangle {
                    readonly property real lo: Math.min(toast.pillHead, toast.pillTail)
                    readonly property real hi: Math.max(toast.pillHead, toast.pillTail)

                    x: toast.dotEdge(lo, false)
                    width: toast.dotEdge(hi, true) - x
                    height: toast.dotSize
                    radius: height / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: toast.accentColor
                }
            }

            Rectangle {
                visible: toast.mode === "volume" || toast.mode === "brightness"
                anchors.left: parent.left
                anchors.right: levelLabel.left
                anchors.rightMargin: Tokens.padRow
                anchors.verticalCenter: parent.verticalCenter
                height: 4
                radius: 2
                color: toast.softBorderColor

                Rectangle {
                    width: parent.width * toast.displayedLevel
                    height: parent.height
                    radius: parent.radius
                    color: toast.accentColor

                    Behavior on width {
                        NumberAnimation { duration: Tokens.durMedium; easing.type: Tokens.easeStandard }
                    }
                }
            }
        }
    }

    Timer {
        id: hideTimer

        interval: 1700
        repeat: false
        onTriggered: fadeOutAnimation.start()
    }

    // The "worm": the leading end (pillHead) stretches to the target slot, then
    // the trailing end (pillTail) catches up. In that second phase the wide slot
    // (pillWide) travels with the trailing end, handing its extra width over to
    // the destination. Standalone rather than a Behavior,
    // because Qt never emits `finished` for animations owned by a Behavior.
    SequentialAnimation {
        id: workspacePillAnimation

        property int pause: 0
        property real target: 0

        PauseAnimation { duration: workspacePillAnimation.pause }
        NumberAnimation { target: toast; property: "pillHead"; to: workspacePillAnimation.target; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
        ParallelAnimation {
            NumberAnimation { target: toast; property: "pillTail"; to: workspacePillAnimation.target; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
            NumberAnimation { target: toast; property: "pillWide"; to: workspacePillAnimation.target; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
        }
    }

    // Was four hardcoded durations and a literal Easing.OutCubic, so this was
    // the one popup whose motion ignored the Animation Speed setting entirely.
    // The scale outlasts the fade on purpose: the card is up before it has
    // finished settling, which is the same read as the modals' entrance.
    ParallelAnimation {
        id: introAnimation

        NumberAnimation { target: toast; property: "cardOpacity"; to: 1; duration: Tokens.durMedium; easing.type: Tokens.easeStandard }
        NumberAnimation { target: toast; property: "cardScale"; to: 1; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
        onFinished: hideTimer.restart()
    }

    ParallelAnimation {
        id: fadeOutAnimation

        NumberAnimation { target: toast; property: "cardOpacity"; to: 0; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
        // Unlike every other popup this one renders its own exit (`visible:
        // shown`, cleared in onFinished), so the shrink is real and stays
        // shallower than the entrance rather than mirroring it.
        NumberAnimation { target: toast; property: "cardScale"; to: 0.98; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
        onFinished: {
            toast.shown = false;
            toast.subtitleText = "";
        }
    }
}

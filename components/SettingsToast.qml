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
    readonly property string iconName: mode === "input" ? "keyboard" : mode === "brightness" ? "sun" : volumeIconName
    readonly property string valueText: mode === "input" ? languageName : muted ? "Muted" : Math.round(level * 100) + "%"
    readonly property real displayedLevel: muted ? 0 : Math.max(0, Math.min(1, level))
    readonly property bool hasSubtitle: mode === "input" && subtitleText.length > 0
    readonly property int contentPadding: Tokens.space2
    readonly property int contentSpacing: Tokens.space2
    readonly property int desiredWidth: contentPadding + 24 + contentSpacing + Math.ceil(inputLabels.implicitWidth) + contentPadding
    readonly property int inputToastHeight: Math.max(38, Math.ceil(inputLabels.implicitHeight) + contentPadding * 2)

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

        mode = "input";
        subtitleText = "";
        inputMethodId = nextId;
        reveal();
    }

    function showAutomaticInputMethod(id) {
        const nextId = id ? id.trim() : "";
        if (nextId.length === 0)
            return;

        mode = "input";
        subtitleText = "Automatically changed input language.";
        inputMethodId = nextId;
        reveal();
    }

    function showVolume(value, isMuted) {
        mode = "volume";
        subtitleText = "";
        level = Math.max(0, Math.min(1, value));
        muted = isMuted;
        reveal();
    }

    function showBrightness(value) {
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

    anchor.window: anchorWindow
    anchor.rect.x: anchorWindow && anchorWindow.screen ? Math.round((anchorWindow.screen.width - implicitWidth) / 2) : 0
    anchor.rect.y: anchorWindow && anchorWindow.screen ? Math.round(anchorWindow.screen.height - implicitHeight - animatedBottomMargin) : 0
    implicitWidth: mode === "input" ? desiredWidth : 220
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

            Rectangle {
                visible: toast.mode !== "input"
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

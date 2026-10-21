import QtQuick
import QtQuick.Effects

Item {
    id: viewfinder

    property var entry: ({})
    property var wallpaperPalette: null
    property var info: ({})
    property bool favorite: false
    // Online photos only: "save" (not in the library yet) | "saving" | "saved"; "" hides the button.
    property string saveState: ""
    property bool gridVisible: false
    property string colorScheme: "dark"
    property real reveal: 0
    property color textColor: "#FFFFFF"
    property color mutedTextColor: "#B8B8B8"
    property color faintTextColor: "#737373"
    property string fontFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"

    signal favoriteToggled()
    signal saveRequested()
    // Emitted when the iris is fully closed; the board swaps the wallpaper behind it.
    signal shutterClosed()

    property real bracketInset: Tokens.viewfinderBracketInset
    property real snapOffset: 0
    // 1 = aperture fully open (blades off screen), 0 = blades closed over the whole screen.
    // Drawn by the board's WallpaperShutter, above every board layer; this item only drives it.
    property real irisOpenness: 1
    // Follows the luma with a short overshoot; nothing waits on it.
    property real displayedLuma: normalizedLuma
    Behavior on displayedLuma { NumberAnimation { duration: Tokens.durModalEnter; easing.type: Easing.OutBack } }

    // The brackets start this far nearer the screen edge and tighten into place with the reveal.
    readonly property real bracketRevealTravel: 32
    readonly property real easedReveal: 1 - Math.pow(1 - reveal, 3)

    // Each HUD group starts one stagger after the previous, all inside the viewfinder reveal.
    readonly property real hudStep: Math.min(0.3, Tokens.wallpaperBoardHudStagger / Tokens.durModalEnter)
    readonly property real hudSpan: 1 - 2 * hudStep
    readonly property real leftReveal: hudGroupReveal(0)
    readonly property real centreReveal: hudGroupReveal(1)
    readonly property real rightReveal: hudGroupReveal(2)

    readonly property int closeDuration: Math.round(Tokens.wallpaperBoardShutterDuration * 0.45)
    readonly property int holdDuration: Math.round(Tokens.wallpaperBoardShutterDuration * 0.10)
    readonly property int openDuration: Tokens.wallpaperBoardShutterDuration - closeDuration - holdDuration

    // Palette values arrive as hex strings; Item has its own `palette` in Qt 6, hence the name.
    function toColor(value, fallback) {
        return value ? Qt.darker(value, 1.0) : fallback;
    }

    function readableOn(color) {
        const channel = function(value) { return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4); };
        const luminance = 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b);
        return luminance > 0.179 ? "#101510" : "#FFFFFF";
    }

    readonly property real effectiveLuma: wallpaperPalette && wallpaperPalette.luma !== undefined ? Number(wallpaperPalette.luma) : 0
    readonly property real normalizedLuma: Math.max(0, Math.min(1, effectiveLuma / 255))
    readonly property color accent: toColor(wallpaperPalette ? wallpaperPalette.accent : "", "#FFFFFF")
    readonly property string hexAccent: wallpaperPalette && wallpaperPalette.accent ? wallpaperPalette.accent.toString().toUpperCase() : ""
    readonly property string resolvedTone: wallpaperPalette && wallpaperPalette.tone ? wallpaperPalette.tone : (effectiveLuma > 140 ? "light" : "dark")
    readonly property string displayedTheme: colorScheme === "auto" ? (resolvedTone === "light" ? "Light" : "Dark") : colorScheme.charAt(0).toUpperCase() + colorScheme.slice(1)
    readonly property color readableAccentText: readableOn(accent)
    readonly property string imageName: entry && entry.name ? entry.name.replace(/_/g, " ") : ""
    readonly property string folderName: entry && entry.folder ? entry.folder.split("/").pop() : ""
    readonly property string imageDimensions: info && info.width && info.height ? info.width + "×" + info.height : "—"
    readonly property string imageSize: entry && entry.size ? (Number(entry.size) / 1000000).toFixed(1) + " MB" : "—"

    function hudGroupReveal(i) {
        return Math.max(0, Math.min(1, (reveal - i * hudStep) / hudSpan));
    }

    function shutter() {
        bracketInset = Tokens.viewfinderBracketInset;
        snapAnimation.restart();
        irisAnimation.restart();
    }

    Item {
        id: brackets
        anchors.fill: parent
        anchors.margins: viewfinder.bracketInset - viewfinder.bracketRevealTravel * (1 - viewfinder.easedReveal) + viewfinder.snapOffset
        opacity: viewfinder.reveal

        Repeater {
            model: 4
            Rectangle {
                required property int index
                width: Tokens.viewfinderBracketArm
                height: Tokens.viewfinderBracketArm
                color: "transparent"
                border.color: "#D9FFFFFF"
                border.width: 0
                x: index === 0 || index === 2 ? 0 : parent.width - width
                y: index < 2 ? 0 : parent.height - height
                Rectangle {
                    width: parent.width
                    height: 2
                    color: "#D9FFFFFF"
                    anchors.top: parent.top
                    visible: index < 2
                }
                Rectangle {
                    width: 2
                    height: parent.height
                    color: "#D9FFFFFF"
                    anchors.left: index === 0 || index === 2 ? parent.left : undefined
                    anchors.right: index === 1 || index === 3 ? parent.right : undefined
                }
                Rectangle {
                    width: parent.width
                    height: 2
                    color: "#D9FFFFFF"
                    anchors.bottom: parent.bottom
                    visible: index >= 2
                }
            }
        }

        // Each dark companion sits 1px down-right of its white line so it shows on bright images.
        Item {
            width: 16
            height: 16
            anchors.centerIn: parent
            Rectangle { width: 16; height: 1; y: 8; color: "#59000000" }
            Rectangle { width: 1; height: 16; x: 8; color: "#59000000" }
            Rectangle { width: 16; height: 1; y: 7; color: "#B8FFFFFF" }
            Rectangle { width: 1; height: 16; x: 7; color: "#B8FFFFFF" }
        }
    }

    Item {
        anchors.fill: parent
        opacity: viewfinder.reveal && viewfinder.gridVisible ? 1 : 0
        visible: opacity > 0
        Repeater {
            model: 8
            Rectangle {
                required property int index
                readonly property bool vertical: index % 2 === 0
                readonly property bool companion: index < 4
                readonly property real linePos: (index % 4) < 2 ? 1 / 3 : 2 / 3
                color: companion ? "#59000000" : "#73FFFFFF"
                width: vertical ? 1 : parent.width
                height: vertical ? parent.height : 1
                x: vertical ? parent.width * linePos + (companion ? 1 : 0) : 0
                y: vertical ? 0 : parent.height * linePos + (companion ? 1 : 0)
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Tokens.viewfinderScrimHeight
        opacity: viewfinder.reveal
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#00000000" }
            GradientStop { position: 1.0; color: "#9E000000" }
        }
    }

    Item {
        id: hud
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Tokens.viewfinderBracketInset + Tokens.space6
        anchors.rightMargin: Tokens.viewfinderBracketInset + Tokens.space6
        anchors.bottomMargin: Tokens.viewfinderBracketInset + Tokens.space4
        height: Math.max(leftGroup.implicitHeight, paletteGroup.implicitHeight, rightGroup.implicitHeight)
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#8C000000"
            shadowBlur: 0.3
            shadowVerticalOffset: 1
        }

        Column {
            id: leftGroup
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            // Text widths are read from implicitWidth to keep the width from feeding back into the labels.
            width: Math.min(Math.max(imageNameLabel.implicitWidth, imageMetaLabel.implicitWidth), hud.width * 0.3)
            spacing: Tokens.space2
            opacity: viewfinder.leftReveal
            transform: Translate { y: Tokens.space2 * (1 - viewfinder.leftReveal) }
            Text { id: imageNameLabel; width: parent.width; text: viewfinder.imageName; color: "white"; font.family: viewfinder.titleFamily; font.pixelSize: Tokens.textBodyLarge; font.weight: Font.Medium; elide: Text.ElideRight }
            Text { id: imageMetaLabel; width: parent.width; text: viewfinder.imageDimensions + " · " + viewfinder.imageSize + " · " + viewfinder.folderName; color: "#73FFFFFF"; font.family: viewfinder.fontFamily; font.pixelSize: Tokens.textSmall; elide: Text.ElideRight }
        }

        Row {
            id: paletteGroup
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.space2
            spacing: Tokens.space1
            opacity: viewfinder.centreReveal
            transform: Translate { y: Tokens.space2 * (1 - viewfinder.centreReveal) }
            Repeater {
                model: viewfinder.wallpaperPalette
                    ? [viewfinder.toColor(viewfinder.wallpaperPalette.accent, "transparent"), viewfinder.toColor(viewfinder.wallpaperPalette.secondary, "transparent"), viewfinder.toColor(viewfinder.wallpaperPalette.tertiary, "transparent"), viewfinder.toColor(viewfinder.wallpaperPalette.neutral, "transparent"), viewfinder.toColor(viewfinder.wallpaperPalette.surface, "transparent")]
                    : []
                Rectangle {
                    id: swatch
                    required property var modelData
                    required property int index
                    property real pop: 0.6
                    width: 14; height: 14; radius: 3; color: modelData; border.width: 1; border.color: "#30FFFFFF"
                    transform: Scale { origin.x: swatch.width / 2; origin.y: swatch.height / 2; xScale: swatch.pop; yScale: swatch.pop }
                    // The Repeater rebuilds its delegates whenever the palette changes, so each new palette pops in here.
                    Component.onCompleted: popIn.restart()
                    SequentialAnimation {
                        id: popIn
                        PauseAnimation { duration: swatch.index * Tokens.wallpaperBoardHudStagger }
                        NumberAnimation { target: swatch; property: "pop"; from: 0.6; to: 1; duration: Tokens.durModalEnter; easing.type: Easing.OutBack }
                    }
                }
            }
            Text {
                visible: !viewfinder.wallpaperPalette
                text: "Sampling…"
                color: "#B3FFFFFF"
                font.family: viewfinder.fontFamily
                font.pixelSize: Tokens.textSmall
            }
            Text { text: "Accent"; color: "#B3FFFFFF"; font.family: viewfinder.fontFamily; font.pixelSize: Tokens.textSmall; anchors.verticalCenter: parent.verticalCenter; leftPadding: Tokens.space2 }
            Rectangle {
                width: 14; height: 14; radius: 3; color: viewfinder.accent; anchors.verticalCenter: parent.verticalCenter
                Rectangle { anchors.centerIn: parent; width: 5; height: 5; radius: width / 2; color: viewfinder.readableAccentText }
            }
            Text { text: viewfinder.hexAccent; color: "#B3FFFFFF"; font.family: viewfinder.fontFamily; font.pixelSize: Tokens.textSmall; anchors.verticalCenter: parent.verticalCenter }
            Text { text: viewfinder.wallpaperPalette && viewfinder.wallpaperPalette.contrast !== undefined ? Number(viewfinder.wallpaperPalette.contrast).toFixed(2) + ":1" : "—"; color: "#73FFFFFF"; font.family: viewfinder.fontFamily; font.pixelSize: Tokens.textCaption; anchors.verticalCenter: parent.verticalCenter; leftPadding: Tokens.space1 }
        }

        Row {
            id: rightGroup
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            spacing: Tokens.space4
            opacity: viewfinder.rightReveal
            transform: Translate { y: Tokens.space2 * (1 - viewfinder.rightReveal) }

            Column {
                id: toneColumn
                width: 160
                spacing: Tokens.space1
                Rectangle {
                    width: parent.width; height: 9; radius: 8
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "#25303A" }
                        GradientStop { position: 0.5; color: "#889294" }
                        GradientStop { position: 1; color: "#F4EEE0" }
                    }
                    Repeater {
                        model: 9
                        Rectangle { required property int index; width: 1; height: parent.height; x: parent.width * index / 8; color: "#55FFFFFF" }
                    }
                    Rectangle { x: parent.width * viewfinder.displayedLuma - width / 2; y: -4; width: 4; height: 17; radius: 2; color: viewfinder.accent; border.width: 1; border.color: "white" }
                }
                Row {
                    width: parent.width
                    Text { width: parent.width / 2; text: "Dark"; color: "#73FFFFFF"; font.family: viewfinder.fontFamily; font.pixelSize: Tokens.textCaption }
                    Text { width: parent.width / 2; text: "Light"; color: "#73FFFFFF"; font.family: viewfinder.fontFamily; font.pixelSize: Tokens.textCaption; horizontalAlignment: Text.AlignRight }
                }
                Text { text: "Theme · " + viewfinder.displayedTheme; color: "#B3FFFFFF"; font.family: viewfinder.fontFamily; font.pixelSize: Tokens.textSmall }
            }

            Item { width: Tokens.space3; height: 1 }

            Item {
                visible: viewfinder.saveState.length > 0
                width: Tokens.controlLarge
                height: toneColumn.height
                Item {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Tokens.space1
                    width: Tokens.controlLarge
                    height: Tokens.controlLarge
                    Rectangle { anchors.fill: parent; radius: width / 2; color: "#1FFFFFFF"; border.width: 1; border.color: "#33FFFFFF" }
                    SvgIcon {
                        id: saveIcon
                        anchors.centerIn: parent
                        iconName: viewfinder.saveState === "saved" ? "badge-check" : "download"
                        iconSize: Tokens.iconMedium
                        iconColor: viewfinder.saveState === "saved" ? viewfinder.accent : "#B3FFFFFF"
                        SequentialAnimation on opacity {
                            running: viewfinder.saveState === "saving"
                            loops: Animation.Infinite
                            alwaysRunToEnd: true
                            NumberAnimation { to: 0.35; duration: 450; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 450; easing.type: Easing.InOutSine }
                        }
                    }
                    MouseArea { anchors.fill: parent; enabled: viewfinder.saveState === "save"; onClicked: viewfinder.saveRequested() }
                    Accessible.name: viewfinder.saveState === "saved" ? "Saved to library" : "Save to library"
                    Accessible.role: Accessible.Button
                }
            }

            // Row children cannot take anchors, so the button's bottom edge is aligned inside a
            // wrapper as tall as the tone column, which is top-aligned by the Row.
            Item {
                width: Tokens.controlLarge
                height: toneColumn.height
                Item {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Tokens.space1
                    width: Tokens.controlLarge
                    height: Tokens.controlLarge
                    Rectangle { anchors.fill: parent; radius: width / 2; color: "#1FFFFFFF"; border.width: 1; border.color: "#33FFFFFF" }
                    SvgIcon { anchors.centerIn: parent; iconName: viewfinder.favorite ? "star-filled" : "star"; iconSize: Tokens.iconMedium; iconColor: viewfinder.favorite ? viewfinder.accent : "#B3FFFFFF" }
                    MouseArea { anchors.fill: parent; onClicked: viewfinder.favoriteToggled() }
                    Accessible.name: viewfinder.favorite ? "Remove favorite" : "Add favorite"
                    Accessible.role: Accessible.Button
                }
            }
        }
    }

    NumberAnimation { id: snapAnimation; target: viewfinder; property: "snapOffset"; from: 0; to: 10; duration: 60; easing.type: Easing.OutCubic; onFinished: snapReturn.restart() }
    NumberAnimation { id: snapReturn; target: viewfinder; property: "snapOffset"; from: 10; to: 0; duration: 60; easing.type: Easing.OutCubic }

    SequentialAnimation {
        id: irisAnimation
        NumberAnimation { target: viewfinder; property: "irisOpenness"; to: 0; duration: viewfinder.closeDuration; easing.type: Easing.InCubic }
        ScriptAction { script: viewfinder.shutterClosed() }
        PauseAnimation { duration: viewfinder.holdDuration }
        NumberAnimation { target: viewfinder; property: "irisOpenness"; to: 1; duration: viewfinder.openDuration; easing.type: Easing.OutCubic }
    }

}

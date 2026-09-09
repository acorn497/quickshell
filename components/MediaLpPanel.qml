import QtQuick
import Qt5Compat.GraphicalEffects

// Now-playing card for the control center's centre column: a wide, short
// rounded viewport clips a much larger spinning vinyl disc so only a middle
// band of it is visible (the disc's diameter tracks the viewport's *width*,
// which is far greater than its height). Album art rides the disc as its
// label and spins with it. Encapsulates what ControlCenter.qml used to lay
// out as three separate siblings (title/artist text, transport row,
// progress row), plus its own "NOW PLAYING" section label and Spotify/All
// target selector as a top strip - callers only supply `player`, the theme
// colors below, and `playerTargetMode` (the target itself lives in
// PlayerTargetService; this only reports the click through
// `playerTargetToggled`).
Item {
    id: mediaLpPanel

    property var player: null
    property color textColor
    property color mutedTextColor
    property color accentColor
    property color softBorderColor
    property color cardColor
    property string textFamily
    property string playerTargetMode: ""

    signal playerTargetToggled()

    readonly property bool hasTrack: player !== null && player !== undefined && player.trackTitle && player.trackTitle.length > 0
    readonly property bool isPlaying: hasTrack && player.isPlaying
    readonly property real progress: hasTrack && player.lengthSupported && player.length > 0 ? Math.max(0, Math.min(1, player.position / player.length)) : 0

    function formatSeconds(value) {
        if (!isFinite(value) || value < 0)
            return "0:00";

        const total = Math.floor(value);
        const minutes = Math.floor(total / 60);
        const seconds = total % 60;
        return minutes + ":" + String(seconds).padStart(2, "0");
    }

    // ---- Sizing constants with no Tokens.* home ------------------------------
    // Floor, not the actual height: the caller stretches this to its column's
    // baseline and the extra simply uncrops more of the disc band, since the
    // content inside is anchored to the viewport's top and bottom edges rather
    // than stacked. 128 is the smallest that still fits the header strip, the
    // title block and the transport/progress rows without them colliding.
    readonly property int viewportHeight: 128
    // Disc diameter vs. viewport *width* - kept under 1 so a sliver of card
    // shows at the left/right corners while the top/bottom are clipped away
    // entirely (viewportHeight is much smaller than the resulting diameter).
    readonly property real discDiameterRatio: 0.88
    // Album-art "label" vs. disc diameter, sized like a real 45rpm centre label.
    readonly property real artDiameterRatio: 0.42
    // Seconds per revolution at this size - slow enough to read as a
    // record player, fast enough that the motion is obviously not static.
    readonly property int revolutionMs: 8000

    implicitHeight: viewportHeight

    readonly property int discDiameter: Math.round(width * discDiameterRatio)
    readonly property int artDiameter: Math.round(discDiameter * artDiameterRatio)

    // Vinyl black. Also what rides *inside* the primary transport button,
    // which is filled with textColor - the two are the only high-contrast
    // pair in this widget, so they share one constant.
    readonly property color discColor: "#171918"

    Rectangle {
        id: viewport

        // `clip: true` clips children to the item's bounding RECT, not to
        // the rounded corners - a full-bleed child (the scrim below) would
        // paint square corners over the round edge and over any border
        // drawn on this Rectangle itself. Fixed by insetting the scrim past
        // the border and by drawing the visible stroke as a separate
        // top-most child (borderStroke) instead of via this Rectangle's own
        // border.color, which is why border.color is left transparent here
        // while border.width stays set (the scrim's inset amount).
        anchors.fill: parent
        radius: Tokens.radiusCard
        clip: true
        color: mediaLpPanel.cardColor
        border.width: Tokens.borderThin
        border.color: "transparent"

        // ---- Spinning disc backdrop ------------------------------------------
        Item {
            id: disc

            width: mediaLpPanel.discDiameter
            height: mediaLpPanel.discDiameter
            anchors.centerIn: parent
            transformOrigin: Item.Center

            // Body + concentric grooves painted directly as flat Rectangles
            // (same vocabulary as MediaVinyl.qml's 30px disc, just scaled up) -
            // cheap to rotate since Item.rotation is a scenegraph transform,
            // not a re-rasterize, so plain shapes cost nothing extra per frame.
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: mediaLpPanel.discColor
                border.width: Tokens.borderThin
                border.color: "#70FFFFFF"
            }

            Repeater {
                model: [0.92, 0.8, 0.68, 0.56]

                Rectangle {
                    required property real modelData

                    anchors.centerIn: parent
                    width: Math.round(disc.width * modelData)
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: Tokens.borderThin
                    border.color: "#20FFFFFF"
                }
            }

            // Album art masked to a circle for the record label. This is the
            // one genuinely expensive node here (remote image + shader mask,
            // repainted every rotated frame), so it's the only thing kept to a
            // single OpacityMask - no extra layer.enabled wrapping it, and
            // sourceSize is capped near its display size instead of decoding
            // Spotify's full-resolution art.
            Image {
                id: albumArt

                anchors.centerIn: parent
                width: mediaLpPanel.artDiameter
                height: mediaLpPanel.artDiameter
                source: mediaLpPanel.hasTrack ? mediaLpPanel.player.trackArtUrl : ""
                sourceSize.width: mediaLpPanel.artDiameter * 2
                sourceSize.height: mediaLpPanel.artDiameter * 2
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                visible: false
            }

            Rectangle {
                id: albumMask

                anchors.centerIn: parent
                width: mediaLpPanel.artDiameter
                height: mediaLpPanel.artDiameter
                radius: width / 2
                visible: false
            }

            OpacityMask {
                anchors.centerIn: parent
                width: mediaLpPanel.artDiameter
                height: mediaLpPanel.artDiameter
                source: albumArt
                maskSource: albumMask
                cached: false
            }

            Rectangle {
                anchors.centerIn: parent
                width: Math.round(disc.width * 0.032)
                height: width
                radius: width / 2
                color: mediaLpPanel.discColor
                border.width: Tokens.borderThin
                border.color: "#A0FFFFFF"
            }

            // Continuous rotation that survives pause/resume. MediaVinyl.qml's
            // `RotationAnimator on rotation { from: 0; to: 360; running: playing }`
            // re-evaluates `from: 0` every time `running` flips true, snapping
            // the disc back to 0deg on resume. Accumulating straight into
            // `rotation` every frame instead means the angle is simply wherever
            // it was when playback paused - nothing to snap back to, and
            // nothing extra to track for "resume from here".
            FrameAnimation {
                running: mediaLpPanel.isPlaying
                onTriggered: disc.rotation = (disc.rotation + frameTime * 360 / (mediaLpPanel.revolutionMs / 1000)) % 360
            }
        }

        // Scrim: darkest along the top/bottom bands where text and controls
        // sit, lighter across the middle so the art (and its spin) stays
        // readable. Tuned by eye against bright Spotify covers in the
        // standalone harness, not a token - it's a one-off gradient shape.
        // Inset by the border width and rounded to (radius - border.width)
        // so it stays inside the border stroke instead of painting over it
        // and over the rounded corners (see the clip: true note above).
        Rectangle {
            anchors.fill: parent
            anchors.margins: viewport.border.width
            radius: viewport.radius - viewport.border.width

            gradient: Gradient {
                GradientStop { position: 0.0; color: "#B8121410" }
                GradientStop { position: 0.38; color: "#3C121410" }
                GradientStop { position: 0.62; color: "#3C121410" }
                GradientStop { position: 1.0; color: "#C0121410" }
            }
        }

        // ---- Foreground content ------------------------------------------------
        // NOW PLAYING label + Spotify/All target selector, absorbed from
        // ControlCenter.qml so both live inside the player widget itself.
        Item {
            id: headerStrip

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.space2
            height: Tokens.textSmall

            SectionLabel {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "NOW PLAYING"
                textColor: mediaLpPanel.mutedTextColor
                textFamily: mediaLpPanel.textFamily
            }

            Item {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: playerTargetRow.width
                height: playerTargetRow.height

                Row {
                    id: playerTargetRow
                    spacing: Tokens.space0

                    Text {
                        text: mediaLpPanel.playerTargetMode
                        color: mediaLpPanel.mutedTextColor
                        font.family: mediaLpPanel.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightEmphasis
                    }

                    SvgIcon {
                        iconName: "chevron-down"
                        iconSize: Tokens.iconSmall
                        iconColor: mediaLpPanel.mutedTextColor
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mediaLpPanel.playerTargetToggled()
                }
            }
        }

        Column {
            id: titleBlock

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: headerStrip.bottom
            anchors.topMargin: Tokens.space1
            anchors.leftMargin: Tokens.space2
            anchors.rightMargin: Tokens.space2
            spacing: Tokens.space0

            Text {
                width: parent.width
                text: mediaLpPanel.hasTrack ? mediaLpPanel.player.trackTitle : "Nothing playing"
                color: mediaLpPanel.textColor
                font.family: mediaLpPanel.textFamily
                font.pixelSize: Tokens.textBody
                font.weight: Tokens.weightEmphasis
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: text.length > 0
                text: mediaLpPanel.hasTrack ? mediaLpPanel.player.trackArtist : ""
                color: mediaLpPanel.mutedTextColor
                font.family: mediaLpPanel.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightBody
                elide: Text.ElideRight
            }
        }

        // Round buttons rather than the bare "⏮ Ⅱ ▶" glyphs this used to
        // draw. Those were font characters, so their size, weight and vertical
        // alignment came from whatever the family happened to ship - and the
        // hit target was the glyph's own ink, a few px wide on the pause bars.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: progressRow.top
            anchors.bottomMargin: Tokens.space1
            spacing: Tokens.space3

            TransportButton {
                iconName: "skip-back"
                enabled: mediaLpPanel.hasTrack && mediaLpPanel.player.canGoPrevious
                onActivated: mediaLpPanel.player.previous()
            }

            // The one primary here, so it inverts instead of joining the two
            // translucent secondaries: filled with textColor, dark glyph. Play
            // and pause are one control, so it stays one button that swaps its
            // icon rather than growing a second tile.
            TransportButton {
                primary: true
                iconName: mediaLpPanel.isPlaying ? "pause" : "play"
                enabled: mediaLpPanel.hasTrack && mediaLpPanel.player.canTogglePlaying
                onActivated: mediaLpPanel.player.togglePlaying()
            }

            TransportButton {
                iconName: "skip-forward"
                enabled: mediaLpPanel.hasTrack && mediaLpPanel.player.canGoNext
                onActivated: mediaLpPanel.player.next()
            }
        }

        Row {
            id: progressRow

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.space2
            spacing: Tokens.space2

            Text {
                width: 28
                text: mediaLpPanel.hasTrack ? mediaLpPanel.formatSeconds(mediaLpPanel.player.position) : "0:00"
                color: mediaLpPanel.mutedTextColor
                font.family: mediaLpPanel.textFamily
                font.pixelSize: Tokens.textCaption
            }

            Rectangle {
                id: progressTrack

                width: parent.width - 56 - parent.spacing * 2
                height: 4
                anchors.verticalCenter: parent.verticalCenter
                radius: 2
                color: mediaLpPanel.softBorderColor

                Rectangle {
                    width: progressTrack.width * mediaLpPanel.progress
                    height: parent.height
                    radius: parent.radius
                    color: mediaLpPanel.accentColor

                    Behavior on width {
                        NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                    }
                }
            }

            Text {
                width: 28
                text: mediaLpPanel.hasTrack ? mediaLpPanel.formatSeconds(mediaLpPanel.player.length) : "0:00"
                color: mediaLpPanel.mutedTextColor
                font.family: mediaLpPanel.textFamily
                font.pixelSize: Tokens.textCaption
                horizontalAlignment: Text.AlignRight
            }
        }

        // Visible border stroke, drawn as the top-most child so it paints
        // over the disc/scrim/content instead of being painted over by them
        // (see the clip: true note at the top of viewport) - transparent
        // fill so only the stroke shows.
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            radius: viewport.radius
            border.width: Tokens.borderThin
            border.color: mediaLpPanel.softBorderColor
        }
    }

    // Circular transport control. Two sizes: `primary` is the play/pause
    // button, which inverts (filled with textColor, dark glyph) so the one
    // action the user reaches for first is findable without reading icons;
    // the secondaries stay translucent so they sit on the vinyl rather than
    // over it. Fully round - radius is half the diameter, matching the disc
    // they are laid on, not the panel's rounded-rectangle cards.
    component TransportButton: Rectangle {
        id: transportButton

        property bool primary: false
        property string iconName: ""

        signal activated()

        implicitWidth: primary ? Tokens.controlLarge : Tokens.controlMedium
        implicitHeight: implicitWidth
        width: implicitWidth
        height: implicitHeight
        radius: width / 2
        opacity: enabled ? 1 : 0.4

        color: {
            if (!primary)
                return transportMouse.pressed ? "#40FFFFFF" : transportMouse.containsMouse ? "#2EFFFFFF" : "#1AFFFFFF";

            return transportMouse.pressed ? Qt.darker(mediaLpPanel.textColor, 1.12) : mediaLpPanel.textColor;
        }
        border.width: primary ? 0 : Tokens.borderThin
        border.color: transportMouse.containsMouse ? mediaLpPanel.softBorderColor : "transparent"

        // Pressing shrinks the button rather than only tinting it: over a
        // moving disc a fill change alone is easy to miss.
        scale: transportMouse.pressed && transportButton.enabled ? 0.92 : 1

        Behavior on color {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Behavior on scale {
            NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        SvgIcon {
            anchors.centerIn: parent
            // Nudged off centre: a triangle's optical centre sits left of its
            // bounding box, so a centred play glyph reads as leaning back.
            anchors.horizontalCenterOffset: transportButton.iconName === "play" ? 1 : 0
            iconName: transportButton.iconName
            iconSize: transportButton.primary ? Tokens.iconMedium : Tokens.iconSmall
            iconColor: transportButton.primary ? mediaLpPanel.discColor : mediaLpPanel.textColor
        }

        MouseArea {
            id: transportMouse

            anchors.fill: parent
            hoverEnabled: true
            enabled: transportButton.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: transportButton.activated()
        }
    }

    // MprisPlayer.position does not push updates on its own (verified
    // against quickshell-service-mpris.qmltypes: no binding-friendly
    // continuous source, just a plain property + positionChanged signal) -
    // re-emitting the signal on a timer is the documented way to force
    // every position-reading binding to re-read it. 250ms rather than 1s so
    // the progress fill (Behavior duration Tokens.durFast, ~90ms) reads as
    // smooth motion instead of a visible per-second step.
    Timer {
        running: mediaLpPanel.isPlaying && mediaLpPanel.player.positionSupported
        interval: 250
        repeat: true
        onTriggered: mediaLpPanel.player.positionChanged()
    }
}

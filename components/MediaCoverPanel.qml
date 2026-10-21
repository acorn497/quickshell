import QtQuick
import Qt5Compat.GraphicalEffects

Item {
    id: mediaPanel

    property var player: null
    property bool active: true
    property color textColor
    property color mutedTextColor
    property color accentColor
    property color accentTintColor
    property color softBorderColor
    property color cardColor
    property string textFamily
    property string playerTargetMode: ""
    // Opt-in for the control center and lock screen; the lyric bar uses
    // space within the existing panel height.
    property bool lyricsEnabled: false

    signal playerTargetToggled

    readonly property bool hasTrack: !!player && !!player.trackTitle
    // Privacy mode keeps the transport and stops naming the track.
    readonly property bool concealed: PrivacyModeService.enabled
    // Reuses the position-refresh timer already below (LyricsService.
    // currentIndex reads player.position directly, so whatever keeps that
    // fresh keeps this fresh too - no second timer needed). Checked against
    // LyricsService.player, not just hasTrack, so a lyric fetched for a
    // *different* app's track never shows under this app's art.
    readonly property bool showLyricLine: lyricsEnabled && hasTrack && !concealed && LyricsService.status === "synced" && LyricsService.player === player && LyricsService.currentIndex >= 0
    readonly property string currentLyricText: {
        if (!showLyricLine)
            return "";
        const line = LyricsService.lines[LyricsService.currentIndex].text;
        return line.length > 0 ? line : "♪";
    }
    // "" when the current line carries no lrclib community translation.
    readonly property string currentLyricTranslation: showLyricLine ? (LyricsService.lines[LyricsService.currentIndex].translation || "") : ""
    readonly property bool isPlaying: hasTrack && player.isPlaying
    readonly property bool hasDuration: hasTrack && player.lengthSupported && isFinite(player.length) && player.length > 0
    readonly property bool hasPosition: hasTrack && player.positionSupported && isFinite(player.position) && player.position >= 0
    readonly property bool canSeek: hasDuration && hasPosition && player.canSeek
    readonly property real progress: hasDuration && hasPosition ? Math.max(0, Math.min(1, player.position / player.length)) : 0
    readonly property real displayedProgress: scrubbing ? scrubProgress : progress
    readonly property color primaryIconColor: Qt.rgba(cardColor.r, cardColor.g, cardColor.b, 1)
    property bool scrubbing: false
    property real scrubProgress: 0

    implicitHeight: Tokens.mediaPanelHeight

    onPlayerChanged: scrubbing = false
    onCanSeekChanged: {
        if (!canSeek)
            scrubbing = false;
    }
    onActiveChanged: {
        scrubbing = false;
        if (active && hasPosition)
            player.positionChanged();
    }

    Connections {
        target: mediaPanel.player
        function onUniqueIdChanged() {
            mediaPanel.scrubbing = false;
        }
    }

    function formatSeconds(value) {
        if (!isFinite(value) || value < 0)
            return "—:—";

        const total = Math.floor(value);
        const minutes = Math.floor(total / 60);
        const seconds = String(total % 60).padStart(2, "0");
        return minutes >= 60 ? Math.floor(minutes / 60) + ":" + String(minutes % 60).padStart(2, "0") + ":" + seconds : minutes + ":" + seconds;
    }

    // The square follows card height; only the artwork's fade stops scale.
    // Text lanes stay at x=104 and the footer follows the bottom edge.
    Item {
        id: backdrop

        anchors.fill: parent
        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: backdrop.width
                height: backdrop.height
                radius: Tokens.radiusRow
                color: "white"
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(mediaPanel.cardColor.r * 0.3, mediaPanel.cardColor.g * 0.3, mediaPanel.cardColor.b * 0.3, 1)
        }

        Rectangle {
            width: parent.height
            height: width
            visible: cover.status !== Image.Ready
            color: Qt.rgba(mediaPanel.mutedTextColor.r, mediaPanel.mutedTextColor.g, mediaPanel.mutedTextColor.b, 0.08)
        }

        Image {
            id: cover

            width: parent.height
            height: width
            source: mediaPanel.hasTrack && !mediaPanel.concealed ? mediaPanel.player.trackArtUrl : ""
            sourceSize.width: Math.max(1, Math.round(cover.width * 2))
            sourceSize.height: Math.max(1, Math.round(cover.height * 2))
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: true
            visible: false
            onSourceChanged: {
                coverFade.stop();
                coverEffect.opacity = 0;
            }
            onStatusChanged: {
                if (status === Image.Ready)
                    coverFade.restart();
            }
        }

        NumberAnimation {
            id: coverFade

            target: coverEffect
            property: "opacity"
            from: 0
            to: 1
            duration: Tokens.durSlow
            easing.type: Tokens.easeStandard
        }

        LinearGradient {
            id: coverMask

            width: cover.width
            height: cover.height
            visible: false
            start: Qt.point(0, 0)
            end: Qt.point(width, 0)
            gradient: Gradient {
                GradientStop { position: 0; color: "white" }
                GradientStop { position: 28 / 148; color: "white" }
                GradientStop { position: 104 / 148; color: "transparent" }
                GradientStop { position: 1; color: "transparent" }
            }
        }

        OpacityMask {
            id: coverEffect

            opacity: 0
            width: cover.width
            height: cover.height
            source: cover
            maskSource: coverMask
        }

        // Layer the horizontal scrim over the bottom band, as in treatment B.
        LinearGradient {
            anchors.fill: parent
            start: Qt.point(0, 0)
            end: Qt.point(0, height)
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: Math.max(0, (backdrop.height - 38) / backdrop.height); color: "transparent" }
                GradientStop { position: Math.max(0, (backdrop.height - 34) / backdrop.height); color: Qt.rgba(12 / 255, 24 / 255, 24 / 255, 0.84) }
                GradientStop { position: 1; color: Qt.rgba(12 / 255, 24 / 255, 24 / 255, 0.94) }
            }
        }

        LinearGradient {
            anchors.fill: parent
            start: Qt.point(0, 0)
            end: Qt.point(width, 0)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(12 / 255, 24 / 255, 24 / 255, 0.28) }
                GradientStop { position: Math.min(1, 104 / backdrop.width); color: Qt.rgba(12 / 255, 24 / 255, 24 / 255, 0.82) }
                GradientStop { position: 1; color: Qt.rgba(12 / 255, 24 / 255, 24 / 255, 0.82) }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusRow
        color: "transparent"
        border.width: Tokens.borderThin
        border.color: mediaPanel.softBorderColor
    }

    Column {
        x: 104
        y: 10
        width: Math.max(0, parent.width - x - Tokens.controlLarge)
        spacing: Tokens.space0

        MediaMarquee {
            width: parent.width
            height: 16
            centered: false
            text: !mediaPanel.hasTrack ? "Your next record" : mediaPanel.concealed ? "Now playing" : mediaPanel.player.trackTitle
            textColor: mediaPanel.textColor
            fontFamily: mediaPanel.textFamily
            fontPixelSize: Tokens.textBody
            fontWeight: Tokens.weightTitle
        }

        MediaMarquee {
            width: parent.width
            height: 14
            centered: false
            text: !mediaPanel.hasTrack ? "Start playing a track" : mediaPanel.concealed ? "Hidden by Privacy Mode"
                : (mediaPanel.player.trackArtist || mediaPanel.player.trackAlbum || "")
            textColor: mediaPanel.mutedTextColor
            fontFamily: mediaPanel.textFamily
            fontPixelSize: Tokens.textCaption
            fontWeight: Tokens.weightBody
        }
    }

    Rectangle {
        id: sourceButton

        anchors.right: parent.right
        anchors.rightMargin: Tokens.padCard
        y: 10
        width: 20
        height: width
        radius: width / 2
        color: sourceMouse.containsMouse ? Qt.rgba(mediaPanel.accentTintColor.r, mediaPanel.accentTintColor.g, mediaPanel.accentTintColor.b, 0.16) : "transparent"

        Behavior on color {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        SvgIcon {
            anchors.centerIn: parent
            iconName: mediaPanel.playerTargetMode === "Spotify" ? "spotify" : mediaPanel.playerTargetMode === "SoundCloud" ? "soundcloud" : "layers"
            iconSize: Tokens.iconSmall
            iconColor: sourceMouse.containsMouse ? mediaPanel.textColor : mediaPanel.mutedTextColor
        }

        MouseArea {
            id: sourceMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mediaPanel.playerTargetToggled()
        }

        MinimalTooltip {
            visible: sourceMouse.containsMouse
            text: (mediaPanel.playerTargetMode || "All") + " · Click to switch source"
            backgroundColor: Qt.rgba(mediaPanel.cardColor.r, mediaPanel.cardColor.g, mediaPanel.cardColor.b, 0.98)
            borderColor: mediaPanel.softBorderColor
            textColor: mediaPanel.textColor
            textFamily: mediaPanel.textFamily
        }
    }

    Item {
        x: 104
        y: 48
        width: Math.max(0, parent.width - x - Tokens.padCard)
        height: 30

        MediaLyricPair {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            pendingText: mediaPanel.showLyricLine ? mediaPanel.currentLyricText : ""
            pendingTranslation: mediaPanel.currentLyricTranslation
            textColor: mediaPanel.textColor
            mutedTextColor: mediaPanel.mutedTextColor
            textFamily: mediaPanel.textFamily
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: Tokens.padCard
        y: 80
        height: Tokens.controlMedium
        spacing: Tokens.space2

        MediaTransportButton {
            anchors.verticalCenter: parent.verticalCenter
            textColor: mediaPanel.textColor
            primaryIconColor: mediaPanel.primaryIconColor
            iconName: "skip-back"
            enabled: mediaPanel.hasTrack && mediaPanel.player.canGoPrevious
            onActivated: mediaPanel.player.previous()
        }

        MediaTransportButton {
            primary: true
            textColor: mediaPanel.textColor
            primaryIconColor: mediaPanel.primaryIconColor
            iconName: mediaPanel.isPlaying ? "pause" : "play"
            enabled: mediaPanel.hasTrack && mediaPanel.player.canTogglePlaying
            onActivated: mediaPanel.player.togglePlaying()
        }

        MediaTransportButton {
            anchors.verticalCenter: parent.verticalCenter
            textColor: mediaPanel.textColor
            primaryIconColor: mediaPanel.primaryIconColor
            iconName: "skip-forward"
            enabled: mediaPanel.hasTrack && mediaPanel.player.canGoNext
            onActivated: mediaPanel.player.next()
        }
    }

    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: Tokens.padCard
        y: parent.height - 34
        height: 14

        Text {
            anchors.left: parent.left
            text: mediaPanel.scrubbing ? mediaPanel.formatSeconds(mediaPanel.scrubProgress * mediaPanel.player.length) : mediaPanel.hasPosition ? mediaPanel.formatSeconds(mediaPanel.player.position) : "—:—"
            color: mediaPanel.mutedTextColor
            font.family: mediaPanel.textFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
        }

        Text {
            anchors.right: parent.right
            text: mediaPanel.hasDuration && (mediaPanel.hasPosition || mediaPanel.scrubbing) ? "−" + mediaPanel.formatSeconds(mediaPanel.player.length * (1 - mediaPanel.displayedProgress)) : "—:—"
            color: mediaPanel.mutedTextColor
            font.family: mediaPanel.textFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
        }
    }

    Item {
        id: seekBar

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Tokens.padCard
        anchors.rightMargin: Tokens.padCard
        anchors.bottomMargin: Tokens.space2
        height: Tokens.space3

        Rectangle {
            y: 5
            width: parent.width
            height: 3
            radius: height / 2
            color: Qt.rgba(mediaPanel.textColor.r, mediaPanel.textColor.g, mediaPanel.textColor.b, 0.188)
        }

        Rectangle {
            y: 5
            width: parent.width * mediaPanel.displayedProgress
            height: 3
            radius: height / 2
            color: mediaPanel.accentColor
        }

        Rectangle {
            y: 3
            x: parent.width * mediaPanel.displayedProgress - width / 2
            width: 7
            height: width
            radius: width / 2
            color: mediaPanel.textColor
        }

        MouseArea {
            anchors.fill: parent
            enabled: mediaPanel.active && mediaPanel.canSeek
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor

            function fractionAt(mouseX) {
                return Math.max(0, Math.min(1, mouseX / width));
            }

            onPressed: mouse => {
                mediaPanel.scrubProgress = fractionAt(mouse.x);
                mediaPanel.scrubbing = true;
            }
            onPositionChanged: mouse => {
                if (pressed && mediaPanel.scrubbing)
                    mediaPanel.scrubProgress = fractionAt(mouse.x);
            }
            onReleased: mouse => {
                if (mediaPanel.scrubbing && mediaPanel.canSeek)
                    mediaPanel.player.position = fractionAt(mouse.x) * mediaPanel.player.length;
                mediaPanel.scrubbing = false;
            }
            onCanceled: mediaPanel.scrubbing = false
        }
    }

    // MPRIS position is interpolated on read; use the same refresh cadence
    // as MediaLpPanel, only while the expanded panel is visible.
    Timer {
        running: mediaPanel.active && mediaPanel.isPlaying && mediaPanel.hasPosition
        interval: 250
        repeat: true
        onTriggered: mediaPanel.player.positionChanged()
    }
}

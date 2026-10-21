import QtQuick

Item {
    id: ribbon

    property var player: null
    property bool active: true
    property bool lyricsEnabled: false
    property color textColor
    property color mutedTextColor
    property color accentColor
    property string textFamily

    readonly property bool hasTrack: !!player && !!player.trackTitle
    readonly property bool concealed: PrivacyModeService.enabled
    readonly property bool showLyricLine: lyricsEnabled && hasTrack && !concealed && LyricsService.status === "synced" && LyricsService.player === player && LyricsService.currentIndex >= 0
    readonly property string currentLyricText: {
        if (!showLyricLine)
            return "";
        const line = LyricsService.lines[LyricsService.currentIndex].text;
        return line.length > 0 ? line : "♪";
    }
    readonly property string currentLyricTranslation: showLyricLine ? (LyricsService.lines[LyricsService.currentIndex].translation || "") : ""
    readonly property bool isPlaying: hasTrack && player.isPlaying
    readonly property bool hasDuration: hasTrack && player.lengthSupported && isFinite(player.length) && player.length > 0
    readonly property bool hasPosition: hasTrack && player.positionSupported && isFinite(player.position) && player.position >= 0
    readonly property bool canSeek: hasDuration && hasPosition && player.canSeek
    readonly property real progress: hasDuration && hasPosition ? Math.max(0, Math.min(1, player.position / player.length)) : 0
    readonly property real displayedProgress: scrubbing ? scrubProgress : progress
    property bool scrubbing: false
    property real scrubProgress: 0
    // The ribbon has no card behind it, so it idles dimmed and comes up to
    // full strength under the pointer.
    readonly property bool hovered: hover.hovered
    readonly property real restOpacity: hovered ? 1 : 0.82
    readonly property color faintColor: Qt.rgba(mutedTextColor.r, mutedTextColor.g, mutedTextColor.b, mutedTextColor.a * 0.65)

    width: 520
    implicitHeight: 68
    height: implicitHeight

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

    function formatSeconds(value) {
        if (!isFinite(value) || value < 0)
            return "—:—";
        const total = Math.floor(value);
        const minutes = Math.floor(total / 60);
        const seconds = String(total % 60).padStart(2, "0");
        return minutes >= 60 ? Math.floor(minutes / 60) + ":" + String(minutes % 60).padStart(2, "0") + ":" + seconds : minutes + ":" + seconds;
    }

    HoverHandler {
        id: hover
    }

    Item {
        id: lyricSlot
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 28
        opacity: ribbon.showLyricLine ? ribbon.restOpacity : 0

        Behavior on opacity {
            NumberAnimation { duration: Tokens.durFast * 2; easing.type: Tokens.easeStandard }
        }

        Row {
            anchors.centerIn: parent
            spacing: Tokens.space2 + Tokens.space0

            Text {
                id: lyricText
                width: Math.min(implicitWidth, lyricSlot.width - lyricTranslation.width - parent.spacing)
                height: lyricSlot.height
                text: ribbon.currentLyricText
                textFormat: Text.PlainText
                color: ribbon.accentColor
                style: Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.45)
                font.family: ribbon.textFamily
                font.pixelSize: Tokens.textBody + 1
                font.weight: Tokens.weightBody
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }
            Text {
                id: lyricTranslation
                width: text.length > 0 ? Math.min(implicitWidth, lyricSlot.width * 0.4) : 0
                height: lyricSlot.height
                text: ribbon.currentLyricTranslation
                textFormat: Text.PlainText
                color: ribbon.faintColor
                style: Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.45)
                font.family: ribbon.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightBody
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }
        }
    }

    Item {
        id: mainRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: lyricSlot.bottom
        height: 40
        opacity: ribbon.restOpacity

        Behavior on opacity {
            NumberAnimation { duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
        }

        Row {
            id: transport
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space1
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space1

            LockRibbonButton {
                textColor: ribbon.textColor
                mutedTextColor: ribbon.mutedTextColor
                emphasized: ribbon.hovered
                anchors.verticalCenter: parent.verticalCenter
                iconName: "skip-back"
                enabled: ribbon.hasTrack && ribbon.player.canGoPrevious
                onActivated: ribbon.player.previous()
            }
            LockRibbonButton {
                textColor: ribbon.textColor
                mutedTextColor: ribbon.mutedTextColor
                emphasized: ribbon.hovered
                anchors.verticalCenter: parent.verticalCenter
                primary: true
                iconName: ribbon.isPlaying ? "pause" : "play"
                enabled: ribbon.hasTrack && ribbon.player.canTogglePlaying
                onActivated: ribbon.player.togglePlaying()
            }
            LockRibbonButton {
                textColor: ribbon.textColor
                mutedTextColor: ribbon.mutedTextColor
                emphasized: ribbon.hovered
                anchors.verticalCenter: parent.verticalCenter
                iconName: "skip-forward"
                enabled: ribbon.hasTrack && ribbon.player.canGoNext
                onActivated: ribbon.player.next()
            }
        }

        Text {
            id: timeLabel
            anchors.right: transport.left
            anchors.rightMargin: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (!ribbon.hasPosition && !ribbon.hasDuration)
                    return "—:—";
                const elapsed = ribbon.scrubbing ? ribbon.formatSeconds(ribbon.scrubProgress * ribbon.player.length) : ribbon.hasPosition ? ribbon.formatSeconds(ribbon.player.position) : "—:—";
                const duration = ribbon.hasDuration ? ribbon.formatSeconds(ribbon.player.length) : "—:—";
                return elapsed + " / " + duration;
            }
            color: ribbon.hovered ? ribbon.mutedTextColor : ribbon.faintColor
            font.family: ribbon.textFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
            opacity: ribbon.isPlaying ? 1 : 0.7
        }

        Item {
            id: trackText
            anchors.left: parent.left
            anchors.leftMargin: Tokens.space1
            anchors.right: timeLabel.left
            anchors.rightMargin: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height

            // One line: the title keeps its natural width, so a long line
            // gives up the artist first and only then the title.
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                Text {
                    id: titleText
                    width: Math.min(implicitWidth, trackText.width)
                    text: ribbon.concealed ? "Now playing" : (ribbon.player && ribbon.player.trackTitle ? ribbon.player.trackTitle : "")
                    textFormat: Text.PlainText
                    color: ribbon.textColor
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.45)
                    font.family: ribbon.textFamily
                    font.pixelSize: Tokens.textBody + 1
                    font.weight: Tokens.weightTitle
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
                Text {
                    id: separatorText
                    leftPadding: Tokens.space2 - Tokens.space0
                    rightPadding: Tokens.space2 - Tokens.space0
                    text: "·"
                    textFormat: Text.PlainText
                    color: ribbon.faintColor
                    font.family: ribbon.textFamily
                    font.pixelSize: Tokens.textBody + 1
                    verticalAlignment: Text.AlignVCenter
                    visible: artistText.width > 0
                }
                Text {
                    id: artistText
                    width: Math.max(0, Math.min(implicitWidth, trackText.width - titleText.width - separatorText.width))
                    text: ribbon.concealed ? "Hidden by Privacy Mode" : (ribbon.player ? (ribbon.player.trackArtist || ribbon.player.trackAlbum || "") : "")
                    textFormat: Text.PlainText
                    color: ribbon.mutedTextColor
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.45)
                    font.family: ribbon.textFamily
                    font.pixelSize: Tokens.textBody + 1
                    font.weight: Tokens.weightBody
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
            }
        }

        // Spans the text and the time, ending where the buttons begin.
        Rectangle {
            id: progressTrack
            x: Tokens.space1
            y: parent.height - height
            width: Math.max(0, transport.x - x - Tokens.space3)
            height: Tokens.borderThick
            radius: height / 2
            color: Qt.rgba(ribbon.textColor.r, ribbon.textColor.g, ribbon.textColor.b, ribbon.textColor.a * 0.18)

            Rectangle {
                width: progressTrack.width * ribbon.displayedProgress
                height: parent.height
                radius: parent.radius
                color: Qt.rgba(ribbon.accentColor.r, ribbon.accentColor.g, ribbon.accentColor.b, ribbon.isPlaying ? 1 : 0.4)
                Behavior on width {
                    enabled: !ribbon.scrubbing
                    NumberAnimation { duration: Tokens.durFast * 2; easing.type: Tokens.easeStandard }
                }
            }
        }

        MouseArea {
            anchors.horizontalCenter: progressTrack.horizontalCenter
            anchors.verticalCenter: progressTrack.verticalCenter
            width: progressTrack.width
            height: Tokens.controlSmall / 2
            enabled: ribbon.canSeek
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            function fractionAt(mouseX) {
                return Math.max(0, Math.min(1, mouseX / width));
            }
            onPressed: mouse => {
                ribbon.scrubProgress = fractionAt(mouse.x);
                ribbon.scrubbing = true;
            }
            onPositionChanged: mouse => {
                if (pressed)
                    ribbon.scrubProgress = fractionAt(mouse.x);
            }
            onReleased: mouse => {
                const fraction = fractionAt(mouse.x);
                if (ribbon.canSeek)
                    ribbon.player.position = fraction * ribbon.player.length;
                ribbon.scrubbing = false;
            }
            onCanceled: ribbon.scrubbing = false
        }
    }

    Timer {
        running: ribbon.active && ribbon.isPlaying && ribbon.hasPosition
        interval: 250
        repeat: true
        onTriggered: ribbon.player.positionChanged()
    }
}

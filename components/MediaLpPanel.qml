import QtQuick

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

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusRow
        color: mediaPanel.cardColor
        border.width: Tokens.borderThin
        border.color: mediaPanel.softBorderColor

        Item {
            id: body

            anchors.fill: parent
            anchors.margins: Tokens.padCard

            // Carved out of the existing card, not stacked on top of it -
            // the card's overall height doesn't change whether or not this
            // is showing (lyricsEnabled is only ever set once per instance,
            // not toggled per-track), so nothing above it in the control
            // center layout has to know this panel grew a bottom bar.
            // Fraction is of body's own height (independent of the main/bar
            // split itself) rather than of mainArea's, which would be
            // circular - mainArea's height is *derived from* this.
            // Bumped from 0.2: translated lines (see LyricsService.parseLrc)
            // stack the original over the translation, and 0.2 was sized for
            // a single line - most lines in a translated track are two, not
            // an occasional wrap.
            readonly property real lyricsBarHeight: mediaPanel.lyricsEnabled ? Math.round(height * 0.28) : 0
            readonly property real lyricsDividerHeight: mediaPanel.lyricsEnabled ? Tokens.borderThin : 0

            Item {
                id: contentRow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: timeRow.top
                // Was space4/space2: that much top clearance only existed to
                // keep the title column clear of sourceButton floating in
                // the card's top-right corner. Now that it has moved down
                // into timeRow, nothing occupies this corner anymore.
                anchors.topMargin: 0
                anchors.bottomMargin: Tokens.space1

                MediaRecordSleeve {
                    id: recordSleeve

                    anchors.verticalCenter: parent.verticalCenter
                    width: implicitWidth
                    height: implicitHeight
                    artUrl: mediaPanel.hasTrack && !mediaPanel.concealed ? mediaPanel.player.trackArtUrl : ""
                    hasTrack: mediaPanel.hasTrack
                    playing: mediaPanel.isPlaying
                    active: mediaPanel.active
                    canSeek: mediaPanel.canSeek
                    scrubbing: mediaPanel.scrubbing
                    progress: mediaPanel.displayedProgress
                    textColor: mediaPanel.textColor
                    mutedTextColor: mediaPanel.mutedTextColor
                    accentColor: mediaPanel.accentColor
                    cardColor: mediaPanel.cardColor
                    textFamily: mediaPanel.textFamily
                    onSeekStarted: fraction => {
                        mediaPanel.scrubProgress = fraction;
                        mediaPanel.scrubbing = true;
                    }
                    onSeekMoved: fraction => mediaPanel.scrubProgress = fraction
                    onSeekFinished: fraction => {
                        if (mediaPanel.scrubbing && mediaPanel.canSeek)
                            mediaPanel.player.position = fraction * mediaPanel.player.length;
                        mediaPanel.scrubbing = false;
                    }
                    onSeekCanceled: mediaPanel.scrubbing = false
                }

                Column {
                    id: trackColumn

                    anchors.left: recordSleeve.right
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.space1
                    spacing: Tokens.space2

                    Column {
                        width: parent.width
                        spacing: Tokens.space0

                        MediaMarquee {
                            width: parent.width
                            // recordSleeve.active keeps the vinyl slid half
                            // out of its sleeve the whole time this panel is
                            // visible (see MediaRecordSleeve's record.x), so
                            // the real width it occupies is
                            // mediaSleeveSize + mediaRecordSize/2, not just
                            // mediaSleeveSize - trackColumn gets noticeably
                            // less room than it looks like it should. Rather
                            // than wrap or elide a long title away, one line
                            // that slides to reveal the rest reads better -
                            // truncation loses the ending permanently, a
                            // marquee only costs a few seconds.
                            text: !mediaPanel.hasTrack ? "Your next record" : mediaPanel.concealed ? "Now playing" : mediaPanel.player.trackTitle
                            textColor: mediaPanel.textColor
                            fontFamily: mediaPanel.textFamily
                            fontPixelSize: Tokens.textBody
                            fontWeight: Tokens.weightTitle
                        }

                        MediaMarquee {
                            width: parent.width
                            text: !mediaPanel.hasTrack ? "Start playing a track" : mediaPanel.concealed ? "Hidden by Privacy Mode"
                : (mediaPanel.player.trackArtist || mediaPanel.player.trackAlbum || "")
                            visible: text.length > 0
                            textColor: mediaPanel.mutedTextColor
                            fontFamily: mediaPanel.textFamily
                            fontWeight: Tokens.weightBody
                            fontPixelSize: Tokens.textCaption
                        }
                    }

                    Row {
                        id: transportControls

                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Tokens.space2

                        MediaTransportButton {
                            textColor: mediaPanel.textColor
                            primaryIconColor: mediaPanel.primaryIconColor
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: "skip-back"
                            enabled: mediaPanel.hasTrack && mediaPanel.player.canGoPrevious
                            onActivated: mediaPanel.player.previous()
                        }

                        MediaTransportButton {
                            textColor: mediaPanel.textColor
                            primaryIconColor: mediaPanel.primaryIconColor
                            primary: true
                            iconName: mediaPanel.isPlaying ? "pause" : "play"
                            enabled: mediaPanel.hasTrack && mediaPanel.player.canTogglePlaying
                            onActivated: mediaPanel.player.togglePlaying()
                        }

                        MediaTransportButton {
                            textColor: mediaPanel.textColor
                            primaryIconColor: mediaPanel.primaryIconColor
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: "skip-forward"
                            enabled: mediaPanel.hasTrack && mediaPanel.player.canGoNext
                            onActivated: mediaPanel.player.next()
                        }
                    }
                }
            }

            // Elapsed/duration and the source picker now share one row
            // instead of the picker floating over the card's top-right
            // corner - that corner used to force contentRow's top margin
            // wide enough to clear it (see the topMargin note above). The
            // row's own height ends up dictated by sourceButton (26px, a
            // deliberately mouse-sized tap target) rather than the caption
            // text (~15px) alone, so this mainly buys back the clutter in
            // the corner rather than a large net height win - if more room
            // is needed later, shrinking sourceButton itself is the next
            // lever, not shaving margins further.
            Item {
                id: timeRow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: body.lyricsBarHeight + body.lyricsDividerHeight
                height: sourceButton.height

                Text {
                    id: elapsedLabel

                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: recordSleeve.width
                    text: {
                        if (!mediaPanel.hasPosition && !mediaPanel.hasDuration)
                            return "—:—";

                        const elapsed = mediaPanel.scrubbing ? mediaPanel.formatSeconds(mediaPanel.scrubProgress * mediaPanel.player.length) : mediaPanel.hasPosition ? mediaPanel.formatSeconds(mediaPanel.player.position) : "—:—";
                        const duration = mediaPanel.hasDuration ? mediaPanel.formatSeconds(mediaPanel.player.length) : "—:—";
                        return elapsed + " / " + duration;
                    }
                    color: mediaPanel.scrubbing ? mediaPanel.textColor : mediaPanel.mutedTextColor
                    font.family: mediaPanel.textFamily
                    font.pixelSize: Tokens.textCaption
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideMiddle
                }

                Rectangle {
                    id: sourceButton

                    // Tokens.controlSmall (26) was sized for a standalone
                    // corner tap target; sharing a row with the caption-size
                    // time text made it the tallest thing in that row by a
                    // wide margin. This is a local, one-off size rather than
                    // a new Tokens entry - it's a mouse-only control next to
                    // Tokens.textCaption text, not a general-purpose control
                    // scale anything else should reuse.
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: width
                    radius: width / 2
                    color: sourceMouse.containsMouse ? Qt.rgba(mediaPanel.accentTintColor.r, mediaPanel.accentTintColor.g, mediaPanel.accentTintColor.b, 0.16) : "transparent"

                    Behavior on color {
                        ColorAnimation {
                            duration: Tokens.durFast
                            easing.type: Tokens.easeStandard
                        }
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
            }

            // ---- lyrics bar: separated from the art/title/controls area by
            // a hairline rather than crammed into it, so the main area (the
            // vinyl is already the visual anchor there) doesn't get
            // cluttered. Left-aligned - centering a variable-length lyric
            // line under a centered title reads as aimless, left edge gives
            // it somewhere to visually start from. ----
            Rectangle {
                id: lyricsDivider

                visible: mediaPanel.lyricsEnabled
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: body.lyricsBarHeight
                height: body.lyricsDividerHeight
                color: mediaPanel.softBorderColor
            }

            Item {
                id: lyricsBar

                visible: mediaPanel.lyricsEnabled
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: body.lyricsBarHeight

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
        }
    }

    // MPRIS position is interpolated on read; refresh bindings only while the
    // expanded panel is visible, and once immediately when it opens.
    Timer {
        running: mediaPanel.active && mediaPanel.isPlaying && mediaPanel.hasPosition
        interval: 250
        repeat: true
        onTriggered: mediaPanel.player.positionChanged()
    }
}

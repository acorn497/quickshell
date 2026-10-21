import QtQuick
import Qt5Compat.GraphicalEffects
import ".."

// Compact "Now playing" card for the slot a second stream card would take.
Rectangle {
    id: strip

    property var host
    readonly property var player: PlayerTargetService.player
    readonly property bool hasTrack: !!player && !!player.trackTitle
    // Privacy mode keeps the transport and stops naming the track.
    readonly property bool concealed: PrivacyModeService.enabled
    readonly property bool hasDuration: hasTrack && player.lengthSupported && isFinite(player.length) && player.length > 0
    readonly property bool hasPosition: hasTrack && player.positionSupported && isFinite(player.position) && player.position >= 0
    readonly property bool canSeek: hasDuration && hasPosition && player.canSeek
    readonly property real progress: hasDuration && hasPosition ? Math.max(0, Math.min(1, player.position / player.length)) : 0
    readonly property real displayedProgress: scrubbing ? scrubProgress : progress
    property bool scrubbing: false
    property real scrubProgress: 0
    readonly property int coverSize: height - Tokens.padCard * 2
    readonly property color primaryIconColor: Qt.rgba(host.panelCardColor.r, host.panelCardColor.g, host.panelCardColor.b, 1)

    radius: Tokens.radiusRow
    color: host.panelCardColor
    border.color: host.softBorderColor
    border.width: Tokens.borderThin

    onPlayerChanged: scrubbing = false
    onCanSeekChanged: {
        if (!canSeek)
            scrubbing = false;
    }

    function formatSeconds(value) {
        if (!isFinite(value) || value < 0)
            return "—:—";
        const total = Math.floor(value);
        const minutes = Math.floor(total / 60);
        const seconds = String(total % 60).padStart(2, "0");
        return minutes >= 60 ? Math.floor(minutes / 60) + ":" + String(minutes % 60).padStart(2, "0") + ":" + seconds : minutes + ":" + seconds;
    }

    // MprisPlayer.position never updates by itself; re-emit it while the bar is on screen.
    Timer {
        running: strip.visible && strip.host.active && strip.hasTrack && !strip.concealed && strip.player.isPlaying && strip.hasPosition
        interval: 250
        repeat: true
        onTriggered: strip.player.positionChanged()
    }

    // Empty state.
    Column {
        anchors.centerIn: parent
        spacing: Tokens.space2
        visible: !strip.hasTrack

        SvgIcon {
            anchors.verticalCenter: undefined
            anchors.horizontalCenter: parent.horizontalCenter
            iconName: "headphones"
            iconSize: Tokens.controlLarge
            iconColor: strip.host.faintTextColor
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Nothing playing"
            color: strip.host.mutedTextColor
            font.family: strip.host.textFamily
            font.pixelSize: Tokens.textBody
        }
    }

    Item {
        anchors.fill: parent
        anchors.margins: Tokens.padCard
        visible: strip.hasTrack

        Rectangle {
            id: coverMask

            width: strip.coverSize
            height: width
            radius: Tokens.radiusTile
            visible: false
            layer.enabled: true
        }

        Rectangle {
            id: coverBox

            width: strip.coverSize
            height: width
            radius: Tokens.radiusTile
            color: strip.host.panelOffFillColor

            SvgIcon {
                anchors.centerIn: parent
                visible: cover.status !== Image.Ready || strip.concealed
                iconName: "headphones"
                iconSize: Tokens.controlLarge
                iconColor: strip.host.faintTextColor
            }

            Image {
                id: cover

                anchors.fill: parent
                source: strip.hasTrack && !strip.concealed ? strip.player.trackArtUrl : ""
                sourceSize.width: Math.max(1, Math.round(width * 2))
                sourceSize.height: Math.max(1, Math.round(height * 2))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: status === Image.Ready
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: coverMask
                }
            }
        }

        Column {
            anchors.left: coverBox.right
            anchors.leftMargin: Tokens.space3
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: Tokens.space0

            Text {
                width: parent.width
                text: strip.concealed ? "Now playing" : strip.hasTrack ? strip.player.trackTitle : ""
                textFormat: Text.PlainText
                color: strip.host.textColor
                font.family: strip.host.textFamily
                font.pixelSize: Tokens.textBody
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: strip.concealed ? "Hidden by Privacy Mode" : strip.hasTrack ? (strip.player.trackArtist || strip.player.trackAlbum || "") : ""
                textFormat: Text.PlainText
                color: strip.host.mutedTextColor
                font.family: strip.host.textFamily
                font.pixelSize: Tokens.textCaption
                elide: Text.ElideRight
            }
        }

        // Sits above the transport row; hidden (not collapsed) in privacy mode.
        Item {
            id: seekRow

            anchors.left: coverBox.right
            anchors.leftMargin: Tokens.space3
            anchors.right: parent.right
            anchors.bottom: transportRow.top
            anchors.bottomMargin: Tokens.space2
            height: Tokens.space4
            visible: !strip.concealed

            Text {
                id: elapsedText

                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: strip.scrubbing ? strip.formatSeconds(strip.scrubProgress * strip.player.length) : strip.hasPosition ? strip.formatSeconds(strip.player.position) : "—:—"
                color: strip.host.mutedTextColor
                font.family: strip.host.textFamily
                font.pixelSize: Tokens.textCaption
                font.features: { "tnum": 1 }
            }

            Text {
                id: remainingText

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: strip.hasDuration && (strip.hasPosition || strip.scrubbing) ? "-" + strip.formatSeconds(strip.player.length * (1 - strip.displayedProgress)) : "—:—"
                color: strip.host.mutedTextColor
                font.family: strip.host.textFamily
                font.pixelSize: Tokens.textCaption
                font.features: { "tnum": 1 }
            }

            Item {
                id: seekTrack

                anchors.left: elapsedText.right
                anchors.leftMargin: Tokens.space2
                anchors.right: remainingText.left
                anchors.rightMargin: Tokens.space2
                height: parent.height

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: Tokens.space1
                    radius: height / 2
                    color: strip.host.panelOffFillColor
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * strip.displayedProgress
                    height: Tokens.space1
                    radius: height / 2
                    color: strip.host.secondaryAccentColor
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: parent.width * strip.displayedProgress - width / 2
                    width: Tokens.space2 + Tokens.space0
                    height: width
                    radius: width / 2
                    color: strip.host.textColor
                    visible: strip.canSeek
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: strip.canSeek
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor

                    function fractionAt(mouseX) {
                        return Math.max(0, Math.min(1, mouseX / width));
                    }

                    onPressed: mouse => {
                        strip.scrubProgress = fractionAt(mouse.x);
                        strip.scrubbing = true;
                    }
                    onPositionChanged: mouse => {
                        if (pressed && strip.scrubbing)
                            strip.scrubProgress = fractionAt(mouse.x);
                    }
                    onReleased: mouse => {
                        if (strip.scrubbing && strip.canSeek)
                            strip.player.position = fractionAt(mouse.x) * strip.player.length;
                        strip.scrubbing = false;
                    }
                    onCanceled: strip.scrubbing = false
                }
            }
        }

        Row {
            id: transportRow

            anchors.left: coverBox.right
            anchors.leftMargin: Tokens.space3
            anchors.bottom: parent.bottom
            spacing: Tokens.space2

            MediaTransportButton {
                anchors.verticalCenter: parent.verticalCenter
                textColor: strip.host.textColor
                primaryIconColor: strip.primaryIconColor
                iconName: "skip-back"
                enabled: strip.hasTrack && strip.player.canGoPrevious
                onActivated: strip.player.previous()
            }

            MediaTransportButton {
                primary: true
                textColor: strip.host.textColor
                primaryIconColor: strip.primaryIconColor
                iconName: strip.hasTrack && strip.player.isPlaying ? "pause" : "play"
                enabled: strip.hasTrack && strip.player.canTogglePlaying
                onActivated: strip.player.togglePlaying()
            }

            MediaTransportButton {
                anchors.verticalCenter: parent.verticalCenter
                textColor: strip.host.textColor
                primaryIconColor: strip.primaryIconColor
                iconName: "skip-forward"
                enabled: strip.hasTrack && strip.player.canGoNext
                onActivated: strip.player.next()
            }
        }
    }
}

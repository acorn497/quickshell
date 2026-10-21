import QtQuick
import Qt5Compat.GraphicalEffects

Item {
    id: mediaVinyl

    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color accentColor: "#8FEA63"
    property color hoverColor: "#248FEA63"
    // Vinyl surface colors. Defaults keep the original dark-disc look; the parent
    // overrides them with theme-derived values so the disc follows the accent.
    property color discColor: "#171918"
    property color discBorderColor: "#70FFFFFF"
    property color grooveColor: "#20FFFFFF"
    property color spindleBorderColor: "#A0FFFFFF"
    property color pressOverlayColor: "#55000000"
    property color playGlyphColor: "#F8FFF5"
    property string textFamily: "SF Pro Text"
    // Preserve the original revolution time while stepping at 20 fps.
    readonly property int spinPeriodMs: 7000
    readonly property int spinFrameMs: 50

    // Resolved centrally so this and the control center's player follow the
    // same client - the chip that picks it lives over there.
    readonly property var player: PlayerTargetService.player
    readonly property bool available: player !== null && player !== undefined && player.trackTitle.length > 0
    readonly property bool playing: available && player.isPlaying
    // Privacy mode keeps the disc and stops naming what is on it.
    readonly property bool concealed: PrivacyModeService.enabled
    visible: available
    width: available ? 175 : 0
    height: 32
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined

    Row {
        anchors.fill: parent
        spacing: Tokens.space2

        Item {
            id: record

            width: 30
            height: 30
            anchors.verticalCenter: parent.verticalCenter

            Item {
                id: spinningRecord

                anchors.fill: parent
                transformOrigin: Item.Center

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: mediaVinyl.discColor
                    border.width: Tokens.borderThin
                    border.color: mediaVinyl.discBorderColor
                }

                Repeater {
                    model: [24, 20]

                    Rectangle {
                        required property int modelData

                        anchors.centerIn: parent
                        width: modelData
                        height: modelData
                        radius: width / 2
                        color: "transparent"
                        border.width: Tokens.borderThin
                        border.color: mediaVinyl.grooveColor
                    }
                }

                Image {
                    id: albumArt

                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: mediaVinyl.available && !mediaVinyl.concealed ? mediaVinyl.player.trackArtUrl : ""
                    sourceSize.width: 64
                    sourceSize.height: 64
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    visible: false
                }

                Rectangle {
                    id: albumMask

                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    radius: width / 2
                    visible: false
                }

                OpacityMask {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: albumArt
                    maskSource: albumMask
                    cached: false
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 3
                    height: 3
                    radius: width / 2
                    color: mediaVinyl.discColor
                    border.width: Tokens.borderThin
                    border.color: mediaVinyl.spindleBorderColor
                }

                // Each frame redraws the whole bar window, so the disc steps at 20 fps;
                // a render-thread Animator would stall the bar's GUI-driven animations.
                Timer {
                    interval: mediaVinyl.spinFrameMs
                    repeat: true
                    running: mediaVinyl.playing
                    onTriggered: spinningRecord.rotation = (spinningRecord.rotation + 360 * mediaVinyl.spinFrameMs / mediaVinyl.spinPeriodMs) % 360
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: recordMouse.containsMouse ? mediaVinyl.pressOverlayColor : "transparent"

                Behavior on color {
                    ColorAnimation { duration: 120 }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: recordMouse.containsMouse
                text: mediaVinyl.playing ? "Ⅱ" : "▶"
                color: mediaVinyl.playGlyphColor
                font.family: mediaVinyl.textFamily
                font.weight: Tokens.weightDisplay
                font.pixelSize: 9
            }

            MouseArea {
                id: recordMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (mediaVinyl.player && mediaVinyl.player.canTogglePlaying)
                        mediaVinyl.player.togglePlaying();
                }
            }
        }

        Item {
            width: 137
            height: parent.height

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space0

                Text {
                    width: parent.width
                    text: !mediaVinyl.available ? "" : mediaVinyl.concealed ? "Now playing" : mediaVinyl.player.trackTitle
                    color: mediaVinyl.textColor
                    font.family: mediaVinyl.textFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textSmall
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    width: parent.width
                    text: !mediaVinyl.available ? "" : mediaVinyl.concealed ? "Hidden" : mediaVinyl.player.trackArtist
                    color: mediaVinyl.mutedTextColor
                    font.family: mediaVinyl.textFamily
                    font.weight: Tokens.weightBody
                    font.pixelSize: Tokens.textCaption
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (mediaVinyl.player && mediaVinyl.player.canRaise)
                        mediaVinyl.player.raise();
                }
            }
        }
    }

}

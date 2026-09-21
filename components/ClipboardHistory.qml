import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// SUPER+V. Lists cliphist entries (populated by the cliphist-text/
// cliphist-image systemd --user services) and lets the user click one back
// onto the real clipboard via ClipboardService.select().
PopupWindow {
    id: history

    property var anchorWindow
    property bool open: false
    property color backgroundColor: "#92333F36"
    property color backgroundColorAlt: "#3A596756"
    property color borderColor: "#42FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color mutedCardColor: "#283F4A3F"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color accentColor: "#8FEA63"
    property color dangerColor: "#F26D6D"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property real contentOpacity: open ? 1 : 0

    readonly property int dialogWidth: 380
    readonly property int dialogHeight: 480
    readonly property int overshootRoom: Math.ceil(Math.max(dialogWidth, dialogHeight) * Tokens.modalOvershootRoom / 2)
    readonly property string previewDir: Quickshell.env("HOME") + "/.cache/quickshell/clipboard-history-previews"

    function toggle() {
        if (open)
            close();
        else
            openHistory();
    }

    function openHistory() {
        open = true;
        ClipboardService.refresh();
    }

    function close() {
        open = false;
    }

    function pick(entry) {
        ClipboardService.select(entry);
        close();
    }

    anchor.window: anchorWindow
    anchor.rect.x: anchorWindow && anchorWindow.screen ? Math.round((anchorWindow.screen.width - implicitWidth) / 2) : 0
    anchor.rect.y: anchorWindow && anchorWindow.screen ? Math.round((anchorWindow.screen.height - implicitHeight) / 2) : 0
    implicitWidth: dialogWidth + overshootRoom * 2
    implicitHeight: dialogHeight + overshootRoom * 2
    color: "transparent"
    visible: open
    onOpenChanged: {
        if (open)
            keyHandler.forceActiveFocus();
    }

    mask: Region {
        x: history.overshootRoom
        y: history.overshootRoom
        width: history.dialogWidth
        height: history.dialogHeight
        radius: dialogCard.radius
    }

    HyprlandWindow.visibleMask: Region {
        x: history.overshootRoom
        y: history.overshootRoom
        width: history.dialogWidth
        height: history.dialogHeight
        radius: dialogCard.radius
    }

    HyprlandFocusGrab {
        active: history.open
        windows: [history]
        onCleared: history.close()
    }

    Item {
        id: keyHandler

        anchors.fill: parent
        focus: history.open
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                history.close();
                event.accepted = true;
            }
        }
    }

    Rectangle {
        id: dialogCard

        anchors.fill: parent
        anchors.margins: history.overshootRoom
        radius: Tokens.radiusCard
        color: history.backgroundColor
        border.color: history.borderColor
        border.width: Tokens.borderThick
        opacity: history.contentOpacity
        scale: history.open ? 1 : Tokens.scaleModalEnter
        clip: true

        Item {
            id: header

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padPanel
            height: Tokens.space5

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Clipboard History"
                color: history.textColor
                font.family: history.titleFamily
                font.pixelSize: Tokens.textBody
                font.weight: Tokens.weightTitle
            }

            IconButton {
                id: clearButton

                anchors.right: closeButton.left
                anchors.rightMargin: Tokens.space1
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: Tokens.controlSmall
                cornerRadius: Tokens.radiusChip
                iconName: "trash-2"
                iconSize: Tokens.iconSmall
                iconColor: history.mutedTextColor
                backgroundColor: "transparent"
                hoverColor: history.mutedCardColor
                pressedColor: history.backgroundColorAlt
                borderColor: "transparent"
                visible: ClipboardService.entries.length > 0
                tooltipText: "Clear all"
                tooltipDirection: "bottom"
                tooltipBackgroundColor: history.backgroundColor
                tooltipBorderColor: history.borderColor
                tooltipTextColor: history.textColor
                tooltipTextFamily: history.textFamily
                onClicked: ClipboardService.wipeAll()
            }

            IconButton {
                id: closeButton

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: Tokens.controlSmall
                cornerRadius: Tokens.radiusChip
                iconName: "x"
                iconSize: Tokens.iconSmall
                iconColor: history.mutedTextColor
                backgroundColor: "transparent"
                hoverColor: history.mutedCardColor
                pressedColor: history.backgroundColorAlt
                borderColor: "transparent"
                onClicked: history.close()
            }
        }

        Text {
            anchors.centerIn: parent
            visible: ClipboardService.entries.length === 0
            text: "No clipboard history yet"
            color: history.mutedTextColor
            font.family: history.textFamily
            font.pixelSize: Tokens.textSmall
            font.weight: Tokens.weightBody
        }

        ListView {
            id: listView

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: header.bottom
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padPanel
            anchors.topMargin: Tokens.space2
            clip: true
            spacing: Tokens.space1
            model: ClipboardService.entries
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: row

                required property var modelData

                readonly property string previewPath: history.previewDir + "/" + modelData.id + ".png"
                // The decode runs async (Process), so the file may not exist
                // yet the instant this delegate is created - Image only ever
                // gets one shot at `source`, so it must wait for decodeProcess
                // to actually finish rather than racing it.
                property bool previewReady: false

                width: listView.width
                height: Tokens.space6 * (modelData.isImage ? 1.4 : 1)
                radius: Tokens.radiusRow
                color: rowMouse.pressed ? history.backgroundColorAlt : rowMouse.containsMouse ? history.mutedCardColor : "transparent"
                border.color: history.softBorderColor
                border.width: Tokens.borderThin

                Component.onCompleted: {
                    if (modelData.isImage)
                        decodeProcess.exec(["/usr/bin/bash", "-lc", "mkdir -p -- \"$(dirname \"$2\")\"; [ -s \"$2\" ] || /usr/bin/cliphist decode \"$1\" > \"$2\"", "_", modelData.id, row.previewPath]);
                }

                Process {
                    id: decodeProcess

                    onExited: row.previewReady = true
                }

                Image {
                    id: thumbnail

                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    width: row.height - Tokens.space2
                    height: row.height - Tokens.space2
                    visible: row.modelData.isImage && status === Image.Ready
                    source: row.modelData.isImage && row.previewReady ? "file://" + row.previewPath : ""
                    sourceSize.width: width * 2
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }

                SvgIcon {
                    anchors.centerIn: thumbnail
                    iconName: "image"
                    iconSize: Tokens.iconSmall
                    iconColor: history.mutedTextColor
                    visible: row.modelData.isImage && thumbnail.status !== Image.Ready
                }

                Text {
                    anchors.left: row.modelData.isImage ? thumbnail.right : parent.left
                    anchors.leftMargin: Tokens.space2
                    anchors.right: deleteButton.left
                    anchors.rightMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.isImage ? "Image" : row.modelData.preview
                    textFormat: Text.PlainText
                    color: history.textColor
                    font.family: history.textFamily
                    font.pixelSize: Tokens.textSmall
                    font.weight: Tokens.weightBody
                    elide: Text.ElideRight
                    maximumLineCount: row.modelData.isImage ? 1 : 2
                    wrapMode: Text.NoWrap
                }

                IconButton {
                    id: deleteButton

                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.space1
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Tokens.controlSmall
                    cornerRadius: Tokens.radiusChip
                    iconName: "x"
                    iconSize: Tokens.iconSmall
                    iconColor: history.mutedTextColor
                    backgroundColor: "transparent"
                    hoverColor: history.backgroundColorAlt
                    pressedColor: history.backgroundColorAlt
                    borderColor: "transparent"
                    visible: rowMouse.containsMouse
                    onClicked: ClipboardService.deleteEntry(row.modelData)
                }

                MouseArea {
                    id: rowMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: history.pick(row.modelData)
                }
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: history.open ? Tokens.durModalEnter : Tokens.durMedium
                easing.type: history.open ? Tokens.easeStandard : Tokens.easeExit
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Tokens.durModalEnter
                easing.type: Tokens.easeEmphasis
                easing.overshoot: Tokens.overshootModal
            }
        }
    }
}

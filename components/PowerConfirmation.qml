import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: confirmation

    signal confirmed(var item)
    signal cancelled()

    property bool open: false
    property bool closing: false
    property var anchorWindow
    property var powerItem: null
    property color backgroundColor: "#92333F36"
    property color backgroundColorAlt: "#3A596756"
    property color borderColor: "#42FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color mutedCardColor: "#283F4A3F"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color dangerColor: "#F26D6D"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property int textSize: 15
    property int barRadius: 22
    property real contentOpacity: open ? 1 : 0
    readonly property int dialogWidth: 300
    readonly property int dialogHeight: 160
    // Reserve room around the nominal dialog box for its entrance overshoot.
    readonly property int overshootRoom: Math.ceil(Math.max(dialogWidth, dialogHeight) * Tokens.modalOvershootRoom / 2)

    function fontSize(offset) {
        return Math.max(11, textSize + offset);
    }

    function showConfirmation(item) {
        if (!item)
            return;

        closeTimer.stop();
        closing = false;
        powerItem = item;
        open = true;
    }

    function closeConfirmation() {
        dismissConfirmation(true);
    }

    function confirmAction() {
        if (powerItem === null)
            return;

        const item = powerItem;
        dismissConfirmation(false);
        confirmed(item);
    }

    function dismissConfirmation(notifyCancellation) {
        if (!open)
            return;

        closing = true;
        open = false;
        closeTimer.restart();

        if (notifyCancellation)
            cancelled();
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    aboveWindows: true
    focusable: confirmation.open
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: confirmation.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"
    visible: open
    onOpenChanged: {
        if (open)
            keyHandler.forceActiveFocus();
    }

    HyprlandFocusGrab {
        active: confirmation.open
        windows: [confirmation]
        onCleared: confirmation.closeConfirmation()
    }

    Timer {
        id: closeTimer

        interval: 160
        repeat: false
        onTriggered: {
            confirmation.closing = false;
            confirmation.powerItem = null;
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#36000000"

        MouseArea {
            anchors.fill: parent
            onClicked: confirmation.closeConfirmation()
        }
    }

    Item {
        id: keyHandler

        anchors.fill: parent
        focus: confirmation.open
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape)
                confirmation.closeConfirmation();
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
                confirmation.confirmAction();

            event.accepted = true;
        }
    }

    Rectangle {
        id: dialogCard

        width: confirmation.dialogWidth - confirmation.overshootRoom * 2
        height: confirmation.dialogHeight - confirmation.overshootRoom * 2
        anchors.centerIn: parent
        radius: Tokens.radiusCard
        color: confirmation.backgroundColor
        border.color: confirmation.borderColor
        border.width: Tokens.borderThick
        opacity: confirmation.contentOpacity
        // Same entrance as PowerLaunchpad/WorkspaceManager/Settings.
        scale: confirmation.open ? 1 : Tokens.scaleModalEnter

        MouseArea {
            anchors.fill: parent
        }

        Column {
            anchors.fill: parent
            anchors.leftMargin: Tokens.padPanel
            anchors.rightMargin: Tokens.padPanel
            anchors.topMargin: Tokens.padPanel
            anchors.bottomMargin: Tokens.padPanel
            spacing: Tokens.space3

            Rectangle {
                width: Tokens.tileMedium
                height: Tokens.tileMedium
                anchors.horizontalCenter: parent.horizontalCenter
                radius: Tokens.radiusTile
                color: confirmation.powerItem ? Qt.rgba(confirmation.powerItem.accent.r, confirmation.powerItem.accent.g, confirmation.powerItem.accent.b, 0.16) : "transparent"
                border.color: confirmation.powerItem ? Qt.rgba(confirmation.powerItem.accent.r, confirmation.powerItem.accent.g, confirmation.powerItem.accent.b, 0.36) : "transparent"
                border.width: Tokens.borderThin

                SvgIcon {
                    anchors.centerIn: parent
                    iconName: confirmation.powerItem ? confirmation.powerItem.icon : "power"
                    iconSize: Tokens.iconLarge
                    opacity: 0.9
                }
            }

            Text {
                width: parent.width
                height: 22
                text: confirmation.powerItem ? "Confirm " + confirmation.powerItem.label + "?" : ""
                color: confirmation.powerItem && confirmation.powerItem.danger ? confirmation.dangerColor : confirmation.textColor
                font.family: confirmation.titleFamily
                font.pixelSize: Tokens.textTitle
                font.weight: Tokens.weightTitle
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            Row {
                width: parent.width
                height: Tokens.controlLarge
                spacing: Tokens.space2

                Rectangle {
                    width: (parent.width - parent.spacing) / 2
                    height: parent.height
                    radius: Tokens.radiusRow
                    color: cancelMouseArea.pressed ? confirmation.backgroundColorAlt : cancelMouseArea.containsMouse ? confirmation.mutedCardColor : "transparent"
                    border.color: cancelMouseArea.containsMouse ? confirmation.borderColor : confirmation.softBorderColor
                    border.width: Tokens.borderThin

                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        color: confirmation.textColor
                        font.family: confirmation.textFamily
                        font.pixelSize: Tokens.textBody
                        font.weight: Tokens.weightEmphasis
                    }

                    MouseArea {
                        id: cancelMouseArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: confirmation.closeConfirmation()
                    }
                }

                Rectangle {
                    width: (parent.width - parent.spacing) / 2
                    height: parent.height
                    radius: Tokens.radiusRow
                    color: confirmMouseArea.pressed ? confirmation.backgroundColorAlt : confirmMouseArea.containsMouse && confirmation.powerItem ? Qt.rgba(confirmation.powerItem.accent.r, confirmation.powerItem.accent.g, confirmation.powerItem.accent.b, 0.18) : "transparent"
                    border.color: confirmation.powerItem ? Qt.rgba(confirmation.powerItem.accent.r, confirmation.powerItem.accent.g, confirmation.powerItem.accent.b, confirmMouseArea.containsMouse ? 0.78 : 0.48) : "transparent"
                    border.width: Tokens.borderThin

                    Text {
                        anchors.centerIn: parent
                        text: "Confirm"
                        color: confirmation.powerItem ? confirmation.powerItem.accent : confirmation.textColor
                        font.family: confirmation.textFamily
                        font.pixelSize: Tokens.textBody
                        font.weight: Tokens.weightEmphasis
                    }

                    MouseArea {
                        id: confirmMouseArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: confirmation.confirmAction()
                    }
                }
            }
        }

        // The card is animated inside the full-screen layer so its entrance
        // and the backdrop are composited together.
        Behavior on opacity {
            NumberAnimation {
                duration: confirmation.open ? Tokens.durModalEnter : Tokens.durMedium
                easing.type: confirmation.open ? Tokens.easeStandard : Tokens.easeExit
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

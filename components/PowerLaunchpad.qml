import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

PanelWindow {
    id: powerLaunchpad

    signal confirmationRequested(var item)
    signal lockRequested()
    signal sleepRequested()

    property bool open: false
    property bool closing: false
    property var anchorWindow
    property color backgroundColor: "#92333F36"
    property color backgroundColorAlt: "#3A596756"
    property color borderColor: "#42FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color accentColor: "#8FEA63"
    property color accentAltColor: "#78E6B0"
    property color secondaryAccentColor: "#7DB7FF"
    property color tertiaryAccentColor: "#F0C66E"
    property color cardColor: "#2F596351"
    property color mutedCardColor: "#283F4A3F"
    property color activeFillColor: "#52D8E7B0"
    property color dangerColor: "#F26D6D"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property int textSize: 15
    property int barRadius: 22
    property int selectedPowerIndex: 0
    property var pendingPowerItem: null
    property real contentOpacity: open ? 1 : 0
    readonly property bool confirmationOpen: pendingPowerItem !== null
    readonly property int launchpadWidth: 380
    // Fits padPanel insets + header + five 44px action rows + divider.
    readonly property int launchpadHeight: 352
    readonly property var powerItems: [{
        "label": "Lock",
        "key": "1",
        "accent": powerLaunchpad.accentColor,
        "icon": "lock",
        "action": "lock-screen",
        "danger": false,
        "requiresConfirmation": false
    }, {
        "label": "Sleep",
        "key": "2",
        "accent": powerLaunchpad.accentAltColor,
        "icon": "moon",
        "action": "lock-sleep",
        "danger": false,
        "requiresConfirmation": false
    }, {
        "label": "Logout",
        "key": "3",
        "accent": powerLaunchpad.secondaryAccentColor,
        "icon": "log-out",
        "command": "hyprctl dispatch 'hl.dsp.exit()'",
        "danger": false,
        "requiresConfirmation": true
    }, {
        "label": "Reboot",
        "key": "4",
        "accent": powerLaunchpad.tertiaryAccentColor,
        "icon": "rotate-ccw",
        "command": "systemctl reboot",
        "danger": false,
        "requiresConfirmation": true
    }, {
        "label": "Shutdown",
        "key": "5",
        "accent": powerLaunchpad.dangerColor,
        "icon": "power",
        "command": "systemctl poweroff",
        "danger": true,
        "requiresConfirmation": true
    }]

    function fontSize(offset) {
        return Math.max(11, textSize + offset);
    }

    function toggle() {
        if (open) {
            closeLaunchpad();
            return;
        }

        closeTimer.stop();
        closing = false;
        pendingPowerItem = null;
        selectedPowerIndex = 0;
        open = true;
    }

    function closeLaunchpad() {
        if (!open)
            return;

        closing = true;
        open = false;
        closeTimer.restart();
    }

    function requestPowerAction(item) {
        if (item.requiresConfirmation) {
            pendingPowerItem = item;
            closeLaunchpad();
            return;
        }

        runPowerAction(item);
    }

    function runPowerAction(item) {
        pendingPowerItem = null;
        closeLaunchpad();

        if (item.action === "lock-screen") {
            powerLaunchpad.lockRequested();
            return;
        }

        if (item.action === "lock-sleep") {
            powerLaunchpad.sleepRequested();
            return;
        }

        commandProcess.exec(["/usr/bin/bash", "-lc", item.command]);
    }

    function runPowerActionAt(index) {
        if (index < 0 || index >= powerItems.length)
            return;

        requestPowerAction(powerItems[index]);
    }

    function cancelPendingPowerAction() {
        pendingPowerItem = null;
    }

    function moveSelection(delta) {
        const count = powerItems.length;
        if (count <= 0)
            return;

        selectedPowerIndex = (selectedPowerIndex + delta + count) % count;
    }

    function animateShortcutHint(key) {
        if (key === "up")
            upShortcut.press(0, -1);
        else if (key === "down")
            downShortcut.press(0, 1);
        else if (key === "enter")
            enterShortcut.press(0, 0);
        else if (key === "escape")
            escapeShortcut.press(0, 0);
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    aboveWindows: true
    focusable: powerLaunchpad.open
    color: "transparent"
    // Unmaps immediately on close instead of staying mapped through a QML
    // opacity fade — Hyprland's layersOut animation owns the exit fade for
    // this layer surface, including its blur.
    visible: open
    onOpenChanged: {
        if (open)
            keyHandler.forceActiveFocus();
    }

    HyprlandFocusGrab {
        active: powerLaunchpad.open
        windows: [powerLaunchpad]
        onCleared: powerLaunchpad.closeLaunchpad()
    }

    Timer {
        id: closeTimer

        interval: 160
        repeat: false
        onTriggered: {
            powerLaunchpad.closing = false;

            if (powerLaunchpad.pendingPowerItem !== null)
                powerLaunchpad.confirmationRequested(powerLaunchpad.pendingPowerItem);
        }
    }

    Process {
        id: commandProcess
    }

    Item {
        id: keyHandler

        anchors.fill: parent
        focus: powerLaunchpad.open
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                powerLaunchpad.animateShortcutHint("escape");
                powerLaunchpad.closeLaunchpad();
                event.accepted = true;
            } else if (event.key === Qt.Key_Up) {
                powerLaunchpad.moveSelection(-1);
                powerLaunchpad.animateShortcutHint("up");
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                powerLaunchpad.moveSelection(1);
                powerLaunchpad.animateShortcutHint("down");
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                powerLaunchpad.animateShortcutHint("enter");
                powerLaunchpad.runPowerActionAt(powerLaunchpad.selectedPowerIndex);
                event.accepted = true;
            } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_5) {
                powerLaunchpad.runPowerActionAt(event.key - Qt.Key_1);
                event.accepted = true;
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#36000000"
        opacity: powerLaunchpad.contentOpacity

        MouseArea {
            anchors.fill: parent
            enabled: powerLaunchpad.open
            onClicked: powerLaunchpad.closeLaunchpad()
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Tokens.durMedium
                easing.type: powerLaunchpad.open ? Tokens.easeStandard : Tokens.easeExit
            }
        }
    }

    Rectangle {
        id: panel

        width: powerLaunchpad.launchpadWidth
        height: powerLaunchpad.launchpadHeight
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        radius: Tokens.radiusCard
        color: powerLaunchpad.backgroundColor
        border.color: powerLaunchpad.borderColor
        border.width: Tokens.borderThick
        opacity: powerLaunchpad.contentOpacity
        // Was 0.985 to keep the per-frame step small, which no longer holds:
        // durModalEnter is 140-280ms depending on the preset, so 0.96 moves
        // this panel's 360px width by under a pixel per frame at 60Hz.
        scale: powerLaunchpad.open ? 1 : Tokens.scaleModalEnter
        clip: true

        Column {
            anchors.fill: parent
            anchors.leftMargin: Tokens.padPanel
            anchors.rightMargin: Tokens.padPanel
            anchors.topMargin: Tokens.padPanel
            anchors.bottomMargin: Tokens.padPanel
            spacing: Tokens.space2

            Row {
                width: parent.width
                height: 24
                spacing: Tokens.space2

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "power"
                    iconSize: Tokens.iconMedium
                    opacity: 0.82
                }

                Text {
                    height: parent.height
                    text: "Power"
                    color: powerLaunchpad.textColor
                    font.family: powerLaunchpad.titleFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightTitle
                    verticalAlignment: Text.AlignVCenter
                }

            }

            Repeater {
                model: powerLaunchpad.powerItems.slice(0, 4)

                PowerActionRow {
                    required property var modelData
                    required property int index

                    width: parent.width
                    // Shared list-row height across the shell (Tokens has no 44).
                    height: 44
                    label: modelData.label
                    keyLabel: modelData.key
                    iconName: modelData.icon
                    actionColor: modelData.accent
                    danger: modelData.danger
                    selected: index === powerLaunchpad.selectedPowerIndex
                    onClicked: powerLaunchpad.requestPowerAction(modelData)
                }
            }

            Rectangle {
                width: parent.width
                height: Tokens.borderThin
                color: powerLaunchpad.softBorderColor
            }

            PowerActionRow {
                width: parent.width
                // Shared list-row height across the shell (Tokens has no 44).
                height: 44
                label: powerLaunchpad.powerItems[4].label
                keyLabel: powerLaunchpad.powerItems[4].key
                iconName: powerLaunchpad.powerItems[4].icon
                actionColor: powerLaunchpad.powerItems[4].accent
                danger: true
                selected: powerLaunchpad.selectedPowerIndex === 4
                onClicked: powerLaunchpad.requestPowerAction(powerLaunchpad.powerItems[4])
            }

        }

        // The card only renders its entrance while `open` is true. The
        // full-screen layer may remain mapped for a confirmation backdrop, so
        // a close-direction frame must still stay invisible through opacity.
        //
        // Animators rather than NumberAnimations: these run on the render
        // thread, so the entrance keeps interpolating even when the GUI thread
        // is held up by another client. Nothing binds to this Rectangle's
        // opacity/scale, so the Animators not publishing intermediate values
        // back to the QML properties costs us nothing.
        Behavior on opacity {
            OpacityAnimator {
                duration: powerLaunchpad.open ? Tokens.durModalEnter : Tokens.durMedium
                easing.type: powerLaunchpad.open ? Tokens.easeStandard : Tokens.easeExit
            }
        }

        Behavior on scale {
            NumberAnimation {
                // Keep the entrance curve independent from the backdrop's
                // visibility. A pending confirmation can keep the layer mapped
                // after `open` becomes false while the card opacity fades out.
                duration: Tokens.durModalEnter
                easing.type: Tokens.easeEmphasis
                easing.overshoot: Tokens.overshootModal
            }
        }
    }

    Row {
        id: shortcutHint

        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.space4
        spacing: Tokens.space2
        opacity: powerLaunchpad.contentOpacity

        Row {
            spacing: Tokens.space1

            ShortcutHintKey {
                id: upShortcut

                text: "↑"
                hintColor: powerLaunchpad.mutedTextColor
                hintFontFamily: powerLaunchpad.textFamily
                hintOutlineColor: powerLaunchpad.backgroundColor
            }

            ShortcutHintKey {
                id: downShortcut

                text: "↓"
                hintColor: powerLaunchpad.mutedTextColor
                hintFontFamily: powerLaunchpad.textFamily
                hintOutlineColor: powerLaunchpad.backgroundColor
            }

            Text {
                text: "move"
                color: powerLaunchpad.mutedTextColor
                font.family: powerLaunchpad.textFamily
                font.pixelSize: Tokens.textCaption
                style: Text.Outline
                styleColor: powerLaunchpad.backgroundColor
            }
        }

        Text {
            text: "·"
            color: powerLaunchpad.mutedTextColor
            font.family: powerLaunchpad.textFamily
            font.pixelSize: Tokens.textCaption
            style: Text.Outline
            styleColor: powerLaunchpad.backgroundColor
        }

        Row {
            spacing: Tokens.space1

            ShortcutHintKey {
                id: enterShortcut

                text: "Enter"
                hintColor: powerLaunchpad.mutedTextColor
                hintFontFamily: powerLaunchpad.textFamily
                hintOutlineColor: powerLaunchpad.backgroundColor
            }

            Text {
                text: "run"
                color: powerLaunchpad.mutedTextColor
                font.family: powerLaunchpad.textFamily
                font.pixelSize: Tokens.textCaption
                style: Text.Outline
                styleColor: powerLaunchpad.backgroundColor
            }
        }

        Text {
            text: "·"
            color: powerLaunchpad.mutedTextColor
            font.family: powerLaunchpad.textFamily
            font.pixelSize: Tokens.textCaption
            style: Text.Outline
            styleColor: powerLaunchpad.backgroundColor
        }

        Row {
            spacing: Tokens.space1

            ShortcutHintKey {
                id: escapeShortcut

                text: "Esc"
                hintColor: powerLaunchpad.mutedTextColor
                hintFontFamily: powerLaunchpad.textFamily
                hintOutlineColor: powerLaunchpad.backgroundColor
            }

            Text {
                text: "close"
                color: powerLaunchpad.mutedTextColor
                font.family: powerLaunchpad.textFamily
                font.pixelSize: Tokens.textCaption
                style: Text.Outline
                styleColor: powerLaunchpad.backgroundColor
            }
        }
    }

    component PowerActionRow: Rectangle {
        id: actionRow

        property string label: ""
        property string keyLabel: ""
        property string iconName: ""
        property bool danger: false
        property bool selected: false
        property color actionColor: "#8FEA63"

        signal clicked()

        radius: Tokens.radiusRow
        color: mouseArea.pressed ? powerLaunchpad.backgroundColorAlt : selected ? powerLaunchpad.activeFillColor : mouseArea.containsMouse ? powerLaunchpad.mutedCardColor : "transparent"
        border.color: selected ? powerLaunchpad.borderColor : mouseArea.containsMouse ? powerLaunchpad.softBorderColor : "transparent"
        border.width: Tokens.borderThin

        Rectangle {
            width: Tokens.tileSmall
            height: Tokens.tileSmall
            anchors.left: parent.left
            anchors.leftMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            radius: Tokens.radiusTile
            color: Qt.rgba(actionRow.actionColor.r, actionRow.actionColor.g, actionRow.actionColor.b, actionRow.danger ? 0.16 : 0.14)
            border.color: Qt.rgba(actionRow.actionColor.r, actionRow.actionColor.g, actionRow.actionColor.b, actionRow.danger ? 0.36 : 0.28)
            border.width: Tokens.borderThin

            SvgIcon {
                anchors.centerIn: parent
                iconName: actionRow.iconName
                iconSize: Tokens.iconSmall
                opacity: 0.82
            }
        }

        Text {
            anchors.left: parent.left
            // Clears the leading icon tile: inset + tile + gap.
            anchors.leftMargin: Tokens.space2 * 2 + Tokens.tileSmall
            anchors.right: keyBadge.left
            anchors.rightMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            text: actionRow.label
            color: actionRow.danger ? powerLaunchpad.dangerColor : powerLaunchpad.textColor
            font.family: powerLaunchpad.textFamily
            font.pixelSize: Tokens.textBody
            font.weight: Tokens.weightEmphasis
            font.letterSpacing: 0
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        Rectangle {
            id: keyBadge

            width: 24
            height: 20
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            radius: Tokens.radiusChip
            color: powerLaunchpad.mutedCardColor
            border.color: (mouseArea.containsMouse || actionRow.selected) ? powerLaunchpad.borderColor : powerLaunchpad.softBorderColor
            border.width: Tokens.borderThin

            Text {
                anchors.fill: parent
                text: actionRow.keyLabel
                color: actionRow.danger ? powerLaunchpad.dangerColor : powerLaunchpad.mutedTextColor
                font.family: powerLaunchpad.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightEmphasis
                font.letterSpacing: 0
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }

        MouseArea {
            id: mouseArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: powerLaunchpad.selectedPowerIndex = Number(actionRow.keyLabel) - 1
            onClicked: actionRow.clicked()
        }

        Behavior on color {
            ColorAnimation {
                duration: Tokens.durFast
                easing.type: Tokens.easeStandard
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Tokens.durFast
                easing.type: Tokens.easeStandard
            }
        }
    }
}

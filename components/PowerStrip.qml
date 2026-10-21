import QtQuick

Item {
    id: powerStrip

    signal closeRequested()
    signal lockRequested()
    signal sleepRequested()
    signal sessionEndRequested(string label, string command)

    property bool shown: false
    property bool entering: false
    property int enterDelay: 0
    property int enterDuration: 120
    property int exitDuration: 90
    readonly property int stripHeight: 84
    // Square tiles are clearly inset from the strip. The inset equals the gap,
    // and the tile radius is the bar's radius minus the inset so the corners
    // stay concentric. Larger tiles (76px, then 68px) read as too heavy.
    readonly property int cellInset: Tokens.space3
    readonly property int cellGap: Tokens.space3
    readonly property int cellSize: stripHeight - cellInset * 2
    readonly property int cellRadius: Tokens.radiusBar - cellInset
    readonly property int cellIconSize: 24
    // 60px collapsed + 60 = 120px: the widest name ("Shutdown", 55px
    // measured) + icon + a Tokens.space2 gap, with ~16px either side. One
    // width for every tile, so the bar holds still while the pointer slides
    // from tile to tile.
    readonly property int cellExpandExtra: 60
    // The confirm view's side padding. Its content is 28-32px tall in an
    // 84px strip, so the tiles' 12px inset reads as cramped there.
    readonly property int confirmInset: Tokens.space5
    readonly property int confirmExtraWidth: (confirmInset - cellInset) * 2
    readonly property int baseWidth: cellSize * 5 + cellGap * 4 + cellInset * 2
    readonly property int stripWidth: baseWidth + expandedExtra
    readonly property bool confirming: confirmIndex >= 0

    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color accentColor: "#8FEA63"
    property color accentAltColor: "#78E6B0"
    property color secondaryAccentColor: "#7DB7FF"
    property color tertiaryAccentColor: "#F0C66E"
    property color dangerColor: "#F26D6D"
    property color borderColor: "#33FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color hoverFillColor: "#2F596351"
    property color activeFillColor: "#52D8E7B0"
    property color pressedFillColor: "#28FFFFFF"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"

    property int selectedIndex: -1
    // The tile under the pointer. Purely visual, and kept while the pointer
    // crosses the gaps between tiles - dropping it there would shrink the
    // bar and slide a different tile under the pointer on every crossing.
    property int hoveredIndex: -1
    // How many px the strip is widened by. Assigned by syncExpansion(), never
    // bound: CenterBar's width Behavior reads its curve when stripWidth
    // changes, so resizeRequested() has to reach CenterBar before it moves.
    property int expandedExtra: 0
    property bool resetting: false
    property int confirmIndex: -1
    property int shownConfirmIndex: -1

    signal resizeRequested()

    readonly property var powerItems: [{
        "label": "Lock", "icon": "lock", "accent": powerStrip.accentColor,
        "danger": false, "command": "", "confirmTitle": "", "outroLabel": ""
    }, {
        "label": "Sleep", "icon": "moon", "accent": powerStrip.accentAltColor,
        "danger": false, "command": "", "confirmTitle": "", "outroLabel": ""
    }, {
        "label": "Logout", "icon": "log-out", "accent": powerStrip.secondaryAccentColor,
        "danger": false, "command": "hyprctl dispatch 'hl.dsp.exit()'", "confirmTitle": "Log out now?", "outroLabel": "Logging out"
    }, {
        "label": "Reboot", "icon": "rotate-ccw", "accent": powerStrip.tertiaryAccentColor,
        "danger": false, "command": "systemctl reboot", "confirmTitle": "Reboot now?", "outroLabel": "Restarting"
    }, {
        "label": "Shutdown", "icon": "power", "accent": powerStrip.dangerColor,
        "danger": true, "command": "systemctl poweroff", "confirmTitle": "Shut down now?", "outroLabel": "Shutting down"
    }]

    function activate(index) {
        if (index < 0 || index >= powerItems.length)
            return;

        if (index >= 2) {
            confirmIndex = index;
            shownConfirmIndex = index;
            selectedIndex = index;
            return;
        }

        run(index);
    }

    function run(index) {
        if (index < 0 || index >= powerItems.length)
            return;

        const item = powerItems[index];
        closeRequested();
        if (index === 0) {
            lockRequested();
        } else if (index === 1) {
            sleepRequested();
        } else {
            sessionEndRequested(item.outroLabel, item.command);
        }
    }

    function syncExpansion() {
        if (!shown || resetting)
            return;

        const hovered = hoveredIndex >= 0 ? 1 : 0;
        const selected = selectedIndex >= 0 && selectedIndex !== hoveredIndex ? 1 : 0;
        // confirmIndex, not `confirming`: this runs from confirmIndex's own
        // change handler, before that binding is guaranteed to have updated.
        const extra = confirmIndex >= 0 ? cellExpandExtra + confirmExtraWidth
                                        : cellExpandExtra * (hovered + selected);
        if (extra === expandedExtra)
            return;

        resizeRequested();
        expandedExtra = extra;
    }

    onHoveredIndexChanged: syncExpansion()
    onSelectedIndexChanged: syncExpansion()

    onConfirmIndexChanged: {
        if (confirmIndex >= 0)
            shownConfirmIndex = confirmIndex;
        syncExpansion();
    }

    onShownChanged: {
        if (shown) {
            // Quietly: this runs inside the bar's opening resize, which must
            // keep its own curve (see resizeRequested in CenterBar).
            resetting = true;
            selectedIndex = -1;
            hoveredIndex = -1;
            confirmIndex = -1;
            expandedExtra = 0;
            resetting = false;
            keyHandler.forceActiveFocus();
        }
    }

    clip: true
    enabled: shown

    // The root fills the bar, so this is "the pointer left the bar". Only
    // while the strip is shown: an enabled HoverHandler here takes every
    // hover event away from the header row and the control center stacked
    // under this item (measured on Qt 6.12; `blocking` being false does not
    // change it, nor does this item being disabled). Their buttons then get
    // no hover at all, and one that was clicked keeps containsMouse for good.
    HoverHandler {
        enabled: powerStrip.shown
        onHoveredChanged: {
            if (!hovered)
                powerStrip.hoveredIndex = -1;
        }
    }

    Item {
        id: content

        width: powerStrip.stripWidth
        height: powerStrip.stripHeight
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        opacity: powerStrip.shown ? 1 : 0
        scale: powerStrip.shown ? 1 : 0.96
        visible: opacity > 0

        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation { duration: powerStrip.entering ? powerStrip.enterDelay : 0 }
                NumberAnimation {
                    duration: powerStrip.entering ? powerStrip.enterDuration : powerStrip.exitDuration
                    easing.type: Tokens.easeStandard
                }
            }
        }

        Behavior on scale {
            SequentialAnimation {
                PauseAnimation { duration: powerStrip.entering ? powerStrip.enterDelay : 0 }
                NumberAnimation {
                    duration: powerStrip.entering ? powerStrip.enterDuration : powerStrip.exitDuration
                    easing.type: Tokens.easeStandard
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            z: 0
        }

        Item {
            id: keyHandler

            anchors.fill: parent
            focus: powerStrip.shown
            Keys.onPressed: function(event) {
                if (powerStrip.confirming) {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                        powerStrip.run(powerStrip.confirmIndex);
                    else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Backspace)
                        powerStrip.confirmIndex = -1;
                    event.accepted = true;
                    return;
                }

                if (event.key === Qt.Key_Escape) {
                    powerStrip.closeRequested();
                } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                    powerStrip.selectedIndex = (powerStrip.selectedIndex + 1) % powerStrip.powerItems.length;
                } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                    powerStrip.selectedIndex = powerStrip.selectedIndex < 0
                            ? powerStrip.powerItems.length - 1
                            : (powerStrip.selectedIndex + powerStrip.powerItems.length - 1) % powerStrip.powerItems.length;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    if (powerStrip.selectedIndex >= 0)
                        powerStrip.activate(powerStrip.selectedIndex);
                } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_5) {
                    powerStrip.activate(event.key - Qt.Key_1);
                } else {
                    event.accepted = false;
                    return;
                }

                event.accepted = true;
            }
        }

        Item {
            id: listView

            anchors.fill: parent
            opacity: powerStrip.confirming ? 0 : 1
            visible: opacity > 0
            enabled: !powerStrip.confirming

            Behavior on opacity {
                NumberAnimation { duration: Tokens.durMedium; easing.type: Tokens.easeStandard }
            }

            Row {
                anchors.centerIn: parent
                spacing: powerStrip.cellGap

                Repeater {
                    model: powerStrip.powerItems.length

                    PowerCell {
                        itemIndex: index
                        itemLabel: powerStrip.powerItems[index].label
                        itemIcon: powerStrip.powerItems[index].icon
                        itemAccent: powerStrip.powerItems[index].accent
                        itemDanger: powerStrip.powerItems[index].danger
                        selected: powerStrip.selectedIndex === index
                    }
                }
            }
        }

        Item {
            id: confirmView

            anchors.fill: parent
            opacity: powerStrip.confirming ? 1 : 0
            visible: opacity > 0
            enabled: powerStrip.confirming

            Behavior on opacity {
                NumberAnimation { duration: Tokens.durMedium; easing.type: Tokens.easeStandard }
            }

            readonly property var pendingItem: powerStrip.shownConfirmIndex >= 0
                    ? powerStrip.powerItems[powerStrip.shownConfirmIndex] : powerStrip.powerItems[2]

            Rectangle {
                id: confirmIconTile

                width: Tokens.tileSmall
                height: Tokens.tileSmall
                anchors.left: parent.left
                anchors.leftMargin: powerStrip.confirmInset
                anchors.verticalCenter: parent.verticalCenter
                radius: Tokens.radiusTile
                color: Qt.rgba(confirmView.pendingItem.accent.r, confirmView.pendingItem.accent.g,
                               confirmView.pendingItem.accent.b, confirmView.pendingItem.danger ? 0.16 : 0.14)
                border.color: Qt.rgba(confirmView.pendingItem.accent.r, confirmView.pendingItem.accent.g,
                                      confirmView.pendingItem.accent.b, confirmView.pendingItem.danger ? 0.36 : 0.28)
                border.width: Tokens.borderThin

                SvgIcon {
                    anchors.centerIn: parent
                    iconName: confirmView.pendingItem.icon
                    iconSize: Tokens.iconSmall
                    opacity: 0.82
                }
            }

            Column {
                anchors.left: confirmIconTile.right
                anchors.leftMargin: Tokens.space2
                anchors.right: buttonRow.left
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space1

                Text {
                    width: parent.width
                    text: confirmView.pendingItem.confirmTitle
                    color: powerStrip.textColor
                    font.family: powerStrip.titleFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightTitle
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    // The confirm view is 456px wide (one widened tile plus
                    // confirmExtraWidth), leaving 215px between the
                    // icon and the buttons - enough for this 178px hint.
                    text: "Enter to confirm · Esc to go back"
                    color: powerStrip.mutedTextColor
                    font.family: powerStrip.textFamily
                    font.pixelSize: Tokens.textCaption
                    elide: Text.ElideRight
                }
            }

            Row {
                id: buttonRow

                anchors.right: parent.right
                anchors.rightMargin: powerStrip.confirmInset
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space2

                ConfirmButton {
                    label: "Cancel"
                    neutral: true
                    onClicked: powerStrip.confirmIndex = -1
                }

                ConfirmButton {
                    label: confirmView.pendingItem.label
                    accent: confirmView.pendingItem.accent
                    danger: confirmView.pendingItem.danger
                    onClicked: powerStrip.run(powerStrip.confirmIndex)
                }
            }
        }
    }

    component PowerCell: Rectangle {
        id: cell

        property int itemIndex: -1
        property string itemLabel: ""
        property string itemIcon: ""
        property color itemAccent: powerStrip.accentColor
        property bool itemDanger: false
        property bool selected: false
        readonly property bool hovered: powerStrip.hoveredIndex === itemIndex
        readonly property bool expanded: hovered || selected
        // 0 collapsed .. 1 widened. This one number drives the width, the
        // icon's slide and the name's fade, and animates on the curve the bar
        // uses for the same resize (durBarCollapse / easeStandard, which
        // resizeRequested() makes CenterBar pick), so the row of tiles and
        // the bar around it stay flush frame by frame.
        property real reveal: expanded ? 1 : 0
        readonly property real restIconX: (powerStrip.cellSize - powerStrip.cellIconSize) / 2
        // From the final geometry, not the animating width: icon + name
        // centred in the widened tile.
        readonly property real expandedIconX: (powerStrip.cellSize + powerStrip.cellExpandExtra
                                               - powerStrip.cellIconSize - Tokens.space2 - cellLabel.implicitWidth) / 2

        width: powerStrip.cellSize + powerStrip.cellExpandExtra * reveal
        height: powerStrip.cellSize
        radius: powerStrip.cellRadius
        // The name is laid out at its final place and uncovered as the tile grows.
        clip: true
        color: Qt.rgba(itemAccent.r, itemAccent.g, itemAccent.b,
                       mouseArea.pressed ? 0.36
                       : selected ? 0.30
                       : hovered ? 0.22
                       : itemDanger ? 0.16 : 0.14)
        border.width: Tokens.borderThin
        border.color: Qt.rgba(itemAccent.r, itemAccent.g, itemAccent.b,
                              selected ? 0.90
                              : hovered ? 0.50
                              : itemDanger ? 0.36 : 0.28)

        Behavior on reveal {
            NumberAnimation { duration: Tokens.durBarCollapse; easing.type: Tokens.easeStandard }
        }

        SvgIcon {
            id: cellIcon

            // Vertical centring comes from SvgIcon itself.
            x: cell.restIconX + (cell.expandedIconX - cell.restIconX) * cell.reveal
            iconName: cell.itemIcon
            iconSize: powerStrip.cellIconSize
            opacity: 0.82 + 0.18 * cell.reveal
        }

        Text {
            id: cellLabel

            x: cellIcon.x + cellIcon.width + Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            text: cell.itemLabel
            color: cell.itemDanger ? powerStrip.dangerColor : powerStrip.textColor
            opacity: cell.reveal
            font.family: powerStrip.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightEmphasis
        }

        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: Tokens.space2
            anchors.topMargin: Tokens.space1 + Tokens.space0
            text: String(cell.itemIndex + 1)
            color: powerStrip.mutedTextColor
            opacity: 0.7
            font.family: powerStrip.textFamily
            font.pixelSize: Tokens.textCaption
            horizontalAlignment: Text.AlignRight
        }

        MouseArea {
            id: mouseArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            // Only ever sets it; leaving the bar clears it (see the root HoverHandler).
            onContainsMouseChanged: {
                if (containsMouse)
                    powerStrip.hoveredIndex = cell.itemIndex;
            }
            onClicked: powerStrip.activate(cell.itemIndex)
        }

        Behavior on color {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Behavior on border.color {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }
    }

    component ConfirmButton: Rectangle {
        property string label: ""
        property bool neutral: false
        property color accent: powerStrip.accentColor
        property bool danger: false
        signal clicked()

        width: buttonText.implicitWidth + Tokens.space3 * 2
        height: Tokens.controlMedium
        radius: Tokens.radiusChip
        color: mouseArea.pressed ? powerStrip.pressedFillColor
               : neutral ? (mouseArea.containsMouse ? powerStrip.hoverFillColor : "transparent")
               : Qt.rgba(accent.r, accent.g, accent.b, mouseArea.containsMouse ? 0.28 : 0.18)
        border.width: Tokens.borderThin
        border.color: neutral ? powerStrip.softBorderColor
                      : Qt.rgba(accent.r, accent.g, accent.b, 0.4)

        Text {
            id: buttonText

            anchors.centerIn: parent
            text: label
            color: !neutral && danger ? powerStrip.dangerColor : powerStrip.textColor
            font.family: powerStrip.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightEmphasis
        }

        MouseArea {
            id: mouseArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }
}

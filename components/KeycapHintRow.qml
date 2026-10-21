import QtQuick
import QtQuick.Effects

Item {
    id: root

    property var groups: []
    property color textColor: "#F2F5F7"
    property color accentColor: "#8FEA63"
    property string fontFamily: ""
    // Labels whose key is physically down right now. Replaced, never mutated, so bindings see it.
    property var heldKeys: ({})
    // Labels shown for a moment by flash(): keys whose release never reaches the hint row.
    property var flashedKeys: ({})
    // Every piece of the row (separator, keycaps, label) shares this height and centres on it;
    // Row only lays out horizontally and would otherwise top-align texts of different heights.
    readonly property int keyHeight: Tokens.textSmall + Tokens.space2
    // A pale accent (the near-white palettes) needs a dark label while a key is lit.
    readonly property bool accentIsLight: 0.2126 * accentColor.r + 0.7152 * accentColor.g + 0.0722 * accentColor.b > 0.6

    // Emitted when a group with `clickable: true` is clicked; carries that group object.
    signal activated(var group)

    implicitWidth: hints.implicitWidth
    implicitHeight: hints.implicitHeight

    function withKey(map, key, on) {
        const next = Object.assign({}, map);
        if (on)
            next[key] = true;
        else
            delete next[key];
        return next;
    }

    // Lit while the key is down: call press() on key press and release() on key release.
    // Auto-repeat presses are harmless (the key just stays lit).
    function press(key) {
        if (key.length === 0)
            return;
        heldKeys = withKey(heldKeys, key, true);
        // A release can land on a surface that has since gone away or moved focus.
        stuckTimer.restart();
    }

    function release(key) {
        if (key.length > 0 && heldKeys[key])
            heldKeys = withKey(heldKeys, key, false);
    }

    // For triggers with no key release to follow (clicks, global shortcuts). A key that is
    // already held through press() stays as it is.
    function flash(key) {
        if (key.length === 0 || heldKeys[key])
            return;
        flashedKeys = withKey(flashedKeys, key, true);
        flashTimer.restart();
    }

    Timer { id: flashTimer; interval: Tokens.durMedium; onTriggered: root.flashedKeys = ({}) }
    Timer { id: stuckTimer; interval: 4000; onTriggered: root.heldKeys = ({}) }

    onVisibleChanged: {
        heldKeys = ({});
        flashedKeys = ({});
    }

    Row {
        id: hints
        spacing: Tokens.space2

        Repeater {
            id: groupRepeater
            model: root.groups || []

            delegate: Item {
                id: groupItem
                required property var modelData
                required property int index

                width: groupContent.implicitWidth
                height: root.keyHeight

                Row {
                    id: groupContent
                    height: root.keyHeight
                    spacing: Tokens.space1

                    Rectangle {
                        visible: groupItem.index > 0
                        width: visible ? Tokens.textSmall + Tokens.space1 : 0
                        height: root.keyHeight
                        anchors.verticalCenter: parent.verticalCenter
                        color: "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "·"
                            color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.45)
                            font.family: root.fontFamily
                            font.pixelSize: Tokens.textSmall
                            layer.enabled: true
                            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#99000000"; shadowBlur: 0.6; shadowVerticalOffset: 1 }
                        }
                    }

                    Row {
                        height: root.keyHeight
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.space1
                        Repeater {
                            id: capRepeater
                            model: groupItem.modelData.keys || []
                            delegate: Rectangle {
                                id: cap
                                required property string modelData
                                property string keyLabel: modelData
                                readonly property bool flashing: root.heldKeys[keyLabel] === true || root.flashedKeys[keyLabel] === true
                                implicitWidth: Math.max(Tokens.textSmall + Tokens.space2, keyText.implicitWidth + Tokens.space3)
                                width: implicitWidth
                                height: root.keyHeight
                                anchors.verticalCenter: parent.verticalCenter
                                radius: 5
                                // Off is the accent at zero alpha, not "transparent" (black at zero
                                // alpha): animating from that passes through a dark grey.
                                color: flashing ? root.accentColor : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0)
                                border.width: 1
                                border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.35)
                                // Lights up almost at once on press, fades out on release.
                                Behavior on color { ColorAnimation { duration: cap.flashing ? Tokens.durFast / 2 : Tokens.durMedium } }
                                Text {
                                    id: keyText
                                    anchors.centerIn: parent
                                    text: cap.keyLabel
                                    color: cap.flashing && root.accentIsLight ? Qt.darker(root.accentColor, 4) : root.textColor
                                    Behavior on color { ColorAnimation { duration: cap.flashing ? Tokens.durFast / 2 : Tokens.durMedium } }
                                    font.family: root.fontFamily
                                    font.pixelSize: Tokens.textCaption
                                    layer.enabled: true
                                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#99000000"; shadowBlur: 0.6; shadowVerticalOffset: 1 }
                                }
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: groupItem.modelData.label || ""
                            color: groupItem.modelData.labelColor !== undefined
                                ? groupItem.modelData.labelColor
                                : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.70)
                            font.family: root.fontFamily
                            font.pixelSize: Tokens.textSmall
                            layer.enabled: true
                            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#99000000"; shadowBlur: 0.6; shadowVerticalOffset: 1 }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    visible: groupItem.modelData.clickable === true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activated(groupItem.modelData)
                }
            }
        }
    }
}

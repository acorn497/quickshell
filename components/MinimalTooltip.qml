import QtQuick
import Quickshell

Item {
    id: tooltip

    property Item anchorItem: parent
    property string text: ""
    property color backgroundColor: "#F0333F36"
    property color borderColor: "#42FFFFFF"
    property color textColor: "#F4FAEE"
    property string textFamily: "SF Pro Text"
    property string direction: "bottom"
    property int delay: 520
    property int timeout: 0
    property bool ready: false
    // Hosts bind `visible` to their hover state, and a MouseArea goes on
    // being hovered after an ancestor is disabled, for as long as the pointer
    // rests on it: the header row stays under the pointer, faded out and
    // disabled, once a click on it has opened the control center. A hover
    // therefore counts only from a fresh start made while enabled, and being
    // disabled ends it; re-enabling does not bring it back.
    property bool armed: false
    readonly property bool wanted: armed && text.length > 0

    width: 0
    height: 0

    Component.onCompleted: armed = visible && enabled

    onVisibleChanged: armed = visible && enabled

    onEnabledChanged: {
        if (!enabled)
            armed = false;
    }

    onWantedChanged: {
        if (wanted) {
            hideTimer.stop();
            revealTimer.restart();
        } else {
            revealTimer.stop();
            hideTimer.stop();
            ready = false;
        }
    }

    onTextChanged: {
        if (wanted)
            revealTimer.restart();
    }

    Timer {
        id: revealTimer

        interval: tooltip.delay
        repeat: false
        onTriggered: {
            tooltip.ready = tooltip.wanted;
            if (tooltip.ready && tooltip.timeout > 0)
                hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer

        interval: tooltip.timeout
        repeat: false
        onTriggered: tooltip.ready = false
    }

    PopupWindow {
        id: popup

        readonly property bool horizontal: tooltip.direction === "left" || tooltip.direction === "right"
        readonly property int gap: 7
        readonly property int horizontalPadding: Tokens.space2
        readonly property int verticalPadding: Tokens.space1
        readonly property int bubbleWidth: Math.ceil(label.implicitWidth) + horizontalPadding * 2
        readonly property int bubbleHeight: Math.ceil(label.implicitHeight) + verticalPadding * 2

        anchor.item: tooltip.anchorItem
        anchor.edges: tooltip.direction === "top" ? Edges.Top : tooltip.direction === "left" ? Edges.Left : tooltip.direction === "right" ? Edges.Right : Edges.Bottom
        anchor.gravity: tooltip.direction === "top" ? Edges.Top : tooltip.direction === "left" ? Edges.Left : tooltip.direction === "right" ? Edges.Right : Edges.Bottom
        implicitWidth: bubbleWidth + (horizontal ? gap : 0)
        implicitHeight: bubbleHeight + (horizontal ? 0 : gap)
        color: "transparent"
        visible: tooltip.ready && tooltip.wanted && tooltip.anchorItem !== null
        grabFocus: false

        Rectangle {
            x: tooltip.direction === "right" ? popup.gap : 0
            y: tooltip.direction === "bottom" ? popup.gap : 0
            width: popup.bubbleWidth
            height: popup.bubbleHeight
            radius: Tokens.radiusChip
            color: tooltip.backgroundColor
            border.color: tooltip.borderColor
            border.width: Tokens.borderThin

            Text {
                id: label

                anchors.fill: parent
                anchors.leftMargin: popup.horizontalPadding
                anchors.rightMargin: popup.horizontalPadding
                text: tooltip.text
                color: tooltip.textColor
                font.family: tooltip.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightEmphasis
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}

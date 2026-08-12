import QtQuick

Item {
    id: statusIcon

    property bool active: false
    property string iconName: ""
    property int iconSize: Tokens.iconSmall
    property real slotWidth: 20
    property real iconOpacity: 0.9
    property int barResizeDuration: 180
    property int iconAnimationDuration: 150
    property real hiddenOffset: 7
    property bool spaceReserved: false
    property color iconColor: "#E7ECD8"
    property string tooltipText: ""
    property string tooltipDirection: "bottom"
    property color tooltipBackgroundColor: "#F0333F36"
    property color tooltipBorderColor: "#42FFFFFF"
    property color tooltipTextColor: "#F4FAEE"
    property string tooltipTextFamily: "SF Pro Text"

    width: spaceReserved ? slotWidth : 0
    height: Tokens.controlSmall
    visible: spaceReserved || iconVisual.opacity > 0.001

    function show() {
        const needsResize = !spaceReserved;
        hideAnimation.stop();
        spaceReserved = true;

        if (needsResize)
            revealTimer.restart();
        else
            showAnimation.restart();
    }

    function hide() {
        revealTimer.stop();
        showAnimation.stop();

        if (spaceReserved)
            hideAnimation.restart();
    }

    onActiveChanged: active ? show() : hide()

    Component.onCompleted: {
        if (active)
            show();
    }

    Item {
        id: iconVisual

        anchors.centerIn: parent
        width: statusIcon.iconSize
        height: statusIcon.iconSize
        opacity: 0

        transform: Translate {
            id: iconSlide
            y: statusIcon.hiddenOffset
        }

        SvgIcon {
            anchors.centerIn: parent
            iconName: statusIcon.iconName
            iconSize: statusIcon.iconSize
            iconColor: statusIcon.iconColor
        }
    }

    HoverHandler {
        id: hoverHandler

        enabled: statusIcon.active && statusIcon.tooltipText.length > 0
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    }

    MinimalTooltip {
        parent: statusIcon
        visible: hoverHandler.hovered && statusIcon.active
        text: statusIcon.tooltipText
        direction: statusIcon.tooltipDirection
        backgroundColor: statusIcon.tooltipBackgroundColor
        borderColor: statusIcon.tooltipBorderColor
        textColor: statusIcon.tooltipTextColor
        textFamily: statusIcon.tooltipTextFamily
    }

    Timer {
        id: revealTimer

        interval: statusIcon.barResizeDuration
        repeat: false
        onTriggered: {
            if (statusIcon.active)
                showAnimation.restart();
        }
    }

    ParallelAnimation {
        id: showAnimation

        NumberAnimation {
            target: iconVisual
            property: "opacity"
            to: statusIcon.iconOpacity
            duration: statusIcon.iconAnimationDuration
            easing.type: Easing.OutCubic
        }

        NumberAnimation {
            target: iconSlide
            property: "y"
            to: 0
            duration: statusIcon.iconAnimationDuration
            easing.type: Easing.OutCubic
        }
    }

    ParallelAnimation {
        id: hideAnimation

        NumberAnimation {
            target: iconVisual
            property: "opacity"
            to: 0
            duration: statusIcon.iconAnimationDuration
            easing.type: Easing.InCubic
        }

        NumberAnimation {
            target: iconSlide
            property: "y"
            to: statusIcon.hiddenOffset
            duration: statusIcon.iconAnimationDuration
            easing.type: Easing.InCubic
        }

        onFinished: {
            if (!statusIcon.active)
                statusIcon.spaceReserved = false;
        }
    }
}

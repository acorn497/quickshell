import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell.Wayland
import Quickshell.Widgets

Item {
    id: curtain

    property var windows: []
    property real progress: 0
    property real windowRounding: 0
    property int borderSize: 0
    property color activeBorderColor: "white"
    property color inactiveBorderColor: "#22FFFFFF"
    property color textColor: "#F4FAEE"
    property color windowFillColor: "#121821"
    property string textFamily: "SF Pro Text"
    readonly property bool ready: readiness.ready

    // Shortest cross-fade span, so the last window in a crowded column still fades in before progress 1.
    readonly property real minFadeSpan: 0.2

    onWindowsChanged: readiness.timedOut = false

    // Rises 0 -> 1 over progress 0.7 -> 0.9 and falls back to 0 at 1, so gathered windows
    // bounce past their spines and settle on the way in and on the way out alike.
    function overshootBump(p) {
        if (p <= 0.7 || p >= 1)
            return 0;
        if (p <= 0.9)
            return Math.sin(Math.PI / 2 * (p - 0.7) / 0.2);
        return Math.cos(Math.PI / 2 * (p - 0.9) / 0.1);
    }

    function edgeDistance(item) {
        const centre = item.x + item.width / 2;
        return centre < width / 2 ? centre : width - centre;
    }

    // Windows nearest their edge reach it first, so they also start their cross-fade first.
    function sideRank(index) {
        const item = windows[index];
        if (!item)
            return 0;
        const left = item.x + item.width / 2 < width / 2;
        const distance = edgeDistance(item);
        let rank = 0;
        for (let i = 0; i < windows.length; ++i) {
            const other = windows[i];
            if (i === index || !other)
                continue;
            const otherLeft = other.x + other.width / 2 < width / 2;
            const otherDistance = edgeDistance(other);
            if (left === otherLeft && (otherDistance < distance || (otherDistance === distance && i < index)))
                ++rank;
        }
        return rank;
    }

    function sideOffset(index) {
        const item = windows[index];
        if (!item)
            return 0;
        const left = item.x + item.width / 2 < width / 2;
        let offset = 0;
        for (let i = 0; i < index; ++i) {
            const other = windows[i];
            if (!other)
                continue;
            const otherLeft = other.x + other.width / 2 < width / 2;
            const overlaps = item.y < other.y + other.height && item.y + item.height > other.y;
            if (left === otherLeft && overlaps)
                offset += Tokens.wallpaperBoardSpineWidth + Tokens.space1;
        }
        return offset;
    }

    function capturesReady() {
        for (let i = 0; i < windowRepeater.count; ++i) {
            const delegate = windowRepeater.itemAt(i);
            if (delegate && !delegate.captureReady)
                return false;
        }
        return true;
    }

    Item {
        id: readiness
        property bool timedOut: false
        readonly property bool ready: timedOut || curtain.capturesReady()
        Timer {
            interval: 150
            running: curtain.windows.length > 0 && !curtain.capturesReady()
            onTriggered: readiness.timedOut = true
        }
    }

    Repeater {
        id: windowRepeater
        model: curtain.windows

        delegate: Item {
            id: windowItem
            required property var modelData
            required property int index
            readonly property bool captureReady: screencopy.hasContent
            readonly property bool goesLeft: modelData.x + modelData.width / 2 < curtain.width / 2
            readonly property real gatherX: goesLeft
                ? Tokens.wallpaperBoardSpineInset + curtain.sideOffset(index)
                : curtain.width - Tokens.wallpaperBoardSpineInset - Tokens.wallpaperBoardSpineWidth - curtain.sideOffset(index)
            // Left-going windows end with only their inner spine-width strip on screen,
            // so the window's own width is kept and only x moves.
            readonly property real finalX: goesLeft
                ? gatherX + Tokens.wallpaperBoardSpineWidth - modelData.width
                : gatherX
            readonly property int rank: curtain.sideRank(index)
            readonly property real fadeStart: Math.min(0.6 + 0.08 * rank, 1 - curtain.minFadeSpan)
            readonly property real fade: Math.max(0, Math.min(1, (curtain.progress - fadeStart) / (1 - fadeStart)))
            // Edge-ward travel past the final spine position; zero at progress 0 and 1.
            readonly property real overshoot: (goesLeft ? -1 : 1) * Tokens.wallpaperBoardCurtainOvershoot * curtain.overshootBump(curtain.progress)
            x: modelData.x + (finalX - modelData.x) * curtain.progress + overshoot
            y: modelData.y
            width: modelData.width
            height: modelData.height
            transform: Scale {
                origin.y: windowItem.height / 2
                yScale: 1 - 0.04 * curtain.progress
            }

            Item {
                id: captureClip
                anchors.fill: parent
                opacity: 1 - windowItem.fade
                visible: opacity > 0
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: captureClip.width
                        height: captureClip.height
                        radius: curtain.windowRounding
                        color: "white"
                    }
                }

                ScreencopyView {
                    id: screencopy
                    anchors.fill: parent
                    captureSource: windowItem.modelData.toplevel
                    live: false
                    constraintSize: Qt.size(Math.max(1, windowItem.modelData.width), Math.max(1, windowItem.modelData.height))
                }

                Rectangle {
                    anchors.fill: parent
                    color: curtain.windowFillColor
                    visible: !screencopy.hasContent
                    IconImage {
                        anchors.centerIn: parent
                        width: Math.min(parent.width, parent.height, Tokens.wallpaperBoardSpineWidth)
                        height: width
                        source: windowItem.modelData.iconSource || ""
                    }
                }
            }

            // Hyprland draws the border outside the window box.
            Rectangle {
                anchors.fill: parent
                anchors.margins: -curtain.borderSize
                color: "transparent"
                border.color: windowItem.modelData.focused ? curtain.activeBorderColor : curtain.inactiveBorderColor
                border.width: curtain.borderSize
                radius: curtain.windowRounding + curtain.borderSize
                opacity: 1 - windowItem.fade
                visible: opacity > 0
            }

            Rectangle {
                id: spine
                x: windowItem.goesLeft ? windowItem.width - width : 0
                y: 0
                width: Tokens.wallpaperBoardSpineWidth
                height: windowItem.height
                color: curtain.windowFillColor
                opacity: windowItem.fade * 0.85
                border.color: "#1AFFFFFF"
                border.width: Tokens.borderThin
                radius: curtain.windowRounding
                visible: windowItem.fade > 0

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.color: windowItem.modelData.focused ? curtain.activeBorderColor : "transparent"
                    border.width: windowItem.modelData.focused ? 2 : 0
                    radius: parent.radius
                }

                IconImage {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Tokens.space2
                    width: Tokens.wallpaperBoardSpineWidth / 2
                    height: width
                    source: windowItem.modelData.iconSource || ""
                }

                Text {
                    readonly property real titleTop: Tokens.space2 + Tokens.wallpaperBoardSpineWidth / 2 + Tokens.space2
                    // Rotated 90 degrees about its top-left corner, the text's height extends to the
                    // left of x, so x is the spine centre plus half the text height.
                    x: (Tokens.wallpaperBoardSpineWidth + implicitHeight) / 2
                    y: titleTop
                    width: Math.max(0, parent.height - titleTop - Tokens.space2)
                    text: windowItem.modelData.title || ""
                    color: curtain.textColor
                    opacity: 0.7
                    font.family: curtain.textFamily
                    font.pixelSize: Tokens.textSmall
                    rotation: 90
                    transformOrigin: Item.TopLeft
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }
            }
        }
    }
}

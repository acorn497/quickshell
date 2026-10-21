import QtQuick

// Single line, no elide - when the text is too wide to fit, it slides
// left to reveal the tail, holds, slides back to reveal the start,
// holds, and repeats. Centered and static when it already fits, so
// short titles/artists don't pay for any of this machinery.
Item {
    id: marquee

    property string text: ""
    property color textColor
    property string fontFamily
    property int fontPixelSize: Tokens.textBody
    property int fontWeight: Tokens.weightBody

    property bool centered: true

    readonly property real scrollDistance: Math.max(0, label.implicitWidth - width)
    readonly property bool overflowing: scrollDistance > 0

    clip: true
    implicitHeight: label.implicitHeight

    Text {
        id: label

        x: 0
        text: marquee.text
        textFormat: Text.PlainText
        color: marquee.textColor
        font.family: marquee.fontFamily
        font.pixelSize: marquee.fontPixelSize
        font.weight: marquee.fontWeight
        wrapMode: Text.NoWrap
        width: implicitWidth
    }

    Binding {
        target: label
        property: "x"
        value: marquee.centered ? (marquee.width - label.implicitWidth) / 2 : 0
        when: !marquee.overflowing
    }

    SequentialAnimation {
        running: marquee.overflowing
        loops: Animation.Infinite

        PropertyAction { target: label; property: "x"; value: 0 }
        PauseAnimation { duration: 1000 }
        NumberAnimation {
            target: label
            property: "x"
            to: -marquee.scrollDistance
            // Constant crawl speed (~24px/s) rather than a fixed
            // duration - a long title doesn't rush by any faster than a
            // short one does.
            duration: Math.max(600, marquee.scrollDistance / 0.024)
            easing.type: Easing.InOutSine
        }
        PauseAnimation { duration: 1000 }
        NumberAnimation {
            target: label
            property: "x"
            to: 0
            duration: Math.max(600, marquee.scrollDistance / 0.024)
            easing.type: Easing.InOutSine
        }
    }
}


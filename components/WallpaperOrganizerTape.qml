import QtQuick
import QtQuick.Shapes

// Masking-tape label with torn ends. Width follows the text unless the parent sets it.
Item {
    id: tape

    property string text: ""
    property string subtext: ""
    // "normal" | "big" | "strip" | "small" | "label"
    property string size: "normal"
    property real seed: 0
    property bool on: false
    property bool plain: false          // no upper-casing / tracking (mono file names)
    property bool spread: false         // subtext hugs the right end (needs an explicit width)
    property bool centered: false       // main text centred (needs an explicit width)
    property bool clickable: false
    property string textFamily: "SF Pro Text"
    property string monoFamily: "SF Mono"

    signal clicked()

    readonly property color tapeColor: on ? "#F3E9C4" : "#E8DCB4"
    readonly property color inkColor: "#3B3426"
    readonly property var metrics: ({
        "normal": { h: 26, pad: 14, px: 12, track: 0.08, upper: true },
        "big": { h: 30, pad: 18, px: 13, track: 0.08, upper: true },
        "strip": { h: 52, pad: 36, px: 17, track: 0.03, upper: false },
        "small": { h: 18, pad: 6, px: 11, track: 0.04, upper: true },
        "label": { h: 34, pad: 10, px: 15, track: 0.06, upper: true }
    })
    readonly property var m: metrics[size] || metrics["normal"]
    readonly property real wobble: seed === 0 ? 0 : ((Math.abs(Math.floor(seed * 9301 + 49297)) % 300) / 100 - 1.5)

    implicitHeight: m.h
    implicitWidth: mainText.implicitWidth + (subText.visible ? 8 + subText.implicitWidth : 0) + m.pad * 2
    height: implicitHeight
    rotation: wobble

    // Same torn outline as the mockup's clip-path, as fractions of the box.
    readonly property var outline: [
        [0, 0], [0.015, 0.18], [0, 0.36], [0.015, 0.55], [0, 0.74], [0.015, 0.90], [0, 1],
        [1, 1], [0.985, 0.82], [1, 0.64], [0.985, 0.45], [1, 0.27], [0.985, 0.09], [1, 0]
    ]

    function points(dy) {
        const w = width;
        const h = height;
        return outline.map(p => Qt.point(p[0] * w, p[1] * h + dy));
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "#2E000000"
            strokeColor: "transparent"
            PathPolyline { path: tape.points(2) }
        }
        ShapePath {
            fillColor: tape.tapeColor
            strokeColor: tape.on ? tape.inkColor : "transparent"
            strokeWidth: tape.on ? 2 : 0
            PathPolyline { path: tape.points(0) }
        }
    }

    Text {
        id: mainText
        x: tape.centered ? (tape.width - implicitWidth) / 2 : tape.m.pad
        anchors.verticalCenter: parent.verticalCenter
        text: tape.text
        color: tape.inkColor
        font.family: tape.plain ? tape.monoFamily : tape.textFamily
        font.pixelSize: tape.m.px
        font.weight: tape.plain ? Font.Medium : Font.DemiBold
        font.letterSpacing: tape.plain || !tape.m.upper ? 0 : tape.m.px * tape.m.track
        font.capitalization: tape.plain || !tape.m.upper ? Font.MixedCase : Font.AllUppercase
        textFormat: Text.PlainText
    }

    Text {
        id: subText
        visible: tape.subtext.length > 0
        x: tape.spread ? tape.width - tape.m.pad - implicitWidth : mainText.x + mainText.implicitWidth + 8
        anchors.verticalCenter: parent.verticalCenter
        text: tape.subtext
        color: tape.inkColor
        font.family: tape.textFamily
        font.pixelSize: Math.max(11, tape.m.px - 3)
        font.weight: Font.Medium
        font.capitalization: Font.AllUppercase
        textFormat: Text.PlainText
    }

    MouseArea {
        anchors.fill: parent
        enabled: tape.clickable
        cursorShape: Qt.PointingHandCursor
        onClicked: tape.clicked()
    }
}

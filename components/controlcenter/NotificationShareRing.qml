import QtQuick
import QtQuick.Shapes
import ".."

// Segmented donut: one arc per app group, sized by its share of the total.
// Angles follow PathAngleArc (0deg = 3 o'clock, positive = clockwise); see
// CircularGauge for the round-cap inset this reuses.
Item {
    id: ring

    // [{ value, color }]
    property var segments: []
    // -1 = nothing selected; otherwise every other segment is dimmed.
    property int highlightIndex: -1
    property real diameter: Tokens.tileSmall * 3
    property color trackColor: "transparent"
    property color textColor: "white"
    property color captionColor: "white"
    property string textFamily: ""
    property string centerText: ""
    property string captionText: ""

    readonly property real arcThickness: diameter * 0.06
    // Fills the box: the centre text needs the room more than a margin would.
    readonly property real arcRadius: diameter / 2 - arcThickness / 2
    readonly property real capInsetDeg: (arcThickness / 2) / arcRadius * 180 / Math.PI
    // Visible break between neighbouring caps, as arc length of 0.9 strokes.
    readonly property real gapDeg: (arcThickness * 0.9) / arcRadius * 180 / Math.PI
    readonly property real totalValue: segments.reduce((sum, segment) => sum + Math.max(0, segment.value), 0)
    readonly property bool single: segments.filter(segment => segment.value > 0).length === 1
    readonly property real dimmedAlpha: 0.35

    readonly property var arcs: {
        const result = [];
        if (totalValue <= 0)
            return result;
        let angle = -90;
        for (let i = 0; i < segments.length; i++) {
            const span = Math.max(0, segments[i].value) / totalValue * 360;
            // A lone segment is a closed ring, so it needs neither inset nor gap.
            const inset = single ? 0 : capInsetDeg + gapDeg / 2;
            result.push({
                "start": angle + inset,
                "sweep": single ? 359.99 : Math.max(0.01, span - 2 * inset),
                "color": segments[i].color,
                "visible": span > 0
            });
            angle += span;
        }
        return result;
    }

    width: diameter
    height: diameter
    Accessible.role: Accessible.StaticText
    Accessible.name: captionText + " " + centerText

    // Only an empty ring shows the track; behind segments it would fill the gaps.
    Shape {
        anchors.fill: parent
        visible: ring.totalValue <= 0
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: ring.arcThickness
            strokeColor: ring.trackColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.arcRadius
                radiusY: ring.arcRadius
                startAngle: -90
                sweepAngle: 359.99
            }
        }
    }

    Repeater {
        model: ring.arcs

        Shape {
            required property int index
            required property var modelData

            anchors.fill: ring
            visible: modelData.visible
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: ring.arcThickness
                strokeColor: ring.highlightIndex < 0 || ring.highlightIndex === index
                    ? modelData.color : Qt.alpha(modelData.color, ring.dimmedAlpha)
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: ring.width / 2
                    centerY: ring.height / 2
                    radiusX: ring.arcRadius
                    radiusY: ring.arcRadius
                    startAngle: modelData.start
                    sweepAngle: modelData.sweep
                }
            }
        }
    }

    Column {
        anchors.centerIn: parent
        width: ring.diameter - ring.arcThickness * 2 - Tokens.space3

        Text {
            width: parent.width
            text: ring.centerText
            color: ring.textColor
            font.family: ring.textFamily
            font.pixelSize: Tokens.textHeading
            font.weight: Tokens.weightTitle
            font.features: { "tnum": 1 }
            horizontalAlignment: Text.AlignHCenter
        }

        Text {
            width: parent.width
            text: ring.captionText
            textFormat: Text.PlainText
            color: ring.captionColor
            font.family: ring.textFamily
            font.pixelSize: Tokens.textCaption
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }
    }
}

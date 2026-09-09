import QtQuick
import QtQuick.Shapes

// Rolling history graph: a stroked line over a gradient fill. Pure
// presentation - `values` is a plain array of raw numbers in whatever unit
// the caller works in (SystemMetrics hands over bytes/sec), oldest first.
//
// The x axis is fixed at `capacity` samples rather than stretched to fit
// however many have arrived so far. A partial history therefore draws
// anchored to the right edge and grows leftward as it fills, instead of the
// whole curve rescaling horizontally on every one of the first 48 ticks.
Item {
    id: sparkline

    property var values: []
    property int capacity: 48

    // The y axis tracks the window's own peak, so a trickle still shows its
    // shape rather than flatlining against some absolute ceiling. The caller
    // sets a floor because the converse is just as bad: with no minimum,
    // idle jitter of a few hundred bytes gets amplified into a full-height
    // sawtooth that reads as heavy activity.
    property real minimumScale: 1

    property color lineColor: "#8FEA63"
    property real lineWidth: 1.5
    property color baselineColor: "#22FFFFFF"
    property bool available: true

    readonly property real usableHeight: Math.max(0, height - lineWidth)

    readonly property real peakScale: {
        const samples = values || [];
        let peak = 0;
        for (let i = 0; i < samples.length; i++) {
            const sample = samples[i];
            if (isFinite(sample) && sample > peak)
                peak = sample;
        }
        return Math.max(peak, minimumScale);
    }

    // Animated rather than bound straight through: a y axis that jumps the
    // instant a new peak arrives makes the whole curve appear to move even
    // though only one sample changed.
    property real displayScale: peakScale

    Behavior on displayScale {
        NumberAnimation {
            duration: Tokens.durSlow
            easing.type: Tokens.easeStandard
        }
    }

    readonly property var points: {
        const samples = values || [];
        if (samples.length < 2 || width <= 0 || height <= 0 || capacity < 2)
            return [];

        const step = width / (capacity - 1);
        // Oldest sample of a partial history starts partway along the axis so
        // the newest always lands on the right edge.
        const offset = capacity - samples.length;
        const scale = displayScale;
        const result = [];
        for (let i = 0; i < samples.length; i++) {
            const sample = isFinite(samples[i]) ? samples[i] : 0;
            const fraction = Math.max(0, Math.min(1, sample / scale));
            // lineWidth/2 inset top and bottom, otherwise a sample at either
            // extreme has half its stroke clipped by the item's bounds.
            result.push(Qt.point((offset + i) * step, lineWidth / 2 + (1 - fraction) * usableHeight));
        }
        return result;
    }

    // Same curve closed down to the baseline, for the gradient underneath.
    readonly property var fillPoints: {
        const line = points;
        if (line.length < 2)
            return [];

        const bottom = height;
        return [Qt.point(line[0].x, bottom)].concat(line, [Qt.point(line[line.length - 1].x, bottom)]);
    }

    opacity: available ? 1 : 0.35

    Behavior on opacity {
        NumberAnimation {
            duration: Tokens.durFast
            easing.type: Tokens.easeStandard
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Tokens.borderThin
        color: sparkline.baselineColor
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient {
                x1: 0
                y1: 0
                x2: 0
                y2: sparkline.height

                GradientStop {
                    position: 0
                    color: Qt.rgba(sparkline.lineColor.r, sparkline.lineColor.g, sparkline.lineColor.b, 0.28)
                }

                GradientStop {
                    position: 1
                    color: Qt.rgba(sparkline.lineColor.r, sparkline.lineColor.g, sparkline.lineColor.b, 0)
                }
            }

            PathPolyline {
                path: sparkline.fillPoints
            }
        }

        ShapePath {
            strokeColor: sparkline.lineColor
            strokeWidth: sparkline.lineWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathPolyline {
                path: sparkline.points
            }
        }
    }
}

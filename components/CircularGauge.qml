import QtQuick
import QtQuick.Shapes

// Metric-agnostic dual-arc gauge: a long/clockwise "major" arc plus a
// short/counter-clockwise "minor" arc share a single ring (see the
// boundary-layout comment below) so they read as one broken circle rather
// than two concentric rings. Pure presentation — values, labels and units
// are all injected, nothing is read from the system here. CPU (major=temp,
// minor=load) and MEM (major=RAM%, minor=swap%) are both just callers.
//
// PathAngleArc's angle convention is NOT "12=0deg, clockwise=+": it's
// 0deg = 3 o'clock, and positive sweep runs clockwise on screen. The
// four *StartAngle/*SweepAngle constants below are already converted
// (pathAngle = specAngle + 270, sweep sign unchanged) and were verified
// by rendering them in a scratch harness — see task report, don't
// re-derive from the spec's clock-face numbers without re-checking.
Item {
    id: gauge

    property string label: ""

    // MAJOR = the long (192.5deg) arc + the big readout in the center.
    property real majorValue: 0 // in its own unit (e.g. degrees C, percent)
    property real majorMax: 100 // scale: arc fraction = majorValue / majorMax
    property string majorSuffix: "" // appended to the rounded center readout

    // MINOR = the short (97.5deg) arc + the small readout parked on the ring.
    property real minorValue: 0 // in its own unit, NOT a 0..1 fraction
    property real minorMax: 100 // scale: arc fraction = minorValue / minorMax
    property string minorSuffix: "" // appended to the rounded on-ring readout
    property string minorLabel: "" // tiny caption above the on-ring number; "" renders nothing

    property bool available: true

    property real diameter: Tokens.rowHeight + Tokens.space5 // 82: no card this size exists yet, sized to sit alongside a MetricTile
    property color majorColor: "#D7A6FF"
    property color minorColor: "#8FEA63"
    property color trackColor: "#22FFFFFF"
    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"

    // Boundary layout in spec angles (12=0deg, cw=+), clockwise from the
    // seam: seam 356->4 (8deg, straddles 12 o'clock) | minor sweeps
    // ccw from 101.5 down to 4 (97.5deg) | number gap 101.5->163.5
    // (62deg, holds the minor readout) | major sweeps cw from 163.5 to 356
    // (192.5deg). Both rise out of the lower-right toward 12 o'clock.
    //
    // The seam is sized to land just under one arcThickness of arc length
    // so it reads as a deliberate break rather than a rendering gap; only
    // the two sweeps absorb the change, keeping the arc starts (and so the
    // number gap) fixed. Named so the geometry can be retuned without
    // touching the Shape below. Values are already converted to
    // PathAngleArc's own convention (see header): pathAngle = specAngle +
    // 270, sweep sign unchanged.
    readonly property real minorStartAngle: 11.5
    readonly property real minorSweepAngle: -97.5
    readonly property real majorStartAngle: 73.5
    readonly property real majorSweepAngle: 192.5

    // Proportional rather than a fixed token: an absolute stroke width
    // would look wrong the moment diameter is overridden by a caller.
    // Kept on the thin side (vs. the ring's own radius) because a smaller
    // ring makes the round-cap angular inset below grow for the same
    // thickness ratio — too thick here re-collapses the 12 o'clock seam
    // the insets exist to keep open.
    readonly property real arcThickness: diameter * 0.06

    // Ring's outer edge sits at 0.84 of the full diameter (0.42*2), not
    // at the diameter itself, so the ring reads as a compact badge with
    // margin around it instead of touching the gauge's outer bounds.
    readonly property real arcRadius: diameter * 0.42 - arcThickness / 2

    // RoundCap draws a semicircle that bulges thickness/2 past the path's
    // endpoint, along the direction of travel — (thickness/2)/radius
    // radians in angle terms. Track and value arcs below start/end this
    // far inside the nominal boundaries above, so the *visual* (cap
    // included) arc lines up exactly with the seam/number-gap edges no
    // matter what arcThickness is, instead of the gaps shrinking (and the
    // caps overlapping) as the stroke gets thicker. The +/- signs below
    // track each arc's own sweep direction (minor is ccw/negative, major
    // is cw/positive) — flipping which metric owns which direction
    // without flipping these would grow the arc past its boundary instead
    // of shrinking it.
    readonly property real capInsetDeg: (arcThickness / 2) / arcRadius * 180 / Math.PI
    readonly property real minorInsetStartAngle: minorStartAngle - capInsetDeg
    readonly property real minorInsetSweepAngle: minorSweepAngle + 2 * capInsetDeg
    readonly property real majorInsetStartAngle: majorStartAngle + capInsetDeg
    readonly property real majorInsetSweepAngle: majorSweepAngle - 2 * capInsetDeg

    // 132.5deg (spec/clock-face terms, unlike the PathAngleArc-convention
    // angles above — this drives a plain x/y point) bisects the 62deg
    // number gap between minor's start (101.5) and major's start (163.5) —
    // still 132.5 since the gap widened symmetrically around it. Radius
    // sits half a stroke width inside the ring's inner edge (arcRadius -
    // thickness/2), close enough to read as sitting on the ring rather
    // than floating toward the center, while 1.5*arcThickness of
    // clearance from the gauge's outer boundary still keeps a 3-4 digit
    // "100%" label off the ring and inside the circle.
    readonly property real usageAngle: 132.5
    readonly property real usageRadius: arcRadius - arcThickness
    readonly property real usageAngleRad: usageAngle * Math.PI / 180
    readonly property real usageX: width / 2 + usageRadius * Math.sin(usageAngleRad)
    readonly property real usageY: height / 2 - usageRadius * Math.cos(usageAngleRad)

    readonly property real clampedMinorFraction: minorMax > 0 ? Math.max(0, Math.min(1, minorValue / minorMax)) : 0
    readonly property real clampedMajorFraction: majorMax > 0 ? Math.max(0, Math.min(1, majorValue / majorMax)) : 0

    // available=false leaves only the dim tracks on screen (handled by
    // zeroing these rather than hiding the value ShapePaths, so the
    // Behavior below still animates a return to empty instead of popping).
    // Sweeps from the same inset start as the track, so a 100% value arc
    // lands exactly on top of the track instead of overshooting it.
    readonly property real effectiveMinorSweep: available ? minorInsetSweepAngle * clampedMinorFraction : 0
    readonly property real effectiveMajorSweep: available ? majorInsetSweepAngle * clampedMajorFraction : 0

    width: diameter
    height: diameter

    Behavior on minorValue {
        NumberAnimation { duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
    }

    Behavior on majorValue {
        NumberAnimation { duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
    }

    Shape {
        id: shape
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: gauge.arcThickness
            strokeColor: gauge.trackColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: gauge.width / 2
                centerY: gauge.height / 2
                radiusX: gauge.arcRadius
                radiusY: gauge.arcRadius
                startAngle: gauge.minorInsetStartAngle
                sweepAngle: gauge.minorInsetSweepAngle
            }
        }

        ShapePath {
            strokeWidth: gauge.arcThickness
            strokeColor: gauge.trackColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: gauge.width / 2
                centerY: gauge.height / 2
                radiusX: gauge.arcRadius
                radiusY: gauge.arcRadius
                startAngle: gauge.majorInsetStartAngle
                sweepAngle: gauge.majorInsetSweepAngle
            }
        }

        ShapePath {
            strokeWidth: gauge.arcThickness
            strokeColor: gauge.minorColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: gauge.width / 2
                centerY: gauge.height / 2
                radiusX: gauge.arcRadius
                radiusY: gauge.arcRadius
                startAngle: gauge.minorInsetStartAngle
                sweepAngle: gauge.effectiveMinorSweep
            }
        }

        ShapePath {
            strokeWidth: gauge.arcThickness
            strokeColor: gauge.majorColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: gauge.width / 2
                centerY: gauge.height / 2
                radiusX: gauge.arcRadius
                radiusY: gauge.arcRadius
                startAngle: gauge.majorInsetStartAngle
                sweepAngle: gauge.effectiveMajorSweep
            }
        }
    }

    // Minor readout, parked on the ring itself in the number gap between
    // the two arcs' start points, so it reads as filling the ring's gap
    // rather than floating in the center (which stays label+major only).
    // Tied to minorColor since it reads the minor metric. Column so an
    // optional minorLabel caption can stack above the number and the pair
    // recenters together on usageX/usageY; with minorLabel empty the
    // caption Text is invisible and Column excludes it from layout, so the
    // number alone lands on exactly the same point as before.
    Column {
        id: usageColumn
        x: gauge.usageX - width / 2
        y: gauge.usageY - height / 2
        spacing: Tokens.space0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: gauge.minorLabel.length > 0
            text: gauge.minorLabel
            color: gauge.mutedTextColor
            font.family: gauge.textFamily
            font.weight: Tokens.weightEmphasis
            font.pixelSize: Tokens.textCaption
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: gauge.available ? Math.round(gauge.minorValue) + gauge.minorSuffix : "—"
            color: gauge.available ? gauge.minorColor : gauge.mutedTextColor
            font.family: gauge.textFamily
            font.weight: Tokens.weightEmphasis
            font.pixelSize: Tokens.textSmall
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: Tokens.space0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: gauge.label
            color: gauge.mutedTextColor
            font.family: gauge.textFamily
            font.weight: Tokens.weightEmphasis
            font.pixelSize: Tokens.textCaption
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: gauge.available ? Math.round(gauge.majorValue) + gauge.majorSuffix : "—"
            color: gauge.available ? gauge.textColor : gauge.mutedTextColor
            font.family: gauge.titleFamily
            font.weight: Tokens.weightTitle
            font.pixelSize: Tokens.textTitle
        }
    }
}

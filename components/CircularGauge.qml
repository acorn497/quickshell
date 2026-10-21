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
    property string majorArcLabel: "" // curved text following the major arc's own stroke
    property string minorArcLabel: "" // curved text following the minor arc's own stroke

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

    // A font's pixel size is measured ascent-to-descent, not glyph-to-glyph
    // ink height, so setting it equal to arcThickness renders visibly
    // smaller than the ring it sits in - bumped up so the curved labels'
    // actual letterforms fill the stroke's width instead of leaving a gap
    // top and bottom.
    readonly property real arcLabelPixelSize: Math.round(arcThickness * 1.35)

    // The curved labels flip per-glyph between these two depending on
    // whether that glyph sits over the arc's filled or unfilled portion
    // (see majorFillBoundaryAngle/minorFillBoundaryAngle below) - derived
    // from textColor (this gauge's own neutral UI text tone) rather than
    // majorColor/minorColor, so contrast is decided purely by what's
    // underneath, never by which metric the label happens to belong to.
    readonly property color arcLabelOnTrackColor: textColor
    function readableOn(fill) {
        const lin = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
        const y = 0.2126 * lin(fill.r) + 0.7152 * lin(fill.g) + 0.0722 * lin(fill.b);
        return y > 0.30 ? Qt.darker(fill, 4) : "#F4FAEE";
    }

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

    // Spec-angle (12=0deg, cw=+, matches usageAngle above) midpoint of each
    // arc, for centering its curved label - unaffected by the cap inset
    // since that trims both ends of an arc symmetrically. Spec = pathAngle
    // + 90 (the header's pathAngle = specAngle + 270 relation, mod 360).
    readonly property real minorArcMidAngle: minorStartAngle + 90 + minorSweepAngle / 2
    // Major's own label sits closer to the arc's start than its midpoint
    // (0.18 of the way along the sweep instead of 0.5), at the user's
    // request - minor's stays centered.
    readonly property real majorArcLabelAngle: majorStartAngle + 90 + majorSweepAngle * 0.18

    // Spec-angle boundary between each arc's filled and unfilled portions,
    // for the curved labels' per-glyph fill/track color pick below. `available`
    // is folded in here (rather than reading clampedXFraction directly) so
    // this always matches the actual drawn fill, which also zeroes out when
    // unavailable (effectiveMajorSweep/effectiveMinorSweep above) - not
    // reading the inset start/sweep here (a few degrees off at most, from
    // the round-cap trim) since this is a readability aid, not a precise
    // render boundary. Major's fill grows from its start toward increasing
    // angle as the value rises; minor's grows from its start toward
    // decreasing angle - opposite directions, matching their opposite sweep
    // signs above.
    readonly property real majorFillBoundaryAngle: majorStartAngle + 90 + majorSweepAngle * (available ? clampedMajorFraction : 0)
    readonly property real minorFillBoundaryAngle: minorStartAngle + 90 + minorSweepAngle * (available ? clampedMinorFraction : 0)

    // available=false leaves only the dim tracks on screen (handled by
    // zeroing these rather than hiding the value ShapePaths, so the
    // Behavior below still animates a return to empty instead of popping).
    // Sweeps from the same inset start as the track, so a 100% value arc
    // lands exactly on top of the track instead of overshooting it.
    readonly property real effectiveMinorSweep: available ? minorInsetSweepAngle * clampedMinorFraction : 0
    readonly property real effectiveMajorSweep: available ? majorInsetSweepAngle * clampedMajorFraction : 0

    width: diameter
    height: diameter

    // Curved arc labels (and the grow effect below) are triggered only by
    // hovering each arc's own readout text - major from the center Column's
    // majorValueHoverHandler, minor from usageColumn's own on-ring number
    // (minorValueHoverHandler), both further down this file. Hovering the
    // ring itself used to also trigger this (a per-arc containmentMask-based
    // hit area) but that trigger was removed at the user's request.
    readonly property bool majorHovered: majorValueHoverHandler.hovered
    readonly property bool minorHovered: minorValueHoverHandler.hovered

    // Grows the hovered arc's own stroke, major and minor independently -
    // the bar itself, not just its label, reacts. Not readonly: a Behavior
    // needs write access to animate a property's value on change, even
    // though this is otherwise a pure computed value.
    property real majorDisplayThickness: majorHovered ? arcThickness * 1.5 : arcThickness
    property real minorDisplayThickness: minorHovered ? arcThickness * 1.5 : arcThickness

    Behavior on majorDisplayThickness {
        NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
    }

    Behavior on minorDisplayThickness {
        NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
    }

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
            strokeWidth: gauge.minorDisplayThickness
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
            strokeWidth: gauge.majorDisplayThickness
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
            strokeWidth: gauge.minorDisplayThickness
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
            strokeWidth: gauge.majorDisplayThickness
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

    // Lays `text` out one glyph at a time along the circle of the given
    // radius, each glyph individually positioned and rotated to sit tangent
    // to it - a plain Text with no such support otherwise. Sized to fit
    // inside the ring's own stroke rather than beside it, so this exists
    // specifically to label an arc in place rather than as a general-purpose
    // curved-text component.
    //
    // Glyphs always advance in increasing clock-angle (matches usageAngle's
    // own 0deg=12 o'clock, clockwise+ convention) with rotation set to that
    // same angle - checked empirically against both arcs (2026-09-18): this
    // is what reads right-side up on major (163.5-356deg, the left/lower
    // hemisphere) *and* on minor (4-101.5deg, the upper/right hemisphere),
    // even though the two arcs sweep their own value fill in opposite
    // directions. Text orientation depends on which hemisphere the glyph
    // sits in, not on which way its arc's fill happens to sweep - the
    // earlier version of this keyed rotation off the arc's sweep sign
    // instead and rendered the minor label upside down.
    component ArcText: Item {
        id: arcText

        property string text: ""
        property real arcRadius: 0
        property real midAngle: 0
        // Upside-down relative to the default reading direction: walks
        // glyphs from the opposite end (mirrors the offset around the
        // text's own center) and rotates each 180deg more, so the word
        // still reads correctly rather than becoming reversed gibberish.
        property bool flipped: false
        // Spec-angle boundary between the arc's filled and unfilled (track)
        // portions, and which side of it counts as "filled" - lets each
        // glyph pick its own color independently, since the label can
        // straddle that boundary as the value changes underneath it.
        property real fillBoundaryAngle: 0
        property bool fillTowardIncreasing: true
        // Two fixed, hue-neutral colors rather than anything derived from
        // the arc's own majorColor/minorColor - contrast against whichever
        // surface a glyph sits on is the only goal here, independent of
        // which metric this label happens to belong to.
        property color onFillColor: "#F4FAEE"
        property color onTrackColor: gauge.textColor
        property string fontFamily: ""
        property int pixelSize: 10
        property int fontWeight: Font.Bold

        anchors.fill: parent

        TextMetrics {
            id: fullMetrics
            text: arcText.text
            font.family: arcText.fontFamily
            font.pixelSize: arcText.pixelSize
            font.weight: arcText.fontWeight
        }

        // Arc length = radius * angle(rad): converting the text's pixel
        // width to an angle this way treats each glyph as if it sat flat
        // along a chord rather than truly curving under it, which is an
        // approximation - close enough at word-length spans on a ring this
        // size, where the error is under a pixel per glyph.
        readonly property real totalAngleDeg: arcRadius > 0 ? fullMetrics.advanceWidth / arcRadius * 180 / Math.PI : 0
        readonly property real startAngleDeg: midAngle - totalAngleDeg / 2

        Repeater {
            model: arcText.text.length

            Item {
                id: glyphSlot

                required property int index
                readonly property string glyph: arcText.text.charAt(index)

                TextMetrics {
                    id: prefixMetrics
                    text: arcText.text.substring(0, glyphSlot.index)
                    font.family: arcText.fontFamily
                    font.pixelSize: arcText.pixelSize
                    font.weight: arcText.fontWeight
                }

                TextMetrics {
                    id: glyphMetrics
                    text: glyphSlot.glyph
                    font.family: arcText.fontFamily
                    font.pixelSize: arcText.pixelSize
                    font.weight: arcText.fontWeight
                }

                readonly property real glyphCenterOffset: prefixMetrics.advanceWidth + glyphMetrics.advanceWidth / 2
                // Flipped mirrors the offset around the text's own midpoint
                // (totalWidth/2) instead of reversing the model/index order,
                // so it still pairs up correctly with prefixMetrics above.
                readonly property real effectiveOffset: arcText.flipped ? fullMetrics.advanceWidth - glyphCenterOffset : glyphCenterOffset
                readonly property real glyphAngleDeg: arcText.startAngleDeg + (effectiveOffset / arcText.arcRadius) * 180 / Math.PI
                readonly property real glyphAngleRad: glyphAngleDeg * Math.PI / 180
                // Which side of the arc's own fill/track boundary this one
                // glyph's own position falls on - independent per glyph, so
                // a label straddling the boundary renders half one color,
                // half the other instead of picking a single compromise.
                readonly property bool onFill: arcText.fillTowardIncreasing ? glyphAngleDeg <= arcText.fillBoundaryAngle : glyphAngleDeg >= arcText.fillBoundaryAngle

                width: glyphMetrics.advanceWidth
                height: arcText.pixelSize
                // Matches usageX/usageY's convention: 0deg = 12 o'clock,
                // clockwise+, x uses sin, y uses -cos.
                x: arcText.width / 2 + arcText.arcRadius * Math.sin(glyphAngleRad) - width / 2
                y: arcText.height / 2 - arcText.arcRadius * Math.cos(glyphAngleRad) - height / 2
                rotation: arcText.flipped ? glyphAngleDeg + 180 : glyphAngleDeg
                transformOrigin: Item.Center

                Text {
                    anchors.fill: parent
                    text: glyphSlot.glyph
                    color: glyphSlot.onFill ? arcText.onFillColor : arcText.onTrackColor
                    font.family: arcText.fontFamily
                    font.pixelSize: arcText.pixelSize
                    font.weight: arcText.fontWeight
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter

                    Behavior on color {
                        ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                    }
                }
            }
        }
    }

    ArcText {
        anchors.fill: parent
        visible: gauge.majorArcLabel.length > 0
        // Hidden at rest, fades in when the major arc itself (not the
        // minor one - they used to share one hover state) is hovered.
        opacity: gauge.majorHovered ? 1 : 0
        text: gauge.majorArcLabel
        arcRadius: gauge.arcRadius
        midAngle: gauge.majorArcLabelAngle
        flipped: true

        Behavior on opacity {
            NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }
        fillBoundaryAngle: gauge.majorFillBoundaryAngle
        fillTowardIncreasing: true
        onFillColor: gauge.readableOn(gauge.majorColor)
        onTrackColor: gauge.arcLabelOnTrackColor
        fontFamily: gauge.textFamily
        pixelSize: gauge.arcLabelPixelSize
    }

    ArcText {
        anchors.fill: parent
        visible: gauge.minorArcLabel.length > 0
        opacity: gauge.minorHovered ? 1 : 0
        text: gauge.minorArcLabel
        arcRadius: gauge.arcRadius
        midAngle: gauge.minorArcMidAngle
        fillBoundaryAngle: gauge.minorFillBoundaryAngle

        Behavior on opacity {
            NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }
        fillTowardIncreasing: false
        onFillColor: gauge.readableOn(gauge.minorColor)
        onTrackColor: gauge.arcLabelOnTrackColor
        fontFamily: gauge.textFamily
        pixelSize: gauge.arcLabelPixelSize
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

        // Same idea as majorValueHoverHandler on the center readout -
        // hovering the on-ring minor number counts as hovering the minor
        // arc too, not just the ring itself.
        HoverHandler {
            id: minorValueHoverHandler
        }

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

        // Hovering the center readout (label + big value) counts as
        // hovering the major arc too - see majorHovered above. A generous,
        // easy-to-land target on top of the ring's own widened hit band.
        HoverHandler {
            id: majorValueHoverHandler
        }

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

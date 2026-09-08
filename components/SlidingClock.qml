import QtQuick

// hh:mm:ss readout with per-digit slide animation. Pure presentation: no
// timer, no data source — caller rebinds `time` to drive updates.
Row {
    id: slidingClock

    property var time: new Date()
    property bool showSeconds: true
    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property string titleFamily: "Google Sans"

    readonly property string hourText: Qt.formatDateTime(time, "hh")
    readonly property string minuteText: Qt.formatDateTime(time, "mm")

    spacing: 0

    DigitSlot {
        id: h0
        anchors.verticalCenter: parent.verticalCenter
        digit: slidingClock.hourText.charAt(0)
        family: slidingClock.titleFamily
        weight: Tokens.weightDisplay
        pixelSize: Tokens.textDisplay
        color: slidingClock.textColor
    }

    DigitSlot {
        id: h1
        anchors.verticalCenter: parent.verticalCenter
        digit: slidingClock.hourText.charAt(1)
        family: slidingClock.titleFamily
        weight: Tokens.weightDisplay
        pixelSize: Tokens.textDisplay
        color: slidingClock.textColor
    }

    // No explicit width: an un-sized Text defaults to its own implicitWidth,
    // which is its natural advance width — exactly what a non-tabular font
    // needs here. It never changes, so no Behavior is needed either.
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: ":"
        color: slidingClock.textColor
        font.family: slidingClock.titleFamily
        font.weight: Tokens.weightDisplay
        font.pixelSize: Tokens.textDisplay
    }

    DigitSlot {
        id: m0
        anchors.verticalCenter: parent.verticalCenter
        digit: slidingClock.minuteText.charAt(0)
        family: slidingClock.titleFamily
        weight: Tokens.weightDisplay
        pixelSize: Tokens.textDisplay
        color: slidingClock.textColor
    }

    DigitSlot {
        id: m1
        anchors.verticalCenter: parent.verticalCenter
        digit: slidingClock.minuteText.charAt(1)
        family: slidingClock.titleFamily
        weight: Tokens.weightDisplay
        pixelSize: Tokens.textDisplay
        color: slidingClock.textColor
    }

    // Seconds sit on mm's baseline (not vertical-center, matching the
    // original) with a 3px lead-in. Wrapped in a plain Item because a Row
    // child can't carry its own left offset — Row overrides child x — so
    // the offset lives on an inner Row nested one level down instead.
    Item {
        visible: slidingClock.showSeconds
        anchors.baseline: m1.baseline
        baselineOffset: s0.baselineOffset
        width: secondsRow.width + 3
        height: secondsRow.height

        Row {
            id: secondsRow
            x: 3
            spacing: 0

            DigitSlot {
                id: s0
                digit: Qt.formatDateTime(slidingClock.time, "ss").charAt(0)
                family: slidingClock.titleFamily
                weight: Tokens.weightDisplay
                pixelSize: Tokens.textDisplaySmall
                color: slidingClock.mutedTextColor
            }

            DigitSlot {
                id: s1
                digit: Qt.formatDateTime(slidingClock.time, "ss").charAt(1)
                family: slidingClock.titleFamily
                weight: Tokens.weightDisplay
                pixelSize: Tokens.textDisplaySmall
                color: slidingClock.mutedTextColor
            }
        }
    }

    // Single animated digit cell. Always slides upward on change (new digit
    // enters from below, old digit exits above) regardless of whether the
    // value increased, decreased, or rolled over — direction is never
    // derived from the digit delta.
    component DigitSlot: Item {
        id: slot

        property string digit: "0"
        property string family: ""
        property int weight: Font.Bold
        property int pixelSize: 16
        property color color: "white"

        property string previousDigit: digit

        // Google Sans has no tabular figures, so "1" and "8" are not the
        // same advance width. Reserving the widest glyph (the old approach)
        // left a visible gap around every narrow digit, which is exactly the
        // "gappy monospace" look the font doesn't have. Instead the slot
        // tracks the *current* digit's own natural width and the width
        // change is animated (Behavior below) rather than prevented: since
        // DigitSlot lives in a Row{ spacing: 0 }, an animated child width
        // glides every following sibling sideways instead of teleporting it,
        // which reads as one motion together with the vertical roll.
        width: Math.ceil(widthProbe.width)
        height: incomingText.implicitHeight
        clip: true
        baselineOffset: incomingText.baselineOffset

        Behavior on width {
            NumberAnimation { duration: Tokens.durMedium; easing.type: Tokens.easeStandard }
        }

        TextMetrics {
            id: widthProbe
            font.family: slot.family
            font.weight: slot.weight
            font.pixelSize: slot.pixelSize
            text: slot.digit
        }

        Text {
            id: incomingText
            y: 0
            width: slot.width
            horizontalAlignment: Text.AlignHCenter
            text: slot.digit
            color: slot.color
            font.family: slot.family
            font.weight: slot.weight
            font.pixelSize: slot.pixelSize
        }

        // The outgoing digit stays on screen while slot.width animates
        // toward the *new* digit's width. If it tracked slot.width like
        // incomingText does, it would visibly stretch/squish and re-center
        // itself mid-exit. Instead it gets its own width from a dedicated
        // probe bound to its own text (frozen at swap time in
        // onDigitChanged below), so it keeps the width it had while it was
        // still the current digit, all the way through its exit.
        Text {
            id: outgoingText
            y: 0
            width: Math.ceil(outgoingWidthProbe.width)
            horizontalAlignment: Text.AlignHCenter
            visible: false
            color: slot.color
            font.family: slot.family
            font.weight: slot.weight
            font.pixelSize: slot.pixelSize
        }

        TextMetrics {
            id: outgoingWidthProbe
            font.family: slot.family
            font.weight: slot.weight
            font.pixelSize: slot.pixelSize
            text: outgoingText.text
        }

        onDigitChanged: {
            outgoingText.text = previousDigit;
            outgoingText.y = 0;
            outgoingText.visible = true;
            incomingText.y = slot.height;

            outAnim.restart();
            inAnim.restart();

            previousDigit = digit;
        }

        NumberAnimation {
            id: outAnim
            target: outgoingText
            property: "y"
            to: -slot.height
            duration: Tokens.durMedium
            easing.type: Tokens.easeStandard
            onFinished: outgoingText.visible = false
        }

        NumberAnimation {
            id: inAnim
            target: incomingText
            property: "y"
            to: 0
            duration: Tokens.durMedium
            easing.type: Tokens.easeStandard
        }
    }
}

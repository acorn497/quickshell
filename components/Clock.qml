import QtQuick

Text {
    id: clock

    property string format: "hh:mm •"
    property color textColor: "white"
    property string textFamily: "SF Pro Text"
    property int textSize: Tokens.textBodyLarge
    property bool blinkColon: false
    // Opt-in: reserve width for the widest string `format` can ever produce
    // at the current font, so proportional-digit fonts (SF Pro Text has no
    // tabular figures) don't resize this label — and shove neighboring
    // Row layout — as the clock ticks. Off by default for usages that
    // don't need a fixed slot.
    property bool fixedWidth: false
    property real reservedContentWidth: 0

    function currentText() {
        const now = new Date();
        const value = Qt.formatDateTime(now, format);

        if (!blinkColon || now.getSeconds() % 2 === 0)
            return value;

        return value.replace(/:/g, " ");
    }

    color: textColor
    font.family: textFamily
    font.weight: Tokens.weightTitle
    font.pixelSize: textSize
    text: currentText()
    width: fixedWidth ? Math.ceil(reservedContentWidth) + leftPadding + rightPadding : implicitWidth

    TextMetrics {
        id: widthProbe
        font: clock.font
    }

    // Which Qt.formatDateTime tokens `format` actually uses, so the sweep
    // below only varies fields that can affect this format's width (a plain
    // "hh:mm" never needs a date sweep). Runs of identical letters outside
    // single-quoted literals are the token unit Qt's own date formatter uses
    // ("dd" is one token, "d" + "d" is not the same thing).
    function parseFormatFields(fmt) {
        const stripped = fmt.replace(/'[^']*'/g, "");
        const fields = {
            hour: false,
            minute: false,
            second: false,
            ampm: false,
            weekday: false,
            dayNumber: false,
            monthName: false,
            monthNumber: false
        };
        const runs = stripped.match(/([a-zA-Z])\1*/g) || [];
        for (let i = 0; i < runs.length; i++) {
            const run = runs[i];
            switch (run[0]) {
            case "h":
            case "H":
                fields.hour = true;
                break;
            case "m":
                fields.minute = true;
                break;
            case "s":
                fields.second = true;
                break;
            case "d":
                if (run.length >= 3)
                    fields.weekday = true;
                else
                    fields.dayNumber = true;
                break;
            case "M":
                if (run.length >= 3)
                    fields.monthName = true;
                else
                    fields.monthNumber = true;
                break;
            case "A":
            case "a":
                fields.ampm = true;
                break;
            }
        }
        return fields;
    }

    // Measures `text` — and, if blinkColon is on, the colon-blanked variant
    // currentText() can also show — folding the wider of the two into
    // `best.width`.
    function probeWidth(text, best) {
        widthProbe.text = text;
        if (widthProbe.width > best.width)
            best.width = widthProbe.width;

        if (!clock.blinkColon)
            return;

        widthProbe.text = text.replace(/:/g, " ");
        if (widthProbe.width > best.width)
            best.width = widthProbe.width;
    }

    function recomputeReservedWidth() {
        if (!fixedWidth) {
            reservedContentWidth = 0;
            return;
        }

        const fields = parseFormatFields(format);
        const best = {
            width: 0
        };

        // Time sweep: every hour:minute the clock can show (minute-of-day,
        // up to 1440 values) covers hh/HH/mm width. Seconds cycle through
        // the same 0-59 digit range in lockstep with the minute rather than
        // a full hour*minute*second cross product — there's no width axis
        // independent of "which digits 0-9 appear" to justify the extra
        // 60x cost. AM/PM is a function of hour, so sweeping hours already
        // exercises both markers.
        const sweepHour = fields.hour || fields.ampm;
        const hourCount = sweepHour ? 24 : 1;
        const minuteCount = fields.minute ? 60 : 1;
        let widestTime = new Date(2024, 0, 1, 0, 0, 0);
        for (let h = 0; h < hourCount; h++) {
            for (let m = 0; m < minuteCount; m++) {
                const s = fields.second ? m : 0;
                const candidate = new Date(2024, 0, 1, h, m, s);
                const before = best.width;
                probeWidth(Qt.formatDateTime(candidate, format), best);
                if (best.width > before)
                    widestTime = candidate;
            }
        }

        // Date sweep: only if `format` renders a weekday name, month name,
        // or day/month digits. 31 days of a fixed January covers every
        // day-of-month digit pair and (incidentally) all 7 weekday names;
        // the 1st of each month covers every month name/number. Time is
        // held at midnight throughout so the measured differences come
        // purely from the date part.
        const hasDateField = fields.weekday || fields.dayNumber || fields.monthName || fields.monthNumber;
        if (hasDateField) {
            let widestDate = new Date(2024, 0, 1, 0, 0, 0);
            for (let day = 1; day <= 31; day++) {
                const candidate = new Date(2024, 0, day, 0, 0, 0);
                const before = best.width;
                probeWidth(Qt.formatDateTime(candidate, format), best);
                if (best.width > before)
                    widestDate = candidate;
            }
            for (let mo = 0; mo < 12; mo++) {
                const candidate = new Date(2024, mo, 1, 0, 0, 0);
                const before = best.width;
                probeWidth(Qt.formatDateTime(candidate, format), best);
                if (best.width > before)
                    widestDate = candidate;
            }

            // The two loops above vary time and date independently (to
            // avoid an hour*minute*day*month cross product); this pairs the
            // individually-widest time with the individually-widest date so
            // the single candidate most likely to be the true global widest
            // also gets measured.
            const hybrid = new Date(widestDate.getFullYear(), widestDate.getMonth(), widestDate.getDate(), widestTime.getHours(), widestTime.getMinutes(), widestTime.getSeconds());
            probeWidth(Qt.formatDateTime(hybrid, format), best);
        }

        reservedContentWidth = best.width;
    }

    Component.onCompleted: recomputeReservedWidth()
    onFormatChanged: recomputeReservedWidth()
    onFixedWidthChanged: recomputeReservedWidth()
    onBlinkColonChanged: recomputeReservedWidth()
    onTextSizeChanged: recomputeReservedWidth()
    onTextFamilyChanged: recomputeReservedWidth()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            clock.text = clock.currentText();
        }
    }

}

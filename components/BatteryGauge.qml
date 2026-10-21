import QtQuick

// Compact percentage chip: rounded body with an inset fill bar tracking
// charge level, percentage digits overlaid on top. Sized and cornered like
// the 28px icon badges in the toggle-row cards below (Tokens.tileSmall /
// Tokens.radiusTile) and paired with VpnBadge's identical shell language,
// so the two read as one family instead of two unrelated leftovers. Pure
// presentation - no UPower/sysfs read here, `percentage`/`charging` are
// injected.
Item {
    id: batteryGauge

    property real percentage: 100
    property bool charging: false
    property string timeText: ""
    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color warningColor: "#F26D6D"
    property color fillColor: "#8FEA63"
    property color backgroundColor: "#F0333F36"
    property string textFamily: "SF Pro Text"

    // Digits (plus the charge glyph) must read on top of both the fill and
    // the empty track, so the content is drawn twice at the identical
    // position: a dark copy clipped to the fill rect, a light copy clipped
    // to the empty remainder. The clip boundary tracks the fill edge
    // exactly, so neither copy ever looks mismatched against what's under it.
    function onLevelText(fill) {
        const lin = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
        const y = 0.2126 * lin(fill.r) + 0.7152 * lin(fill.g) + 0.0722 * lin(fill.b);
        return y > 0.30 ? "#172016" : "#F4FAEE";
    }
    property color onFillTextColor: onLevelText(levelColor)
    property color onEmptyTextColor: textColor
    // Soft translucent shell, echoing the hairline card/border language of
    // the toggle rows without needing their cardColor/softBorderColor props.
    property color emptyColor: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.08)
    property color borderColor: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.13)

    readonly property real bodyWidth: Tokens.controlLarge * 2
    readonly property real bodyHeight: Tokens.tileSmall
    readonly property real fillInset: Tokens.space1

    readonly property real level: isFinite(percentage) ? Math.max(0, Math.min(1, percentage / 100)) : 0
    readonly property int displayedPercentage: Math.round(level * 100)

    // Mirrors BatteryPill.qml's low-battery threshold: red once at/under
    // 15%, but never while charging (a charger about to fix the problem
    // shouldn't read as an alarm).
    readonly property bool lowBattery: displayedPercentage <= 15 && !charging

    // A full, idle battery is a non-event and shouldn't be the loudest
    // thing in the panel: it renders as a quiet translucent fill. Saturated
    // color is reserved for the two states that actually warrant a glance -
    // actively charging, or running low.
    readonly property bool needsAttention: lowBattery || charging
    readonly property color quietFillColor: Qt.rgba(mutedTextColor.r, mutedTextColor.g, mutedTextColor.b, 0.3)
    readonly property color levelColor: lowBattery ? warningColor : charging ? fillColor : quietFillColor

    // The quiet fill is translucent over a dark backdrop, so the dark
    // on-fill content (meant for a solid saturated fill) would lose
    // contrast there - fall back to the light on-empty color in that case.
    readonly property color activeOnFillTextColor: needsAttention ? onFillTextColor : onEmptyTextColor
    readonly property string statusText: charging ? "Charging" : lowBattery ? "Low battery" : "On battery"
    readonly property string tooltipText: "Battery " + displayedPercentage + "% · " + statusText
                                         + (timeText.length > 0 ? " · " + timeText : "")

    width: bodyWidth
    height: bodyHeight

    Rectangle {
        id: body

        anchors.fill: parent
        radius: Tokens.radiusTile
        color: batteryGauge.emptyColor
        border.width: Tokens.borderThin
        border.color: batteryGauge.borderColor

        Behavior on color {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Behavior on border.color {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Rectangle {
            id: fillRect

            x: batteryGauge.fillInset
            y: batteryGauge.fillInset
            width: (body.width - batteryGauge.fillInset * 2) * batteryGauge.level
            height: body.height - batteryGauge.fillInset * 2
            radius: Tokens.radiusChip
            color: batteryGauge.levelColor

            Behavior on width {
                NumberAnimation { duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
            }

            Behavior on color {
                ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
            }
        }

        Item {
            id: fillClip
            x: fillRect.x
            y: 0
            width: fillRect.width
            height: body.height
            clip: true

            // The charge-glyph slot is always reserved (opacity toggles,
            // not visibility) so the digits don't shift sideways the
            // instant a charger is plugged/unplugged.
            Row {
                id: contentRowFill
                x: (body.width - implicitWidth) / 2 - fillClip.x
                y: (body.height - implicitHeight) / 2
                spacing: Tokens.space1

                SvgIcon {
                    iconName: "zap"
                    iconSize: Tokens.iconSmall
                    iconColor: batteryGauge.activeOnFillTextColor
                    opacity: batteryGauge.charging ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                    }
                }

                Text {
                    text: batteryGauge.displayedPercentage + "%"
                    color: batteryGauge.activeOnFillTextColor
                    font.family: batteryGauge.textFamily
                    font.weight: Tokens.weightTitle
                    font.pixelSize: Tokens.textCaption
                }
            }
        }

        Item {
            id: emptyClip
            x: fillRect.x + fillRect.width
            y: 0
            width: body.width - x
            height: body.height
            clip: true

            Row {
                id: contentRowEmpty
                x: (body.width - implicitWidth) / 2 - emptyClip.x
                y: (body.height - implicitHeight) / 2
                spacing: Tokens.space1

                SvgIcon {
                    iconName: "zap"
                    iconSize: Tokens.iconSmall
                    iconColor: batteryGauge.onEmptyTextColor
                    opacity: batteryGauge.charging ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                    }
                }

                Text {
                    text: batteryGauge.displayedPercentage + "%"
                    color: batteryGauge.onEmptyTextColor
                    font.family: batteryGauge.textFamily
                    font.weight: Tokens.weightTitle
                    font.pixelSize: Tokens.textCaption
                }
            }
        }
    }

    HoverHandler {
        id: batteryHover

        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    }

    MinimalTooltip {
        parent: batteryGauge
        visible: batteryHover.hovered
        text: batteryGauge.tooltipText
        backgroundColor: batteryGauge.backgroundColor
        borderColor: batteryGauge.borderColor
        textColor: batteryGauge.textColor
        textFamily: batteryGauge.textFamily
    }
}

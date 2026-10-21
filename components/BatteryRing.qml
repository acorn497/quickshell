import QtQuick
import QtQuick.Shapes

// Uncarded charge ring. Pure presentation: battery readings, state and
// health tooltip are injected by the control center.
Item {
    id: batteryRing

    property real percentage: 100
    property bool charging: false
    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color warningColor: "#F26D6D"
    property color fillColor: "#8FEA63"
    property color backgroundColor: "#F0333F36"
    property string textFamily: "SF Pro Text"
    property string tooltipText: ""
    property real strokeWidth: Tokens.space1

    readonly property real level: isFinite(percentage) ? Math.max(0, Math.min(1, percentage / 100)) : 0
    readonly property int displayedPercentage: Math.round(level * 100)
    readonly property bool lowBattery: displayedPercentage <= 15 && !charging
    readonly property color quietFillColor: Qt.rgba(mutedTextColor.r, mutedTextColor.g, mutedTextColor.b, 0.3)
    readonly property color levelColor: lowBattery ? warningColor : charging ? fillColor : quietFillColor
    readonly property real diameter: Math.min(width, height)
    readonly property real arcRadius: (diameter - strokeWidth) / 2
    property real displaySweep: level * 360

    Behavior on displaySweep {
        NumberAnimation { duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.rgba(batteryRing.textColor.r, batteryRing.textColor.g, batteryRing.textColor.b, 0.08)
            strokeWidth: batteryRing.strokeWidth
            capStyle: ShapePath.FlatCap
            PathAngleArc {
                centerX: batteryRing.width / 2
                centerY: batteryRing.height / 2
                radiusX: batteryRing.arcRadius
                radiusY: batteryRing.arcRadius
                startAngle: 270
                sweepAngle: 360
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: batteryRing.levelColor
            strokeWidth: batteryRing.strokeWidth
            capStyle: ShapePath.FlatCap
            // PathAngleArc uses 3 o'clock as zero and clockwise positive:
            // 270 starts at 12 o'clock, as in CircularGauge.
            PathAngleArc {
                centerX: batteryRing.width / 2
                centerY: batteryRing.height / 2
                radiusX: batteryRing.arcRadius
                radiusY: batteryRing.arcRadius
                startAngle: 270
                sweepAngle: batteryRing.displaySweep
            }
        }
    }

    Text {
        anchors.fill: parent
        text: batteryRing.displayedPercentage
        color: batteryRing.lowBattery ? batteryRing.warningColor : batteryRing.textColor
        font.family: batteryRing.textFamily
        font.pixelSize: Tokens.textBodyLarge
        font.weight: Tokens.weightTitle
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    HoverHandler {
        id: batteryHover
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    }

    MinimalTooltip {
        parent: batteryRing
        visible: batteryHover.hovered
        text: batteryRing.tooltipText
        backgroundColor: Qt.rgba(batteryRing.backgroundColor.r, batteryRing.backgroundColor.g, batteryRing.backgroundColor.b, 0.94)
        borderColor: Qt.rgba(batteryRing.textColor.r, batteryRing.textColor.g, batteryRing.textColor.b, 0.13)
        textColor: batteryRing.textColor
        textFamily: batteryRing.textFamily
    }
}

import QtQuick
import ".."

// Stereo segmented peak meter. `levels` and `holds` are dBFS per channel,
// already smoothed by the owner; -60 dB is the first segment, 0 dBFS the last.
Item {
    id: meter

    property var host
    property var levels: []
    property var holds: []
    property bool muted: false
    property int segments: 24
    property int rowHeight: Tokens.space4
    readonly property real floorDb: -60
    // Mono shows one row; anything else the first two channels (and two idle
    // rows before capture starts, so the slot never changes height).
    readonly property int rows: levels.length === 1 ? 1 : 2

    implicitHeight: 2 * rowHeight + Tokens.space1
    height: implicitHeight

    function segmentIndex(db) {
        if (!isFinite(db))
            return -1;
        return Math.floor((Math.min(0, db) - floorDb) / -floorDb * segments);
    }

    Column {
        anchors.fill: parent
        spacing: Tokens.space1

        Repeater {
            model: meter.rows

            Item {
                id: meterRow

                required property int index
                readonly property real level: meter.levels.length > index ? meter.levels[index] : meter.floorDb
                readonly property real hold: meter.holds.length > index ? meter.holds[index] : meter.floorDb
                // A segment is lit when the level reaches its lower edge; the hold
                // tick is the one segment kept lit at the held peak.
                readonly property int litTop: meter.segmentIndex(level) - 1
                readonly property int holdSegment: Math.min(meter.segments - 1, meter.segmentIndex(hold))

                width: parent.width
                height: meter.rowHeight

                Text {
                    id: channelLabel

                    width: Tokens.space4
                    anchors.verticalCenter: parent.verticalCenter
                    text: meter.rows === 1 ? "M" : meterRow.index === 0 ? "L" : "R"
                    color: meter.host.faintTextColor
                    font.family: meter.host.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightTitle
                }

                Row {
                    id: segmentRow

                    anchors.left: channelLabel.right
                    anchors.right: parent.right
                    height: parent.height
                    spacing: Tokens.space0

                    Repeater {
                        model: meter.segments

                        Rectangle {
                            required property int index
                            // dBFS at this segment's upper edge picks its band.
                            readonly property real upperDb: meter.floorDb - meter.floorDb * (index + 1) / meter.segments
                            readonly property bool lit: index <= meterRow.litTop || index === meterRow.holdSegment

                            width: (segmentRow.width - segmentRow.spacing * (meter.segments - 1)) / meter.segments
                            height: segmentRow.height
                            radius: Tokens.borderThick
                            color: !lit ? meter.host.panelOffFillColor
                                : meter.muted ? meter.host.faintTextColor
                                : index >= meter.segments - 2 || upperDb > -3 ? meter.host.warningColor
                                : upperDb > -12 ? meter.host.tertiaryAccentColor
                                : meter.host.secondaryAccentColor
                        }
                    }
                }
            }
        }
    }
}

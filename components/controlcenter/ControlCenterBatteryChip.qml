import QtQuick
import ".."

// Horizontal battery glyph plus percentage, coloured by charge level.
Item {
    id: chip

    property var host
    // 0..1
    property real level: 0
    readonly property real clamped: isFinite(level) ? Math.max(0, Math.min(1, level)) : 0
    readonly property color levelColor: clamped <= 0.20 ? host.warningColor
        : clamped <= 0.50 ? host.tertiaryAccentColor : host.secondaryAccentColor

    // Glyph geometry in px: 18x9 body (border included), 2px nub, 1.5px fill inset.
    readonly property int bodyWidth: 18
    readonly property int bodyHeight: 9
    readonly property int nubWidth: 2
    readonly property int nubHeight: 4
    readonly property real fillInset: 1.5

    implicitWidth: bodyWidth + nubWidth + Tokens.space1 + percentText.implicitWidth
    implicitHeight: Math.max(bodyHeight, percentText.implicitHeight)

    Rectangle {
        id: body
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: chip.bodyWidth
        height: chip.bodyHeight
        radius: Tokens.space0
        color: "transparent"
        border.width: Tokens.borderThin
        border.color: Qt.alpha(chip.levelColor, 0.6)

        Rectangle {
            x: chip.fillInset
            y: chip.fillInset
            width: Math.max(0, (parent.width - chip.fillInset * 2) * chip.clamped)
            height: parent.height - chip.fillInset * 2
            radius: Math.max(0, parent.radius - chip.fillInset)
            color: chip.levelColor
        }
    }
    Rectangle {
        anchors.left: body.right
        anchors.verticalCenter: body.verticalCenter
        width: chip.nubWidth
        height: chip.nubHeight
        radius: Tokens.borderThin
        color: Qt.alpha(chip.levelColor, 0.6)
    }
    Text {
        id: percentText
        anchors.left: body.right
        anchors.leftMargin: chip.nubWidth + Tokens.space1
        anchors.verticalCenter: parent.verticalCenter
        text: Math.round(chip.clamped * 100) + "%"
        color: chip.levelColor
        font.family: chip.host.textFamily
        font.pixelSize: Tokens.textCaption
        font.features: { "tnum": 1 }
    }
}

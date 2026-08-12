import QtQuick

// Eyebrow label that introduces a settings section.
// One role, one look: 12px DemiBold, full-strength text color, slight tracking.
Text {
    id: sectionLabel

    property color textColor: "#E7ECD8"
    property string textFamily: "Manrope ExtraLight"
    property int textSize: Tokens.textSmall

    color: textColor
    font.family: textFamily
    font.weight: Tokens.weightTitle
    font.pixelSize: textSize
    font.letterSpacing: 0.6
}

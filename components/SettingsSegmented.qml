import QtQuick
import QtQuick.Layouts

Item {
    id: segmented

    required property var settings
    property var options: []
    property var current
    property int horizontalPadding: Tokens.settingsPillPadding
    signal selected(var value)

    implicitWidth: pills.implicitWidth
    implicitHeight: pills.implicitHeight

    RowLayout {
        id: pills
        spacing: Tokens.space3
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        Repeater {
            model: segmented.options

            PillButton {
                required property var modelData

                TextMetrics {
                    id: pillMetrics
                    text: modelData.label
                    font.family: segmented.settings.textFamily
                    font.pixelSize: Tokens.textSmall
                    font.weight: Tokens.weightEmphasis
                }

                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: pillMetrics.advanceWidth + segmented.horizontalPadding
                label: modelData.label
                selected: segmented.current === modelData.value
                interactive: segmented.enabled
                selectedColor: segmented.settings.activeFillColor
                backgroundColor: segmented.settings.mutedCardColor
                selectedTextColor: segmented.settings.textColor
                mutedTextColor: segmented.settings.mutedTextColor
                textFamily: segmented.settings.textFamily
                textSize: Tokens.textSmall
                onClicked: segmented.selected(modelData.value)
            }
        }
    }
}

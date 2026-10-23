import QtQuick
import QtQuick.Layouts

SettingsCard {
    id: row

    required property var settings
    property string iconName: ""
    property string title: ""
    property string subtitle: ""
    property var resetKeys: []
    property int labelWidth: Tokens.settingsLabelWidth
    property int contentSpacing: Tokens.space2
    default property alias rightContent: rightControls.data

    width: parent ? parent.width : implicitWidth
    // Grows downward by the subtitle's extra lines only, so single-line rows keep the shared height.
    height: Tokens.settingsRowHeight + (subtitleText.visible && subtitleText.lineCount > 1 ? subtitleText.height * (subtitleText.lineCount - 1) / subtitleText.lineCount : 0)
    fillColor: settings.cardColor

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.settingsRowInset
        anchors.rightMargin: Tokens.settingsRowInset
        spacing: row.contentSpacing

        // Icon and title share a fixed gap. contentSpacing also spaces the
        // controls, so pages that widen it must not widen the icon gap too.
        RowLayout {
            spacing: Tokens.settingsIconGap
            Layout.preferredWidth: row.labelWidth > 0 ? (row.iconName.length > 0 ? Tokens.iconSmall + Tokens.settingsIconGap : 0) + row.labelWidth : 0
            Layout.minimumWidth: 0
            Layout.fillWidth: row.labelWidth <= 0
            Layout.alignment: Qt.AlignVCenter

            // SvgIcon anchors itself to its parent's verticalCenter, which a layout
            // must not manage, so it sits in a plain Item.
            Item {
                visible: row.iconName.length > 0
                implicitWidth: Tokens.iconSmall
                implicitHeight: Tokens.iconSmall
                Layout.alignment: Qt.AlignVCenter

                SvgIcon {
                    iconName: row.iconName
                    iconColor: row.settings.textColor
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }
            }

            Column {
                spacing: Tokens.space0
                Layout.preferredWidth: row.labelWidth
                Layout.minimumWidth: 0
                Layout.fillWidth: row.labelWidth <= 0
                Layout.alignment: Qt.AlignVCenter

                Row {
                    width: parent.width
                    spacing: Tokens.space1

                    Text {
                        width: Math.min(implicitWidth, parent.width - resetButton.width - parent.spacing)
                        text: row.title
                        color: row.settings.textColor
                        font.family: row.settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                        elide: Text.ElideRight
                    }

                    SettingsResetButton {
                        id: resetButton
                        settings: row.settings
                        keys: row.resetKeys
                    }
                }

                // A label-less row (labelWidth 0) has its controls right after the text, so a long
                // subtitle (a wallpaper file name) wraps instead of running under them; the card grows.
                Text {
                    id: subtitleText
                    visible: row.subtitle.length > 0
                    width: row.labelWidth <= 0 ? parent.width : implicitWidth
                    wrapMode: row.labelWidth <= 0 ? Text.WrapAtWordBoundaryOrAnywhere : Text.NoWrap
                    text: row.subtitle
                    color: row.settings.mutedTextColor
                    font.family: row.settings.textFamily
                    font.weight: Tokens.weightBody
                    font.pixelSize: Tokens.textSmall
                }
            }
        }

        Item {
            visible: row.labelWidth > 0
            Layout.fillWidth: row.labelWidth > 0
        }

        RowLayout {
            id: rightControls
            spacing: row.contentSpacing
            Layout.alignment: Qt.AlignVCenter
        }
    }
}

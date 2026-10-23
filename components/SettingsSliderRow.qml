import QtQuick
import QtQuick.Layouts

SettingsCard {
    id: sliderRow

    required property var settings
    property string title: ""
    property string subtitle: ""
    property string iconName: "circle-plus"
    property var resetKeys: []
    property real value: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property string unit: ""
    property string minLabel: ""
    property int minLabelWidth: 24
    property int readoutWidth: 46
    property bool sliderEnabled: true
    property bool expanded: false
    property bool commitOnCancel: true
    property real labelWidth: Tokens.settingsSliderLabelWidth
    signal committed(real value)

    property real pendingValue: value
    property bool dragging: false

    width: parent ? parent.width : implicitWidth
    height: expanded ? 98 : Tokens.settingsRowHeight
    fillColor: settings.cardColor

    onValueChanged: {
        if (!dragging)
            pendingValue = value;
    }

    function valueAt(position) {
        const activeTrackWidth = expanded ? expandedTrack.width : compactTrack.width;
        const ratio = Math.max(0, Math.min(1, position / activeTrackWidth));
        const rawValue = from + ratio * (to - from);
        return Math.max(from, Math.min(to, from + Math.round((rawValue - from) / step) * step));
    }

    function commitPending() {
        const nextValue = pendingValue;
        dragging = false;
        committed(nextValue);
    }

    function cancelPending() {
        if (commitOnCancel) {
            commitPending();
        } else {
            dragging = false;
            pendingValue = value;
        }
    }

    Item {
        anchors.fill: parent

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Tokens.settingsRowInset
            anchors.rightMargin: Tokens.settingsRowInset
            spacing: Tokens.space3
            visible: sliderRow.expanded

            Row {
                width: parent.width
                height: 30
                spacing: Tokens.settingsIconGap

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: sliderRow.iconName
                    iconColor: sliderRow.settings.textColor
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Tokens.iconSmall - Tokens.settingsIconGap
                    spacing: Tokens.space0

                    Row {
                        width: parent.width
                        spacing: Tokens.space1

                        Text {
                            width: Math.min(implicitWidth, parent.width - resetButton.width - parent.spacing)
                            text: sliderRow.title
                            color: sliderRow.settings.textColor
                            font.family: sliderRow.settings.titleFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBodyLarge
                            elide: Text.ElideRight
                        }

                        SettingsResetButton {
                            id: resetButton
                            settings: sliderRow.settings
                            keys: sliderRow.resetKeys
                        }
                    }

                    Text {
                        text: sliderRow.subtitle
                        color: sliderRow.settings.mutedTextColor
                        font.family: sliderRow.settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }
            }

            RowLayout {
                width: parent.width
                height: 24
                spacing: Tokens.space3

                Text {
                    visible: sliderRow.minLabel.length > 0
                    text: sliderRow.minLabel
                    color: sliderRow.settings.mutedTextColor
                    font.family: sliderRow.settings.textFamily
                    font.pixelSize: Tokens.textSmall
                    Layout.preferredWidth: sliderRow.minLabelWidth
                    Layout.alignment: Qt.AlignVCenter
                }

                SettingsSliderTrack {
                    id: expandedTrack
                    settings: sliderRow.settings
                    pendingValue: sliderRow.pendingValue
                    from: sliderRow.from
                    to: sliderRow.to
                    interactive: sliderRow.sliderEnabled
                    onDragStarted: sliderRow.dragging = true
                    onPositionChanged: function(position) {
                        sliderRow.pendingValue = sliderRow.valueAt(position);
                    }
                    onDragReleased: sliderRow.commitPending()
                    onDragCanceled: sliderRow.cancelPending()
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                }

                Text {
                    text: sliderRow.pendingValue + sliderRow.unit
                    color: sliderRow.settings.textColor
                    font.family: sliderRow.settings.textFamily
                    font.pixelSize: Tokens.textBody
                    horizontalAlignment: Text.AlignRight
                    Layout.preferredWidth: sliderRow.readoutWidth
                    Layout.alignment: Qt.AlignVCenter
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Tokens.settingsRowInset
            anchors.rightMargin: Tokens.settingsRowInset
            spacing: Tokens.space3
            visible: !sliderRow.expanded

            Row {
                spacing: Tokens.settingsIconGap
                Layout.preferredWidth: sliderRow.labelWidth
                Layout.alignment: Qt.AlignVCenter

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: sliderRow.iconName
                    iconColor: sliderRow.settings.textColor
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                // Elide rather than run into the track when a title outgrows labelWidth.
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, sliderRow.labelWidth - Tokens.iconSmall - Tokens.settingsIconGap)
                    text: sliderRow.title
                    color: sliderRow.settings.textColor
                    font.family: sliderRow.settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                    elide: Text.ElideRight
                }
            }

            SettingsSliderTrack {
                id: compactTrack
                settings: sliderRow.settings
                pendingValue: sliderRow.pendingValue
                from: sliderRow.from
                to: sliderRow.to
                interactive: sliderRow.sliderEnabled
                onDragStarted: sliderRow.dragging = true
                onPositionChanged: function(position) {
                    sliderRow.pendingValue = sliderRow.valueAt(position);
                }
                onDragReleased: sliderRow.commitPending()
                onDragCanceled: sliderRow.cancelPending()
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: sliderRow.pendingValue + sliderRow.unit
                color: sliderRow.settings.textColor
                font.family: sliderRow.settings.textFamily
                font.pixelSize: Tokens.textBody
                horizontalAlignment: Text.AlignRight
                Layout.preferredWidth: sliderRow.readoutWidth
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

}

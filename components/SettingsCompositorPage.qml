import QtQuick
import QtQuick.Controls

Item {
    required property var settings

    implicitHeight: compositorContent.implicitHeight

    Column {
        id: compositorContent

        width: parent.width
        // space3 between a label and its cards and between sibling cards.
        // Section-to-section distance comes from topPadding on the labels below.
        spacing: Tokens.space3
        visible: settings.selectedSettingsTab === 5

        SectionLabel {
            text: "Hyprland"
            textColor: settings.textColor
            textFamily: settings.textFamily
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: Tokens.space2

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "monitor"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "No Cursor Warps"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: "Set cursor:no_warps at runtime"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: settings.hyprlandCursorNoWarps
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.setHyprlandCursorNoWarps(checked);
                    }
                }
            }
        }

        SectionLabel {
            text: "Motion"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: Tokens.space3

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "wind"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 154
                    text: "Animation Speed"
                    color: settings.textColor
                    font.family: settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                }

                Item {
                    width: Math.max(0, parent.width - Tokens.iconSmall - 154 - 58 - 82 - 54 - Tokens.space3 * 5)
                    height: 1
                }

                Repeater {
                    model: settings.motionOptions

                    PillButton {
                        required property var modelData

                        anchors.verticalCenter: parent.verticalCenter
                        width: modelData.width
                        label: modelData.label
                        selected: settings.motionLevel === modelData.value
                        interactive: true
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: settings.motionLevelSelected(modelData.value)
                    }
                }
            }
        }

        SectionLabel {
            text: "Timing"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                spacing: Tokens.space2

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "gauge"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "Expand / Collapse Speed"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: settings.barResizeDuration > 0 ? "Custom " + settings.barResizeDuration + " ms" : "Auto — follows Animation Speed"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: settings.barResizeDuration > 0
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.setBarResizeDurationEnabled(checked);
                    }
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor
            opacity: settings.barResizeDuration > 0 ? 1 : 0.5

            Row {
                spacing: Tokens.space3

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2
                    width: 92

                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "circle-plus"
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Duration"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }
                }

                Rectangle {
                    id: barResizeTrack

                    anchors.verticalCenter: parent.verticalCenter
                    // Row leftovers: 92px label group + 46px readout + two gaps.
                    width: parent.width - 92 - 46 - Tokens.space3 * 2
                    height: 3
                    radius: 2
                    color: settings.softBorderColor

                    Rectangle {
                        width: parent.width * (settings.pendingBarResizeDuration - 80) / 320
                        height: parent.height
                        radius: parent.radius
                        color: settings.accentColor
                    }

                    Rectangle {
                        x: Math.max(0, Math.min(parent.width - width, parent.width * (settings.pendingBarResizeDuration - 80) / 320 - width / 2))
                        anchors.verticalCenter: parent.verticalCenter
                        width: 12
                        height: 12
                        radius: height / 2
                        color: settings.textColor
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -7
                        enabled: settings.barResizeDuration > 0
                        cursorShape: Qt.PointingHandCursor
                        onPressed: function(mouse) {
                            settings.setBarResizeDurationFromPosition(mouse.x - 7, barResizeTrack.width);
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                settings.setBarResizeDurationFromPosition(mouse.x - 7, barResizeTrack.width);
                        }
                        onReleased: settings.commitBarResizeDuration()
                        onCanceled: settings.commitBarResizeDuration()
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 46
                    text: settings.pendingBarResizeDuration + " ms"
                    color: settings.textColor
                    font.family: settings.textFamily
                    font.pixelSize: Tokens.textBody
                    horizontalAlignment: Text.AlignRight
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                spacing: Tokens.space2

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "zap"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "Entrance Speed"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: settings.modalEnterDuration > 0 ? "Custom " + settings.modalEnterDuration + " ms" : "Auto — follows Animation Speed"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: settings.modalEnterDuration > 0
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.setModalEnterDurationEnabled(checked);
                    }
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor
            opacity: settings.modalEnterDuration > 0 ? 1 : 0.5

            Row {
                spacing: Tokens.space3

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2
                    width: 92

                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "circle-plus"
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Duration"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }
                }

                Rectangle {
                    id: modalEnterTrack

                    anchors.verticalCenter: parent.verticalCenter
                    // Row leftovers: 92px label group + 46px readout + two gaps.
                    width: parent.width - 92 - 46 - Tokens.space3 * 2
                    height: 3
                    radius: 2
                    color: settings.softBorderColor

                    Rectangle {
                        width: parent.width * (settings.pendingModalEnterDuration - 100) / 300
                        height: parent.height
                        radius: parent.radius
                        color: settings.accentColor
                    }

                    Rectangle {
                        x: Math.max(0, Math.min(parent.width - width, parent.width * (settings.pendingModalEnterDuration - 100) / 300 - width / 2))
                        anchors.verticalCenter: parent.verticalCenter
                        width: 12
                        height: 12
                        radius: height / 2
                        color: settings.textColor
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -7
                        enabled: settings.modalEnterDuration > 0
                        cursorShape: Qt.PointingHandCursor
                        onPressed: function(mouse) {
                            settings.setModalEnterDurationFromPosition(mouse.x - 7, modalEnterTrack.width);
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                settings.setModalEnterDurationFromPosition(mouse.x - 7, modalEnterTrack.width);
                        }
                        onReleased: settings.commitModalEnterDuration()
                        onCanceled: settings.commitModalEnterDuration()
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 46
                    text: settings.pendingModalEnterDuration + " ms"
                    color: settings.textColor
                    font.family: settings.textFamily
                    font.pixelSize: Tokens.textBody
                    horizontalAlignment: Text.AlignRight
                }
            }
        }

        SectionLabel {
            text: "Blur"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                spacing: Tokens.space2

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "wind"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "Background Blur"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: "Strongest " + settings.pendingBlurStrength + "%"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: settings.blurStrength > 0
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.setBlurEnabled(checked);
                    }
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                spacing: Tokens.space3

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2
                    width: 92

                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "circle-plus"
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Strength"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }
                }

                Rectangle {
                    id: blurTrack

                    anchors.verticalCenter: parent.verticalCenter
                    // Fills what the 92px label group, the 30px readout and the
                    // two row gaps leave behind.
                    width: parent.width - 92 - 30 - Tokens.space3 * 2
                    height: 3
                    radius: 2
                    color: settings.softBorderColor

                    Rectangle {
                        width: parent.width * (settings ? settings.pendingBlurStrength : 0) / 100
                        height: parent.height
                        radius: parent.radius
                        color: settings.accentColor
                    }

                    Rectangle {
                        x: Math.max(0, Math.min(parent.width - width, parent.width * (settings ? settings.pendingBlurStrength : 0) / 100 - width / 2))
                        anchors.verticalCenter: parent.verticalCenter
                        width: 12
                        height: 12
                        radius: height / 2
                        color: settings.textColor
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -7
                        cursorShape: Qt.PointingHandCursor
                        onPressed: function(mouse) {
                            settings.setBlurFromPosition(mouse.x - 7, blurTrack.width);
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                settings.setBlurFromPosition(mouse.x - 7, blurTrack.width);
                        }
                        onReleased: settings.commitBlurStrength()
                        onCanceled: settings.commitBlurStrength()
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    text: settings.pendingBlurStrength + "%"
                    color: settings.textColor
                    font.family: settings.textFamily
                    font.pixelSize: Tokens.textBody
                    horizontalAlignment: Text.AlignRight
                }
            }
        }
    }
}

import QtQuick
import QtQuick.Controls
import QtMultimedia

Item {
    required property var settings

    implicitHeight: sidebarContent.implicitHeight

    Column {
        id: sidebarContent

        width: parent.width
        spacing: Tokens.space3

        SectionLabel {
            text: "General"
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
                    iconName: "video"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "Weather Video"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: "Play a video for the sidebar's current weather."
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: settings.weatherVideoEnabled
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.weatherVideoEnabledSelected(checked);
                    }
                }
            }
        }

        SectionLabel {
            text: "Per-condition overrides"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        Repeater {
            model: settings.weatherVideoRows

            SettingsCard {
                id: weatherVideoCard

                required property var modelData
                readonly property string weatherKind: modelData.value
                readonly property bool expanded: settings.expandedWeatherVideoKind === weatherKind

                width: sidebarContent.width
                // Content-sized: the 30px header row plus the padCard inset on
                // both edges lands on the standard 54px row when collapsed.
                height: weatherVideoContent.implicitHeight + Tokens.space3 * 2
                fillColor: settings.cardColor

                Column {
                    id: weatherVideoContent

                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    anchors.topMargin: Tokens.space3
                    anchors.bottomMargin: Tokens.space3
                    spacing: Tokens.space2

                    Row {
                        width: parent.width
                        height: 30
                        spacing: Tokens.space3

                        SvgIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: modelData.icon
                            iconSize: Tokens.iconSmall
                            opacity: 0.74
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 112
                            text: modelData.label
                            color: settings.textColor
                            font.family: settings.titleFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBodyLarge
                        }

                        Item {
                            width: Math.max(0, parent.width - Tokens.iconSmall - 112 - (weatherVideoCard.expanded ? weatherModeControls.implicitWidth : weatherModeStatus.width) - Tokens.tileSmall - Tokens.space3 * 4)
                            height: 1
                        }

                        Text {
                            id: weatherModeStatus

                            anchors.verticalCenter: parent.verticalCenter
                            width: 76
                            visible: !weatherVideoCard.expanded
                            text: settings.weatherVideoModeFor(weatherVideoCard.weatherKind) === "custom" ? "Custom" : "Default"
                            color: settings.mutedTextColor
                            font.family: settings.textFamily
                            font.pixelSize: Tokens.textSmall
                            horizontalAlignment: Text.AlignRight
                        }

                        Row {
                            id: weatherModeControls

                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Tokens.space2
                            visible: weatherVideoCard.expanded

                            Repeater {
                                model: settings.weatherVideoOptions

                                PillButton {
                                    required property var modelData

                                    width: modelData.width
                                    label: modelData.label
                                    selected: settings.weatherVideoModeFor(weatherVideoCard.weatherKind) === modelData.value
                                    interactive: true
                                    selectedColor: settings.activeFillColor
                                    backgroundColor: settings.mutedCardColor
                                    selectedTextColor: settings.textColor
                                    mutedTextColor: settings.mutedTextColor
                                    textFamily: settings.textFamily
                                    textSize: Tokens.textSmall
                                    onClicked: settings.weatherVideoModeSelected(weatherVideoCard.weatherKind, modelData.value)
                                }
                            }
                        }

                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            buttonSize: Tokens.tileSmall
                            iconName: "chevron-down"
                            iconSize: Tokens.iconSmall
                            rotation: weatherVideoCard.expanded ? 0 : -90
                            backgroundColor: settings.mutedCardColor
                            hoverColor: settings.backgroundColorAlt
                            pressedColor: settings.backgroundColorAlt
                            borderColor: settings.softBorderColor
                            hoverBorderWidth: Tokens.borderThin
                            tooltipText: weatherVideoCard.expanded ? "Hide preview" : "Preview"
                            tooltipDirection: "left"
                            tooltipBackgroundColor: settings.backgroundColor
                            tooltipBorderColor: settings.borderColor
                            tooltipTextColor: settings.textColor
                            tooltipTextFamily: settings.textFamily
                            onClicked: settings.toggleWeatherVideoPreview(weatherVideoCard.weatherKind)
                        }
                    }

                    Text {
                        width: parent.width
                        text: settings.registeredWeatherVideoPath(weatherVideoCard.weatherKind)
                        color: settings.mutedTextColor
                        font.family: settings.monoFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                        elide: Text.ElideMiddle
                        visible: weatherVideoCard.expanded
                    }

                    Rectangle {
                        width: parent.width
                        height: Tokens.controlMedium
                        radius: Tokens.radiusTile
                        color: settings.mutedCardColor
                        border.color: settings.softBorderColor
                        border.width: Tokens.borderThin
                        visible: weatherVideoCard.expanded && settings.weatherVideoModeFor(weatherVideoCard.weatherKind) === "custom"

                        TextInput {
                            anchors.fill: parent
                            anchors.leftMargin: Tokens.padRow
                            anchors.rightMargin: Tokens.padRow
                            verticalAlignment: TextInput.AlignVCenter
                            text: settings.weatherVideoPathFor(weatherVideoCard.weatherKind)
                            color: settings.textColor
                            selectionColor: settings.activeFillColor
                            selectedTextColor: settings.textColor
                            font.family: settings.monoFamily
                            font.pixelSize: Tokens.textBody
                            clip: true
                            selectByMouse: true
                            onActiveFocusChanged: {
                                settings.englishInputFocusChanged(activeFocus);
                            }
                            onEditingFinished: settings.weatherVideoPathSelected(weatherVideoCard.weatherKind, text)

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "/home/user/video.webm"
                                color: settings.mutedTextColor
                                font.family: settings.monoFamily
                                font.pixelSize: Tokens.textBody
                                opacity: parent.text.length === 0 ? 0.58 : 0
                                visible: opacity > 0
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: weatherVideoCard.expanded ? 190 : 0
                        radius: Tokens.radiusTile
                        clip: true
                        color: settings.mutedCardColor
                        border.color: settings.softBorderColor
                        border.width: weatherVideoCard.expanded ? Tokens.borderThin : 0
                        visible: weatherVideoCard.expanded

                        MediaPlayer {
                            id: weatherPreviewPlayer

                            source: settings.weatherVideoSourceFor(weatherVideoCard.weatherKind)
                            videoOutput: weatherPreviewOutput
                            audioOutput: AudioOutput {
                                muted: true
                            }
                            loops: MediaPlayer.Infinite
                            onSourceChanged: {
                                if (parent.visible && source.toString().length > 0)
                                    play();
                            }
                        }

                        VideoOutput {
                            id: weatherPreviewOutput

                            anchors.fill: parent
                            fillMode: VideoOutput.PreserveAspectCrop
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: "#18000000"
                        }

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 24
                            text: "No custom video set"
                            color: settings.mutedTextColor
                            font.family: settings.textFamily
                            font.pixelSize: Tokens.textBody
                            horizontalAlignment: Text.AlignHCenter
                            visible: settings.weatherVideoSourceFor(weatherVideoCard.weatherKind).toString().length === 0
                            elide: Text.ElideRight
                        }

                        onVisibleChanged: {
                            if (visible && weatherPreviewPlayer.source.toString().length > 0)
                                weatherPreviewPlayer.play();
                            else
                                weatherPreviewPlayer.stop();
                        }
                    }
                }
            }
        }
    }
}

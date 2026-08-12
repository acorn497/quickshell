import QtQuick
import QtMultimedia
import Qt5Compat.GraphicalEffects
import ".."

Column {
    id: dashboardPage

    property var panel

    spacing: Tokens.space3

    Item {
        id: dashboardHero

        width: parent.width
        height: 108

        WeatherVideoBackdrop {
            anchors.fill: parent
            panel: dashboardPage.panel
            visible: panel.weatherAvailable && panel.weatherVideoEnabled
        }

        Column {
            anchors.left: parent.left
            anchors.leftMargin: Tokens.padRow
            anchors.right: parent.right
            anchors.rightMargin: Tokens.padRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            Text {
                width: parent.width
                text: panel.uptimeText
                color: panel.mutedTextColor
                font.family: panel.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightTitle
                font.letterSpacing: 0
                opacity: 0.92
                elide: Text.ElideRight
            }

            Item {
                width: parent.width
                height: 48

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: panel.clockPart("hh")
                        color: panel.textColor
                        font.family: panel.titleFamily
                        font.weight: Tokens.weightDisplay
                        font.pixelSize: Tokens.textDisplay
                    }

                    Text {
                        width: Tokens.iconSmall
                        anchors.verticalCenter: parent.verticalCenter
                        text: ":"
                        color: panel.textColor
                        font.family: panel.titleFamily
                        font.weight: Tokens.weightDisplay
                        font.pixelSize: Tokens.textDisplay
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Text {
                        id: minuteText

                        anchors.verticalCenter: parent.verticalCenter
                        text: panel.clockPart("mm")
                        color: panel.textColor
                        font.family: panel.titleFamily
                        font.weight: Tokens.weightDisplay
                        font.pixelSize: Tokens.textDisplay
                    }

                    Text {
                        anchors.baseline: minuteText.baseline
                        anchors.baselineOffset: 0
                        leftPadding: 3
                        text: panel.clockPart("ss")
                        color: panel.mutedTextColor
                        font.family: panel.titleFamily
                        font.weight: Tokens.weightDisplay
                        font.pixelSize: Tokens.textTitle
                    }
                }

                WeatherBadge {
                    width: 116
                    height: 50
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    panel: dashboardPage.panel
                    visible: panel.weatherAvailable
                }
            }

            DateText {
                format: "dddd, MM/dd"
                textColor: panel.mutedTextColor
                textFamily: panel.textFamily
                textSize: Tokens.textBody
            }
        }
    }

    SidePanelCard {
        id: sessionCard

        panel: dashboardPage.panel
        width: parent.width
        // Card padding on every side around a 24px header row, the standard
        // gap, and the meter row. Keeping the arithmetic explicit prevents the
        // content from sitting off the card's visual center.
        height: Tokens.padCard * 2 + 24 + Tokens.space3 + meterRow.height

        Column {
            anchors.fill: parent
            anchors.margins: Tokens.padCard
            spacing: Tokens.space3

            Row {
                width: parent.width
                height: 24

                Text {
                    width: parent.width - 82
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Session"
                    color: panel.textColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textBodyLarge
                    font.weight: Tokens.weightTitle
                    elide: Text.ElideRight
                }

                Text {
                    width: 82
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Hyprland"
                    color: panel.mutedTextColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                }
            }

            Row {
                id: meterRow

                width: parent.width
                height: Tokens.rowHeight + Tokens.space4
                spacing: Tokens.space2

                MeterBlock {
                    width: (parent.width - Tokens.space2 * 2) / 3
                    panel: dashboardPage.panel
                    iconName: "cpu"
                    tintColor: panel.accentColor
                    label: "CPU Active"
                    value: Math.round(panel.cpuAverageUsage) + "%"
                    meter: panel.cpuAverageUsage / 100
                }

                MeterBlock {
                    width: (parent.width - Tokens.space2 * 2) / 3
                    panel: dashboardPage.panel
                    iconName: "memory-stick"
                    tintColor: panel.secondaryAccentColor
                    label: "Memory"
                    value: Math.round(panel.memoryUsage) + "%"
                    meter: panel.memoryUsage / 100
                }

                MeterBlock {
                    width: (parent.width - Tokens.space2 * 2) / 3
                    panel: dashboardPage.panel
                    iconName: "battery"
                    tintColor: panel.tertiaryAccentColor
                    label: "Battery"
                    value: panel.batteryRemainingText
                    meter: panel.batteryRemaining / 100
                }
            }
        }
    }

    SidePanelCard {
        id: connectivityCard

        panel: dashboardPage.panel
        width: parent.width
        height: Tokens.padCard * 2 + 22 + Tokens.space3 + Tokens.rowHeight

        Column {
            anchors.fill: parent
            anchors.margins: Tokens.padCard
            spacing: Tokens.space3

            Text {
                width: parent.width
                height: 22
                text: "Connectivity"
                color: panel.textColor
                font.family: panel.textFamily
                font.pixelSize: Tokens.textBodyLarge
                font.weight: Tokens.weightTitle
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }

            Row {
                width: parent.width
                height: Tokens.rowHeight
                spacing: Tokens.space2

                NetworkButton {
                    width: (parent.width - parent.spacing) / 2
                    panel: dashboardPage.panel
                    iconName: "wifi"
                    title: "Wi-Fi"
                    status: panel.wifiStatusText
                    active: panel.wifiConnected
                    available: true
                    onClicked: panel.openConnectivityManager("wifi")
                }

                NetworkButton {
                    width: (parent.width - parent.spacing) / 2
                    panel: dashboardPage.panel
                    iconName: "bluetooth"
                    title: "Bluetooth"
                    status: panel.bluetoothStatusText
                    active: panel.bluetoothEnabled
                    available: panel.bluetoothAvailable
                    onClicked: panel.openConnectivityManager("bluetooth")
                }
            }
        }
    }

    Item {
        width: parent.width
        height: Math.max(0, parent.height - dashboardHero.height - sessionCard.height - connectivityCard.height - dashboardPage.spacing * 3)
    }

    component WeatherBadge: Item {
        id: weatherBadge

        property var panel

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            SvgIcon {
                id: weatherBadgeIcon

                iconName: panel.weatherIconName()
                iconSize: 24
                opacity: 0.92
            }

            Column {
                width: Math.min(weatherBadge.width - weatherBadgeIcon.width - 3, Math.max(weatherTemperature.implicitWidth, weatherSummary.implicitWidth))
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                Text {
                    id: weatherTemperature

                    width: parent.width
                    text: panel.weatherTemperatureText
                    color: panel.textColor
                    font.family: panel.titleFamily
                    font.pixelSize: Tokens.textHeading
                    font.weight: Tokens.weightTitle
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                }

                Text {
                    id: weatherSummary

                    width: parent.width
                    text: panel.weatherSummary
                    color: panel.mutedTextColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                }
            }
        }
    }

    component WeatherVideoBackdrop: Item {
        id: weatherBackdrop

        property var panel

        onVisibleChanged: {
            if (visible)
                weatherBackdropPlayer.play();
            else
                weatherBackdropPlayer.stop();
        }

        MediaPlayer {
            id: weatherBackdropPlayer

            source: panel.weatherVideoSource()
            videoOutput: weatherBackdropVideo
            audioOutput: AudioOutput {
                muted: true
            }
            loops: MediaPlayer.Infinite
            onSourceChanged: {
                if (weatherBackdrop.visible)
                    play();
            }
        }

        Rectangle {
            id: roundedWeatherMask

            anchors.fill: parent
            radius: Tokens.radiusTile
            opacity: 0
        }

        VideoOutput {
            id: weatherBackdropVideo

            anchors.fill: parent
            opacity: 0
            fillMode: VideoOutput.PreserveAspectCrop
        }

        RadialGradient {
            id: spotlightMask

            anchors.fill: parent
            opacity: 0
            horizontalOffset: width * 0.24
            verticalOffset: -height * 0.04
            horizontalRadius: width * 0.78
            verticalRadius: height * 1.05
            angle: -8

            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: "#F0FFFFFF"
                }
                GradientStop {
                    position: 0.32
                    color: "#9AFFFFFF"
                }
                GradientStop {
                    position: 0.58
                    color: "#34FFFFFF"
                }
                GradientStop {
                    position: 0.82
                    color: "#08FFFFFF"
                }
                GradientStop {
                    position: 1
                    color: "#00FFFFFF"
                }
            }
        }

        Item {
            id: weatherBackdropLayer

            anchors.fill: parent
            visible: false
            opacity: 0.38

            OpacityMask {
                anchors.fill: parent
                source: weatherBackdropVideo
                maskSource: spotlightMask
                cached: false
            }

            Rectangle {
                anchors.fill: parent
                color: "#12000000"
            }
        }

        OpacityMask {
            anchors.fill: parent
            source: weatherBackdropLayer
            maskSource: roundedWeatherMask
            cached: false
        }
    }

    component NetworkButton: Rectangle {
        id: networkButton

        property var panel
        property string iconName: ""
        property string title: ""
        property string status: ""
        property bool active: false
        property bool available: true

        signal clicked()

        height: Tokens.rowHeight
        radius: Tokens.radiusRow
        opacity: available ? 1 : 0.5
        color: active ? panel.panelActiveFillColor : networkMouse.pressed ? panel.panelBackgroundAltColor : networkMouse.containsMouse ? panel.panelMutedCardColor : panel.panelCardColor
        border.color: active || networkMouse.containsMouse ? panel.panelActiveBorderColor : panel.softBorderColor
        border.width: Tokens.borderThin

        Row {
            anchors.fill: parent
            anchors.margins: Tokens.padRow
            spacing: Tokens.space2

            Rectangle {
                width: Tokens.tileSmall
                height: Tokens.tileSmall
                anchors.verticalCenter: parent.verticalCenter
                radius: Tokens.radiusTile
                color: active ? panel.panelBackgroundAltColor : panel.panelMutedCardColor

                SvgIcon {
                    anchors.centerIn: parent
                    iconName: networkButton.iconName
                    iconSize: Tokens.iconMedium
                    opacity: active ? 0.9 : 0.72
                }
            }

            Column {
                width: parent.width - Tokens.tileSmall - Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space0

                Text {
                    width: parent.width
                    text: networkButton.title
                    color: panel.textColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightEmphasis
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: networkButton.status
                    color: panel.mutedTextColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    elide: Text.ElideRight
                }
            }
        }

        MouseArea {
            id: networkMouse

            anchors.fill: parent
            enabled: networkButton.available
            hoverEnabled: networkButton.available
            cursorShape: Qt.PointingHandCursor
            onClicked: networkButton.clicked()
        }
    }

    component MeterBlock: Rectangle {
        id: meterBlock

        property var panel
        property string iconName: ""
        property string label: ""
        property string value: ""
        property real meter: 0
        property color tintColor: panel.panelActiveBorderColor

        height: Tokens.rowHeight + Tokens.space4
        radius: Tokens.radiusRow
        color: panel.panelCardColor
        border.color: panel.softBorderColor
        border.width: Tokens.borderThin

        Column {
            anchors.fill: parent
            anchors.margins: Tokens.padRow
            spacing: Tokens.space1

            Row {
                width: parent.width
                height: Tokens.tileSmall
                spacing: Tokens.space2

                Rectangle {
                    width: Tokens.tileSmall
                    height: Tokens.tileSmall
                    radius: Tokens.radiusTile
                    color: Qt.rgba(meterBlock.tintColor.r, meterBlock.tintColor.g, meterBlock.tintColor.b, 0.18)

                    SvgIcon {
                        anchors.centerIn: parent
                        iconName: meterBlock.iconName
                        iconSize: Tokens.iconMedium
                        opacity: 0.8
                    }
                }

                Text {
                    width: parent.width - Tokens.tileSmall - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    text: meterBlock.value
                    color: panel.textColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightEmphasis
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                }
            }

            Text {
                width: parent.width
                text: meterBlock.label
                color: panel.mutedTextColor
                font.family: panel.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightBody
                elide: Text.ElideRight
            }

            Rectangle {
                width: parent.width
                height: 4
                radius: 2
                color: panel.softBorderColor

                Rectangle {
                    width: Math.max(4, parent.width * Math.max(0, Math.min(1, meterBlock.meter)))
                    height: parent.height
                    radius: parent.radius
                    color: meterBlock.tintColor
                    opacity: 0.9
                }
            }
        }
    }
}

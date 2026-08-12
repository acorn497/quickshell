import QtQuick

Rectangle {
    id: centerBar

    signal notificationsRequested()

    property color backgroundColor: "#80202A20"
    property color borderColor: "#33FFFFFF"
    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color accentColor: "#8FEA63"
    property string textFamily: "SF Pro Text"
    property int textSize: Tokens.textBodyLarge
    property int barRadius: Tokens.radiusBar
    property color segmentColor: "#1A9BEF7D"
    property color warningColor: "#F26D6D"
    property real batteryPercentage: 100
    property bool batteryPresent: true
    property bool batteryCharging: false
    property bool networkStatusReady: false
    property bool wifiDisconnected: false
    property bool vpnActive: false
    property real contentLeftPadding: Tokens.space3
    property real contentRightPadding: Tokens.space3

    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.ceil(contentRow.implicitWidth + contentLeftPadding + contentRightPadding)
    height: parent.height
    radius: barRadius
    color: backgroundColor
    border.width: Tokens.borderThin + 0.5
    border.color: borderColor

    Behavior on width {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Row {
        id: contentRow

        anchors.left: parent.left
        anchors.leftMargin: centerBar.contentLeftPadding
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space2

        NotificationButton {
            hoverColor: centerBar.segmentColor
            pressedColor: Qt.rgba(centerBar.accentColor.r, centerBar.accentColor.g, centerBar.accentColor.b, 0.22)
            borderColor: centerBar.borderColor
            iconColor: centerBar.textColor
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            onClicked: centerBar.notificationsRequested()
        }

        AnimatedStatusIcon {
            active: centerBar.networkStatusReady && centerBar.wifiDisconnected
            iconName: "wifi-off"
            iconColor: centerBar.warningColor
            tooltipText: "Wi-Fi disconnected"
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            barResizeDuration: 180
            anchors.verticalCenter: parent.verticalCenter
        }

        AnimatedStatusIcon {
            active: centerBar.networkStatusReady && centerBar.vpnActive
            iconName: "shield-check"
            iconColor: centerBar.accentColor
            tooltipText: "VPN active"
            tooltipBackgroundColor: centerBar.backgroundColor
            tooltipBorderColor: centerBar.borderColor
            tooltipTextColor: centerBar.textColor
            tooltipTextFamily: centerBar.textFamily
            barResizeDuration: 180
            anchors.verticalCenter: parent.verticalCenter
        }

        Divider {
            dividerColor: centerBar.borderColor
        }

        Row {
            id: clockDateGroup

            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space0

            Clock {
                fixedWidth: true
                rightPadding: Tokens.space1
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                format: "hh:mm"
                textColor: centerBar.textColor
                textFamily: centerBar.textFamily
                textSize: centerBar.textSize
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "•"
                color: centerBar.textColor
                font.family: centerBar.textFamily
                font.pixelSize: Tokens.textBody
            }

            DateText {
                id: dateText

                leftPadding: Tokens.space0
                rightPadding: Tokens.space0
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                format: "dddd, MM/dd"
                fixedWeekdayWidth: true
                textColor: centerBar.textColor
                textFamily: centerBar.textFamily
                textSize: Tokens.textBody
            }
        }

        Divider {
            dividerColor: centerBar.borderColor
        }

        MediaVinyl {
            id: mediaVinyl

            textColor: centerBar.textColor
            mutedTextColor: centerBar.mutedTextColor
            accentColor: centerBar.accentColor
            hoverColor: centerBar.segmentColor
            textFamily: centerBar.textFamily
            // The disc stays a dark, opaque puck: the bar background darkened and
            // made fully opaque so it reads as vinyl in every theme.
            discColor: Qt.rgba(centerBar.backgroundColor.r * 0.5, centerBar.backgroundColor.g * 0.5, centerBar.backgroundColor.b * 0.5, 1)
            discBorderColor: Qt.rgba(centerBar.textColor.r, centerBar.textColor.g, centerBar.textColor.b, 0.44)
            grooveColor: Qt.rgba(centerBar.mutedTextColor.r, centerBar.mutedTextColor.g, centerBar.mutedTextColor.b, 0.13)
            spindleBorderColor: Qt.rgba(centerBar.textColor.r, centerBar.textColor.g, centerBar.textColor.b, 0.63)
            pressOverlayColor: Qt.rgba(centerBar.backgroundColor.r * 0.2, centerBar.backgroundColor.g * 0.2, centerBar.backgroundColor.b * 0.2, 0.5)
            playGlyphColor: centerBar.textColor
        }

        Divider {
            visible: mediaVinyl.visible
            dividerColor: centerBar.borderColor
        }

        BatteryPill {
            percentage: centerBar.batteryPercentage
            present: centerBar.batteryPresent
            charging: centerBar.batteryCharging
            textColor: centerBar.textColor
            mutedTextColor: centerBar.mutedTextColor
            warningColor: centerBar.warningColor
            textFamily: centerBar.textFamily
        }

    }

}

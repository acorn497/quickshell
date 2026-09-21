import QtQuick
import ".."

Rectangle {
    id: notificationRow

    property var host
    property var groupData
    readonly property var notifications: groupData && groupData.notifications ? groupData.notifications : []
    readonly property var primaryNotification: notifications.length > 0 ? notifications[0] : null
    readonly property bool grouped: notifications.length > 1
    readonly property bool expanded: grouped && NotificationService.groupExpanded(groupData.key)
    readonly property bool currentIsCritical: primaryNotification && Number(primaryNotification.urgency) === 2
    readonly property var category: NotificationService.category(primaryNotification)
    // Same two-tier scheme as the dashboard's ToggleRow (stateColor for "on",
    // warningColor for the one thing that overrides it) rather than a
    // distinct hue per notification category - keeps this row reading as
    // part of the same panel instead of a busier, more saturated list.
    readonly property color badgeTint: currentIsCritical ? host.warningColor : host.stateColor
    readonly property string bodyText: primaryNotification ? NotificationService.cleanText(primaryNotification.body) : ""
    readonly property var visibleActions: NotificationService.visibleActions(primaryNotification)
    readonly property bool hasActions: visibleActions.length > 0

    height: notificationContent.implicitHeight + Tokens.padCard * 2
    radius: Tokens.radiusRow
    // Hover/press feedback only when the row itself is clickable (grouped,
    // to expand) - same condition the cursor shape already used. Ungrouped
    // rows still get their own feedback from the dismiss/action buttons
    // inside them.
    color: notificationMouse.pressed ? Qt.darker(host.panelCardColor, 1.08) : (notificationMouse.containsMouse && notificationRow.grouped) ? Qt.lighter(host.panelCardColor, 1.12) : host.panelCardColor
    border.color: (notificationMouse.containsMouse && notificationRow.grouped) ? host.stateColor : host.softBorderColor
    border.width: Tokens.borderThin
    clip: true

    Behavior on color {
        ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
    }

    Behavior on border.color {
        ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
    }

    MouseArea {
        id: notificationMouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: notificationRow.grouped ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: notificationRow.grouped ? Qt.LeftButton : Qt.NoButton
        onClicked: NotificationService.toggleGroup(notificationRow.groupData.key)
    }

    Column {
        id: notificationContent

        anchors.fill: parent
        anchors.margins: Tokens.padCard
        spacing: Tokens.space1

        // Icon badge + title/app-name pair, same anatomy as the dashboard's
        // ToggleRow (badge, then a title-over-status Column) rather than the
        // previous three-stacked-rows layout - the app name moves in next to
        // the summary instead of getting a full-width row of its own.
        Row {
            width: parent.width
            height: Tokens.tileSmall
            spacing: Tokens.space2

            Rectangle {
                id: notificationBadge

                width: Tokens.tileSmall
                height: Tokens.tileSmall
                radius: Tokens.radiusTile
                color: Qt.rgba(notificationRow.badgeTint.r, notificationRow.badgeTint.g, notificationRow.badgeTint.b, notificationRow.currentIsCritical ? 0.24 : 0.1)

                SvgIcon {
                    anchors.centerIn: parent
                    iconName: notificationRow.category.icon
                    iconSize: Tokens.iconMedium
                    iconColor: notificationRow.badgeTint
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                // Keep the dismiss slot reserved while it appears on row
                // hover, so the count chip and title never reflow under the
                // pointer.
                width: Math.max(0, parent.width - Tokens.tileSmall - parent.spacing - (notificationRow.grouped ? notificationCount.width + parent.spacing : 0) - notificationDismiss.buttonSize - parent.spacing)
                spacing: Tokens.space0

                Text {
                    width: parent.width
                    text: notificationRow.primaryNotification ? notificationRow.primaryNotification.summary : "Notification"
                    color: host.textColor
                    font.family: host.textFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightEmphasis
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    // The grouped count already has its own chip to the
                    // right - repeating it here as "· N notifications" said
                    // the same thing twice.
                    text: notificationRow.groupData ? notificationRow.groupData.appName : "Application"
                    // Third text tier, dimmer than the body preview below -
                    // the app name is context, not content, and reading at
                    // the same weight as the body made everything in the
                    // row look equally important.
                    color: host.faintTextColor
                    font.family: host.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                id: notificationCount

                width: notificationRow.grouped ? Math.max(18, countText.implicitWidth + Tokens.space2) : 0
                height: 18
                anchors.verticalCenter: parent.verticalCenter
                visible: notificationRow.grouped
                radius: height / 2
                color: host.panelMutedCardColor
                border.color: host.softBorderColor
                border.width: Tokens.borderThin

                Text {
                    id: countText

                    anchors.centerIn: parent
                    text: notificationRow.notifications.length
                    color: host.textColor
                    font.family: host.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightEmphasis
                }
            }

            IconButton {
                id: notificationDismiss

                anchors.verticalCenter: parent.verticalCenter
                buttonSize: Tokens.controlSmall
                cornerRadius: Tokens.radiusChip
                iconName: "x"
                iconSize: Tokens.iconSmall
                backgroundColor: "transparent"
                hoverColor: host.panelMutedCardColor
                pressedColor: host.panelBackgroundAltColor
                borderColor: "transparent"
                tooltipText: "Dismiss"
                tooltipDirection: "left"
                tooltipBackgroundColor: host.panelBackgroundColor
                tooltipBorderColor: host.borderColor
                tooltipTextColor: host.textColor
                tooltipTextFamily: host.textFamily
                // Keep the layout slot present and hide the control itself so
                // revealing it cannot move the count chip.
                opacity: notificationMouse.containsMouse || notificationDismiss.hovered ? 1 : 0
                enabled: true
                visible: true
                onClicked: {
                    for (let i = 0; i < notificationRow.notifications.length; i++)
                        notificationRow.notifications[i].dismiss();
                }
            }
        }

        Text {
            width: parent.width
            // Two lines instead of four - a glance-height preview rather
            // than the full message, consistent with how compact the rest
            // of this panel's cards are.
            height: notificationRow.bodyText.length > 0 ? Math.min(40, implicitHeight) : 0
            visible: notificationRow.bodyText.length > 0
            text: notificationRow.bodyText
            textFormat: Text.PlainText
            color: host.mutedTextColor
            font.family: host.textFamily
            font.pixelSize: Tokens.textSmall
            font.weight: Tokens.weightBody
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            clip: true
        }

        Flow {
            id: actionFlow

            width: parent.width
            height: notificationRow.hasActions ? implicitHeight : 0
            visible: notificationRow.hasActions
            spacing: Tokens.space1

            Repeater {
                model: notificationRow.visibleActions

                Rectangle {
                    width: Math.min(actionText.implicitWidth + Tokens.space5, actionFlow.width)
                    height: 22
                    radius: height / 2
                    color: actionMouse.pressed ? host.panelBackgroundAltColor : actionMouse.containsMouse ? host.panelCardColor : host.panelMutedCardColor
                    border.color: actionMouse.containsMouse ? host.panelActiveBorderColor : host.softBorderColor
                    border.width: Tokens.borderThin

                    Behavior on color {
                        ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                    }

                    Behavior on border.color {
                        ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                    }

                    Text {
                        id: actionText

                        anchors.centerIn: parent
                        width: Math.max(0, parent.width - Tokens.space3)
                        text: NotificationService.actionText(modelData)
                        color: host.textColor
                        font.family: host.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightEmphasis
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                    }

                    MouseArea {
                        id: actionMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: modelData.invoke()
                    }
                }
            }
        }

        Column {
            id: expandedList

            width: parent.width
            spacing: Tokens.space1
            visible: notificationRow.expanded

            Repeater {
                model: notificationRow.expanded ? notificationRow.notifications : []

                ControlCenterNotificationChildRow {
                    width: expandedList.width
                    host: notificationRow.host
                    notification: modelData
                }
            }
        }
    }

    Behavior on height {
        NumberAnimation {
            duration: 150
            easing.type: Easing.OutCubic
        }
    }
}

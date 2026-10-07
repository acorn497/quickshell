import QtQuick
import ".."

Item {
    id: notificationsPage

    property var host
    property var notifications: []
    property string selectedApp: ""
    // Tracked notifications are in arrival order; reverse a copy so each
    // group's primary message and the group list start with the newest.
    readonly property var appGroups: NotificationService.groups(notifications.slice().reverse())
    readonly property var filteredGroups: selectedApp.length > 0
        ? appGroups.filter(group => group.key === selectedApp) : appGroups
    readonly property int selectedCount: filteredGroups.reduce((sum, group) => sum + group.notifications.length, 0)

    onAppGroupsChanged: {
        if (selectedApp.length > 0 && !appGroups.some(group => group.key === selectedApp))
            selectedApp = "";
    }
    onSelectedAppChanged: notificationFlickable.contentY = 0

    function countText(count) {
        return String(count).padStart(2, "0");
    }

    function clearAll() {
        const list = notifications.slice();
        for (let i = 0; i < list.length; i++)
            list[i].dismiss();
    }

    ControlCenterPageHeader {
        id: notificationsHeader

        width: parent.width
        host: notificationsPage.host
        title: "Notifications"
        countText: notificationsPage.countText(notificationsPage.notifications.length)

        Row {
            height: Tokens.tileSmall
            spacing: Tokens.space2

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Do Not Disturb"
                color: NotificationService.doNotDisturb ? notificationsPage.host.warningColor : notificationsPage.host.mutedTextColor
                font.family: notificationsPage.host.textFamily
                font.pixelSize: Tokens.textCaption
            }

            ToggleSwitch {
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.controlLarge
                height: Tokens.space5
                checked: NotificationService.doNotDisturb
                onColor: notificationsPage.host.warningColor
                offColor: notificationsPage.host.offFillColor
                knobColor: notificationsPage.host.textColor
                activeFocusOnTab: true
                border.width: activeFocus ? Tokens.borderThick : 0
                border.color: notificationsPage.host.warningColor
                Accessible.role: Accessible.CheckBox
                Accessible.name: "Do Not Disturb"
                Accessible.checked: checked
                Accessible.onPressAction: NotificationService.toggleDoNotDisturb()
                onToggled: checked => NotificationService.doNotDisturb = checked
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        NotificationService.toggleDoNotDisturb();
                        event.accepted = true;
                    }
                }
            }
        }

        ControlCenterSmallButton {
            host: notificationsPage.host
            label: "Clear all"
            iconName: "trash-2"
            enabled: notificationsPage.notifications.length > 0
            onClicked: notificationsPage.clearAll()
        }
    }

    ControlCenterCard {
        id: inboxCard

        anchors.left: parent.left
        anchors.top: notificationsHeader.bottom
        anchors.topMargin: Tokens.space3
        anchors.bottom: parent.bottom
        width: Tokens.space6 * 6
        host: notificationsPage.host

        ControlCenterSectionLabel {
            id: inboxLabel

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padCard
            host: notificationsPage.host
            label: "Inbox"
        }

        Item {
            id: summary

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: inboxLabel.bottom
            anchors.topMargin: Tokens.space3
            anchors.leftMargin: Tokens.padCard
            anchors.rightMargin: Tokens.padCard
            height: Tokens.textDisplay + Tokens.space2

            Text {
                id: totalCount

                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width / 2)
                text: notificationsPage.countText(notificationsPage.notifications.length)
                color: notificationsPage.host.accentColor
                font.family: notificationsPage.host.monoFamily
                font.pixelSize: Tokens.textDisplay
                font.features: { "tnum": 1 }
                fontSizeMode: Text.Fit
                minimumPixelSize: Tokens.textHeading
            }

            Column {
                anchors.left: totalCount.right
                anchors.leftMargin: Tokens.space3
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space1

                Text {
                    width: parent.width
                    text: "notifications"
                    color: notificationsPage.host.mutedTextColor
                    font.family: notificationsPage.host.textFamily
                    font.pixelSize: Tokens.textCaption
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: notificationsPage.appGroups.length + (notificationsPage.appGroups.length === 1 ? " application" : " applications")
                    color: notificationsPage.host.faintTextColor
                    font.family: notificationsPage.host.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.features: { "tnum": 1 }
                    elide: Text.ElideRight
                }
            }
        }

        Rectangle {
            id: shareBar

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: summary.bottom
            anchors.topMargin: Tokens.space3
            anchors.leftMargin: Tokens.padCard
            anchors.rightMargin: Tokens.padCard
            height: Tokens.space1
            radius: Tokens.radiusChip
            color: notificationsPage.host.offFillColor
            Accessible.name: "Selected applications' share of notifications"
            Accessible.description: notificationsPage.selectedCount + " of " + notificationsPage.notifications.length

            Rectangle {
                width: parent.width * (notificationsPage.notifications.length > 0
                    ? notificationsPage.selectedCount / notificationsPage.notifications.length : 0)
                height: parent.height
                radius: parent.radius
                color: notificationsPage.host.accentColor
            }
        }

        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: shareBar.bottom
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
            clip: true

            Flickable {
                id: appFlickable

                anchors.fill: parent
                contentHeight: appList.height
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                Column {
                    id: appList

                    width: parent.width
                    spacing: Tokens.space1

                    AppFilter {
                        width: appList.width
                        label: "All apps"
                        count: notificationsPage.notifications.length
                    }

                    Repeater {
                        model: notificationsPage.appGroups

                        AppFilter {
                            required property var modelData
                            width: appList.width
                            appKey: modelData.key
                            label: modelData.appName
                            count: modelData.notifications.length
                            appIcon: modelData.notifications[0].appIcon
                        }
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Tokens.barHeight
                visible: appFlickable.contentHeight > appFlickable.height + Tokens.borderThin
                    && appFlickable.contentY < appFlickable.contentHeight - appFlickable.height - Tokens.borderThin
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(notificationsPage.host.panelBackgroundColor, 0) }
                    GradientStop { position: 1; color: notificationsPage.host.panelBackgroundColor }
                }
            }
        }
    }

    ControlCenterCard {
        anchors.left: inboxCard.right
        anchors.leftMargin: Tokens.space3
        anchors.right: parent.right
        anchors.top: inboxCard.top
        anchors.bottom: inboxCard.bottom
        host: notificationsPage.host

        ControlCenterSectionLabel {
            id: activityLabel

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padCard
            host: notificationsPage.host
            label: "Recent activity"
            countText: notificationsPage.countText(notificationsPage.selectedCount)
        }

        Item {
            id: listViewport

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: activityLabel.bottom
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
            clip: true

            Flickable {
                id: notificationFlickable

                anchors.fill: parent
                clip: true
                contentHeight: notificationList.height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: notificationList

                    width: parent.width
                    spacing: Tokens.space2

                    Repeater {
                        model: notificationsPage.filteredGroups

                        ControlCenterNotificationRow {
                            required property var modelData
                            width: notificationList.width
                            host: notificationsPage.host
                            groupData: modelData
                            scrollViewport: notificationFlickable
                        }
                    }
                }
            }

            Text {
                anchors.fill: parent
                visible: notificationsPage.selectedCount === 0
                text: "No notifications"
                color: notificationsPage.host.mutedTextColor
                font.family: notificationsPage.host.textFamily
                font.pixelSize: Tokens.textBody
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            // Keep the existing bottom fade inside the fixed card viewport.
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Tokens.barHeight
                visible: notificationFlickable.contentHeight > notificationFlickable.height + Tokens.borderThin
                    && notificationFlickable.contentY < notificationFlickable.contentHeight - notificationFlickable.height - Tokens.borderThin
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(notificationsPage.host.panelBackgroundColor, 0) }
                    GradientStop { position: 0.5; color: Qt.alpha(notificationsPage.host.panelBackgroundColor, notificationsPage.host.panelBackgroundColor.a / 2) }
                    GradientStop { position: 1; color: notificationsPage.host.panelBackgroundColor }
                }
            }
        }
    }

    component AppFilter: Rectangle {
        id: filter

        property string appKey: ""
        property string label
        property string appIcon: ""
        property int count
        readonly property bool selected: notificationsPage.selectedApp === appKey

        height: Tokens.controlLarge
        radius: Tokens.radiusChip
        color: selected ? notificationsPage.host.panelActiveFillColor
            : filterMouse.containsMouse ? notificationsPage.host.panelMutedCardColor : "transparent"
        border.width: selected || activeFocus ? Tokens.borderThin : 0
        border.color: activeFocus ? notificationsPage.host.accentColor : notificationsPage.host.softBorderColor
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: label + ", " + count + " notifications"
        Accessible.onPressAction: notificationsPage.selectedApp = appKey
        onActiveFocusChanged: {
            if (activeFocus) {
                const viewport = appList.parent;
                viewport.contentY = Math.max(0, Math.min(viewport.contentHeight - viewport.height,
                    Math.max(y + height - viewport.height, Math.min(viewport.contentY, y))));
            }
        }
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                notificationsPage.selectedApp = appKey;
                event.accepted = true;
            }
        }

        NotificationAppIcon {
            id: filterIcon

            anchors.left: parent.left
            anchors.leftMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            appIcon: filter.appIcon
            fallbackIcon: filter.appKey.length > 0 ? "bell" : "layers"
            fallbackColor: notificationsPage.host.mutedTextColor
            iconSize: Tokens.iconMedium
        }

        Text {
            anchors.left: filterIcon.right
            anchors.leftMargin: Tokens.space2
            anchors.right: filterCount.left
            anchors.rightMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            text: filter.label
            color: filter.selected ? notificationsPage.host.textColor : notificationsPage.host.mutedTextColor
            font.family: notificationsPage.host.textFamily
            font.pixelSize: Tokens.textSmall
            elide: Text.ElideRight
        }

        Text {
            id: filterCount

            anchors.right: parent.right
            anchors.rightMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            text: notificationsPage.countText(filter.count)
            color: notificationsPage.host.mutedTextColor
            font.family: notificationsPage.host.monoFamily
            font.pixelSize: Tokens.textSmall
            font.features: { "tnum": 1 }
        }

        MouseArea {
            id: filterMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                filter.forceActiveFocus(Qt.MouseFocusReason);
                notificationsPage.selectedApp = filter.appKey;
            }
        }
    }
}

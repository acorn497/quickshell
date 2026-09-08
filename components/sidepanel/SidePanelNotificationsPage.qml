import QtQuick
import ".."

Column {
    id: notificationsPage

    property var panel
    property var notifications: []
    readonly property real desiredHeight: notificationsBackButton.height + notificationsHeader.height + spacing * 2 + notificationList.height + Tokens.space5

    spacing: Tokens.space3

    SidePanelBackButton {
        id: notificationsBackButton

        width: Tokens.backButtonWidth
        panel: notificationsPage.panel
        onClicked: panel.closeLaunchPage()
    }

    SidePanelPageHeader {
        id: notificationsHeader

        width: parent.width
        panel: notificationsPage.panel
        iconName: "bell"
        showIcon: false
        title: "Notifications"
        subtitle: notifications.length + " tracked"
    }

    SidePanelCard {
        width: parent.width
        height: Math.max(0, parent.height - notificationsBackButton.height - notificationsHeader.height - notificationsPage.spacing * 2)
        panel: notificationsPage.panel
        clip: true

        Flickable {
            anchors.fill: parent
            anchors.margins: Tokens.padCard
            clip: true
            contentHeight: notificationList.height
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: notificationList

                width: parent.width
                spacing: Tokens.space2

                Repeater {
                    model: NotificationService.groups(notifications)

                    SidePanelNotificationRow {
                        width: notificationList.width
                        panel: notificationsPage.panel
                        groupData: modelData
                    }
                }

                Text {
                    width: parent.width
                    height: notifications.length === 0 ? 120 : 0
                    visible: notifications.length === 0
                    text: "No notifications"
                    color: panel.mutedTextColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightBody
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}

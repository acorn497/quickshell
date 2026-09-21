import QtQuick
import ".."

// Thin header (title + count + Clear all) directly on the panel background,
// then the list directly below it - no wrapping card around the whole list.
// A wrapping card here used to render in the exact same fill color as each
// row inside it (both host.panelCardColor), so the "container" was
// invisible and the rows looked like they were floating loose on the panel
// rather than grouped. The dashboard doesn't wrap its cards in a container
// card either - individual cards sit straight on the panel background - so
// dropping the wrapper here is also the more dashboard-consistent shape.
Item {
    id: notificationsPage

    property var host
    property var notifications: []

    function clearAll() {
        const list = notifications.slice();
        for (let i = 0; i < list.length; i++)
            list[i].dismiss();
    }

    Item {
        id: notificationsHeader

        width: parent.width
        height: Tokens.controlSmall

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "Notifications"
            color: host.textColor
            font.family: host.titleFamily
            font.weight: Tokens.weightTitle
            font.pixelSize: Tokens.textBodyLarge
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space3

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: notificationsPage.notifications.length + " notifications"
                color: host.mutedTextColor
                font.family: host.textFamily
                font.weight: Tokens.weightBody
                font.pixelSize: Tokens.textCaption
            }

            Rectangle {
                id: clearAllButton

                anchors.verticalCenter: parent.verticalCenter
                width: clearAllText.implicitWidth + Tokens.space4
                height: Tokens.controlSmall
                visible: notificationsPage.notifications.length > 0
                radius: height / 2
                color: clearAllMouse.pressed ? host.panelBackgroundAltColor : clearAllMouse.containsMouse ? host.panelCardColor : "transparent"
                border.color: host.softBorderColor
                border.width: Tokens.borderThin

                Behavior on color {
                    ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                }

                Text {
                    id: clearAllText

                    anchors.centerIn: parent
                    text: "Clear all"
                    color: host.textColor
                    font.family: host.textFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textCaption
                }

                MouseArea {
                    id: clearAllMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: notificationsPage.clearAll()
                }
            }
        }
    }

    Item {
        id: listViewport

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: notificationsHeader.bottom
        // A touch more than the standard space3 card-to-card gap - flush
        // against the header read as cramped in a way the same gap between
        // two cards didn't.
        anchors.topMargin: Tokens.space4
        anchors.bottom: parent.bottom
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
                    model: NotificationService.groups(notifications)

                    ControlCenterNotificationRow {
                        width: notificationList.width
                        host: notificationsPage.host
                        groupData: modelData
                    }
                }

                Text {
                    width: parent.width
                    height: notifications.length === 0 ? 120 : 0
                    visible: notifications.length === 0
                    text: "No notifications"
                    color: host.mutedTextColor
                    font.family: host.textFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightBody
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // Fades the last ~44px of the list toward the panel background so a
        // cut-off card at the bottom edge reads as "more below" instead of
        // looking like a rendering glitch - a thin sliver of the next card
        // peeking through read as a layout error rather than an intentional
        // hint, however little of it happened to be showing. The middle
        // stop keeps the ramp gentle at the top instead of a flat linear
        // fade, so it settles in as soft rather than a visible band. Only
        // shown while there is actually more to scroll to.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 44
            visible: notificationFlickable.contentHeight > notificationFlickable.height + 1 && notificationFlickable.contentY < notificationFlickable.contentHeight - notificationFlickable.height - 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(host.backgroundColor.r, host.backgroundColor.g, host.backgroundColor.b, 0) }
                GradientStop { position: 0.5; color: Qt.rgba(host.backgroundColor.r, host.backgroundColor.g, host.backgroundColor.b, host.backgroundColor.a * 0.55) }
                GradientStop { position: 1.0; color: host.backgroundColor }
            }
        }
    }
}

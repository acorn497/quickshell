import QtQuick
import Qt5Compat.GraphicalEffects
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

    // Shared clock for the relative times; refreshed only while visible.
    property real now: Date.now()
    readonly property int selectedGroupIndex: appGroups.findIndex(group => group.key === selectedApp)
    readonly property var selectedGroup: selectedGroupIndex >= 0 ? appGroups[selectedGroupIndex] : null
    readonly property real latestArrival: notifications.reduce((latest, item) => Math.max(latest, NotificationService.arrivalTime(item)), 0)
    readonly property var shareSegments: appGroups.map((group, index) => ({
        "value": group.notifications.length,
        "color": segmentColor(index)
    }))

    component AppFilter: Rectangle {
        id: filter

        property string appKey: ""
        property string label
        property string appIcon: ""
        property int count
        // "All apps" has no segment, so it takes the plain accent.
        property color segmentColor: notificationsPage.host.accentColor
        readonly property bool selected: notificationsPage.selectedApp === appKey

        height: Tokens.tileSmall
        radius: Tokens.radiusChip
        color: selected ? Qt.alpha(notificationsPage.host.accentColor, 0.16)
            : filterMouse.containsMouse ? notificationsPage.host.panelMutedCardColor : "transparent"
        border.width: activeFocus ? Tokens.borderThin : 0
        border.color: notificationsPage.host.accentColor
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

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: Tokens.space2
            anchors.bottomMargin: Tokens.space2
            // borderThin + borderThick = 3: the accent bar's width, as for the timer ring stroke.
            width: Tokens.borderThin + Tokens.borderThick
            radius: width / 2
            visible: filter.selected
            color: filter.segmentColor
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

        Rectangle {
            id: filterDot

            anchors.left: filterIcon.right
            anchors.leftMargin: Tokens.space1
            anchors.verticalCenter: parent.verticalCenter
            // 6px dot: space1 + space0, no token of its own.
            width: filter.appKey.length > 0 ? Tokens.space1 + Tokens.space0 : 0
            height: width
            radius: width / 2
            visible: width > 0
            color: filter.segmentColor
        }

        Text {
            anchors.left: filterDot.visible ? filterDot.right : filterIcon.right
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

        Rectangle {
            id: filterCount

            anchors.right: parent.right
            anchors.rightMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            width: filterCountText.implicitWidth + Tokens.space2 * 2
            height: Tokens.space5 - Tokens.space1
            radius: Tokens.radiusChip
            color: notificationsPage.host.offFillColor

            Text {
                id: filterCountText

                anchors.centerIn: parent
                text: notificationsPage.countText(filter.count)
                color: filter.selected ? notificationsPage.host.accentColor : notificationsPage.host.mutedTextColor
                font.family: notificationsPage.host.textFamily
                font.pixelSize: Tokens.textCaption
                font.features: { "tnum": 1 }
            }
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

    onVisibleChanged: {
        if (visible)
            now = Date.now();
    }
    onAppGroupsChanged: {
        if (selectedApp.length > 0 && !appGroups.some(group => group.key === selectedApp))
            selectedApp = "";
    }
    onSelectedAppChanged: notificationFlickable.contentY = 0

    function countText(count) {
        return String(count).padStart(2, "0");
    }

    // Accent, secondary, tertiary, then muted for every group after the third.
    function segmentColor(index) {
        return index === 0 ? host.accentColor
            : index === 1 ? host.secondaryAccentColor
            : index === 2 ? host.tertiaryAccentColor : host.mutedTextColor;
    }

    function clearAll() {
        const list = notifications.slice();
        for (let i = 0; i < list.length; i++)
            list[i].dismiss();
    }

    Timer {
        interval: 30000
        repeat: true
        running: notificationsPage.visible
        onTriggered: notificationsPage.now = Date.now()
    }

    ControlCenterPageHeader {
        id: notificationsHeader

        width: parent.width
        host: notificationsPage.host
        title: "Notifications"
        countText: notificationsPage.countText(notificationsPage.notifications.length)
        countAccent: true

        Rectangle {
            id: dndToggle

            readonly property bool active: NotificationService.doNotDisturb
            readonly property color restFill: active ? Qt.alpha(notificationsPage.host.warningColor, 0.22) : notificationsPage.host.panelCardColor

            width: Tokens.tileSmall
            height: Tokens.tileSmall
            radius: Tokens.radiusTile
            color: dndMouse.pressed ? notificationsPage.host.cardWash(restFill, 0.10)
                : dndMouse.containsMouse ? notificationsPage.host.cardWash(restFill, 0.06) : restFill
            border.width: activeFocus ? Tokens.borderThick : Tokens.borderThin
            border.color: activeFocus ? notificationsPage.host.warningColor
                : active ? Qt.alpha(notificationsPage.host.warningColor, 0.45) : notificationsPage.host.softBorderColor
            activeFocusOnTab: true
            Accessible.role: Accessible.CheckBox
            Accessible.name: "Do Not Disturb"
            Accessible.checked: active
            Accessible.onPressAction: NotificationService.toggleDoNotDisturb()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    NotificationService.toggleDoNotDisturb();
                    event.accepted = true;
                }
            }

            Behavior on color {
                ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
            }

            SvgIcon {
                anchors.centerIn: parent
                iconName: "ban"
                iconSize: Tokens.iconMedium
                iconColor: dndToggle.active ? notificationsPage.host.warningColor : notificationsPage.host.mutedTextColor
            }

            MinimalTooltip {
                text: dndToggle.active ? "Do Not Disturb \u00b7 on" : "Do Not Disturb"
                direction: "bottom"
                visible: dndMouse.containsMouse
                backgroundColor: notificationsPage.host.backgroundColor
                borderColor: notificationsPage.host.borderColor
                textColor: notificationsPage.host.textColor
                textFamily: notificationsPage.host.textFamily
            }

            MouseArea {
                id: dndMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    dndToggle.forceActiveFocus(Qt.MouseFocusReason);
                    NotificationService.toggleDoNotDisturb();
                }
            }
        }

        ControlCenterSmallButton {
            host: notificationsPage.host
            label: "Clear all"
            iconName: "trash-2"
            ghost: true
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
            height: shareRing.height

            NotificationShareRing {
                id: shareRing

                anchors.left: parent.left
                // 76: the largest ring that leaves the readouts a column beside it in the 192px card.
                diameter: Tokens.tileSmall * 3 - Tokens.space2
                segments: notificationsPage.shareSegments
                highlightIndex: notificationsPage.selectedGroupIndex
                trackColor: notificationsPage.host.offFillColor
                textColor: notificationsPage.host.textColor
                captionColor: notificationsPage.host.faintTextColor
                textFamily: notificationsPage.host.textFamily
                centerText: notificationsPage.countText(notificationsPage.selectedGroup
                    ? notificationsPage.selectedGroup.notifications.length : notificationsPage.notifications.length)
                captionText: notificationsPage.selectedGroup ? notificationsPage.selectedGroup.appName : "Total"
            }

            Column {
                anchors.left: shareRing.right
                anchors.leftMargin: Tokens.space3
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space2

                Repeater {
                    model: [
                        { "caption": "Apps", "value": notificationsPage.countText(notificationsPage.appGroups.length) },
                        { "caption": "Latest", "value": notificationsPage.latestArrival > 0
                            ? NotificationService.formatAge(notificationsPage.latestArrival, notificationsPage.now) : "\u2014" }
                    ]

                    Column {
                        required property var modelData
                        width: parent.width

                        Text {
                            width: parent.width
                            text: modelData.caption
                            color: notificationsPage.host.faintTextColor
                            font.family: notificationsPage.host.textFamily
                            font.pixelSize: Tokens.textCaption
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: modelData.value
                            color: notificationsPage.host.textColor
                            font.family: notificationsPage.host.textFamily
                            font.pixelSize: Tokens.textBodyLarge
                            font.weight: Tokens.weightTitle
                            font.features: { "tnum": 1 }
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }

        Item {
            id: appViewport

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: summary.bottom
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
            clip: true
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: appFadeMask
            }

            Flickable {
                id: appFlickable

                anchors.fill: parent
                contentHeight: appList.height
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                Column {
                    id: appList

                    width: parent.width
                    spacing: Tokens.space0

                    AppFilter {
                        width: appList.width
                        label: "All apps"
                        count: notificationsPage.notifications.length
                    }

                    Repeater {
                        model: notificationsPage.appGroups

                        AppFilter {
                            required property var modelData
                            required property int index
                            width: appList.width
                            segmentColor: notificationsPage.segmentColor(index)
                            appKey: modelData.key
                            label: modelData.appName
                            count: modelData.notifications.length
                            appIcon: modelData.notifications[0].appIcon
                        }
                    }
                }
            }
        }

        // Alpha mask, not a panel-coloured overlay, which would leave a band over
        // the translucent card: opaque in the middle, fading out over space4 at
        // an edge only while content lies beyond it.
        Rectangle {
            id: appFadeMask

            readonly property real fadeFraction: height > 0 ? Math.min(0.5, Tokens.space4 / height) : 0
            readonly property bool fadeTop: appFlickable.contentY > Tokens.borderThin
            readonly property bool fadeBottom: appFlickable.contentY < appFlickable.contentHeight - appFlickable.height - Tokens.borderThin

            anchors.fill: appViewport
            visible: false
            layer.enabled: true
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha("white", appFadeMask.fadeTop ? 0 : 1) }
                GradientStop { position: appFadeMask.fadeTop ? appFadeMask.fadeFraction : 0; color: "white" }
                GradientStop { position: appFadeMask.fadeBottom ? 1 - appFadeMask.fadeFraction : 1; color: "white" }
                GradientStop { position: 1; color: Qt.alpha("white", appFadeMask.fadeBottom ? 0 : 1) }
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
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: listFadeMask
            }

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
                            now: notificationsPage.now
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
        }

        // Alpha mask, not a panel-coloured overlay, which would leave a band over
        // the translucent card: opaque in the middle, fading out over space4 at
        // an edge only while content lies beyond it.
        Rectangle {
            id: listFadeMask

            readonly property real fadeFraction: height > 0 ? Math.min(0.5, Tokens.space4 / height) : 0
            readonly property bool fadeTop: notificationFlickable.contentY > Tokens.borderThin
            readonly property bool fadeBottom: notificationFlickable.contentY < notificationFlickable.contentHeight - notificationFlickable.height - Tokens.borderThin

            anchors.fill: listViewport
            visible: false
            layer.enabled: true
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha("white", listFadeMask.fadeTop ? 0 : 1) }
                GradientStop { position: listFadeMask.fadeTop ? listFadeMask.fadeFraction : 0; color: "white" }
                GradientStop { position: listFadeMask.fadeBottom ? 1 - listFadeMask.fadeFraction : 1; color: "white" }
                GradientStop { position: 1; color: Qt.alpha("white", listFadeMask.fadeBottom ? 0 : 1) }
            }
        }
    }
}

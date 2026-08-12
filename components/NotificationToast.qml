import QtQuick
import Quickshell
import Quickshell.Hyprland

PopupWindow {
    id: toast

    property var anchorWindow
    property var notifications: []
    property var currentNotification: null
    property var pendingNotifications: []
    property color backgroundColor: "#92333F36"
    property color backgroundColorAlt: "#3A596756"
    property color borderColor: "#42FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color accentColor: "#8FEA63"
    property color activeFillColor: "#52D8E7B0"
    property color cardColor: "#2F596351"
    property color mutedCardColor: "#283F4A3F"
    property color warningColor: "#F26D6D"
    property color infoIconColor: "#67B7FF"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property int textSize: 15
    property int barRadius: 22
    property int bottomMargin: 108

    property bool shown: false
    property bool fading: false
    property bool expanded: false
    property bool swapping: false
    property real cardOpacity: 0
    property real contentOpacity: 0
    property real introOffset: 24
    property real animatedWidth: 48
    property real progress: 1
    property int unseenCount: 0

    readonly property int compactWidth: 420
    readonly property int expandedWidth: 472
    readonly property bool currentIsCritical: currentNotification && Number(currentNotification.urgency) === 2
    readonly property string compactBodyText: currentNotification ? cleanText(currentNotification.body) : ""
    readonly property int compactHeight: compactBodyText.length > 0 ? (currentIsCritical ? 64 : 60) : 48
    readonly property int expandedHeight: 196
    readonly property bool toastVisible: shown || fading
    readonly property int visualCardHeight: expanded ? expandedHeight : compactHeight
    readonly property int displayDuration: notificationDisplayDuration(currentNotification)
    readonly property bool hovered: cardMouse.containsMouse
    readonly property var notificationValues: notifications || []
    readonly property int currentModelIndex: indexOfNotification(currentNotification)
    readonly property bool canGoOlder: currentModelIndex > 0
    readonly property bool canGoNewer: currentModelIndex >= 0 && currentModelIndex < notificationValues.length - 1
    readonly property string positionText: currentModelIndex >= 0 ? (currentModelIndex + 1) + " / " + notificationValues.length : "1 / 1"

    function cleanText(text) {
        if (!text)
            return "";

        return text.replace(/<[^>]*>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").trim();
    }

    function notificationDisplayDuration(notification) {
        if (!notification)
            return 5000;

        if (notification.urgency === 2)
            return 10000;

        const length = cleanText(notification.body).length;
        return length > 180 ? 7000 : length > 70 ? 6000 : 5000;
    }

    function indexOfNotification(notification) {
        if (!notification)
            return -1;

        for (let i = 0; i < notificationValues.length; i++) {
            if (notificationValues[i] === notification || notificationValues[i].id === notification.id)
                return i;
        }
        return -1;
    }

    function iconSource(notification) {
        if (!notification)
            return "";

        if (notification.appIcon && notification.appIcon.length > 0) {
            const appIcon = Quickshell.iconPath(notification.appIcon, true);
            if (appIcon && appIcon.length > 0)
                return appIcon;
        }

        if (notification.desktopEntry && notification.desktopEntry.length > 0) {
            const desktopIcon = Quickshell.iconPath(notification.desktopEntry.replace(/\.desktop$/, ""), true);
            if (desktopIcon && desktopIcon.length > 0)
                return desktopIcon;
        }

        return "";
    }

    function visibleActions(notification) {
        const actions = notification && notification.actions ? notification.actions : [];
        const result = [];
        for (let i = 0; i < actions.length; i++) {
            if (actions[i] && actions[i].text && actions[i].text.trim().length > 0)
                result.push(actions[i]);
        }
        return result;
    }

    function enqueue(notification) {
        if (!notification)
            return;

        if (!shown && !fading) {
            beginIntro(notification);
            return;
        }

        const nextPending = pendingNotifications.slice();
        nextPending.push(notification);
        pendingNotifications = nextPending;

        if (expanded) {
            unseenCount += 1;
            return;
        }

        if (fading) {
            fadeOutAnimation.stop();
            const queued = pendingNotifications.slice();
            currentNotification = queued.pop();
            pendingNotifications = queued;
            fading = false;
            shown = true;
            contentOpacity = 0;
            progress = 0;
            refillAnimation.restart();
            fadeRecoveryAnimation.restart();
        }
    }

    function beginIntro(notification) {
        introAnimation.stop();
        swapOutAnimation.stop();
        swapInAnimation.stop();
        refillAnimation.stop();
        widthTransition.stop();
        fadeRecoveryAnimation.stop();
        progressCountdown.stop();
        fadeOutAnimation.stop();
        shown = false;
        fading = false;
        expanded = false;
        swapping = false;
        currentNotification = notification;
        pendingNotifications = [];
        unseenCount = 0;
        animatedWidth = 48;
        introOffset = 24;
        cardOpacity = 0;
        contentOpacity = 0;
        progress = 1;
        shown = true;
        introAnimation.start();
    }

    function startCountdown() {
        progressCountdown.stop();
        progress = 1;
        progressCountdown.duration = displayDuration;
        progressCountdown.start();
        if (hovered || expanded)
            progressCountdown.pause();
    }

    function showNextPending() {
        if (pendingNotifications.length === 0) {
            fadeAway();
            return;
        }

        progressCountdown.stop();
        swapping = true;
        swapOutAnimation.start();
    }

    function completeSwap() {
        const nextPending = pendingNotifications.slice();
        currentNotification = nextPending.shift();
        pendingNotifications = nextPending;
        progress = 0;
        refillAnimation.start();
        swapInAnimation.start();
    }

    function fadeAway() {
        if (expanded)
            return;

        progressCountdown.stop();
        fading = true;
        fadeOutAnimation.start();
    }

    function setExpanded(value) {
        if (!shown || expanded === value)
            return;

        expanded = value;
        widthTransition.stop();
        widthTransition.to = expanded ? expandedWidth : compactWidth;
        widthTransition.start();
        if (expanded) {
            if (progressCountdown.running)
                progressCountdown.pause();
            unseenCount = pendingNotifications.length;
            return;
        }

        progressCountdown.stop();
        unseenCount = 0;
        if (pendingNotifications.length > 0) {
            const newest = pendingNotifications[pendingNotifications.length - 1];
            pendingNotifications = [];
            contentOpacity = 0;
            currentNotification = newest;
            swapInAnimation.start();
        }
        progress = 0;
        refillAnimation.start();
        startCountdownDelay.restart();
    }

    function showModelIndex(index) {
        if (index < 0 || index >= notificationValues.length || notificationValues[index] === currentNotification)
            return;

        contentOpacity = 0;
        currentNotification = notificationValues[index];
        swapInAnimation.restart();
        if (index === notificationValues.length - 1)
            unseenCount = 0;
    }

    function goOlder() {
        if (canGoOlder)
            showModelIndex(currentModelIndex - 1);
    }

    function goNewer() {
        if (canGoNewer)
            showModelIndex(currentModelIndex + 1);
    }

    function dismissCurrent() {
        if (!currentNotification)
            return;

        const values = notificationValues;
        const index = currentModelIndex;
        let replacement = null;
        if (index > 0)
            replacement = values[index - 1];
        else if (index >= 0 && index + 1 < values.length)
            replacement = values[index + 1];

        const dismissed = currentNotification;
        if (replacement) {
            contentOpacity = 0;
            currentNotification = replacement;
            swapInAnimation.restart();
        } else if (pendingNotifications.length > 0 && !expanded) {
            showNextPending();
        } else {
            expanded = false;
            widthTransition.stop();
            widthTransition.to = compactWidth;
            widthTransition.start();
            fadeAway();
        }
        dismissed.dismiss();
    }

    anchor.window: anchorWindow
    anchor.rect.x: anchorWindow && anchorWindow.screen ? Math.round((anchorWindow.screen.width - expandedWidth) / 2) : 0
    anchor.rect.y: anchorWindow && anchorWindow.screen ? Math.round(anchorWindow.screen.height - expandedHeight - bottomMargin) : 0
    implicitWidth: expandedWidth
    implicitHeight: expandedHeight + 24
    grabFocus: false
    color: "transparent"
    visible: shown || fading
    mask: Region {
        x: Math.round(card.x)
        y: Math.round(card.y)
        width: Math.round(card.width)
        height: Math.round(card.height)
        radius: card.radius
    }
    onHoveredChanged: {
        if (!progressCountdown.running)
            return;

        if (hovered || expanded)
            progressCountdown.pause();
        else
            progressCountdown.resume();
    }
    HyprlandWindow.visibleMask: Region {
        x: Math.round(card.x)
        y: Math.round(card.y)
        width: Math.round(card.width)
        height: Math.round(card.height)
        radius: card.radius
    }
    Rectangle {
        id: card

        width: toast.animatedWidth
        height: toast.expanded ? toast.expandedHeight : toast.compactHeight
        x: Math.round((parent.width - width) / 2)
        y: Math.round(toast.expandedHeight - height + toast.introOffset)
        radius: Tokens.radiusCard
        color: toast.backgroundColor
        border.color: toast.currentIsCritical ? toast.warningColor : toast.borderColor
        border.width: toast.currentIsCritical ? Tokens.borderThin : Tokens.borderThick
        opacity: toast.cardOpacity
        clip: true

        MouseArea {
            id: cardMouse

            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }

        Item {
            id: compactContent

            anchors.fill: parent
            visible: !toast.expanded

            Rectangle {
                id: compactIconCard

                width: Tokens.tileSmall
                height: Tokens.tileSmall
                anchors.left: parent.left
                anchors.leftMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                radius: Tokens.radiusTile
                color: toast.currentIsCritical ? Qt.rgba(toast.warningColor.r, toast.warningColor.g, toast.warningColor.b, 0.14) : "transparent"
                border.color: toast.currentIsCritical ? Qt.rgba(toast.warningColor.r, toast.warningColor.g, toast.warningColor.b, 0.5) : "transparent"
                border.width: toast.currentIsCritical ? Tokens.borderThin : 0

                Image {
                    id: compactAppIcon

                    anchors.centerIn: parent
                    width: Tokens.iconLarge
                    height: Tokens.iconLarge
                    source: toast.iconSource(toast.currentNotification)
                    sourceSize.width: Tokens.iconLarge * 2
                    sourceSize.height: Tokens.iconLarge * 2
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    visible: !toast.currentIsCritical && source.toString().length > 0
                }

                SvgIcon {
                    anchors.centerIn: parent
                    visible: toast.currentIsCritical || !compactAppIcon.visible
                    iconName: toast.currentIsCritical ? "circle-alert" : "info"
                    iconSize: Tokens.iconMedium
                    iconColor: toast.currentIsCritical ? toast.warningColor : toast.infoIconColor
                }
            }

            Rectangle {
                width: 3
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                color: toast.warningColor
                visible: toast.currentIsCritical
            }

            Rectangle {
                id: compactDivider

                width: Tokens.borderThin
                height: 22
                anchors.left: compactIconCard.right
                anchors.leftMargin: Tokens.space1
                anchors.verticalCenter: parent.verticalCenter
                color: toast.softBorderColor
            }

            Column {
                anchors.left: compactDivider.right
                anchors.leftMargin: Tokens.space2
                anchors.right: expandButton.left
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space0
                opacity: toast.contentOpacity

                Text {
                    width: parent.width
                    text: toast.currentNotification ? toast.currentNotification.summary : "Notification"
                    color: toast.textColor
                    font.family: toast.titleFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightEmphasis
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: toast.compactBodyText
                    color: toast.mutedTextColor
                    font.family: toast.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    maximumLineCount: 2
                    wrapMode: Text.WordWrap
                    elide: Text.ElideRight
                }
            }

            IconButton {
                id: expandButton

                anchors.right: parent.right
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: Tokens.controlSmall
                cornerRadius: Tokens.radiusChip
                iconName: "expand"
                iconSize: Tokens.iconSmall
                backgroundColor: "transparent"
                hoverColor: toast.backgroundColorAlt
                pressedColor: toast.backgroundColorAlt
                borderColor: toast.softBorderColor
                hoverBorderWidth: Tokens.borderThin
                tooltipText: "Expand"
                tooltipDirection: "top"
                tooltipBackgroundColor: toast.backgroundColor
                tooltipBorderColor: toast.borderColor
                tooltipTextColor: toast.textColor
                tooltipTextFamily: toast.textFamily
                opacity: toast.contentOpacity
                onClicked: toast.setExpanded(true)
            }

            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: Tokens.space2
                anchors.bottom: parent.bottom
                width: Math.max(0, (parent.width - Tokens.space2 * 2) * toast.progress)
                height: Tokens.borderThin
                color: toast.currentIsCritical ? toast.warningColor : toast.accentColor
                opacity: toast.expanded ? 0 : 0.62
            }
        }

        Item {
            id: expandedContent

            anchors.fill: parent
            anchors.margins: Tokens.padPanel
            visible: toast.expanded
            opacity: toast.contentOpacity

            Item {
                id: expandedHeader

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Tokens.controlMedium

                Rectangle {
                    id: expandedHeaderIcon

                    width: Tokens.tileSmall
                    height: Tokens.tileSmall
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    radius: Tokens.radiusTile
                    color: toast.currentIsCritical ? Qt.rgba(toast.warningColor.r, toast.warningColor.g, toast.warningColor.b, 0.14) : "transparent"
                    border.color: toast.currentIsCritical ? Qt.rgba(toast.warningColor.r, toast.warningColor.g, toast.warningColor.b, 0.5) : "transparent"
                    border.width: toast.currentIsCritical ? Tokens.borderThin : 0

                    Image {
                        id: expandedAppIcon

                        anchors.centerIn: parent
                        width: Tokens.iconLarge
                        height: Tokens.iconLarge
                        source: toast.iconSource(toast.currentNotification)
                        sourceSize.width: Tokens.iconLarge * 2
                        sourceSize.height: Tokens.iconLarge * 2
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        visible: !toast.currentIsCritical && source.toString().length > 0
                    }

                    SvgIcon {
                        anchors.centerIn: parent
                        visible: toast.currentIsCritical || !expandedAppIcon.visible
                        iconName: toast.currentIsCritical ? "circle-alert" : "info"
                        iconSize: Tokens.iconMedium
                        iconColor: toast.currentIsCritical ? toast.warningColor : toast.infoIconColor
                    }
                }

                Text {
                    anchors.left: expandedHeaderIcon.right
                    anchors.leftMargin: Tokens.space2
                    anchors.right: headerDismissButton.left
                    anchors.rightMargin: Tokens.space2
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    text: (toast.currentIsCritical ? "Critical · " : "") + (toast.currentNotification && toast.currentNotification.appName ? toast.currentNotification.appName : "Application")
                    color: toast.currentIsCritical ? toast.warningColor : toast.mutedTextColor
                    font.family: toast.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightEmphasis
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }

                IconButton {
                    id: headerDismissButton

                    anchors.right: collapseButton.left
                    anchors.rightMargin: Tokens.space1
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Tokens.controlSmall
                    iconName: "trash-2"
                    iconSize: Tokens.iconSmall
                    backgroundColor: "transparent"
                    hoverColor: toast.backgroundColorAlt
                    pressedColor: toast.backgroundColorAlt
                    borderColor: toast.softBorderColor
                    hoverBorderWidth: Tokens.borderThin
                    cornerRadius: Tokens.radiusChip
                    tooltipText: "Dismiss"
                    tooltipDirection: "bottom"
                    tooltipBackgroundColor: toast.backgroundColor
                    tooltipBorderColor: toast.borderColor
                    tooltipTextColor: toast.textColor
                    tooltipTextFamily: toast.textFamily
                    onClicked: toast.dismissCurrent()
                }

                IconButton {
                    id: collapseButton

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Tokens.controlSmall
                    iconName: "minimize-2"
                    iconSize: Tokens.iconSmall
                    backgroundColor: "transparent"
                    hoverColor: toast.backgroundColorAlt
                    pressedColor: toast.backgroundColorAlt
                    borderColor: toast.softBorderColor
                    hoverBorderWidth: Tokens.borderThin
                    cornerRadius: Tokens.radiusChip
                    tooltipText: "Collapse"
                    tooltipDirection: "bottom"
                    tooltipBackgroundColor: toast.backgroundColor
                    tooltipBorderColor: toast.borderColor
                    tooltipTextColor: toast.textColor
                    tooltipTextFamily: toast.textFamily
                    onClicked: toast.setExpanded(false)
                }

            }

            Text {
                id: expandedTitle

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: expandedHeader.bottom
                anchors.topMargin: Tokens.space2
                text: toast.currentNotification ? toast.currentNotification.summary : "Notification"
                color: toast.textColor
                font.family: toast.titleFamily
                font.pixelSize: Tokens.textBodyLarge
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }

            Flickable {
                id: bodyFlickable

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: expandedTitle.bottom
                anchors.topMargin: Tokens.space1
                anchors.bottom: expandedFooter.top
                anchors.bottomMargin: Tokens.space2
                clip: true
                contentHeight: fullBody.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                Text {
                    id: fullBody

                    width: bodyFlickable.width
                    text: toast.currentNotification ? toast.cleanText(toast.currentNotification.body) : ""
                    textFormat: Text.PlainText
                    color: toast.mutedTextColor
                    font.family: toast.textFamily
                    font.pixelSize: Tokens.textSmall
                    font.weight: Tokens.weightBody
                    lineHeight: 1.18
                    wrapMode: Text.WordWrap
                }
            }

            Item {
                id: expandedFooter

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Tokens.controlMedium

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: Tokens.borderThin
                    color: toast.softBorderColor
                }

                Flow {
                    id: actionFlow

                    anchors.left: parent.left
                    anchors.right: unseenBadge.visible ? unseenBadge.left : navigationRow.left
                    anchors.rightMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    height: visible ? Tokens.controlSmall : 0
                    visible: toast.visibleActions(toast.currentNotification).length > 0
                    spacing: Tokens.space1

                    Repeater {
                        model: toast.visibleActions(toast.currentNotification)

                        Rectangle {
                            width: Math.min(actionText.implicitWidth + Tokens.space4, 112)
                            height: Tokens.controlSmall
                            radius: Tokens.radiusChip
                            color: actionMouse.pressed ? toast.backgroundColorAlt : actionMouse.containsMouse ? toast.cardColor : toast.mutedCardColor
                            border.color: actionMouse.containsMouse ? toast.borderColor : toast.softBorderColor
                            border.width: Tokens.borderThin

                            Text {
                                id: actionText

                                anchors.fill: parent
                                anchors.leftMargin: Tokens.space2
                                anchors.rightMargin: Tokens.space2
                                text: modelData.text
                                color: toast.textColor
                                font.family: toast.textFamily
                                font.pixelSize: Tokens.textCaption
                                font.weight: Tokens.weightEmphasis
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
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

                Row {
                    id: navigationRow

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space1

                    IconButton {
                        buttonSize: Tokens.controlSmall
                        iconName: "arrow-left"
                        iconSize: Tokens.iconSmall
                        enabled: toast.canGoOlder
                        opacity: enabled ? 1 : 0.28
                        backgroundColor: "transparent"
                        hoverColor: toast.backgroundColorAlt
                        pressedColor: toast.backgroundColorAlt
                        borderColor: toast.softBorderColor
                        hoverBorderWidth: Tokens.borderThin
                        cornerRadius: Tokens.radiusChip
                        tooltipText: "Older"
                        tooltipDirection: "top"
                        tooltipBackgroundColor: toast.backgroundColor
                        tooltipBorderColor: toast.borderColor
                        tooltipTextColor: toast.textColor
                        tooltipTextFamily: toast.textFamily
                        onClicked: toast.goOlder()
                    }

                    Text {
                        width: 42
                        height: Tokens.controlSmall
                        text: toast.positionText
                        color: toast.textColor
                        font.family: toast.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightEmphasis
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    IconButton {
                        buttonSize: Tokens.controlSmall
                        iconName: "arrow-left"
                        iconSize: Tokens.iconSmall
                        rotation: 180
                        enabled: toast.canGoNewer
                        opacity: enabled ? 1 : 0.28
                        backgroundColor: "transparent"
                        hoverColor: toast.backgroundColorAlt
                        pressedColor: toast.backgroundColorAlt
                        borderColor: toast.softBorderColor
                        hoverBorderWidth: Tokens.borderThin
                        cornerRadius: Tokens.radiusChip
                        tooltipText: "Newer"
                        tooltipDirection: "top"
                        tooltipBackgroundColor: toast.backgroundColor
                        tooltipBorderColor: toast.borderColor
                        tooltipTextColor: toast.textColor
                        tooltipTextFamily: toast.textFamily
                        onClicked: toast.goNewer()
                    }
                }

                Rectangle {
                    id: unseenBadge

                    visible: toast.unseenCount > 0
                    anchors.right: navigationRow.left
                    anchors.rightMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(24, unseenText.implicitWidth + Tokens.space3)
                    height: Tokens.controlSmall
                    radius: Tokens.radiusChip
                    color: toast.accentColor

                    Text {
                        id: unseenText

                        anchors.fill: parent
                        text: "+" + toast.unseenCount
                        color: toast.textColor
                        font.family: toast.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightDisplay
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }

        Behavior on height {
            enabled: toast.shown && !toast.fading

            NumberAnimation {
                duration: Tokens.durSlow
                easing.type: Tokens.easeStandard
            }
        }

        Behavior on radius {
            enabled: toast.shown && !toast.fading

            NumberAnimation {
                duration: Tokens.durSlow
                easing.type: Tokens.easeStandard
            }
        }
    }

    SequentialAnimation {
        id: introAnimation

        ParallelAnimation {
            NumberAnimation { target: toast; property: "cardOpacity"; to: 1; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
            NumberAnimation { target: toast; property: "introOffset"; to: 0; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
        }
        PauseAnimation { duration: Tokens.durFast }
        ParallelAnimation {
            NumberAnimation { target: toast; property: "animatedWidth"; to: toast.compactWidth; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
            SequentialAnimation {
                PauseAnimation { duration: Tokens.durMedium }
                NumberAnimation { target: toast; property: "contentOpacity"; to: 1; duration: Tokens.durMedium; easing.type: Tokens.easeStandard }
            }
        }
        ScriptAction { script: toast.startCountdown() }
    }

    NumberAnimation {
        id: progressCountdown

        target: toast
        property: "progress"
        from: 1
        to: 0
        duration: 5000
        easing.type: Easing.Linear
        onFinished: toast.showNextPending()
    }

    NumberAnimation {
        id: refillAnimation

        target: toast
        property: "progress"
        to: 1
        duration: Tokens.durFast
        easing.type: Tokens.easeStandard
    }

    NumberAnimation {
        id: widthTransition

        target: toast
        property: "animatedWidth"
        duration: Tokens.durSlow
        easing.type: Tokens.easeStandard
    }

    ParallelAnimation {
        id: fadeRecoveryAnimation

        NumberAnimation { target: toast; property: "cardOpacity"; to: 1; duration: Tokens.durMedium; easing.type: Tokens.easeStandard }
        NumberAnimation { target: toast; property: "contentOpacity"; to: 1; duration: Tokens.durMedium; easing.type: Tokens.easeStandard }
        onFinished: toast.startCountdown()
    }

    SequentialAnimation {
        id: swapOutAnimation

        NumberAnimation { target: toast; property: "contentOpacity"; to: 0; duration: Tokens.durMedium; easing.type: Tokens.easeExit }
        ScriptAction { script: toast.completeSwap() }
    }

    NumberAnimation {
        id: swapInAnimation

        target: toast
        property: "contentOpacity"
        to: 1
        duration: Tokens.durMedium
        easing.type: Tokens.easeStandard
        onFinished: {
            if (toast.swapping) {
                toast.swapping = false;
                toast.startCountdown();
            }
        }
    }

    SequentialAnimation {
        id: fadeOutAnimation

        NumberAnimation { target: toast; property: "cardOpacity"; to: 0; duration: Tokens.durSlow; easing.type: Tokens.easeExit }
        ScriptAction {
            script: {
                toast.shown = false;
                toast.fading = false;
                toast.expanded = false;
                toast.swapping = false;
                toast.currentNotification = null;
                toast.pendingNotifications = [];
                toast.unseenCount = 0;
                widthTransition.stop();
                fadeRecoveryAnimation.stop();
                toast.animatedWidth = 48;
                toast.introOffset = 24;
                toast.cardOpacity = 0;
                toast.contentOpacity = 0;
                toast.progress = 1;
            }
        }
    }

    Timer {
        id: startCountdownDelay

        interval: 100
        repeat: false
        onTriggered: toast.startCountdown()
    }

}

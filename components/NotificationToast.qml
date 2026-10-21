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
    property bool expanded: true
    property bool swapping: false
    property real cardOpacity: 1
    property real contentOpacity: 0
    property string introPhase: "hidden"
    property real introOffset: introTravel
    property real unfoldProgress: 0
    readonly property bool introducing: introPhase === "rising" || introPhase === "unfolding"
    readonly property int capsuleSize: Tokens.notificationCompactHeight
    readonly property int introTravel: Tokens.space5
    readonly property var category: NotificationService.category(currentNotification)
    readonly property color categoryColor: currentIsCritical ? warningColor
        : category.key === "transfer" || category.key === "media" ? accentColor : infoIconColor
    property real animatedWidth: expanded ? expandedWidth : compactWidth
    property real progress: 1
    readonly property int unseenCount: expanded ? pendingNotifications.length : 0
    property bool suppressed: false
    // Kept off screen for a moment without losing anything (the wallpaper shutter: a popup draws
    // above every layer, so it can't be put under the shutter's Overlay window). Arrivals queue up
    // and the first of them rises once the hold ends.
    property bool heldBack: false

    readonly property string summaryText: NotificationService.summaryText(currentNotification) || "Notification"
    readonly property string appIcon: currentNotification ? currentNotification.appIcon || hintIconName : hintIconName
    // notification.image is always routed through Quickshell's "image://icon/"
    // provider (verified live: even an explicit image-path hint to a missing
    // file comes back as "image://icon/<path>"), and that provider resolves an
    // unresolvable icon to its theme's placeholder glyph instead of erroring -
    // so Image.status reports Ready with a literal "broken image" checkerboard
    // for any notification whose picture (or bare app icon, which the provider
    // mirrors into .image when nothing else is attached) doesn't resolve.
    // image-path/image_data hints carry a plain filesystem path, so read those
    // directly and load them as a real file:// URL - that goes through Qt's
    // normal local-file Image loading, which does report Error correctly (the
    // icon provider is only unavoidable for the rarer raw-pixel-data hints).
    // The spec lets image-path be either a file URI/path or a bare icon-theme
    // name, and libnotify 0.8 routes notify-send's -i through it (verified on
    // the bus: app_icon comes through empty and "battery-low-symbolic" arrives
    // as image-path), so every icon-only notification the shell sends itself -
    // battery warnings, bluetooth connect/disconnect - lands here. Loading a
    // theme name as a file gives a permanently-loading PhotoPreview card, so
    // the two cases are split: a path becomes the photo, a name becomes the
    // app icon (NotificationAppIcon already resolves names against the theme).
    readonly property var notificationHints: currentNotification && currentNotification.hints ? currentNotification.hints : ({})
    readonly property string explicitImageHint: {
        const raw = notificationHints["image-path"] || notificationHints["image_path"];
        return typeof raw === "string" ? raw.trim() : "";
    }
    readonly property bool hintIsFile: explicitImageHint.startsWith("/") || /^[a-z][a-z0-9+.-]*:/i.test(explicitImageHint)
    readonly property string explicitImagePath: hintIsFile ? explicitImageHint : ""
    readonly property string hintIconName: hintIsFile ? "" : explicitImageHint
    readonly property bool hasPixelImageData: !!(notificationHints["image-data"] || notificationHints["image_data"] || notificationHints["icon_data"])
    readonly property string photoSource: !currentNotification || NotificationService.contentHidden ? ""
        : explicitImagePath ? resolveImagePath(explicitImagePath)
        : hasPixelImageData ? (currentNotification.image || "") : ""
    readonly property bool hasPhoto: photoSource.length > 0
    readonly property int maximumWidth: Math.max(Tokens.notificationCompactWidth, Math.min(Tokens.notificationMaximumWidth,
        anchorWindow && anchorWindow.screen ? anchorWindow.screen.width - Tokens.space5 * 2 : Tokens.notificationMaximumWidth))
    readonly property int contentLeft: Tokens.space3 + Tokens.space5 + Tokens.space1 + Tokens.borderThin + Tokens.space2
    // compactPhoto's width is itself image-aspect-dependent (see PhotoPreview),
    // so this tracks the id directly instead of a fixed token - a landscape
    // image widens the reserved gutter, a portrait one narrows it back down.
    readonly property int photoSpace: hasPhoto ? compactPhoto.width + Tokens.space2 : 0
    readonly property int controlsSpace: Tokens.space2 + Tokens.space5 * 2 + Tokens.space0 + Tokens.space3
    readonly property int compactWidth: Math.min(maximumWidth, Math.max(Tokens.notificationCompactWidth,
        contentLeft + photoSpace + Math.ceil(Math.max(summaryMetrics.advanceWidth, bodyMetrics.advanceWidth)) + controlsSpace))
    readonly property int expandedWidth: Math.min(maximumWidth, Math.max(Tokens.notificationExpandedWidth, compactWidth))
    readonly property bool currentIsCritical: currentNotification && Number(currentNotification.urgency) === 2
    readonly property string compactBodyText: NotificationService.bodyText(currentNotification)
    readonly property string compactBodyPreview: compactBodyText.replace(/\s+/g, " ")
    readonly property int compactHeight: Tokens.notificationCompactHeight
    readonly property int expandedHeight: Tokens.notificationExpandedHeight
    readonly property bool toastVisible: shown
    readonly property int overshootRoom: Math.ceil(maximumWidth * Tokens.modalOvershootRoom / 2)
    readonly property int visualCardHeight: expanded ? expandedHeight : compactHeight
    readonly property int displayDuration: notificationDisplayDuration(currentNotification)
    readonly property bool hovered: cardHover.hovered
    readonly property var notificationValues: notifications || []
    readonly property int currentModelIndex: indexOfNotification(currentNotification)
    readonly property bool canGoOlder: currentModelIndex > 0
    readonly property bool canGoNewer: currentModelIndex >= 0 && currentModelIndex < notificationValues.length - 1
    readonly property string positionText: currentModelIndex >= 0 ? (currentModelIndex + 1) + " / " + notificationValues.length : "1 / 1"

    TextMetrics {
        id: summaryMetrics
        text: toast.summaryText
        font.family: toast.textFamily
        font.pixelSize: Tokens.textSmall
        font.weight: Tokens.weightEmphasis
    }

    TextMetrics {
        id: bodyMetrics
        text: toast.compactBodyPreview
        font.family: toast.textFamily
        font.pixelSize: Tokens.textCaption
        font.weight: Tokens.weightBody
    }

    // Sized from the image's own aspect ratio rather than forced into a square,
    // so a landscape screenshot gets its full width instead of a letterboxed
    // sliver. Height is capped at maxHeight (the vertical room the toast has to
    // spare) and width backs off from maxWidth to keep that same ratio - never
    // the other way around, so the card never grows taller than the popup has
    // room for while still using as much width as the image warrants.
    component PhotoPreview: Rectangle {
        id: preview

        property string imageSource: ""
        property int maxWidth: Tokens.notificationPreviewSize
        property int maxHeight: Tokens.notificationPreviewSize
        readonly property bool imageReady: picture.status === Image.Ready
        readonly property real aspectRatio: imageReady && picture.implicitWidth > 0 && picture.implicitHeight > 0
            ? picture.implicitWidth / picture.implicitHeight : 1
        readonly property real fittedHeight: Math.min(maxHeight, maxWidth / aspectRatio)
        readonly property real fittedWidth: Math.min(maxWidth, fittedHeight * aspectRatio)

        width: imageReady ? Math.max(1, Math.round(fittedWidth)) : maxHeight
        height: imageReady ? Math.max(1, Math.round(fittedHeight)) : maxHeight
        // Only the loading/fallback state needs a visible card behind the icon -
        // once the real image is showing, the box is sized to its exact fitted
        // aspect ratio, so a translucent backdrop would only ever peek out as a
        // stray tint at the rounded corners.
        color: imageReady ? "transparent" : toast.mutedCardColor
        radius: Tokens.radiusChip
        clip: true

        Image {
            id: picture

            anchors.fill: parent
            source: preview.imageSource
            sourceSize.width: preview.maxWidth * 2
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            visible: preview.imageReady
        }

        SvgIcon {
            anchors.centerIn: parent
            iconName: "image"
            iconSize: Tokens.iconSmall
            iconColor: toast.mutedTextColor
            visible: !preview.imageReady
        }
    }

    function cleanText(text) {
        return NotificationService.cleanText(text);
    }

    // notification.image is a bare filesystem path for on-disk images (unlike
    // appIcon, which already goes through resolveIcon in NotificationAppIcon).
    // Assigning that straight to Image.source lets Qt misresolve it against the
    // QML file's base URL instead of erroring cleanly, which paints the
    // scenegraph's missing-texture checkerboard instead of falling back.
    function resolveImagePath(value) {
        const path = value.trim();
        if (!path)
            return "";
        if (/^[a-z][a-z0-9+.-]*:/i.test(path))
            return path;
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function notificationDisplayDuration(notification) {
        if (!notification)
            return 5000;

        if (Number(notification.urgency) === 2)
            return 10000;

        const length = cleanText(notification.body).length;
        return length > 180 ? 7000 : length > 70 ? 6000 : 5000;
    }

    function indexOfNotification(notification) {
        if (!notification)
            return -1;

        for (let i = 0; i < notificationValues.length; i++) {
            if (notificationValues[i] && (notificationValues[i] === notification || notificationValues[i].id === notification.id))
                return i;
        }
        return -1;
    }

    function visibleActions(notification) {
        return NotificationService.visibleActions(notification);
    }

    function stopAnimations() {
        introAnimation.stop();
        swapOutAnimation.stop();
        swapInAnimation.stop();
        expandTransition.stop();
        progressCountdown.stop();
        swapping = false;
    }

    // Unmap immediately; the compositor fades the last buffer and its blur.
    // Hiding a popup keeps its notification available in the notification center.
    function hideAll() {
        shown = false;
        stopAnimations();
        pendingNotifications = [];
        currentNotification = null;
        expanded = false;
        introPhase = "hidden";
        progress = 1;
    }

    function enqueue(notification) {
        if (!notification || !notification.tracked || suppressed)
            return;

        if (!shown && !heldBack) {
            beginIntro(notification);
            return;
        }
        if (!shown && currentNotification && currentNotification.id === notification.id)
            return;
        if (currentNotification && currentNotification.id === notification.id)
            return;

        for (let i = 0; i < pendingNotifications.length; i++) {
            if (pendingNotifications[i] && pendingNotifications[i].id === notification.id)
                return;
        }
        pendingNotifications = pendingNotifications.concat([notification]);
    }

    function beginIntro(notification) {
        hideAll();
        currentNotification = notification;
        introPhase = "rising";
        introOffset = introTravel;
        unfoldProgress = 0;
        cardOpacity = 1;
        contentOpacity = 0;
        shown = true;
        introAnimation.start();
    }

    function startCountdown() {
        progressCountdown.stop();
        if (!shown || !currentNotification || swapping || introducing)
            return;

        progress = 1;
        progressCountdown.duration = displayDuration;
        progressCountdown.start();
        updateCountdownPause();
    }

    function updateCountdownPause() {
        if (progressCountdown.running)
            progressCountdown.paused = hovered || expanded;
    }

    function refreshCurrent() {
        if (shown && !introAnimation.running && !swapping)
            startCountdown();
    }

    function prunePending() {
        pendingNotifications = pendingNotifications.filter(function(notification) {
            return notification && indexOfNotification(notification) >= 0;
        });
    }

    function showNextPending() {
        if (!shown || swapping || introducing)
            return;

        prunePending();
        if (pendingNotifications.length === 0) {
            hideAll();
            return;
        }
        progressCountdown.stop();
        swapping = true;
        swapOutAnimation.start();
    }

    function completeSwap() {
        if (!shown)
            return;

        prunePending();
        if (pendingNotifications.length === 0) {
            hideAll();
            return;
        }
        const next = pendingNotifications.slice();
        currentNotification = next.shift();
        pendingNotifications = next;
        progress = 1;
        swapInAnimation.start();
    }

    // expandedContent/compactContent's opacity both follow contentOpacity, but
    // neither is animated on its own when `expanded` flips - they just snap to
    // their new visible/hidden state at full opacity while the card is still
    // mid-resize, so the newly-shown side (icon included) gets revealed by the
    // card's `clip: true` boundary catching up to it rather than genuinely
    // fading in. That reveal-through-clip is what read as the icon "being
    // dragged in" separately from the rest of the card. Cross-fading
    // contentOpacity around the flip (mirroring the pending-notification swap
    // animation below) replaces that with an actual fade.
    property bool pendingExpanded: false

    function setExpanded(value) {
        if (!shown || swapping || introducing || expanded === value)
            return;

        progressCountdown.stop();
        pendingExpanded = value;
        swapping = true;
        expandTransition.start();
    }

    function applyPendingExpanded() {
        expanded = pendingExpanded;
    }

    function finishExpandTransition() {
        swapping = false;
        startCountdown();
    }

    function showModelIndex(index) {
        if (index < 0 || index >= notificationValues.length || notificationValues[index] === currentNotification)
            return;

        showReplacement(notificationValues[index]);
    }

    function showReplacement(notification) {
        pendingNotifications = pendingNotifications.filter(function(value) {
            return value && value.id !== notification.id;
        });
        if (introducing) {
            currentNotification = notification;
            return;
        }
        stopAnimations();
        currentNotification = notification;
        cardOpacity = 1;
        introOffset = 0;
        unfoldProgress = 1;
        introPhase = "ready";
        contentOpacity = 0;
        progress = 1;
        swapping = true;
        swapInAnimation.start();
    }

    // closed fires before removal from the server model and before destruction.
    // Drop every reference here so neither the next frame nor the queue sees a
    // destroyed QObject, including when closure interrupts an animation.
    function removeNotification(id) {
        pendingNotifications = pendingNotifications.filter(function(notification) {
            return notification && notification.id !== id;
        });
        if (!currentNotification || currentNotification.id !== id)
            return;

        let replacement = pendingNotifications.length > 0 ? pendingNotifications[0] : null;
        if (expanded) {
            const remaining = notificationValues.filter(function(notification) {
                return notification && notification.id !== id;
            });
            if (remaining.length > 0)
                replacement = remaining[Math.max(0, Math.min(currentModelIndex - 1, remaining.length - 1))];
        }
        if (replacement)
            showReplacement(replacement);
        else
            hideAll();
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
        if (currentNotification)
            currentNotification.dismiss();
    }

    onSuppressedChanged: {
        if (suppressed)
            hideAll();
    }
    onHeldBackChanged: {
        if (heldBack || shown || pendingNotifications.length === 0)
            return;
        const queue = pendingNotifications.slice();
        beginIntro(queue[0]);
        pendingNotifications = queue.slice(1);
    }
    onHoveredChanged: updateCountdownPause()
    onCurrentNotificationChanged: {
        bodyFlickable.contentY = 0;
        actionViewport.contentX = 0;
    }

    Connections {
        target: toast.currentNotification

        function onSummaryChanged() { Qt.callLater(toast.refreshCurrent); }
        function onBodyChanged() { Qt.callLater(toast.refreshCurrent); }
        function onUrgencyChanged() { Qt.callLater(toast.refreshCurrent); }
    }

    Behavior on animatedWidth {
        enabled: toast.shown && !toast.introducing
        NumberAnimation { duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
    }

    anchor.window: anchorWindow
    anchor.rect.x: anchorWindow && anchorWindow.screen ? Math.round((anchorWindow.screen.width - implicitWidth) / 2) : 0
    anchor.rect.y: anchorWindow && anchorWindow.screen ? Math.round(anchorWindow.screen.height - expandedHeight - overshootRoom - bottomMargin) : 0
    implicitWidth: maximumWidth + overshootRoom * 2
    implicitHeight: expandedHeight + introTravel + overshootRoom * 2
    grabFocus: false
    color: "transparent"
    visible: shown && !heldBack
    mask: Region {
        x: Math.round(card.x) - toast.overshootRoom
        y: Math.round(card.y) - toast.overshootRoom
        width: Math.round(card.width) + toast.overshootRoom * 2
        height: Math.round(card.height) + toast.overshootRoom * 2
        radius: card.radius
    }
    HyprlandWindow.visibleMask: Region {
        x: Math.round(card.x) - toast.overshootRoom
        y: Math.round(card.y) - toast.overshootRoom
        width: Math.round(card.width) + toast.overshootRoom * 2
        height: Math.round(card.height) + toast.overshootRoom * 2
        radius: card.radius
    }
    Rectangle {
        id: card

        width: toast.capsuleSize + (toast.animatedWidth - toast.capsuleSize) * toast.unfoldProgress
        height: toast.expanded ? toast.expandedHeight : toast.compactHeight
        x: (parent.width - width) / 2
        y: toast.expandedHeight - height + toast.overshootRoom + toast.introOffset
        radius: Tokens.radiusRow
        color: toast.backgroundColor
        border.color: toast.currentIsCritical ? toast.warningColor : toast.softBorderColor
        border.width: Tokens.borderThin
        opacity: toast.cardOpacity
        clip: true

        HoverHandler {
            id: cardHover
            enabled: toast.shown
        }

        Item {
            id: categoryBadge

            width: Tokens.space5
            height: Tokens.space5
            // Measured against capsuleSize, never the live parent.width: the card
            // is already growing on the same unfoldProgress, so centring against
            // its current width makes this offset quadratic in u while the card's
            // left edge moves linearly. The badge then hangs back toward the
            // middle for the whole unfold and only snaps onto its margin at the
            // end, reading as the icon sliding independently of the background.
            x: (toast.capsuleSize - width) / 2 * (1 - toast.unfoldProgress) + Tokens.space3 * toast.unfoldProgress
            anchors.verticalCenter: parent.verticalCenter
            visible: !toast.expanded
            opacity: toast.introducing ? 1 : toast.contentOpacity

            NotificationAppIcon {
                id: compactAppIcon

                anchors.centerIn: parent
                appIcon: toast.appIcon
                fallbackIcon: toast.category.icon
                fallbackColor: toast.categoryColor
                iconSize: Tokens.iconSmall
            }
        }

        Item {
            id: compactContent

            // Keep text at its final layout width while the surface unfolds.
            width: toast.compactWidth
            height: toast.compactHeight
            anchors.verticalCenter: parent.verticalCenter
            visible: !toast.expanded
            opacity: toast.contentOpacity
            enabled: !toast.swapping && !toast.introducing

            Rectangle {
                id: compactDivider

                width: Tokens.borderThin
                height: Tokens.space5
                anchors.left: parent.left
                anchors.leftMargin: Tokens.space3 + Tokens.space5 + Tokens.space1
                anchors.verticalCenter: parent.verticalCenter
                color: toast.softBorderColor
            }

            PhotoPreview {
                id: compactPhoto

                anchors.left: parent.left
                anchors.leftMargin: toast.contentLeft
                anchors.verticalCenter: parent.verticalCenter
                maxWidth: Tokens.notificationPreviewMaxWidth
                maxHeight: Tokens.notificationPreviewSize
                imageSource: toast.photoSource
                visible: toast.hasPhoto
            }

            Column {
                anchors.left: parent.left
                anchors.leftMargin: toast.contentLeft + toast.photoSpace
                anchors.right: expandButton.left
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space0

                Text {
                    width: parent.width
                    text: toast.summaryText
                    height: Tokens.textSmall + Tokens.space0
                    textFormat: Text.PlainText
                    color: toast.textColor
                    font.family: toast.textFamily
                    font.pixelSize: Tokens.textSmall
                    font.weight: Tokens.weightEmphasis
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: toast.compactBodyPreview
                    height: Tokens.textCaption + Tokens.space0
                    textFormat: Text.PlainText
                    color: toast.mutedTextColor
                    font.family: toast.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
            }

            IconButton {
                id: expandButton

                anchors.right: compactHideButton.left
                anchors.rightMargin: Tokens.space0
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: Tokens.space5
                cornerRadius: Tokens.radiusChip
                iconName: "chevron-up"
                iconSize: Tokens.iconSmall
                iconColor: toast.mutedTextColor
                backgroundColor: "transparent"
                hoverColor: toast.backgroundColorAlt
                pressedColor: toast.backgroundColorAlt
                borderColor: toast.softBorderColor
                hoverBorderWidth: 0
                tooltipText: "Expand"
                tooltipDirection: "top"
                tooltipBackgroundColor: toast.backgroundColor
                tooltipBorderColor: toast.borderColor
                tooltipTextColor: toast.textColor
                tooltipTextFamily: toast.textFamily
                onClicked: toast.setExpanded(true)
            }

            IconButton {
                id: compactHideButton

                anchors.right: parent.right
                anchors.rightMargin: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: Tokens.space5
                cornerRadius: Tokens.radiusChip
                iconName: "x"
                iconSize: Tokens.iconSmall
                iconColor: toast.mutedTextColor
                backgroundColor: "transparent"
                hoverColor: toast.backgroundColorAlt
                pressedColor: toast.backgroundColorAlt
                borderColor: toast.softBorderColor
                hoverBorderWidth: 0
                tooltipText: "Hide popups · Keep in notification center"
                tooltipDirection: "top"
                tooltipBackgroundColor: toast.backgroundColor
                tooltipBorderColor: toast.borderColor
                tooltipTextColor: toast.textColor
                tooltipTextFamily: toast.textFamily
                onClicked: toast.hideAll()
            }

            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: Tokens.space3
                anchors.bottom: parent.bottom
                width: Math.max(0, (parent.width - Tokens.space3 * 2) * toast.progress)
                height: Tokens.borderThin
                color: toast.currentIsCritical ? toast.warningColor : toast.accentColor
                opacity: toast.currentIsCritical ? 0.5 : 0.24
            }
        }

        Item {
            id: expandedContent

            anchors.fill: parent
            anchors.margins: Tokens.padCard
            visible: toast.expanded
            opacity: toast.contentOpacity
            enabled: !toast.swapping

            Item {
                id: expandedHeader

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Tokens.space5

                NotificationAppIcon {
                    id: expandedHeaderIcon

                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    appIcon: toast.appIcon
                    fallbackIcon: toast.category.icon
                    fallbackColor: toast.categoryColor
                    iconSize: Tokens.iconSmall
                }

                Rectangle {
                    id: expandedDivider

                    anchors.left: expandedHeaderIcon.right
                    anchors.leftMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.borderThin
                    height: Tokens.space4
                    color: toast.softBorderColor
                }

                Text {
                    anchors.left: expandedDivider.right
                    anchors.leftMargin: Tokens.space2
                    anchors.right: headerDismissButton.left
                    anchors.rightMargin: Tokens.space2
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    textFormat: Text.PlainText
                    text: NotificationService.appName(toast.currentNotification) + " · " + toast.category.label
                    color: toast.currentIsCritical ? toast.warningColor : toast.mutedTextColor
                    font.family: toast.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }

                IconButton {
                    id: headerDismissButton

                    anchors.right: collapseButton.left
                    anchors.rightMargin: Tokens.space1
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Tokens.space5
                    iconName: "trash-2"
                    iconSize: Tokens.iconSmall
                    iconColor: toast.mutedTextColor
                    backgroundColor: "transparent"
                    hoverColor: toast.backgroundColorAlt
                    pressedColor: toast.backgroundColorAlt
                    borderColor: toast.softBorderColor
                    hoverBorderWidth: 0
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

                    anchors.right: expandedHideButton.left
                    anchors.rightMargin: Tokens.space1
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Tokens.space5
                    iconName: "chevron-down"
                    iconSize: Tokens.iconSmall
                    iconColor: toast.mutedTextColor
                    backgroundColor: "transparent"
                    hoverColor: toast.backgroundColorAlt
                    pressedColor: toast.backgroundColorAlt
                    borderColor: toast.softBorderColor
                    hoverBorderWidth: 0
                    cornerRadius: Tokens.radiusChip
                    tooltipText: "Collapse"
                    tooltipDirection: "bottom"
                    tooltipBackgroundColor: toast.backgroundColor
                    tooltipBorderColor: toast.borderColor
                    tooltipTextColor: toast.textColor
                    tooltipTextFamily: toast.textFamily
                    onClicked: toast.setExpanded(false)
                }

                IconButton {
                    id: expandedHideButton

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Tokens.space5
                    cornerRadius: Tokens.radiusChip
                    iconName: "x"
                    iconSize: Tokens.iconSmall
                    iconColor: toast.mutedTextColor
                    backgroundColor: "transparent"
                    hoverColor: toast.backgroundColorAlt
                    pressedColor: toast.backgroundColorAlt
                    borderColor: toast.softBorderColor
                    hoverBorderWidth: 0
                    tooltipText: "Hide popups · Keep in notification center"
                    tooltipDirection: "bottom"
                    tooltipBackgroundColor: toast.backgroundColor
                    tooltipBorderColor: toast.borderColor
                    tooltipTextColor: toast.textColor
                    tooltipTextFamily: toast.textFamily
                    onClicked: toast.hideAll()
                }

            }

            PhotoPreview {
                id: expandedPhoto

                anchors.left: parent.left
                anchors.top: expandedHeader.bottom
                anchors.topMargin: Tokens.space2
                maxWidth: Tokens.notificationExpandedPreviewMaxWidth
                maxHeight: Tokens.notificationExpandedPreviewSize
                imageSource: toast.photoSource
                visible: toast.hasPhoto
            }

            Text {
                id: expandedTitle

                anchors.left: toast.hasPhoto ? expandedPhoto.right : parent.left
                anchors.leftMargin: toast.hasPhoto ? Tokens.space3 : 0
                anchors.right: parent.right
                anchors.top: expandedHeader.bottom
                anchors.topMargin: Tokens.space2
                text: toast.summaryText
                textFormat: Text.PlainText
                color: toast.textColor
                font.family: toast.textFamily
                font.pixelSize: Tokens.textBody
                font.weight: Tokens.weightEmphasis
                elide: Text.ElideRight
            }

            Flickable {
                id: bodyFlickable

                anchors.left: expandedTitle.left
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
                    text: toast.compactBodyText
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

                visible: toast.visibleActions(toast.currentNotification).length > 0 || toast.notificationValues.length > 1
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: visible ? Tokens.space5 : 0

                Flickable {
                    id: actionViewport

                    anchors.left: parent.left
                    anchors.right: unseenBadge.visible ? unseenBadge.left : navigationRow.left
                    anchors.rightMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    height: Tokens.space5
                    visible: toast.visibleActions(toast.currentNotification).length > 0
                    contentWidth: actionRow.implicitWidth
                    contentHeight: height
                    flickableDirection: Flickable.HorizontalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Row {
                        id: actionRow
                        spacing: Tokens.space1

                        Repeater {
                            model: toast.visibleActions(toast.currentNotification)

                            Rectangle {
                                width: Math.min(actionText.implicitWidth + Tokens.space4, Math.max(Tokens.space5, actionViewport.width))
                                height: Tokens.space5
                                radius: Tokens.radiusChip
                                color: actionMouse.pressed ? toast.backgroundColorAlt : actionMouse.containsMouse ? toast.cardColor : toast.mutedCardColor

                                Text {
                                    id: actionText

                                    anchors.fill: parent
                                    anchors.leftMargin: Tokens.space2
                                    anchors.rightMargin: Tokens.space2
                                    text: modelData.text
                                    textFormat: Text.PlainText
                                    color: toast.textColor
                                    font.family: toast.textFamily
                                    font.pixelSize: Tokens.textCaption
                                    font.weight: Tokens.weightBody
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
                }

                Row {
                    id: navigationRow

                    visible: toast.notificationValues.length > 1
                    width: visible ? implicitWidth : 0
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space1

                    IconButton {
                        buttonSize: Tokens.space5
                        iconName: "chevron-left"
                        iconSize: Tokens.iconSmall
                        iconColor: toast.mutedTextColor
                        enabled: toast.canGoOlder
                        opacity: enabled ? 1 : 0.28
                        backgroundColor: "transparent"
                        hoverColor: toast.backgroundColorAlt
                        pressedColor: toast.backgroundColorAlt
                        borderColor: toast.softBorderColor
                        hoverBorderWidth: 0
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
                        width: Math.max(Tokens.space6, implicitWidth + Tokens.space1)
                        height: Tokens.space5
                        text: toast.positionText
                        color: toast.mutedTextColor
                        font.family: toast.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightEmphasis
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    IconButton {
                        buttonSize: Tokens.space5
                        iconName: "chevron-right"
                        iconSize: Tokens.iconSmall
                        iconColor: toast.mutedTextColor
                        enabled: toast.canGoNewer
                        opacity: enabled ? 1 : 0.28
                        backgroundColor: "transparent"
                        hoverColor: toast.backgroundColorAlt
                        pressedColor: toast.backgroundColorAlt
                        borderColor: toast.softBorderColor
                        hoverBorderWidth: 0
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
                    width: Math.max(Tokens.space5, unseenText.implicitWidth + Tokens.space2)
                    height: Tokens.space5
                    radius: Tokens.radiusChip
                    color: toast.mutedCardColor

                    Text {
                        id: unseenText

                        anchors.fill: parent
                        text: "+" + toast.unseenCount
                        color: toast.categoryColor
                        font.family: toast.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightEmphasis
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }

        Behavior on height {
            enabled: toast.shown && !toast.introducing

            NumberAnimation {
                duration: Tokens.durSlow
                easing.type: Tokens.easeStandard
            }
        }
    }

    SequentialAnimation {
        id: introAnimation

        ParallelAnimation {
            NumberAnimation { target: toast; property: "introOffset"; to: 0; duration: Tokens.durSlow; easing.type: Tokens.easeStandard }
        }
        PauseAnimation { duration: Tokens.durFast }
        ScriptAction { script: toast.introPhase = "unfolding" }
        ParallelAnimation {
            NumberAnimation { target: toast; property: "unfoldProgress"; to: 1; duration: Tokens.durModalEnter; easing.type: Tokens.easeStandard }
            SequentialAnimation {
                PauseAnimation { duration: Math.max(0, Tokens.durModalEnter - Tokens.durMedium) }
                NumberAnimation { target: toast; property: "contentOpacity"; to: 1; duration: Math.min(Tokens.durMedium, Tokens.durModalEnter); easing.type: Tokens.easeStandard }
            }
        }
        onFinished: {
            toast.introPhase = "ready";
            toast.startCountdown();
        }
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
            toast.swapping = false;
            toast.startCountdown();
        }
    }

    SequentialAnimation {
        id: expandTransition

        NumberAnimation { target: toast; property: "contentOpacity"; to: 0; duration: Tokens.durMedium; easing.type: Tokens.easeExit }
        ScriptAction { script: toast.applyPendingExpanded() }
        NumberAnimation { target: toast; property: "contentOpacity"; to: 1; duration: Tokens.durMedium; easing.type: Tokens.easeStandard }
        ScriptAction { script: toast.finishExpandTransition() }
    }
}

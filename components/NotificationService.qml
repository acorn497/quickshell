pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

// The freedesktop notification server, the tracked notification list, and the
// grouping/sanitising helpers the notification UI is built out of.
//
// This has to outlive any one surface: the toast (shell.qml) and the side
// panel's notification page both read it, and a notification can arrive while
// every panel is closed. Nothing here is gated - the server must be listening
// from startup or the notification is simply lost.
//
// Usage from any file: `NotificationService.tracked`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    // Raised only for genuinely new notifications, so a replay of persisted
    // ones on startup doesn't fire a burst of toasts.
    signal notificationReceived(var notification)

    readonly property var tracked: server.trackedNotifications.values

    // Suppresses the toast only. Notifications are still received, tracked and
    // listed on the side panel's page - dropping them on the floor would make
    // this a mute switch for the notification *server*, and the point of Do
    // Not Disturb is that you read them later, not that they never happened.
    property bool doNotDisturb: false

    function toggleDoNotDisturb() {
        doNotDisturb = !doNotDisturb;
    }

    // Group key -> expanded. Kept here rather than in the page so the
    // expansion survives navigating away and back.
    property var expandedGroups: ({})

    // Notification bodies arrive as markup even with bodyMarkupSupported
    // false, so the tags are stripped rather than trusted.
    function cleanText(text) {
        if (!text)
            return "";

        return text.replace(/<[^>]*>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").trim();
    }

    function actionText(action) {
        if (!action || typeof action.text !== "string")
            return "";

        return action.text.trim();
    }

    function visibleActions(notification) {
        const actions = notification && notification.actions ? notification.actions : [];
        const result = [];
        for (let i = 0; i < actions.length; i++) {
            if (actionText(actions[i]).length > 0)
                result.push(actions[i]);
        }
        return result;
    }

    function groupKey(notification) {
        if (!notification)
            return "unknown";

        if (notification.desktopEntry && notification.desktopEntry.length > 0)
            return "desktop:" + notification.desktopEntry.toLowerCase();

        if (notification.appName && notification.appName.length > 0)
            return "app:" + notification.appName.toLowerCase();

        return "unknown";
    }

    function appName(notification) {
        return notification && notification.appName && notification.appName.length > 0 ? notification.appName : "Application";
    }

    function groups(notifications) {
        const values = notifications || [];
        const result = [];
        const byKey = {};

        for (let i = 0; i < values.length; i++) {
            const notification = values[i];
            const key = groupKey(notification);
            if (!byKey[key]) {
                byKey[key] = {
                    "key": key,
                    "appName": appName(notification),
                    "notifications": []
                };
                result.push(byKey[key]);
            }
            byKey[key].notifications.push(notification);
        }

        return result;
    }

    function groupExpanded(key) {
        return !!expandedGroups[key];
    }

    function toggleGroup(key) {
        const next = Object.assign({}, expandedGroups);
        next[key] = !next[key];
        expandedGroups = next;
    }

    NotificationServer {
        id: server

        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true
        onNotification: function(notification) {
            notification.tracked = true;
            if (!notification.lastGeneration)
                root.notificationReceived(notification);

        }
    }

}

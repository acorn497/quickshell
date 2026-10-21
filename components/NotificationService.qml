pragma Singleton

import QtQuick
import QtQml.Models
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
    signal notificationClosed(int id)

    readonly property var tracked: server.trackedNotifications.values

    // Suppresses the toast only. Notifications are still received, tracked and
    // listed on the side panel's page - dropping them on the floor would make
    // this a mute switch for the notification *server*, and the point of Do
    // Not Disturb is that you read them later, not that they never happened.
    property bool doNotDisturb: false

    function toggleDoNotDisturb() {
        doNotDisturb = !doNotDisturb;
    }

    // Privacy mode keeps who a notification is from and drops what it says.
    // Every surface that prints a notification goes through summaryText() and
    // bodyText() and asks this before showing an attached picture.
    readonly property bool contentHidden: PrivacyModeService.enabled

    function summaryText(notification) {
        if (!notification)
            return "";
        return contentHidden ? appName(notification) : notification.summary || "";
    }

    function bodyText(notification) {
        if (!notification)
            return "";
        return contentHidden ? "Content hidden" : cleanText(notification.body);
    }

    // Group key -> expanded. Kept here rather than in the page so the
    // expansion survives navigating away and back.
    property var expandedGroups: ({})

    readonly property var categories: ({
        "message": { "key": "message", "label": "Messages", "icon": "message-circle" },
        "email": { "key": "email", "label": "Mail", "icon": "mail" },
        "transfer": { "key": "transfer", "label": "File transfers", "icon": "download" },
        "media": { "key": "media", "label": "Media", "icon": "volume-2" },
        "system": { "key": "system", "label": "System", "icon": "settings" },
        "general": { "key": "general", "label": "General", "icon": "bell" },
        "urgent": { "key": "urgent", "label": "Urgent", "icon": "circle-alert" }
    })

    // Used only when the sender omits a recognized category hint. Match app
    // identities, not message contents, so the same app stays predictable.
    property var applicationCategories: ({
        "discord": "message", "vesktop": "message", "slack": "message",
        "telegram": "message", "telegram desktop": "message", "org.telegram.desktop": "message",
        "signal": "message", "org.signal.signal": "message",
        "thunderbird": "email", "org.mozilla.thunderbird": "email", "kmail": "email",
        "spotify": "media", "com.spotify.client": "media",
        "soundcloud": "media", "soundcloud desktop": "media", "soundcloud_desktop": "media",
        "vlc": "media", "org.videolan.vlc": "media", "mpv": "media",
        "quickshell": "system", "networkmanager": "system",
        "blueman": "system", "org.kde.kdeconnect": "system"
    })

    function categoryKey(notification) {
        if (!notification)
            return "general";
        if (Number(notification.urgency) === 2)
            return "urgent";

        const hint = notification.hints && typeof notification.hints.category === "string"
            ? notification.hints.category.trim().toLowerCase().split(".")[0] : "";
        switch (hint) {
        case "im": case "presence": case "call": return "message";
        case "email": return "email";
        case "transfer": return "transfer";
        case "device": case "network": case "system": return "system";
        case "media": case "music": case "video": return "media";
        }

        const identities = [notification.desktopEntry, notification.appName];
        for (let i = 0; i < identities.length; i++) {
            let identity = String(identities[i] || "").trim().toLowerCase();
            if (!Object.prototype.hasOwnProperty.call(applicationCategories, identity))
                identity = identity.replace(/\.desktop$/, "");
            if (!Object.prototype.hasOwnProperty.call(applicationCategories, identity))
                continue;
            const key = applicationCategories[identity];
            if (Object.prototype.hasOwnProperty.call(categories, key))
                return key;
        }
        return "general";
    }

    function category(notification) {
        return categories[categoryKey(notification)];
    }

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

    // Notification id -> arrival ms. Quickshell's Notification carries no
    // timestamp, and a persisted one replayed at startup is stamped "now"
    // because its real time is unknown.
    property var arrivals: ({})

    function arrivalTime(notification) {
        return notification && arrivals[notification.id] ? arrivals[notification.id] : 0;
    }

    // Compact age: "now", "5m", "3h", then a clock time (today) or a date.
    function formatAge(ms, now) {
        if (!ms)
            return "";
        const age = Math.max(0, now - ms);
        if (age < 60000)
            return "now";
        if (age < 3600000)
            return Math.floor(age / 60000) + "m";
        if (age < 12 * 3600000)
            return Math.floor(age / 3600000) + "h";
        const then = new Date(ms);
        return then.toDateString() === new Date(now).toDateString()
            ? Qt.formatTime(then, "HH:mm") : Qt.formatDate(then, "MMM d");
    }

    function groupExpanded(key) {
        return !!expandedGroups[key];
    }

    function toggleGroup(key) {
        const next = Object.assign({}, expandedGroups);
        next[key] = !next[key];
        expandedGroups = next;
    }

    Instantiator {
        model: server.trackedNotifications

        delegate: Connections {
            required property var modelData
            target: modelData

            function onClosed(reason) {
                delete root.arrivals[modelData.id];
                root.notificationClosed(modelData.id);
            }
        }
    }

    NotificationServer {
        id: server

        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true
        onNotification: function(notification) {
            root.arrivals[notification.id] = Date.now();
            notification.tracked = true;
            if (!notification.lastGeneration)
                root.notificationReceived(notification);

        }
    }

}

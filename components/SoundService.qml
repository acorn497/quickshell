pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.UPower

// One place that maps sound event names to sound files and decides whether
// each event plays. The alerts, system and feedback categories each have a
// Preferences toggle under the master soundsEnabled.
//
// Usage: `SoundService.play("notification")`. Quickshell resolves singletons
// globally by filename, no import needed.
Singleton {
    id: root

    readonly property var events: ({
        "volume-change": { file: "/usr/share/sounds/ocean/stereo/audio-volume-change.oga", category: "feedback", description: "Volume changed", gapMs: 0 },
        "carry-pick": { file: "/usr/share/sounds/ocean/stereo/button-pressed.oga", category: "feedback", description: "Carry picked up", gapMs: 0 },
        "carry-drop": { file: "/usr/share/sounds/ocean/stereo/button-pressed-modifier.oga", category: "feedback", description: "Carry dropped", gapMs: 0 },
        "shutter": { file: "/usr/share/sounds/freedesktop/stereo/camera-shutter.oga", category: "feedback", description: "Wallpaper shutter", gapMs: 0 },
        "notification": { file: "/usr/share/sounds/ocean/stereo/message-new-instant.oga", category: "alerts", description: "Notification", gapMs: 1500 },
        "notification-urgent": { file: "/usr/share/sounds/ocean/stereo/message-attention.oga", category: "alerts", description: "Urgent notification", gapMs: 1500 },
        "power-plug": { file: "/usr/share/sounds/ocean/stereo/power-plug.oga", category: "system", description: "Charger connected", gapMs: 1000 },
        "power-unplug": { file: "/usr/share/sounds/ocean/stereo/power-unplug.oga", category: "system", description: "Charger disconnected", gapMs: 1000 },
        "battery-low": { file: "/usr/share/sounds/ocean/stereo/battery-low.oga", category: "system", description: "Battery low", gapMs: 0 },
        "battery-caution": { file: "/usr/share/sounds/ocean/stereo/battery-caution.oga", category: "system", description: "Battery critical", gapMs: 0 },
        "device-added": { file: "/usr/share/sounds/ocean/stereo/device-added.oga", category: "system", description: "Device connected", gapMs: 1500 },
        "device-removed": { file: "/usr/share/sounds/ocean/stereo/device-removed.oga", category: "system", description: "Device disconnected", gapMs: 1500 },
        "timer-bell": { file: "/usr/share/sounds/ocean/stereo/bell.oga", category: "system", description: "Timer finished (bell)", gapMs: 0 },
        "timer-chime": { file: "/usr/share/sounds/ocean/stereo/completion-success.oga", category: "system", description: "Timer finished (chime)", gapMs: 0 },
        "timer-alarm": { file: "/usr/share/sounds/ocean/stereo/alarm-clock-elapsed.oga", category: "system", description: "Timer finished (alarm)", gapMs: 0 }
    })

    // UPower and BlueZ report their initial state as changes right after load
    // and reload; without this guard every reload would chime.
    property bool armed: false
    Timer { interval: 3000; running: true; onTriggered: root.armed = true }

    property var lastPlayedAt: ({})

    readonly property real batteryPercent: UPower.displayDevice && UPower.displayDevice.ready && UPower.displayDevice.isPresent ? UPower.displayDevice.percentage * 100 : -1
    property int batteryLevelBand: 2

    function categoryAllowed(category) {
        if (!Preferences.soundsEnabled)
            return false;
        switch (category) {
        case "alerts": return Preferences.soundAlertsEnabled;
        case "system": return Preferences.soundSystemEnabled;
        case "feedback": return Preferences.soundFeedbackEnabled;
        }
        return false;
    }

    function play(name) {
        const entry = events[name];
        if (!entry || !categoryAllowed(entry.category))
            return;
        if (entry.category !== "feedback" && !armed)
            return;
        if (entry.category === "alerts" && NotificationService.doNotDisturb)
            return;
        const now = Date.now();
        if (now - (lastPlayedAt[name] || 0) < entry.gapMs)
            return;
        lastPlayedAt[name] = now;
        spawn(entry);
    }

    function preview(name) {
        const entry = events[name];
        if (entry)
            spawn(entry);
    }

    function spawn(entry) {
        Quickshell.execDetached(["/usr/bin/canberra-gtk-play",
            "--file=" + entry.file,
            "--description=" + entry.description,
            "--cache-control=permanent"]);
    }

    function deviceConnectionChanged(device) {
        const address = (device.address || "").toUpperCase();
        // The phone link used for presence lock flaps on purpose; it must not chime.
        if (address.length > 0 && address === PresenceLockService.deviceAddress.toUpperCase())
            return;
        play(device.connected ? "device-added" : "device-removed");
    }

    Connections {
        target: NotificationService

        function onNotificationReceived(notification) {
            if (notification.hints && notification.hints["suppress-sound"] === true)
                return;
            const key = NotificationService.categoryKey(notification);
            if (key === "media" || key === "transfer")
                return;
            root.play(key === "urgent" ? "notification-urgent" : "notification");
        }
    }

    Connections {
        target: UPower

        function onOnBatteryChanged() {
            root.play(UPower.onBattery ? "power-unplug" : "power-plug");
        }
    }

    onBatteryPercentChanged: {
        if (batteryPercent < 0)
            return;
        const band = batteryPercent <= 5 ? 0 : batteryPercent <= 15 ? 1 : 2;
        if (band < batteryLevelBand && UPower.onBattery) {
            if (band === 1)
                play("battery-low");
            else if (band === 0)
                play("battery-caution");
        }
        batteryLevelBand = band;
    }

    Instantiator {
        model: Bluetooth.devices
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectedChanged() { root.deviceConnectionChanged(modelData); }
        }
    }
}

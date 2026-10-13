import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import Quickshell.Wayland
import "components"

Scope {
    id: root

    property bool settingsOpen: false
    property string selectedTheme: "current"
    property bool dynamicAccentEnabled: false
    property string dynamicAccentMode: "tonal"
    property color dynamicAccentColor: "#8FEA63"
    property color dynamicAccentAltColor: "#78E6B0"
    // Same hue as dynamicAccentColor but desaturated toward neutral and
    // never contrast-boosted - see AppTheme.accentTintColor for which UI
    // spots use this instead of the vivid accent.
    property color dynamicAccentTintColor: "#8FEA63"
    property color dynamicAccentSecondaryColor: "#78E6B0"
    property color dynamicAccentTertiaryColor: "#D7A6FF"
    property color dynamicAccentNeutralColor: "#6D746B"
    property color dynamicAccentSurfaceColor: "#344039"
    property string dynamicAccentBaseColor: "#1F2A24"
    property string dynamicAccentWallpaperTone: "dark"
    property string dynamicAccentStatus: "Manual"
    property string dynamicAccentWallpaperPath: ""
    property string lastWallpaperPath: ""
    property string wallpaperTransitionType: "fade"
    property real wallpaperTransitionDuration: 0.7
    property int wallpaperTransitionFps: 60
    property int blurStrength: 50
    property int launcherDefaultTab: 0
    property bool workspaceTileSwapEnabled: true
    property bool workspaceWindowDragEnabled: true
    property string tileSwapTargetMode: "overlap"
    property string motionLevel: "standard"
    // 0 = auto (follow the motionLevel-derived default); >0 = explicit
    // override in ms from the Compositor tab's speed sliders. See
    // effectiveBarResizeDuration/effectiveModalEnterDuration below.
    property int barResizeDuration: 0
    property int modalEnterDuration: 0
    property int fingerprintPromptDemoIndex: 0
    property bool hyprlandCursorNoWarps: true
    // The idle lock itself belongs to hypridle (see scripts/idle-lock.sh);
    // these only remember the choice and hand it over.
    property bool autoLockEnabled: true
    property int autoLockTimeout: 300
    property string lidCloseAction: "lock-suspend"
    // True once logind suspends on lid close by itself (HandleLidSwitch is
    // not "ignore"). The shell then must not ask for a second suspend.
    property bool logindSuspendsOnLid: false
    property bool presenceLockEnabled: false
    property string presenceLockDevice: ""
    property bool presenceLockBleEnabled: false
    property int presenceLockBleThreshold: -65
    // A suspend or display-off action requested after locking; consumed only
    // once the session lock has actually engaged (not just been requested).
    property string postLockAction: ""
    // "on" / "off" still to be sent to the compositor; see setDpms().
    property string wantedDpms: ""
    property int cursorSize: 24
    property bool weatherVideoEnabled: true
    property var weatherVideoModes: ({})
    property var weatherVideoPaths: ({})
    property int selectedSettingsTab: 0
    property string expandedWeatherVideoKind: ""
    // Mirrors of the two quick-action modes, kept here only because this file
    // owns settings.json. The services are the source of truth.
    property bool doNotDisturb: false
    property bool nightLightEnabled: false
    property string playerTargetMode: "Spotify"
    property string sidePanelWallpaperDir: "/usr/share/wallpapers"
    property string sidePanelWallpaperViewMode: "favorites"
    property var favoriteWallpapers: []
    property var recentWallpapers: []
    property var wallpaperCollections: []
    property bool preferencesReady: false
    property bool loadingPreferences: false
    property bool volumeOsdReady: false
    property real observedVolume: -1
    property bool observedMuted: false
    property real observedBrightness: -1
    property bool englishInputCheckPending: false
    property int englishInputRetryCount: 0
    readonly property real systemBatteryPercentage: UPower.displayDevice && UPower.displayDevice.ready ? UPower.displayDevice.percentage * 100 : -1
    readonly property bool systemBatteryPresent: UPower.displayDevice && UPower.displayDevice.ready && UPower.displayDevice.isPresent
    readonly property bool systemBatteryCharging: UPower.displayDevice && UPower.displayDevice.ready && (UPower.displayDevice.state === UPowerDeviceState.Charging || UPower.displayDevice.state === UPowerDeviceState.PendingCharge)
    readonly property bool systemOnBattery: UPower.onBattery

    // Runtime left, or time to a full charge. UPower reports both in seconds
    // and publishes 0 while it has not yet estimated a rate - right after a
    // charger is plugged or unplugged, and indefinitely on a fully charged
    // battery - so 0 has to read as "no estimate" rather than "no time left".
    readonly property string systemBatteryTimeText: {
        if (!UPower.displayDevice || !UPower.displayDevice.ready || !UPower.displayDevice.isPresent)
            return "";

        if (UPower.displayDevice.state === UPowerDeviceState.Full)
            return "Full";

        const charging = root.systemBatteryCharging;
        const seconds = charging ? UPower.displayDevice.timeToFull : UPower.displayDevice.timeToEmpty;
        if (!isFinite(seconds) || seconds <= 0)
            return charging ? "Charging" : "";

        const totalMinutes = Math.round(seconds / 60);
        const hours = Math.floor(totalMinutes / 60);
        const minutes = totalMinutes % 60;
        const span = hours > 0 ? `${hours}h ${minutes}m` : `${minutes}m`;
        return charging ? `${span} to full` : `${span} left`;
    }

    readonly property string systemBatteryDurationText: {
        if (!UPower.displayDevice || !UPower.displayDevice.ready || !UPower.displayDevice.isPresent)
            return "";

        if (UPower.displayDevice.state === UPowerDeviceState.Full)
            return "";

        const charging = root.systemBatteryCharging;
        const seconds = charging ? UPower.displayDevice.timeToFull : UPower.displayDevice.timeToEmpty;
        if (!isFinite(seconds) || seconds <= 0)
            return "";

        const totalMinutes = Math.round(seconds / 60);
        const hours = Math.floor(totalMinutes / 60);
        const minutes = totalMinutes % 60;
        return hours > 0 ? `${hours}h ${minutes}m` : `${minutes}m`;
    }

    onSystemBatteryPercentageChanged: batteryWarningTimer.restart()
    onSystemBatteryPresentChanged: batteryWarningTimer.restart()
    onSystemOnBatteryChanged: batteryWarningTimer.restart()

    function clamp(value, min, max) {
        return Math.max(min, Math.min(max, value));
    }

    // Auto/override resolution for the two Compositor-tab speed sliders.
    // barResizeDuration/modalEnterDuration of 0 mean "follow the preset";
    // Tokens.durBarResize/durModalEnter get reassigned to these results
    // whenever motionLevel or the override itself changes.
    function effectiveBarResizeDuration() {
        if (barResizeDuration > 0)
            return barResizeDuration;

        return motionLevel === "fast" ? 120 : motionLevel === "calm" ? 240 : 180;
    }

    function effectiveModalEnterDuration() {
        if (modalEnterDuration > 0)
            return modalEnterDuration;

        return motionLevel === "fast" ? 140 : motionLevel === "calm" ? 280 : 210;
    }

    function closePowerUi() {
        centerBar.closePowerMenu();
    }

    // Shared by the "lock-screen" GlobalShortcut and the lid-close
    // "lock-suspend" action so both go through the exact same popup-closing
    // + engage() path.
    function triggerLockScreen(reason) {
        closeOverlaysExcept("");
        lockScreen.engage(reason || "shortcut");
    }

    // For lock requests that start inside the shell. Locks at once and also
    // hands the request to the broker, which runs outside this unit's cgroup
    // and so still falls back to hyprlock if the shell dies while locking.
    // The broker is started even when this shell already reports a lock: it
    // is the one that can tell a lock the compositor has since released.
    function requestLock(reason) {
        triggerLockScreen(reason);
        Quickshell.execDetached(["/usr/bin/systemd-run", "--user", "--collect", "--quiet",
            "--unit=quickshell-lock-broker-" + Date.now().toString(36),
            Quickshell.shellDir + "/scripts/session-lock.sh", reason || "shortcut"]);
    }

    // Every overlay is mutually exclusive, so opening one means closing the
    // rest first. Shared by the GlobalShortcuts and the control center's quick
    // actions - two copies of this bookkeeping would drift the moment another
    // overlay is added.
    function closeOverlaysExcept(keep) {
        if (keep !== "wallpaper")
            wallpaperPicker.open = false;

        if (keep !== "settings" && settings.open)
            settings.closeSettings();

        if (keep !== "workspace-camera" && workspaceCamera.open)
            workspaceCamera.closeToOriginal();

        if (keep !== "power" && centerBar.powerMenuOpen)
            centerBar.closePowerMenu();

        // The power menu and the control center are two states of the same bar;
        // CenterBar hands one over to the other itself, in a single resize.
        if (keep !== "control-center" && keep !== "power" && centerBar.controlCenterOpen)
            centerBar.closeControlCenter();
    }

    function toggleSettings() {
        closeOverlaysExcept("settings");
        settings.toggle();
    }

    function toggleWallpaperPicker() {
        closeOverlaysExcept("wallpaper");
        wallpaperPicker.open = !wallpaperPicker.open;
    }

    function toggleWorkspaceCamera() {
        closeOverlaysExcept("workspace-camera");
        workspaceCamera.toggle();
    }

    function togglePowerLaunchpad() {
        closeOverlaysExcept("power");
        centerBar.togglePowerMenu();
    }

    function toggleClipboardTab() {
        closeOverlaysExcept("control-center");
        centerBar.toggleControlCenterTab("launch", "clipboard");
    }

    // Any lid action other than suspend needs logind's own lid handling held
    // off. Driven explicitly: a `running` binding breaks when the process
    // exits on its own.
    function syncLidInhibitor() {
        const wanted = lidCloseAction !== "lock-suspend";
        if (wanted !== lidInhibitProcess.running)
            lidInhibitProcess.running = wanted;
    }

    function suspendSystem() {
        if (!lidActionProcess.running)
            lidActionProcess.exec(["/usr/bin/systemctl", "suspend"]);
    }

    function runPostLockAction(action) {
        if (action === "suspend")
            suspendSystem();
        else if (action === "display-off")
            setDpms(false);
    }

    // A suspend or display-off asked for together with a lock runs once the
    // compositor has confirmed the lock, never on the request. Turning the
    // display off earlier keeps the lock surface from drawing its first
    // frame: Hyprland then confirms only on its 5s timer, and the broker
    // takes the shell for hung in the meantime and starts hyprlock.
    function runAfterLock(action) {
        postLockAction = action;
        consumePostLockAction();
        if (postLockAction !== "")
            postLockTimeout.restart();
    }

    function consumePostLockAction() {
        if (postLockAction === "" || lockScreen.brokerState !== "secure")
            return;
        const action = postLockAction;
        postLockAction = "";
        postLockTimeout.stop();
        runPostLockAction(action);
    }

    // The last request wins and none is dropped: a lid-open that arrives
    // while the display-off command is still running must still be sent.
    function setDpms(on) {
        wantedDpms = on ? "on" : "off";
        applyDpms();
    }

    function applyDpms() {
        if (wantedDpms === "" || dpmsProcess.running)
            return;
        const state = wantedDpms;
        wantedDpms = "";
        console.log("[Lid] dpms " + state);
        dpmsProcess.exec(["/usr/bin/timeout", "3", "/usr/bin/hyprctl", "dispatch", "hl.dsp.dpms(\"" + state + "\")"]);
    }

    function ensureEnglishInput() {
        if (fcitxEnsureEnglishProcess.running || fcitxToggleProcess.running) {
            englishInputCheckPending = true;
            return;
        }

        englishInputCheckPending = false;
        fcitxEnsureEnglishProcess.exec([Quickshell.shellDir + "/scripts/ensure-english-input.sh"]);
    }

    function setQuickshellInputFocused(focused) {
        if (focused)
            ensureEnglishInput();
    }

    function normalizeHexColor(value) {
        if (typeof value !== "string")
            return "";

        if (value.match(/^#[0-9A-Fa-f]{6}$/))
            return value;

        if (value.match(/^#[0-9A-Fa-f]{8}$/))
            return "#" + value.slice(3);

        return "";
    }

    function colorHex(value) {
        return "#" + Math.round(value.r * 255).toString(16).padStart(2, "0") + Math.round(value.g * 255).toString(16).padStart(2, "0") + Math.round(value.b * 255).toString(16).padStart(2, "0");
    }

    function validDynamicAccentMode(mode) {
        return mode === "tonal" || mode === "content" || mode === "expressive" || mode === "fidelity" || mode === "fruit" || mode === "monochrome" || mode === "neutral" || mode === "rainbow";
    }

    function validLidCloseAction(action) {
        return action === "lock-suspend" || action === "lock-display-off" || action === "lock" || action === "none";
    }

    // One hypridle listener exists per value. Keep in sync with
    // autoLockTimeoutOptions in Settings.qml.
    function validAutoLockTimeout(seconds) {
        return [60, 120, 180, 300, 600, 900, 1800, 3600].indexOf(seconds) >= 0;
    }

    // Records the choice where hypridle's listeners read it. Called on
    // every change and once at startup, so the file cannot drift from
    // settings.json; the script itself falls back to 300s for anything it
    // cannot read.
    function syncAutoLock() {
        Quickshell.execDetached([Quickshell.shellDir + "/scripts/idle-lock.sh", "set",
                                 autoLockEnabled ? String(autoLockTimeout) : "off"]);
    }

    function migrateLidCloseAction(action) {
        if (action === "suspend")
            return "lock-suspend";
        if (action === "display-off")
            return "lock-display-off";
        return action;
    }

    function validWallpaperTransitionType(type) {
        return type === "none" || type === "simple" || type === "fade" || type === "left" || type === "right" || type === "top" || type === "bottom" || type === "wipe" || type === "wave" || type === "grow" || type === "center" || type === "any" || type === "outer" || type === "random";
    }

    function setWallpaperTransitionType(type) {
        if (validWallpaperTransitionType(type))
            wallpaperTransitionType = type;
    }

    function setWallpaperTransitionDuration(duration) {
        if (typeof duration !== "number")
            return;

        wallpaperTransitionDuration = clamp(Math.round(duration * 10) / 10, 0, 5);
    }

    function setWallpaperTransitionFps(fps) {
        if (typeof fps !== "number")
            return;

        wallpaperTransitionFps = clamp(Math.round(fps), 15, 240);
    }

    function copyWeatherVideoSetting(source) {
        const result = {};
        const keys = ["clear", "partly", "cloud", "fog", "rain", "snow", "storm"];
        if (source && typeof source === "object") {
            for (let i = 0; i < keys.length; i++) {
                const key = keys[i];
                if (typeof source[key] === "string")
                    result[key] = source[key];
            }
        }
        return result;
    }

    function setWeatherVideoMode(kind, mode) {
        const next = copyWeatherVideoSetting(weatherVideoModes);
        next[kind] = mode === "custom" ? "custom" : "default";
        weatherVideoModes = next;
    }

    function setWeatherVideoPath(kind, path) {
        const next = copyWeatherVideoSetting(weatherVideoPaths);
        next[kind] = path;
        weatherVideoPaths = next;
    }

    function setFavoriteWallpapers(paths) {
        favoriteWallpapers = paths;
    }

    function sendFailedUnlockNotification(count, lockedAt) {
        const time = Qt.formatTime(new Date(lockedAt), "HH:mm");
        const body = count + (count === 1 ? " failed attempt" : " failed attempts") + " while locked since " + time;
        Quickshell.execDetached(["/usr/bin/notify-send", "-u", "normal", "-a", "Quickshell", "-i", "dialog-warning", "Failed unlock attempts", body]);
    }

    function sendBatteryWarning(level) {
        const critical = level <= 5;
        const title = critical ? "Critical Battery · 5%" : "Low Battery · 15%";
        const body = critical ? "Only 5% battery remains. Connect a charger now—your computer may shut down soon." : "Your battery is down to 15%. Connect a charger soon to avoid interrupting your work.";
        const icon = critical ? "battery-caution-symbolic" : "battery-low-symbolic";
        Quickshell.execDetached(["/usr/bin/notify-send", "-u", critical ? "critical" : "normal", "-a", "Quickshell", "-i", icon, title, body]);
    }

    function sendWallpaperChangedNotification(path) {
        if (!path || path.length === 0)
            return;

        Quickshell.execDetached(["/usr/bin/notify-send", "-u", "normal", "-a", "Quickshell", "-i", "preferences-desktop-wallpaper", "-h", "string:image-path:" + path, "Wallpaper Changed", WallpaperService.nameFor(path)]);
    }

    function sendBluetoothConnectionNotification(device, connected) {
        const deviceName = device && device.name && device.name.length > 0 ? device.name : device && device.deviceName && device.deviceName.length > 0 ? device.deviceName : "Bluetooth device";
        const icon = device && device.icon && device.icon.length > 0 ? device.icon : "bluetooth-symbolic";
        const title = connected ? "Bluetooth Connected" : "Bluetooth Disconnected";
        const body = deviceName + (connected ? " is now connected." : " has been disconnected.");
        Quickshell.execDetached(["/usr/bin/notify-send", "-u", "normal", "-a", "Quickshell", "-i", icon, title, body]);
    }

    function captureVolumeState(showChange) {
        const sink = Pipewire.defaultAudioSink;
        if (!sink || !sink.audio)
            return;

        const volume = clamp(sink.audio.volume, 0, 1);
        const muted = sink.audio.muted;
        const changed = observedVolume < 0 || Math.abs(volume - observedVolume) > 0.001 || muted !== observedMuted;
        observedVolume = volume;
        observedMuted = muted;
        if (showChange && changed)
            settingsToast.showVolume(volume, muted);
    }

    // The volume OSD follows the sink whoever moved it, but brightness only
    // ever came from this shell's own hotkeys - the control center's slider
    // drove the backlight with nothing on screen to confirm it. Watching the
    // level itself covers both paths. The first reading is recorded silently:
    // that one is the backlight being discovered at startup, not a change the
    // user made.
    function captureBrightnessState() {
        if (!SystemMetrics.brightnessAvailable)
            return;

        const level = clamp(SystemMetrics.brightness, 0, 1);
        const changed = observedBrightness >= 0 && Math.abs(level - observedBrightness) > 0.005;
        observedBrightness = level;
        if (changed)
            settingsToast.showBrightness(level);
    }

    // The hotkey path has a fresher value than SystemMetrics does - it reads
    // brightness-step's own output, while the poll behind SystemMetrics only
    // runs while the control center is open. Recording it here keeps that poll
    // from later reporting the same level as a second change.
    function reportBrightness(level) {
        observedBrightness = clamp(level, 0, 1);
        settingsToast.showBrightness(observedBrightness);
    }

    function evaluateBatteryWarnings() {
        if (!systemBatteryPresent || systemBatteryPercentage < 0)
            return;

        if (!systemOnBattery) {
            batteryWarningState.warnedAt15 = false;
            batteryWarningState.warnedAt5 = false;
            return;
        }

        if (systemBatteryPercentage >= 20)
            batteryWarningState.warnedAt15 = false;
        if (systemBatteryPercentage >= 8)
            batteryWarningState.warnedAt5 = false;

        if (systemBatteryPercentage <= 5) {
            if (!batteryWarningState.warnedAt5) {
                batteryWarningState.warnedAt15 = true;
                batteryWarningState.warnedAt5 = true;
                sendBatteryWarning(5);
            }
            return;
        }

        if (systemBatteryPercentage <= 15 && !batteryWarningState.warnedAt15) {
            batteryWarningState.warnedAt15 = true;
            sendBatteryWarning(15);
        }
    }

    function loadPreferences(rawText) {
        if (!rawText || rawText.trim().length === 0)
            return;

        try {
            const data = JSON.parse(rawText);

            if (data.selectedTheme === "initial" || data.selectedTheme === "current")
                selectedTheme = data.selectedTheme;

            if (typeof data.dynamicAccentEnabled === "boolean")
                dynamicAccentEnabled = data.dynamicAccentEnabled;

            if (validDynamicAccentMode(data.dynamicAccentMode))
                dynamicAccentMode = data.dynamicAccentMode;

            const loadedDynamicAccentColor = normalizeHexColor(data.dynamicAccentColor);
            if (loadedDynamicAccentColor.length > 0)
                dynamicAccentColor = loadedDynamicAccentColor;

            const loadedDynamicAccentAltColor = normalizeHexColor(data.dynamicAccentAltColor);
            if (loadedDynamicAccentAltColor.length > 0)
                dynamicAccentAltColor = loadedDynamicAccentAltColor;

            const loadedDynamicAccentTintColor = normalizeHexColor(data.dynamicAccentTintColor);
            if (loadedDynamicAccentTintColor.length > 0)
                dynamicAccentTintColor = loadedDynamicAccentTintColor;

            const loadedDynamicAccentSecondaryColor = normalizeHexColor(data.dynamicAccentSecondaryColor);
            if (loadedDynamicAccentSecondaryColor.length > 0)
                dynamicAccentSecondaryColor = loadedDynamicAccentSecondaryColor;

            const loadedDynamicAccentTertiaryColor = normalizeHexColor(data.dynamicAccentTertiaryColor);
            if (loadedDynamicAccentTertiaryColor.length > 0)
                dynamicAccentTertiaryColor = loadedDynamicAccentTertiaryColor;

            const loadedDynamicAccentNeutralColor = normalizeHexColor(data.dynamicAccentNeutralColor);
            if (loadedDynamicAccentNeutralColor.length > 0)
                dynamicAccentNeutralColor = loadedDynamicAccentNeutralColor;

            const loadedDynamicAccentSurfaceColor = normalizeHexColor(data.dynamicAccentSurfaceColor);
            if (loadedDynamicAccentSurfaceColor.length > 0)
                dynamicAccentSurfaceColor = loadedDynamicAccentSurfaceColor;

            const loadedDynamicAccentBaseColor = normalizeHexColor(data.dynamicAccentBaseColor);
            if (loadedDynamicAccentBaseColor.length > 0)
                dynamicAccentBaseColor = loadedDynamicAccentBaseColor.toUpperCase();

            if (data.dynamicAccentWallpaperTone === "light" || data.dynamicAccentWallpaperTone === "dark")
                dynamicAccentWallpaperTone = data.dynamicAccentWallpaperTone;

            if (typeof data.dynamicAccentWallpaperPath === "string")
                dynamicAccentWallpaperPath = data.dynamicAccentWallpaperPath;

            if (typeof data.lastWallpaperPath === "string")
                lastWallpaperPath = data.lastWallpaperPath;
            else if (dynamicAccentWallpaperPath.length > 0)
                lastWallpaperPath = dynamicAccentWallpaperPath;

            if (validWallpaperTransitionType(data.wallpaperTransitionType))
                wallpaperTransitionType = data.wallpaperTransitionType;

            if (typeof data.wallpaperTransitionDuration === "number")
                setWallpaperTransitionDuration(data.wallpaperTransitionDuration);

            if (typeof data.wallpaperTransitionFps === "number")
                setWallpaperTransitionFps(data.wallpaperTransitionFps);

            if (Array.isArray(data.favoriteWallpapers))
                favoriteWallpapers = data.favoriteWallpapers.filter(function(path) {
                    return typeof path === "string" && path.length > 0;
                });

            if (Array.isArray(data.recentWallpapers))
                recentWallpapers = data.recentWallpapers.filter(function(path) {
                    return typeof path === "string" && path.length > 0;
                }).slice(0, 12);

            if (Array.isArray(data.wallpaperCollections))
                wallpaperCollections = data.wallpaperCollections.filter(function(collection) {
                    return collection && typeof collection.name === "string" && collection.name.trim().length > 0 && Array.isArray(collection.paths);
                }).map(function(collection) {
                    return {
                        "name": collection.name.trim(),
                        "paths": collection.paths.filter(function(path) { return typeof path === "string" && path.length > 0; })
                    };
                });

            if (typeof data.blurStrength === "number")
                blurStrength = clamp(Math.round(data.blurStrength), 0, 100);

            if (typeof data.launcherDefaultTab === "number")
                launcherDefaultTab = clamp(Math.round(data.launcherDefaultTab), 0, 1);

            if (typeof data.workspaceTileSwapEnabled === "boolean")
                workspaceTileSwapEnabled = data.workspaceTileSwapEnabled;

            if (typeof data.workspaceWindowDragEnabled === "boolean")
                workspaceWindowDragEnabled = data.workspaceWindowDragEnabled;

            if (data.tileSwapTargetMode === "overlap" || data.tileSwapTargetMode === "nearest")
                tileSwapTargetMode = data.tileSwapTargetMode;

            if (data.motionLevel === "calm" || data.motionLevel === "standard" || data.motionLevel === "fast")
                motionLevel = data.motionLevel;

            if (typeof data.barResizeDuration === "number")
                barResizeDuration = clamp(Math.round(data.barResizeDuration), 0, 400);

            if (typeof data.modalEnterDuration === "number")
                modalEnterDuration = clamp(Math.round(data.modalEnterDuration), 0, 400);

            if (typeof data.hyprlandCursorNoWarps === "boolean")
                hyprlandCursorNoWarps = data.hyprlandCursorNoWarps;

            if (typeof data.autoLockEnabled === "boolean")
                autoLockEnabled = data.autoLockEnabled;
            if (typeof data.autoLockTimeout === "number" && validAutoLockTimeout(data.autoLockTimeout))
                autoLockTimeout = data.autoLockTimeout;

            var restoredLidCloseAction = migrateLidCloseAction(data.lidCloseAction);
            if (validLidCloseAction(restoredLidCloseAction))
                lidCloseAction = restoredLidCloseAction;

            if (typeof data.presenceLockEnabled === "boolean")
                presenceLockEnabled = data.presenceLockEnabled;
            if (typeof data.presenceLockBleEnabled === "boolean")
                presenceLockBleEnabled = data.presenceLockBleEnabled;
            if (typeof data.presenceLockDevice === "string")
                presenceLockDevice = /^([0-9A-F]{2}:){5}[0-9A-F]{2}$/i.test(data.presenceLockDevice) ? data.presenceLockDevice.toUpperCase() : "";
            if (typeof data.presenceLockBleThreshold === "number")
                presenceLockBleThreshold = clamp(Math.round(data.presenceLockBleThreshold), -100, -20);

            if (typeof data.cursorSize === "number")
                cursorSize = clamp(Math.round(data.cursorSize / 2) * 2, 16, 48);

            if (typeof data.weatherVideoEnabled === "boolean")
                weatherVideoEnabled = data.weatherVideoEnabled;

            if (typeof data.selectedSettingsTab === "number") {
                const storedTab = Math.round(data.selectedSettingsTab);
                const hasCurrentTabLayout = typeof data.settingsTabLayoutVersion === "number" && data.settingsTabLayoutVersion >= 1;
                // The removed Sidebar tab occupied index 2 in the old
                // layout. Shift later pages down while loading an older file;
                // once saved, the version marker keeps current indices stable.
                if (hasCurrentTabLayout)
                    selectedSettingsTab = clamp(storedTab, 0, 5);
                else if (storedTab === 2)
                    selectedSettingsTab = 0;
                else
                    selectedSettingsTab = clamp(storedTab > 2 ? storedTab - 1 : storedTab, 0, 5);
            }

            if (typeof data.expandedWeatherVideoKind === "string")
                expandedWeatherVideoKind = data.expandedWeatherVideoKind;

            if (typeof data.doNotDisturb === "boolean")
                doNotDisturb = data.doNotDisturb;

            if (typeof data.nightLightEnabled === "boolean")
                nightLightEnabled = data.nightLightEnabled;

            // Validated against the service's own list rather than a literal,
            // so adding a target there does not silently drop restores here.
            if (typeof data.playerTargetMode === "string") {
                for (let i = 0; i < PlayerTargetService.targets.length; i++) {
                    if (PlayerTargetService.targets[i].label === data.playerTargetMode)
                        playerTargetMode = data.playerTargetMode;

                }
            }
            PlayerTargetService.mode = playerTargetMode;

            NotificationService.doNotDisturb = doNotDisturb;
            // Pushed even when false: the compositor keeps the shader across a
            // shell restart, so a crash while on would otherwise leave the
            // screen tinted with nothing showing the toggle as active.
            NightLightService.enabled = nightLightEnabled;
            NightLightService.apply();

            if (typeof data.sidePanelWallpaperDir === "string" && data.sidePanelWallpaperDir.length > 0)
                sidePanelWallpaperDir = data.sidePanelWallpaperDir;

            if (data.sidePanelWallpaperViewMode === "favorites" || data.sidePanelWallpaperViewMode === "explore")
                sidePanelWallpaperViewMode = data.sidePanelWallpaperViewMode;

            WallpaperService.dir = sidePanelWallpaperDir;
            WallpaperService.viewMode = sidePanelWallpaperViewMode;

            // The compositor starts from look-and-feel.lua's static gradient,
            // so the restored palette has to be pushed back out on boot.
            applyWindowBorderAccent();

            if (data.weatherVideoModes && typeof data.weatherVideoModes === "object")
                weatherVideoModes = copyWeatherVideoSetting(data.weatherVideoModes);
            else if (data.weatherVideoMode === "default" || data.weatherVideoMode === "custom") {
                const migratedModes = {};
                const keys = ["clear", "partly", "cloud", "fog", "rain", "snow", "storm"];
                for (let i = 0; i < keys.length; i++)
                    migratedModes[keys[i]] = data.weatherVideoMode;
                weatherVideoModes = migratedModes;
            }

            if (data.weatherVideoPaths && typeof data.weatherVideoPaths === "object")
                weatherVideoPaths = copyWeatherVideoSetting(data.weatherVideoPaths);
            else if (typeof data.weatherVideoPath === "string") {
                const migratedPaths = {};
                const keys = ["clear", "partly", "cloud", "fog", "rain", "snow", "storm"];
                for (let i = 0; i < keys.length; i++)
                    migratedPaths[keys[i]] = data.weatherVideoPath;
                weatherVideoPaths = migratedPaths;
            }
        } catch (error) {
            console.warn("Failed to load quickshell settings:", error);
        }
    }

    function savePreferences() {
        if (!preferencesReady || loadingPreferences)
            return;

        preferencesFile.setText(JSON.stringify({
            "selectedTheme": selectedTheme,
            "dynamicAccentEnabled": dynamicAccentEnabled,
            "dynamicAccentMode": dynamicAccentMode,
            "dynamicAccentColor": colorHex(dynamicAccentColor),
            "dynamicAccentAltColor": colorHex(dynamicAccentAltColor),
            "dynamicAccentTintColor": colorHex(dynamicAccentTintColor),
            "dynamicAccentSecondaryColor": colorHex(dynamicAccentSecondaryColor),
            "dynamicAccentTertiaryColor": colorHex(dynamicAccentTertiaryColor),
            "dynamicAccentNeutralColor": colorHex(dynamicAccentNeutralColor),
            "dynamicAccentSurfaceColor": colorHex(dynamicAccentSurfaceColor),
            "dynamicAccentBaseColor": dynamicAccentBaseColor,
            "dynamicAccentWallpaperTone": dynamicAccentWallpaperTone,
            "dynamicAccentWallpaperPath": dynamicAccentWallpaperPath,
            "lastWallpaperPath": lastWallpaperPath,
            "wallpaperTransitionType": wallpaperTransitionType,
            "wallpaperTransitionDuration": wallpaperTransitionDuration,
            "wallpaperTransitionFps": wallpaperTransitionFps,
            "blurStrength": blurStrength,
            "launcherDefaultTab": launcherDefaultTab,
            "workspaceTileSwapEnabled": workspaceTileSwapEnabled,
            "workspaceWindowDragEnabled": workspaceWindowDragEnabled,
            "tileSwapTargetMode": tileSwapTargetMode,
            "motionLevel": motionLevel,
            "barResizeDuration": barResizeDuration,
            "modalEnterDuration": modalEnterDuration,
            "hyprlandCursorNoWarps": hyprlandCursorNoWarps,
            "autoLockEnabled": autoLockEnabled,
            "autoLockTimeout": autoLockTimeout,
            "lidCloseAction": lidCloseAction,
            "presenceLockEnabled": presenceLockEnabled,
            "presenceLockDevice": presenceLockDevice,
            "presenceLockBleEnabled": presenceLockBleEnabled,
            "presenceLockBleThreshold": presenceLockBleThreshold,
            "cursorSize": cursorSize,
            "weatherVideoEnabled": weatherVideoEnabled,
            "selectedSettingsTab": selectedSettingsTab,
            "settingsTabLayoutVersion": 1,
            "expandedWeatherVideoKind": expandedWeatherVideoKind,
            "doNotDisturb": doNotDisturb,
            "nightLightEnabled": nightLightEnabled,
            "playerTargetMode": playerTargetMode,
            "sidePanelWallpaperDir": sidePanelWallpaperDir,
            "sidePanelWallpaperViewMode": sidePanelWallpaperViewMode,
            "weatherVideoModes": weatherVideoModes,
            "weatherVideoPaths": weatherVideoPaths,
            "favoriteWallpapers": favoriteWallpapers,
            "recentWallpapers": recentWallpapers,
            "wallpaperCollections": wallpaperCollections
        }, null, 2) + "\n");
    }

    function queueSavePreferences() {
        if (!preferencesReady || loadingPreferences)
            return;

        preferencesSaveTimer.restart();
    }

    onSelectedThemeChanged: queueSavePreferences()
    onDynamicAccentEnabledChanged: queueSavePreferences()
    onDynamicAccentModeChanged: queueSavePreferences()
    onDynamicAccentColorChanged: queueSavePreferences()
    onDynamicAccentAltColorChanged: queueSavePreferences()
    onDynamicAccentSecondaryColorChanged: queueSavePreferences()
    onDynamicAccentTertiaryColorChanged: queueSavePreferences()
    onDynamicAccentNeutralColorChanged: queueSavePreferences()
    onDynamicAccentSurfaceColorChanged: queueSavePreferences()
    onDynamicAccentBaseColorChanged: queueSavePreferences()
    onDynamicAccentWallpaperToneChanged: queueSavePreferences()
    onDynamicAccentWallpaperPathChanged: queueSavePreferences()
    onLastWallpaperPathChanged: queueSavePreferences()
    onWallpaperTransitionTypeChanged: queueSavePreferences()
    onWallpaperTransitionDurationChanged: queueSavePreferences()
    onWallpaperTransitionFpsChanged: queueSavePreferences()
    onBlurStrengthChanged: queueSavePreferences()
    onLauncherDefaultTabChanged: queueSavePreferences()
    onDoNotDisturbChanged: queueSavePreferences()
    onNightLightEnabledChanged: queueSavePreferences()
    onPlayerTargetModeChanged: queueSavePreferences()
    onRecentWallpapersChanged: queueSavePreferences()
    onWallpaperCollectionsChanged: queueSavePreferences()
    onWorkspaceTileSwapEnabledChanged: queueSavePreferences()
    onWorkspaceWindowDragEnabledChanged: queueSavePreferences()
    onTileSwapTargetModeChanged: queueSavePreferences()
    // Tokens carries the motion scale for every overlay. Before this, only
    // the old workspace overview derived durations from motionLevel; the power menu,
    // confirmation dialog and notification toast ignored the setting.
    onMotionLevelChanged: {
        Tokens.motionLevel = motionLevel;
        Tokens.durModalEnter = effectiveModalEnterDuration();
        // The bar resize now scales with the preset too, so the Compositor
        // tab's "Auto - follows Animation Speed" label holds for it.
        Tokens.durBarResize = effectiveBarResizeDuration();
        queueSavePreferences();
    }
    onBarResizeDurationChanged: {
        Tokens.durBarResize = effectiveBarResizeDuration();
        queueSavePreferences();
    }
    onModalEnterDurationChanged: {
        Tokens.durModalEnter = effectiveModalEnterDuration();
        queueSavePreferences();
    }
    onHyprlandCursorNoWarpsChanged: queueSavePreferences()
    // callLater folds the two changes a restore can make into one write.
    onAutoLockEnabledChanged: {
        queueSavePreferences();
        Qt.callLater(syncAutoLock);
    }
    onAutoLockTimeoutChanged: {
        queueSavePreferences();
        Qt.callLater(syncAutoLock);
    }
    onLidCloseActionChanged: {
        queueSavePreferences();
        syncLidInhibitor();
    }
    onPresenceLockEnabledChanged: queueSavePreferences()
    onPresenceLockDeviceChanged: queueSavePreferences()
    onPresenceLockBleEnabledChanged: queueSavePreferences()
    onPresenceLockBleThresholdChanged: queueSavePreferences()
    onCursorSizeChanged: queueSavePreferences()
    onWeatherVideoEnabledChanged: queueSavePreferences()
    onSelectedSettingsTabChanged: queueSavePreferences()
    onExpandedWeatherVideoKindChanged: queueSavePreferences()
    onSidePanelWallpaperDirChanged: queueSavePreferences()
    onSidePanelWallpaperViewModeChanged: queueSavePreferences()
    onWeatherVideoModesChanged: queueSavePreferences()
    onWeatherVideoPathsChanged: queueSavePreferences()
    onFavoriteWallpapersChanged: queueSavePreferences()

    Component.onCompleted: {
        loadingPreferences = true;
        loadPreferences(preferencesFile.text());
        loadingPreferences = false;
        syncLidInhibitor();
        Qt.callLater(syncAutoLock);
        preferencesReady = true;
        savePreferences();
        Tokens.motionLevel = root.motionLevel;
        Tokens.durBarResize = root.effectiveBarResizeDuration();
        Tokens.durModalEnter = root.effectiveModalEnterDuration();
        settings.applyBlurStrength(root.blurStrength);
        settings.applyHyprlandCursorNoWarps(root.hyprlandCursorNoWarps);
        settings.applyCursorSize(root.cursorSize);
        if (root.lastWallpaperPath.length > 0)
            root.splashCall(["stage", "wallpaper"]);
        root.applyLastWallpaper();
        if (root.lastWallpaperPath.length === 0)
            root.releaseSplash();
        if (root.dynamicAccentEnabled)
            root.sampleDynamicAccent(root.dynamicAccentWallpaperPath);
    }

    function setDynamicAccentEnabled(enabled) {
        dynamicAccentEnabled = enabled;
        if (enabled) {
            sampleDynamicAccent(dynamicAccentWallpaperPath);
        } else {
            dynamicAccentStatus = "Manual";
            // Back to whatever look-and-feel.lua declares.
            windowBorderProcess.exec(["hyprctl", "reload"]);
        }
    }

    // Hyprland draws the border around every window; leaving it on the static
    // gradient in look-and-feel.lua was the one surface the sampled palette
    // never reached. `hyprctl keyword` does not work against the native Lua
    // parser (it reports "keyword can't work with non-legacy parsers"), so the
    // value goes in through CompositorConfig, which is where every
    // pixel-affecting hl.config call in this shell goes (see the long note
    // there).
    function applyWindowBorderAccent() {
        if (!dynamicAccentEnabled)
            return;

        const active = colorHex(dynamicAccentColor).slice(1);
        const activeAlt = colorHex(dynamicAccentAltColor).slice(1);
        const inactive = colorHex(dynamicAccentNeutralColor).slice(1);
        CompositorConfig.apply("hl.config({ general = { col = { active_border = { colors = {\"rgba(" + active + "ee)\", \"rgba(" + activeAlt + "ee)\"}, angle = 45 }, inactive_border = \"rgba(" + inactive + "66)\" } } })");
    }

    function setDynamicAccentMode(mode) {
        if (!validDynamicAccentMode(mode))
            return;

        dynamicAccentMode = mode;
        if (dynamicAccentEnabled)
            sampleDynamicAccent(dynamicAccentWallpaperPath);
    }

    function setDynamicAccentBaseColor(value) {
        const normalized = normalizeHexColor(value);
        if (normalized.length === 0)
            return;

        const nextBaseColor = normalized.toUpperCase();
        if (dynamicAccentBaseColor === nextBaseColor)
            return;

        dynamicAccentBaseColor = nextBaseColor;
        if (dynamicAccentEnabled)
            sampleDynamicAccent(dynamicAccentWallpaperPath);
    }

    function sampleDynamicAccent(path) {
        if (!dynamicAccentEnabled)
            return;

        if (dynamicAccentProcess.running) {
            dynamicAccentStatus = "Sampling already running";
            return;
        }

        dynamicAccentStatus = "Sampling wallpaper";
        dynamicAccentProcess.exec(["/usr/bin/bash", "-lc", "\"$HOME/.config/quickshell/gaia-extract-accent.sh\" --base \"$1\" --mode \"$2\" \"$3\"", "_", dynamicAccentBaseColor, dynamicAccentMode, path || ""]);
    }

    function applyLastWallpaper() {
        if (lastWallpaperPath.length === 0 || lastWallpaperProcess.running)
            return;

        const transitionType = wallpaperTransitionType.length > 0 ? wallpaperTransitionType : "fade";
        const transitionDuration = Math.max(0, Math.min(5, Number(wallpaperTransitionDuration) || 0.7));
        const transitionFps = Math.max(15, Math.min(240, Number(wallpaperTransitionFps) || 60));
        // awww-daemon outlives the shell, so it gets its own scope: the unit's
        // KillMode would otherwise take the wallpaper down with every restart.
        lastWallpaperProcess.exec(["/usr/bin/bash", "-lc", "[ -f \"$1\" ] || exit 0; awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\" || (systemd-run --user --scope --collect --quiet --slice=app.slice awww-daemon >/dev/null 2>&1 & sleep 0.3; awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\")", "_", lastWallpaperPath, transitionType, String(transitionDuration), String(transitionFps)]);
    }

    // The login splash (splash/shell.qml) shows the stage it is told and covers
    // the screen until "finish". On a reload or restart no splash is running
    // and the calls do nothing.
    function splashCall(args) {
        Quickshell.execDetached(["/usr/bin/quickshell", "ipc", "-p", Quickshell.shellDir + "/splash", "call", "splash"].concat(args));
    }

    function releaseSplash() {
        splashCall(["finish"]);
    }

    // Nothing reports stages or "ready" outside a real login, so a preview
    // plays them itself.
    function previewSplash() {
        Quickshell.execDetached(["/usr/bin/bash", "-c", "QS_DISABLE_CRASH_HANDLER=1 /usr/bin/quickshell --no-duplicate -p \"$1\" & sleep 1; /usr/bin/quickshell ipc -p \"$1\" call splash stage shell; sleep 0.9; /usr/bin/quickshell ipc -p \"$1\" call splash stage wallpaper; sleep 0.8; /usr/bin/quickshell ipc -p \"$1\" call splash finish", "_", Quickshell.shellDir + "/splash"]);
    }

    function handleDynamicAccentOutput(exitCode, rawText) {
        let nextAccent = "";
        let nextAccentAlt = "";
        let nextTint = "";
        let nextSecondary = "";
        let nextTertiary = "";
        let nextNeutral = "";
        let nextSurface = "";
        let nextTone = "";
        let nextSource = "";
        let nextStatus = "";
        let nextError = "";

        for (const line of rawText.trim().split("\n")) {
            if (line.length === 0)
                continue;

            const parts = line.split("\t");
            const key = parts[0];
            const value = parts.length > 1 ? parts.slice(1).join("\t") : "";

            if (key === "accent" && value.match(/^#[0-9A-Fa-f]{6}$/))
                nextAccent = value;
            else if (key === "accentAlt" && value.match(/^#[0-9A-Fa-f]{6}$/))
                nextAccentAlt = value;
            else if (key === "tint" && value.match(/^#[0-9A-Fa-f]{6}$/))
                nextTint = value;
            else if (key === "secondary" && value.match(/^#[0-9A-Fa-f]{6}$/))
                nextSecondary = value;
            else if (key === "tertiary" && value.match(/^#[0-9A-Fa-f]{6}$/))
                nextTertiary = value;
            else if (key === "neutral" && value.match(/^#[0-9A-Fa-f]{6}$/))
                nextNeutral = value;
            else if (key === "surface" && value.match(/^#[0-9A-Fa-f]{6}$/))
                nextSurface = value;
            else if (key === "tone" && (value === "light" || value === "dark"))
                nextTone = value;
            else if (key === "source")
                nextSource = value;
            else if (key === "status")
                nextStatus = value;
            else if (key === "error")
                nextError = value;
        }

        if (exitCode === 0 && nextAccent.length > 0) {
            dynamicAccentColor = nextAccent;
            dynamicAccentAltColor = nextAccentAlt.length > 0 ? nextAccentAlt : nextAccent;
            dynamicAccentTintColor = nextTint.length > 0 ? nextTint : nextAccent;
            dynamicAccentSecondaryColor = nextSecondary.length > 0 ? nextSecondary : dynamicAccentAltColor;
            dynamicAccentTertiaryColor = nextTertiary.length > 0 ? nextTertiary : dynamicAccentSecondaryColor;
            dynamicAccentNeutralColor = nextNeutral.length > 0 ? nextNeutral : dynamicAccentNeutralColor;
            dynamicAccentSurfaceColor = nextSurface.length > 0 ? nextSurface : dynamicAccentSurfaceColor;
            dynamicAccentWallpaperTone = nextTone.length > 0 ? nextTone : dynamicAccentWallpaperTone;
            if (nextSource.length > 0)
                dynamicAccentWallpaperPath = nextSource;
            dynamicAccentStatus = nextStatus.length > 0 ? nextStatus : "Sampled wallpaper";
            applyWindowBorderAccent();
            return;
        }

        dynamicAccentStatus = nextError.length > 0 ? nextError : "Sampling failed";
    }

    // Must stay the FIRST object child of the root. Quickshell 0.3.1 hands a
    // reloaded object its previous instance by position among its siblings
    // (reloadableId does not rescue a shifted position - measured), so anything
    // declared above this would cost a held session lock its state on the next
    // reload and leave the compositor on its "lockscreen app died" page.
    LockScreen {
        id: lockScreen
        pluginAvailable: workspaceCamera.pluginAvailable

        backgroundColor: theme.backgroundLevelAColor
        borderColor: theme.borderColor
        softBorderColor: theme.softBorderColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        accentTintColor: theme.accentTintColor
        warningColor: theme.warningColor
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
        lastWallpaperPath: root.lastWallpaperPath
        batteryPercentage: root.systemBatteryPercentage
        batteryPresent: root.systemBatteryPresent
        batteryCharging: root.systemBatteryCharging
        batteryTimeText: root.systemBatteryTimeText
        onEnglishInputFocusChanged: function(focused) { root.setQuickshellInputFocused(focused); }
    }

    FileView {
        id: preferencesFile

        path: Quickshell.stateDir + "/settings.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }

    QtObject {
        id: batteryWarningState

        property bool warnedAt15: false
        property bool warnedAt5: false
    }

    Timer {
        id: batteryWarningTimer

        interval: 250
        running: true
        repeat: false
        onTriggered: root.evaluateBatteryWarnings()
    }

    Timer {
        id: volumeOsdInitTimer

        interval: 900
        running: true
        repeat: false
        onTriggered: {
            root.captureVolumeState(false);
            root.volumeOsdReady = true;
        }
    }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    Connections {
        target: Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio ? Pipewire.defaultAudioSink.audio : null

        function onVolumesChanged() {
            root.captureVolumeState(root.volumeOsdReady);
        }

        function onMutedChanged() {
            root.captureVolumeState(root.volumeOsdReady);
        }
    }

    // Covers the case where the new sink's level happens to match the old
    // one's, so binding it reports nothing for the handler above to react to.
    // Long enough for the node to bind - the OSD is a report about the device
    // that was just plugged in, so it is worth waiting for a real value.
    Timer {
        id: sinkSwitchTimer

        interval: 600
        repeat: false
        onTriggered: root.captureVolumeState(true)
    }

    Connections {
        target: Pipewire

        // Switching output device is itself a volume change - connecting
        // earbuds hands playback to a sink carrying its own level, which is
        // exactly when that level is worth showing. Only the very first
        // resolution at startup stays silent; clearing volumeOsdReady on every
        // switch (as this used to) suppressed the OSD for the whole device
        // change instead. observedVolume is reset so the new sink's first
        // report counts as a change even when the number is unchanged.
        function onDefaultAudioSinkChanged() {
            root.observedVolume = -1;
            if (!root.volumeOsdReady) {
                volumeOsdInitTimer.restart();
                return;
            }
            sinkSwitchTimer.restart();
        }
    }

    Connections {
        target: SystemMetrics

        function onBrightnessChanged() {
            root.captureBrightnessState();
        }
    }

    Instantiator {
        model: Bluetooth.devices

        delegate: Scope {
            id: bluetoothDeviceWatcher

            required property var modelData
            property bool initialized: false
            property bool lastConnected: false
            readonly property var device: modelData

            Component.onCompleted: {
                lastConnected = device.connected;
                initialized = true;
            }

            Connections {
                target: bluetoothDeviceWatcher.device

                function onConnectedChanged() {
                    if (!bluetoothDeviceWatcher.initialized)
                        return;

                    const connected = bluetoothDeviceWatcher.device.connected;
                    if (connected === bluetoothDeviceWatcher.lastConnected)
                        return;

                    bluetoothDeviceWatcher.lastConnected = connected;
                    root.sendBluetoothConnectionNotification(bluetoothDeviceWatcher.device, connected);
                }
            }
        }
    }

    Timer {
        id: preferencesSaveTimer

        interval: 160
        repeat: false
        onTriggered: root.savePreferences()
    }

    Process {
        id: dynamicAccentProcess

        onExited: function(exitCode, exitStatus) {
            root.handleDynamicAccentOutput(exitCode, dynamicAccentStdout.text + "\n" + dynamicAccentStderr.text);
        }

        stdout: StdioCollector {
            id: dynamicAccentStdout
        }

        stderr: StdioCollector {
            id: dynamicAccentStderr
        }
    }

    Process {
        id: lastWallpaperProcess

        onExited: root.releaseSplash()
    }

    Process {
        id: lidActionProcess
    }

    Process {
        id: dpmsProcess

        onExited: root.applyDpms()
    }

    // The lock this action was waiting for was never confirmed (hyprlock
    // took over, or the request was refused). It is dropped rather than run
    // on an unlocked session.
    Timer {
        id: postLockTimeout

        interval: 4000
        onTriggered: {
            if (root.postLockAction === "")
                return;
            const action = root.postLockAction;
            root.postLockAction = "";
            console.log("[Lock] dropped post-lock action " + action + ": lock not confirmed");
            if (action === "suspend")
                Quickshell.execDetached(["/usr/bin/notify-send", "-u", "normal", "-a", "Quickshell", "-i", "dialog-warning",
                    "Sleep cancelled", "The session lock was not confirmed, so the computer was not put to sleep."]);
        }
    }

    // The inhibitor lasts only as long as this process, so a dead shell falls
    // back to logind suspending on lid close (and hypridle locking first).
    // setpriv takes the placeholder down with systemd-inhibit even on SIGKILL.
    Process {
        id: lidInhibitProcess

        command: ["/usr/bin/systemd-inhibit", "--what=handle-lid-switch", "--who=Quickshell",
            "--why=Lid close is handled by the shell", "--mode=block",
            "/usr/bin/setpriv", "--pdeathsig", "TERM", "/usr/bin/sleep", "infinity"]
        onExited: lidInhibitRetryTimer.restart()
    }

    Timer {
        id: lidInhibitRetryTimer

        interval: 5000
        onTriggered: root.syncLidInhibitor()
    }

    // Read again on every lid-open, so a changed logind.conf is picked up
    // without restarting the shell.
    Process {
        id: logindLidProcess

        command: ["/usr/bin/busctl", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1",
            "org.freedesktop.login1.Manager", "HandleLidSwitch", "HandleLidSwitchExternalPower"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.logindSuspendsOnLid = text.indexOf('"') !== -1 && text.indexOf('"ignore"') === -1
        }
    }

    Process {
        id: fcitxToggleProcess

        onExited: function(exitCode) {
            if (exitCode === 0)
                settingsToast.showInputMethod(fcitxToggleStdout.text);
            if (root.englishInputCheckPending)
                englishInputRetryTimer.restart();
        }

        stdout: StdioCollector {
            id: fcitxToggleStdout
            waitForEnd: true
        }
    }

    Process {
        id: fcitxEnsureEnglishProcess

        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.englishInputRetryCount = 0;
                if (fcitxEnsureEnglishStdout.text.trim() === "changed")
                    settingsToast.showAutomaticInputMethod("keyboard-us");
            } else if (root.englishInputRetryCount < 2) {
                // fcitx5 can drop the request while the launcher surface is
                // still taking keyboard focus, so a failure is worth retrying.
                root.englishInputRetryCount += 1;
                englishInputRetryTimer.restart();
                return;
            } else {
                root.englishInputRetryCount = 0;
            }

            if (root.englishInputCheckPending)
                englishInputRetryTimer.restart();
        }

        stdout: StdioCollector {
            id: fcitxEnsureEnglishStdout
            waitForEnd: true
        }
    }

    Timer {
        id: englishInputRetryTimer

        interval: 80
        repeat: false
        onTriggered: root.ensureEnglishInput()
    }

    Process {
        id: brightnessProcess

        onExited: function(exitCode) {
            const percentage = Number(brightnessStdout.text.trim());
            if (exitCode === 0 && isFinite(percentage))
                root.reportBrightness(percentage / 100);
        }

        stdout: StdioCollector {
            id: brightnessStdout
            waitForEnd: true
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "brightness-up"
        description: "Increase brightness and show settings OSD"
        onPressed: {
            if (!brightnessProcess.running)
                brightnessProcess.exec(["/home/hyprhyunwoo/.local/bin/brightness-step", "up"]);
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "brightness-down"
        description: "Decrease brightness and show settings OSD"
        onPressed: {
            if (!brightnessProcess.running)
                brightnessProcess.exec(["/home/hyprhyunwoo/.local/bin/brightness-step", "down"]);
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "input-method-toggle"
        description: "Toggle input method and show language OSD"
        onPressed: {
            if (!fcitxToggleProcess.running && !fcitxEnsureEnglishProcess.running)
                fcitxToggleProcess.exec(["/usr/bin/bash", "-lc", "fcitx5-remote -t >/dev/null 2>&1 && fcitx5-remote -n"]);
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "settings"
        description: "Toggle settings popup"
        onPressed: root.toggleSettings()
    }

    GlobalShortcut {
        appid: "quickshell"
        // Name kept so the existing Hyprland bind (quickshell:workspace-manager)
        // and keybinding settings keep working.
        name: "workspace-manager"
        description: "Toggle workspace overview"
        onPressed: root.toggleWorkspaceCamera()
    }

    // SUPER+digit while the overview is mapped: keybindings.lua dispatches
    // these instead of switching the real workspace.
    Variants {
        model: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]

        GlobalShortcut {
            required property var modelData
            appid: "quickshell"
            name: "overview-workspace-" + modelData
            description: "Select workspace " + modelData + " in the overview"
            onPressed: workspaceCamera.selectWorkspace(modelData)
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "launcher"
        description: "Toggle the control center's Launch tab"
        onPressed: {
            root.closeOverlaysExcept("control-center");
            centerBar.toggleControlCenterTab("launch", "");
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "wallpaper"
        description: "Toggle floating wallpaper deck"
        onPressed: root.toggleWallpaperPicker()
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "clipboard-history"
        description: "Toggle clipboard history"
        onPressed: root.toggleClipboardTab()
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "power-launchpad"
        description: "Toggle power menu"
        onPressed: root.togglePowerLaunchpad()
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "notifications"
        description: "Toggle the control center's Notifications tab"
        onPressed: {
            root.closeOverlaysExcept("control-center");
            centerBar.toggleControlCenterTab("notifications", "");
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "network-tab"
        description: "Toggle the control center's Wi-Fi tab"
        onPressed: {
            root.closeOverlaysExcept("control-center");
            centerBar.toggleControlCenterTab("connectivity", "wifi");
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "bluetooth-tab"
        description: "Toggle the control center's Bluetooth tab"
        onPressed: {
            root.closeOverlaysExcept("control-center");
            centerBar.toggleControlCenterTab("connectivity", "bluetooth");
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "volume-tab"
        description: "Toggle the control center's Volume tab"
        onPressed: {
            root.closeOverlaysExcept("control-center");
            centerBar.toggleControlCenterTab("volume", "");
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "control-center"
        description: "Toggle the control center (CenterBar expansion)"
        onPressed: {
            root.closeOverlaysExcept("control-center");
            centerBar.toggleControlCenter();
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "fingerprint-prompt-demo"
        description: "Play a canned fingerprint prompt sequence"
        onPressed: {
            const scripts = ["match", "mismatch", "timeout", "unknown"];
            FingerprintPromptService.demo(scripts[root.fingerprintPromptDemoIndex]);
            root.fingerprintPromptDemoIndex = (root.fingerprintPromptDemoIndex + 1) % scripts.length;
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "hide-notification-popups"
        description: "Hide current and queued notification popups"
        onPressed: notificationToast.hideAll()
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "lock-screen"
        description: "Lock the session"
        // Fast path only: keybindings.lua binds scripts/session-lock.sh to
        // the same key, and that is what supervises the lock.
        onPressed: root.triggerLockScreen("shortcut")
    }

    // The way in for locking from outside the process. scripts/session-lock.sh
    // calls engage until it reads "secure" and starts hyprlock if it never does.
    IpcHandler {
        target: "lock"

        function engage(reason: string): string {
            root.triggerLockScreen(/^[a-z-]{1,24}$/.test(reason) ? reason : "external");
            return lockScreen.brokerState;
        }

        function status(): string {
            return lockScreen.brokerState;
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "lock-preview"
        description: "Toggle lock screen preview (no real lock)"
        onPressed: {
            if (lockScreen.lockState === "idle") {
                root.closeOverlaysExcept("");
                lockPreview.toggle();
            }
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "lid-close"
        description: "React to the laptop lid closing per lidCloseAction"
        onPressed: {
            console.log("[Lid] closed action=" + root.lidCloseAction + " lock=" + lockScreen.brokerState);
            switch (root.lidCloseAction) {
            case "none":
                break;
            case "lock":
                root.requestLock("lid");
                break;
            case "lock-display-off":
                root.requestLock("lid");
                root.runAfterLock("display-off");
                break;
            case "lock-suspend":
                root.requestLock("lid");
                if (!root.logindSuspendsOnLid)
                    root.runAfterLock("suspend");
                break;
            }
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "lid-open"
        description: "React to the laptop lid opening per lidCloseAction"
        onPressed: {
            console.log("[Lid] opened action=" + root.lidCloseAction + " lock=" + lockScreen.brokerState + " pending=" + root.postLockAction);
            if (!logindLidProcess.running)
                logindLidProcess.running = true;
            if (root.lidCloseAction === "lock-display-off") {
                if (root.postLockAction === "display-off")
                    root.postLockAction = "";
                root.setDpms(true);
            }
        }
    }

    AppTheme {
        id: theme

        selectedTheme: root.selectedTheme
        dynamicAccentEnabled: root.dynamicAccentEnabled
        dynamicAccentColor: root.dynamicAccentColor
        dynamicAccentAltColor: root.dynamicAccentAltColor
        dynamicAccentTintColor: root.dynamicAccentTintColor
        dynamicAccentSecondaryColor: root.dynamicAccentSecondaryColor
        dynamicAccentTertiaryColor: root.dynamicAccentTertiaryColor
        dynamicAccentNeutralColor: root.dynamicAccentNeutralColor
        dynamicAccentSurfaceColor: root.dynamicAccentSurfaceColor
        dynamicAccentWallpaperTone: root.dynamicAccentWallpaperTone
    }

    PanelWindow {
        id: center

        // Pinned to the expanded (max) height instead of tracking
        // centerBar.height, which animates between barHeight and
        // expandedHeight on open/close. A PanelWindow that resizes mid
        // animation makes the compositor stretch the previous frame's
        // buffer to the new surface size until the next frame lands, so
        // every child (media disc, icons, dividers) visibly squashes
        // vertically for the whole transition. Sizing the surface once and
        // animating centerBar's Rectangle *inside* it keeps the buffer's
        // aspect ratio correct throughout (verified 2026-08-13: temporarily
        // slowing durBarResize to 1600ms and grim-capturing mid-animation
        // frames showed the vinyl disc squash with a height-tracking
        // implicitHeight and stay circular with this constant one).
        // Constant, but sized past expandedHeight by exactly what the
        // expansion's overshoot reaches - otherwise the surface clips the
        // settle at the peak and the bar's bottom edge squares off for a
        // few frames. Safe against the screen cap: expandedHeight already
        // leaves space5*2 of room and the overshoot is ~2% of the travel.
        implicitHeight: centerBar.expandedHeight + Math.ceil((centerBar.expandedHeight - Tokens.barHeight) * Tokens.overshootBarPeak)
        // Layer-shell exclusive zone would otherwise auto-track the window's
        // own height (Auto mode) and push every other window down whenever
        // the control center expands. Pin it to the collapsed bar height so
        // expanding never reflows the desktop.
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: Tokens.barHeight
        // The collapsed bar must not steal keyboard focus from windows.
        // OnDemand only hands over the keyboard on a click, which is enough
        // for the Wi-Fi password field but leaves a shortcut-opened Launch
        // tab with a focused search field and no keys reaching it - so that
        // tab alone takes the keyboard outright. The power strip also takes
        // it exclusively because its selection and confirmation use keys.
        WlrLayershell.keyboardFocus: centerBar.powerMenuOpen ? WlrKeyboardFocus.Exclusive
            : !centerBar.controlCenterOpen ? WlrKeyboardFocus.None
            : centerBar.activeTab === "launch" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
        color: "transparent"
        mask: Region {
            x: Math.round(centerBar.x)
            y: Math.round(centerBar.y)
            width: Math.round(centerBar.width)
            height: Math.round(centerBar.height)
            radius: centerBar.radius
        }
        HyprlandWindow.visibleMask: Region {
            x: Math.round(centerBar.x)
            y: Math.round(centerBar.y)
            width: Math.round(centerBar.width)
            height: Math.round(centerBar.height)
            radius: centerBar.radius
        }

        anchors {
            top: true
            left: true
            right: true
        }

        margins {
            top: Tokens.padRow
        }

        CenterBar {
            id: centerBar

            launcherDefaultTab: root.launcherDefaultTab
            onEnglishInputRequested: root.ensureEnglishInput()

            backgroundColor: theme.backgroundLevelAColor
            borderColor: theme.borderColor
            textColor: theme.textColor
            mutedTextColor: theme.mutedTextColor
            accentColor: theme.accentColor
            accentAltColor: theme.accentAltColor
            accentTintColor: theme.accentTintColor
            segmentColor: theme.segmentColor
            textFamily: theme.fontFamily
            monoFamily: theme.monoFamily
            titleFamily: theme.titleFamily
            textSize: theme.textSize
            barRadius: theme.barRadius
            warningColor: theme.warningColor
            softBorderColor: theme.softBorderColor
            cardColor: theme.cardColor
            activeFillColor: theme.activeFillColor
            offFillColor: theme.offFillColor
            secondaryAccentColor: theme.secondaryAccentColor
            tertiaryAccentColor: theme.tertiaryAccentColor
            batteryPercentage: root.systemBatteryPercentage
            batteryTimeText: root.systemBatteryTimeText
            batteryDurationText: root.systemBatteryDurationText
            batteryPresent: root.systemBatteryPresent
            batteryCharging: root.systemBatteryCharging
            networkStatusReady: ConnectivityService.ready
            wifiDisconnected: !ConnectivityService.wifiConnected
            vpnActive: ConnectivityService.vpnActive
            weatherAvailable: WeatherService.available
            weatherTemperatureText: WeatherService.temperatureText
            weatherSummary: WeatherService.summary
            weatherIconName: WeatherService.iconName()
            wifiEnabled: ConnectivityService.wifiEnabled
            wifiConnected: ConnectivityService.wifiConnected
            wifiStatusText: ConnectivityService.wifiStatusText
            bluetoothEnabled: BluetoothService.enabled
            bluetoothAvailable: BluetoothService.available
            bluetoothStatusText: BluetoothService.statusText
            bluetoothDevices: BluetoothService.devices
            maxExpandedWidth: center.screen ? center.screen.width - Tokens.space5 * 2 : Tokens.controlCenterWidth
            maxExpandedHeight: center.screen ? center.screen.height - Tokens.space5 * 2 : Tokens.controlCenterHeight
            // Bluetooth device list only populates on demand (unlike the
            // always-on 3s connectivity poll that keeps bluetoothEnabled/
            // bluetoothStatusText fresh), so kick a scan when the control
            // center's device count becomes visible.
            onControlCenterOpenChanged: {
                if (controlCenterOpen)
                    BluetoothService.refreshDevices();
            }
            onWifiToggleRequested: ConnectivityService.toggleWifi()
            onBluetoothToggleRequested: BluetoothService.toggleRadio()
            onPowerRequested: root.togglePowerLaunchpad()
            onPowerLockRequested: root.requestLock("power-menu")
            onPowerSleepRequested: {
                root.requestLock("sleep");
                root.runAfterLock("suspend");
            }
            onNotificationsRequested: {
                root.closeOverlaysExcept("control-center");
                centerBar.openControlCenterTab("notifications", "");
            }
            onEnglishInputFocusChanged: function(focused) { root.setQuickshellInputFocused(focused); }
            onControlCenterRequested: {
                if (settings.open)
                    settings.closeSettings();
                if (workspaceCamera.open)
                    workspaceCamera.closeToOriginal();
                if (centerBar.powerMenuOpen)
                    root.closePowerUi();

                centerBar.toggleControlCenter();
            }
        }

        // The strip holds the keyboard exclusively, so a click anywhere else
        // has to dismiss it - otherwise the pointer lands in a window that
        // cannot be typed into. The grab cannot start with the menu, though:
        // Hyprland clears one that arrives in the same turn as this layer's
        // switch to exclusive keyboard (measured: cleared after 3ms, which
        // closed the menu before it drew). It is armed once the surface
        // really has the keyboard, and a beat after that.
        readonly property bool powerMenuFocused: centerBar.powerMenuOpen && centerBar.Window.active
        property bool powerGrabArmed: false

        onPowerMenuFocusedChanged: {
            if (powerMenuFocused) {
                powerGrabTimer.restart();
            } else {
                powerGrabTimer.stop();
                powerGrabArmed = false;
            }
        }

        Timer {
            id: powerGrabTimer

            interval: 50
            onTriggered: center.powerGrabArmed = true
        }

        HyprlandFocusGrab {
            active: center.powerGrabArmed
            windows: [center]
            onCleared: centerBar.closePowerMenu()
        }
    }

    Settings {
        id: settings

        onWallpaperPickerRequested: root.toggleWallpaperPicker()

        anchorWindow: center
        backgroundColor: theme.backgroundLevelAColor
        backgroundColorAlt: theme.backgroundLevelBColor
        borderColor: theme.borderColor
        softBorderColor: theme.softBorderColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        accentAltColor: theme.accentAltColor
        cardColor: theme.cardColor
        mutedCardColor: theme.mutedCardColor
        activeFillColor: theme.activeFillColor
        offFillColor: theme.offFillColor
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
        monoFamily: theme.monoFamily
        iconFamily: theme.iconFamily
        textSize: theme.textSize
        barRadius: theme.barRadius
        selectedTheme: root.selectedTheme
        dynamicAccentEnabled: root.dynamicAccentEnabled
        dynamicAccentMode: root.dynamicAccentMode
        dynamicAccentColor: root.dynamicAccentColor
        dynamicAccentAltColor: root.dynamicAccentAltColor
        dynamicAccentSecondaryColor: root.dynamicAccentSecondaryColor
        dynamicAccentTertiaryColor: root.dynamicAccentTertiaryColor
        dynamicAccentNeutralColor: root.dynamicAccentNeutralColor
        dynamicAccentSurfaceColor: root.dynamicAccentSurfaceColor
        dynamicAccentBaseColor: root.dynamicAccentBaseColor
        dynamicAccentWallpaperTone: root.dynamicAccentWallpaperTone
        dynamicAccentStatus: root.dynamicAccentStatus
        dynamicAccentWallpaperPath: root.dynamicAccentWallpaperPath
        wallpaperTransitionType: root.wallpaperTransitionType
        wallpaperTransitionDuration: root.wallpaperTransitionDuration
        wallpaperTransitionFps: root.wallpaperTransitionFps
        blurStrength: root.blurStrength
        launcherDefaultTab: root.launcherDefaultTab
        workspaceTileSwapEnabled: root.workspaceTileSwapEnabled
        workspaceWindowDragEnabled: root.workspaceWindowDragEnabled
        tileSwapTargetMode: root.tileSwapTargetMode
        motionLevel: root.motionLevel
        barResizeDuration: root.barResizeDuration
        modalEnterDuration: root.modalEnterDuration
        hyprlandCursorNoWarps: root.hyprlandCursorNoWarps
        autoLockEnabled: root.autoLockEnabled
        autoLockTimeout: root.autoLockTimeout
        lidCloseAction: root.lidCloseAction
        presenceLockEnabled: root.presenceLockEnabled
        presenceLockDevice: root.presenceLockDevice
        presenceLockBleEnabled: root.presenceLockBleEnabled
        presenceLockBleThreshold: root.presenceLockBleThreshold
        cursorSize: root.cursorSize
        weatherVideoEnabled: root.weatherVideoEnabled
        weatherVideoModes: root.weatherVideoModes
        weatherVideoPaths: root.weatherVideoPaths
        selectedSettingsTab: root.selectedSettingsTab
        expandedWeatherVideoKind: root.expandedWeatherVideoKind
        onThemeSelected: function(themeName) {
            root.selectedTheme = themeName;
        }
        onDynamicAccentSelected: function(enabled) {
            root.setDynamicAccentEnabled(enabled);
        }
        onDynamicAccentResampleRequested: function() {
            root.sampleDynamicAccent(root.dynamicAccentWallpaperPath);
        }
        onDynamicAccentModeSelected: function(mode) {
            root.setDynamicAccentMode(mode);
        }
        onDynamicAccentBaseColorSelected: function(colorValue) {
            root.setDynamicAccentBaseColor(colorValue);
        }
        onWallpaperTransitionTypeSelected: function(transitionType) {
            root.setWallpaperTransitionType(transitionType);
        }
        onWallpaperTransitionDurationSelected: function(duration) {
            root.setWallpaperTransitionDuration(duration);
        }
        onWallpaperTransitionFpsSelected: function(fps) {
            root.setWallpaperTransitionFps(fps);
        }
        onBlurStrengthSelected: function(strength) {
            root.blurStrength = root.clamp(strength, 0, 100);
        }
        onLauncherDefaultTabSelected: function(tab) {
            root.launcherDefaultTab = root.clamp(tab, 0, 1);
        }
        onWorkspaceTileSwapSelected: function(enabled) {
            root.workspaceTileSwapEnabled = enabled;
        }
        onWorkspaceWindowDragSelected: function(enabled) {
            root.workspaceWindowDragEnabled = enabled;
        }
        onTileSwapTargetModeSelected: function(mode) {
            root.tileSwapTargetMode = mode;
        }
        onMotionLevelSelected: function(level) {
            root.motionLevel = level;
        }
        onBarResizeDurationSelected: function(duration) {
            root.barResizeDuration = root.clamp(duration, 0, 400);
        }
        onModalEnterDurationSelected: function(duration) {
            root.modalEnterDuration = root.clamp(duration, 0, 400);
        }
        onHyprlandCursorNoWarpsSelected: function(enabled) {
            root.hyprlandCursorNoWarps = enabled;
        }
        onAutoLockEnabledSelected: function(enabled) {
            root.autoLockEnabled = enabled;
        }
        onAutoLockTimeoutSelected: function(seconds) {
            if (root.validAutoLockTimeout(seconds))
                root.autoLockTimeout = seconds;
        }
        onLidCloseActionSelected: function(action) {
            if (root.validLidCloseAction(action))
                root.lidCloseAction = action;
        }
        onPresenceLockEnabledSelected: function(enabled) {
            root.presenceLockEnabled = enabled;
        }
        onPresenceLockDeviceSelected: function(address) {
            const normalized = address.toUpperCase();
            if (normalized === "" || /^([0-9A-F]{2}:){5}[0-9A-F]{2}$/.test(normalized))
                root.presenceLockDevice = normalized;
        }
        onPresenceLockBleEnabledSelected: function(enabled) {
            root.presenceLockBleEnabled = enabled;
        }
        onPresenceLockBleThresholdSelected: function(threshold) {
            root.presenceLockBleThreshold = root.clamp(Math.round(threshold), -100, -20);
        }
        onCursorSizeSelected: function(size) {
            root.cursorSize = root.clamp(Math.round(size / 2) * 2, 16, 48);
        }
        onSplashPreviewRequested: root.previewSplash()
        onWeatherVideoEnabledSelected: function(enabled) {
            root.weatherVideoEnabled = enabled;
        }
        onWeatherVideoModeSelected: function(kind, mode) {
            root.setWeatherVideoMode(kind, mode);
        }
        onWeatherVideoPathSelected: function(kind, path) {
            root.setWeatherVideoPath(kind, path);
        }
        onSettingsStateChanged: function(tab, expandedKind) {
            root.selectedSettingsTab = root.clamp(tab, 0, 5);
            root.expandedWeatherVideoKind = expandedKind;
        }
        onEnglishInputFocusChanged: function(focused) { root.setQuickshellInputFocused(focused); }
    }

    // The weather video settings live in Settings but are read by
    // WeatherService.videoSource(), so they are pushed across here rather than
    // threaded through whichever surface happens to draw the video.
    Binding {
        target: WeatherService
        property: "videoEnabled"
        value: root.weatherVideoEnabled
    }

    Binding {
        target: WeatherService
        property: "videoModes"
        value: root.weatherVideoModes
    }

    Binding {
        target: WeatherService
        property: "videoPaths"
        value: root.weatherVideoPaths
    }

    Binding {
        target: PresenceLockService
        property: "enabled"
        value: root.presenceLockEnabled
    }

    Binding {
        target: FingerprintPromptService
        property: "suppressed"
        value: lockScreen.lockState !== "idle"
    }

    Binding {
        target: PresenceLockService
        property: "deviceAddress"
        value: root.presenceLockDevice
    }

    Binding {
        target: PresenceLockService
        property: "bleEnabled"
        value: root.presenceLockBleEnabled
    }

    Binding {
        target: PresenceLockService
        property: "bleThreshold"
        value: root.presenceLockBleThreshold
    }

    Connections {
        target: PresenceLockService

        function onAway(cause) {
            console.log("[PresenceLock] away cause=" + cause);
            root.requestLock("presence");
        }
    }

    // Wallpaper transitions and the accent sampling mode are Settings state,
    // but WallpaperService is what runs awww and the palette preview.
    Binding {
        target: WallpaperService
        property: "accentMode"
        value: root.dynamicAccentMode
    }

    Binding {
        target: WallpaperService
        property: "accentBaseColor"
        value: root.dynamicAccentBaseColor
    }

    Binding {
        target: WallpaperService
        property: "transitionType"
        value: root.wallpaperTransitionType
    }

    Binding {
        target: WallpaperService
        property: "transitionDuration"
        value: root.wallpaperTransitionDuration
    }

    Binding {
        target: WallpaperService
        property: "transitionFps"
        value: root.wallpaperTransitionFps
    }

    // Favourites are bound in but never written back directly - the service
    // asks with favoritesEdited and this file owns the settings file.
    Binding {
        target: WallpaperService
        property: "favorites"
        value: root.favoriteWallpapers
    }

    Binding {
        target: WallpaperService
        property: "recent"
        value: root.recentWallpapers
    }

    Binding {
        target: WallpaperService
        property: "collections"
        value: root.wallpaperCollections
    }

    Process {
        id: windowBorderProcess
    }

    Connections {
        function onApplied(path) {
            root.lastWallpaperPath = path;
            root.dynamicAccentWallpaperPath = path;
            root.sampleDynamicAccent(path);
            root.sendWallpaperChangedNotification(path);
        }

        function onFavoritesEdited(paths) {
            root.setFavoriteWallpapers(paths);
        }

        function onRecentEdited(paths) {
            root.recentWallpapers = paths;
        }

        function onCollectionsEdited(value) {
            root.wallpaperCollections = value;
        }

        // `dir` and `viewMode` are driven by the browser itself, so they are
        // mirrored out for persistence rather than bound in (a Binding would
        // fight loadDir()). The restore side lives in the settings loader.
        function onDirChanged() {
            root.sidePanelWallpaperDir = WallpaperService.dir;
        }

        function onViewModeChanged() {
            root.sidePanelWallpaperViewMode = WallpaperService.viewMode;
        }

        target: WallpaperService
    }

    Connections {
        function onNotificationReceived(notification) {
            if (NotificationService.doNotDisturb)
                return ;

            notificationToast.enqueue(notification);
        }

        function onDoNotDisturbChanged() {
            root.doNotDisturb = NotificationService.doNotDisturb;
        }

        function onNotificationClosed(id) {
            notificationToast.removeNotification(id);
        }

        target: NotificationService
    }

    Connections {
        function onEnabledChanged() {
            root.nightLightEnabled = NightLightService.enabled;
        }

        target: NightLightService
    }

    Connections {
        function onModeChanged() {
            root.playerTargetMode = PlayerTargetService.mode;
        }

        target: PlayerTargetService
    }

    NotificationToast {
        id: notificationToast

        anchorWindow: center
        notifications: NotificationService.tracked
        suppressed: NotificationService.doNotDisturb
        backgroundColor: theme.backgroundLevelAColor
        backgroundColorAlt: theme.backgroundLevelBColor
        borderColor: theme.borderColor
        softBorderColor: theme.softBorderColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        infoIconColor: theme.secondaryAccentColor
        activeFillColor: theme.activeFillColor
        cardColor: theme.cardColor
        mutedCardColor: theme.mutedCardColor
        warningColor: theme.warningColor
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
        textSize: theme.textSize
        barRadius: theme.barRadius
    }

    SettingsToast {
        id: settingsToast

        anchorWindow: center
        systemNotificationVisible: notificationToast.toastVisible
        systemNotificationHeight: notificationToast.visualCardHeight
        backgroundColor: theme.backgroundLevelAColor
        borderColor: theme.borderColor
        softBorderColor: theme.softBorderColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        activeFillColor: theme.activeFillColor
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
        textSize: theme.textSize
        barRadius: theme.barRadius
    }

    WorkspaceController {
        id: workspaceController

        active: workspaceCamera.open
        screen: center.screen
        tileSwapEnabled: root.workspaceTileSwapEnabled
        tileSwapTargetMode: root.tileSwapTargetMode
    }

    WorkspaceCamera {
        id: workspaceCamera
        // A shell that died or reloaded with the overview up leaves the
        // qscamera plugin's camera active with nothing to close it. Detection
        // completes once per shell start, so this resets a stale camera.
        onPluginAvailableChanged: {
            if (pluginAvailable && !open)
                sendPluginCommand("close", 0, 0);
        }
        // The overview's single-letter keys never arrive while Hangul is composing.
        onOpenChanged: {
            if (open)
                root.ensureEnglishInput();
        }
        controller: workspaceController
        windowDragEnabled: root.workspaceWindowDragEnabled
        wallpaperPath: root.lastWallpaperPath
        backgroundColor: theme.backgroundLevelAColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        accentAltColor: theme.accentAltColor
        monoFamily: theme.monoFamily
    }

    WorkspaceCameraStrip {
        camera: workspaceCamera
    }

    WorkspaceCameraBackdrop {
        camera: workspaceCamera
    }

    Connections {
        target: lockScreen

        function onLockStateChanged() {
            if (lockScreen.lockState === "idle") {
                root.postLockAction = "";
                PresenceLockService.reconnectIfLost();
            }
        }

        function onUnlockedAfterFailures(count, lockedAt) {
            root.sendFailedUnlockNotification(count, lockedAt);
        }

        function onBrokerStateChanged() {
            root.consumePostLockAction();
        }
    }

    WallpaperPicker {
        id: wallpaperPicker

        screen: center.screen

        backgroundColor: theme.backgroundLevelAColor
        cardColor: theme.backgroundLevelBColor
        borderColor: theme.borderColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
        currentPath: root.lastWallpaperPath
        onEnglishInputFocusChanged: function(focused) { root.setQuickshellInputFocused(focused); }
    }

    LockPreview {
        id: lockPreview
        source: lockScreen
        onEnglishInputFocusChanged: function(focused) { root.setQuickshellInputFocused(focused); }
    }

}

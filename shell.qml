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
    property int workspacePreviewScale: 100
    property int workspaceCanvasOpacity: 22
    property int workspaceIconSize: 34
    property int launcherDefaultTab: 0
    property bool workspaceTileSwapEnabled: true
    property bool closeWorkspaceManagerOnSwitch: true
    property bool workspaceWindowDragEnabled: true
    property string tileSwapTargetMode: "overlap"
    property string motionLevel: "standard"
    // 0 = auto (follow the motionLevel-derived default); >0 = explicit
    // override in ms from the Compositor tab's speed sliders. See
    // effectiveBarResizeDuration/effectiveModalEnterDuration below.
    property int barResizeDuration: 0
    property int modalEnterDuration: 0
    property bool hyprlandCursorNoWarps: true
    property string lidCloseAction: "suspend"
    // Set right before lockScreen.engage() when the lid-close action is
    // "lock-suspend"; consumed by the lockEngagedThisCycle Connections below
    // once the session lock has actually engaged (not just requested).
    property bool lidSuspendPending: false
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
        powerLaunchpad.cancelPendingPowerAction();
        powerLaunchpad.closeLaunchpad();
        powerConfirmation.closeConfirmation();
    }

    // Shared by the "lock-screen" GlobalShortcut and the lid-close
    // "lock-suspend" action so both go through the exact same popup-closing
    // + engage() path.
    function triggerLockScreen(reason) {
        closeOverlaysExcept("");
        lockScreen.engage(reason || "shortcut");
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

        if (keep !== "workspaces" && workspaceManager.open)
            workspaceManager.closeManager();

        // "power" tears down only the confirmation dialog and leaves the
        // launchpad itself standing, so that toggling the launchpad closed
        // does not immediately reopen it.
        if (keep === "power") {
            if (powerLaunchpad.confirmationOpen || powerConfirmation.open)
                closePowerUi();
        } else if (powerLaunchpad.open || powerLaunchpad.confirmationOpen || powerConfirmation.open) {
            closePowerUi();
        }

        if (keep !== "control-center" && centerBar.controlCenterOpen)
            centerBar.closeControlCenter();

        if (keep !== "clipboard-history" && clipboardHistory.open)
            clipboardHistory.close();
    }

    function toggleSettings() {
        closeOverlaysExcept("settings");
        settings.toggle();
    }

    function toggleWallpaperPicker() {
        closeOverlaysExcept("wallpaper");
        wallpaperPicker.open = !wallpaperPicker.open;
    }

    function toggleWorkspaceManager() {
        closeOverlaysExcept("workspaces");
        workspaceManager.toggle();
    }

    function togglePowerLaunchpad() {
        closeOverlaysExcept("power");
        powerLaunchpad.toggle();
    }

    function toggleClipboardHistory() {
        closeOverlaysExcept("clipboard-history");
        clipboardHistory.toggle();
    }

    function suspendSystem() {
        if (!lidActionProcess.running)
            lidActionProcess.exec(["/usr/bin/systemctl", "suspend"]);
    }

    // Called right after triggerLockScreen() for the "lock-suspend" lid
    // action. lockScreen.lockState flips to "locked-welcome" synchronously
    // inside engage(), before the Wayland session lock is actually held —
    // lockEngagedThisCycle is the later, real signal (set in engageLock(),
    // after the desktop snapshot lands), so waiting on it instead of a
    // fixed Timer avoids racing the lock animation.
    function triggerLidSuspendAfterLock() {
        if (lockScreen.lockEngagedThisCycle)
            suspendSystem();
        else
            lidSuspendPending = true;
    }

    function setDpms(on) {
        if (!lidActionProcess.running)
            lidActionProcess.exec(["/usr/bin/hyprctl", "dispatch", "hl.dsp.dpms(\"" + (on ? "on" : "off") + "\")"]);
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
        return action === "suspend" || action === "lock-suspend" || action === "display-off" || action === "none";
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

            if (typeof data.workspacePreviewScale === "number")
                workspacePreviewScale = clamp(Math.round(data.workspacePreviewScale), 85, 120);

            if (typeof data.workspaceCanvasOpacity === "number")
                workspaceCanvasOpacity = clamp(Math.round(data.workspaceCanvasOpacity), 10, 45);

            if (typeof data.workspaceIconSize === "number")
                workspaceIconSize = clamp(Math.round(data.workspaceIconSize), 24, 44);

            if (typeof data.launcherDefaultTab === "number")
                launcherDefaultTab = clamp(Math.round(data.launcherDefaultTab), 0, 1);

            if (typeof data.workspaceTileSwapEnabled === "boolean")
                workspaceTileSwapEnabled = data.workspaceTileSwapEnabled;

            if (typeof data.closeWorkspaceManagerOnSwitch === "boolean")
                closeWorkspaceManagerOnSwitch = data.closeWorkspaceManagerOnSwitch;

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

            if (validLidCloseAction(data.lidCloseAction))
                lidCloseAction = data.lidCloseAction;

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
            "workspacePreviewScale": workspacePreviewScale,
            "workspaceCanvasOpacity": workspaceCanvasOpacity,
            "workspaceIconSize": workspaceIconSize,
            "launcherDefaultTab": launcherDefaultTab,
            "workspaceTileSwapEnabled": workspaceTileSwapEnabled,
            "closeWorkspaceManagerOnSwitch": closeWorkspaceManagerOnSwitch,
            "workspaceWindowDragEnabled": workspaceWindowDragEnabled,
            "tileSwapTargetMode": tileSwapTargetMode,
            "motionLevel": motionLevel,
            "barResizeDuration": barResizeDuration,
            "modalEnterDuration": modalEnterDuration,
            "hyprlandCursorNoWarps": hyprlandCursorNoWarps,
            "lidCloseAction": lidCloseAction,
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
    onWorkspacePreviewScaleChanged: queueSavePreferences()
    onWorkspaceCanvasOpacityChanged: queueSavePreferences()
    onWorkspaceIconSizeChanged: queueSavePreferences()
    onLauncherDefaultTabChanged: queueSavePreferences()
    onWorkspaceTileSwapEnabledChanged: queueSavePreferences()
    onCloseWorkspaceManagerOnSwitchChanged: queueSavePreferences()
    onWorkspaceWindowDragEnabledChanged: queueSavePreferences()
    onTileSwapTargetModeChanged: queueSavePreferences()
    // Tokens carries the motion scale for every overlay. Before this, only
    // WorkspaceManager derived durations from motionLevel; the power menu,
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
    onLidCloseActionChanged: queueSavePreferences()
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
        preferencesReady = true;
        savePreferences();
        Tokens.motionLevel = root.motionLevel;
        Tokens.durBarResize = root.effectiveBarResizeDuration();
        Tokens.durModalEnter = root.effectiveModalEnterDuration();
        settings.applyBlurStrength(root.blurStrength);
        settings.applyHyprlandCursorNoWarps(root.hyprlandCursorNoWarps);
        settings.applyCursorSize(root.cursorSize);
        root.applyLastWallpaper();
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
        lastWallpaperProcess.exec(["/usr/bin/bash", "-lc", "[ -f \"$1\" ] || exit 0; awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\" || (awww-daemon >/dev/null 2>&1 & sleep 0.3; awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\")", "_", lastWallpaperPath, transitionType, String(transitionDuration), String(transitionFps)]);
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
    }

    Process {
        id: lidActionProcess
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
        name: "workspace-manager"
        description: "Toggle workspace manager"
        onPressed: root.toggleWorkspaceManager()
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
        onPressed: root.toggleClipboardHistory()
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "power-launchpad"
        description: "Toggle power launchpad"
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
        name: "hide-notification-popups"
        description: "Hide current and queued notification popups"
        onPressed: notificationToast.hideAll()
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "lock-screen"
        description: "Lock the session"
        onPressed: root.triggerLockScreen("shortcut")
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
            switch (root.lidCloseAction) {
            case "none":
                break;
            case "display-off":
                root.setDpms(false);
                break;
            case "suspend":
                root.suspendSystem();
                break;
            case "lock-suspend":
                root.triggerLockScreen("lid");
                root.triggerLidSuspendAfterLock();
                break;
            }
        }
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "lid-open"
        description: "React to the laptop lid opening per lidCloseAction"
        onPressed: {
            if (root.lidCloseAction === "display-off")
                root.setDpms(true);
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
        // Enable keyboard interactivity only while expanded so the Wi-Fi
        // password field can receive keys; the collapsed bar must not steal
        // keyboard focus from windows.
        focusable: centerBar.controlCenterOpen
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

            backgroundColor: theme.backgroundLevelAColor
            borderColor: theme.borderColor
            textColor: theme.textColor
            mutedTextColor: theme.mutedTextColor
            accentColor: theme.accentColor
            accentTintColor: theme.accentTintColor
            segmentColor: theme.segmentColor
            textFamily: theme.fontFamily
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
            onClipboardRequested: root.toggleClipboardHistory()
            onNotificationsRequested: {
                root.closeOverlaysExcept("control-center");
                centerBar.openControlCenterTab("notifications", "");
            }
            onEnglishInputFocusChanged: function(focused) { root.setQuickshellInputFocused(focused); }
            onControlCenterRequested: {
                if (settings.open)
                    settings.closeSettings();
                if (workspaceManager.open)
                    workspaceManager.closeManager();
                if (powerLaunchpad.open || powerLaunchpad.confirmationOpen || powerConfirmation.open)
                    root.closePowerUi();

                centerBar.toggleControlCenter();
            }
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
        workspacePreviewScale: root.workspacePreviewScale
        workspaceCanvasOpacity: root.workspaceCanvasOpacity
        workspaceIconSize: root.workspaceIconSize
        launcherDefaultTab: root.launcherDefaultTab
        workspaceTileSwapEnabled: root.workspaceTileSwapEnabled
        closeWorkspaceManagerOnSwitch: root.closeWorkspaceManagerOnSwitch
        workspaceWindowDragEnabled: root.workspaceWindowDragEnabled
        tileSwapTargetMode: root.tileSwapTargetMode
        motionLevel: root.motionLevel
        barResizeDuration: root.barResizeDuration
        modalEnterDuration: root.modalEnterDuration
        hyprlandCursorNoWarps: root.hyprlandCursorNoWarps
        lidCloseAction: root.lidCloseAction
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
        onWorkspacePreviewScaleSelected: function(scale) {
            root.workspacePreviewScale = root.clamp(scale, 85, 120);
        }
        onWorkspaceCanvasOpacitySelected: function(opacity) {
            root.workspaceCanvasOpacity = root.clamp(opacity, 10, 45);
        }
        onWorkspaceIconSizeSelected: function(size) {
            root.workspaceIconSize = root.clamp(size, 24, 44);
        }
        onLauncherDefaultTabSelected: function(tab) {
            root.launcherDefaultTab = root.clamp(tab, 0, 1);
        }
        onWorkspaceTileSwapSelected: function(enabled) {
            root.workspaceTileSwapEnabled = enabled;
        }
        onCloseWorkspaceManagerOnSwitchSelected: function(enabled) {
            root.closeWorkspaceManagerOnSwitch = enabled;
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
        onLidCloseActionSelected: function(action) {
            if (root.validLidCloseAction(action))
                root.lidCloseAction = action;
        }
        onCursorSizeSelected: function(size) {
            root.cursorSize = root.clamp(Math.round(size / 2) * 2, 16, 48);
        }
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

    PowerLaunchpad {
        id: powerLaunchpad

        anchorWindow: center
        backgroundColor: theme.backgroundLevelAColor
        backgroundColorAlt: theme.backgroundLevelBColor
        borderColor: theme.borderColor
        softBorderColor: theme.softBorderColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        accentAltColor: theme.accentAltColor
        secondaryAccentColor: theme.secondaryAccentColor
        tertiaryAccentColor: theme.tertiaryAccentColor
        cardColor: theme.cardColor
        mutedCardColor: theme.mutedCardColor
        activeFillColor: theme.activeFillColor
        dangerColor: theme.warningColor
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
        textSize: theme.textSize
        barRadius: theme.barRadius
        onConfirmationRequested: function(item) {
            powerConfirmation.showConfirmation(item);
        }
        onLockRequested: root.triggerLockScreen("power-menu")
    }

    PowerConfirmation {
        id: powerConfirmation

        screen: center.screen
        anchorWindow: center
        backgroundColor: theme.backgroundLevelAColor
        backgroundColorAlt: theme.backgroundLevelBColor
        borderColor: theme.borderColor
        softBorderColor: theme.softBorderColor
        mutedCardColor: theme.mutedCardColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        dangerColor: theme.warningColor
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
        textSize: theme.textSize
        barRadius: theme.barRadius
        onConfirmed: function(item) {
            powerLaunchpad.runPowerAction(item);
        }
        onCancelled: powerLaunchpad.cancelPendingPowerAction()
    }

    ClipboardHistory {
        id: clipboardHistory

        anchorWindow: center
        backgroundColor: theme.backgroundLevelAColor
        backgroundColorAlt: theme.backgroundLevelBColor
        borderColor: theme.borderColor
        softBorderColor: theme.softBorderColor
        mutedCardColor: theme.mutedCardColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        dangerColor: theme.warningColor
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
    }

    WorkspaceManager {
        id: workspaceManager

        anchorWindow: center
        backgroundColor: theme.backgroundLevelAColor
        backgroundColorAlt: theme.backgroundLevelBColor
        borderColor: theme.borderColor
        softBorderColor: theme.softBorderColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        accentTintColor: theme.accentTintColor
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
        previewScalePercent: root.workspacePreviewScale
        previewCanvasOpacity: root.workspaceCanvasOpacity
        previewIconSize: root.workspaceIconSize
        defaultLauncherTab: root.launcherDefaultTab
        tileSwapEnabled: root.workspaceTileSwapEnabled
        closeOnWorkspaceSwitch: root.closeWorkspaceManagerOnSwitch
        windowDragEnabled: root.workspaceWindowDragEnabled
        tileSwapTargetMode: root.tileSwapTargetMode
        motionLevel: root.motionLevel
        onEnglishInputRequested: root.ensureEnglishInput()
    }

    Connections {
        target: lockScreen

        function onUnlockedAfterFailures(count, lockedAt) {
            root.sendFailedUnlockNotification(count, lockedAt);
        }

        function onLockEngagedThisCycleChanged() {
            if (root.lidSuspendPending && lockScreen.lockEngagedThisCycle) {
                root.lidSuspendPending = false;
                root.suspendSystem();
            }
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

    LockScreen {
        id: lockScreen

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

    LockPreview {
        id: lockPreview
        source: lockScreen
        onEnglishInputFocusChanged: function(focused) { root.setQuickshellInputFocused(focused); }
    }

}

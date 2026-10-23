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
    readonly property string colorScheme: Preferences.colorScheme
    readonly property string uiStyle: Preferences.uiStyle
    readonly property string effectiveColorScheme: colorScheme === "auto" ? (dynamicAccentWallpaperTone === "light" ? "light" : "dark") : colorScheme
    readonly property string dynamicAccentScheme: Preferences.dynamicAccentScheme
    property bool dynamicAccentResamplePending: false
    // With Dynamic Accent on, the theme follows the scheme the palette was sampled for, so a mode change
    // keeps the old palette until the new sample lands instead of flashing the static template.
    // A failed sample falls back to the chosen mode with the template colours.
    property bool dynamicAccentSampleFailed: false
    readonly property string themeColorScheme: dynamicAccentEnabled && !dynamicAccentSampleFailed && ["light", "dim", "dark"].indexOf(dynamicAccentScheme) >= 0 ? dynamicAccentScheme : effectiveColorScheme
    // Same hold for Classic/Liquid: the sampler tunes the surface and contrast for opaque or translucent panels.
    readonly property string themeUiStyle: dynamicAccentEnabled && !dynamicAccentSampleFailed && Preferences.dynamicAccentStyle !== uiStyle && dynamicAccentSampling ? Preferences.dynamicAccentStyle : uiStyle
    property bool dynamicAccentSampling: false
    // Wallpaper whose apply is waiting on its in-flight preview sample (see applyWallpaperAccent).
    property string accentAwaitingPreview: ""
    property bool splashWaitingForColors: false
    readonly property bool dynamicAccentEnabled: Preferences.dynamicAccentEnabled
    readonly property string dynamicAccentMode: Preferences.dynamicAccentMode
    readonly property color dynamicAccentColor: Preferences.dynamicAccentColor
    readonly property color dynamicAccentAltColor: Preferences.dynamicAccentAltColor
    // Same hue as dynamicAccentColor but desaturated toward neutral and
    // never contrast-boosted - see AppTheme.accentTintColor for which UI
    // spots use this instead of the vivid accent.
    readonly property color dynamicAccentTintColor: Preferences.dynamicAccentTintColor
    readonly property color dynamicAccentSecondaryColor: Preferences.dynamicAccentSecondaryColor
    readonly property color dynamicAccentTertiaryColor: Preferences.dynamicAccentTertiaryColor
    readonly property color dynamicAccentNeutralColor: Preferences.dynamicAccentNeutralColor
    readonly property color dynamicAccentSurfaceColor: Preferences.dynamicAccentSurfaceColor
    readonly property string dynamicAccentBaseColor: Preferences.dynamicAccentBaseColor
    property string dynamicAccentResolvedBaseColor: ""
    readonly property var dynamicAccentBlurParams: Preferences.dynamicAccentBlurParams
    readonly property string dynamicAccentWallpaperTone: Preferences.dynamicAccentWallpaperTone
    property string dynamicAccentStatus: "Manual"
    readonly property string dynamicAccentWallpaperPath: Preferences.dynamicAccentWallpaperPath
    readonly property string lastWallpaperPath: Preferences.lastWallpaperPath
    // lastWallpaperPath stays the original file (identity for the board, organizer and settings). What gets drawn or sampled is its non-destructive crop render when one exists.
    readonly property string displayWallpaperPath: WallpaperService.displayPath(lastWallpaperPath)
    // applyLastWallpaper() found the crop cache missing and is waiting for the render (WallpaperService.cropRendered).
    property bool startupWallpaperWaiting: false
    readonly property string wallpaperTransitionType: Preferences.wallpaperTransitionType
    readonly property real wallpaperTransitionDuration: Preferences.wallpaperTransitionDuration
    readonly property int wallpaperTransitionFps: Preferences.wallpaperTransitionFps
    readonly property int blurStrength: Preferences.blurStrength
    readonly property int launcherDefaultTab: Preferences.launcherDefaultTab
    readonly property bool workspaceTileSwapEnabled: Preferences.workspaceTileSwapEnabled
    readonly property bool workspaceWindowDragEnabled: Preferences.workspaceWindowDragEnabled
    readonly property string tileSwapTargetMode: Preferences.tileSwapTargetMode
    readonly property string motionLevel: Preferences.motionLevel
    // 0 = auto (follow the motionLevel-derived default); >0 = explicit
    // override in ms from the Compositor tab's speed sliders. See
    // effectiveBarResizeDuration/effectiveModalEnterDuration below.
    readonly property int barResizeDuration: Preferences.barResizeDuration
    readonly property int modalEnterDuration: Preferences.modalEnterDuration
    property int fingerprintPromptDemoIndex: 0
    readonly property bool hyprlandCursorNoWarps: Preferences.hyprlandCursorNoWarps
    // The idle lock itself belongs to hypridle (see scripts/idle-lock.sh);
    // these only remember the choice and hand it over.
    readonly property bool autoLockEnabled: Preferences.autoLockEnabled
    readonly property int autoLockTimeout: Preferences.autoLockTimeout
    readonly property string lidCloseAction: Preferences.lidCloseAction
    // True once logind suspends on lid close by itself (HandleLidSwitch is
    // not "ignore"). The shell then must not ask for a second suspend.
    property bool logindSuspendsOnLid: false
    readonly property bool presenceLockEnabled: Preferences.presenceLockEnabled
    readonly property string presenceLockDevice: Preferences.presenceLockDevice
    readonly property bool presenceLockBleEnabled: Preferences.presenceLockBleEnabled
    readonly property int presenceLockBleThreshold: Preferences.presenceLockBleThreshold
    // A suspend or display-off action requested after locking; consumed only
    // once the session lock has actually engaged (not just been requested).
    property string postLockAction: ""
    // "on" / "off" still to be sent to the compositor; see setDpms().
    property string wantedDpms: ""
    readonly property int cursorSize: Preferences.cursorSize
    readonly property int selectedSettingsTab: Preferences.selectedSettingsTab
    // Mirrors of the quick-action modes. The services are the source of truth.
    readonly property bool doNotDisturb: Preferences.doNotDisturb
    readonly property bool nightLightEnabled: Preferences.nightLightEnabled
    readonly property bool privacyModeEnabled: Preferences.privacyModeEnabled
    readonly property var privacyCovers: Preferences.privacyCovers
    readonly property bool privacyCoversOnScreen: Preferences.privacyCoversOnScreen
    readonly property string playerTargetMode: Preferences.playerTargetMode
    readonly property string sidePanelWallpaperDir: Preferences.sidePanelWallpaperDir
    readonly property string sidePanelWallpaperViewMode: Preferences.sidePanelWallpaperViewMode
    readonly property var favoriteWallpapers: Preferences.favoriteWallpapers
    readonly property var recentWallpapers: Preferences.recentWallpapers
    readonly property var wallpaperCollections: Preferences.wallpaperCollections
    property bool volumeOsdReady: false
    property real observedVolume: -1
    property bool observedMuted: false
    property real observedBrightness: -1
    property bool englishInputCheckPending: false
    property int englishInputRetryCount: 0
    // A fresh boot once left these bindings stuck on a not-ready UPower device
    // (battery hidden until a reload). While it reads as not ready, the clock
    // re-reads it every second; once ready, that branch and its dependency drop out.
    readonly property bool systemBatteryReady: UPower.displayDevice && UPower.displayDevice.ready ? true : ClockService.now.getTime() < 0
    readonly property real systemBatteryPercentage: systemBatteryReady ? UPower.displayDevice.percentage * 100 : -1
    readonly property bool systemBatteryPresent: systemBatteryReady && UPower.displayDevice.isPresent
    readonly property bool systemBatteryCharging: systemBatteryReady && (UPower.displayDevice.state === UPowerDeviceState.Charging || UPower.displayDevice.state === UPowerDeviceState.PendingCharge)
    readonly property bool systemOnBattery: UPower.onBattery
    // Reading the singleton's property is what instantiates it at startup.
    readonly property bool soundServiceArmed: SoundService.armed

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
        if (keep !== "power" && keep !== "control-center")
            centerBar.forgetAuthResumeMenu();

        if (keep !== "wallpaper") {
            wallpaperPicker.open = false;
            if (wallpaperBoard.open)
                wallpaperBoard.close();
        }

        if (keep !== "wallpaper-organizer" && wallpaperOrganizer.open)
            wallpaperOrganizer.closeImmediately();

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

    // Closing the control center or the power menu changes the bar layer's keyboard mode, and
    // Hyprland clears any focus grab that is live when that change lands: Settings opened in the
    // same tick either closed at once or kept a grab with no popup, swallowing the apps' input.
    // So it opens once the change has been committed; a second press while waiting cancels.
    function toggleSettings() {
        if (settingsAfterBarRelease.running) {
            settingsAfterBarRelease.stop();
            settingsOpensBrowser = false;
            return;
        }
        const barHadKeyboard = centerBar.controlCenterOpen || centerBar.powerMenuOpen;
        closeOverlaysExcept("settings");
        if (barHadKeyboard && !settings.open)
            settingsAfterBarRelease.restart();
        else
            settings.toggle();
    }

    // The online wallpaper browser is the Settings popup's second face, opened on its own key. Same
    // bar-keyboard wait as toggleSettings(); an open board has to finish its exit first (see
    // browserAfterBoard).
    property bool settingsOpensBrowser: false
    property bool browserAfterBoard: false

    function toggleWallpaperBrowser() {
        if (settingsAfterBarRelease.running) {
            settingsAfterBarRelease.stop();
            settingsOpensBrowser = false;
            return;
        }
        const barHadKeyboard = centerBar.controlCenterOpen || centerBar.powerMenuOpen;
        const boardWasOpen = wallpaperBoard.open;
        closeOverlaysExcept("settings");
        if (boardWasOpen) {
            browserAfterBoard = !browserAfterBoard;
            return;
        }
        if (barHadKeyboard && !settings.open) {
            settingsOpensBrowser = true;
            settingsAfterBarRelease.restart();
        } else {
            settings.toggleBrowser();
        }
    }

    // The mirror of workspaceCameraAfterBoard: the board waits for the overview's zoom back in,
    // which it would otherwise cover (and capture in its opening snapshot).
    property bool boardAfterWorkspaceCamera: false

    function toggleWallpaperPicker() {
        closeOverlaysExcept("wallpaper");
        if (Preferences.wallpaperPickerStyle === "classic") {
            wallpaperPicker.open = !wallpaperPicker.open;
        } else if (workspaceCamera.open) {
            boardAfterWorkspaceCamera = !boardAfterWorkspaceCamera;
        } else {
            wallpaperBoard.toggle();
        }
    }

    function toggleWallpaperOrganizer() {
        closeOverlaysExcept("wallpaper-organizer");
        wallpaperOrganizer.toggle();
    }

    // The board's exit is an opaque full-screen animation; an overview opened under it would zoom
    // out unseen, so it opens once the board has gone.
    property bool workspaceCameraAfterBoard: false

    function toggleWorkspaceCamera() {
        closeOverlaysExcept("workspace-camera");
        if (wallpaperBoard.open) {
            workspaceCameraAfterBoard = !workspaceCameraAfterBoard;
            return;
        }
        workspaceCamera.toggle();
    }

    function togglePowerLaunchpad() {
        closeOverlaysExcept("power");
        centerBar.togglePowerMenu();
    }

    function handlePowerKey() {
        if (FingerprintPromptService.phase !== "idle" || PolkitService.active)
            return;
        togglePowerLaunchpad();
    }

    // The fingerprint reader is the power key, and logind defaults to
    // powering off on a press. Hold its key inhibitor while the shell runs.
    // Driven explicitly because a `running` binding breaks when the process
    // exits on its own.
    function syncPowerKeyInhibitor() {
        if (!powerKeyInhibitProcess.running)
            powerKeyInhibitProcess.running = true;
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

    // Records the choice where hypridle's listeners read it. Called on
    // every change and once at startup, so the file cannot drift from
    // settings.json; the script itself falls back to 300s for anything it
    // cannot read.
    function syncAutoLock() {
        Quickshell.execDetached([Quickshell.shellDir + "/scripts/idle-lock.sh", "set",
                                 autoLockEnabled ? String(autoLockTimeout) : "off"]);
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

        const volume = Preferences.clamp(sink.audio.volume, 0, 1);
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

        const level = Preferences.clamp(SystemMetrics.brightness, 0, 1);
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
        observedBrightness = Preferences.clamp(level, 0, 1);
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

    onEffectiveColorSchemeChanged: {
        if (dynamicAccentEnabled)
            sampleDynamicAccent(dynamicAccentWallpaperPath);
    }
    onUiStyleChanged: {
        if (dynamicAccentEnabled)
            sampleDynamicAccent(dynamicAccentWallpaperPath);
    }
    onMotionLevelChanged: {
        Tokens.motionLevel = motionLevel;
        Tokens.durModalEnter = effectiveModalEnterDuration();
        Tokens.durBarResize = effectiveBarResizeDuration();
    }
    onBarResizeDurationChanged: Tokens.durBarResize = effectiveBarResizeDuration()
    onModalEnterDurationChanged: Tokens.durModalEnter = effectiveModalEnterDuration()
    onAutoLockEnabledChanged: Qt.callLater(syncAutoLock)
    onAutoLockTimeoutChanged: Qt.callLater(syncAutoLock)
    onLidCloseActionChanged: syncLidInhibitor()

    Component.onCompleted: {
        PlayerTargetService.mode = Preferences.playerTargetMode;
        NotificationService.doNotDisturb = Preferences.doNotDisturb;
        PrivacyModeService.covers = Preferences.privacyCovers;
        PrivacyModeService.coversOnScreen = Preferences.privacyCoversOnScreen;
        PrivacyModeService.enabled = Preferences.privacyModeEnabled;
        // Pushed even when false: the compositor keeps the shader across a shell restart, so a crash while on would otherwise leave the screen tinted with nothing showing the toggle as active.
        NightLightService.enabled = Preferences.nightLightEnabled;
        NightLightService.apply();
        WallpaperService.dir = Preferences.sidePanelWallpaperDir;
        WallpaperService.viewMode = Preferences.sidePanelWallpaperViewMode;
        // The compositor starts from look-and-feel.lua's static gradient, so the restored palette and wallpaper blur have to be pushed back out on boot.
        applyWindowBorderAccent();
        applyDynamicBlur();
        syncLidInhibitor();
        syncPowerKeyInhibitor();
        Qt.callLater(syncAutoLock);
        Tokens.motionLevel = root.motionLevel;
        Tokens.durBarResize = root.effectiveBarResizeDuration();
        Tokens.durModalEnter = root.effectiveModalEnterDuration();
        settings.applyBlurStrength(root.blurStrength);
        settings.applyHyprlandCursorNoWarps(root.hyprlandCursorNoWarps);
        settings.applyCursorSize(root.cursorSize);
        root.applyLastWallpaper();
        if (root.lastWallpaperPath.length === 0)
            root.finishSplashAfterColors();
        if (root.dynamicAccentEnabled)
            root.sampleDynamicAccent(root.dynamicAccentWallpaperPath);
    }

    function setDynamicAccentEnabled(enabled) {
        Preferences.dynamicAccentEnabled = enabled;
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

        const active = Preferences.colorHex(dynamicAccentColor).slice(1);
        const activeAlt = Preferences.colorHex(dynamicAccentAltColor).slice(1);
        const inactive = Preferences.colorHex(dynamicAccentNeutralColor).slice(1);
        CompositorConfig.apply("hl.config({ general = { col = { active_border = { colors = {\"rgba(" + active + "ee)\", \"rgba(" + activeAlt + "ee)\"}, angle = 45 }, inactive_border = \"rgba(" + inactive + "66)\" } } })");
    }

    // The sampled palette is tuned for the shell's scheme, but the lock screen
    // is always dark: for a dim/light palette lockTheme lifts the accents and
    // darkens the surface, keeping the sampled hue.
    function lockReadableAccent(colorValue) {
        if (colorValue.hslLightness >= 0.68)
            return colorValue;

        return Qt.hsla(Math.max(0, colorValue.hslHue), colorValue.hslSaturation, 0.72, 1);
    }

    function lockDarkSurface(colorValue) {
        if (colorValue.hslLightness <= 0.36)
            return colorValue;

        return Qt.hsla(Math.max(0, colorValue.hslHue), colorValue.hslSaturation, 0.28, 1);
    }

    // The wallpaper blur follows the sampled palette; turning Dynamic Accent off restores look-and-feel.lua's values via the existing hyprctl reload.
    function applyDynamicBlur() {
        if (!dynamicAccentEnabled || !dynamicAccentBlurParams)
            return;

        const params = dynamicAccentBlurParams;
        CompositorConfig.apply("hl.config({ decoration = { blur = { brightness = " + params.brightness.toFixed(3) + ", contrast = " + params.contrast.toFixed(3) + ", vibrancy = " + params.vibrancy.toFixed(3) + ", noise = " + params.noise.toFixed(3) + " } } })");
    }

    function setDynamicAccentMode(mode) {
        if (!Preferences.validDynamicAccentMode(mode))
            return;

        Preferences.dynamicAccentMode = mode;
        if (dynamicAccentEnabled)
            sampleDynamicAccent(dynamicAccentWallpaperPath);
    }

    function setDynamicAccentBaseColor(value) {
        if (String(value).toLowerCase() === "auto") {
            if (dynamicAccentBaseColor === "auto")
                return;
            Preferences.dynamicAccentBaseColor = "auto";
            if (dynamicAccentEnabled)
                sampleDynamicAccent(dynamicAccentWallpaperPath);
            return;
        }

        const normalized = Preferences.normalizeHexColor(value);
        if (normalized.length === 0)
            return;

        const nextBaseColor = normalized.toUpperCase();
        if (dynamicAccentBaseColor === nextBaseColor)
            return;

        Preferences.dynamicAccentBaseColor = nextBaseColor;
        if (dynamicAccentEnabled)
            sampleDynamicAccent(dynamicAccentWallpaperPath);
    }

    // The board samples the inspected photo before the shutter, so its colours land while the iris is
    // still closed instead of after a fresh sample (about 0.6 s for a large PNG). Anything not
    // previewed (the side picker, a restore) samples as before.
    function applyWallpaperAccent(path) {
        accentAwaitingPreview = "";
        if (!dynamicAccentEnabled)
            return;
        const sampled = WallpaperService.sampledAccentOutput(path);
        if (sampled.length > 0) {
            // A run for the previous wallpaper would land after this and repaint its colours.
            if (dynamicAccentProcess.running)
                dynamicAccentResamplePending = true;
            handleDynamicAccentOutput(0, sampled);
            return;
        }
        if (WallpaperService.paletteInFlight(path)) {
            accentAwaitingPreview = path;
            return;
        }
        sampleDynamicAccent(path);
    }

    function sampleDynamicAccent(path) {
        if (!dynamicAccentEnabled)
            return;

        // A request during a run is queued, not dropped: in Auto mode the run
        // that lands a new wallpaper tone is itself what flips the scheme, and
        // the palette for the new scheme must still be sampled.
        if (dynamicAccentProcess.running) {
            dynamicAccentResamplePending = true;
            return;
        }

        dynamicAccentStatus = "Sampling wallpaper";
        dynamicAccentSampling = true;
        dynamicAccentProcess.exec(["/usr/bin/bash", "-lc", "\"$HOME/.config/quickshell/gaia-extract-accent.sh\" --base \"$1\" --mode \"$2\" --scheme \"$4\" --style \"$5\" \"$3\"", "_", dynamicAccentBaseColor, dynamicAccentMode, WallpaperService.displayPath(path || ""), effectiveColorScheme, uiStyle]);
    }

    function applyLastWallpaper() {
        if (lastWallpaperPath.length === 0 || lastWallpaperProcess.running)
            return;

        // A stored crop whose cache file is gone (cache cleanup): render it first, then apply - cropRendered re-enters here. A failed render falls back to the original.
        if (WallpaperService.cropState(lastWallpaperPath) === "pending") {
            startupWallpaperWaiting = true;
            WallpaperService.ensureCrop(lastWallpaperPath);
            return;
        }
        startupWallpaperWaiting = false;

        const transitionType = wallpaperTransitionType.length > 0 ? wallpaperTransitionType : "fade";
        const transitionDuration = Math.max(0, Math.min(5, Number(wallpaperTransitionDuration) || 0.7));
        const transitionFps = Math.max(15, Math.min(240, Number(wallpaperTransitionFps) || 60));
        // awww-daemon outlives the shell, so it gets its own scope: the unit's
        // KillMode would otherwise take the wallpaper down with every restart.
        lastWallpaperProcess.exec(["/usr/bin/bash", "-lc", "[ -f \"$1\" ] || exit 0; stage() { /usr/bin/quickshell ipc -p \"$5\" call splash stage \"$1\" >/dev/null 2>&1; }; if ! awww query >/dev/null 2>&1; then stage wallpaper-service; systemd-run --user --scope --collect --quiet --slice=app.slice awww-daemon >/dev/null 2>&1 & i=0; while [ $i -lt 40 ] && ! awww query >/dev/null 2>&1; do sleep 0.05; i=$((i+1)); done; fi; stage wallpaper; awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\"", "_", WallpaperService.displayPath(lastWallpaperPath), transitionType, String(transitionDuration), String(transitionFps), Quickshell.shellDir + "/splash"]);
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

    function finishSplashAfterColors() {
        if (dynamicAccentProcess.running) {
            splashCall(["stage", "colors"]);
            splashWaitingForColors = true;
            splashColorsTimeout.start();
        } else {
            releaseSplash();
        }
    }

    // Nothing reports stages or "ready" outside a real login, so a preview
    // plays them itself.
    // Settings is an xdg popup, which Hyprland draws above every layer including the splash's
    // Overlay, so it steps aside once the splash covers the screen ("covering" on stdout) and comes
    // back when the splash process has quit.
    property bool splashPreviewReopensSettings: false
    function previewSplash() {
        if (splashPreviewProcess.running)
            return;
        splashPreviewProcess.exec(["/usr/bin/bash", "-c", "QS_DISABLE_CRASH_HANDLER=1 /usr/bin/quickshell --no-duplicate -p \"$1\" & pid=$!; call() { /usr/bin/quickshell ipc -p \"$1\" call splash \"${@:2}\" >/dev/null 2>&1; }; i=0; until call \"$1\" stage shell || [ $i -ge 40 ]; do sleep 0.05; i=$((i+1)); done; echo covering; sleep 0.5; call \"$1\" stage wallpaper-service; sleep 0.6; call \"$1\" stage wallpaper; sleep 0.6; call \"$1\" stage colors; sleep 0.5; call \"$1\" finish; wait $pid", "_", Quickshell.shellDir + "/splash"]);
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
        let nextScheme = "";
        let nextStyle = "";
        let nextSource = "";
        let nextStatus = "";
        let nextError = "";
        let nextResolvedBase = "";
        const nextBlurParams = {};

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
            else if (key === "base" && value.match(/^#[0-9A-Fa-f]{6}$/))
                nextResolvedBase = value;
            else if (key === "blurBrightness" || key === "blurContrast" || key === "blurVibrancy" || key === "blurNoise") {
                const parsed = Number(value);
                if (value.trim().length > 0 && Number.isFinite(parsed) && parsed >= 0 && parsed <= 2)
                    nextBlurParams[key] = parsed;
            }
            else if (key === "tone" && (value === "light" || value === "dark"))
                nextTone = value;
            else if (key === "scheme" && (value === "light" || value === "dim" || value === "dark"))
                nextScheme = value;
            else if (key === "style" && (value === "liquid" || value === "classic"))
                nextStyle = value;
            else if (key === "source")
                nextSource = value;
            else if (key === "status")
                nextStatus = value;
            else if (key === "error")
                nextError = value;
        }

        if (exitCode === 0 && nextAccent.length > 0) {
            Preferences.dynamicAccentColor = nextAccent;
            Preferences.dynamicAccentAltColor = nextAccentAlt.length > 0 ? nextAccentAlt : nextAccent;
            Preferences.dynamicAccentTintColor = nextTint.length > 0 ? nextTint : nextAccent;
            Preferences.dynamicAccentSecondaryColor = nextSecondary.length > 0 ? nextSecondary : dynamicAccentAltColor;
            Preferences.dynamicAccentTertiaryColor = nextTertiary.length > 0 ? nextTertiary : dynamicAccentSecondaryColor;
            Preferences.dynamicAccentNeutralColor = nextNeutral.length > 0 ? nextNeutral : dynamicAccentNeutralColor;
            Preferences.dynamicAccentSurfaceColor = nextSurface.length > 0 ? nextSurface : dynamicAccentSurfaceColor;
            Preferences.dynamicAccentWallpaperTone = nextTone.length > 0 ? nextTone : dynamicAccentWallpaperTone;
            Preferences.dynamicAccentScheme = nextScheme.length > 0 ? nextScheme : dynamicAccentScheme;
            Preferences.dynamicAccentStyle = nextStyle.length > 0 ? nextStyle : Preferences.dynamicAccentStyle;
            if (nextResolvedBase.length > 0)
                dynamicAccentResolvedBaseColor = nextResolvedBase.toUpperCase();
            if (nextBlurParams.blurBrightness !== undefined && nextBlurParams.blurContrast !== undefined && nextBlurParams.blurVibrancy !== undefined && nextBlurParams.blurNoise !== undefined)
                Preferences.dynamicAccentBlurParams = { brightness: nextBlurParams.blurBrightness, contrast: nextBlurParams.blurContrast, vibrancy: nextBlurParams.blurVibrancy, noise: nextBlurParams.blurNoise };
            // A sample of a crop render reports the cache file; the wallpaper's identity stays the original path.
            if (nextSource.length > 0 && nextSource.indexOf(WallpaperService.cropCacheDir) !== 0)
                Preferences.dynamicAccentWallpaperPath = nextSource;
            dynamicAccentStatus = nextStatus.length > 0 ? nextStatus : "Sampled wallpaper";
            dynamicAccentSampleFailed = false;
            applyWindowBorderAccent();
            applyDynamicBlur();
            return;
        }

        dynamicAccentStatus = nextError.length > 0 ? nextError : "Sampling failed";
        dynamicAccentSampleFailed = true;
    }

    // Must stay the FIRST object child of the root. Quickshell 0.3.1 hands a
    // reloaded object its previous instance by position among its siblings
    // (reloadableId does not rescue a shifted position - measured), so anything
    // declared above this would cost a held session lock its state on the next
    // reload and leave the compositor on its "lockscreen app died" page.
    LockScreen {
        id: lockScreen
        pluginAvailable: workspaceCamera.pluginAvailable

        backgroundColor: lockTheme.backgroundLevelAColor
        borderColor: lockTheme.borderColor
        softBorderColor: lockTheme.softBorderColor
        textColor: lockTheme.textColor
        mutedTextColor: lockTheme.mutedTextColor
        accentColor: lockTheme.accentColor
        accentTintColor: lockTheme.accentTintColor
        warningColor: lockTheme.warningColor
        textFamily: lockTheme.fontFamily
        titleFamily: lockTheme.titleFamily
        lastWallpaperPath: root.displayWallpaperPath
        batteryPercentage: root.systemBatteryPercentage
        batteryPresent: root.systemBatteryPresent
        batteryCharging: root.systemBatteryCharging
        batteryTimeText: root.systemBatteryTimeText
        onEnglishInputFocusChanged: function(focused) { root.setQuickshellInputFocused(focused); }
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

    Process {
        id: splashPreviewProcess

        stdout: SplitParser {
            onRead: data => {
                if (data.trim() === "covering" && settings.open) {
                    root.splashPreviewReopensSettings = true;
                    settings.closeSettings();
                }
            }
        }
        onExited: {
            if (root.splashPreviewReopensSettings && !settings.open)
                settings.toggle();
            root.splashPreviewReopensSettings = false;
        }
    }

    Process {
        id: dynamicAccentProcess

        onExited: function(exitCode, exitStatus) {
            root.handleDynamicAccentOutput(exitCode, dynamicAccentStdout.text + "\n" + dynamicAccentStderr.text);
            if (root.dynamicAccentResamplePending) {
                root.dynamicAccentResamplePending = false;
                Qt.callLater(function() { root.sampleDynamicAccent(root.dynamicAccentWallpaperPath); });
            } else {
                root.dynamicAccentSampling = false;
            }
            if (root.splashWaitingForColors) {
                root.splashWaitingForColors = false;
                splashColorsTimeout.stop();
                root.releaseSplash();
            }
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

        onExited: root.finishSplashAfterColors()
    }

    Timer {
        id: splashColorsTimeout
        interval: 2000
        repeat: false
        onTriggered: {
            root.splashWaitingForColors = false;
            root.releaseSplash();
        }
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
        name: "wallpaper-browser"
        description: "Toggle the online wallpaper browser"
        onPressed: root.toggleWallpaperBrowser()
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
        name: "wallpaper-organizer"
        description: "Toggle wallpaper organizer"
        onPressed: root.toggleWallpaperOrganizer()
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

    Process {
        id: powerKeyInhibitProcess

        command: ["/usr/bin/systemd-inhibit", "--what=handle-power-key", "--who=Quickshell",
            "--why=The power key opens the power menu", "--mode=block",
            "/usr/bin/setpriv", "--pdeathsig", "TERM", "/usr/bin/sleep", "infinity"]
        onExited: powerKeyInhibitRetryTimer.restart()
    }

    Timer {
        id: powerKeyInhibitRetryTimer

        interval: 5000
        onTriggered: root.syncPowerKeyInhibitor()
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "power-key"
        description: "Power key: open the power menu instead of powering off"
        onPressed: root.handlePowerKey()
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
        name: "polkit-prompt-demo"
        description: "Show the authentication prompt with a canned request"
        onPressed: PolkitService.active ? PolkitService.cancel() : PolkitService.demo()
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
        name: "privacy-mode"
        description: "Toggle privacy mode"
        onPressed: PrivacyModeService.toggle()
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

        panelOpacity: Preferences.panelOpacity
        colorScheme: root.themeColorScheme
        uiStyle: root.themeUiStyle
        dynamicAccentScheme: root.dynamicAccentScheme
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

    AppTheme {
        id: lockTheme

        colorScheme: "dark"
        // Keep the lock screen on AppTheme's dark branch; adapt the sampled palette only when the shell uses a non-dark scheme.
        readonly property bool adaptPalette: root.dynamicAccentScheme !== "dark"
        dynamicAccentScheme: "dark"
        dynamicAccentEnabled: root.dynamicAccentEnabled
        dynamicAccentColor: adaptPalette ? root.lockReadableAccent(root.dynamicAccentColor) : root.dynamicAccentColor
        dynamicAccentAltColor: adaptPalette ? root.lockReadableAccent(root.dynamicAccentAltColor) : root.dynamicAccentAltColor
        dynamicAccentTintColor: root.dynamicAccentTintColor
        dynamicAccentSecondaryColor: adaptPalette ? root.lockReadableAccent(root.dynamicAccentSecondaryColor) : root.dynamicAccentSecondaryColor
        dynamicAccentTertiaryColor: adaptPalette ? root.lockReadableAccent(root.dynamicAccentTertiaryColor) : root.dynamicAccentTertiaryColor
        dynamicAccentNeutralColor: root.dynamicAccentNeutralColor
        dynamicAccentSurfaceColor: adaptPalette ? root.lockDarkSurface(root.dynamicAccentSurfaceColor) : root.dynamicAccentSurfaceColor
        dynamicAccentWallpaperTone: root.dynamicAccentWallpaperTone
    }

    // Declared ahead of every other window of the shell; see PrivacyCovers.
    PrivacyCovers {
        coverColor: Qt.rgba(theme.backgroundLevelAColor.r, theme.backgroundLevelAColor.g, theme.backgroundLevelAColor.b, 1)
        iconColor: theme.mutedTextColor
    }

    // Closes the control center and Settings on a click anywhere outside them. A focus grab is no
    // use for the control center: Hyprland clears one whenever the bar layer's keyboard mode
    // changes (every Launch-tab switch), and a click on bare desktop never clears one at all,
    // since awww's wallpaper surface takes no input. This sheet lies over every window but under
    // the bar, so it has to stay mapped (layers of one level stack in map order) - idle it shrinks
    // to an inert 1x1 in the corner, like PrivacyCovers above. A live reload that recreates it
    // maps it above the bar; restart the shell after changing its structure.
    PanelWindow {
        id: outsideClickShield

        readonly property bool armed: centerBar.controlCenterOpen || settings.open

        screen: center.screen
        WlrLayershell.namespace: "quickshell-click-shield"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        implicitWidth: 1
        implicitHeight: 1
        mask: Region {
            width: outsideClickShield.armed ? outsideClickShield.width : 0
            height: outsideClickShield.armed ? outsideClickShield.height : 0
        }

        anchors {
            top: true
            left: true
            right: outsideClickShield.armed
            bottom: outsideClickShield.armed
        }

        MouseArea {
            anchors.fill: parent
            enabled: outsideClickShield.armed
            acceptedButtons: Qt.AllButtons
            onPressed: {
                if (settings.open)
                    settings.closeSettings();
                if (centerBar.controlCenterOpen)
                    centerBar.closeControlCenter();
            }
        }
    }

    PanelWindow {
        id: center

        // Raised above the wallpaper board (an Overlay) while it is up; see WallpaperBoard.barRaised.
        // Hyprland appends a layer that changes level to the top of the new level, and dropping
        // back appends it above the click shield and the privacy covers again.
        WlrLayershell.layer: wallpaperBoard.barRaised ? WlrLayer.Overlay : WlrLayer.Top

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
        // The window starts at the screen top and the bar sits padRow inside it (not a padRow top
        // margin), so a tucked-away bar (CenterBar.tuckedAway) leaves the screen instead of being cut
        // off padRow below the top edge.
        implicitHeight: Tokens.padRow + centerBar.expandedHeight + Math.ceil((centerBar.expandedHeight - Tokens.barHeight) * Tokens.overshootBarPeak)
        // Layer-shell exclusive zone would otherwise auto-track the window's
        // own height (Auto mode) and push every other window down whenever
        // the control center expands. Pin it to the collapsed bar height so
        // expanding never reflows the desktop.
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: Tokens.padRow + Tokens.barHeight
        // The collapsed bar must not steal keyboard focus from windows.
        // OnDemand only hands over the keyboard on a click, which is enough
        // for the Wi-Fi password field but leaves a shortcut-opened Launch
        // tab with a focused search field and no keys reaching it - so that
        // tab alone takes the keyboard outright. The power strip also takes
        // it exclusively because its selection and confirmation use keys, and
        // the polkit prompt because it arrives unasked and wants a password.
        WlrLayershell.keyboardFocus: centerBar.powerMenuOpen || centerBar.authOpen ? WlrKeyboardFocus.Exclusive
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
        // While the bar slides off screen and back (CenterBar.tuck), the blur region is held still
        // over the whole strip the bar travels through: a region that moves with the bar lands a
        // frame after the bar's own buffer, so the blur trailed behind it. The layer rule's
        // ignore_alpha keeps the blur to the bar's own pixels in that same buffer.
        HyprlandWindow.visibleMask: Region {
            readonly property bool sliding: centerBar.tuck !== 0
            x: Math.round(centerBar.x)
            y: sliding ? 0 : Math.round(centerBar.y)
            width: Math.round(centerBar.width)
            height: sliding ? Tokens.padRow * 2 + Math.round(centerBar.height) : Math.round(centerBar.height)
            radius: centerBar.radius
        }

        anchors {
            top: true
            left: true
            right: true
        }

        CenterBar {
            id: centerBar
            tuckedAway: wallpaperBoard.barTucked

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
            // The prompt needs the keyboard, which Settings and the workspace
            // overview hold through their own focus grabs.
            onAuthOpenChanged: {
                if (authOpen)
                    root.closeOverlaysExcept("power");
            }
            onPowerRequested: root.togglePowerLaunchpad()
            onPowerLockRequested: root.requestLock("power-menu")
            onPowerSleepRequested: {
                root.requestLock("sleep");
                root.runAfterLock("suspend");
            }
            onPowerSessionEndRequested: function(label, command) { sessionOutro.begin(label, command); }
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
        onWallpaperOrganizerRequested: root.toggleWallpaperOrganizer()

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
        warningColor: theme.warningColor
        dynamicAccentColor: root.dynamicAccentColor
        dynamicAccentAltColor: root.dynamicAccentAltColor
        dynamicAccentSecondaryColor: root.dynamicAccentSecondaryColor
        dynamicAccentTertiaryColor: root.dynamicAccentTertiaryColor
        dynamicAccentNeutralColor: root.dynamicAccentNeutralColor
        dynamicAccentSurfaceColor: root.dynamicAccentSurfaceColor
        dynamicAccentResolvedBaseColor: root.dynamicAccentResolvedBaseColor
        dynamicAccentWallpaperTone: root.dynamicAccentWallpaperTone
        dynamicAccentStatus: root.dynamicAccentStatus
        dynamicAccentWallpaperPath: root.dynamicAccentWallpaperPath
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
        onSplashPreviewRequested: root.previewSplash()
        onEnglishInputFocusChanged: function(focused) { root.setQuickshellInputFocused(focused); }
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
        property: "accentColorScheme"
        value: root.effectiveColorScheme
    }

    Binding {
        target: WallpaperService
        property: "accentUiStyle"
        value: root.uiStyle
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

    // A Hyprland config reload (auto-reload on a file save, the keybinding manager, Dynamic Accent off)
    // puts back look-and-feel.lua's blur and window-rules.lua's layer blur, so a blur set to Off in
    // Settings would come back. Runtime hl.config calls don't emit this event, so this can't loop.
    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name !== "configreloaded")
                return;
            Qt.callLater(function() {
                root.applyWindowBorderAccent();
                root.applyDynamicBlur();
                settings.applyBlurStrength(root.blurStrength);
            });
        }
    }

    Process {
        id: windowBorderProcess

        onExited: settings.applyBlurStrength(root.blurStrength)
    }

    Connections {
        function onApplied(path) {
            Preferences.lastWallpaperPath = path;
            Preferences.dynamicAccentWallpaperPath = path;
            root.applyWallpaperAccent(path);
            root.sendWallpaperChangedNotification(path);
        }

        // A crop render landed: finish a startup apply that waited for it, and re-sample the accent of the wallpaper in use (a re-crop changes the range it is sampled from).
        function onCropRendered(path) {
            if (path !== root.lastWallpaperPath)
                return;
            if (root.startupWallpaperWaiting)
                root.applyLastWallpaper();
            if (root.dynamicAccentEnabled && path === root.dynamicAccentWallpaperPath)
                root.sampleDynamicAccent(root.dynamicAccentWallpaperPath);
        }

        function onPaletteSampled(path) {
            if (path.length > 0 && path === root.accentAwaitingPreview && path === root.dynamicAccentWallpaperPath)
                root.applyWallpaperAccent(path);
        }

        function onFavoritesEdited(paths) {
            Preferences.favoriteWallpapers = paths;
        }

        function onRecentEdited(paths) {
            Preferences.recentWallpapers = paths;
        }

        function onCollectionsEdited(value) {
            Preferences.wallpaperCollections = value;
        }

        // `dir` and `viewMode` are driven by the browser itself, so they are
        // mirrored out for persistence rather than bound in (a Binding would
        // fight loadDir()). The restore side lives in the settings loader.
        function onDirChanged() {
            Preferences.sidePanelWallpaperDir = WallpaperService.dir;
        }

        function onViewModeChanged() {
            Preferences.sidePanelWallpaperViewMode = WallpaperService.viewMode;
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
            Preferences.doNotDisturb = NotificationService.doNotDisturb;
        }

        function onNotificationClosed(id) {
            notificationToast.removeNotification(id);
        }

        target: NotificationService
    }

    Connections {
        function onEnabledChanged() {
            Preferences.nightLightEnabled = NightLightService.enabled;
        }

        target: NightLightService
    }

    Connections {
        function onEnabledChanged() {
            Preferences.privacyModeEnabled = PrivacyModeService.enabled;
        }

        function onCoversChanged() {
            Preferences.privacyCovers = PrivacyModeService.covers;
        }

        function onCoversOnScreenChanged() {
            Preferences.privacyCoversOnScreen = PrivacyModeService.coversOnScreen;
        }

        // A cover is drawn on the bare desktop, so every overlay goes first;
        // Settings comes back to show the new rule, or why there is none.
        function onPickStarted() {
            root.closeOverlaysExcept("");
        }

        function onPickFinished() {
            if (!settings.open)
                root.toggleSettings();
        }

        target: PrivacyModeService
    }

    Binding {
        target: PrivacyModeService
        property: "suspended"
        value: workspaceCamera.open
    }

    Connections {
        function onModeChanged() {
            Preferences.playerTargetMode = PlayerTargetService.mode;
        }

        target: PlayerTargetService
    }

    NotificationToast {
        id: notificationToast

        anchorWindow: center
        notifications: NotificationService.tracked
        suppressed: NotificationService.doNotDisturb
        heldBack: wallpaperBoard.shutterActive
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
        wallpaperPath: root.displayWallpaperPath
        backgroundColor: theme.backgroundLevelAColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        accentColor: theme.accentColor
        accentAltColor: theme.accentAltColor
        monoFamily: theme.monoFamily
        textFamily: theme.fontFamily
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

    WallpaperBoard {
        id: wallpaperBoard
        onShutterCoveredChanged: if (shutterCovered) centerBar.snapHome()
        onOnlineBrowserRequested: {
            root.browserAfterBoard = true;
            if (wallpaperBoard.open)
                wallpaperBoard.close();
        }

        screen: center.screen
        currentPath: root.lastWallpaperPath
        colorScheme: root.colorScheme

        backgroundColor: theme.backgroundLevelAColor
        borderColor: theme.borderColor
        textColor: theme.textColor
        mutedTextColor: theme.mutedTextColor
        faintTextColor: Qt.rgba(theme.mutedTextColor.r, theme.mutedTextColor.g, theme.mutedTextColor.b, 0.6)
        accentColor: theme.accentColor
        warningColor: theme.warningColor
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
        monoFamily: theme.monoFamily
        barRect: Qt.rect(centerBar.x, centerBar.y, centerBar.width, centerBar.height)
        onEnglishInputRequested: root.ensureEnglishInput()
    }

    WallpaperOrganizer {
        id: wallpaperOrganizer

        screen: center.screen
        currentPath: root.lastWallpaperPath
        textFamily: theme.fontFamily
        titleFamily: theme.titleFamily
        monoFamily: theme.monoFamily
        onEnglishInputRequested: root.ensureEnglishInput()
    }

    LockPreview {
        id: lockPreview
        source: lockScreen
        onEnglishInputFocusChanged: function(focused) { root.setQuickshellInputFocused(focused); }
    }

    SessionOutro {
        id: sessionOutro
        accentColor: theme.accentColor
    }

    // Declared last, like every object added to the root (see the LockScreen order rule).
    Connections {
        target: workspaceCamera
        function onOpenChanged() {
            if (!workspaceCamera.open && root.boardAfterWorkspaceCamera) {
                root.boardAfterWorkspaceCamera = false;
                if (!wallpaperBoard.open)
                    wallpaperBoard.toggle();
            }
        }
    }

    Connections {
        target: wallpaperBoard
        function onOpenChanged() {
            if (!wallpaperBoard.open && root.browserAfterBoard) {
                root.browserAfterBoard = false;
                root.settingsOpensBrowser = true;
                settingsAfterBarRelease.restart();
            }
            if (!wallpaperBoard.open && root.workspaceCameraAfterBoard) {
                root.workspaceCameraAfterBoard = false;
                if (!workspaceCamera.open)
                    workspaceCamera.toggle();
            }
        }
    }

    // See toggleSettings(): a few frames for the bar's keyboard-mode commit to reach Hyprland.
    Timer {
        id: settingsAfterBarRelease
        interval: 120
        repeat: false
        onTriggered: {
            if (root.settingsOpensBrowser) {
                root.settingsOpensBrowser = false;
                settings.openBrowser();
            } else if (!settings.open) {
                settings.toggle();
            }
        }
    }

    // Hyprland's SUPER+left/right bind (configuration/keybindings.lua) calls
    // this after it switches, with the exact from/to it dispatched.
    IpcHandler {
        target: "workspace"

        function switched(from: int, to: int): void {
            settingsToast.showWorkspace(from, to);
        }
    }

}

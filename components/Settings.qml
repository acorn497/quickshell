import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

PopupWindow {
    id: settings

    function colorSchemeSelected(value) {
        Preferences.set("colorScheme", value);
    }
    function uiStyleSelected(value) {
        Preferences.set("uiStyle", value);
    }
    signal wallpaperPickerRequested()
    signal wallpaperOrganizerRequested()
    signal dynamicAccentSelected(bool enabled)
    signal dynamicAccentResampleRequested()
    signal dynamicAccentModeSelected(string mode)
    signal dynamicAccentBaseColorSelected(string colorValue)
    function wallpaperTransitionTypeSelected(transitionType) {
        Preferences.set("wallpaperTransitionType", transitionType);
    }
    function wallpaperTransitionDurationSelected(duration) {
        Preferences.set("wallpaperTransitionDuration", duration);
    }
    function wallpaperTransitionFpsSelected(fps) {
        Preferences.set("wallpaperTransitionFps", fps);
    }
    function wallpaperPickerStyleSelected(style) {
        Preferences.set("wallpaperPickerStyle", style);
    }
    function blurStrengthSelected(strength) {
        Preferences.set("blurStrength", strength);
    }
    function blurEnabledSelected(enabled) {
        Preferences.set("blurEnabled", enabled);
    }
    function blurPassesSelected(passes) {
        Preferences.set("blurPasses", passes);
    }
    function panelOpacitySelected(opacity) {
        Preferences.set("panelOpacity", opacity);
    }
    function launcherDefaultTabSelected(tab) {
        Preferences.set("launcherDefaultTab", tab);
    }
    function workspaceTileSwapSelected(enabled) {
        Preferences.set("workspaceTileSwapEnabled", enabled);
    }
    function workspaceWindowDragSelected(enabled) {
        Preferences.set("workspaceWindowDragEnabled", enabled);
    }
    function tileSwapTargetModeSelected(mode) {
        Preferences.set("tileSwapTargetMode", mode);
    }
    function motionLevelSelected(level) {
        Preferences.set("motionLevel", level);
    }
    function barResizeDurationSelected(duration) {
        Preferences.set("barResizeDuration", duration);
    }
    function modalEnterDurationSelected(duration) {
        Preferences.set("modalEnterDuration", duration);
    }
    function hyprlandCursorNoWarpsSelected(enabled) {
        Preferences.set("hyprlandCursorNoWarps", enabled);
    }
    function autoLockEnabledSelected(enabled) {
        Preferences.set("autoLockEnabled", enabled);
    }
    function setSoundPreference(key, enabled) {
        Preferences.set(key, enabled);
    }
    function autoLockTimeoutSelected(seconds) {
        Preferences.set("autoLockTimeout", seconds);
    }
    function lidCloseActionSelected(action) {
        Preferences.set("lidCloseAction", action);
    }
    function presenceLockEnabledSelected(enabled) {
        Preferences.set("presenceLockEnabled", enabled);
    }
    function presenceLockDeviceSelected(address) {
        Preferences.set("presenceLockDevice", address);
    }
    function presenceLockBleEnabledSelected(enabled) {
        Preferences.set("presenceLockBleEnabled", enabled);
    }
    function presenceLockBleThresholdSelected(threshold) {
        Preferences.set("presenceLockBleThreshold", threshold);
    }
    function cursorSizeSelected(size) {
        Preferences.set("cursorSize", size);
    }
    function resetSettings(keys) {
        for (const key of keys) {
            const value = Preferences.defaultValue(key);
            switch (key) {
            case "blurStrength":
                blurStrengthSelected(value);
                scheduleBlurApply();
                break;
            case "blurPasses":
                blurPassesSelected(value);
                scheduleBlurApply();
                break;
            case "blurEnabled":
                blurEnabledSelected(value);
                scheduleBlurApply();
                break;
            case "cursorSize":
                cursorSizeSelected(value);
                applyCursorSize(value);
                break;
            case "hyprlandCursorNoWarps":
                setHyprlandCursorNoWarps(value);
                break;
            case "dynamicAccentEnabled":
                dynamicAccentSelected(value);
                break;
            case "dynamicAccentMode":
                dynamicAccentModeSelected(value);
                break;
            case "dynamicAccentBaseColor":
                dynamicAccentBaseColorSelected(value);
                break;
            case "barResizeDuration":
                Preferences.reset(key);
                break;
            case "modalEnterDuration":
                Preferences.reset(key);
                break;
            case "privacyCoversOnScreen":
                PrivacyModeService.coversOnScreen = value;
                break;
            default:
                Preferences.reset(key);
            }
        }
    }
    signal splashPreviewRequested()
    signal englishInputFocusChanged(bool focused)

    property bool open: false
    // One popup, two faces: "settings" (730x640) and "browser" (the online wallpaper browser,
    // opened on its own key like the control center, never from a Settings control). The surface
    // is always browser-sized; only the panel inside animates, via `morph` (0 = settings, 1 = browser).
    property string mode: "settings"
    property real morph: 0
    property bool browserLoaded: false
    readonly property bool settingsActive: open && mode === "settings"
    readonly property real settingsOpacity: Math.max(0, Math.min(1, (0.6 - morph) / 0.4))
    readonly property real browserOpacity: Math.max(0, Math.min(1, (morph - 0.5) / 0.4))
    property real contentOpacity: open ? 1 : 0
    property var anchorWindow
    readonly property var settingsRootContext: settings

    property color backgroundColor: "#92333F36"
    property color backgroundColorAlt: "#3A596756"
    property color borderColor: "#42FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color warningColor: "#F26D6D"
    property color accentColor: "#8FEA63"
    property color accentAltColor: "#78E6B0"
    property color cardColor: "#2F596351"
    property color mutedCardColor: "#283F4A3F"
    property color activeFillColor: "#52D8E7B0"
    property color offFillColor: "#28FFFFFF"

    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property string monoFamily: "SF Mono"
    property string iconFamily: "Symbols Nerd Font Mono"

    property int barRadius: 22
    property int textSize: 15
    property int minFontSize: 12
    readonly property bool blurEnabled: Preferences.blurEnabled
    readonly property int blurStrength: Preferences.blurStrength
    readonly property int panelOpacity: Preferences.panelOpacity
    readonly property int blurPasses: Preferences.blurPasses
    property int applyingBlurStrength: blurStrength
    readonly property bool dynamicAccentEnabled: Preferences.dynamicAccentEnabled
    readonly property string dynamicAccentMode: Preferences.dynamicAccentMode
    property color dynamicAccentColor: "#8FEA63"
    property color dynamicAccentAltColor: "#78E6B0"
    property color dynamicAccentSecondaryColor: "#78E6B0"
    property color dynamicAccentTertiaryColor: "#D7A6FF"
    property color dynamicAccentNeutralColor: "#6D746B"
    property color dynamicAccentSurfaceColor: "#344039"
    readonly property string dynamicAccentBaseColor: Preferences.dynamicAccentBaseColor
    property string dynamicAccentResolvedBaseColor: ""
    property string dynamicAccentWallpaperTone: "dark"
    property string dynamicAccentStatus: "Manual"
    property string dynamicAccentWallpaperPath: ""
    readonly property string wallpaperTransitionType: Preferences.wallpaperTransitionType
    readonly property real wallpaperTransitionDuration: Preferences.wallpaperTransitionDuration
    readonly property int wallpaperTransitionFps: Preferences.wallpaperTransitionFps
    readonly property string wallpaperPickerStyle: Preferences.wallpaperPickerStyle
    readonly property string colorScheme: Preferences.colorScheme
    readonly property string uiStyle: Preferences.uiStyle
    property int selectedSettingsTab: 0
    property var pendingSearchResult: null

    function openSearchResult(entry) {
        pendingSearchResult = entry;
        selectedSettingsTab = entry.tab;
        searchOverlay.leaveSearch();
        Qt.callLater(jumpToSearchResult);
    }

    function findSearchText(item, titleText) {
        if (!item)
            return null;
        if (item instanceof Text && item.text === titleText)
            return item;
        for (const child of item.children || []) {
            const match = findSearchText(child, titleText);
            if (match)
                return match;
        }
        return null;
    }

    function setMode(next, animate) {
        if (animate && mode === next)
            return;
        mode = next;
        if (next === "browser")
            browserLoaded = true;
        morphGrow.stop();
        morphShrink.stop();
        if (!animate) {
            morph = next === "browser" ? 1 : 0;
            return;
        }
        if (next === "browser")
            morphGrow.restart();
        else
            morphShrink.restart();
        Qt.callLater(focusActiveMode);
    }

    function focusActiveMode() {
        if (!open)
            return;
        if (mode === "browser" && browserLoader.item)
            browserLoader.item.focusEntry();
        else
            panel.forceActiveFocus();
    }

    function openBrowser() {
        if (!open) {
            setMode("browser", false);
            open = true;
            return;
        }
        setMode("browser", true);
    }

    function toggleBrowser() {
        if (open && mode === "browser") {
            closeSettings();
            return;
        }
        openBrowser();
    }

    // Opens the Settings face on a tab and, when `section` names a heading on that page, scrolls to it.
    function openSettingsPage(tab, section) {
        if (searchOverlay.searchActive)
            searchOverlay.leaveSearch();
        if (!open) {
            setMode("settings", false);
            open = true;
        } else {
            setMode("settings", true);
        }
        selectedSettingsTab = tab;
        pendingSearchResult = section ? { "tab": tab, "title": section, "noHighlight": true } : null;
        Qt.callLater(jumpToSearchResult);
        jumpTimer.restart();
    }

    function jumpToSearchResult() {
        const entry = pendingSearchResult;
        if (!entry || !settingsPageLoader.item || selectedSettingsTab !== entry.tab)
            return;
        const match = findSearchText(settingsPageLoader.item, entry.title);
        if (!match) {
            pendingSearchResult = null;
            return;
        }
        let row = match.parent || match;
        for (let ancestor = match.parent; ancestor; ancestor = ancestor.parent) {
            if (ancestor instanceof SettingsCard) {
                row = ancestor;
                break;
            }
        }
        // A bare section heading sits directly in the page column, whose "row" would be the whole page.
        if (entry.noHighlight)
            row = match;
        const position = row.mapToItem(settingsPageLoader, 0, 0);
        const scrollRange = Math.max(0, settingsPageLoader.height - settingsContentScroll.height);
        if (scrollRange > 0)
            settingsContentScroll.ScrollBar.vertical.position = Math.max(0, Math.min(1, position.y / scrollRange * (1 - settingsContentScroll.ScrollBar.vertical.size)));
        if (entry.noHighlight) {
            pendingSearchResult = null;
            return;
        }
        const panelPosition = row.mapToItem(settingsLayer, 0, 0);
        searchHighlight.x = panelPosition.x;
        searchHighlight.y = panelPosition.y;
        searchHighlight.width = row.width;
        searchHighlight.height = row.height;
        searchHighlightFade.stop();
        searchHighlight.opacity = 1;
        searchHighlightTimer.restart();
        pendingSearchResult = null;
    }

    Component.onCompleted: selectedSettingsTab = Preferences.selectedSettingsTab
    onSelectedSettingsTabChanged: Preferences.selectedSettingsTab = selectedSettingsTab
    readonly property int launcherDefaultTab: Preferences.launcherDefaultTab
    readonly property bool workspaceTileSwapEnabled: Preferences.workspaceTileSwapEnabled
    readonly property bool workspaceWindowDragEnabled: Preferences.workspaceWindowDragEnabled
    readonly property string tileSwapTargetMode: Preferences.tileSwapTargetMode
    readonly property string motionLevel: Preferences.motionLevel
    // 0 means "auto": follow the motionLevel-derived default computed in
    // shell.qml. >0 is an explicit override in ms, set via the Compositor
    // tab's Expand/Collapse and Entrance speed sliders.
    readonly property int barResizeDuration: Preferences.barResizeDuration
    readonly property int modalEnterDuration: Preferences.modalEnterDuration
    readonly property bool hyprlandCursorNoWarps: Preferences.hyprlandCursorNoWarps
    readonly property bool autoLockEnabled: Preferences.autoLockEnabled
    readonly property bool soundsEnabled: Preferences.soundsEnabled
    readonly property bool soundAlertsEnabled: Preferences.soundAlertsEnabled
    readonly property bool soundSystemEnabled: Preferences.soundSystemEnabled
    readonly property bool soundFeedbackEnabled: Preferences.soundFeedbackEnabled
    readonly property int autoLockTimeout: Preferences.autoLockTimeout
    readonly property string lidCloseAction: Preferences.lidCloseAction
    readonly property bool presenceLockEnabled: Preferences.presenceLockEnabled
    readonly property string presenceLockDevice: Preferences.presenceLockDevice
    readonly property bool presenceLockBleEnabled: Preferences.presenceLockBleEnabled
    readonly property int presenceLockBleThreshold: Preferences.presenceLockBleThreshold
    readonly property int cursorSize: Preferences.cursorSize


    readonly property var dynamicAccentBaseOptions: ["#1F2A24", "#202A36", "#302638", "#382A24"]

    // Room the entrance overshoot (and the Settings -> browser morph overshoot) needs on each side,
    // in px. The surface is allocated at the browser size plus this on every side and the panel
    // sits centred inside it, so at the peak it grows into the margin instead of being clipped by
    // the Wayland surface, which would square off the rounded corners for those frames.
    readonly property int overshootRoom: Math.ceil(Tokens.wallpaperBrowserWidth * Tokens.modalOvershootRoom / 2) + Tokens.space1

    readonly property int headerHeight: Tokens.settingsHeaderHeight
    readonly property int contentTopMargin: Tokens.settingsContentTop
    readonly property int railWidth: Tokens.settingsRailWidth
    readonly property int contentGapWidth: 22
    readonly property int contentRightMargin: 24
    readonly property var railTabs: [
        { "icon": "palette", "label": "Appearance" },
        { "icon": "image", "label": "Wallpaper" },
        { "icon": "layout-grid", "label": "Workspace" },
        { "icon": "keyboard", "label": "Input" },
        { "icon": "sparkles", "label": "Motion" },
        { "icon": "lock", "label": "Lock & Privacy" },
        { "icon": "monitor", "label": "System" }
    ]
    readonly property var searchIndex: [
        { "title": "Theme", "section": "Theme", "tab": 0, "keywords": "appearance" },
        { "title": "UI Style", "section": "Theme", "tab": 0, "keywords": "classic liquid opaque translucent panels glass" },
        { "title": "Palette", "section": "Theme", "tab": 0, "keywords": "initial current green ember rose violet custom palette" },
        { "title": "Mode", "section": "Theme", "tab": 0, "keywords": "color scheme dark light system" },
        { "title": "Accent", "section": "Accent", "tab": 0, "keywords": "color palette" },
        { "title": "Dynamic Accent", "section": "Accent", "tab": 0, "keywords": "wallpaper color automatic manual" },
        { "title": "Base Color", "section": "Accent", "tab": 0, "keywords": "dynamic accent seed source" },
        { "title": "Blur", "section": "Blur", "tab": 0, "keywords": "background transparency glass" },
        { "title": "Background Blur", "section": "Blur", "tab": 0, "keywords": "transparency glass strength compositor" },
        { "title": "Strength", "section": "Blur", "tab": 0, "keywords": "blur amount intensity" },
        { "title": "Transition", "section": "Transition", "tab": 1, "keywords": "wallpaper effect type awww" },
        { "title": "Duration", "section": "Transition", "tab": 1, "keywords": "transition animation time seconds" },
        { "title": "FPS", "section": "Transition", "tab": 1, "keywords": "transition frame rate performance" },
        { "title": "Open wallpaper deck  ↗", "section": "Wallpaper", "tab": 1, "keywords": "wallpaper browse favorites explore" },
        { "title": "Workspace Overview", "section": "Workspace Overview", "tab": 2, "keywords": "workspaces windows" },
        { "title": "Window Drag", "section": "Workspace Overview", "tab": 2, "keywords": "carry move windows between workspaces" },
        { "title": "Swap Tiling Windows", "section": "Workspace Overview", "tab": 2, "keywords": "drag drop tiled swap" },
        { "title": "Swap Target", "section": "Workspace Overview", "tab": 2, "keywords": "window drop destination" },
        { "title": "Launcher", "section": "Launcher", "tab": 2, "keywords": "quick settings apps files" },
        { "title": "Default Tab", "section": "Launcher", "tab": 2, "keywords": "apps files launcher startup" },
        { "title": "Cursor", "section": "Cursor", "tab": 3, "keywords": "pointer mouse" },
        { "title": "Cursor Size", "section": "Cursor", "tab": 3, "keywords": "pointer scale theme bibata" },
        { "title": "No Cursor Warps", "section": "Cursor", "tab": 3, "keywords": "pointer teleport focus" },
        { "title": "Pointer & Touchpad", "section": "Pointer & Touchpad", "tab": 3, "keywords": "mouse touchpad acceleration sensitivity natural scroll" },
        { "title": "Input Profiles", "section": "Pointer & Touchpad", "tab": 3, "keywords": "pointer touchpad profiles" },
        { "title": "Shortcuts", "section": "Shortcuts", "tab": 3, "keywords": "keyboard keybindings hotkeys" },
        { "title": "All shortcuts", "section": "Shortcuts", "tab": 3, "keywords": "keybindings save reset" },
        { "title": "Applications", "section": "Applications", "tab": 3, "keywords": "shortcuts launch open apps" },
        { "title": "Windows", "section": "Windows", "tab": 3, "keywords": "shortcuts focus move resize close" },
        { "title": "Workspaces", "section": "Workspaces", "tab": 3, "keywords": "shortcuts switch move workspace" },
        { "title": "Media and hardware", "section": "Media and hardware", "tab": 3, "keywords": "shortcuts volume brightness media" },
        { "title": "Screenshots", "section": "Screenshots", "tab": 3, "keywords": "shortcuts capture screen record" },
        { "title": "Motion", "section": "Motion", "tab": 4, "keywords": "animation calm fast speed" },
        { "title": "Animation Speed", "section": "Motion", "tab": 4, "keywords": "motion level calm standard fast" },
        { "title": "Expand / Collapse Speed", "section": "Motion", "tab": 4, "keywords": "bar resize control center duration" },
        { "title": "Duration", "section": "Motion", "tab": 4, "keywords": "bar resize entrance popup timing milliseconds" },
        { "title": "Entrance Speed", "section": "Motion", "tab": 4, "keywords": "modal popup animation" },
        { "title": "Lock", "section": "Lock", "tab": 5, "keywords": "session security" },
        { "title": "Auto Lock", "section": "Lock", "tab": 5, "keywords": "idle timeout screen lock inactivity" },
        { "title": "Lid Close Action", "section": "Lock", "tab": 5, "keywords": "laptop lid suspend sleep lock" },
        { "title": "Proximity Lock", "section": "Lock", "tab": 5, "keywords": "bluetooth phone distance presence away" },
        { "title": "BLE distance lock", "section": "Lock", "tab": 5, "keywords": "bluetooth signal threshold proximity" },
        { "title": "Privacy", "section": "Privacy", "tab": 5, "keywords": "hide sensitive information" },
        { "title": "Privacy Mode", "section": "Privacy", "tab": 5, "keywords": "hide notification text clipboard track" },
        { "title": "Window Covers", "section": "Privacy", "tab": 5, "keywords": "cover screen windows privacy" },
        { "title": "Cover on This Screen Too", "section": "Privacy", "tab": 5, "keywords": "window cover monitor display" },
        { "title": "Power", "section": "Power", "tab": 6, "keywords": "performance profile" },
        { "title": "Performance Mode", "section": "Power", "tab": 6, "keywords": "power profile battery balanced performance" },
        { "title": "Startup", "section": "Startup", "tab": 6, "keywords": "login boot" },
        { "title": "Login Splash", "section": "Startup", "tab": 6, "keywords": "startup screen loading preview" },
        { "title": "Sounds", "section": "Sounds", "tab": 6, "keywords": "audio sound effects chime mute" },
        { "title": "Notification Sounds", "section": "Sounds", "tab": 6, "keywords": "alert message chime do not disturb" },
        { "title": "System Sounds", "section": "Sounds", "tab": 6, "keywords": "charger battery bluetooth device connect" },
        { "title": "Interface Feedback", "section": "Sounds", "tab": 6, "keywords": "volume click drag carry shutter" }
    ]
    readonly property var motionOptions: [
        {
            "label": "Calm",
            "value": "calm"
        },
        {
            "label": "Standard",
            "value": "standard"
        },
        {
            "label": "Fast",
            "value": "fast"
        }
    ]
    // Seconds. Each value needs a listener with the same timeout in
    // ~/.config/hypr/hypridle.conf; scripts/idle-lock.sh locks at 300s
    // for a value that has none. Keep in sync with validAutoLockTimeout()
    // in Preferences.qml.
    readonly property var autoLockTimeoutOptions: [
        { "label": "1 min", "value": 60 },
        { "label": "2 min", "value": 120 },
        { "label": "3 min", "value": 180 },
        { "label": "5 min", "value": 300 },
        { "label": "10 min", "value": 600 },
        { "label": "15 min", "value": 900 },
        { "label": "30 min", "value": 1800 },
        { "label": "1 hour", "value": 3600 }
    ]
    readonly property var lidCloseActionOptions: [
        {
            "label": "Lock & Sleep",
            "value": "lock-suspend"
        },
        {
            "label": "Lock & Display Off",
            "value": "lock-display-off"
        },
        {
            "label": "Lock",
            "value": "lock"
        },
        {
            "label": "Nothing",
            "value": "none"
        }
    ]
    readonly property var swapTargetOptions: [
        {
            "label": "Overlap",
            "value": "overlap"
        },
        {
            "label": "Nearest",
            "value": "nearest"
        }
    ]
    readonly property var uiStyleOptions: [
        { "label": "Classic", "value": "classic" },
        { "label": "Liquid", "value": "liquid" }
    ]
    // Blur passes: each one stacks another dual-kawase pass, doubling the reach (and the GPU cost).
    // None is a single pass with nothing stacked; turning blur off is Strength 0%.
    readonly property var blurPassOptions: [
        { "label": "None", "value": 1 },
        { "label": "Low", "value": 2 },
        { "label": "Medium", "value": 3 },
        { "label": "Strongest", "value": 4 }
    ]
    function blurPassLabel(passes) {
        const option = blurPassOptions.find(entry => entry.value === passes);
        return option ? option.label : passes + " passes";
    }
    readonly property var colorSchemeOptions: [
        { "label": "Dark", "value": "dark" },
        { "label": "Dim", "value": "dim" },
        { "label": "Light", "value": "light" },
        { "label": "Auto", "value": "auto" }
    ]
    readonly property var accentOptions: [
        {
            "label": "Tonal Spot",
            "value": "tonal",
            "selected": true
        },
        {
            "label": "Content",
            "value": "content",
            "selected": false
        },
        {
            "label": "Expressive",
            "value": "expressive",
            "selected": false
        },
        {
            "label": "Fidelity",
            "value": "fidelity",
            "selected": false
        },
        {
            "label": "Fruit Salad",
            "value": "fruit",
            "selected": false
        },
        {
            "label": "Monochrome",
            "value": "monochrome",
            "selected": false
        },
        {
            "label": "Neutral",
            "value": "neutral",
            "selected": false
        },
        {
            "label": "Rainbow",
            "value": "rainbow",
            "selected": false
        }
    ]
    readonly property var wallpaperTransitionOptions: [
        {
            "label": "None",
            "value": "none"
        },
        {
            "label": "Simple",
            "value": "simple"
        },
        {
            "label": "Fade",
            "value": "fade"
        },
        {
            "label": "Left",
            "value": "left"
        },
        {
            "label": "Right",
            "value": "right"
        },
        {
            "label": "Top",
            "value": "top"
        },
        {
            "label": "Bottom",
            "value": "bottom"
        },
        {
            "label": "Wipe",
            "value": "wipe"
        },
        {
            "label": "Wave",
            "value": "wave"
        },
        {
            "label": "Grow",
            "value": "grow"
        },
        {
            "label": "Center",
            "value": "center"
        },
        {
            "label": "Any",
            "value": "any"
        },
        {
            "label": "Outer",
            "value": "outer"
        },
        {
            "label": "Random",
            "value": "random"
        }
    ]
    readonly property var wallpaperPickerStyleOptions: [
        { "label": "Board", "value": "board" },
        { "label": "Classic", "value": "classic" }
    ]
    readonly property var wallpaperTransitionDurationOptions: [
        {
            "label": "0.3s",
            "value": 0.3
        },
        {
            "label": "0.7s",
            "value": 0.7
        },
        {
            "label": "1.0s",
            "value": 1.0
        },
        {
            "label": "1.4s",
            "value": 1.4
        },
        {
            "label": "2.0s",
            "value": 2.0
        }
    ]
    readonly property var wallpaperTransitionFpsOptions: [
        {
            "label": "30",
            "value": 30
        },
        {
            "label": "60",
            "value": 60
        },
        {
            "label": "90",
            "value": 90
        },
        {
            "label": "120",
            "value": 120
        }
    ]

    function fontSize(offset) {
        return Math.max(minFontSize, textSize + offset);
    }

    function cardTitleSize(offset) {
        return fontSize(offset) + 2;
    }


    function applyBlurStrength(strength) {
        const value = strength === undefined ? blurStrength : strength;

        applyingBlurStrength = Math.max(0, Math.min(100, value));
        // Through CompositorConfig, not a Process of its own: an hl.config
        // change damages nothing, so without its damage window the old blur
        // stays on screen wherever nothing else happens to redraw. That window
        // also redraws the blur itself, so a new size/passes goes straight in
        // with no off-then-on step (measured 2026-10-20: same pixels, no gap).
        // The switch alone decides whether blur is drawn; Strength and Passes only shape it.
        if (!Preferences.blurEnabled) {
            CompositorConfig.apply("hl.config({ decoration = { blur = { enabled = false } } }) " + blurLayerRule(false));
            return;
        }
        // Dual-kawase reach is roughly size × 2^passes.
        const geometry = blurGeometry(applyingBlurStrength);
        CompositorConfig.apply("hl.config({ decoration = { blur = { size = " + geometry.size + ", passes = " + geometry.passes + ", enabled = true } } }) " + blurLayerRule(true));
    }

    // window-rules.lua's "blur-quickshell" rule forces blur onto the shell's own layers even with
    // decoration.blur.enabled = false (measured 2026-10-20), so 0% has to switch the rule too.
    // Redeclaring a rule by name replaces it; keep this in step with window-rules.lua.
    function blurLayerRule(on) {
        return "hl.layer_rule({ name = \"blur-quickshell\", match = { namespace = \"^quickshell$\" }, blur = " + on + ", blur_popups = " + on + ", ignore_alpha = 0.01 })";
    }

    // Strength sets the per-pass size; the pass count is its own setting (Low / Medium / Strongest).
    function blurGeometry(strength) {
        return { size: Math.max(1, Math.round(2 + strength / 10)), passes: Math.max(1, Math.min(4, blurPasses)) };
    }

    function setBlurEnabled(enabled) {
        blurEnabledSelected(enabled);
        scheduleBlurApply();
    }

    function scheduleBlurApply() {
        blurApplyTimer.restart();
    }

    function applyHyprlandCursorNoWarps(enabled) {
        hyprlandRuntimeProcess.exec(["hyprctl", "eval", "hl.config({ cursor = { no_warps = " + (enabled ? "true" : "false") + " } })"]);
    }

    function applyCursorSize(size) {
        const value = Math.max(16, Math.min(48, Math.round(Number(size) / 2) * 2));
        cursorSizeProcess.exec([Quickshell.shellDir + "/scripts/set-cursor-size.sh", String(value)]);
    }

    // Expand/collapse (CenterBar resize) and entrance (modal open) speed:
    // "enabled" flips between the auto (0, motionLevel-derived) value shell.qml
    // computes and an explicit override seeded from the current effective value.
    function setBarResizeDurationEnabled(enabled) {
        barResizeDurationSelected(enabled ? (barResizeDuration > 0 ? barResizeDuration : Tokens.durBarResize) : 0);
    }

    function setModalEnterDurationEnabled(enabled) {
        modalEnterDurationSelected(enabled ? (modalEnterDuration > 0 ? modalEnterDuration : Tokens.durModalEnter) : 0);
    }

    function settingsContentHeight() {
        return settingsPageLoader.item ? settingsPageLoader.item.implicitHeight : 1;
    }

    function setHyprlandCursorNoWarps(enabled) {
        hyprlandCursorNoWarpsSelected(enabled);
        applyHyprlandCursorNoWarps(enabled);
    }

    function previewSplash() {
        splashPreviewRequested();
    }

    function setLidCloseAction(action) {
        lidCloseActionSelected(action);
    }

    function setAutoLockEnabled(enabled) {
        autoLockEnabledSelected(enabled);
    }

    function setAutoLockTimeout(seconds) {
        autoLockTimeoutSelected(seconds);
    }

    function setPresenceLockEnabled(enabled) {
        presenceLockEnabledSelected(enabled);
    }

    function setPresenceLockDevice(address) {
        presenceLockDeviceSelected(address);
    }

    function setPresenceLockBleEnabled(enabled) {
        presenceLockBleEnabledSelected(enabled);
    }

    function setPresenceLockBleThreshold(threshold) {
        presenceLockBleThresholdSelected(threshold);
    }

    onOpenChanged: {
        if (open)
            Qt.callLater(focusActiveMode);
    }

    // From the browser face this morphs back to Settings instead of closing.
    function toggle() {
        if (open) {
            if (mode === "browser") {
                setMode("settings", true);
                return;
            }
            closeSettings();
            return;
        }

        setMode("settings", false);
        open = true;
    }

    function closeSettings() {
        if (!open)
            return;

        morphGrow.stop();
        morphShrink.stop();
        open = false;
    }

    anchor.window: anchorWindow
    anchor.rect.x: anchorWindow && anchorWindow.screen ? (anchorWindow.screen.width - implicitWidth) / 2 : 0
    anchor.rect.y: anchorWindow && anchorWindow.screen ? (anchorWindow.screen.height - implicitHeight) / 2 : 0
    implicitWidth: Tokens.wallpaperBrowserWidth + overshootRoom * 2
    implicitHeight: Tokens.wallpaperBrowserHeight + overshootRoom * 2
    color: "transparent"
    // The surface is browser-sized in both faces; only the panel takes input.
    mask: Region {
        x: panel.x
        y: panel.y
        width: panel.width
        height: panel.height
        radius: panel.radius
    }
    // Unmaps immediately on close instead of staying mapped through a QML
    // opacity fade — Hyprland's own fadePopupsOut (window-rules.lua /
    // look-and-feel.lua) now owns the exit animation, since only a real
    // unmap makes the compositor fade the popup's blur along with it.
    visible: open

    HyprlandFocusGrab {
        active: settings.open
        windows: [settings]
        onCleared: settings.closeSettings()
    }

    NumberAnimation {
        id: morphGrow

        target: settings
        property: "morph"
        to: 1
        duration: Tokens.durBarExpand
        easing.type: Tokens.easeEmphasis
        easing.overshoot: Tokens.overshootBar
    }

    NumberAnimation {
        id: morphShrink

        target: settings
        property: "morph"
        to: 0
        duration: Tokens.durBarCollapse
        easing.type: Tokens.easeStandard
    }

    // The page loader needs a layout pass before a section can be scrolled to.
    Timer {
        id: jumpTimer

        interval: 80
        onTriggered: settings.jumpToSearchResult()
    }

    Timer {
        id: blurApplyTimer

        interval: 80
        repeat: false
        onTriggered: settings.applyBlurStrength()
    }

    Process {
        id: hyprlandRuntimeProcess
    }

    Process {
        id: cursorSizeProcess
    }

    Shortcut {
        sequence: "Ctrl+F"
        context: Qt.WindowShortcut
        enabled: settings.settingsActive
        onActivated: searchOverlay.activateSearch()
    }
    function selectTabFromShortcut(index) {
        if (searchOverlay.searchActive)
            searchOverlay.leaveSearch();
        selectedSettingsTab = index;
    }

    function cycleSettingsTab(direction) {
        if (searchOverlay.searchActive)
            searchOverlay.leaveSearch();
        selectedSettingsTab = (selectedSettingsTab + direction + railTabs.length) % railTabs.length;
    }

    Shortcut {
        sequence: "Ctrl+Tab"
        context: Qt.WindowShortcut
        enabled: settings.settingsActive
        onActivated: settings.cycleSettingsTab(1)
    }

    Shortcut {
        // Qt reports Shift+Tab as Backtab on most keyboards.
        sequences: ["Ctrl+Shift+Tab", "Ctrl+Backtab"]
        context: Qt.WindowShortcut
        enabled: settings.settingsActive
        onActivated: settings.cycleSettingsTab(-1)
    }

    Shortcut {
        sequence: "Ctrl+1"
        context: Qt.WindowShortcut
        enabled: settings.settingsActive
        onActivated: settings.selectTabFromShortcut(0)
    }

    Shortcut {
        sequence: "Ctrl+2"
        context: Qt.WindowShortcut
        enabled: settings.settingsActive
        onActivated: settings.selectTabFromShortcut(1)
    }

    Shortcut {
        sequence: "Ctrl+3"
        context: Qt.WindowShortcut
        enabled: settings.settingsActive
        onActivated: settings.selectTabFromShortcut(2)
    }

    Shortcut {
        sequence: "Ctrl+4"
        context: Qt.WindowShortcut
        enabled: settings.settingsActive
        onActivated: settings.selectTabFromShortcut(3)
    }

    Shortcut {
        sequence: "Ctrl+5"
        context: Qt.WindowShortcut
        enabled: settings.settingsActive
        onActivated: settings.selectTabFromShortcut(4)
    }

    Shortcut {
        sequence: "Ctrl+6"
        context: Qt.WindowShortcut
        enabled: settings.settingsActive
        onActivated: settings.selectTabFromShortcut(5)
    }

    Shortcut {
        sequence: "Ctrl+7"
        context: Qt.WindowShortcut
        enabled: settings.settingsActive
        onActivated: settings.selectTabFromShortcut(6)
    }


    Component {
        id: appearancePageComponent

        SettingsAppearancePage {
            settings: settingsRootContext
        }
    }

    Component {
        id: workspacePageComponent

        SettingsWorkspacePage {
            settings: settingsRootContext
        }
    }

    Component {
        id: systemPageComponent

        SettingsSystemPage {
            settings: settingsRootContext
        }
    }

    Component {
        id: wallpaperPageComponent

        SettingsWallpaperPage {
            settings: settingsRootContext
        }
    }

    Component {
        id: inputPageComponent

        SettingsInputPage {
            settings: settingsRootContext
        }
    }

    Component {
        id: motionPageComponent

        SettingsMotionPage {
            settings: settingsRootContext
        }
    }

    Component {
        id: lockPrivacyPageComponent

        SettingsLockPrivacyPage {
            settings: settingsRootContext
        }
    }

    Component {
        id: browserComponent

        WallpaperBrowser {
            settings: settingsRootContext
            active: settings.open && (settings.mode === "browser" || settings.browserOpacity > 0)
            onCloseRequested: settings.closeSettings()
            onSettingsRequested: settings.openSettingsPage(1, "Online Sources")
        }
    }

    Rectangle {
        id: panel

        // Esc reaches this only when no focused child (search field, shortcut
        // recorder) accepted it. Clearing a child's focus leaves the window with
        // no focus item, so focus is handed back here or Esc stops working.
        readonly property Item focusedItem: Window.activeFocusItem
        focus: true
        Keys.onEscapePressed: settings.closeSettings()
        onFocusedItemChanged: {
            if (settings.open && (focusedItem === null || focusedItem === Window.contentItem))
                Qt.callLater(settings.focusActiveMode);
        }
        anchors.centerIn: parent
        width: Math.round(Tokens.settingsPanelWidth + (Tokens.wallpaperBrowserWidth - Tokens.settingsPanelWidth) * settings.morph)
        height: Math.round(Tokens.settingsPanelHeight + (Tokens.wallpaperBrowserHeight - Tokens.settingsPanelHeight) * settings.morph)
        clip: true
        opacity: settings.contentOpacity
        // Same entrance as PowerLaunchpad/WorkspaceCamera/PowerConfirmation,
        // so the settings popup doesn't read as flatter than every other
        // overlay in the shell.
        scale: settings.open ? 1 : Tokens.scaleModalEnter
        radius: settings.barRadius
        color: settings.backgroundColor
        border.color: settings.borderColor
        border.width: Tokens.borderThick

        // Plain NumberAnimation, not *Animator (measured 2026-09-01): grim-burst
        // sampling a fixed patch of this popup on open showed the opacity jump
        // straight from background to the fully-settled value inside a single
        // ~20ms gap and then hold flat for the rest of durModalEnter, i.e.
        // OpacityAnimator/ScaleAnimator snap instead of interpolating here.
        // The identical Animator pattern ramps correctly frame-by-frame on
        // PowerLaunchpad (a PanelWindow/layer-surface, verified with the same
        // method), so this is specific to this PopupWindow's xdg-popup
        // surface not having a render-thread node ready in time on map.
        // NumberAnimation runs on the GUI thread and actually animates.
        Behavior on opacity {
            NumberAnimation {
                duration: settings.open ? Tokens.durModalEnter : Tokens.durMedium
                easing.type: settings.open ? Tokens.easeStandard : Tokens.easeExit
            }
        }

        Behavior on scale {
            NumberAnimation {
                // Unconditional: `visible: open` unmaps the surface the instant
                // the flag flips, so the exit branch was never drawn - and
                // binding easing to the same flag that drives scale is an
                // unordered race that can hand the entrance the exit curve.
                duration: Tokens.durModalEnter
                easing.type: Tokens.easeEmphasis
                easing.overshoot: Tokens.overshootModal
            }
        }

        Item {
            id: settingsLayer

            width: Tokens.settingsPanelWidth
            height: Tokens.settingsPanelHeight
            anchors.centerIn: parent
            opacity: settings.settingsOpacity
            visible: opacity > 0
            enabled: settings.mode === "settings"

            Rectangle {
                height: 1
                radius: 1
                color: Qt.rgba(settings.textColor.r, settings.textColor.g, settings.textColor.b, 0.333)
                opacity: 0.36

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    topMargin: settings.headerHeight
                }
            }

            Row {
                visible: !searchOverlay.searchActive
                height: settings.headerHeight
                spacing: Tokens.space1
                anchors {
                    top: parent.top
                    horizontalCenter: parent.horizontalCenter
                }

                Text {
                    height: parent.height
                    text: "Settings"
                    color: settings.textColor
                    font.family: settings.textFamily
                    font.weight: Tokens.weightTitle
                    font.pixelSize: Tokens.textTitle
                    verticalAlignment: Text.AlignVCenter
                }

                Text {
                    height: parent.height
                    text: "· " + settings.railTabs[settings.selectedSettingsTab].label
                    color: settings.mutedTextColor
                    font.family: settings.textFamily
                    font.weight: Tokens.weightTitle
                    font.pixelSize: Tokens.textTitle
                    verticalAlignment: Text.AlignVCenter
                }
            }

            IconButton {
                buttonSize: Tokens.tileSmall
                iconName: "x"
                iconColor: settings.textColor
                iconSize: Tokens.iconSmall
                backgroundColor: "transparent"
                hoverColor: settings.backgroundColorAlt
                pressedColor: settings.backgroundColorAlt
                borderColor: "transparent"
                hoverBorderWidth: 0
                tooltipText: "Close"
                tooltipDirection: "left"
                tooltipBackgroundColor: settings.backgroundColor
                tooltipBorderColor: settings.borderColor
                tooltipTextColor: settings.textColor
                tooltipTextFamily: settings.textFamily

                anchors {
                    right: parent.right
                    top: parent.top
                    rightMargin: Tokens.padPanel
                    topMargin: Math.round((settings.headerHeight - height) / 2)
                }
                onClicked: settings.toggle()
            }

            Row {
                spacing: 0

                anchors {
                    fill: parent
                    leftMargin: 0
                    rightMargin: settings.contentRightMargin
                    topMargin: settings.contentTopMargin
                    bottomMargin: Tokens.space5
                }

                Item {
                    id: rail

                    width: settings.railWidth
                    height: parent.height

                    Column {
                        anchors.centerIn: parent
                        spacing: Tokens.padPanel

                        Repeater {
                            model: settings.railTabs

                            Rectangle {
                                id: railTab

                                required property int index
                                required property var modelData

                                width: Tokens.settingsRailTabWidth
                                height: Tokens.tileMedium
                                radius: Tokens.radiusTile
                                color: index === settings.selectedSettingsTab ? settings.backgroundColorAlt : "transparent"
                                border.width: 0

                                SvgIcon {
                                    anchors.centerIn: parent
                                    iconName: modelData.icon
                                    iconColor: settings.textColor
                                    iconSize: Tokens.settingsRailIcon
                                    opacity: index === settings.selectedSettingsTab ? 1 : 0.68
                                }

                                MouseArea {
                                    id: railTabMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: settings.selectedSettingsTab = index
                                }

                                MinimalTooltip {
                                    parent: railTab
                                    visible: railTabMouse.containsMouse
                                    text: modelData.label
                                    direction: "right"
                                    backgroundColor: settings.backgroundColor
                                    borderColor: settings.borderColor
                                    textColor: settings.textColor
                                    textFamily: settings.textFamily
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    id: contentDivider

                    width: 1
                    y: settings.headerHeight - settings.contentTopMargin
                    height: parent.height - y + 24
                    color: settings.softBorderColor
                    opacity: 0.58
                }

                Item {
                    width: settings.contentGapWidth
                    height: 1
                }

                ScrollView {
                    id: settingsContentScroll

                    width: parent.width - rail.width - contentDivider.width - settings.contentGapWidth
                    height: parent.height
                    clip: true
                    contentWidth: availableWidth
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: 6
                        padding: 0

                        contentItem: Rectangle {
                            implicitWidth: 3
                            radius: 2
                            color: settings.mutedTextColor
                            opacity: 0.62
                        }

                        background: Item {}
                    }

                    Loader {
                        id: settingsPageLoader

                        width: settingsContentScroll.availableWidth
                        height: (item ? item.implicitHeight : 1) + 18
                        active: true
                        sourceComponent: [appearancePageComponent, wallpaperPageComponent, workspacePageComponent, inputPageComponent, motionPageComponent, lockPrivacyPageComponent, systemPageComponent][settings.selectedSettingsTab]

                        Binding {
                            target: settingsPageLoader.item
                            property: "width"
                            value: settingsContentScroll.availableWidth
                            when: settingsPageLoader.item !== null
                        }

                        onLoaded: Qt.callLater(settings.jumpToSearchResult)

                    }
                }
            }

            SettingsSearch {
                id: searchOverlay
                anchors.fill: parent
                z: 10
                settings: settingsRootContext
                onResultActivated: function(entry) { searchOverlay.settings.openSearchResult(entry); }
            }

            Rectangle {
                id: searchHighlight
                z: 5
                radius: Tokens.radiusCard
                color: settings.activeFillColor
                opacity: 0
            }

            NumberAnimation {
                id: searchHighlightFade
                target: searchHighlight
                property: "opacity"
                to: 0
                duration: Tokens.durSlow * 3
                easing.type: Tokens.easeStandard
            }

            Timer {
                id: searchHighlightTimer
                interval: Tokens.durSlow
                onTriggered: searchHighlightFade.restart()
            }
        }

        Loader {
            id: browserLoader

            width: Tokens.wallpaperBrowserWidth
            height: Tokens.wallpaperBrowserHeight
            anchors.centerIn: parent
            active: settings.browserLoaded
            opacity: settings.browserOpacity
            visible: opacity > 0
            enabled: settings.mode === "browser"
            sourceComponent: browserComponent
        }
    }

}

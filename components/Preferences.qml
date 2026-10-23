pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Add a key here by adding it to defaults, schema, and its property line.
Singleton {
    id: prefs

    readonly property var defaults: ({
        colorScheme: "dark",
        uiStyle: "liquid",
        dynamicAccentEnabled: false,
        dynamicAccentMode: "tonal",
        dynamicAccentColor: "#8FEA63",
        dynamicAccentAltColor: "#78E6B0",
        dynamicAccentTintColor: "#8FEA63",
        dynamicAccentSecondaryColor: "#78E6B0",
        dynamicAccentTertiaryColor: "#D7A6FF",
        dynamicAccentNeutralColor: "#6D746B",
        dynamicAccentSurfaceColor: "#344039",
        dynamicAccentBaseColor: "#1F2A24",
        dynamicAccentBlurParams: null,
        dynamicAccentWallpaperTone: "dark",
        dynamicAccentScheme: "dark",
        dynamicAccentStyle: "liquid",
        dynamicAccentWallpaperPath: "",
        lastWallpaperPath: "",
        wallpaperTransitionType: "fade",
        wallpaperTransitionDuration: 0.7,
        wallpaperTransitionFps: 60,
        wallpaperPickerStyle: "board",
        wallpaperBoardPositions: {},
        wallpaperCrops: {},
        wallpaperOrganizerInbox: ["", "hyprland_wallpapers", "New Folder"],
        wallpaperOrganizerLastJournal: "",
        wallpaperOnlineDisabled: [],
        wallpaperOnlineKeys: ({ unsplash: "", pexels: "", apod: "" }),
        wallpaperOnlineFit: "landscape",
        blurEnabled: true,
        blurStrength: 50,
        panelOpacity: 50,
        blurPasses: 2,
        launcherDefaultTab: 0,
        workspaceTileSwapEnabled: true,
        workspaceWindowDragEnabled: true,
        tileSwapTargetMode: "overlap",
        motionLevel: "standard",
        barResizeDuration: 0,
        modalEnterDuration: 0,
        hyprlandCursorNoWarps: true,
        autoLockEnabled: true,
        autoLockTimeout: 300,
        lidCloseAction: "lock-suspend",
        presenceLockEnabled: false,
        presenceLockDevice: "",
        presenceLockBleEnabled: false,
        presenceLockBleThreshold: -65,
        cursorSize: 24,
        selectedSettingsTab: 0,
        doNotDisturb: false,
        soundsEnabled: true,
        soundAlertsEnabled: true,
        soundSystemEnabled: true,
        soundFeedbackEnabled: true,
        timerAlarmSound: "bell",
        timerStatsDate: "",
        timerStatsSessions: 0,
        timerStatsFocusSeconds: 0,
        nightLightEnabled: false,
        privacyModeEnabled: false,
        privacyCovers: [],
        privacyCoversOnScreen: false,
        playerTargetMode: "Spotify",
        sidePanelWallpaperDir: "/usr/share/wallpapers",
        sidePanelWallpaperViewMode: "favorites",
        favoriteWallpapers: [],
        recentWallpapers: [],
        wallpaperCollections: []
    })

    property string colorScheme: defaults.colorScheme
    property string uiStyle: defaults.uiStyle
    property bool dynamicAccentEnabled: defaults.dynamicAccentEnabled
    property string dynamicAccentMode: defaults.dynamicAccentMode
    property color dynamicAccentColor: defaults.dynamicAccentColor
    property color dynamicAccentAltColor: defaults.dynamicAccentAltColor
    property color dynamicAccentTintColor: defaults.dynamicAccentTintColor
    property color dynamicAccentSecondaryColor: defaults.dynamicAccentSecondaryColor
    property color dynamicAccentTertiaryColor: defaults.dynamicAccentTertiaryColor
    property color dynamicAccentNeutralColor: defaults.dynamicAccentNeutralColor
    property color dynamicAccentSurfaceColor: defaults.dynamicAccentSurfaceColor
    property string dynamicAccentBaseColor: defaults.dynamicAccentBaseColor
    property var dynamicAccentBlurParams: defaults.dynamicAccentBlurParams
    property string dynamicAccentWallpaperTone: defaults.dynamicAccentWallpaperTone
    property string dynamicAccentScheme: defaults.dynamicAccentScheme
    property string dynamicAccentStyle: defaults.dynamicAccentStyle
    property string dynamicAccentWallpaperPath: defaults.dynamicAccentWallpaperPath
    property string lastWallpaperPath: defaults.lastWallpaperPath
    property string wallpaperTransitionType: defaults.wallpaperTransitionType
    property real wallpaperTransitionDuration: defaults.wallpaperTransitionDuration
    property int wallpaperTransitionFps: defaults.wallpaperTransitionFps
    property string wallpaperPickerStyle: defaults.wallpaperPickerStyle
    property var wallpaperBoardPositions: defaults.wallpaperBoardPositions
    property var wallpaperCrops: defaults.wallpaperCrops
    property var wallpaperOrganizerInbox: defaults.wallpaperOrganizerInbox
    property string wallpaperOrganizerLastJournal: defaults.wallpaperOrganizerLastJournal
    property var wallpaperOnlineDisabled: defaults.wallpaperOnlineDisabled
    property var wallpaperOnlineKeys: defaults.wallpaperOnlineKeys
    property string wallpaperOnlineFit: defaults.wallpaperOnlineFit
    property bool blurEnabled: defaults.blurEnabled
    property int blurStrength: defaults.blurStrength
    property int panelOpacity: defaults.panelOpacity
    property int blurPasses: defaults.blurPasses
    property int launcherDefaultTab: defaults.launcherDefaultTab
    property bool workspaceTileSwapEnabled: defaults.workspaceTileSwapEnabled
    property bool workspaceWindowDragEnabled: defaults.workspaceWindowDragEnabled
    property string tileSwapTargetMode: defaults.tileSwapTargetMode
    property string motionLevel: defaults.motionLevel
    property int barResizeDuration: defaults.barResizeDuration
    property int modalEnterDuration: defaults.modalEnterDuration
    property bool hyprlandCursorNoWarps: defaults.hyprlandCursorNoWarps
    property bool autoLockEnabled: defaults.autoLockEnabled
    property int autoLockTimeout: defaults.autoLockTimeout
    property string lidCloseAction: defaults.lidCloseAction
    property bool presenceLockEnabled: defaults.presenceLockEnabled
    property string presenceLockDevice: defaults.presenceLockDevice
    property bool presenceLockBleEnabled: defaults.presenceLockBleEnabled
    property int presenceLockBleThreshold: defaults.presenceLockBleThreshold
    property int cursorSize: defaults.cursorSize
    property int selectedSettingsTab: defaults.selectedSettingsTab
    property bool doNotDisturb: defaults.doNotDisturb
    property bool soundsEnabled: defaults.soundsEnabled
    property bool soundAlertsEnabled: defaults.soundAlertsEnabled
    property bool soundSystemEnabled: defaults.soundSystemEnabled
    property bool soundFeedbackEnabled: defaults.soundFeedbackEnabled
    property string timerAlarmSound: defaults.timerAlarmSound
    property string timerStatsDate: defaults.timerStatsDate
    property int timerStatsSessions: defaults.timerStatsSessions
    property int timerStatsFocusSeconds: defaults.timerStatsFocusSeconds
    property bool nightLightEnabled: defaults.nightLightEnabled
    property bool privacyModeEnabled: defaults.privacyModeEnabled
    property var privacyCovers: defaults.privacyCovers
    property bool privacyCoversOnScreen: defaults.privacyCoversOnScreen
    property string playerTargetMode: defaults.playerTargetMode
    property string sidePanelWallpaperDir: defaults.sidePanelWallpaperDir
    property string sidePanelWallpaperViewMode: defaults.sidePanelWallpaperViewMode
    property var favoriteWallpapers: defaults.favoriteWallpapers
    property var recentWallpapers: defaults.recentWallpapers
    property var wallpaperCollections: defaults.wallpaperCollections
    readonly property var schema: ({
        colorScheme: ({ normalize: raw => ["dark", "dim", "light", "auto"].indexOf(raw) >= 0 ? raw : undefined }),
        uiStyle: ({ normalize: raw => raw === "classic" || raw === "liquid" ? raw : undefined }),
        dynamicAccentEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        dynamicAccentMode: ({ normalize: raw => prefs.validDynamicAccentMode(raw) ? raw : undefined }),
        dynamicAccentColor: ({ normalize: prefs.normalizeHexPreference, serialize: prefs.colorHex }),
        dynamicAccentAltColor: ({ normalize: prefs.normalizeHexPreference, serialize: prefs.colorHex }),
        dynamicAccentTintColor: ({ normalize: prefs.normalizeHexPreference, serialize: prefs.colorHex }),
        dynamicAccentSecondaryColor: ({ normalize: prefs.normalizeHexPreference, serialize: prefs.colorHex }),
        dynamicAccentTertiaryColor: ({ normalize: prefs.normalizeHexPreference, serialize: prefs.colorHex }),
        dynamicAccentNeutralColor: ({ normalize: prefs.normalizeHexPreference, serialize: prefs.colorHex }),
        dynamicAccentSurfaceColor: ({ normalize: prefs.normalizeHexPreference, serialize: prefs.colorHex }),
        dynamicAccentBaseColor: ({ normalize: prefs.normalizeBaseColor }),
        dynamicAccentBlurParams: ({ normalize: prefs.normalizeBlurParams }),
        dynamicAccentWallpaperTone: ({ normalize: raw => raw === "light" || raw === "dark" ? raw : undefined }),
        dynamicAccentScheme: ({ normalize: raw => ["light", "dim", "dark"].indexOf(raw) >= 0 ? raw : undefined }),
        dynamicAccentStyle: ({ normalize: raw => raw === "liquid" || raw === "classic" ? raw : undefined }),
        dynamicAccentWallpaperPath: ({ normalize: raw => typeof raw === "string" ? raw : undefined }),
        lastWallpaperPath: ({ normalize: raw => typeof raw === "string" ? raw : undefined }),
        wallpaperTransitionType: ({ normalize: raw => prefs.validWallpaperTransitionType(raw) ? raw : undefined }),
        wallpaperTransitionDuration: ({ normalize: prefs.normalizeWallpaperDuration }),
        wallpaperTransitionFps: ({ normalize: prefs.normalizeWallpaperFps }),
        wallpaperPickerStyle: ({ normalize: raw => raw === "board" || raw === "classic" ? raw : undefined }),
        wallpaperBoardPositions: ({ normalize: prefs.normalizeWallpaperBoardPositions }),
        wallpaperCrops: ({ normalize: prefs.normalizeWallpaperCrops }),
        wallpaperOrganizerInbox: ({ normalize: prefs.normalizeOrganizerInbox }),
        wallpaperOrganizerLastJournal: ({ normalize: raw => typeof raw === "string" ? raw : undefined }),
        wallpaperOnlineDisabled: ({ normalize: prefs.normalizeOnlineDisabled }),
        wallpaperOnlineKeys: ({ normalize: prefs.normalizeOnlineKeys }),
        wallpaperOnlineFit: ({ normalize: raw => raw === "screen" || raw === "landscape" || raw === "any" ? raw : undefined }),
        blurEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        blurStrength: ({ normalize: prefs.normalizeBlurStrength }),
        panelOpacity: ({ normalize: prefs.normalizeBlurStrength }),
        blurPasses: ({ normalize: raw => typeof raw === "number" ? clamp(Math.round(raw), 1, 4) : undefined }),
        launcherDefaultTab: ({ normalize: prefs.normalizeLauncherTab }),
        workspaceTileSwapEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        workspaceWindowDragEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        tileSwapTargetMode: ({ normalize: raw => raw === "overlap" || raw === "nearest" ? raw : undefined }),
        motionLevel: ({ normalize: raw => ["calm", "standard", "fast"].indexOf(raw) >= 0 ? raw : undefined }),
        barResizeDuration: ({ normalize: prefs.normalizeBarDuration }),
        modalEnterDuration: ({ normalize: prefs.normalizeModalDuration }),
        hyprlandCursorNoWarps: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        autoLockEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        autoLockTimeout: ({ normalize: prefs.normalizeAutoLockTimeout }),
        lidCloseAction: ({ normalize: prefs.normalizeLidCloseAction }),
        presenceLockEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        presenceLockDevice: ({ normalize: prefs.normalizePresenceDevice }),
        presenceLockBleEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        presenceLockBleThreshold: ({ normalize: prefs.normalizePresenceThreshold }),
        cursorSize: ({ normalize: prefs.normalizeCursorSize }),
        selectedSettingsTab: ({ normalize: prefs.normalizeSettingsTab }),
        doNotDisturb: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        soundsEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        soundAlertsEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        soundSystemEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        soundFeedbackEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        timerAlarmSound: ({ normalize: raw => ["bell", "chime", "alarm", "off"].indexOf(raw) >= 0 ? raw : undefined }),
        timerStatsDate: ({ normalize: raw => typeof raw === "string" && /^(\d{4}-\d{2}-\d{2})?$/.test(raw) ? raw : undefined }),
        timerStatsSessions: ({ normalize: raw => typeof raw === "number" && isFinite(raw) ? Math.max(0, Math.round(raw)) : undefined }),
        timerStatsFocusSeconds: ({ normalize: raw => typeof raw === "number" && isFinite(raw) ? Math.max(0, Math.round(raw)) : undefined }),
        nightLightEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        privacyModeEnabled: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        privacyCovers: ({ normalize: raw => PrivacyModeService.sanitizeCovers(raw) }),
        privacyCoversOnScreen: ({ normalize: raw => typeof raw === "boolean" ? raw : undefined }),
        // Validated against the service's own list rather than a literal, so adding a target there does not silently drop restores here.
        playerTargetMode: ({ normalize: prefs.normalizePlayerTargetMode }),
        sidePanelWallpaperDir: ({ normalize: raw => typeof raw === "string" && raw.length > 0 ? raw : undefined }),
        sidePanelWallpaperViewMode: ({ normalize: raw => raw === "favorites" || raw === "explore" ? raw : undefined }),
        favoriteWallpapers: ({ normalize: prefs.normalizeFavoriteWallpapers }),
        recentWallpapers: ({ normalize: prefs.normalizeRecentWallpapers }),
        wallpaperCollections: ({ normalize: prefs.normalizeCollections })
    })
    property bool _ready: false
    readonly property bool ready: _ready

    function clamp(value, min, max) {
        return Math.max(min, Math.min(max, value));
    }

    function normalizeHexPreference(raw) {
        return normalizeHexColor(raw) || undefined;
    }

    function normalizeBlurStrength(raw) {
        return typeof raw === "number" ? clamp(Math.round(raw), 0, 100) : undefined;
    }

    function normalizeLauncherTab(raw) {
        return typeof raw === "number" ? clamp(Math.round(raw), 0, 1) : undefined;
    }

    function normalizeBarDuration(raw) {
        return typeof raw === "number" ? clamp(Math.round(raw), 0, 400) : undefined;
    }

    function normalizeModalDuration(raw) {
        return typeof raw === "number" ? clamp(Math.round(raw), 0, 400) : undefined;
    }

    function normalizePresenceThreshold(raw) {
        return typeof raw === "number" ? clamp(Math.round(raw), -100, -20) : undefined;
    }

    function normalizeCursorSize(raw) {
        return typeof raw === "number" ? clamp(Math.round(raw / 2) * 2, 16, 48) : undefined;
    }

    function normalizeSettingsTab(raw) {
        return typeof raw === "number" ? clamp(Math.round(raw), 0, 6) : undefined;
    }

    function normalizeAutoLockTimeout(raw) {
        return typeof raw === "number" && validAutoLockTimeout(raw) ? raw : undefined;
    }

    function normalizeLidCloseAction(raw) {
        return validLidCloseAction(raw) ? raw : undefined;
    }

    function normalizePlayerTargetMode(raw) {
        return typeof raw === "string" && PlayerTargetService.targets.some(target => target.label === raw) ? raw : undefined;
    }

    function normalizeOnlineDisabled(raw) {
        return Array.isArray(raw) ? raw.filter((id, index) => typeof id === "string" && id.length > 0 && raw.indexOf(id) === index) : undefined;
    }

    function normalizeOnlineKeys(raw) {
        if (!raw || typeof raw !== "object" || Array.isArray(raw))
            return undefined;
        const keys = {};
        for (const name of ["unsplash", "pexels", "apod"])
            keys[name] = typeof raw[name] === "string" ? raw[name].trim() : "";
        return keys;
    }

    function normalizeFavoriteWallpapers(raw) {
        return Array.isArray(raw) ? raw.filter(path => typeof path === "string" && path.length > 0) : undefined;
    }

    function normalizeRecentWallpapers(raw) {
        return Array.isArray(raw) ? raw.filter(path => typeof path === "string" && path.length > 0).slice(0, 12) : undefined;
    }

    // Folders (relative to the wallpaper root) whose images the organizer may move. "" is the root itself.
    function normalizeOrganizerInbox(raw) {
        if (!Array.isArray(raw))
            return undefined;
        const folders = [];
        raw.forEach(folder => {
            if (typeof folder !== "string")
                return;
            const clean = folder.replace(/^\/+|\/+$/g, "");
            if (clean.split("/").indexOf("..") >= 0 || folders.indexOf(clean) >= 0)
                return;
            folders.push(clean);
        });
        return folders;
    }

    function normalizeBaseColor(raw) {
        if (typeof raw === "string" && raw.toLowerCase() === "auto")
            return "auto";
        return normalizeHexColor(raw).toUpperCase() || undefined;
    }

    function normalizeWallpaperDuration(raw) {
        return typeof raw === "number" ? clamp(Math.round(raw * 10) / 10, 0, 5) : undefined;
    }

    function normalizeWallpaperFps(raw) {
        return typeof raw === "number" ? clamp(Math.round(raw), 15, 240) : undefined;
    }

    function normalizeWallpaperBoardPositions(raw) {
        if (!raw || typeof raw !== "object" || Array.isArray(raw))
            return undefined;
        const positions = {};
        for (const path of Object.keys(raw)) {
            const point = raw[path];
            if (path.length > 0 && Array.isArray(point) && point.length === 2
                    && point.every(value => typeof value === "number" && Number.isFinite(value)))
                positions[path] = [point[0], point[1]];
        }
        return positions;
    }

    // { "<original path>": { x, y, w, h, iw, ih } }, integers in pixels of the EXIF-rotated image.
    function normalizeWallpaperCrops(raw) {
        if (!raw || typeof raw !== "object" || Array.isArray(raw))
            return undefined;
        const crops = {};
        for (const path of Object.keys(raw)) {
            const r = raw[path];
            if (path.length === 0 || !r || typeof r !== "object")
                continue;
            const keys = ["x", "y", "w", "h", "iw", "ih"];
            if (!keys.every(k => typeof r[k] === "number" && Number.isFinite(r[k]) && Math.round(r[k]) === r[k]))
                continue;
            if (r.w > 0 && r.h > 0 && r.x >= 0 && r.y >= 0 && r.x + r.w <= r.iw && r.y + r.h <= r.ih)
                crops[path] = { x: r.x, y: r.y, w: r.w, h: r.h, iw: r.iw, ih: r.ih };
        }
        return crops;
    }

    function normalizePresenceDevice(raw) {
        if (typeof raw !== "string")
            return undefined;
        if (raw === "")
            return "";
        return /^([0-9A-F]{2}:){5}[0-9A-F]{2}$/i.test(raw) ? raw.toUpperCase() : undefined;
    }

    function normalizeBlurParams(raw) {
        if (!raw || typeof raw !== "object")
            return undefined;
        const values = [raw.brightness, raw.contrast, raw.vibrancy, raw.noise];
        if (!values.every(value => typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= 2))
            return undefined;
        return { brightness: raw.brightness, contrast: raw.contrast, vibrancy: raw.vibrancy, noise: raw.noise };
    }

    function normalizeCollections(raw) {
        if (!Array.isArray(raw))
            return undefined;
        return raw.filter(collection => collection
                                    && typeof collection.name === "string"
                                    && collection.name.trim().length > 0
                                    && Array.isArray(collection.paths))
            .map(collection => ({
                name: collection.name.trim(),
                paths: collection.paths.filter(path => typeof path === "string" && path.length > 0)
            }));
    }

    function normalizeHexColor(value) {
        if (typeof value !== "string")
            return "";
        if (/^#[0-9A-Fa-f]{6}$/.test(value))
            return value;
        if (/^#[0-9A-Fa-f]{8}$/.test(value))
            return "#" + value.slice(3);
        return "";
    }
    function colorHex(value) {
        if (typeof value === "string")
            return normalizeHexColor(value).toLowerCase();
        const red = Math.round(value.r * 255).toString(16).padStart(2, "0");
        const green = Math.round(value.g * 255).toString(16).padStart(2, "0");
        const blue = Math.round(value.b * 255).toString(16).padStart(2, "0");
        return "#" + red + green + blue;
    }
    function validDynamicAccentMode(mode) {
        return ["tonal", "content", "expressive", "fidelity", "fruit", "monochrome", "neutral", "rainbow"].indexOf(mode) >= 0;
    }
    function validLidCloseAction(action) {
        return ["lock-suspend", "lock-display-off", "lock", "none"].indexOf(action) >= 0;
    }
    // One hypridle listener exists per value. Keep in sync with autoLockTimeoutOptions in Settings.qml.
    function validAutoLockTimeout(seconds) {
        return [60, 120, 180, 300, 600, 900, 1800, 3600].indexOf(seconds) >= 0;
    }
    function migrateLidCloseAction(action) {
        if (action === "suspend")
            return "lock-suspend";
        if (action === "display-off")
            return "lock-display-off";
        return action;
    }
    function validWallpaperTransitionType(type) {
        return ["none", "simple", "fade", "left", "right", "top", "bottom", "wipe", "wave", "grow", "center", "any", "outer", "random"].indexOf(type) >= 0;
    }
    function set(key, value) {
        if (!Object.prototype.hasOwnProperty.call(schema, key))
            return false;
        const normalized = schema[key].normalize(value);
        if (normalized === undefined)
            return false;
        prefs[key] = normalized;
        return true;
    }

    function reset(key) {
        if (Object.prototype.hasOwnProperty.call(defaults, key))
            prefs[key] = defaults[key];
    }

    function defaultValue(key) {
        return defaults[key];
    }

    function serialized(key, value) {
        return schema[key].serialize ? schema[key].serialize(value) : value;
    }

    function isDefault(key) {
        return Object.prototype.hasOwnProperty.call(defaults, key)
                && JSON.stringify(serialized(key, prefs[key])) === JSON.stringify(serialized(key, defaults[key]));
    }

    function save() {
        const data = {};
        for (const key in schema) {
            data[key] = serialized(key, prefs[key]);
            if (key === "selectedSettingsTab")
                data.settingsTabLayoutVersion = 2;
        }
        preferencesFile.setText(JSON.stringify(data, null, 2) + "\n");
    }

    FileView {
        id: preferencesFile
        path: Quickshell.stateDir + "/settings.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }
    Timer { id: saveTimer; interval: 160; repeat: false; onTriggered: prefs.save() }

    function queueDebouncedSave() {
        if (ready)
            saveTimer.restart();
    }

    Component.onCompleted: {
        const rawText = preferencesFile.text();
        if (rawText && rawText.trim().length > 0) {
            try {
                const data = JSON.parse(rawText);
                for (const key in schema) {
                    if (!Object.prototype.hasOwnProperty.call(data, key))
                        continue;
                    let raw = data[key];
                    if (key === "lidCloseAction")
                        raw = migrateLidCloseAction(raw);
                    // The removed Sidebar tab occupied index 2 in the old layout. Shift later pages down while loading an older file; once saved, the version marker keeps current indices stable.
                    if (key === "selectedSettingsTab" && typeof raw === "number") {
                        const tab = Math.round(raw);
                        const version = typeof data.settingsTabLayoutVersion === "number" ? data.settingsTabLayoutVersion : 0;
                        // Maps version 1 tab indices to the version 2 layout.
                        const mapV1ToV2 = value => [0, 2, 6, 3, 4, 1][clamp(value, 0, 5)];
                        if (version >= 2)
                            raw = clamp(tab, 0, 6);
                        else if (version === 1)
                            raw = mapV1ToV2(tab);
                        else {
                            const shifted = tab === 2 ? 0 : clamp(tab > 2 ? tab - 1 : tab, 0, 5);
                            raw = mapV1ToV2(shifted);
                        }
                    }
                    if (key === "lastWallpaperPath" && typeof raw !== "string" && dynamicAccentWallpaperPath.length > 0)
                        raw = dynamicAccentWallpaperPath;
                    const normalized = schema[key].normalize(raw);
                    if (normalized !== undefined)
                        prefs[key] = normalized;
                }
                // Blur used to be off as blurStrength 0; it is its own switch now, so 0 is a real strength.
                if (!Object.prototype.hasOwnProperty.call(data, "blurEnabled") && blurStrength === 0) {
                    blurEnabled = false;
                    blurStrength = defaults.blurStrength;
                }
                if (!Object.prototype.hasOwnProperty.call(data, "lastWallpaperPath") && dynamicAccentWallpaperPath.length > 0)
                    lastWallpaperPath = dynamicAccentWallpaperPath;
            } catch (error) {
                console.warn("Failed to load quickshell settings:", error);
            }
        }
        for (const key in schema) prefs[key + "Changed"].connect(prefs.queueDebouncedSave);
        prefs._ready = true;
        prefs.save();
    }
}

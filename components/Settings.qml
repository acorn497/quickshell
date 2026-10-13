import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

PopupWindow {
    id: settings

    signal themeSelected(string themeName)
    signal wallpaperPickerRequested()
    signal dynamicAccentSelected(bool enabled)
    signal dynamicAccentResampleRequested()
    signal dynamicAccentModeSelected(string mode)
    signal dynamicAccentBaseColorSelected(string colorValue)
    signal wallpaperTransitionTypeSelected(string transitionType)
    signal wallpaperTransitionDurationSelected(real duration)
    signal wallpaperTransitionFpsSelected(int fps)
    signal blurStrengthSelected(int strength)
    signal launcherDefaultTabSelected(int tab)
    signal workspaceTileSwapSelected(bool enabled)
    signal workspaceWindowDragSelected(bool enabled)
    signal tileSwapTargetModeSelected(string mode)
    signal motionLevelSelected(string level)
    signal barResizeDurationSelected(int duration)
    signal modalEnterDurationSelected(int duration)
    signal hyprlandCursorNoWarpsSelected(bool enabled)
    signal autoLockEnabledSelected(bool enabled)
    signal autoLockTimeoutSelected(int seconds)
    signal lidCloseActionSelected(string action)
    signal presenceLockEnabledSelected(bool enabled)
    signal presenceLockDeviceSelected(string address)
    signal presenceLockBleEnabledSelected(bool enabled)
    signal presenceLockBleThresholdSelected(int threshold)
    signal cursorSizeSelected(int size)
    signal splashPreviewRequested()
    signal weatherVideoEnabledSelected(bool enabled)
    signal weatherVideoModeSelected(string kind, string mode)
    signal weatherVideoPathSelected(string kind, string path)
    signal settingsStateChanged(int selectedTab, string expandedKind)
    signal englishInputFocusChanged(bool focused)

    property bool open: false
    property real contentOpacity: open ? 1 : 0
    property var anchorWindow
    readonly property var settingsRootContext: settings

    property color backgroundColor: "#92333F36"
    property color backgroundColorAlt: "#3A596756"
    property color borderColor: "#42FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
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
    property int blurStrength: 50
    property int pendingBlurStrength: blurStrength
    property int applyingBlurStrength: blurStrength
    property bool dynamicAccentEnabled: false
    property string dynamicAccentMode: "tonal"
    property color dynamicAccentColor: "#8FEA63"
    property color dynamicAccentAltColor: "#78E6B0"
    property color dynamicAccentSecondaryColor: "#78E6B0"
    property color dynamicAccentTertiaryColor: "#D7A6FF"
    property color dynamicAccentNeutralColor: "#6D746B"
    property color dynamicAccentSurfaceColor: "#344039"
    property string dynamicAccentBaseColor: "#1F2A24"
    property string dynamicAccentWallpaperTone: "dark"
    property string dynamicAccentStatus: "Manual"
    property string dynamicAccentWallpaperPath: ""
    property string wallpaperTransitionType: "fade"
    property real wallpaperTransitionDuration: 0.7
    property int wallpaperTransitionFps: 60
    property string selectedTheme: "current"
    property int selectedSettingsTab: 0
    property int launcherDefaultTab: 0
    property bool workspaceTileSwapEnabled: true
    property bool workspaceWindowDragEnabled: true
    property string tileSwapTargetMode: "overlap"
    property string motionLevel: "standard"
    // 0 means "auto": follow the motionLevel-derived default computed in
    // shell.qml. >0 is an explicit override in ms, set via the Compositor
    // tab's Expand/Collapse and Entrance speed sliders.
    property int barResizeDuration: 0
    property int pendingBarResizeDuration: barResizeDuration
    property int modalEnterDuration: 0
    property int pendingModalEnterDuration: modalEnterDuration
    property bool hyprlandCursorNoWarps: true
    property bool autoLockEnabled: true
    property int autoLockTimeout: 300
    property string lidCloseAction: "lock-suspend"
    property bool presenceLockEnabled: false
    property string presenceLockDevice: ""
    property bool presenceLockBleEnabled: false
    property int presenceLockBleThreshold: -65
    property int cursorSize: 24
    property int pendingCursorSize: cursorSize
    property bool weatherVideoEnabled: true
    property var weatherVideoModes: ({})
    property var weatherVideoPaths: ({})
    property string expandedWeatherVideoKind: ""

    onBarResizeDurationChanged: pendingBarResizeDuration = barResizeDuration
    onModalEnterDurationChanged: pendingModalEnterDuration = modalEnterDuration

    readonly property var dynamicAccentBaseOptions: ["#1F2A24", "#202A36", "#302638", "#382A24"]

    // Half the room the entrance overshoot needs, in px. The panel is inset by
    // this so that at the peak it grows out to exactly the window edge instead
    // of being clipped by the Wayland surface, which would square off the
    // rounded corners for those frames.
    readonly property int overshootRoom: Math.ceil(Math.max(730, 640) * Tokens.modalOvershootRoom / 2)

    readonly property int headerHeight: 50
    readonly property int contentTopMargin: 72
    readonly property int railWidth: 48
    readonly property int contentGapWidth: 22
    readonly property int contentRightMargin: 24
    readonly property var railTabs: [
        {
            "icon": "palette",
            "label": "Appearance"
        },
        {
            "icon": "layout-grid",
            "label": "Workspace"
        },
        {
            "icon": "monitor",
            "label": "System"
        },
        {
            "icon": "keyboard",
            "label": "Keyboard"
        },
        {
            "icon": "layers",
            "label": "Compositor"
        },
        {
            "icon": "image",
            "label": "Wallpaper"
        }
    ]
    readonly property var weatherVideoOptions: [
        {
            "label": "Default",
            "value": "default",
            "width": 72
        },
        {
            "label": "Custom",
            "value": "custom",
            "width": 76
        }
    ]
    readonly property var weatherVideoRows: [
        {
            "label": "Clear",
            "value": "clear",
            "icon": "sun-dim"
        },
        {
            "label": "Partly",
            "value": "partly",
            "icon": "cloud-sun"
        },
        {
            "label": "Cloud",
            "value": "cloud",
            "icon": "cloudy"
        },
        {
            "label": "Fog",
            "value": "fog",
            "icon": "cloud-fog"
        },
        {
            "label": "Rain",
            "value": "rain",
            "icon": "umbrella"
        },
        {
            "label": "Snow",
            "value": "snow",
            "icon": "snowflake"
        },
        {
            "label": "Storm",
            "value": "storm",
            "icon": "tornado"
        }
    ]
    readonly property var motionOptions: [
        {
            "label": "Calm",
            "value": "calm",
            "width": 58
        },
        {
            "label": "Standard",
            "value": "standard",
            "width": 82
        },
        {
            "label": "Fast",
            "value": "fast",
            "width": 54
        }
    ]
    // Seconds. Each value needs a listener with the same timeout in
    // ~/.config/hypr/hypridle.conf; scripts/idle-lock.sh locks at 300s
    // for a value that has none. Keep in sync with validAutoLockTimeout()
    // in shell.qml.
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
            "value": "overlap",
            "width": 76
        },
        {
            "label": "Nearest",
            "value": "nearest",
            "width": 72
        }
    ]
    readonly property var uiStyleOptions: [
        {
            "label": "Glass",
            "width": 52,
            "selected": false
        },
        {
            "label": "Liquid",
            "width": 58,
            "selected": true
        },
        {
            "label": "Classic",
            "width": 60,
            "selected": false
        }
    ]
    readonly property var themeOptions: [
        {
            "label": "Initial",
            "value": "initial",
            "width": 66
        },
        {
            "label": "Current",
            "value": "current",
            "width": 72
        }
    ]
    readonly property var accentOptions: [
        {
            "label": "Tonal Spot",
            "value": "tonal",
            "width": 76,
            "selected": true
        },
        {
            "label": "Content",
            "value": "content",
            "width": 68,
            "selected": false
        },
        {
            "label": "Expressive",
            "value": "expressive",
            "width": 80,
            "selected": false
        },
        {
            "label": "Fidelity",
            "value": "fidelity",
            "width": 62,
            "selected": false
        },
        {
            "label": "Fruit Salad",
            "value": "fruit",
            "width": 76,
            "selected": false
        },
        {
            "label": "Monochrome",
            "value": "monochrome",
            "width": 88,
            "selected": false
        },
        {
            "label": "Neutral",
            "value": "neutral",
            "width": 64,
            "selected": false
        },
        {
            "label": "Rainbow",
            "value": "rainbow",
            "width": 68,
            "selected": false
        }
    ]
    readonly property var wallpaperTransitionOptions: [
        {
            "label": "None",
            "value": "none",
            "width": 56
        },
        {
            "label": "Simple",
            "value": "simple",
            "width": 64
        },
        {
            "label": "Fade",
            "value": "fade",
            "width": 56
        },
        {
            "label": "Left",
            "value": "left",
            "width": 52
        },
        {
            "label": "Right",
            "value": "right",
            "width": 58
        },
        {
            "label": "Top",
            "value": "top",
            "width": 50
        },
        {
            "label": "Bottom",
            "value": "bottom",
            "width": 72
        },
        {
            "label": "Wipe",
            "value": "wipe",
            "width": 56
        },
        {
            "label": "Wave",
            "value": "wave",
            "width": 60
        },
        {
            "label": "Grow",
            "value": "grow",
            "width": 60
        },
        {
            "label": "Center",
            "value": "center",
            "width": 68
        },
        {
            "label": "Any",
            "value": "any",
            "width": 50
        },
        {
            "label": "Outer",
            "value": "outer",
            "width": 60
        },
        {
            "label": "Random",
            "value": "random",
            "width": 76
        }
    ]
    readonly property var wallpaperTransitionDurationOptions: [
        {
            "label": "0.3s",
            "value": 0.3,
            "width": 56
        },
        {
            "label": "0.7s",
            "value": 0.7,
            "width": 56
        },
        {
            "label": "1.0s",
            "value": 1.0,
            "width": 56
        },
        {
            "label": "1.4s",
            "value": 1.4,
            "width": 56
        },
        {
            "label": "2.0s",
            "value": 2.0,
            "width": 56
        }
    ]
    readonly property var wallpaperTransitionFpsOptions: [
        {
            "label": "30",
            "value": 30,
            "width": 48
        },
        {
            "label": "60",
            "value": 60,
            "width": 48
        },
        {
            "label": "90",
            "value": 90,
            "width": 48
        },
        {
            "label": "120",
            "value": 120,
            "width": 56
        }
    ]

    function fontSize(offset) {
        return Math.max(minFontSize, textSize + offset);
    }

    function cardTitleSize(offset) {
        return fontSize(offset) + 2;
    }

    onBlurStrengthChanged: pendingBlurStrength = blurStrength
    onCursorSizeChanged: pendingCursorSize = cursorSize
    onSelectedSettingsTabChanged: settingsStateChanged(selectedSettingsTab, expandedWeatherVideoKind)
    onExpandedWeatherVideoKindChanged: settingsStateChanged(selectedSettingsTab, expandedWeatherVideoKind)

    function applyBlurStrength(strength) {
        const value = strength === undefined ? pendingBlurStrength : strength;

        applyingBlurStrength = Math.max(0, Math.min(100, value));
        blurEnableTimer.stop();
        // Through CompositorConfig, not a Process of its own: an hl.config
        // change damages nothing, so without its damage window the old blur
        // stays on screen wherever nothing else happens to redraw.
        CompositorConfig.apply("hl.config({ decoration = { blur = { enabled = false } } })");

        if (applyingBlurStrength > 0)
            blurEnableTimer.restart();
    }

    function setBlurEnabled(enabled) {
        pendingBlurStrength = enabled ? 50 : 0;
        blurStrengthSelected(pendingBlurStrength);
        blurApplyTimer.restart();
    }

    function setBlurFromPosition(x, width) {
        pendingBlurStrength = Math.max(0, Math.min(100, Math.round((x / width) * 100)));
    }

    function commitBlurStrength() {
        blurStrengthSelected(pendingBlurStrength);
        blurApplyTimer.restart();
    }

    function applyHyprlandCursorNoWarps(enabled) {
        hyprlandRuntimeProcess.exec(["hyprctl", "eval", "hl.config({ cursor = { no_warps = " + (enabled ? "true" : "false") + " } })"]);
    }

    function setCursorSizeFromPosition(x, width) {
        const ratio = Math.max(0, Math.min(1, x / width));
        pendingCursorSize = Math.max(16, Math.min(48, Math.round((16 + ratio * 32) / 2) * 2));
    }

    function commitCursorSize() {
        cursorSizeSelected(pendingCursorSize);
        applyCursorSize(pendingCursorSize);
    }

    function applyCursorSize(size) {
        const value = Math.max(16, Math.min(48, Math.round(Number(size) / 2) * 2));
        cursorSizeProcess.exec([Quickshell.shellDir + "/scripts/set-cursor-size.sh", String(value)]);
    }

    // Expand/collapse (CenterBar resize) and entrance (modal open) speed:
    // "enabled" flips between the auto (0, motionLevel-derived) value shell.qml
    // computes and an explicit override, seeded from whatever Tokens is
    // currently showing so the slider doesn't jump on toggle. Slider drag
    // buffers into pending* and commits on release, same split as Cursor Size.
    function setBarResizeDurationEnabled(enabled) {
        pendingBarResizeDuration = enabled ? (barResizeDuration > 0 ? barResizeDuration : Tokens.durBarResize) : 0;
        barResizeDurationSelected(pendingBarResizeDuration);
    }

    function setBarResizeDurationFromPosition(x, width) {
        const ratio = Math.max(0, Math.min(1, x / width));
        pendingBarResizeDuration = Math.max(80, Math.min(400, Math.round(80 + ratio * 320)));
    }

    function commitBarResizeDuration() {
        barResizeDurationSelected(pendingBarResizeDuration);
    }

    function setModalEnterDurationEnabled(enabled) {
        pendingModalEnterDuration = enabled ? (modalEnterDuration > 0 ? modalEnterDuration : Tokens.durModalEnter) : 0;
        modalEnterDurationSelected(pendingModalEnterDuration);
    }

    function setModalEnterDurationFromPosition(x, width) {
        const ratio = Math.max(0, Math.min(1, x / width));
        pendingModalEnterDuration = Math.max(100, Math.min(400, Math.round(100 + ratio * 300)));
    }

    function commitModalEnterDuration() {
        modalEnterDurationSelected(pendingModalEnterDuration);
    }

    function settingsContentHeight() {
        return settingsPageLoader.item ? settingsPageLoader.item.implicitHeight : 1;
    }

    function weatherVideoModeFor(kind) {
        return weatherVideoModes && weatherVideoModes[kind] ? weatherVideoModes[kind] : "default";
    }

    function weatherVideoPathFor(kind) {
        return weatherVideoPaths && weatherVideoPaths[kind] ? weatherVideoPaths[kind] : "";
    }

    function defaultWeatherVideoPath(kind) {
        const videoKind = kind === "partly" ? "cloud" : kind;
        return "~/.config/quickshell/assets/weather-video/" + videoKind + ".webm";
    }

    function registeredWeatherVideoPath(kind) {
        if (weatherVideoModeFor(kind) === "custom") {
            const path = weatherVideoPathFor(kind);
            return path.length > 0 ? path : "No custom video set";
        }
        return defaultWeatherVideoPath(kind);
    }

    function weatherVideoSourceFor(kind) {
        if (weatherVideoModeFor(kind) === "custom") {
            const path = weatherVideoPathFor(kind);
            if (path.length === 0)
                return "";
            return path.charAt(0) === "/" ? "file://" + path : "file:///" + path;
        }

        const videoKind = kind === "partly" ? "cloud" : kind;
        return Qt.resolvedUrl("../assets/weather-video/" + videoKind + ".webm");
    }

    function toggleWeatherVideoPreview(kind) {
        expandedWeatherVideoKind = expandedWeatherVideoKind === kind ? "" : kind;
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

    function toggle() {
        if (open) {
            closeSettings();
            return;
        }

        open = true;
    }

    function closeSettings() {
        if (!open)
            return;

        open = false;
    }

    anchor.window: anchorWindow
    anchor.rect.x: anchorWindow && anchorWindow.screen ? (anchorWindow.screen.width - implicitWidth) / 2 : 0
    anchor.rect.y: anchorWindow && anchorWindow.screen ? (anchorWindow.screen.height - implicitHeight) / 2 : 0
    implicitWidth: 730
    implicitHeight: 640
    color: "transparent"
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

    Timer {
        id: blurApplyTimer

        interval: 80
        repeat: false
        onTriggered: settings.applyBlurStrength()
    }

    Timer {
        id: blurEnableTimer

        interval: 70
        repeat: false
        onTriggered: {
            const size = Math.max(1, Math.round(2 + settings.applyingBlurStrength / 8));
            CompositorConfig.apply("hl.config({ decoration = { blur = { size = " + size + ", enabled = true } } })");
        }
    }

    Process {
        id: hyprlandRuntimeProcess
    }

    Process {
        id: cursorSizeProcess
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
        id: keybindingsPageComponent

        SettingsKeybindingsPage {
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
        id: compositorPageComponent

        SettingsCompositorPage {
            settings: settingsRootContext
        }
    }

    Rectangle {
        id: panel

        anchors.fill: parent
        anchors.margins: settings.overshootRoom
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

        Rectangle {
            height: 1
            radius: 1
            color: "#55FFFFFF"
            opacity: 0.36

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                topMargin: settings.headerHeight
            }
        }

        Text {
            id: title

            height: settings.headerHeight
            text: "Settings"
            color: settings.textColor
            font.family: settings.textFamily
            font.weight: Tokens.weightTitle
            font.pixelSize: Tokens.textTitle
            verticalAlignment: Text.AlignVCenter

            anchors {
                top: parent.top
                horizontalCenter: parent.horizontalCenter
            }
        }

        IconButton {
            buttonSize: Tokens.tileSmall
            iconName: "x"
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

                            width: 36
                            height: Tokens.tileMedium
                            radius: Tokens.radiusTile
                            color: index === settings.selectedSettingsTab ? settings.backgroundColorAlt : "transparent"
                            border.width: 0

                            SvgIcon {
                                anchors.centerIn: parent
                                iconName: modelData.icon
                                iconSize: 19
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
                    sourceComponent: settings.selectedSettingsTab === 0 ? appearancePageComponent : settings.selectedSettingsTab === 1 ? workspacePageComponent : settings.selectedSettingsTab === 2 ? systemPageComponent : settings.selectedSettingsTab === 3 ? keybindingsPageComponent : settings.selectedSettingsTab === 4 ? compositorPageComponent : wallpaperPageComponent

                    Binding {
                        target: settingsPageLoader.item
                        property: "width"
                        value: settingsContentScroll.availableWidth
                        when: settingsPageLoader.item !== null
                    }

                }
            }
        }
    }

}

pragma Singleton

import QtQuick
import Quickshell

// Night light: a warm colour matrix applied at display scanout.
//
// Done with hyprsunset (hyprland-ctm-control) rather than a screen shader. A
// shader tints the composited frame itself, so screen shares and screenshots
// carried the warm tint too, and fading it needed damage tracking and VFR
// switched off for the length of the fade. The colour matrix only affects what
// goes to the monitor: captures keep the original colours and the fade is just
// a series of temperature changes.
//
// assets/night-light.sh does the work (starts the hyprsunset daemon on demand
// and ramps the temperature). It is launched detached, so a shell reload
// neither cuts a fade short nor drops the tint, and a newer call takes over
// from wherever the previous ramp had got to.
//
// State is deliberately not read back from the compositor: shell.qml restores
// `enabled` from settings.json and applies it unconditionally at startup.
//
// Usage from any file: `NightLightService.enabled`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    property bool enabled: false

    readonly property string scriptPath: Quickshell.shellDir + "/assets/night-light.sh"

    // The per-channel multiply hyprsunset produces at the script's 4000K, here
    // so the UI can show what the mode does. Keep in step with `warm` in
    // night-light.sh.
    readonly property real tintRed: 1
    readonly property real tintGreen: 0.807
    readonly property real tintBlue: 0.651

    // The screen shader this replaced is kept by the compositor across shell
    // restarts, so it is cleared once per start.
    property bool legacyCleared: false

    function tint(base) {
        return Qt.rgba(base.r * tintRed, base.g * tintGreen, base.b * tintBlue, base.a);
    }

    function toggle() {
        enabled = !enabled;
    }

    function apply() {
        if (!legacyCleared) {
            legacyCleared = true;
            CompositorConfig.apply("hl.config({ decoration = { screen_shader = \"\" } })");
        }
        Quickshell.execDetached([scriptPath, enabled ? "on" : "off"]);
    }

    onEnabledChanged: apply()

}

pragma Singleton

import QtQuick
import Quickshell

// Night light: a warm tint over the whole composited output.
//
// Done with Hyprland's decoration:screen_shader rather than a gamma daemon
// (hyprsunset/wlsunset/gammastep) because none of them are installed here, and
// a toggle in the panel that silently does nothing when its daemon is missing
// is worse than no toggle. The shader is a file this repo ships, so the
// feature has no dependency outside the compositor itself.
//
// This owns the option outright - disabling clears it rather than restoring
// whatever was there before. Nothing else in this config sets a screen shader
// and hyprland.lua leaves it unset, so there is nothing to preserve.
//
// State is deliberately not read back from the compositor. hyprctl getoption
// would tell us the path, but not whether *we* set it, and the shell has to
// come up knowing its own toggle state anyway - so shell.qml restores
// `enabled` from settings.json and applies it unconditionally at startup,
// which also unsticks a tint left behind by a shell that died while on.
//
// Usage from any file: `NightLightService.enabled`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    property bool enabled: false

    readonly property string shaderPath: Quickshell.shellDir + "/assets/shaders/night-light.frag"

    // The per-channel multiply in night-light.frag, duplicated here so the UI
    // can show what the mode actually does. Keep the two in step: a control
    // that previews the wrong warmth is worse than one that previews nothing.
    readonly property real tintRed: 1
    readonly property real tintGreen: 0.82
    readonly property real tintBlue: 0.58

    function tint(base) {
        return Qt.rgba(base.r * tintRed, base.g * tintGreen, base.b * tintBlue, base.a);
    }

    function toggle() {
        enabled = !enabled;
    }

    // CompositorConfig owns the hyprctl call, the queueing and the damage
    // window - see the long note there for why setting this option is not
    // enough on its own to get it onto the whole screen.
    function apply() {
        CompositorConfig.apply("hl.config({ decoration = { screen_shader = \"" + (enabled ? shaderPath : "") + "\" } })");
    }

    onEnabledChanged: apply()

}

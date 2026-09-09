pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Runtime compositor options, for the ones that change pixels Hyprland has
// already composited: the night-light screen shader, blur, the window border
// accent.
//
// `hyprctl keyword` does not work against the native Lua config (it reports
// "keyword can't work with non-legacy parsers"), so every option goes in
// through `hyprctl eval 'hl.config({...})'`, which is what a runtime edit of
// hyprland.lua would call anyway.
//
// The reason this is a singleton rather than three inline Process calls is
// the damage window below. Hyprland only re-renders regions that something
// has *damaged*, and setting an option through the Lua API damages nothing -
// so the new value lands only where the compositor happens to repaint next
// and everything else keeps the pixels it already had. Turning night light on
// tinted the screen in torn patches until a mouse move repaired it.
//
// `hl.dsp.force_renderer_reload()` alone was not enough: it schedules a
// monitor reload for the next tick, but so does hl.config, and when the
// reload's full damage is consumed in a frame where the option has not landed
// yet the redraw is wasted. So the change is bracketed by turning damage
// tracking off entirely for a moment - every frame in that window redraws the
// whole output, which is exactly the guarantee the reload was supposed to
// give - and the reload is kept as the thing that gets a frame scheduled at
// all on an otherwise idle screen.
//
// Usage from any file: `CompositorConfig.apply("hl.config({ ... })")`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    // Hyprland's default. Deliberately a constant rather than something read
    // back from `hyprctl getoption`: the only way the live value is ever 0 is
    // if a previous shell died inside the window below, and reading that back
    // would latch the broken state in permanently. Nothing in ~/.config/hypr
    // sets this option, so the default is the whole truth.
    readonly property int damageTracking: 2
    // Long enough for the change to reach the whole output - roughly 15 frames
    // at 60Hz. Short enough that the untracked-damage cost is not something
    // anyone can feel.
    readonly property int settleMs: 250

    // Expressions waiting on the single Process below. A queue rather than a
    // "pending" flag because the callers are not independent: the blur slider
    // fires a disable and an enable 70ms apart, and dropping either one leaves
    // the compositor disagreeing with the panel.
    property var pending: []

    function apply(expression) {
        pending.push(expression);
        pump();
    }

    function pump() {
        if (applyProcess.running || pending.length === 0)
            return ;

        const expression = pending.shift();
        settleTimer.restart();
        applyProcess.exec(["hyprctl", "eval", "hl.config({ debug = { damage_tracking = 0 } }) " + expression + " hl.dsp.force_renderer_reload()"]);
    }

    Process {
        id: applyProcess

        onExited: root.pump()
    }

    // Restarted by every apply(), so a burst of them holds the window open
    // rather than closing it between two halves of one visual change.
    Timer {
        id: settleTimer

        interval: root.settleMs
        onTriggered: {
            if (applyProcess.running || root.pending.length > 0) {
                settleTimer.restart();
                return ;
            }
            restoreProcess.exec(["hyprctl", "eval", "hl.config({ debug = { damage_tracking = " + root.damageTracking + " } })"]);
        }
    }

    Process {
        id: restoreProcess
    }

}

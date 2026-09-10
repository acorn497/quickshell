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
// `debug:vfr` goes off in the same window. Damage tracking decides how much of
// a frame is redrawn; VFR decides whether there is a frame at all. With it on,
// an idle desktop presents almost nothing, so an *animated* change (the night
// light fade) advances in one or two visible steps and reads as a snap rather
// than a transition. Note that this is invisible to screenshots: wlr-screencopy
// renders the monitor into the copy buffer on demand, so grim always sees the
// correct instantaneous frame no matter what was actually presented. Both this
// and the tearing above have to be judged on screen.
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
    // Same reasoning: `debug:vfr` is on by default and nothing in
    // ~/.config/hypr sets it, so the window restores it to on unconditionally.
    readonly property bool vfr: true
    // Default hold. Long enough for the change to reach the whole output -
    // roughly 15 frames at 60Hz. Short enough that the untracked-damage cost is
    // not something anyone can feel. Callers whose change is *animated* rather
    // than instant pass their own, longer hold (see NightLightService).
    readonly property int settleMs: 250
    // How often the hold is re-checked. Only bounds how late the restore can
    // be, so it does not have to be tight.
    readonly property int pollMs: 80

    // Wall-clock instant the damage window may close at, as the latest deadline
    // any in-flight caller asked for. A deadline rather than a restartable
    // timer because two calls with different holds overlap: restarting a timer
    // would let a short one cut a long one short.
    property double holdUntil: 0

    // Expressions waiting on the single Process below. A queue rather than a
    // "pending" flag because the callers are not independent: the blur slider
    // fires a disable and an enable 70ms apart, and dropping either one leaves
    // the compositor disagreeing with the panel.
    property var pending: []
    property var currentRequest: null

    function apply(expression, holdMs, onApplied) {
        pending.push({ expression: expression, holdMs: holdMs === undefined ? settleMs : holdMs, onApplied: onApplied });
        pump();
    }

    function pump() {
        if (applyProcess.running || restoreProcess.running || pending.length === 0)
            return ;

        currentRequest = pending.shift();
        applyProcess.exec(["hyprctl", "eval", "hl.config({ debug = { damage_tracking = 0, vfr = false } }) " + currentRequest.expression + " hl.dsp.force_renderer_reload()"]);
    }

    Process {
        id: applyProcess

        onExited: (exitCode, exitStatus) => {
            const request = root.currentRequest;
            root.currentRequest = null;
            root.holdUntil = Math.max(root.holdUntil, Date.now() + request.holdMs);
            if (request.onApplied)
                request.onApplied(exitCode === 0 && exitStatus === 0);
            root.pump();
        }
    }

    // Runs only while a hold is outstanding, so an idle shell polls nothing.
    Timer {
        interval: root.pollMs
        repeat: true
        running: root.holdUntil > 0
        onTriggered: {
            if (applyProcess.running || root.pending.length > 0 || Date.now() < root.holdUntil)
                return ;

            root.holdUntil = 0;
            restoreProcess.exec(["hyprctl", "eval", "hl.config({ debug = { damage_tracking = " + root.damageTracking + ", vfr = " + (root.vfr ? "true" : "false") + " } })"]);
        }
    }

    Process {
        id: restoreProcess
        onExited: root.pump()
    }

}

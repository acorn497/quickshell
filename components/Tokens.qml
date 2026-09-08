pragma Singleton

import QtQuick
import Quickshell

// Design tokens for the whole shell.
//
// Everything visual that is a *number* lives here: spacing, corner radii, type
// scale, icon sizes, control heights. Colors stay in AppTheme.qml because they
// are theme-dependent and already threaded through as properties.
//
// Usage from any file: `Tokens.space3`, `Tokens.radiusCard`, `Tokens.textBody`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    // ---- Spacing -----------------------------------------------------------
    // 4px base grid. space3 (12) is the default gap between siblings,
    // space4 (16) separates groups, space2 (8) is for tight inline rows.
    readonly property int space0: 2
    readonly property int space1: 4
    readonly property int space2: 8
    readonly property int space3: 12
    readonly property int space4: 16
    readonly property int space5: 24
    readonly property int space6: 32

    // Inset applied inside a card or panel before its content starts.
    readonly property int padCard: 12
    readonly property int padRow: 10
    readonly property int padPanel: 14

    // ---- Corner radii ------------------------------------------------------
    // Nested surfaces step down: panel 18 > card 14 > row 12 > tile 10 > chip 8.
    readonly property int radiusChip: 8
    readonly property int radiusTile: 10
    readonly property int radiusRow: 12
    readonly property int radiusCard: 14
    readonly property int radiusPanel: 18
    readonly property int radiusBar: 22

    // ---- Type scale --------------------------------------------------------
    // Fixed steps. The old fontSize(n) helper clamped at 11px, which collapsed
    // six distinct sizes into one and flattened the title/caption hierarchy.
    readonly property int textCaption: 11
    readonly property int textSmall: 12
    readonly property int textBody: 13
    readonly property int textBodyLarge: 15
    readonly property int textTitle: 17
    readonly property int textHeading: 22
    readonly property int textDisplay: 42
    // Roughly half textDisplay, for a subordinate readout sharing its
    // baseline (SlidingClock's seconds digits against hh:mm).
    readonly property int textDisplaySmall: 21

    // Weights, so the same role reads the same everywhere.
    readonly property int weightBody: Font.Normal
    readonly property int weightEmphasis: Font.Medium
    readonly property int weightTitle: Font.DemiBold
    readonly property int weightDisplay: Font.Bold

    // ---- Icons -------------------------------------------------------------
    readonly property int iconSmall: 14
    readonly property int iconMedium: 16
    readonly property int iconLarge: 18

    // Leading badge tile that holds an icon inside a row.
    readonly property int tileSmall: 28
    readonly property int tileMedium: 34

    // ---- Controls ----------------------------------------------------------
    readonly property int controlSmall: 26
    readonly property int controlMedium: 32
    readonly property int controlLarge: 36

    // Standard list row height (icon tile + title + subtitle).
    readonly property int rowHeight: 58
    readonly property int rowHeightCompact: 46

    // ---- Structure ---------------------------------------------------------
    readonly property int barHeight: 44
    // CenterBar expanded (control-center) size. Width started as the side
    // panel's footprint rotated 90deg; height is tuned to the tallest
    // column's actual content (right column: battery/VPN row + two toggle
    // rows + slider pair) plus a comfortable bottom margin, not derived
    // from a fixed ratio.
    readonly property int controlCenterWidth: 676
    readonly property int controlCenterHeight: 316
    readonly property int backButtonHeight: 36
    readonly property int backButtonWidth: 112
    readonly property int pageHeaderHeight: 82
    // Distance from the top of a side-panel page to the top of its content
    // card: back button + gap + header + gap.
    readonly property int pageContentTop: backButtonHeight + space3 + pageHeaderHeight + space3

    readonly property int borderThin: 1
    readonly property int borderThick: 2

    // ---- Control center (expanded CenterBar) body ---------------------------
    // CPU/MEM CircularGauge footprint and the volume/brightness vertical
    // slider track, named here so the layout's density can be retuned in one
    // place instead of scattered literals across ControlCenter.qml.
    readonly property int gaugeDiameter: 104
    readonly property int sliderTrackWidth: 26
    readonly property int sliderTrackHeight: 76

    // ---- Motion ------------------------------------------------------------
    // shell.qml assigns motionLevel once at startup and whenever the setting
    // changes, so every overlay can honour it. Previously only
    // WorkspaceManager did, and the power menu / confirmation / toast ran on 17
    // different hardcoded durations that ignored the setting entirely.
    property string motionLevel: "standard"

    readonly property int durFast: motionLevel === "fast" ? 60 : motionLevel === "calm" ? 120 : 90
    readonly property int durMedium: motionLevel === "fast" ? 75 : motionLevel === "calm" ? 150 : 115
    readonly property int durSlow: motionLevel === "fast" ? 120 : motionLevel === "calm" ? 220 : 170
    readonly property int durFade: motionLevel === "fast" ? 60 : motionLevel === "calm" ? 120 : 95

    // Overlay entrance (PowerLaunchpad / WorkspaceManager / Settings / SidePanel
    // content). Deliberately longer than durMedium: at 60Hz a 115ms entrance is
    // only ~7 rendered frames, so a single dropped frame — measured at roughly
    // 2/sec while other GPU clients are busy — swallows ~14% of the animation
    // and reads as a visible stutter. ~210ms gives it 12-13 frames of headroom.
    // Exits keep using durMedium: the overlay windows unmap the instant `open`
    // goes false, so the compositor (fadePopupsOut/layersOut) draws them out.
    // Not readonly: Settings > Compositor lets the user override this beyond
    // the motionLevel-derived default. shell.qml recomputes and reassigns
    // this whenever motionLevel or the override setting changes (mirroring
    // how it drives motionLevel itself); the expression below only supplies
    // the fallback value before that first assignment happens.
    property int durModalEnter: motionLevel === "fast" ? 140 : motionLevel === "calm" ? 280 : 210

    // CenterBar's neutral resize duration: what a collapsed-width change
    // rides (a status icon appearing, the clock's text getting wider). Not
    // readonly for the same reason as durModalEnter above - shell.qml
    // reassigns it from motionLevel and the Compositor tab's override.
    property int durBarResize: motionLevel === "fast" ? 120 : motionLevel === "calm" ? 240 : 180

    // The collapsed <-> control-center transition, derived from durBarResize
    // so the Compositor tab's override still scales the whole choreography
    // from one slider. Expanding is the longer half: it has to grow the
    // panel *and* land content in it, while collapsing only has to get out
    // of the way.
    readonly property int durBarExpand: Math.round(durBarResize * 1.1)
    readonly property int durBarCollapse: Math.round(durBarResize * 0.78)

    readonly property int easeStandard: Easing.OutCubic
    readonly property int easeExit: Easing.InCubic
    // Symmetric ease for long travels that start and end offscreen, where a
    // decelerate-only curve reads as an abrupt start (the lock curtain).
    readonly property int easeInOut: Easing.InOutCubic
    // Decelerate-with-settle, for a surface that grows into place (the
    // control center). Only ever paired with overshootBar below - Easing's
    // default OutBack overshoot of 1.70158 puts the peak 10% past the
    // target, which on the control center's 272px of vertical travel is a
    // 27px bounce.
    readonly property int easeEmphasis: Easing.OutBack
    readonly property real overshootBar: 0.75
    // Easing.OutBack peaks at 1 + 4s^3/(27(s+1)^2) of the travel for
    // overshoot s; ~2% here. Exposed so shell.qml can give the bar's layer
    // surface exactly that much headroom without duplicating the math - the
    // surface has to be a constant height (see the implicitHeight comment
    // there), so anything the overshoot reaches past it is simply clipped.
    readonly property real overshootBarPeak: 4 * Math.pow(overshootBar, 3) / (27 * Math.pow(overshootBar + 1, 2))
}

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
    readonly property int backButtonHeight: 36
    readonly property int backButtonWidth: 112
    readonly property int pageHeaderHeight: 82
    // Distance from the top of a side-panel page to the top of its content
    // card: back button + gap + header + gap.
    readonly property int pageContentTop: backButtonHeight + space3 + pageHeaderHeight + space3

    readonly property int borderThin: 1
    readonly property int borderThick: 2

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

    readonly property int easeStandard: Easing.OutCubic
    readonly property int easeExit: Easing.InCubic
}

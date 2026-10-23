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
    // ---- Settings ---------------------------------------------------------
    readonly property int settingsRowHeight: 54
    readonly property int settingsRowInset: 18
    readonly property int settingsLabelWidth: 140
    readonly property int settingsHeaderHeight: 50
    readonly property int settingsContentTop: 72
    readonly property int settingsRailWidth: 48
    readonly property int settingsRailTabWidth: 36
    readonly property int settingsRailIcon: 19
    readonly property int settingsToggleLabelWidth: 74
    readonly property int settingsWideLabelWidth: 154
    readonly property int settingsSliderLabelWidth: 92
    readonly property int settingsSliderThumbSize: 12
    readonly property int settingsSliderHitMargin: 7
    readonly property int settingsPillPadding: 32
    // Settings and the online wallpaper browser share one popup window: the surface is allocated at
    // the browser size and the panel inside animates between the two sizes.
    readonly property int settingsPanelWidth: 730
    readonly property int settingsPanelHeight: 640
    readonly property int wallpaperBrowserWidth: 1440
    readonly property int wallpaperBrowserHeight: 820
    readonly property int wallpaperBrowserHeaderHeight: 60
    readonly property int wallpaperBrowserRailWidth: 188
    readonly property int wallpaperBrowserGridGap: 10
    readonly property int wallpaperBrowserColumns: 5
    readonly property int wallpaperBrowserHintHeight: 44
    readonly property int wallpaperBrowserHeroHeight: 300
    readonly property int wallpaperBrowserSearchWidth: 480
    readonly property int wallpaperBrowserTitleWidth: 200
    // Icon-to-title gap shared by every settings row, whatever contentSpacing its controls use.
    readonly property int settingsIconGap: space2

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
    // column's actual content, not derived from a fixed ratio.
    //
    // ControlCenter gets this in full (the header row it replaces has faded
    // out by then), and its body another 2 * padPanel below that, so the
    // number here is 28 more than the content it has to hold.
    // Measured (2026-09-09):
    //   centre 371 - SYSTEM label, gauge pair, two graphs, media panel at its
    //                128px floor
    //   left   380 - in a six-week month; 362 in a five-week one
    // so the binding constraint is the left column in May/August-shaped
    // months, and anything under 408 clips the left column's bottom group.
    // None of that is visible from this file: **measure the columns before
    // touching this number.**
    // Only the left column is a hard stack. The centre and right ones each pin
    // their last card to the bottom and stretch it (the media panel, the
    // sliders), so above their floors they absorb whatever is left over rather
    // than constraining this.
    readonly property int controlCenterWidth: 676
    // The panel's one fixed height, same for every tab (Overview/
    // Notifications/Connectivity/Volume) - it does not resize on tab switch.
    // Unchanged from before tabs existed: content (394) + padPanel*2 (28).
    // The tab rail (controlCenterRailWidth/Gap below) is vertical and spends
    // width, not height, so bodyRow's tuned column math above never had to
    // be touched - see the note at the top of ControlCenter.qml's contentRow.
    readonly property int controlCenterHeight: 422
    // Vertical rail on the panel's left edge (icon-only buttons, same
    // convention as the old side panel's launchpad rail) that switches
    // between Overview and the three ported pages. Width + the gap before
    // bodyRow/the pages is subtracted from bodyRow.width the same way the
    // side panel's own rail width used to be - the three columns reflow to
    // it via their existing fractions rather than needing new math.
    readonly property int controlCenterRailWidth: controlSmall
    // space3, matching bodyRow's own inter-column gap - every structural
    // gap in the panel is the same 12px now.
    readonly property int controlCenterRailGap: space3
    // The mockup's 40px title row rounds up to the shell's 44px bar grid;
    // pages keep the standard space3 gap between this row and their cards.
    readonly property int pageHeaderHeight: barHeight
    readonly property real sectionLetterSpacing: 1.4
    readonly property real disabledControlOpacity: 0.4
    readonly property real lockIdleDimOpacity: 0.35
    readonly property int wifiSummaryWidth: 224
    readonly property int wifiSignalGraphHeight: controlLarge
    readonly property int wifiSignalGridLines: 3
    readonly property int timerSidebarWidth: 244
    readonly property int timerDialDiameter: space6 * 6
    readonly property int timerRingStroke: borderThin + borderThick
    readonly property int timerRingStartAngle: -90
    readonly property int timerRingSweepAngle: 360
    // These slots stay fixed through idle, running, paused and break phases.
    readonly property int timerPresetsHeight: 120
    readonly property int timerCycleHeight: 108

    readonly property int borderThin: 1
    readonly property int borderThick: 2

    readonly property int notificationCompactWidth: 360
    readonly property int notificationExpandedWidth: 400
    readonly property int notificationMaximumWidth: 600
    readonly property int notificationCompactHeight: 48
    readonly property int notificationExpandedHeight: 168
    readonly property int notificationPreviewSize: 32
    readonly property int notificationExpandedPreviewSize: 56
    // Max width a non-square preview may widen to (height stays capped at the
    // sizes above) so a landscape image gets real width instead of a
    // letterboxed square, without the compact/expanded card growing unbounded.
    readonly property int notificationPreviewMaxWidth: 96
    readonly property int notificationExpandedPreviewMaxWidth: 168

    // Floating wallpaper deck; the full-screen surface stays fixed in size.
    readonly property int wallpaperCardWidth: 440
    readonly property real wallpaperCardAspect: 16 / 10
    readonly property real wallpaperCardStep: 0.48
    readonly property real wallpaperCardShrink: 0.12
    readonly property int wallpaperCardAngle: 8
    readonly property int wallpaperCardDrop: 24
    readonly property int wallpaperDeckBottom: 112
    readonly property int wallpaperThumbWidth: 180
    readonly property int wallpaperFolderHeight: 156
    readonly property int wallpaperWheelThreshold: 60
    readonly property int wallpaperSelectedLift: 18
    readonly property int wallpaperInfoWidth: 520

    // ---- Control center (expanded CenterBar) body ---------------------------
    // CPU/MEM CircularGauge footprint and the volume/brightness vertical
    // slider track, named here so the layout's density can be retuned in one
    // place instead of scattered literals across ControlCenter.qml.
    // Was 104. Grown as far as centerColumn's own width allows for the
    // curved TEMP/USAGE/RAM/SWAP arc labels to have a thicker ring to sit
    // in - measured live (2026-09-18): centerColumn.width is ~253.6px, and
    // the gauge pair's Row spacing was tightened from space5 to space3 to
    // buy a little more of that back (see the Row below). 118 leaves ~6px
    // of slack at that width; going further would need to eat into
    // leftColumnFraction/rightColumnFraction, not just this number - width,
    // not the media panel's height, is what actually caps this. The height
    // this adds is reclaimed for free from the media panel, which stretches
    // to fill whatever centerColumn doesn't use (measured: 182px before,
    // comfortably above its own ~128px floor either way).
    readonly property int gaugeDiameter: 118
    // Wide enough to hold iconMedium inside the track's lower end and to be a
    // comfortable drag target - the icon used to sit under the track as a
    // caption, which let the track itself be a 26px ribbon.
    readonly property int sliderTrackWidth: 38
    // Floor, not the actual height: the slider card stretches to the column's
    // baseline and hands the sliders whatever is left (see the card's comment
    // in ControlCenter.qml). This only bites on a monitor short enough that
    // maxExpandedHeight caps the panel.
    readonly property int sliderTrackHeight: 76
    // Disk/network rolling graph. Short enough that the DISK and NET rows
    // together stay subordinate to the CPU/MEM gauges above them.
    readonly property int sparklineHeight: 22
    readonly property int mediaSleeveSize: 80
    readonly property int mediaRecordSize: 76
    readonly property int mediaRecordRotationDuration: 10000
    readonly property int mediaPanelHeight: 148
    // One week row of MiniCalendar, and the diameter of the marker behind
    // today. Not square with the cell: the grid is seven columns wide across
    // the left column (~26px each), and seven square rows of that would make
    // the calendar taller than everything else in the column put together.
    readonly property int calendarRowHeight: 18
    // MiniCalendar's month header. Taller than a week row because it also has
    // to be the hit target for the two chevrons that flank it.
    readonly property int calendarHeaderHeight: 22

    // ---- Motion ------------------------------------------------------------
    // shell.qml assigns motionLevel once at startup and whenever the setting
    // changes, so every overlay can honour it. Previously only
    // the old workspace overview did, and the power menu / confirmation / toast ran on 17
    // different hardcoded durations that ignored the setting entirely.
    property string motionLevel: "standard"

    readonly property int durFast: motionLevel === "fast" ? 60 : motionLevel === "calm" ? 120 : 90
    readonly property int durMedium: motionLevel === "fast" ? 75 : motionLevel === "calm" ? 150 : 115
    readonly property int durSlow: motionLevel === "fast" ? 120 : motionLevel === "calm" ? 220 : 170
    readonly property int durFade: motionLevel === "fast" ? 60 : motionLevel === "calm" ? 120 : 95
    readonly property int durNightLight: 600
    readonly property int nightLightFrameInterval: 32

    // Overlay entrance (PowerLaunchpad / WorkspaceCamera / Settings / Control
    // Center content). Deliberately longer than durMedium: at 60Hz a 115ms entrance is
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

    // Wallpaper Board — values measured from the approved round 2 mockup.
    readonly property int wallpaperBoardSpineWidth: 40
    readonly property int wallpaperBoardSpineInset: 8          // Gap between spine and screen edge.
    readonly property int wallpaperBoardEdgeMargin: 72         // Board content inset from the screen edges.
    // The bottom-right keycap hint rows (wallpaper board, overview, lock screen) share one placement.
    readonly property int keyHintRightMargin: wallpaperBoardEdgeMargin
    readonly property int keyHintBottomMargin: space4
    readonly property int wallpaperBoardTopMargin: 96
    readonly property int wallpaperBoardTrayHeight: 200        // Stack tray along the bottom.
    readonly property int wallpaperBoardPhotoWidth: 236        // Image area of a printed 16:9 photo.
    readonly property int wallpaperBoardPhotoHeight: 133
    readonly property int wallpaperBoardPrintBorder: 6
    readonly property int wallpaperBoardPinSize: 12
    readonly property int wallpaperBoardSlots: 18              // Six columns by three rows.
    readonly property int wallpaperBoardColumns: 6
    readonly property int wallpaperBoardJitter: 18
    readonly property real wallpaperBoardMaxTilt: 4
    readonly property real wallpaperBoardFanTilt: 3
    readonly property real wallpaperBoardCarryTilt: 5
    // Drawer folders (WallpaperBoardFolder): tab on top, prints inside, front flap from frontTop.
    readonly property int wallpaperBoardFolderWidth: 168
    readonly property int wallpaperBoardFolderHeight: 136
    readonly property int wallpaperBoardFolderTabHeight: 18
    readonly property int wallpaperBoardFolderPhotoWidth: 140
    readonly property int wallpaperBoardFolderFrontTop: 62
    readonly property int wallpaperBoardFolderGap: 22
    readonly property int wallpaperBoardDragThreshold: 6
    // MultiEffect blur radius. The mockup's CSS blur(12px) is a 12px standard deviation that visibly
    // spreads ~3x that; a 12 here was barely visible on screen (2026-10-19).
    readonly property int wallpaperBoardBackdropBlur: 40
    readonly property real wallpaperBoardBackdropDim: 0.30
    readonly property int viewfinderBracketInset: 48
    readonly property int viewfinderBracketArm: 56
    readonly property int viewfinderScrimHeight: 240
    property int wallpaperBoardCurtainDuration: motionLevel === "fast" ? 240 : motionLevel === "calm" ? 480 : 360
    property int wallpaperBoardLiftDuration: motionLevel === "fast" ? 280 : motionLevel === "calm" ? 560 : 420
    property int wallpaperBoardFanDuration: motionLevel === "fast" ? 190 : motionLevel === "calm" ? 370 : 280
    property int wallpaperBoardFanStagger: motionLevel === "fast" ? 20 : motionLevel === "calm" ? 40 : 30
    property int wallpaperBoardFlashDuration: motionLevel === "fast" ? 140 : motionLevel === "calm" ? 260 : 200
    // Wallpaper Board motion pass (M1-M27, 2026-10-19). Ambient motion (sway, parallax) is
    // off at "calm": it never stops, and calm exists for people who want a still screen.
    readonly property bool wallpaperBoardAmbientMotion: motionLevel !== "calm"
    property int wallpaperBoardDropStagger: motionLevel === "fast" ? 15 : motionLevel === "calm" ? 35 : 25
    property int wallpaperBoardDropDuration: motionLevel === "fast" ? 220 : motionLevel === "calm" ? 420 : 320
    property int wallpaperBoardPinDuration: motionLevel === "fast" ? 120 : motionLevel === "calm" ? 220 : 160
    // Slowed twice on request (2026-10-19, 320 -> 560 -> 800): faster read as a blink rather than
    // blades closing.
    property int wallpaperBoardShutterDuration: motionLevel === "fast" ? 600 : motionLevel === "calm" ? 1080 : 800
    // Long enough to read as a lens racking focus; 260 felt like a glitch (user, 2026-10-19).
    property int wallpaperBoardFocusPullDuration: motionLevel === "fast" ? 360 : motionLevel === "calm" ? 680 : 520
    property int wallpaperBoardHudStagger: motionLevel === "fast" ? 25 : motionLevel === "calm" ? 55 : 40
    readonly property int wallpaperBoardSwayPeriod: 5200       // ms per sway cycle; slow enough to read as air, not shaking
    readonly property real wallpaperBoardSwayAmount: 0.3       // degrees
    readonly property real wallpaperBoardLeanMax: 2            // degrees a photo leans toward the cursor
    readonly property int wallpaperBoardLeanRadius: 260        // px from a photo's centre where the lean starts
    readonly property int wallpaperBoardParallax: 10           // px the backdrop drifts against the cursor
    readonly property int wallpaperBoardCurtainOvershoot: 12   // px a gathered window travels past its spine
    readonly property int wallpaperBoardDropHeight: 40         // px a photo falls from when it is pinned on open

    // Wallpaper Organizer ("Light Table") — page geometry measured from the approved mockup (1920x1080 stage).
    readonly property int wallpaperOrganizerStageWidth: 1920
    readonly property int wallpaperOrganizerStageHeight: 1080
    readonly property int wallpaperOrganizerTableX: 64
    readonly property int wallpaperOrganizerTableY: 72
    readonly property int wallpaperOrganizerTableWidth: 1792
    readonly property int wallpaperOrganizerTableHeight: 780
    readonly property int wallpaperOrganizerTableRadius: 18
    readonly property int wallpaperOrganizerFrameInset: 6      // Dark frame around the lit surface.
    readonly property int wallpaperOrganizerGridStep: 40
    readonly property int wallpaperOrganizerBoxWidth: 168
    readonly property int wallpaperOrganizerBoxHeight: 128
    readonly property int wallpaperOrganizerBoxGap: 16
    readonly property int wallpaperOrganizerBoxY: 900
    readonly property int wallpaperOrganizerMaxBoxes: 9        // Eight fixed boxes plus one user box.
    readonly property int wallpaperOrganizerBinX: 1720
    readonly property int wallpaperOrganizerBinWidth: 120
    readonly property int wallpaperOrganizerBinHeight: 140
    readonly property int wallpaperOrganizerSlideWidth: 156
    readonly property int wallpaperOrganizerSlideHeight: 116
    readonly property int wallpaperOrganizerWindowWidth: 128
    readonly property int wallpaperOrganizerWindowHeight: 72
    readonly property int wallpaperOrganizerFlickerDuration: 420
    readonly property int wallpaperOrganizerCloseLightsDuration: 200
    readonly property int wallpaperOrganizerRoomFadeDuration: 180
    readonly property int wallpaperOrganizerLightDuration: 120
    readonly property int wallpaperOrganizerLightSlowDuration: 300
    readonly property int wallpaperOrganizerMarkDuration: 260
    readonly property int wallpaperOrganizerLidDuration: 320
    readonly property int wallpaperOrganizerLidStagger: 60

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

    // Modal entrance (PowerLaunchpad / Settings / PowerConfirmation).
    // Matches what the control center's *body* does -
    // easeStandard, not easeEmphasis: the overshoot there is on the bar's
    // width/height, the one surface whose geometry actually grows. These have
    // fixed-size windows, so a scale that peaks past 1 would push the panel
    // outside its own surface and square off the rounded corners for the few
    // frames it is over.
    //
    // Was 0.985 in each file, which over durModalEnter is a sub-pixel move on
    // anything smaller than the Settings window and read as a plain fade.
    readonly property real scaleModalEnter: 0.96
    // Popups overshoot their resting size slightly and settle back. Much
    // larger than overshootBar because OutBack's overshoot is a fraction of
    // the *travel*: on the bar's 272px of growth 0.75 (~2%) is 5.5px, but on
    // a 0.04 scale change it would be 0.0008. 3.0 peaks 25% of the travel
    // past the target, i.e. scale ~1.010.
    readonly property real overshootModal: 3.0
    readonly property real overshootModalPeak: 4 * Math.pow(overshootModal, 3) / (27 * Math.pow(overshootModal + 1, 2))
    // Fraction of its own size a popup reaches past its resting bounds at the
    // peak. A popup whose panel fills its window must inset the panel by half
    // of this on each side - the Wayland surface clips anything outside it, so
    // otherwise the border squares off at the corners for those frames.
    readonly property real modalOvershootRoom: overshootModalPeak * (1 - scaleModalEnter)
}

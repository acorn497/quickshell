import QtQuick

QtObject {
    property string colorScheme: "dark"
    property string uiStyle: "liquid"
    property string dynamicAccentScheme: "dark"
    property bool dynamicAccentEnabled: false
    property color dynamicAccentColor: "#8FEA63"
    property color dynamicAccentAltColor: "#78E6B0"
    property color dynamicAccentTintColor: "#8FEA63"
    property color dynamicAccentSecondaryColor: "#78E6B0"
    property color dynamicAccentTertiaryColor: "#D7A6FF"
    property color dynamicAccentNeutralColor: "#6D746B"
    property color dynamicAccentSurfaceColor: "#344039"
    property string dynamicAccentWallpaperTone: "dark"
    // Settings → Blur → Panel Opacity. 50 keeps each scheme's tuned panel alpha.
    property int panelOpacity: 50

    // Bright glass: the liquid light scheme. Light text on a brighter panel, no dark text or buttons.
    readonly property bool brightScheme: colorScheme === "light" && uiStyle !== "classic"
    // Classic light is the only scheme that draws dark text and buttons.
    readonly property bool lightScheme: colorScheme === "light" && uiStyle === "classic"
    // Light-text glass family: dim, plus the bright liquid light scheme.
    readonly property bool dimScheme: colorScheme === "dim" || brightScheme
    readonly property bool useDynamic: dynamicAccentEnabled && dynamicAccentScheme === colorScheme
    // Opaque Classic panels never show the wallpaper, so a bright one needs no extra contrast.
    readonly property bool useLightWallpaperContrast: uiStyle !== "classic" && !lightScheme && !dimScheme && dynamicAccentEnabled && dynamicAccentWallpaperTone === "light"
    readonly property color surface: dynamicAccentSurfaceColor
    readonly property color darkerSurface: Qt.darker(surface, 1.05)
    function withAlpha(colorValue, alpha) { return Qt.rgba(colorValue.r, colorValue.g, colorValue.b, alpha); }
    readonly property color lightWallpaperControlColor: Qt.lighter(dynamicAccentSurfaceColor, 1.16)
    readonly property color lightForegroundColor: "#F4FAEE"
    readonly property color darkForegroundColor: "#172016"

    function linearChannel(value) {
        return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
    }

    function luminance(colorValue) {
        return 0.2126 * linearChannel(colorValue.r) + 0.7152 * linearChannel(colorValue.g) + 0.0722 * linearChannel(colorValue.b);
    }

    function contrastRatio(first, second) {
        const bright = Math.max(first, second);
        const dark = Math.min(first, second);
        return (bright + 0.05) / (dark + 0.05);
    }

    function readableForeground(fillColor) {
        const fillLuma = luminance(fillColor);
        const light = lightForegroundColor;
        const dark = darkForegroundColor;
        return contrastRatio(fillLuma, luminance(light)) >= contrastRatio(fillLuma, luminance(dark)) ? light : dark;
    }

    readonly property color liquidBackgroundLevelAColor: lightScheme ? (useDynamic ? withAlpha(surface, 0.78) : "#C7C3C8C0") : dimScheme ? (useDynamic ? withAlpha(surface, brightScheme ? 0.84 : 0.82) : brightScheme ? "#D6737A71" : "#D1585E57") : dynamicAccentEnabled ? Qt.rgba(dynamicAccentSurfaceColor.r, dynamicAccentSurfaceColor.g, dynamicAccentSurfaceColor.b, useLightWallpaperContrast ? 0.78 : 0.58) : "#92333F36"
    // Below 50 the panel alpha falls toward 40% of the tuned value, above 50 it rises toward opaque, so
    // the default stays exactly the look each scheme was tuned for.
    function scaledPanelAlpha(alpha) {
        const v = Math.max(0, Math.min(100, panelOpacity));
        return v <= 50 ? alpha * (0.4 + 0.6 * v / 50) : alpha + (1 - alpha) * (v - 50) / 50;
    }
    property color backgroundLevelAColor: uiStyle === "classic" ? Qt.rgba(liquidBackgroundLevelAColor.r, liquidBackgroundLevelAColor.g, liquidBackgroundLevelAColor.b, 1) : withAlpha(liquidBackgroundLevelAColor, scaledPanelAlpha(liquidBackgroundLevelAColor.a))
    property color backgroundLevelBColor: lightScheme ? (useDynamic ? withAlpha(Qt.darker(surface, 1.05), 0.55) : "#8CB4BAB1") : dimScheme ? (useDynamic ? (brightScheme ? withAlpha(Qt.lighter(surface, 1.12), 0.42) : withAlpha(Qt.lighter(surface, 1.08), 0.40)) : brightScheme ? "#6B8A9289" : "#667A8278") : dynamicAccentEnabled ? useLightWallpaperContrast ? Qt.rgba(lightWallpaperControlColor.r, lightWallpaperControlColor.g, lightWallpaperControlColor.b, 0.76) : Qt.rgba(dynamicAccentNeutralColor.r, dynamicAccentNeutralColor.g, dynamicAccentNeutralColor.b, 0.28) : "#3A596756"
    property color segmentColor: lightScheme ? (useDynamic ? withAlpha(accentTintColor, 0.18) : "#2E1B5214") : dimScheme ? (useDynamic ? withAlpha(accentTintColor, 0.16) : "#29A5F07C") : dynamicAccentEnabled ? Qt.rgba(accentTintColor.r, accentTintColor.g, accentTintColor.b, useLightWallpaperContrast ? 0.28 : 0.14) : "#248FEA63"
    // Tinted by the sampled accent instead of plain white, so panel edges
    // belong to the wallpaper's palette like every other surface does. Same
    // alphas as the static values they replace (0x42 = 0.26, 0x22 = 0.13), and
    // the accent is guaranteed light by the sampler's contrast pass, so this
    // still reads as a bright edge rather than a coloured smear.
    property color borderColor: lightScheme ? (useDynamic ? withAlpha(accentColor, 0.28) : "#2E000000") : dimScheme ? (useDynamic ? withAlpha(accentColor, brightScheme ? 0.34 : 0.30) : brightScheme ? "#59FFFFFF" : "#4DFFFFFF") : dynamicAccentEnabled ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.26) : "#42FFFFFF"
    property color softBorderColor: lightScheme ? (useDynamic ? withAlpha(accentColor, 0.15) : "#1A000000") : dimScheme ? (useDynamic ? withAlpha(accentColor, brightScheme ? 0.18 : 0.15) : brightScheme ? "#2EFFFFFF" : "#26FFFFFF") : dynamicAccentEnabled ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.13) : "#22FFFFFF"
    property color textColor: lightScheme ? "#161C17" : dimScheme ? "#F7FBF3" : "#F4FAEE"
    property color mutedTextColor: lightScheme ? "#3F4941" : dimScheme ? "#E0E8DA" : "#C8D9C1"
    property color accentColor: lightScheme ? (useDynamic ? dynamicAccentColor : "#1B5214") : dimScheme ? (useDynamic ? dynamicAccentColor : "#A5F07C") : dynamicAccentEnabled ? dynamicAccentColor : "#8FEA63"
    // For low-alpha translucent fills/washes (segmentColor, activeFillColor's
    // dark-wallpaper branch, and anywhere else a component wants a soft tint
    // instead of a solid-reading accent) - accentColor itself is tuned for
    // WCAG contrast as text/icon/border, which is fine at full opacity but
    // reads as an oversaturated smear once laid down at 0.1-0.3 alpha. Static
    // (non-dynamic) theme reuses accentColor: the hand-tuned default palette
    // was already chosen to work at those alphas, this split only matters
    // once contrast-boosting enters the picture via sampling.
    property color accentTintColor: lightScheme ? (useDynamic ? dynamicAccentTintColor : accentColor) : dimScheme ? (useDynamic ? dynamicAccentTintColor : accentColor) : dynamicAccentEnabled ? dynamicAccentTintColor : accentColor
    property color accentAltColor: lightScheme ? (useDynamic ? dynamicAccentAltColor : "#14503F") : dimScheme ? (useDynamic ? dynamicAccentAltColor : "#8EEDC0") : dynamicAccentEnabled ? dynamicAccentAltColor : "#78E6B0"
    property color secondaryAccentColor: lightScheme ? (useDynamic ? dynamicAccentSecondaryColor : "#14503F") : dimScheme ? (useDynamic ? dynamicAccentSecondaryColor : "#8EEDC0") : dynamicAccentEnabled ? dynamicAccentSecondaryColor : "#78E6B0"
    property color tertiaryAccentColor: lightScheme ? (useDynamic ? dynamicAccentTertiaryColor : "#5A2E91") : dimScheme ? (useDynamic ? dynamicAccentTertiaryColor : "#E0B8FF") : dynamicAccentEnabled ? dynamicAccentTertiaryColor : "#D7A6FF"
    // Bright glass sits over a mid-luminance panel, where a saturated red loses
    // luminance contrast, so it gets a lighter coral red (about 2:1 against
    // that panel, versus 1.6:1 for #FF8A8A). Light text only, per the
    // light-text scheme rule.
    property color warningColor: lightScheme ? "#A42828" : brightScheme ? "#FFB4AB" : dimScheme ? "#FF8A8A" : "#F26D6D"
    readonly property color onAccentColor: readableForeground(accentColor)
    readonly property color onActiveFillColor: readableForeground(accentColor)
    readonly property color onDangerColor: readableForeground(warningColor)
    // The dark dynamic card is the panel's own surface laid over the panel: fine while wallpaper shows
    // through the panel, invisible once the panel is opaque (Classic, or Opacity near 100%). So it
    // lightens as the panel solidifies; at Liquid's default it is exactly the old colour.
    readonly property real panelSolidity: uiStyle === "classic" ? 1 : Math.max(0, Math.min(1, (panelOpacity - 50) / 50))
    readonly property color darkCardSurface: Qt.lighter(surface, 1 + 0.6 * panelSolidity)
    readonly property color baseCardColor: lightScheme ? (useDynamic ? withAlpha(Qt.lighter(surface, 1.06), 0.62) : "#8CD3D8CF") : dimScheme ? (useDynamic ? (brightScheme ? withAlpha(Qt.lighter(surface, 1.16), 0.52) : withAlpha(Qt.lighter(surface, 1.10), 0.50)) : brightScheme ? "#528E968C" : "#4D8A9288") : dynamicAccentEnabled ? withAlpha(darkCardSurface, useLightWallpaperContrast ? 0.74 : 0.46) : "#2F596351"
    readonly property color baseMutedCardColor: lightScheme ? (useDynamic ? withAlpha(Qt.darker(surface, 1.06), 0.70) : "#1F1B2A1D") : dimScheme ? (useDynamic ? (brightScheme ? withAlpha(Qt.lighter(surface, 1.24), 0.44) : withAlpha(Qt.lighter(surface, 1.18), 0.42)) : brightScheme ? "#33A3AB9F" : "#2E9AA298") : dynamicAccentEnabled ? useLightWallpaperContrast ? Qt.rgba(lightWallpaperControlColor.r, lightWallpaperControlColor.g, lightWallpaperControlColor.b, 0.82) : Qt.rgba(dynamicAccentNeutralColor.r, dynamicAccentNeutralColor.g, dynamicAccentNeutralColor.b, 0.30) : "#283F4A3F"
    // Cards thin out with the panel below Opacity 50. Above it they keep their tuned alpha, as they do over
    // Classic's opaque panel: an opaque card is a solid slab, and darkCardSurface keeps them apart instead.
    function cardAlpha(alpha) {
        return uiStyle === "classic" || panelOpacity >= 50 ? alpha : scaledPanelAlpha(alpha);
    }
    property color cardColor: withAlpha(baseCardColor, cardAlpha(baseCardColor.a))
    property color mutedCardColor: withAlpha(baseMutedCardColor, cardAlpha(baseMutedCardColor.a))
    property color activeFillColor: lightScheme ? (useDynamic ? withAlpha(accentTintColor, 0.28) : "#3D1B5214") : dimScheme ? (useDynamic ? withAlpha(accentTintColor, 0.34) : "#57A5F07C") : dynamicAccentEnabled ? Qt.rgba(accentTintColor.r, accentTintColor.g, accentTintColor.b, useLightWallpaperContrast ? 0.72 : 0.32) : "#52D8E7B0"
    property color offFillColor: lightScheme ? "#1F000000" : dimScheme ? (brightScheme ? "#38FFFFFF" : "#30FFFFFF") : dynamicAccentEnabled && useLightWallpaperContrast ? Qt.rgba(lightWallpaperControlColor.r, lightWallpaperControlColor.g, lightWallpaperControlColor.b, 0.78) : "#28FFFFFF"

    property string fontFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property string monoFamily: "SF Mono"
    property string iconFamily: "Symbols Nerd Font Mono"

    property int barRadius: 22
    property int textSize: 15
}

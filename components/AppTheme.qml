import QtQuick

QtObject {
    property string selectedTheme: "current"
    property bool dynamicAccentEnabled: false
    property color dynamicAccentColor: "#8FEA63"
    property color dynamicAccentAltColor: "#78E6B0"
    property color dynamicAccentTintColor: "#8FEA63"
    property color dynamicAccentSecondaryColor: "#78E6B0"
    property color dynamicAccentTertiaryColor: "#D7A6FF"
    property color dynamicAccentNeutralColor: "#6D746B"
    property color dynamicAccentSurfaceColor: "#344039"
    property string dynamicAccentWallpaperTone: "dark"

    readonly property bool useInitialTheme: selectedTheme === "initial"
    readonly property bool useLightWallpaperContrast: dynamicAccentEnabled && dynamicAccentWallpaperTone === "light"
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

    property color backgroundLevelAColor: dynamicAccentEnabled ? Qt.rgba(dynamicAccentSurfaceColor.r, dynamicAccentSurfaceColor.g, dynamicAccentSurfaceColor.b, useLightWallpaperContrast ? 0.78 : 0.58) : useInitialTheme ? "#90232721" : "#92333F36"
    property color backgroundLevelBColor: dynamicAccentEnabled ? useLightWallpaperContrast ? Qt.rgba(lightWallpaperControlColor.r, lightWallpaperControlColor.g, lightWallpaperControlColor.b, 0.76) : Qt.rgba(dynamicAccentNeutralColor.r, dynamicAccentNeutralColor.g, dynamicAccentNeutralColor.b, 0.28) : useInitialTheme ? "#33484E42" : "#3A596756"
    property color segmentColor: dynamicAccentEnabled ? Qt.rgba(accentTintColor.r, accentTintColor.g, accentTintColor.b, useLightWallpaperContrast ? 0.28 : 0.14) : "#248FEA63"
    // Tinted by the sampled accent instead of plain white, so panel edges
    // belong to the wallpaper's palette like every other surface does. Same
    // alphas as the static values they replace (0x42 = 0.26, 0x22 = 0.13), and
    // the accent is guaranteed light by the sampler's contrast pass, so this
    // still reads as a bright edge rather than a coloured smear.
    property color borderColor: dynamicAccentEnabled ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.26) : "#42FFFFFF"
    property color softBorderColor: dynamicAccentEnabled ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.13) : "#22FFFFFF"
    property color textColor: useInitialTheme ? "#F0F4E8" : "#F4FAEE"
    property color mutedTextColor: useInitialTheme ? "#B9C2B0" : "#C8D9C1"
    property color accentColor: dynamicAccentEnabled ? dynamicAccentColor : "#8FEA63"
    // For low-alpha translucent fills/washes (segmentColor, activeFillColor's
    // dark-wallpaper branch, and anywhere else a component wants a soft tint
    // instead of a solid-reading accent) - accentColor itself is tuned for
    // WCAG contrast as text/icon/border, which is fine at full opacity but
    // reads as an oversaturated smear once laid down at 0.1-0.3 alpha. Static
    // (non-dynamic) theme reuses accentColor: the hand-tuned default palette
    // was already chosen to work at those alphas, this split only matters
    // once contrast-boosting enters the picture via sampling.
    property color accentTintColor: dynamicAccentEnabled ? dynamicAccentTintColor : accentColor
    property color accentAltColor: dynamicAccentEnabled ? dynamicAccentAltColor : "#78E6B0"
    property color secondaryAccentColor: dynamicAccentEnabled ? dynamicAccentSecondaryColor : "#78E6B0"
    property color tertiaryAccentColor: dynamicAccentEnabled ? dynamicAccentTertiaryColor : "#D7A6FF"
    property color warningColor: "#F26D6D"
    readonly property color onAccentColor: readableForeground(accentColor)
    readonly property color onActiveFillColor: readableForeground(accentColor)
    readonly property color onDangerColor: readableForeground(warningColor)
    property color cardColor: dynamicAccentEnabled ? Qt.rgba(dynamicAccentSurfaceColor.r, dynamicAccentSurfaceColor.g, dynamicAccentSurfaceColor.b, useLightWallpaperContrast ? 0.74 : 0.46) : useInitialTheme ? "#304F5549" : "#2F596351"
    property color mutedCardColor: dynamicAccentEnabled ? useLightWallpaperContrast ? Qt.rgba(lightWallpaperControlColor.r, lightWallpaperControlColor.g, lightWallpaperControlColor.b, 0.82) : Qt.rgba(dynamicAccentNeutralColor.r, dynamicAccentNeutralColor.g, dynamicAccentNeutralColor.b, 0.30) : useInitialTheme ? "#24484D42" : "#283F4A3F"
    property color activeFillColor: dynamicAccentEnabled ? Qt.rgba(accentTintColor.r, accentTintColor.g, accentTintColor.b, useLightWallpaperContrast ? 0.72 : 0.32) : "#52D8E7B0"
    property color offFillColor: dynamicAccentEnabled && useLightWallpaperContrast ? Qt.rgba(lightWallpaperControlColor.r, lightWallpaperControlColor.g, lightWallpaperControlColor.b, 0.78) : "#28FFFFFF"

    property string fontFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property string monoFamily: "SF Mono"
    property string iconFamily: "Symbols Nerd Font Mono"

    property int barRadius: 22
    property int textSize: 15
}

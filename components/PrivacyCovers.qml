import QtQuick
import Quickshell
import Quickshell.Wayland

// Hides PrivacyModeService's rectangles of other programs' windows, in two
// ways.
//
// From captures, always: one layer per rectangle that draws nothing. A layer
// rule keeps their namespace out of screen sharing, and the compositor paints
// such a layer as a black box of its size in every capture (measured
// 2026-10-13: a fully transparent layer left a black box in grim's output).
// On the screen itself they are invisible, so the user goes on seeing their
// own window. They sit on the overlay level so a fullscreen window is covered
// as well.
//
// On the screen, with coversOnScreen: one layer per screen that paints the
// rectangles opaque. Hyprland stacks the layers of one level in the order they
// were mapped, and this one has to stay under every other surface of the
// shell: the bar grows down over windows, and a cover above it would paint
// over the control center. So shell.qml declares it before them and it never
// unmaps. While there is nothing to cover it shrinks to one pixel in the
// corner, which keeps its place in the stack (both measured 2026-10-13 with a
// throwaway config). Being on the top level, a truly fullscreen window hides
// it, the same as it hides the bar.
Scope {
    id: covers

    property color coverColor: "#333F36"
    property color iconColor: "#C8D9C1"

    Variants {
        model: PrivacyModeService.shownRects

        PanelWindow {
            id: shareCover

            required property var modelData

            screen: Quickshell.screens.find(screen => screen.name === shareCover.modelData.monitor) || null
            WlrLayershell.namespace: "quickshell-privacy-share-cover"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            implicitWidth: modelData.width
            implicitHeight: modelData.height
            mask: Region {}

            anchors {
                top: true
                left: true
            }

            margins {
                top: shareCover.modelData.y
                left: shareCover.modelData.x
            }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: coverWindow

            required property var modelData
            readonly property bool spread: PrivacyModeService.coversActive && PrivacyModeService.coversOnScreen
            readonly property var rects: PrivacyModeService.shownRects.filter(rect => rect.monitor === modelData.name)

            screen: modelData
            WlrLayershell.namespace: "quickshell-privacy-cover"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            implicitWidth: 1
            implicitHeight: 1
            // Covers hide what is under them; they do not take its input.
            mask: Region {}

            anchors {
                top: true
                left: true
                right: coverWindow.spread
                bottom: coverWindow.spread
            }

            Repeater {
                model: coverWindow.spread ? coverWindow.rects : []

                Rectangle {
                    required property var modelData

                    x: modelData.x
                    y: modelData.y
                    width: modelData.width
                    height: modelData.height
                    color: covers.coverColor

                    SvgIcon {
                        anchors.centerIn: parent
                        iconName: "eye-off"
                        iconSize: Tokens.iconMedium
                        iconColor: covers.iconColor
                        visible: parent.width >= Tokens.iconMedium * 3 && parent.height >= Tokens.iconMedium * 3
                    }
                }
            }
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    GreeterBackend {
        id: greeterBackend
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            // Variants provides no index; the first screen is the primary one.
            readonly property bool primaryScreen: modelData === Quickshell.screens[0]

            screen: modelData
            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true
            exclusionMode: ExclusionMode.Ignore
            color: "#000000"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "gaia-greeter"
            WlrLayershell.keyboardFocus: primaryScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            GreeterScreen {
                anchors.fill: parent
                backend: greeterBackend
                primary: primaryScreen
            }
        }
    }
}

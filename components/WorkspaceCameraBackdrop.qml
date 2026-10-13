import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
    id: backdrop

    required property WorkspaceCamera camera
    screen: camera.screen
    WlrLayershell.namespace: "quickshell-workspace-backdrop"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    mask: Region {}
    // Only qscamera may draw this namespace; normal rendering would cover the desktop.
    visible: camera.open && camera.pluginModeSession && camera.pluginEventReceived && camera.pluginBackdropSupported

    WorkspaceBackdropContent {
        anchors.fill: parent
        wallpaperPath: camera.wallpaperPath
        backgroundColor: camera.backgroundColor
    }
}

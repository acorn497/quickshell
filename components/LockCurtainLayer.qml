import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: curtainLayer
    required property var lock
    readonly property bool backdropReady: content.backdropReady
    WlrLayershell.namespace: "quickshell-lock-curtain"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "#202820"

    LockSurfaceContent {
        id: content
        anchors.fill: parent
        lock: curtainLayer.lock
        compositorCurtain: true
    }
    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => event.accepted = true
        Keys.onReleased: event => event.accepted = true
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: event => event.accepted = true
    }
}

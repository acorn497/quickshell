import QtQuick
import Qt5Compat.GraphicalEffects

Item {
    id: backdrop
    anchors.fill: parent

    property string wallpaperPath: ""
    property color backgroundColor: "#101713"
    // Quarter-size decoding reduces wallpaper detail and texture cost.
    readonly property int downsample: 4
    // The overview needs a stronger blur than the desktop layers.
    readonly property real blurRadius: 64
    // Bright wallpapers must preserve contrast with the workspace plates.
    readonly property real tintOpacity: 0.35

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(backdrop.backgroundColor.r, backdrop.backgroundColor.g, backdrop.backgroundColor.b, 1)
    }

    Image {
        id: wallpaperSource
        anchors.fill: parent
        source: backdrop.wallpaperPath.length > 0 ? "file://" + backdrop.wallpaperPath : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        visible: false
        sourceSize.width: backdrop.width / backdrop.downsample
        sourceSize.height: backdrop.height / backdrop.downsample
    }

    FastBlur {
        anchors.fill: parent
        source: wallpaperSource
        radius: backdrop.blurRadius
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(backdrop.backgroundColor.r, backdrop.backgroundColor.g, backdrop.backgroundColor.b, 1)
        opacity: backdrop.tintOpacity
    }
}

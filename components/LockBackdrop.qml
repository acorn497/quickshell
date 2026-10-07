import QtQuick
import Qt5Compat.GraphicalEffects

Item {
    id: backdrop
    property string wallpaperPath: ""
    property bool includeUnderlay: false
    readonly property alias image: wallpaperSource
    readonly property bool ready: wallpaperSource.source.toString().length === 0
        || wallpaperSource.status === Image.Ready || wallpaperSource.status === Image.Error

    // The pre-lock layer includes the same stationary underlay that sits
    // behind the moving curtain inside LockSurfaceContent, including errors.
    Rectangle {
        anchors.fill: parent
        visible: backdrop.includeUnderlay
        color: "#202820"
    }
    FastBlur {
        anchors.fill: parent
        visible: backdrop.includeUnderlay
        source: wallpaperSource
        radius: 64
    }
    Rectangle {
        anchors.fill: parent
        visible: backdrop.includeUnderlay
        color: "#40000000"
    }
    Image {
        id: wallpaperSource
        anchors.fill: parent
        source: backdrop.wallpaperPath.length > 0 ? "file://" + backdrop.wallpaperPath : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
        sourceSize.width: backdrop.width
        sourceSize.height: backdrop.height
    }
    FastBlur {
        anchors.fill: parent
        source: wallpaperSource
        radius: 64
    }
    Rectangle {
        anchors.fill: parent
        color: "#40000000"
    }
}

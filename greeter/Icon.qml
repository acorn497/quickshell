import QtQuick
import QtQuick.Effects

Image {
    id: root

    property string name: ""
    property color tint: "#E7ECD8"
    property int iconSize: 16

    width: iconSize
    height: iconSize
    source: name ? "assets/icons/" + name + ".svg" : ""
    sourceSize.width: iconSize * 2
    sourceSize.height: iconSize * 2
    fillMode: Image.PreserveAspectFit
    smooth: true
    layer.enabled: true
    layer.effect: MultiEffect {
        colorization: 1
        colorizationColor: root.tint
    }
}

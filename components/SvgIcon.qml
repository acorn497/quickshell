import QtQuick
import QtQuick.Effects

Image {
    id: svgIcon

    property string iconName: ""
    property int iconSize: Tokens.iconSmall
    property color iconColor: "transparent"
    readonly property bool tinted: iconColor.a > 0

    width: iconSize
    height: iconSize
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    source: iconName.length > 0 ? Qt.resolvedUrl("../assets/icons/" + iconName + ".svg") : ""
    sourceSize.width: iconSize
    sourceSize.height: iconSize
    fillMode: Image.PreserveAspectFit
    smooth: true
    layer.enabled: tinted
    layer.effect: MultiEffect {
        colorization: 1
        colorizationColor: svgIcon.iconColor
    }
}

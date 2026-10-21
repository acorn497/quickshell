import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

Item {
    id: root

    required property url wallpaperUrl
    required property real revealProgress
    property color accent: "#8FEA63"
    property color baseColor: "#000000"

    Rectangle {
        anchors.fill: parent
        color: root.baseColor
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        source: root.wallpaperUrl
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        visible: false
    }

    readonly property bool wallpaperSettled: wallpaper.source.toString() === "" || wallpaper.status === Image.Ready || wallpaper.status === Image.Error

    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        blurEnabled: true
        blur: 1
        blurMax: 64
        saturation: 0.05
        scale: 1.06
        opacity: root.revealProgress
    }

    Shape {
        anchors.fill: parent
        opacity: root.revealProgress
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: root.width / 2
                centerY: root.height / 2
                centerRadius: Math.max(root.width, root.height) * 0.72
                focalX: centerX
                focalY: centerY
                focalRadius: 360 * root.revealProgress
                GradientStop { position: 0; color: "#DB111111" }
                GradientStop { position: 0.32; color: "#C2111111" }
                GradientStop { position: 1; color: "#4D111111" }
            }
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: Math.max(root.width, root.height)
                radiusY: Math.max(root.width, root.height)
                startAngle: 0
                sweepAngle: 360
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 180
        opacity: root.revealProgress
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: "#B3111111" }
        }
    }

    Image {
        anchors.fill: parent
        source: "assets/grain.png"
        fillMode: Image.Tile
        opacity: 0.045 * root.revealProgress
        smooth: false
    }
}

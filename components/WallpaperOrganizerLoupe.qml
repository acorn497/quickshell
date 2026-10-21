import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

// Round lens in a dark metal rim. Two sources give a split comparison (A left, B right, draggable
// divider); one source shows a single image. Sources are absolute paths or URLs.
Item {
    id: root

    property string sourceA: ""
    property string sourceB: ""
    property real diameter: 460
    property real split: 0.5
    property bool swapped: false
    property size imageSourceSize: Qt.size(960, 540)

    readonly property bool paired: sourceB !== ""
    readonly property real rim: 14
    readonly property real lensSize: diameter - rim * 2
    // The image is scaled to 140 % of the lens height so the lens shows a magnified centre crop.
    readonly property real zoom: 1.4
    readonly property real zoomSize: lensSize * zoom
    readonly property string leftSource: urlFor(swapped && paired ? sourceB : sourceA)
    readonly property string rightSource: urlFor(swapped ? sourceA : sourceB)

    width: diameter
    height: diameter

    function urlFor(source) {
        if (!source)
            return "";
        return source.indexOf("://") >= 0 ? source : WallpaperService.fileUrl(source);
    }

    Shape {
        id: ring
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#52000000"
            shadowBlur: 1.0
            shadowVerticalOffset: 18
        }

        ShapePath {
            strokeColor: "transparent"
            fillGradient: ConicalGradient {
                centerX: root.diameter / 2
                centerY: root.diameter / 2
                angle: 210
                GradientStop { position: 0.00; color: "#2a2b2e" }
                GradientStop { position: 0.12; color: "#4d5055" }
                GradientStop { position: 0.26; color: "#2a2b2e" }
                GradientStop { position: 0.55; color: "#34363a" }
                GradientStop { position: 0.70; color: "#4d5055" }
                GradientStop { position: 0.85; color: "#2a2b2e" }
                GradientStop { position: 1.00; color: "#2a2b2e" }
            }
            PathAngleArc {
                centerX: root.diameter / 2
                centerY: root.diameter / 2
                radiusX: root.diameter / 2
                radiusY: root.diameter / 2
                startAngle: 0
                sweepAngle: 360
            }
        }
    }

    Item {
        id: lensMask
        x: root.rim
        y: root.rim
        width: root.lensSize
        height: root.lensSize
        visible: false
        layer.enabled: true

        Rectangle {
            anchors.fill: parent
            radius: width / 2
        }
    }

    Item {
        id: lens
        x: root.rim
        y: root.rim
        width: root.lensSize
        height: root.lensSize
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: lensMask
        }

        Rectangle {
            anchors.fill: parent
            color: "#1d1e21"
        }

        Item {
            id: leftHalf
            width: root.paired ? lens.width * root.split : lens.width
            height: lens.height
            clip: true

            Image {
                x: (lens.width - root.zoomSize) / 2
                y: (lens.height - root.zoomSize) / 2
                width: root.zoomSize
                height: root.zoomSize
                source: root.leftSource
                sourceSize: root.imageSourceSize
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }

        Item {
            id: rightHalf
            visible: root.paired
            x: lens.width * root.split
            width: lens.width - x
            height: lens.height
            clip: true

            Image {
                x: (lens.width - root.zoomSize) / 2 - rightHalf.x
                y: (lens.height - root.zoomSize) / 2
                width: root.zoomSize
                height: root.zoomSize
                source: root.rightSource
                sourceSize: root.imageSourceSize
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }

        Rectangle {
            visible: root.paired
            x: lens.width * root.split - width / 2
            width: 3
            height: lens.height
            color: "#f2f5f7"
        }
    }

    Shape {
        x: root.rim
        y: root.rim
        width: root.lensSize
        height: root.lensSize
        preferredRendererType: Shape.CurveRenderer

        // Darkens the lens edge like the mockup's inset shadow.
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: root.lensSize / 2
                centerY: root.lensSize / 2
                centerRadius: root.lensSize / 2
                focalX: centerX
                focalY: centerY
                GradientStop { position: 0.00; color: "transparent" }
                GradientStop { position: 0.72; color: "transparent" }
                GradientStop { position: 1.00; color: "#8c000000" }
            }
            PathAngleArc {
                centerX: root.lensSize / 2
                centerY: root.lensSize / 2
                radiusX: root.lensSize / 2
                radiusY: root.lensSize / 2
                startAngle: 0
                sweepAngle: 360
            }
        }
    }

    Rectangle {
        id: handle
        visible: root.paired
        x: root.rim + lens.width * root.split - width / 2
        y: root.rim + lens.height / 2 - height / 2
        width: 34
        height: 34
        radius: width / 2
        color: "#2a2b2e"
        border.width: 2
        border.color: "#f2f5f7"

        MouseArea {
            anchors.fill: parent
            anchors.margins: -6
            cursorShape: Qt.SizeHorCursor
            preventStealing: true
            onPositionChanged: mouse => {
                if (!pressed)
                    return;
                const point = mapToItem(lens, mouse.x, mouse.y);
                root.split = Math.max(0.06, Math.min(0.94, point.x / lens.width));
            }
        }
    }
}

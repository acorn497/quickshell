import QtQuick
import QtQuick.Shapes

// A slide box on the desk, or (isBin) the reject basket.
Item {
    id: box

    property string label: ""
    property string keyText: ""
    property int count: 0
    property bool lidded: false
    property int lidDelay: 0
    property bool isBin: false
    property real seed: 0
    property string textFamily: "SF Pro Text"
    property string monoFamily: "SF Mono"

    readonly property color creamColor: "#ECE8DC"
    readonly property string countText: count + (count === 1 ? " slide" : " slides")
    property real lidT: lidded ? 1 : 0

    width: isBin ? Tokens.wallpaperOrganizerBinWidth : Tokens.wallpaperOrganizerBoxWidth
    height: isBin ? Tokens.wallpaperOrganizerBinHeight : Tokens.wallpaperOrganizerBoxHeight

    Behavior on lidT {
        enabled: !box.isBin
        SequentialAnimation {
            PauseAnimation { duration: box.lidDelay }
            NumberAnimation { duration: Tokens.wallpaperOrganizerLidDuration; easing.type: Easing.OutCubic }
        }
    }

    // ---- box ------------------------------------------------------------
    Item {
        anchors.fill: parent
        visible: !box.isBin

        Rectangle {
            x: 0
            y: 12
            width: parent.width
            height: parent.height
            radius: 5
            color: "#59000000"
        }

        Rectangle {
            id: carton
            anchors.fill: parent
            radius: 5
            border.width: 1
            border.color: "#3A3B3F"
            gradient: Gradient {
                GradientStop { position: 0; color: "#2E2F33" }
                GradientStop { position: 0.4; color: "#2B2C2F" }
                GradientStop { position: 1; color: "#26272A" }
            }
        }

        Rectangle {
            x: 1
            y: 1
            width: parent.width - 2
            height: 12
            radius: 4
            color: "#3A3B3F"
        }

        Item {
            visible: box.count > 0 && box.lidT < 0.5

            Rectangle { x: 18; y: -11; width: 104; height: 14; rotation: -4; color: box.creamColor; border.width: 1; border.color: "#C9C3B2" }
            Rectangle { x: 42; y: -16; width: 96; height: 14; rotation: 2; color: box.creamColor; border.width: 1; border.color: "#C9C3B2" }
            Rectangle { x: 66; y: -9; width: 88; height: 14; rotation: -1; color: box.creamColor; border.width: 1; border.color: "#C9C3B2" }
        }

        Rectangle {
            x: 8
            y: 18
            width: keyLabel.implicitWidth + 12
            height: keyLabel.implicitHeight + 2
            radius: 4
            color: "#0D0E10"
            visible: box.lidT < 0.5

            Text {
                id: keyLabel
                anchors.centerIn: parent
                text: box.keyText
                color: "#F2F5F7"
                font.family: box.textFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }

        WallpaperOrganizerTape {
            x: 10
            y: 46
            width: parent.width - 20
            size: "label"
            spread: true
            text: box.label
            subtext: box.countText
            rotation: box.seed === 0 ? -1.5 : wobble
            seed: box.seed
            textFamily: box.textFamily
            monoFamily: box.monoFamily
            visible: box.lidT < 0.5
        }

        Item {
            id: lid
            x: -6
            y: -14 - 160 * (1 - box.lidT)
            width: parent.width + 12
            height: parent.height + 20
            opacity: Math.min(1, box.lidT * 1.6)
            visible: opacity > 0

            Rectangle {
                x: 0
                y: 10
                width: parent.width
                height: parent.height
                radius: 4
                color: "#66000000"
            }

            Rectangle {
                anchors.fill: parent
                radius: 4
                border.width: 3
                border.color: "#2D2B28"
                gradient: Gradient {
                    GradientStop { position: 0; color: "#5A544B" }
                    GradientStop { position: 0.55; color: "#4A453E" }
                    GradientStop { position: 1; color: "#3E3A35" }
                }
            }

            WallpaperOrganizerTape {
                x: 20
                y: 66
                width: parent.width - 40
                size: "label"
                centered: true
                text: box.label
                rotation: -1.5
                textFamily: box.textFamily
                monoFamily: box.monoFamily
            }
        }
    }

    // ---- reject bin -----------------------------------------------------
    Item {
        id: binLayer
        anchors.fill: parent
        visible: box.isBin

        readonly property real inset: width * 0.06

        function gridLines() {
            const w = width;
            const h = height;
            const edge = inset;
            const lines = [];
            for (let x = 10; x < w; x += 10) {
                const nearEdge = Math.min(x, w - x);
                const top = nearEdge < edge ? h * (1 - nearEdge / edge) : 0;
                lines.push([Qt.point(x, top), Qt.point(x, h)]);
            }
            for (let y = 10; y < h; y += 10) {
                const e = edge * (1 - y / h);
                lines.push([Qt.point(e, y), Qt.point(w - e, y)]);
            }
            return lines;
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    x1: 0; y1: 0; x2: 0; y2: box.height
                    GradientStop { position: 0; color: "#2A2B2E" }
                    GradientStop { position: 1; color: "#1D1E21" }
                }
                PathPolyline {
                    path: [Qt.point(box.width * 0.06, 0), Qt.point(box.width * 0.94, 0), Qt.point(box.width, box.height), Qt.point(0, box.height)]
                }
            }

            ShapePath {
                strokeColor: "#33C8CDD4"
                strokeWidth: 1.5
                fillColor: "transparent"
                PathMultiline { paths: box.isBin ? binLayer.gridLines() : [] }
            }
        }

        Rectangle {
            x: -4
            y: 0
            width: parent.width + 8
            height: 6
            radius: 3
            color: "#4A4C51"
        }

        Rectangle {
            x: parent.width + 10 - width
            y: parent.height + 8 - height
            width: Math.max(28, badgeText.implicitWidth + 14)
            height: 22
            radius: 11
            color: "#2A2B2E"
            border.width: 1
            border.color: "#1FF2F5F7"

            Text {
                id: badgeText
                anchors.centerIn: parent
                text: box.count
                color: "#F2F5F7"
                font.family: box.textFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }
    }
}

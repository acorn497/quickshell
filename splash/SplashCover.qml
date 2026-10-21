import QtQuick
import QtQuick.Shapes

Rectangle {
    id: cover

    property color accentColor: "#8FEA63"
    property string statusText: ""
    property bool spinnerShown: false
    property bool spinning: false
    property real logoOpacity: 1

    readonly property int spinnerFadeDuration: 200
    readonly property int spinnerSize: 20
    readonly property real spinnerStroke: 2
    readonly property int spinnerBottomMargin: 160
    readonly property int statusSpacing: 14
    readonly property int statusTextSize: 12
    readonly property string statusFontFamily: "SF Pro Text"
    readonly property color statusTextColor: "#99FFFFFF"
    readonly property int logoSize: 96
    readonly property int spinnerPeriod: 900
    readonly property real spinnerSweep: 90
    readonly property real spinnerTrackOpacity: 0.16

    Image {
        anchors.centerIn: parent
        width: cover.logoSize
        height: cover.logoSize
        source: "arch-logo.svg"
        sourceSize: Qt.size(Math.ceil(cover.logoSize * Screen.devicePixelRatio), Math.ceil(cover.logoSize * Screen.devicePixelRatio))
        smooth: true
        asynchronous: false
        opacity: cover.logoOpacity
    }

    Item {
        id: spinner
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: cover.spinnerBottomMargin
        width: cover.spinnerSize
        height: cover.spinnerSize
        opacity: cover.spinnerShown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: cover.spinnerFadeDuration; easing.type: Easing.OutCubic }
        }

        Shape {
            width: cover.spinnerSize
            height: cover.spinnerSize
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: cover.spinnerStroke
                strokeColor: Qt.rgba(cover.accentColor.r, cover.accentColor.g, cover.accentColor.b, cover.spinnerTrackOpacity)
                fillColor: "transparent"
                PathAngleArc {
                    centerX: cover.spinnerSize / 2
                    centerY: cover.spinnerSize / 2
                    radiusX: (cover.spinnerSize - cover.spinnerStroke) / 2
                    radiusY: (cover.spinnerSize - cover.spinnerStroke) / 2
                    startAngle: 0
                    sweepAngle: 360
                }
            }
        }

        Shape {
            width: cover.spinnerSize
            height: cover.spinnerSize
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: cover.spinnerStroke
                strokeColor: cover.accentColor
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                PathAngleArc {
                    centerX: cover.spinnerSize / 2
                    centerY: cover.spinnerSize / 2
                    radiusX: (cover.spinnerSize - cover.spinnerStroke) / 2
                    radiusY: (cover.spinnerSize - cover.spinnerStroke) / 2
                    startAngle: 0
                    sweepAngle: cover.spinnerSweep
                }
            }
            RotationAnimator on rotation {
                from: 0
                to: 360
                duration: cover.spinnerPeriod
                loops: Animation.Infinite
                running: cover.spinning
            }
        }
    }

    Text {
        anchors.top: spinner.bottom
        anchors.topMargin: cover.statusSpacing
        anchors.horizontalCenter: parent.horizontalCenter
        text: cover.statusText
        color: cover.statusTextColor
        font.family: cover.statusFontFamily
        font.pixelSize: cover.statusTextSize
        font.weight: Font.Medium
        opacity: cover.spinnerShown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: cover.spinnerFadeDuration; easing.type: Easing.OutCubic }
        }
    }
}

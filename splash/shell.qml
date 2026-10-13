import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    // Must equal Hyprland's misc.background_color so the surface maps with
    // no visible step.
    readonly property color backdropColor: "#111111"
    property color accentColor: "#8FEA63"
    property string phase: "covering"
    property string stage: "session"
    readonly property var stageOrder: ["session", "shell", "wallpaper"]
    readonly property var stageLabels: ({ "session": "Starting session", "shell": "Loading shell", "wallpaper": "Setting wallpaper" })
    property bool spinnerShown: false
    readonly property int spinnerDelay: 250
    readonly property int spinnerFadeDuration: 200
    readonly property int settleDelay: 150
    readonly property int fadeDuration: 360
    readonly property int maxCoverTime: 8000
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

    function setStage(name) {
        if (phase !== "covering")
            return;
        const nextIndex = stageOrder.indexOf(name);
        if (nextIndex < 0 || nextIndex <= stageOrder.indexOf(stage))
            return;
        stage = name;
    }

    function finish() {
        if (phase !== "covering")
            return;
        phase = "settling";
        settleTimer.start();
    }

    function leave() {
        if (phase === "leaving")
            return;
        phase = "leaving";
    }

    function loadAccent() {
        try {
            const settings = JSON.parse(mainSettings.text());
            if (settings.dynamicAccentEnabled === true && /^#[0-9a-fA-F]{6}$/.test(settings.dynamicAccentColor))
                accentColor = settings.dynamicAccentColor;
        } catch (error) {
        }
    }

    FileView {
        id: mainSettings
        blockLoading: true
        printErrors: false
        path: {
            const mainShellPath = Quickshell.shellDir.replace(/\/splash\/?$/, "") + "/shell.qml";
            const stateHome = Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state");
            return stateHome + "/quickshell/by-shell/" + Qt.md5(mainShellPath) + "/settings.json";
        }
    }

    Component.onCompleted: loadAccent()

    IpcHandler {
        target: "splash"
        function finish(): void { root.finish(); }
        function stage(name: string): void { root.setStage(name); }
    }

    Timer {
        interval: root.spinnerDelay
        repeat: false
        running: true
        onTriggered: root.spinnerShown = true
    }

    Timer {
        id: settleTimer
        interval: root.settleDelay
        repeat: false
        onTriggered: root.leave()
    }

    Timer {
        interval: root.maxCoverTime
        repeat: false
        running: true
        onTriggered: root.leave()
    }

    Timer {
        interval: root.fadeDuration + 80
        repeat: false
        running: root.phase === "leaving"
        onTriggered: Qt.quit()
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-splash"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Rectangle {
                anchors.fill: parent
                color: root.backdropColor
                opacity: root.phase === "leaving" ? 0 : 1
                Behavior on opacity {
                    NumberAnimation { duration: root.fadeDuration; easing.type: Easing.InOutQuad }
                }

                Image {
                    anchors.centerIn: parent
                    width: root.logoSize
                    height: root.logoSize
                    source: "arch-logo.svg"
                    sourceSize: Qt.size(Math.ceil(root.logoSize * Screen.devicePixelRatio), Math.ceil(root.logoSize * Screen.devicePixelRatio))
                    smooth: true
                    asynchronous: false
                }

                Item {
                    id: spinner
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: root.spinnerBottomMargin
                    width: root.spinnerSize
                    height: root.spinnerSize
                    opacity: root.spinnerShown ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: root.spinnerFadeDuration; easing.type: Easing.OutCubic }
                    }

                    Shape {
                        width: root.spinnerSize
                        height: root.spinnerSize
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeWidth: root.spinnerStroke
                            strokeColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, root.spinnerTrackOpacity)
                            fillColor: "transparent"
                            PathAngleArc {
                                centerX: root.spinnerSize / 2
                                centerY: root.spinnerSize / 2
                                radiusX: (root.spinnerSize - root.spinnerStroke) / 2
                                radiusY: (root.spinnerSize - root.spinnerStroke) / 2
                                startAngle: 0
                                sweepAngle: 360
                            }
                        }
                    }

                    Shape {
                        width: root.spinnerSize
                        height: root.spinnerSize
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeWidth: root.spinnerStroke
                            strokeColor: root.accentColor
                            capStyle: ShapePath.RoundCap
                            fillColor: "transparent"
                            PathAngleArc {
                                centerX: root.spinnerSize / 2
                                centerY: root.spinnerSize / 2
                                radiusX: (root.spinnerSize - root.spinnerStroke) / 2
                                radiusY: (root.spinnerSize - root.spinnerStroke) / 2
                                startAngle: 0
                                sweepAngle: root.spinnerSweep
                            }
                        }

                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: root.spinnerPeriod
                            loops: Animation.Infinite
                            running: root.spinnerShown && root.phase !== "leaving"
                        }
                    }
                }

                Text {
                    anchors.top: spinner.bottom
                    anchors.topMargin: root.statusSpacing
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.stageLabels[root.stage]
                    color: root.statusTextColor
                    font.family: root.statusFontFamily
                    font.pixelSize: root.statusTextSize
                    font.weight: Font.Medium
                    opacity: root.spinnerShown ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: root.spinnerFadeDuration; easing.type: Easing.OutCubic }
                    }
                }
            }
        }
    }
}

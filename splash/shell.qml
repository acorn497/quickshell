import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    // Must equal Hyprland's misc.background_color so the surface maps with
    // no visible step.
    readonly property color mapColor: "#000000"
    readonly property color backdropColor: "#111111"
    property color accentColor: "#8FEA63"
    property string phase: "covering"
    property string stage: "session"
    readonly property var stageOrder: ["session", "shell", "wallpaper-service", "wallpaper", "colors"]
    readonly property var stageLabels: ({ "session": "Starting session", "shell": "Loading shell", "wallpaper-service": "Starting wallpaper service", "wallpaper": "Setting wallpaper", "colors": "Matching colors" })
    property bool spinnerShown: false
    property bool logoShown: false
    property bool backdropShown: false
    readonly property int spinnerDelay: 250
    readonly property int settleDelay: 150
    readonly property int fadeDuration: 360
    readonly property int maxCoverTime: 8000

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

    Timer {
        interval: 16
        running: true
        onTriggered: {
            root.logoShown = true
            root.backdropShown = true
        }
    }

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

            SplashCover {
                anchors.fill: parent
                color: root.backdropShown ? root.backdropColor : root.mapColor
                Behavior on color {
                    ColorAnimation { duration: 360; easing.type: Easing.InOutQuad }
                }
                accentColor: root.accentColor
                statusText: root.stageLabels[root.stage]
                spinnerShown: root.spinnerShown
                spinning: root.spinnerShown && root.phase !== "leaving"
                logoOpacity: root.logoShown ? 1 : 0
                Behavior on logoOpacity {
                    NumberAnimation { duration: 360; easing.type: Easing.OutCubic }
                }
                opacity: root.phase === "leaving" ? 0 : 1
                Behavior on opacity {
                    NumberAnimation { duration: root.fadeDuration; easing.type: Easing.InOutQuad }
                }
            }
        }
    }
}

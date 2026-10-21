import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../splash"

Scope {
    id: outro

    property color accentColor: "#8FEA63"
    // "idle" -> "mapping" -> "covering" (-> "leaving" -> "idle" only when the
    // session did not end).
    property string phase: "idle"
    property string label: ""
    property string command: ""

    // These mirror the login splash, which cannot share Tokens.
    readonly property color backdropColor: "#111111"
    readonly property int fadeDuration: 360
    // How long the cover plays before the command runs, fade included.
    readonly property int coverDuration: 3000
    readonly property int mapDelay: 48
    // Failsafe: maximum cover time after the command runs before returning the desktop.
    readonly property int maxCoverTime: 15000
    readonly property int previewHold: 400

    function begin(label, command) {
        if (phase !== "idle")
            return;
        outro.label = label;
        outro.command = command;
        phase = "mapping";
        mapTimer.start();
    }

    function leave() {
        if (phase !== "mapping" && phase !== "covering")
            return;
        commandTimer.stop();
        failsafeTimer.stop();
        previewTimer.stop();
        mapTimer.stop();
        phase = "leaving";
        unmapTimer.start();
    }

    Timer {
        id: mapTimer
        interval: outro.mapDelay
        repeat: false
        onTriggered: {
            outro.phase = "covering";
            commandTimer.start();
        }
    }

    Timer {
        id: commandTimer
        interval: outro.coverDuration
        repeat: false
        onTriggered: {
            if (outro.command.length > 0) {
                commandProcess.exec(["/usr/bin/bash", "-lc", outro.command]);
                failsafeTimer.start();
            } else {
                previewTimer.start();
            }
        }
    }

    Timer {
        id: failsafeTimer
        interval: outro.maxCoverTime
        repeat: false
        onTriggered: outro.leave()
    }

    Timer {
        id: previewTimer
        interval: outro.previewHold
        repeat: false
        onTriggered: outro.leave()
    }

    Timer {
        id: unmapTimer
        interval: outro.fadeDuration + 80
        repeat: false
        onTriggered: {
            outro.phase = "idle";
            outro.label = "";
            outro.command = "";
        }
    }

    Process {
        id: commandProcess
        // A refused shutdown (e.g. an inhibitor) must give the desktop back.
        onExited: function(exitCode) {
            if (exitCode !== 0)
                outro.leave();
        }
    }

    IpcHandler {
        target: "outro"
        // Plays the cover without running anything.
        function preview(): void { outro.begin("Shutting down", ""); }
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
            // Shares the splash namespace's no_anim layer rule so compositor fades do not stack here.
            WlrLayershell.namespace: "quickshell-splash"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            visible: outro.phase !== "idle"

            SplashCover {
                anchors.fill: parent
                color: outro.backdropColor
                accentColor: outro.accentColor
                statusText: outro.label
                spinnerShown: outro.phase === "covering"
                spinning: outro.phase === "covering"
                opacity: outro.phase === "covering" ? 1 : 0
                Behavior on opacity {
                    NumberAnimation { duration: outro.fadeDuration; easing.type: Easing.InOutQuad }
                }
            }
        }
    }
}

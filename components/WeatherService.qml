pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Current conditions from scripts/local-weather.sh, plus the mapping from the
// script's coarse `kind` to an icon and to a background video.
//
// Polled on a 10 minute cycle regardless of what is on screen: the control
// center shows it, and a reading that only refreshed while a panel was open
// would be stale every time one opened.
//
// Usage from any file: `WeatherService.temperatureText`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    property bool available: false
    property string temperatureText: ""
    property string summary: ""
    property string location: ""
    // Coarse condition bucket: clear / partly / fog / rain / snow / storm.
    property string kind: ""
    // Non-empty only when a reading could not be taken, in which case it
    // carries the reason to show in place of a temperature.
    property string status: ""

    // Owned by Settings, assigned from shell.qml. Here rather than on the
    // panel because videoSource() needs them and more than one surface calls
    // it. Settings.qml keeps its own variant for the per-kind previews - that
    // one deliberately returns "" for a custom mode with no file so the
    // preview card can explain itself, and must not be folded into this.
    property bool videoEnabled: true
    property var videoModes: ({})
    property var videoPaths: ({})

    function iconName() {
        switch (kind) {
        case "clear":
            return "sun";
        case "partly":
            return "cloud-sun";
        case "fog":
            return "cloud-fog";
        case "rain":
            return "cloud-rain";
        case "snow":
            return "cloud-snow";
        case "storm":
            return "cloud-lightning";
        default:
            return "cloud";
        }
    }

    function videoSource() {
        let videoKind = kind.length > 0 ? kind : "cloud";
        const videoKey = videoKind;
        const customPath = videoPaths && videoPaths[videoKey] ? videoPaths[videoKey] : "";
        const mode = videoModes && videoModes[videoKey] ? videoModes[videoKey] : "default";
        if (mode === "custom" && customPath.length > 0)
            return customPath.charAt(0) === "/" ? "file://" + customPath : "file:///" + customPath;

        // No dedicated clip for "partly"; it shares the cloud one.
        if (videoKind === "partly")
            videoKind = "cloud";

        return Qt.resolvedUrl("../assets/weather-video/" + videoKind + ".webm");
    }

    function refresh() {
        if (!weatherProcess.running)
            weatherProcess.exec([Quickshell.shellDir + "/scripts/local-weather.sh"]);

    }

    function parse(rawText) {
        const lines = rawText.trim().split("\n").filter(function(line) {
            return line.length > 0;
        });
        const line = lines.length > 0 ? lines[lines.length - 1] : "";
        const parts = line.split("\t");
        if (parts.length >= 6 && parts[0] === "weather") {
            const temperature = Number(parts[1]);
            available = !isNaN(temperature);
            temperatureText = Math.round(temperature) + "°";
            kind = parts[3].length > 0 ? parts[3] : "cloud";
            summary = parts[4];
            location = parts.slice(5).join("\t");
            status = "";
        } else {
            available = false;
            temperatureText = "";
            kind = "";
            summary = "";
            location = "";
            status = parts.length > 1 ? parts.slice(1).join("\t") : "Weather unavailable";
        }
    }

    Timer {
        interval: 600000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // The startup reading usually lands before geoclue has a fix, which
    // resolves to the wrong location or to nothing; one late retry covers it.
    Timer {
        interval: 12000
        running: true
        repeat: false
        onTriggered: root.refresh()
    }

    Process {
        id: weatherProcess

        onExited: root.parse(weatherStdout.text + "\n" + weatherStderr.text)

        stdout: StdioCollector {
            id: weatherStdout

            waitForEnd: true
        }

        stderr: StdioCollector {
            id: weatherStderr

            waitForEnd: true
        }

    }

}

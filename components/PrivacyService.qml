pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Which programs are capturing the microphone, the camera or the screen right
// now, read from PipeWire's graph.
//
// A capture is a link from a device (or, for the screen, the portal's
// stream) into a program's input stream. Recording what a sink is playing
// links from the sink instead and is not a microphone. What does not go
// through PipeWire cannot be seen from here: a camera opened straight
// through V4L2, and a recorder that talks wlr-screencopy to the compositor
// (wf-recorder, grim) rather than going through xdg-desktop-portal.
Singleton {
    id: service

    // Names joined into one string: a list would be a new object on every
    // graph change and notify even when nothing in it moved.
    readonly property string micApps: appsCapturing("mic").join(", ")
    readonly property string cameraApps: appsCapturing("camera").join(", ")
    readonly property string screenApps: appsCapturing("screen").join(", ")
    readonly property bool micActive: micApps.length > 0
    readonly property bool cameraActive: cameraApps.length > 0
    // The portal's stream exists for the whole sharing session, also in the
    // moments when the program on the other end has not linked to it.
    readonly property bool screenActive: screenApps.length > 0 || screenSources.length > 0

    readonly property var screenSources: Pipewire.nodes.values.filter(node => service.kindOf(node) === "screen")
    // Program names come from stream properties, which PipeWire only hands
    // out for nodes that are bound.
    readonly property var inputStreams: Pipewire.nodes.values.filter(node => node.isStream && !node.isSink)

    function hasType(node, flag) {
        return (node.type & flag) === flag;
    }

    // "mic", "camera" or "screen" for a node programs capture from, else "".
    function kindOf(node) {
        if (!node || node.isStream)
            return "";

        if (hasType(node, PwNodeType.AudioSource))
            return "mic";

        if (!hasType(node, PwNodeType.VideoSource))
            return "";

        // Camera nodes are named after their device by the session manager
        // (v4l2_input.*, libcamera_input.*). The only other video source in a
        // desktop session is xdg-desktop-portal-hyprland's screencast stream.
        return /^(v4l2|libcamera)/.test(node.name) ? "camera" : "screen";
    }

    function appName(stream) {
        const properties = stream.properties || {};
        return properties["application.name"] || stream.description || stream.nickname || stream.name || "Unknown";
    }

    function isOwn(stream) {
        const properties = stream.properties || {};
        return String(properties["application.process.id"] || "") === String(Quickshell.processId);
    }

    function appsCapturing(kind) {
        const names = [];
        for (const group of Pipewire.linkGroups.values) {
            const target = group.target;
            if (!target || !target.isStream || kindOf(group.source) !== kind || isOwn(target))
                continue;

            const name = appName(target);
            if (names.indexOf(name) < 0)
                names.push(name);
        }
        return names;
    }

    function summary(label, apps) {
        return apps.length > 0 ? label + " · " + apps : label;
    }

    PwObjectTracker {
        objects: service.inputStreams
    }
}

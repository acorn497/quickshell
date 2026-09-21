pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// ACPI platform profile (low-power/quiet/balanced/performance) via the
// kernel's own /sys/firmware/acpi/platform_profile - not power-profiles-daemon,
// which is not installed here (checked 2026-09-18). The set is read from
// platform_profile_choices at startup rather than hardcoded, since it is
// hardware-dependent (verified choices on this machine: low-power, quiet,
// balanced, performance, in that order).
//
// The file is root-owned (0644) and this account has no passwordless sudo,
// so writes go through pkexec + a fixed helper script
// (~/.local/bin/set-platform-profile) rather than piping into the sysfs
// path directly - pkexec needs a real argv, not a shell redirection.
// Passwordless: a polkit rule can whitelist that exact script path (handed
// to the user as a one-time root step, same pattern as the lid-switch
// logind.conf.d drop-in in the project's own history). Without that rule
// this still works, just with a polkit password prompt on every change.
//
// Usage from any file: `PowerProfileService.profile`, `.cycle()`.
Singleton {
    id: root

    readonly property string helperPath: "/home/hyprhyunwoo/.local/bin/set-platform-profile"

    property string profile: ""
    property var choices: []
    readonly property bool available: choices.length > 0

    function iconFor(name) {
        switch (name) {
        case "performance":
            return "zap";
        case "balanced":
            return "gauge";
        case "quiet":
            return "wind";
        case "low-power":
            return "battery";
        default:
            return "gauge";
        }
    }

    function labelFor(name) {
        switch (name) {
        case "performance":
            return "Performance";
        case "balanced":
            return "Balanced";
        case "quiet":
            return "Quiet";
        case "low-power":
            return "Low Power";
        default:
            return name;
        }
    }

    readonly property string icon: iconFor(profile)
    readonly property string label: labelFor(profile)

    function cycle() {
        if (!available)
            return;

        const index = choices.indexOf(profile);
        const next = choices[(index + 1) % choices.length];
        setProfile(next);
    }

    function setProfile(name) {
        if (choices.indexOf(name) < 0)
            return;

        // Optimistic, same reasoning as SystemMetrics.setBrightness: pkexec
        // plus a poll tick is a visible delay for something the icon should
        // flip on instantly.
        profile = name;
        setProcess.exec(["pkexec", root.helperPath, name]);
    }

    function refresh() {
        profileFile.reload();
        choicesFile.reload();
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 5000
        running: true
        repeat: true
        // Catches the profile changing from outside the shell (a vendor
        // key, another tool) - cheap enough for a plain text file read.
        onTriggered: root.refresh()
    }

    FileView {
        id: profileFile

        path: "/sys/firmware/acpi/platform_profile"
        blockLoading: true
        blockAllReads: true
        printErrors: false
        onLoaded: {
            const text = profileFile.text().trim();
            if (text.length > 0 && !setProcess.running)
                root.profile = text;
        }
    }

    FileView {
        id: choicesFile

        path: "/sys/firmware/acpi/platform_profile_choices"
        blockLoading: true
        blockAllReads: true
        printErrors: false
        onLoaded: {
            const text = choicesFile.text().trim();
            root.choices = text.length > 0 ? text.split(/\s+/) : [];
        }
    }

    Process {
        id: setProcess

        stderr: StdioCollector {
            id: setStderr

            waitForEnd: true
        }

        onExited: function(exitCode) {
            if (exitCode !== 0)
                console.warn("PowerProfileService: set failed - " + setStderr.text.trim());

            root.refresh();
        }
    }
}

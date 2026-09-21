pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Wraps the cliphist CLI (fed by the cliphist-text/cliphist-image systemd
// --user services watching wl-paste) into a list of selectable entries.
//
// Usage from any file: `ClipboardService.entries`, `ClipboardService.refresh()`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    property var entries: []
    property bool loading: false

    function refresh() {
        if (listProcess.running)
            return;

        loading = true;
        listProcess.exec(["/usr/bin/cliphist", "list"]);
    }

    function parseEntries(text) {
        entries = text.split("\n").filter(function(line) {
            return line.length > 0;
        }).map(function(line) {
            const tabIndex = line.indexOf("\t");
            const id = tabIndex >= 0 ? line.slice(0, tabIndex) : line;
            const preview = tabIndex >= 0 ? line.slice(tabIndex + 1) : "";
            return {
                "id": id,
                "raw": line,
                "preview": preview,
                "isImage": preview.indexOf("[[ binary data") === 0
            };
        });
        loading = false;
    }

    // cliphist decode's raw bytes go straight to wl-copy, which infers the
    // MIME type from the content - same as the documented `cliphist decode |
    // wl-copy` picker usage, so text and images both round-trip correctly.
    function select(entry) {
        if (!entry)
            return;

        selectProcess.exec(["/usr/bin/bash", "-lc", "cliphist decode \"$1\" | wl-copy", "_", entry.id]);
    }

    // `cliphist delete` expects the exact "<id>\t<preview>" line list emits,
    // not just the id - pass entry.raw through argv (not string-interpolated)
    // so its content can't be read as shell syntax.
    function deleteEntry(entry) {
        if (!entry)
            return;

        deleteProcess.exec(["/usr/bin/bash", "-lc", "printf '%s' \"$1\" | /usr/bin/cliphist delete", "_", entry.raw]);
    }

    function wipeAll() {
        wipeProcess.exec(["/usr/bin/cliphist", "wipe"]);
    }

    Process {
        id: listProcess

        onExited: root.parseEntries(listStdout.text)

        stdout: StdioCollector {
            id: listStdout

            waitForEnd: true
        }
    }

    Process {
        id: selectProcess
    }

    Process {
        id: deleteProcess

        onExited: root.refresh()
    }

    Process {
        id: wipeProcess

        onExited: root.refresh()
    }
}

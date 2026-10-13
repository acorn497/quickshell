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
    readonly property string previewDir: Quickshell.env("HOME") + "/.cache/quickshell/clipboard-history-previews"
    readonly property int maxPreviewBytes: 100000
    // Keep argv text below the kernel's 131072-byte argument limit, even at three bytes per character.
    readonly property int maxEditableChars: 40000

    function imagePath(entry) {
        return previewDir + "/" + (entry && entry.id ? entry.id : "") + ".png";
    }

    function imageDecodeCommand(entry) {
        return ["/usr/bin/bash", "-lc", "if [ -s \"$2\" ]; then exit 0; fi; mkdir -p -- \"$(dirname \"$2\")\"; tmp=$(mktemp \"$2.tmp.XXXXXX\") || exit 1; trap 'rm -f -- \"$tmp\"' EXIT; /usr/bin/cliphist decode \"$1\" > \"$tmp\" && mv -f -- \"$tmp\" \"$2\"", "_", entry.id, imagePath(entry)];
    }

    function copyText(text) {
        if (!text || text.length === 0 || text.length > maxEditableChars)
            return;

        copyProcess.exec(["/usr/bin/wl-copy", "--", text]);
    }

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
            const imageMeta = preview.match(/^\[\[ binary data (.+?) \]\]$/);
            const imageInfo = imageMeta ? imageMeta[1].match(/^(.+?)\s+([a-zA-Z0-9]+)\s+(\d+)x(\d+)$/) : null;
            return {
                "id": id,
                "raw": line,
                "preview": preview,
                "isImage": preview.indexOf("[[ binary data") === 0,
                "meta": imageMeta ? imageMeta[1] : "",
                "imageFormat": imageInfo ? imageInfo[2].toUpperCase() : "",
                "imageDimensions": imageInfo ? imageInfo[3] + " × " + imageInfo[4] : "",
                "imageSize": imageInfo ? imageInfo[1] : ""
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
        wipeProcess.exec(["/usr/bin/bash", "-lc", "/usr/bin/cliphist wipe; /usr/bin/rm -rf -- \"$1\"", "_", previewDir]);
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
        id: copyProcess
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

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Backend for the wallpaper organizer. Every read and write of the library goes
// through scripts/wallpaper-organize.py; nothing under /usr/share/wallpapers is
// touched before the UI calls apply(). Tags live beside the settings file.
Singleton {
    id: root

    readonly property string python: "/usr/bin/python3"
    readonly property string backend: Quickshell.shellDir + "/scripts/wallpaper-organize.py"
    readonly property string planPath: Quickshell.cacheDir + "/wallpaper-organizer-plan.json"
    readonly property string tagsDir: Quickshell.env("HOME") + "/.local/share/quickshell"
    readonly property string tagsPath: tagsDir + "/wallpaper-tags.json"

    property bool scanning: false
    property int scanDone: 0
    property int scanTotal: 0
    property var report: null
    property bool busy: false
    // Persisted so "Undo Last Organize" survives a shell restart or live reload.
    property string lastJournal: Preferences.wallpaperOrganizerLastJournal
    property string lastError: ""
    property var tags: ({})

    // False when the tag file exists but does not parse. Saving is refused then,
    // so a damaged file is not replaced by a list built from nothing.
    property bool tagsReadable: true

    // scanFinished fires on success and failure alike; check `report` and `lastError`.
    signal scanFinished()
    signal applyFinished(bool ok, var pathMap, var trashed)
    signal undoFinished(bool ok)

    Component.onCompleted: mkdirProcess.exec(["/usr/bin/mkdir", "-p", Quickshell.cacheDir, tagsDir])

    function scan() {
        if (scanning || busy)
            return;
        scanning = true;
        scanDone = 0;
        scanTotal = 0;
        lastError = "";
        scanProcess.exec([python, "-I", backend, "scan"]);
    }

    function parseScanLine(line) {
        const pieces = line.trim().split(/\s+/);
        if (pieces.length === 3 && pieces[0] === "progress") {
            scanDone = Number(pieces[1]) || 0;
            scanTotal = Number(pieces[2]) || 0;
        }
    }

    function finishScan(exitCode, errorText) {
        if (exitCode !== 0) {
            scanning = false;
            report = null;
            lastError = "Scan failed (exit " + exitCode + ")" + lastLine(errorText);
            scanFinished();
            return;
        }
        reportProcess.exec([python, "-I", backend, "report"]);
    }

    function finishReport(exitCode, rawText, errorText) {
        scanning = false;
        if (exitCode !== 0) {
            report = null;
            lastError = "Report failed (exit " + exitCode + ")" + lastLine(errorText);
        } else {
            try {
                report = JSON.parse(rawText);
            } catch (error) {
                report = null;
                lastError = "Report could not be read";
            }
        }
        scanFinished();
    }

    // ops: [{op: "trash", from}] | [{op: "move" | "rename", from, to}]. A trash of the
    // current wallpaper is dropped here, whatever the UI sent.
    function apply(ops) {
        if (scanning || busy)
            return;
        const current = Preferences.lastWallpaperPath;
        const planned = [];
        let skipped = 0;
        (ops || []).forEach(op => {
            if (op.op === "trash" && op.from === current) {
                skipped += 1;
                return;
            }
            planned.push(op.op === "trash"
                         ? { op: "trash", from: op.from }
                         : { op: op.op, from: op.from, to: op.to });
        });
        lastError = skipped > 0 ? "Skipped the current wallpaper (" + skipped + ")" : "";
        if (planned.length === 0) {
            if (lastError.length === 0)
                lastError = "Nothing to apply";
            applyFinished(false, ({}), []);
            return;
        }
        busy = true;
        // setText is asynchronous; the backend must not read the plan before it is on disk.
        planFile.setText(JSON.stringify({ ops: planned }, null, 2) + "\n");
    }

    function runApply() {
        applyProcess.exec([python, "-I", backend, "apply", planPath]);
    }

    function failApply(message) {
        busy = false;
        lastError = message;
        applyFinished(false, ({}), []);
    }

    function finishApply(exitCode, stdoutText, errorText) {
        const parsed = parseOutput(stdoutText);
        busy = false;
        if (parsed.journal.length > 0)
            Preferences.wallpaperOrganizerLastJournal = parsed.journal;
        if (Object.keys(parsed.map).length > 0 || parsed.trashed.length > 0)
            remapPaths(parsed.map, parsed.trashed);
        if (exitCode !== 0)
            lastError = applyFailureText(exitCode, parsed.errors) + lastLine(errorText);
        applyFinished(exitCode === 0, parsed.map, parsed.trashed);
    }

    function applyFailureText(exitCode, errors) {
        if (exitCode === 3)
            return "Plan rejected" + (errors.length > 0 ? ": " + errors.join(", ") : "");
        if (exitCode === 4)
            return "Apply stopped part way" + (errors.length > 0 ? ": " + errors.join(", ") : "");
        return "Apply failed (exit " + exitCode + ")";
    }

    function undo() {
        if (scanning || busy || lastJournal.length === 0)
            return;
        busy = true;
        lastError = "";
        undoProcess.exec([python, "-I", backend, "undo", lastJournal]);
    }

    function finishUndo(exitCode, stdoutText, errorText) {
        const parsed = parseOutput(stdoutText);
        busy = false;
        // 2 means the journal is gone or unreadable, so there is nothing left to undo.
        if (exitCode === 0 || exitCode === 2)
            Preferences.wallpaperOrganizerLastJournal = "";
        if (exitCode !== 0)
            lastError = "Undo failed (exit " + exitCode + ")" + (parsed.errors.length > 0 ? ": " + parsed.errors.join(", ") : "") + lastLine(errorText);
        if (Object.keys(parsed.map).length > 0)
            remapPaths(parsed.map, []);
        undoFinished(exitCode === 0);
    }

    // Reads the backend's stdout protocol: `map FROM<TAB>TO`, `trashed FROM`,
    // `journal PATH`, `error INDEX REASON`. Undo reuses `map` for its reverse moves.
    function parseOutput(rawText) {
        const result = { map: ({}), trashed: [], journal: "", errors: [] };
        (rawText || "").split("\n").forEach(line => {
            if (line.startsWith("map ")) {
                const body = line.substring(4);
                const tab = body.indexOf("\t");
                if (tab > 0)
                    result.map[body.substring(0, tab)] = body.substring(tab + 1);
            } else if (line.startsWith("trashed ")) {
                result.trashed.push(line.substring(8));
            } else if (line.startsWith("journal ")) {
                result.journal = line.substring(8);
            } else if (line.startsWith("error ")) {
                result.errors.push(line.substring(6));
            }
        });
        return result;
    }

    function hasKey(source, key) {
        return Object.prototype.hasOwnProperty.call(source, key);
    }

    // Rewrites every stored path through `pathMap` and drops `trashed` ones, then
    // refreshes what the wallpaper browser shows. Only new objects are assigned.
    function remapPaths(pathMap, trashed) {
        const map = pathMap || ({});
        const gone = new Set(trashed || []);
        const affected = new Set(Object.keys(map).concat(Array.from(gone)));

        function mapPath(path) {
            if (gone.has(path))
                return "";
            return hasKey(map, path) ? map[path] : path;
        }

        function mapList(list) {
            return (list || []).map(mapPath).filter(path => path.length > 0);
        }

        function remapKeys(source) {
            const next = {};
            Object.keys(source || {}).forEach(key => {
                const target = mapPath(key);
                if (target.length > 0)
                    next[target] = source[key];
            });
            return next;
        }

        // Caches are keyed by path, except palette keys which end in the path after a tab.
        function withoutAffected(source, pathOf) {
            const next = {};
            Object.keys(source || {}).forEach(key => {
                if (!affected.has(pathOf(key)))
                    next[key] = source[key];
            });
            return next;
        }

        Preferences.lastWallpaperPath = mapPath(Preferences.lastWallpaperPath);
        Preferences.dynamicAccentWallpaperPath = mapPath(Preferences.dynamicAccentWallpaperPath);
        Preferences.favoriteWallpapers = mapList(Preferences.favoriteWallpapers);
        Preferences.recentWallpapers = mapList(Preferences.recentWallpapers);
        Preferences.wallpaperCollections = (Preferences.wallpaperCollections || []).map(collection => ({
            name: collection.name,
            paths: mapList(collection.paths)
        }));
        Preferences.wallpaperBoardPositions = remapKeys(Preferences.wallpaperBoardPositions);
        Preferences.wallpaperCrops = remapKeys(Preferences.wallpaperCrops);

        WallpaperService.thumbnailPaths = withoutAffected(WallpaperService.thumbnailPaths, key => key);
        WallpaperService.cropFiles = withoutAffected(WallpaperService.cropFiles, key => key);
        WallpaperService.dimensions = withoutAffected(WallpaperService.dimensions, key => key);
        WallpaperService.imageInfoCache = withoutAffected(WallpaperService.imageInfoCache, key => key);
        WallpaperService.paletteCache = withoutAffected(WallpaperService.paletteCache,
                                                        key => key.substring(key.lastIndexOf("\t") + 1));

        WallpaperService.refreshIndex();
        // The browsed folder may have been emptied out of existence; fall back to the root.
        dirCheckProcess.exec(["/usr/bin/test", "-d", WallpaperService.dir]);
    }

    // Runs after remapPaths: the browsed folder is kept when it still exists.
    function finishDirCheck(exitCode) {
        const folder = exitCode === 0 ? WallpaperService.dir : WallpaperService.rootDir;
        Preferences.sidePanelWallpaperDir = folder;
        WallpaperService.loadDir(folder);
    }

    function tagsFor(md5) {
        return tags[md5] || [];
    }

    function setTags(md5, list) {
        if (!tagsReadable) {
            lastError = "Tag file is unreadable; tags were not saved";
            return;
        }
        const clean = [];
        (list || []).forEach(tag => {
            const text = typeof tag === "string" ? tag.trim() : "";
            if (text.length > 0 && clean.indexOf(text) < 0)
                clean.push(text);
        });
        const next = Object.assign({}, tags);
        if (clean.length === 0)
            delete next[md5];
        else
            next[md5] = clean;
        tags = next;
        tagsFile.setText(JSON.stringify(next, null, 2) + "\n");
    }

    function allTags() {
        const seen = {};
        Object.keys(tags).forEach(md5 => (tags[md5] || []).forEach(tag => { seen[tag] = true; }));
        return Object.keys(seen).sort();
    }

    function loadTags(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            tags = ({});
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            const next = {};
            Object.keys(parsed || {}).forEach(md5 => {
                if (Array.isArray(parsed[md5]))
                    next[md5] = parsed[md5].filter(tag => typeof tag === "string");
            });
            tags = next;
        } catch (error) {
            tagsReadable = false;
            lastError = "Tag file is unreadable: " + tagsPath;
        }
    }

    function lastLine(text) {
        const lines = (text || "").trim().split("\n");
        const last = lines[lines.length - 1];
        return last && last.length > 0 ? ": " + last : "";
    }

    Process {
        id: mkdirProcess
    }

    Process {
        id: scanProcess

        stdout: SplitParser {
            onRead: data => root.parseScanLine(data)
        }

        stderr: StdioCollector {
            id: scanStderr

            waitForEnd: true
        }

        onExited: exitCode => root.finishScan(exitCode, scanStderr.text)
    }

    Process {
        id: reportProcess

        stdout: StdioCollector {
            id: reportStdout

            waitForEnd: true
        }

        stderr: StdioCollector {
            id: reportStderr

            waitForEnd: true
        }

        onExited: exitCode => root.finishReport(exitCode, reportStdout.text, reportStderr.text)
    }

    Process {
        id: applyProcess

        stdout: StdioCollector {
            id: applyStdout

            waitForEnd: true
        }

        stderr: StdioCollector {
            id: applyStderr

            waitForEnd: true
        }

        onExited: exitCode => root.finishApply(exitCode, applyStdout.text, applyStderr.text)
    }

    Process {
        id: undoProcess

        stdout: StdioCollector {
            id: undoStdout

            waitForEnd: true
        }

        stderr: StdioCollector {
            id: undoStderr

            waitForEnd: true
        }

        onExited: exitCode => root.finishUndo(exitCode, undoStdout.text, undoStderr.text)
    }

    Process {
        id: dirCheckProcess

        onExited: exitCode => root.finishDirCheck(exitCode)
    }

    FileView {
        id: planFile

        path: root.planPath
        printErrors: false
        onSaved: root.runApply()
        onSaveFailed: root.failApply("Could not write the plan file")
    }

    FileView {
        id: tagsFile

        path: root.tagsPath
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: root.loadTags(tagsFile.text())
        onLoadFailed: root.loadTags("")
    }
}

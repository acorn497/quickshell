pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The wallpaper library: directory browsing, favourites, recent picks,
// collections, the accent palette preview, and applying a pick through awww.
//
// `dir`, `viewMode`, `favorites`, `recent` and `collections` are persisted by shell.qml. It restores
// them once when settings load and then only listens - binding them here
// would fight loadDir(), which writes `dir` itself. Everything the service
// wants changed it asks for by signal instead of writing back.
//
// Usage from any file: `WallpaperService.listModel()`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    // Raised when the user picks a wallpaper / edits favourites. shell.qml
    // owns both facts (it writes the settings file), so it answers these
    // rather than the service mutating shared state. Deliberately not named
    // `favoritesChanged` - that is already the change signal of the
    // `favorites` property below, and declaring it is a load-time error.
    signal applied(string path)
    signal favoritesEdited(var paths)
    signal recentEdited(var paths)
    signal collectionsEdited(var value)
    // A preview sample finished (successfully or not); shell.qml may be waiting on it to colour an apply.
    signal paletteSampled(string path)

    readonly property string rootDir: "/usr/share/wallpapers"
    property string dir: rootDir
    property var entries: []
    property string status: "Wallpaper"
    property string viewMode: "favorites"
    property var favorites: []
    property var recent: []
    property var collections: []
    property string collectionName: ""
    property var dimensions: ({})
    property var imageIndex: []
    property bool indexing: false
    property var thumbnailPaths: ({})
    property int thumbRevision: 0
    property var thumbnailQueue: []
    property var imageInfoCache: ({})
    property var imageInfoQueue: []
    property string imageInfoPath: ""

    // Owned by Settings/shell.qml, pushed in with Binding.
    property string accentMode: "tonal"
    property string accentBaseColor: "#1F2A24"
    property string accentColorScheme: "dark"
    property string accentUiStyle: "liquid"
    property string transitionType: "fade"
    property real transitionDuration: 0.7
    property int transitionFps: 60

    // Thumbnail accent previews, keyed by mode+base+path so a change of
    // accent mode does not show colours sampled under the old one.
    property var paletteCache: ({})
    property var paletteQueue: []
    property string palettePath: ""
    property string paletteRequestKey: ""

    onAccentModeChanged: {
        paletteCache = {};
        paletteQueue = [];
        palettePath = "";
    }
    onAccentColorSchemeChanged: {
        paletteCache = {};
        paletteQueue = [];
        palettePath = "";
    }

    function loadDir(path) {
        if (listProcess.running)
            return ;

        dir = path;
        listProcess.exec(["/usr/bin/bash", "-lc", "{ find \"$1\" -mindepth 1 -maxdepth 1 -type d -printf 'D\\t%f\\t%p\\t0\\n' | sort -f -k2; find \"$1\" -mindepth 1 -maxdepth 1 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) -printf 'I\\t%f\\t%p\\t%s\\n' | sort -f -k2; }", "_", path]);
    }

    function refreshIndex() {
        if (indexProcess.running)
            return;
        indexing = true;
        indexProcess.exec(["/usr/bin/bash", "-lc", "find \"$1\" -mindepth 1 -maxdepth 2 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) -printf '%h\\t%f\\t%p\\t%s\\n'", "_", rootDir]);
    }

    function parseIndex(rawText) {
        const next = rawText.split("\n").filter(line => line.length > 0).map(line => {
            const fields = line.split("\t");
            return { name: fields[1] || "", path: fields[2] || "", folder: fields[0] || "", size: Number(fields[3]) || 0 };
        }).filter(entry => entry.path.length > 0);
        if (JSON.stringify(next) !== JSON.stringify(imageIndex))
            imageIndex = next;
        indexing = false;
    }

    function folderGroups() {
        const groups = {};
        for (const entry of imageIndex || []) {
            if (!groups[entry.folder])
                groups[entry.folder] = { folder: entry.folder, name: nameFor(entry.folder), items: [] };
            groups[entry.folder].items.push(entry);
        }
        return Object.keys(groups).map(folder => groups[folder]).filter(group => group.items.length > 0)
            .sort((a, b) => a.name.localeCompare(b.name));
    }

    // Online results (WallhavenService) use Wallhaven's own thumb until a local one exists.
    function thumbFor(path) {
        thumbRevision;
        if (thumbnailPaths[path])
            return "file://" + thumbnailPaths[path];
        const remote = WallhavenService.entryFor(path);
        return remote && remote.thumb ? remote.thumb : fileUrl(path);
    }

    // A real thumbnail is available (not the full-size fallback).
    function hasThumb(path) {
        return !!thumbnailPaths[path] || WallhavenService.isRemote(path);
    }

    function requestThumbs(paths) {
        const pending = (paths || []).filter(path => path && !thumbnailPaths[path] && thumbnailQueue.indexOf(path) < 0
            && !WallhavenService.isPending(path));
        if (pending.length === 0)
            return;
        thumbnailQueue = thumbnailQueue.concat(pending);
        if (!thumbProcess.running)
            launchThumbBatch();
    }

    function launchThumbBatch() {
        if (thumbnailQueue.length === 0 || thumbProcess.running)
            return;
        const batch = thumbnailQueue.slice(0, 32);
        thumbnailQueue = thumbnailQueue.slice(batch.length);
        thumbProcess.exec(["/usr/bin/bash", "-lc", "printf '%s\\n' \"$@\" | WALLPAPER_THUMB_DIR=\"${WALLPAPER_THUMB_DIR:-$HOME/.cache/quickshell/wallpaper-thumbs}\" \"$HOME/.config/quickshell/scripts/wallpaper-thumbs.sh\"", "_"].concat(batch));
    }

    function parseThumbOutput(rawText) {
        for (const line of rawText.split("\n")) {
            if (!line)
                continue;
            const split = line.indexOf("\t");
            if (split < 0)
                continue;
            const path = line.slice(0, split);
            const thumb = line.slice(split + 1);
            if (path && thumb) {
                const next = Object.assign({}, thumbnailPaths);
                next[path] = thumb;
                thumbnailPaths = next;
                thumbRevision++;
            }
        }
        launchThumbBatch();
    }

    function imageInfo(path) {
        return imageInfoCache[path] || {};
    }

    function requestImageInfo(path) {
        if (!path || imageInfoCache[path] || imageInfoQueue.indexOf(path) >= 0 || imageInfoPath === path)
            return;
        const remote = WallhavenService.entryFor(path);
        if (remote && remote.width > 0) {
            const next = Object.assign({}, imageInfoCache);
            next[path] = { width: remote.width, height: remote.height };
            imageInfoCache = next;
            return;
        }
        imageInfoQueue = imageInfoQueue.concat([path]);
        runNextImageInfo();
    }

    function runNextImageInfo() {
        if (imageInfoProcess.running || imageInfoQueue.length === 0)
            return;
        imageInfoQueue = imageInfoQueue.slice();
        imageInfoPath = imageInfoQueue.shift();
        imageInfoProcess.exec(["/usr/bin/magick", "identify", "-format", "%w %h", imageInfoPath + "[0]"]);
    }

    function parseEntries(rawText) {
        entries = rawText.split("\n").filter(function(line) {
            return line.length > 0;
        }).map(function(line) {
            const parts = line.split("\t");
            return {
                "type": parts[0] === "D" ? "dir" : "image",
                "name": parts.length > 1 ? parts[1] : line,
                "path": parts.length > 2 ? parts[2] : "",
                "size": parts.length > 3 ? Number(parts[3]) : 0
            };
        });
        if (entries.length === 0)
            status = "Empty folder";

    }

    function entryForPath(path) {
        return {
            "type": "image",
            "name": nameFor(path),
            "path": path,
            "size": 0
        };
    }

    function favoriteEntries() {
        return (favorites || []).map(function(path) {
            return entryForPath(path);
        });
    }

    function recentEntries() {
        return (recent || []).map(function(path) {
            return entryForPath(path);
        });
    }

    function collectionNames() {
        return (collections || []).map(function(collection) {
            return collection.name;
        });
    }

    function collectionEntries() {
        const collection = (collections || []).find(function(item) {
            return item.name === collectionName;
        });
        return collection ? (collection.paths || []).map(function(path) {
            return entryForPath(path);
        }) : [];
    }

    function listModel() {
        if (viewMode === "favorites")
            return favoriteEntries();
        if (viewMode === "recent")
            return recentEntries();
        if (viewMode === "collections")
            return collectionEntries();
        return entries;
    }

    function isFavorite(path) {
        const current = favorites || [];
        for (let i = 0; i < current.length; i++) {
            if (current[i] === path)
                return true;
        }
        return false;
    }

    function toggleFavorite(path) {
        if (!path || path.length === 0)
            return;

        const next = (favorites || []).slice();
        const index = next.indexOf(path);
        if (index >= 0)
            next.splice(index, 1);
        else
            next.unshift(path);

        favoritesEdited(next);
    }

    function addRecent(path) {
        const next = (recent || []).filter(function(item) { return item !== path; });
        next.unshift(path);
        recentEdited(next.slice(0, 12));
    }

    function previousPath() {
        return recent && recent.length > 1 ? recent[1] : "";
    }

    function createCollection(name) {
        const cleanName = (name || "").trim();
        if (cleanName.length === 0 || collectionNames().indexOf(cleanName) >= 0)
            return false;
        const next = (collections || []).slice();
        next.push({ "name": cleanName, "paths": [] });
        collectionsEdited(next);
        collectionName = cleanName;
        return true;
    }

    function toggleCollectionPath(name, path) {
        if (!name || !path)
            return;
        const next = (collections || []).map(function(collection) {
            if (collection.name !== name)
                return { "name": collection.name, "paths": (collection.paths || []).slice() };
            const paths = (collection.paths || []).slice();
            const index = paths.indexOf(path);
            if (index >= 0)
                paths.splice(index, 1);
            else
                paths.unshift(path);
            return { "name": collection.name, "paths": paths };
        });
        collectionsEdited(next);
    }

    function inCollection(name, path) {
        const collection = (collections || []).find(function(item) { return item.name === name; });
        return !!collection && (collection.paths || []).indexOf(path) >= 0;
    }

    function dimensionFor(path) {
        return dimensions && dimensions[path] ? dimensions[path] : {};
    }

    function aspectFor(path) {
        const size = dimensionFor(path);
        if (!size.width || !size.height)
            return "unknown";
        const ratio = size.width / size.height;
        if (ratio >= 1.15)
            return "landscape";
        if (ratio <= 0.87)
            return "portrait";
        return "square";
    }

    function setDimension(path, width, height) {
        if (!path || width <= 0 || height <= 0)
            return;
        const next = Object.assign({}, dimensions);
        next[path] = { "width": width, "height": height };
        dimensions = next;
    }

    function nameFor(path) {
        const pieces = path.split("/");
        return pieces.length > 0 ? pieces[pieces.length - 1] : "Wallpaper";
    }

    function parentDir(path) {
        if (path === rootDir)
            return rootDir;

        const index = path.lastIndexOf("/");
        return index <= 0 ? rootDir : path.slice(0, index);
    }

    function folderLabel() {
        return dir === rootDir ? "/usr/share/wallpapers" : nameFor(dir);
    }

    // An online result that isn't saved yet streams from Wallhaven.
    function fileUrl(path) {
        if (WallhavenService.isPending(path))
            return WallhavenService.entryFor(path).full;
        return "file://" + encodeURI(path);
    }

    function fileSizeText(bytes) {
        if (!bytes || bytes <= 0)
            return "";

        if (bytes >= 1073741824)
            return (bytes / 1073741824).toFixed(1) + " GB";

        if (bytes >= 1048576)
            return (bytes / 1048576).toFixed(1) + " MB";

        if (bytes >= 1024)
            return Math.round(bytes / 1024) + " KB";

        return bytes + " B";
    }

    function paletteKey(path) {
        return accentMode + "\t" + accentBaseColor + "\t" + accentColorScheme + "\t" + accentUiStyle + "\t" + path;
    }

    function paletteFor(path) {
        const key = paletteKey(path);
        return paletteCache && paletteCache[key] ? paletteCache[key] : {};
    }

    // The full sampler output for `path` under the current accent settings, or "" when not sampled.
    // The preview runs the same command as shell.qml's sampleDynamicAccent, so it can be applied as is.
    function sampledAccentOutput(path) {
        return paletteFor(path).raw || "";
    }

    function paletteInFlight(path) {
        return paletteProcess.running && palettePath === path;
    }

    // `front` puts the path next in line (moving it up if already queued), so what is on screen is
    // sampled before the photos queued around it.
    function queuePalette(path, front) {
        if (!path || path.length === 0)
            return;

        // The sampler reads the file; an online result is sampled once it is saved.
        if (WallhavenService.isPending(path))
            return;

        const key = paletteKey(path);
        if (paletteCache[key])
            return;

        const queued = paletteQueue.indexOf(path) >= 0;
        if (queued && !front)
            return;

        const nextQueue = paletteQueue.filter(p => p !== path);
        if (front)
            nextQueue.unshift(path);
        else
            nextQueue.push(path);
        paletteQueue = nextQueue;
        paletteTimer.restart();
    }

    function sampleNextPalette() {
        if (paletteProcess.running || paletteQueue.length === 0)
            return;

        const nextQueue = paletteQueue.slice();
        palettePath = nextQueue.shift();
        paletteQueue = nextQueue;
        paletteRequestKey = paletteKey(palettePath);
        paletteProcess.exec(["/usr/bin/bash", "-lc", "\"$HOME/.config/quickshell/gaia-extract-accent.sh\" --preview --base \"$1\" --mode \"$2\" --scheme \"$4\" --style \"$5\" \"$3\"", "_", accentBaseColor, accentMode, palettePath, accentColorScheme, accentUiStyle]);
    }

    function parsePalette(rawText) {
        const key = paletteRequestKey;
        const path = palettePath;
        const palette = {};

        for (const line of rawText.trim().split("\n")) {
            if (line.length === 0)
                continue;

            const parts = line.split("\t");
            const name = parts[0];
            const value = parts.length > 1 ? parts.slice(1).join("\t") : "";
            if (value.match(/^#[0-9A-Fa-f]{6}$/))
                palette[name] = value;
            else if (name === "tone" && (value === "light" || value === "dark"))
                palette.tone = value;
            else if (name === "luma" && Number.isFinite(Number(value)) && Number(value) >= 0 && Number(value) <= 255)
                palette.luma = Number(value);
            else if (name === "contrast" && Number.isFinite(Number(value)))
                palette.contrast = Number(value);
        }

        if (palette.accent) {
            palette.raw = rawText;
            const nextCache = Object.assign({}, paletteCache);
            nextCache[key] = palette;
            paletteCache = nextCache;
        }

        palettePath = "";
        paletteTimer.restart();
        paletteSampled(path);
    }

    function metaText(entry, width, height) {
        const resolution = width > 0 && height > 0 ? Math.round(width) + "x" + Math.round(height) : "";
        const size = entry ? fileSizeText(entry.size) : "";
        if (resolution.length > 0 && size.length > 0)
            return resolution + " / " + size;

        return resolution.length > 0 ? resolution : size;
    }

    function apply(path, transitionTypeOverride) {
        if (path.length === 0)
            return ;

        status = nameFor(path);
        addRecent(path);
        applied(path);
        const type = transitionTypeOverride !== undefined ? transitionTypeOverride : (transitionType.length > 0 ? transitionType : "fade");
        const duration = Math.max(0, Math.min(5, Number(transitionDuration) || 0.7));
        const fps = Math.max(15, Math.min(240, Number(transitionFps) || 60));
        // Same scope as shell.qml's applyLastWallpaper(): the daemon must not
        // sit in quickshell.service's cgroup.
        applyProcess.exec(["/usr/bin/bash", "-lc", "awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\" || (systemd-run --user --scope --collect --quiet --slice=app.slice awww-daemon >/dev/null 2>&1 & sleep 0.3; awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\")", "_", path, type, String(duration), String(fps)]);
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
        id: indexProcess
        onExited: root.parseIndex(indexStdout.text)
        stdout: StdioCollector { id: indexStdout; waitForEnd: true }
    }

    Process {
        id: thumbProcess
        onExited: root.parseThumbOutput(thumbStdout.text)
        stdout: StdioCollector { id: thumbStdout; waitForEnd: true }
    }

    Process {
        id: imageInfoProcess
        onExited: {
            const pieces = imageInfoStdout.text.trim().split(/\s+/);
            if (pieces.length === 2 && Number(pieces[0]) > 0 && Number(pieces[1]) > 0) {
                const next = Object.assign({}, root.imageInfoCache);
                next[root.imageInfoPath] = { width: Number(pieces[0]), height: Number(pieces[1]) };
                root.imageInfoCache = next;
            }
            root.imageInfoPath = "";
            root.runNextImageInfo();
        }
        stdout: StdioCollector { id: imageInfoStdout; waitForEnd: true }
    }

    Process {
        id: applyProcess
    }

    Timer {
        id: paletteTimer

        interval: 90
        repeat: false
        onTriggered: root.sampleNextPalette()
    }

    Process {
        id: paletteProcess

        onExited: root.parsePalette(paletteStdout.text + "\n" + paletteStderr.text)

        stdout: StdioCollector {
            id: paletteStdout

            waitForEnd: true
        }

        stderr: StdioCollector {
            id: paletteStderr

            waitForEnd: true
        }
    }

}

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
    // A crop render for `path` finished (also when it failed: displayPath() then keeps the original).
    // Read thumbFor()/displayPath() again; cropRevision is bumped first so bindings do too.
    signal cropRendered(string path)
    // trash() outcome. `reason` is "current" (the active wallpaper is never trashed) or "error".
    signal trashed(string path)
    signal trashFailed(string path, string reason)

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
    // Crop renders and trash() each run one external command at a time.
    property int cropRevision: 0
    property var cropFiles: ({})
    property var cropRenderQueue: []
    property var cropJob: null
    property var cropAwaitingSize: ({})
    property var cropPendingApply: null
    property var paletteWaiting: []
    property var paletteWaitingFront: ({})
    readonly property string cropCacheDir: Quickshell.env("HOME") + "/.cache/quickshell/wallpaper-crops"
    property var trashQueue: []
    property string trashPath: ""
    property bool indexRerun: false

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
        if (indexProcess.running) {
            indexRerun = true;
            return;
        }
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

    // Online results (OnlineWallpaperService) use their own remote thumb until a local one exists.
    function thumbFor(path) {
        thumbRevision;
        const crop = cropRecord(path);
        if (crop && crop.thumb)
            return "file://" + crop.thumb;
        if (thumbnailPaths[path])
            return "file://" + thumbnailPaths[path];
        const remote = OnlineWallpaperService.entryFor(path);
        return remote && remote.thumb ? remote.thumb : fileUrl(path);
    }

    // A real thumbnail is available (not the full-size fallback).
    function hasThumb(path) {
        return !!thumbnailPaths[path] || OnlineWallpaperService.isRemote(path);
    }

    function requestThumbs(paths) {
        const pending = (paths || []).filter(path => path && !thumbnailPaths[path] && thumbnailQueue.indexOf(path) < 0
            && !OnlineWallpaperService.isPending(path));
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
        const remote = OnlineWallpaperService.entryFor(path);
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
        imageInfoProcess.exec(["/usr/bin/magick", "identify", "-format", "%w %h %[orientation]", imageInfoPath + "[0]"]);
    }

    // identify reports the stored size; EXIF orientations 5-8 (a quarter turn) display it swapped.
    function orientedSize(width, height, orientation) {
        const turned = ["LeftTop", "RightTop", "RightBottom", "LeftBottom"].indexOf(orientation) >= 0;
        return turned ? { width: height, height: width } : { width: width, height: height };
    }

    // The primary screen in device pixels, or 1920x1080 before any screen exists.
    function screenPixels() {
        const screen = Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
        if (!screen || screen.width <= 0 || screen.height <= 0)
            return { width: 1920, height: 1080 };
        const scale = screen.devicePixelRatio > 0 ? screen.devicePixelRatio : 1;
        return { width: Math.round(screen.width * scale), height: Math.round(screen.height * scale) };
    }

    // True for portrait, square and 4:3-ish photos; unknown sizes never ask for a crop.
    function needsCrop(width, height) {
        return width > 0 && height > 0 && width / height < 1.6;
    }

    // ---- Non-destructive crops -------------------------------------------------------------
    // Preferences.wallpaperCrops holds { "<original path>": { x, y, w, h, iw, ih } } (pixels of the
    // EXIF-rotated image; iw/ih = the image size when it was cropped). The library file is never
    // written. A rendered copy lives in ~/.cache/quickshell/wallpaper-crops/<sha1>.jpg (+ -thumb.jpg)
    // whose key covers path, file mtime and rect. cropFiles remembers, per original path, which
    // render belongs to which rect: { sig, key, file, thumb, failed }.

    function cropSig(rect) {
        return [rect.x, rect.y, rect.w, rect.h, rect.iw, rect.ih].join(",");
    }

    // The stored crop {x, y, w, h, iw, ih} or null. Ignored when the file's known size differs from
    // the size the crop was made at. Never touches the disk, so it is safe inside bindings.
    function cropFor(path) {
        cropRevision;
        if (!path)
            return null;
        const crop = Preferences.wallpaperCrops ? Preferences.wallpaperCrops[path] : null;
        if (!crop)
            return null;
        const info = imageInfoCache[path];
        if (info && info.width > 0 && (info.width !== crop.iw || info.height !== crop.ih))
            return null;
        return crop;
    }

    // rect = {x, y, w, h} in pixels of the EXIF-rotated image; {iw, ih} may ride along, otherwise the
    // size comes from imageInfo (requested if unknown, the crop is stored once it arrives).
    // Returns false for a rect that is not inside the image.
    function setCrop(path, rect) {
        if (!path || !rect)
            return false;
        const x = Math.round(Number(rect.x));
        const y = Math.round(Number(rect.y));
        const w = Math.round(Number(rect.w));
        const h = Math.round(Number(rect.h));
        if (!(w > 0 && h > 0 && x >= 0 && y >= 0))
            return false;
        let iw = Math.round(Number(rect.iw));
        let ih = Math.round(Number(rect.ih));
        if (!(iw > 0 && ih > 0)) {
            requestImageInfo(path);
            const info = imageInfoCache[path];
            if (!info || !(info.width > 0)) {
                const queued = Object.assign({}, cropAwaitingSize);
                queued[path] = { x: x, y: y, w: w, h: h };
                cropAwaitingSize = queued;
                return true;
            }
            iw = info.width;
            ih = info.height;
        }
        if (x + w > iw || y + h > ih)
            return false;
        const next = Object.assign({}, Preferences.wallpaperCrops);
        next[path] = { x: x, y: y, w: w, h: h, iw: iw, ih: ih };
        if (!Preferences.set("wallpaperCrops", next))
            return false;
        cropRevision++;
        ensureCrop(path);
        return true;
    }

    function clearCrop(path) {
        if (cropAwaitingSize[path]) {
            const queued = Object.assign({}, cropAwaitingSize);
            delete queued[path];
            cropAwaitingSize = queued;
        }
        cropRenderQueue = cropRenderQueue.filter(job => job.path !== path);
        const stored = Preferences.wallpaperCrops || {};
        if (stored[path]) {
            const next = Object.assign({}, stored);
            delete next[path];
            Preferences.set("wallpaperCrops", next);
        }
        if (cropFiles[path]) {
            const files = Object.assign({}, cropFiles);
            delete files[path];
            cropFiles = files;
        }
        cropRevision++;
    }

    // imageInfo arrived: store the crops that were waiting for a size.
    function resolveCropsAwaitingSize() {
        for (const path of Object.keys(cropAwaitingSize)) {
            const info = imageInfoCache[path];
            const queued = cropAwaitingSize[path];
            if (info && info.width > 0) {
                const rest = Object.assign({}, cropAwaitingSize);
                delete rest[path];
                cropAwaitingSize = rest;
                setCrop(path, Object.assign({ iw: info.width, ih: info.height }, queued));
            } else if (imageInfoPath !== path && imageInfoQueue.indexOf(path) < 0) {
                const rest = Object.assign({}, cropAwaitingSize);
                delete rest[path];
                cropAwaitingSize = rest;
            }
        }
    }

    // "none" (no crop), "ready" (render matches the stored rect), "failed", or "pending".
    function cropState(path) {
        const crop = OnlineWallpaperService.isPending(path) ? null : cropFor(path);
        if (!crop)
            return "none";
        const rec = cropFiles[path];
        if (rec && rec.sig === cropSig(crop))
            return rec.failed ? "failed" : "ready";
        return "pending";
    }

    // The record to show for `path`: the current render, or - while a new rect renders - the previous
    // one so a re-crop does not flash the uncropped photo. Schedules the render when it is missing.
    function cropRecord(path) {
        cropRevision;
        const state = cropState(path);
        if (state === "none" || state === "failed")
            return null;
        const rec = cropFiles[path];
        if (state === "pending")
            Qt.callLater(root.ensureCrop, path);
        return rec && !rec.failed && rec.file ? rec : null;
    }

    // Queues the render for the stored crop of `path` unless it is done, queued or running.
    function ensureCrop(path) {
        if (cropState(path) !== "pending")
            return;
        const crop = cropFor(path);
        const sig = cropSig(crop);
        if (cropJob && cropJob.path === path && cropJob.sig === sig)
            return;
        if (cropRenderQueue.some(job => job.path === path && job.sig === sig))
            return;
        cropRenderQueue = cropRenderQueue.filter(job => job.path !== path).concat([{ path: path, sig: sig, crop: crop }]);
        runNextCropRender();
    }

    function runNextCropRender() {
        if (cropProcess.running || cropRenderQueue.length === 0)
            return;
        const queue = cropRenderQueue.slice();
        cropJob = queue.shift();
        cropRenderQueue = queue;
        const job = cropJob;
        const c = job.crop;
        // Same rect + file + mtime = same key, so a finished render is reused (a restart, a re-crop
        // back to an earlier rect). Temp names keep the .jpg suffix so magick infers the format.
        cropProcess.exec(["/usr/bin/bash", "-c",
            "src=$1; rect=$2; dir=$3; mkdir -p \"$dir\" || exit 1; mt=$(stat -c %Y \"$src\") || exit 1; "
            + "key=$(printf '%s\\n%s\\n%s' \"$src\" \"$mt\" \"$4\" | sha1sum | cut -d' ' -f1); "
            + "out=$dir/$key.jpg; thumb=$dir/$key-thumb.jpg; part=$dir/.$key.part.jpg; tpart=$dir/.$key.tpart.jpg; "
            + "if [ ! -s \"$out\" ]; then /usr/bin/magick \"$src[0]\" -auto-orient -crop \"$rect\" +repage -background black -alpha remove -alpha off "
            + "-resize '3840x2160>' -quality 92 \"$part\" && mv -f \"$part\" \"$out\" || { rm -f \"$part\"; exit 1; }; fi; "
            + "if [ ! -s \"$thumb\" ]; then /usr/bin/magick \"$out\" -resize '480x270^' -gravity center -extent 480x270 -quality 85 \"$tpart\" "
            + "&& mv -f \"$tpart\" \"$thumb\" || { rm -f \"$tpart\"; exit 1; }; fi; "
            + "printf '%s\\t%s\\t%s\\n' \"$key\" \"$out\" \"$thumb\"",
            "_", job.path, c.w + "x" + c.h + "+" + c.x + "+" + c.y, cropCacheDir, job.sig]);
        cropGuard.restart();
    }

    function finishCropRender(exitCode, outText) {
        cropGuard.stop();
        const job = cropJob;
        cropJob = null;
        if (job) {
            const fields = outText.trim().split("\n").pop().split("\t");
            const ok = exitCode === 0 && fields.length === 3 && fields[1].length > 0;
            const files = Object.assign({}, cropFiles);
            // A failed render is remembered (so bindings do not retry it every evaluation) until the rect changes.
            files[job.path] = ok ? { sig: job.sig, key: fields[0], file: fields[1], thumb: fields[2], failed: false }
                                 : { sig: job.sig, key: "", file: "", thumb: "", failed: true };
            cropFiles = files;
            cropRevision++;
            cropRendered(job.path);
            resumeAfterCrop(job.path);
        }
        runNextCropRender();
    }

    // Work that waited for `path`'s render: a pending apply() and palette samples.
    function resumeAfterCrop(path) {
        if (cropPendingApply && cropPendingApply.path === path && cropState(path) !== "pending") {
            const pending = cropPendingApply;
            cropPendingApply = null;
            applyNow(pending.path, pending.type);
        }
        if (paletteWaiting.indexOf(path) >= 0 && cropState(path) !== "pending") {
            const front = paletteWaitingFront[path] === true;
            paletteWaiting = paletteWaiting.filter(p => p !== path);
            queuePalette(path, front);
        }
    }

    // Where the image for `path` lives right now: the cached crop render, or the original when there
    // is no crop (or its render is not done yet - it is started and cropRendered fires when it lands).
    function displayPath(path) {
        const rec = cropRecord(path);
        return rec ? rec.file : path;
    }

    function displayUrl(path) {
        const shown = displayPath(path);
        return shown === path ? fileUrl(path) : "file://" + encodeURI(shown);
    }

    // Drops what was cached for a path whose file is gone or rewritten.
    function forgetPath(path) {
        const dropKey = function(source, matches) {
            const next = {};
            Object.keys(source || {}).forEach(key => {
                if (!matches(key))
                    next[key] = source[key];
            });
            return next;
        };
        cropFiles = dropKey(cropFiles, key => key === path);
        thumbnailPaths = dropKey(thumbnailPaths, key => key === path);
        imageInfoCache = dropKey(imageInfoCache, key => key === path);
        dimensions = dropKey(dimensions, key => key === path);
        paletteCache = dropKey(paletteCache, key => key.substring(key.lastIndexOf("\t") + 1) === path);
        thumbRevision++;
    }

    // Moves a library photo to the desktop trash (recoverable). The wallpaper in use is refused.
    function trash(path) {
        if (!path) {
            trashFailed("", "error");
            return;
        }
        if (path === Preferences.lastWallpaperPath) {
            trashFailed(path, "current");
            return;
        }
        if (trashPath === path || trashQueue.indexOf(path) >= 0)
            return;
        trashQueue = trashQueue.concat([path]);
        runNextTrash();
    }

    function runNextTrash() {
        if (trashProcess.running || trashQueue.length === 0)
            return;
        const queue = trashQueue.slice();
        trashPath = queue.shift();
        trashQueue = queue;
        trashProcess.exec(["/usr/bin/gio", "trash", "--", trashPath]);
    }

    function finishTrash(exitCode) {
        const path = trashPath;
        trashPath = "";
        if (path.length > 0) {
            if (exitCode === 0) {
                WallpaperOrganizerService.remapPaths({}, [path]);
                forgetPath(path);
                refreshIndex();
                trashed(path);
            } else {
                trashFailed(path, "error");
            }
        }
        runNextTrash();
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

    // An online result that isn't saved yet streams from its source.
    function fileUrl(path) {
        if (OnlineWallpaperService.isPending(path))
            return OnlineWallpaperService.entryFor(path).full;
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

    // The crop (render key, or "pending"/"failed") sits before the path: the path stays the last
    // tab-separated field, which forgetPath() and remapPaths() rely on. A new rect = a new key.
    function paletteKey(path) {
        cropRevision;
        const state = cropState(path);
        const rec = cropFiles[path];
        const crop = state === "none" ? "" : (state === "ready" ? rec.key : state);
        return accentMode + "\t" + accentBaseColor + "\t" + accentColorScheme + "\t" + accentUiStyle + "\t" + crop + "\t" + path;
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
        if (OnlineWallpaperService.isPending(path))
            return;

        // The sampler reads the cropped render; wait for it (the key covers the crop).
        if (cropState(path) === "pending") {
            if (paletteWaiting.indexOf(path) < 0)
                paletteWaiting = paletteWaiting.concat([path]);
            const fronts = Object.assign({}, paletteWaitingFront);
            fronts[path] = !!front || fronts[path] === true;
            paletteWaitingFront = fronts;
            ensureCrop(path);
            return;
        }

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
        if (cropState(palettePath) === "pending") {
            // Re-cropped while queued: back to waiting for the new render.
            const waiting = palettePath;
            palettePath = "";
            queuePalette(waiting, true);
            paletteTimer.restart();
            return;
        }
        paletteRequestKey = paletteKey(palettePath);
        paletteProcess.exec(["/usr/bin/bash", "-lc", "\"$HOME/.config/quickshell/gaia-extract-accent.sh\" --preview --base \"$1\" --mode \"$2\" --scheme \"$4\" --style \"$5\" \"$3\"", "_", accentBaseColor, accentMode, displayPath(palettePath), accentColorScheme, accentUiStyle]);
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

    // `lastWallpaperPath` stays the original; awww gets the cropped render (displayPath). A crop whose
    // render is still running holds the whole apply back until it lands (cropRendered).
    function apply(path, transitionTypeOverride) {
        if (path.length === 0)
            return ;

        if (cropState(path) === "pending") {
            cropPendingApply = { path: path, type: transitionTypeOverride };
            ensureCrop(path);
            return;
        }
        cropPendingApply = null;
        applyNow(path, transitionTypeOverride);
    }

    function applyNow(path, transitionTypeOverride) {
        status = nameFor(path);
        addRecent(path);
        applied(path);
        const type = transitionTypeOverride !== undefined ? transitionTypeOverride : (transitionType.length > 0 ? transitionType : "fade");
        const duration = Math.max(0, Math.min(5, Number(transitionDuration) || 0.7));
        const fps = Math.max(15, Math.min(240, Number(transitionFps) || 60));
        // Same scope as shell.qml's applyLastWallpaper(): the daemon must not
        // sit in quickshell.service's cgroup.
        applyProcess.exec(["/usr/bin/bash", "-lc", "awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\" || (systemd-run --user --scope --collect --quiet --slice=app.slice awww-daemon >/dev/null 2>&1 & sleep 0.3; awww img --transition-type \"$2\" --transition-duration \"$3\" --transition-fps \"$4\" \"$1\")", "_", displayPath(path), type, String(duration), String(fps)]);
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
        onExited: {
            root.parseIndex(indexStdout.text);
            if (root.indexRerun) {
                root.indexRerun = false;
                root.refreshIndex();
            }
        }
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
            if (pieces.length >= 2 && Number(pieces[0]) > 0 && Number(pieces[1]) > 0) {
                const next = Object.assign({}, root.imageInfoCache);
                next[root.imageInfoPath] = root.orientedSize(Number(pieces[0]), Number(pieces[1]), pieces[2] || "");
                root.imageInfoCache = next;
            }
            root.imageInfoPath = "";
            root.resolveCropsAwaitingSize();
            root.runNextImageInfo();
        }
        stdout: StdioCollector { id: imageInfoStdout; waitForEnd: true }
    }

    Process {
        id: applyProcess
    }

    Process {
        id: cropProcess
        onExited: function(exitCode) { root.finishCropRender(exitCode, cropStdout.text); }
        stdout: StdioCollector { id: cropStdout; waitForEnd: true }
    }

    Process {
        id: trashProcess
        onExited: function(exitCode) { root.finishTrash(exitCode); }
    }

    // A stuck magick must not hold an apply (or the login wallpaper) forever.
    Timer {
        id: cropGuard

        interval: 20000
        repeat: false
        onTriggered: cropProcess.signal(15)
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

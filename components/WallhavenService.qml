pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Online wallpapers from Wallhaven (plans/wallpaper-online-source.md). No API key: SFW only,
// 24 results a page, 45 requests a minute.
//
// A result is an ordinary library entry whose `path` is where the file will live once saved
// (`saveDir`/wallhaven-<id>.<ext>, inside the indexed library). Until then it is "pending":
// WallpaperService serves its thumb and full image straight from Wallhaven's URLs (Qt Image loads
// them over the network), and anything that needs the file on disk (apply, pin, accent sampling)
// asks for `download()` first. Previews never touch the disk; only what is applied or pinned is kept.
Singleton {
    id: root

    readonly property string apiUrl: "https://wallhaven.cc/api/v1/search"
    readonly property string saveDir: WallpaperService.rootDir + "/Wallhaven"
    // Screen-fit filter: at least the panel's resolution, 16:9.
    property string minResolution: "1920x1080"
    property string ratios: "16x9"

    // "toplist" (past month) | "date_added" | "random"; a query searches by relevance instead.
    property string sorting: "toplist"
    property string query: ""
    property var entries: []
    property int page: 0
    property int lastPage: 0
    property string seed: ""
    property bool loading: false
    // "" | "offline" | "limited" | "failed"
    property string error: ""
    property real retryAt: 0
    readonly property bool hasMore: page < lastPage
    readonly property bool started: page > 0 || loading || error.length > 0

    // path -> entry, for every result seen this session (a pinned result outlives its page).
    property var byPath: ({})
    // Paths saved this session, before the library index has caught up.
    property var saved: ({})
    property var downloadQueue: []
    property string downloadingPath: ""

    signal downloaded(string path)
    signal downloadFailed(string path)

    readonly property var localPaths: {
        const set = {};
        for (const entry of WallpaperService.imageIndex || [])
            set[entry.path] = true;
        return set;
    }

    function sortingLabel() {
        if (query.length > 0)
            return "Relevance";
        return sorting === "date_added" ? "Latest" : sorting === "random" ? "Random" : "Top";
    }

    function statusText() {
        if (error === "offline")
            return "Offline";
        if (error === "limited")
            return "Rate limited";
        if (error === "failed")
            return "Search failed";
        if (loading && entries.length === 0)
            return "Searching…";
        return sortingLabel();
    }

    function isRemote(path) {
        return !!byPath[path];
    }

    // A result whose file isn't on disk yet.
    function isPending(path) {
        return !!byPath[path] && !saved[path] && !localPaths[path];
    }

    function entryFor(path) {
        return byPath[path] || null;
    }

    function search(text, sortingValue) {
        query = (text || "").trim();
        if (sortingValue)
            sorting = sortingValue;
        entries = [];
        page = 0;
        lastPage = 0;
        seed = "";
        fetchPage(1);
    }

    function cycleSorting() {
        const order = ["toplist", "date_added", "random"];
        search(query, order[(order.indexOf(sorting) + 1) % order.length]);
    }

    function loadMore() {
        if (!loading && hasMore && error.length === 0)
            fetchPage(page + 1);
    }

    function retry() {
        if (Date.now() < retryAt)
            return;
        error = "";
        fetchPage(Math.max(1, page + 1));
    }

    function fetchPage(number) {
        if (searchProcess.running)
            searchProcess.running = false;
        const params = [
            "purity=100",
            "categories=111",
            "atleast=" + minResolution,
            "ratios=" + ratios,
            "page=" + number
        ];
        if (query.length > 0) {
            params.push("q=" + encodeURIComponent(query));
            params.push("sorting=relevance");
        } else {
            params.push("sorting=" + sorting);
            if (sorting === "toplist")
                params.push("topRange=1M");
            if (sorting === "random" && seed.length > 0)
                params.push("seed=" + seed);
        }
        loading = true;
        searchProcess.requestedPage = number;
        searchProcess.exec(["/usr/bin/curl", "-sS", "-m", "12", "-w", "\n%{http_code}", apiUrl + "?" + params.join("&")]);
    }

    function parseSearch(text, exitCode, number) {
        loading = false;
        const cut = text.lastIndexOf("\n");
        const status = Number(cut >= 0 ? text.slice(cut + 1).trim() : 0);
        if (exitCode !== 0 || status === 0) {
            error = "offline";
            return;
        }
        if (status === 429) {
            error = "limited";
            retryAt = Date.now() + 60000;
            return;
        }
        let reply = null;
        try {
            reply = JSON.parse(text.slice(0, cut));
        } catch (e) {
            reply = null;
        }
        if (status !== 200 || !reply || !Array.isArray(reply.data)) {
            error = "failed";
            return;
        }
        error = "";
        const known = Object.assign({}, byPath);
        const fresh = reply.data.map(item => {
            const ext = String(item.path || "").split(".").pop() || "jpg";
            const name = "wallhaven-" + item.id + "." + ext;
            const size = String(item.resolution || "").split("x");
            const entry = {
                name: name,
                path: saveDir + "/" + name,
                folder: saveDir,
                size: Number(item.file_size) || 0,
                remote: true,
                id: item.id,
                full: item.path,
                thumb: item.thumbs ? item.thumbs.large : "",
                width: Number(size[0]) || 0,
                height: Number(size[1]) || 0
            };
            known[entry.path] = entry;
            return entry;
        });
        byPath = known;
        const meta = reply.meta || {};
        page = Number(meta.current_page) || number;
        lastPage = Number(meta.last_page) || page;
        if (meta.seed)
            seed = String(meta.seed);
        const have = {};
        entries.forEach(entry => { have[entry.path] = true; });
        entries = entries.concat(fresh.filter(entry => !have[entry.path]));
    }

    // Saves a result into the library. Safe to call again while it is queued or running.
    function download(path) {
        const entry = byPath[path];
        if (!entry || !isPending(path) || downloadingPath === path || downloadQueue.indexOf(path) >= 0)
            return;
        downloadQueue = downloadQueue.concat([path]);
        runNextDownload();
    }

    function runNextDownload() {
        if (downloadProcess.running || downloadQueue.length === 0)
            return;
        downloadingPath = downloadQueue[0];
        downloadQueue = downloadQueue.slice(1);
        const entry = byPath[downloadingPath];
        // Written beside the target and renamed, so the index never sees a half file.
        downloadProcess.exec(["/usr/bin/bash", "-c",
            "mkdir -p \"$(dirname \"$2\")\" && /usr/bin/curl -sSf -m 180 -o \"$2.part\" \"$1\" && mv -f \"$2.part\" \"$2\" || { rm -f \"$2.part\"; exit 1; }",
            "_", entry.full, downloadingPath]);
    }

    function finishDownload(exitCode) {
        const path = downloadingPath;
        downloadingPath = "";
        if (exitCode === 0) {
            const next = Object.assign({}, saved);
            next[path] = true;
            saved = next;
            WallpaperService.refreshIndex();
            downloaded(path);
        } else {
            downloadFailed(path);
        }
        runNextDownload();
    }

    Process {
        id: searchProcess
        property int requestedPage: 1
        stdout: StdioCollector { id: searchStdout; waitForEnd: true }
        onExited: (exitCode, exitStatus) => root.parseSearch(searchStdout.text, exitCode, requestedPage)
    }

    Process {
        id: downloadProcess
        onExited: (exitCode, exitStatus) => root.finishDownload(exitCode)
    }
}

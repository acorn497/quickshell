pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Online wallpapers from several sources (plans/wallpaper-online-sources.md). The network side
// lives in scripts/wallpaper-online.py; this file owns source selection, paging, merging and downloads.
//
// A result is an ordinary library entry whose `path` is where the file will live once saved
// (rootDir/<source folder>/<source>-<id>.<ext>, inside the indexed library). Until then it is
// "pending": WallpaperService serves its thumb and full image straight from the source's URLs
// (Qt Image loads them over the network), and anything that needs the file on disk (apply, pin,
// accent sampling) asks for `download()` first. Previews never touch the disk.
//
// "All" queries every available source at once. Paging only ever appends to `entries`, so cards
// never move under the pointer: the first batch is published when every source has answered or
// after `batchWaitMs`, and whatever arrives later is appended round-robin among itself. The one
// exception is refreshSource() (changing a source's sort): it drops that source's entries and
// announces it with sourceReset(), so views remove those rows. The board no longer shows online
// results, so nothing depends on the old append-only rule beyond the browser's own models.
Singleton {
    id: root

    readonly property string userAgent: "gaia-shell/1.0 (Quickshell wallpaper board)"
    readonly property string helperPath: Quickshell.shellDir + "/scripts/wallpaper-online.py"
    readonly property int batchWaitMs: 2500

    readonly property var sources: [
        { id: "wallhaven", label: "Wallhaven", folder: "Wallhaven", search: true, keyName: "", keyRequired: false, keyUrl: "",
            sorts: [{ id: "toplist", label: "Top" }, { id: "date_added", label: "Latest" }, { id: "random", label: "Random" }] },
        { id: "commons", label: "Commons", folder: "Commons", search: true, sorts: [], keyName: "", keyRequired: false, keyUrl: "" },
        { id: "openverse", label: "Openverse", folder: "Openverse", search: true, sorts: [], keyName: "", keyRequired: false, keyUrl: "" },
        { id: "cleveland", label: "Cleveland", folder: "Cleveland", search: true, sorts: [], keyName: "", keyRequired: false, keyUrl: "" },
        { id: "bing", label: "Bing", folder: "Bing", search: false, sorts: [], keyName: "", keyRequired: false, keyUrl: "" },
        { id: "spotlight", label: "Spotlight", folder: "Spotlight", search: false, sorts: [], keyName: "", keyRequired: false, keyUrl: "" },
        { id: "picsum", label: "Picsum", folder: "Picsum", search: false, sorts: [], keyName: "", keyRequired: false, keyUrl: "" },
        { id: "unsplash", label: "Unsplash", folder: "Unsplash", search: true, keyName: "unsplash", keyRequired: true,
            keyUrl: "https://unsplash.com/oauth/applications",
            sorts: [{ id: "relevant", label: "Relevant" }, { id: "latest", label: "Latest" }] },
        { id: "pexels", label: "Pexels", folder: "Pexels", search: true, sorts: [], keyName: "pexels", keyRequired: true,
            keyUrl: "https://www.pexels.com/api/" },
        { id: "apod", label: "APOD", folder: "APOD", search: false, sorts: [], keyName: "apod", keyRequired: false,
            keyUrl: "https://api.nasa.gov/" }
    ]

    readonly property var fits: [
        { id: "screen", label: "Screen" },
        { id: "landscape", label: "Landscape" },
        { id: "any", label: "Any" }
    ]
    // Same ids, labels and order as the helper's TOPICS table (contract 9).
    readonly property var topics: [
        { id: "nature", label: "Nature" },
        { id: "city", label: "City" },
        { id: "space", label: "Space" },
        { id: "anime", label: "Anime" },
        { id: "art", label: "Art" },
        { id: "minimal", label: "Minimal" },
        { id: "dark", label: "Dark" },
        { id: "animals", label: "Animals" }
    ]
    // Sources whose photos can be tagged on demand; entries of other sources carry no tags.
    readonly property var tagSources: ["wallhaven", "openverse"]
    readonly property string fit: fits.some(item => item.id === Preferences.wallpaperOnlineFit) ? Preferences.wallpaperOnlineFit : "landscape"

    function keyFor(name) {
        const keys = Preferences.wallpaperOnlineKeys || {};
        return name && typeof keys[name] === "string" ? keys[name].trim() : "";
    }

    readonly property var availableSources: {
        const off = Preferences.wallpaperOnlineDisabled || [];
        const list = [{ id: "all", label: "All" }];
        for (const entry of sources) {
            if (off.indexOf(entry.id) >= 0)
                continue;
            if (entry.keyRequired && keyFor(entry.keyName).length === 0)
                continue;
            list.push(entry);
        }
        return list;
    }

    onAvailableSourcesChanged: {
        if (!availableSources.some(entry => entry.id === source))
            setSource("all");
    }

    property string source: "all"
    // Sort id of the current source; "" when it has none.
    property string sorting: ""
    property string query: ""
    // Topic ids in `topics` order; every search sends them all (AND).
    property var activeTopics: []
    // {name, wallhavenId} of a tag picked in the preview, while the query is still that tag's name.
    property var exactTag: null
    // path -> [{name, wallhavenId?}] | "loading". Replaced by a new object so bindings update.
    property var tagCache: ({})
    property var tagProcs: ({})
    property var entries: []
    property bool loading: false
    // "" | "offline" | "limited" | "failed" | "nokey"
    property string error: ""
    property real retryAt: 0
    property bool hasMore: false
    property bool started: false
    // Spelling correction for the current query ("" when there is none or it matches the query).
    property string suggestion: ""
    // Per active source, in `sources` order: { id, label, count, loading, error, skipped, hidden, hasMore }.
    // skipped = the source has no mapping for the active topics (not an error).
    // Always replaced by a new array so bindings update.
    property var sourceStatus: []

    // path -> entry, for every result seen this session (a pinned result outlives its page).
    property var byPath: ({})
    // Paths saved this session, before the library index has caught up.
    property var saved: ({})
    property var downloadQueue: []
    property string downloadingPath: ""

    signal downloaded(string path)
    signal downloadFailed(string path)
    // A source's entries were dropped (its sort changed); views remove its rows.
    signal sourceReset(string sourceId)

    readonly property var localPaths: {
        const set = {};
        for (const entry of WallpaperService.imageIndex || [])
            set[entry.path] = true;
        return set;
    }

    // Plain bookkeeping, not bindings: per-source paging state, the sort picked per source,
    // requests in flight, and results waiting to be published.
    property var states: ({})
    property var sortChoice: ({})
    property var inflight: ({})
    property var activeIds: []
    property var awaited: ({})
    property var suggestProc: null
    property bool batchOpen: false
    property int generation: 0
    // True while search() or setSource() publish a new state: the board reacts to entriesChanged
    // by calling loadMore(), which must not see half-replaced bookkeeping.
    property bool busy: false

    function sourceById(id) {
        return sources.find(entry => entry.id === id) || null;
    }

    function sourceLabel(id) {
        if (id === "all")
            return "All";
        const entry = sourceById(id);
        return entry ? entry.label : String(id);
    }

    function sortsOf(id) {
        const entry = sourceById(id);
        return entry ? entry.sorts : [];
    }

    function chosenSort(id) {
        const sorts = sortsOf(id);
        if (sorts.length === 0)
            return "";
        const wanted = sortChoice[id];
        return sorts.some(item => item.id === wanted) ? wanted : sorts[0].id;
    }

    function refreshSorting() {
        sorting = source === "all" ? "" : chosenSort(source);
    }

    function sortLabelFor(id) {
        const sorts = sortsOf(id);
        if (sorts.length === 0)
            return "";
        if (id === "wallhaven" && query.length > 0)
            return "Relevance";
        const current = chosenSort(id);
        const item = sorts.find(entry => entry.id === current);
        return item ? item.label : "";
    }

    function sortingLabel() {
        return source === "all" ? "" : sortLabelFor(source);
    }

    function entriesFor(id) {
        return id === "all" ? entries : entries.filter(entry => entry.source === id);
    }

    function setSort(sourceId, sortId) {
        if (!sortsOf(sourceId).some(item => item.id === sortId) || chosenSort(sourceId) === sortId)
            return;
        const next = Object.assign({}, sortChoice);
        next[sourceId] = sortId;
        sortChoice = next;
        refreshSorting();
        if (started && (source === "all" || source === sourceId))
            refreshSource(sourceId);
    }

    // Reloads one source from page 1 without touching the others. Same ordering rule as search():
    // all bookkeeping first, then the notifying assignments (entries, sourceReset), all under `busy`.
    function refreshSource(id) {
        if (activeIds.indexOf(id) < 0)
            return;
        busy = true;
        try {
            const proc = inflight[id];
            if (proc) {
                if (proc.running)
                    proc.running = false;
                const left = Object.assign({}, inflight);
                delete left[id];
                inflight = left;
            }
            const old = states[id];
            const state = { page: 0, hasMore: false, seed: "", error: "", skipped: false, retryAt: 0, hidden: 0, pending: [] };
            if (old && old.error === "limited" && old.retryAt > Date.now()) {
                state.error = old.error;
                state.retryAt = old.retryAt;
            }
            const nextStates = Object.assign({}, states);
            nextStates[id] = state;
            states = nextStates;
            const kept = entries.filter(entry => entry.source !== id);
            if (kept.length !== entries.length)
                entries = kept;
            sourceReset(id);
        } finally {
            busy = false;
        }
        if (!states[id].error) {
            beginBatch([id]);
            fetchSource(id, 1);
        }
        syncStatus();
    }

    function topicLabel(id) {
        const match = topics.find(item => item.id === id);
        return match ? match.label : String(id);
    }

    function toggleTopic(id) {
        if (!topics.some(item => item.id === id))
            return;
        const on = activeTopics.indexOf(id) >= 0;
        activeTopics = topics.map(item => item.id).filter(topicId => topicId === id ? !on : activeTopics.indexOf(topicId) >= 0);
        if (started)
            search(query);
    }

    function clearTopics() {
        if (activeTopics.length === 0)
            return;
        activeTopics = [];
        if (started)
            search(query);
    }

    // tag = { name, wallhavenId? }. The exact (id) search only exists on Wallhaven; every source
    // still gets the name as its query.
    function searchTag(tag) {
        const name = String((tag && tag.name) || "").trim();
        if (name.length === 0)
            return;
        exactTag = tag.wallhavenId ? { name: name, wallhavenId: Number(tag.wallhavenId) } : null;
        search(name);
    }

    function setFit(id) {
        if (!fits.some(item => item.id === id) || id === fit)
            return;
        Preferences.set("wallpaperOnlineFit", id);
        if (started)
            search(query);
    }

    function statusText() {
        if (error === "offline")
            return "Offline";
        if (error === "limited")
            return "Rate limited";
        if (error === "failed")
            return "Search failed";
        if (error === "nokey")
            return "Needs key";
        if (loading && entries.length === 0)
            return "Searching…";
        if (source === "all") {
            const answered = activeIds.filter(id => states[id] && states[id].page > 0 && !states[id].error && !states[id].skipped).length;
            return answered + (answered === 1 ? " source" : " sources");
        }
        return sortingLabel() || sourceLabel(source);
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

    function setSource(id, deferSearch) {
        if (id === source || !availableSources.some(entry => entry.id === id))
            return;
        busy = true;
        try {
            source = id;
            refreshSorting();
        } finally {
            busy = false;
        }
        // deferSearch: the caller searches right away with its own query.
        if (started && !deferSearch)
            search(query);
    }

    function cycleSource(step) {
        const list = availableSources;
        const at = Math.max(0, list.findIndex(entry => entry.id === source));
        setSource(list[(at + (step < 0 ? -1 : 1) + list.length) % list.length].id);
    }

    function cycleSorting() {
        const sorts = sortsOf(source);
        if (source === "all" || sorts.length === 0)
            return;
        const at = sorts.findIndex(item => item.id === chosenSort(source));
        setSort(source, sorts[(at + 1) % sorts.length].id);
    }

    function search(text, sortingValue) {
        const wanted = (text || "").trim();
        busy = true;
        try {
            // Any change of the user's query drops the exact tag it came from.
            if (exactTag && wanted !== exactTag.name)
                exactTag = null;
            if (sortingValue && source !== "all" && sortsOf(source).some(item => item.id === sortingValue)) {
                const next = Object.assign({}, sortChoice);
                next[source] = sortingValue;
                sortChoice = next;
            }
            // All bookkeeping first; the notifying assignments (query, entries) come last.
            generation++;
            cancelAll();
            suggestion = "";
            awaited = {};
            batchOpen = false;
            batchTimer.stop();

            const ids = source === "all"
                ? availableSources.filter(entry => entry.id !== "all" && (wanted.length === 0 || entry.search)).map(entry => entry.id)
                : [source];
            const fresh = {};
            const now = Date.now();
            for (const id of ids) {
                const old = states[id];
                const state = { page: 0, hasMore: false, seed: "", error: "", skipped: false, retryAt: 0, hidden: 0, pending: [] };
                // A rate limit outlives the search that hit it.
                if (old && old.error === "limited" && old.retryAt > now) {
                    state.error = old.error;
                    state.retryAt = old.retryAt;
                }
                fresh[id] = state;
            }
            activeIds = ids;
            states = fresh;
            refreshSorting();
            query = wanted;
            started = true;
            entries = [];
        } finally {
            busy = false;
        }

        const start = activeIds.filter(id => !states[id].error);
        beginBatch(start);
        for (const id of start)
            fetchSource(id, 1);
        fetchSuggestion(wanted);
        syncStatus();
    }

    // sourceId: page that one source only; without it every source that has more.
    function loadMore(sourceId) {
        if (busy)
            return;
        const ids = activeIds.filter(id => {
            const state = states[id];
            return (!sourceId || id === sourceId) && state && state.hasMore && !state.error && !state.skipped && !inflight[id];
        });
        if (ids.length === 0)
            return;
        beginBatch(ids);
        for (const id of ids)
            fetchSource(id, states[id].page + 1);
        syncStatus();
    }

    function retry() {
        if (busy)
            return;
        const now = Date.now();
        const ids = activeIds.filter(id => states[id] && states[id].error && now >= states[id].retryAt && !inflight[id]);
        if (ids.length === 0)
            return;
        beginBatch(ids);
        for (const id of ids) {
            states[id].error = "";
            fetchSource(id, Math.max(1, states[id].page + 1));
        }
        syncStatus();
    }

    function beginBatch(ids) {
        if (ids.length === 0)
            return;
        const next = batchOpen ? awaited : {};
        for (const id of ids)
            next[id] = true;
        awaited = next;
        if (!batchOpen) {
            batchOpen = true;
            batchTimer.restart();
        }
    }

    function fetchSuggestion(text) {
        if (text.length === 0)
            return;
        const proc = suggestComponent.createObject(root, { requestGeneration: generation, queryText: text });
        suggestProc = proc;
        proc.exec(["/usr/bin/python3", "-I", helperPath, "suggest", "--query", text]);
    }

    function handleSuggestion(proc, text, exitCode) {
        if (suggestProc !== proc)
            return;
        suggestProc = null;
        if (proc.requestGeneration !== generation || exitCode !== 0)
            return;
        try {
            const reply = JSON.parse(text);
            const value = reply && typeof reply.suggestion === "string" ? reply.suggestion.trim() : "";
            suggestion = value.toLowerCase() === proc.queryText.toLowerCase() ? "" : value;
        } catch (e) {
        }
    }

    function cancelAll() {
        if (suggestProc) {
            suggestProc.running = false;
            suggestProc = null;
        }
        for (const id of Object.keys(inflight)) {
            if (inflight[id] && inflight[id].running)
                inflight[id].running = false;
        }
        inflight = ({});
    }

    function environmentFor() {
        const env = {};
        const map = { unsplash: "UNSPLASH_ACCESS_KEY", pexels: "PEXELS_API_KEY", apod: "NASA_API_KEY" };
        for (const name of Object.keys(map)) {
            const key = keyFor(name);
            if (key.length > 0)
                env[map[name]] = key;
        }
        return env;
    }

    function fetchSource(id, number) {
        const state = states[id];
        const args = ["-I", helperPath, "search", "--source", id, "--page", String(number)];
        if (query.length > 0)
            args.push("--query", query);
        for (const topic of activeTopics)
            args.push("--topic", topic);
        if (id === "wallhaven" && exactTag && exactTag.wallhavenId)
            args.push("--wallhaven-tag", String(exactTag.wallhavenId));
        const sort = chosenSort(id);
        if (sort.length > 0)
            args.push("--sort", sort);
        args.push("--fit", fit);
        if (state.seed.length > 0)
            args.push("--seed", state.seed);
        const proc = searchComponent.createObject(root, {
            sourceId: id,
            requestedPage: number,
            requestGeneration: generation,
            environment: environmentFor()
        });
        const next = Object.assign({}, inflight);
        next[id] = proc;
        inflight = next;
        proc.exec(["/usr/bin/python3"].concat(args));
    }

    function handleReply(proc, text, exitCode) {
        if (proc.requestGeneration !== generation || inflight[proc.sourceId] !== proc)
            return;
        const id = proc.sourceId;
        const state = states[id];
        const next = Object.assign({}, inflight);
        delete next[id];
        inflight = next;
        if (!state) {
            const left = Object.assign({}, awaited);
            delete left[id];
            awaited = left;
            syncStatus();
            return;
        }

        let reply = null;
        try {
            reply = JSON.parse(text);
        } catch (e) {
            reply = null;
        }
        if (exitCode !== 0 || !reply || !Array.isArray(reply.entries)) {
            state.error = "failed";
            state.retryAt = Date.now();
        } else {
            // "unsupported" = no mapping for the active topics: skipped, not an error.
            state.skipped = reply.error === "unsupported";
            state.error = ["offline", "limited", "failed", "nokey"].indexOf(reply.error) >= 0 ? reply.error : "";
            if (state.error === "limited")
                state.retryAt = Date.now() + (Number(reply.retryAfter) > 0 ? Number(reply.retryAfter) : 60) * 1000;
            else if (state.error)
                state.retryAt = Date.now();
            if (!state.error || reply.entries.length > 0) {
                state.page = Number(reply.page) || proc.requestedPage;
                state.hasMore = !!reply.hasMore && !state.error && !state.skipped;
                if (reply.seed)
                    state.seed = String(reply.seed);
            }
            state.hidden += Math.max(0, Number(reply.hidden) || 0);
            const src = sourceById(id);
            for (const item of reply.entries)
                state.pending.push(makeEntry(src, item));
        }

        if (batchOpen) {
            const left = Object.assign({}, awaited);
            delete left[id];
            awaited = left;
            if (Object.keys(left).length === 0)
                flushBatch();
        } else {
            publishPending();
        }
        syncStatus();
    }

    function makeEntry(src, item) {
        const id = String(item.id || "").replace(/[^A-Za-z0-9_-]/g, "_").slice(0, 64);
        const ext = String(item.ext || "jpg").replace(/[^A-Za-z0-9]/g, "").toLowerCase() || "jpg";
        const name = src.id + "-" + id + "." + ext;
        const folder = WallpaperService.rootDir + "/" + src.folder;
        return {
            name: name,
            path: folder + "/" + name,
            folder: folder,
            size: Number(item.size) || 0,
            remote: true,
            id: id,
            source: src.id,
            title: String(item.title || ""),
            credit: String(item.credit || ""),
            full: String(item.full || ""),
            thumb: String(item.thumb || item.full || ""),
            page: String(item.page || ""),
            tags: Array.isArray(item.tags) ? item.tags.map(tag => String(tag).trim()).filter(tag => tag.length > 0).slice(0, 30) : [],
            width: Number(item.width) || 0,
            height: Number(item.height) || 0
        };
    }

    function flushBatch() {
        batchOpen = false;
        awaited = ({});
        batchTimer.stop();
        publishPending();
        syncStatus();
    }

    // Appends what has arrived, one result per source in turn.
    function publishPending() {
        const lists = activeIds.map(id => states[id] ? states[id].pending : []).filter(list => list.length > 0);
        if (lists.length === 0)
            return;
        const have = {};
        entries.forEach(entry => { have[entry.path] = true; });
        const known = Object.assign({}, byPath);
        const fresh = [];
        for (let round = 0; lists.some(list => round < list.length); round++) {
            for (const list of lists) {
                const entry = list[round];
                if (!entry || have[entry.path])
                    continue;
                have[entry.path] = true;
                known[entry.path] = entry;
                fresh.push(entry);
            }
        }
        for (const id of activeIds) {
            if (states[id])
                states[id].pending = [];
        }
        byPath = known;
        entries = entries.concat(fresh);
    }

    function syncStatus() {
        let busy = false;
        let more = false;
        let failures = [];
        let okCount = 0;
        let earliest = 0;
        const counts = {};
        for (const entry of entries)
            counts[entry.source] = (counts[entry.source] || 0) + 1;
        const summary = [];
        for (const src of sources) {
            const state = states[src.id];
            if (activeIds.indexOf(src.id) < 0 || !state)
                continue;
            summary.push({
                id: src.id,
                label: src.label,
                count: counts[src.id] || 0,
                loading: !!inflight[src.id],
                error: state.error,
                skipped: state.skipped,
                hidden: state.hidden,
                hasMore: state.hasMore && !state.error && !state.skipped
            });
        }
        sourceStatus = summary;
        for (const id of activeIds) {
            const state = states[id];
            if (!state)
                continue;
            if (inflight[id])
                busy = true;
            if (state.skipped)
                continue;
            if (state.hasMore && !state.error)
                more = true;
            if (state.error) {
                failures.push(state.error);
                earliest = earliest === 0 ? state.retryAt : Math.min(earliest, state.retryAt);
            } else {
                okCount++;
            }
        }
        loading = busy;
        hasMore = more;
        if (entries.length > 0 || busy || batchOpen || failures.length === 0 || okCount > 0) {
            error = "";
        } else {
            const rep = failures.find(kind => kind !== "offline");
            error = rep || "offline";
        }
        retryAt = failures.length > 0 ? earliest : 0;
    }

    // Fills tagCache[path] for the preview: the entry's own tags when the source gave any, else one
    // helper call. "loading" while that call runs; a failed call leaves no entry so a reopen retries.
    function requestTags(path) {
        const entry = byPath[path];
        if (!entry || tagCache[path] !== undefined)
            return;
        const next = Object.assign({}, tagCache);
        if (entry.tags.length > 0) {
            next[path] = entry.tags.map(name => ({ name: name }));
            tagCache = next;
            return;
        }
        if (tagSources.indexOf(entry.source) < 0) {
            next[path] = [];
            tagCache = next;
            return;
        }
        next[path] = "loading";
        tagCache = next;
        const proc = tagComponent.createObject(root, { entryPath: path });
        const procs = Object.assign({}, tagProcs);
        procs[path] = proc;
        tagProcs = procs;
        proc.exec(["/usr/bin/python3", "-I", helperPath, "tags", "--source", entry.source, "--id", entry.id]);
    }

    function handleTags(proc, text, exitCode) {
        const path = proc.entryPath;
        // A reply whose process is no longer the registered one is stale.
        if (tagProcs[path] !== proc)
            return;
        const procs = Object.assign({}, tagProcs);
        delete procs[path];
        tagProcs = procs;
        let list = null;
        try {
            const reply = exitCode === 0 ? JSON.parse(text) : null;
            if (reply && Array.isArray(reply.tags)) {
                list = [];
                for (const tag of reply.tags) {
                    const name = String((tag && tag.name) || "").trim();
                    if (name.length === 0)
                        continue;
                    list.push(tag.wallhavenId ? { name: name, wallhavenId: Number(tag.wallhavenId) } : { name: name });
                }
            }
        } catch (e) {
            list = null;
        }
        const next = Object.assign({}, tagCache);
        if (list)
            next[path] = list;
        else
            delete next[path];
        tagCache = next;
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
            "mkdir -p \"$(dirname \"$2\")\" && /usr/bin/curl -sSfL -m 300 -A \"$3\" -o \"$2.part\" \"$1\" && mv -f \"$2.part\" \"$2\" || { rm -f \"$2.part\"; exit 1; }",
            "_", entry.full, downloadingPath, userAgent]);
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

    Timer {
        id: batchTimer
        interval: root.batchWaitMs
        onTriggered: root.flushBatch()
    }

    // One process per request, so a late exit from a cancelled search still knows which search it belonged to.
    Component {
        id: searchComponent

        Process {
            id: proc
            property string sourceId: ""
            property int requestedPage: 1
            property int requestGeneration: 0
            stdout: StdioCollector { id: collector; waitForEnd: true }
            onExited: (exitCode, exitStatus) => {
                root.handleReply(proc, collector.text, exitCode);
                proc.destroy();
            }
        }
    }

    Component {
        id: tagComponent

        Process {
            id: proc
            property string entryPath: ""
            stdout: StdioCollector { id: collector; waitForEnd: true }
            onExited: (exitCode, exitStatus) => {
                root.handleTags(proc, collector.text, exitCode);
                proc.destroy();
            }
        }
    }

    Component {
        id: suggestComponent

        Process {
            id: proc
            property int requestGeneration: 0
            property string queryText: ""
            stdout: StdioCollector { id: collector; waitForEnd: true }
            onExited: (exitCode, exitStatus) => {
                root.handleSuggestion(proc, collector.text, exitCode);
                proc.destroy();
            }
        }
    }

    Process {
        id: downloadProcess
        onExited: (exitCode, exitStatus) => root.finishDownload(exitCode)
    }
}

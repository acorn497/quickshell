import QtQuick

// Online wallpaper browser: the second face of the Settings popup (Settings.qml `mode: "browser"`).
// Fixed-size content (Tokens.wallpaperBrowser*); Settings animates the panel around it.
// Data and downloads come from OnlineWallpaperService, which is always searched as source "all":
// the rail only filters what is already loaded (entriesFor) and pages one source (loadMore(id)).
// With an empty query and the rail on "All" the page is a curated landing (hero + one shelf per
// source); everything else is the flat grid.
FocusScope {
    id: browser

    required property var settings
    // True while the popup is open in browser mode; (de)activation resets the session.
    property bool active: false

    signal closeRequested()
    signal settingsRequested()

    readonly property int pad: Tokens.space4
    readonly property int gap: Tokens.space3
    // Gap + border of the accent ring, as WallpaperBoardPhoto draws its focus ring.
    readonly property int ringOutset: Tokens.space1
    readonly property int columns: Tokens.wallpaperBrowserColumns
    readonly property int recentLimit: 6
    readonly property int shelfLimit: 20
    // Overlays sit on arbitrary photos, so they stay dark/white whatever the theme is.
    readonly property color scrimColor: "#B8000000"
    readonly property color photoText: "#FFFFFF"
    readonly property color chipColor: "#38FFFFFF"
    readonly property color chipHoverColor: "#66FFFFFF"

    property string selectedSource: "all"
    property string previewPath: ""
    property string lastPreview: ""
    property string applyAfterDownload: ""
    // Cropping is non-destructive: only a range is stored (WallpaperService.setCrop). `cropSource` is
    // the photo the cropper is showing ("" = cropper closed; an online result shows its remote image),
    // `cropThenApply` whether Apply started it, `cropWaitInfo` a saved one whose size is still unknown.
    // `pendingCrops` = {path: rect} chosen for results being downloaded; stored once the file lands.
    property string cropSource: ""
    property bool cropThenApply: false
    property var cropInitial: null
    property var pendingCrops: ({})
    property string cropWaitInfo: ""
    property int cropWidth: 0
    property int cropHeight: 0
    property bool cropReturnToSearch: false
    property var recentQueries: []
    // Topic chip row: the focused chip (the trailing Clear chip is index topics.length).
    property int chipIndex: 0
    // Preview: keyboard focus inside the tag chips.
    property bool tagsActive: false
    property int tagIndex: 0

    // Landing state: which row holds the keyboard ("hero" or a source id), per-shelf cursor, hero index.
    property string landFocus: "hero"
    property var shelfCursor: ({})
    property int heroIndex: 0
    // Preview opened from the landing walks a snapshot of that row instead of the grid model.
    property var previewSnapshot: []
    property int previewIdx: 0
    property string previewOrigin: ""

    readonly property bool previewing: previewPath.length > 0
    readonly property bool searchFocused: searchInput.activeFocus
    // Any query or topic turns the page into a search; only the unfiltered "All" is the landing.
    readonly property bool filtered: OnlineWallpaperService.query.length > 0 || OnlineWallpaperService.activeTopics.length > 0
    readonly property bool landing: selectedSource === "all" && !filtered
    readonly property bool topicFocused: topicCatcher.activeFocus
    readonly property int topicCount: OnlineWallpaperService.activeTopics.length
    readonly property int chipCount: OnlineWallpaperService.topics.length + (topicCount > 0 ? 1 : 0)
    readonly property string topicNames: OnlineWallpaperService.activeTopics.map(id => OnlineWallpaperService.topicLabel(id)).join(" + ")
    readonly property var previewTags: {
        const cached = OnlineWallpaperService.tagCache[lastPreview];
        return Array.isArray(cached) ? cached.slice(0, 16) : [];
    }
    readonly property bool tagsLoading: OnlineWallpaperService.tagCache[lastPreview] === "loading"
    readonly property bool tagNav: tagsActive && previewing && previewTags.length > 0
    readonly property var statusList: OnlineWallpaperService.sourceStatus || []

    readonly property var shelfDefs: [
        { id: "wallhaven", subtitle: "" },
        { id: "bing", subtitle: "This week" },
        { id: "spotlight", subtitle: "Windows Spotlight" },
        { id: "cleveland", subtitle: "Paintings" },
        { id: "apod", subtitle: "Space" },
        { id: "commons", subtitle: "Featured" },
        { id: "openverse", subtitle: "Open licensed" },
        { id: "unsplash", subtitle: "Editorial" },
        { id: "pexels", subtitle: "Curated" }
    ]

    // One pass over the loaded entries: the paths per landing shelf plus the hero candidates
    // (Bing, then Spotlight; the first Wallhaven entry if neither answered). Rebuilt on every
    // append, so delegates read from it instead of being created from it.
    readonly property var landingData: {
        const buckets = {};
        for (const entry of OnlineWallpaperService.entries) {
            const list = buckets[entry.source] || (buckets[entry.source] = []);
            list.push(entry.path);
        }
        const shelves = {};
        let any = false;
        for (const def of shelfDefs) {
            const status = statusFor(def.id);
            const all = buckets[def.id] || [];
            const shown = !!status && (all.length > 0 || status.loading);
            any = any || shown;
            shelves[def.id] = {
                visible: shown,
                loading: !!status && status.loading && all.length === 0,
                paths: all.slice(0, shelfLimit),
                subtitle: def.id === "wallhaven" ? wallhavenSubtitle() : def.subtitle
            };
        }
        let hero = (buckets["bing"] || []).concat(buckets["spotlight"] || []);
        if (hero.length === 0 && buckets["wallhaven"])
            hero = [buckets["wallhaven"][0]];
        return { shelves: shelves, hero: hero, any: any };
    }
    readonly property var shelfInfo: landingData.shelves
    readonly property var heroPaths: landingData.hero
    readonly property string heroPath: heroPaths.length > 0 ? heroPaths[Math.min(heroIndex, heroPaths.length - 1)] : ""
    readonly property bool landingEmpty: heroPaths.length === 0 && !landingData.any

    readonly property var railItems: {
        const list = [{ id: "all", label: filtered ? "All" : "Discover", count: OnlineWallpaperService.entries.length, loading: OnlineWallpaperService.loading, error: "", skipped: false, hidden: 0 }];
        for (const status of statusList)
            list.push(status);
        return list;
    }
    readonly property var selectedStatus: statusFor(selectedSource)
    readonly property int hiddenCount: {
        let total = 0;
        for (const status of statusList) {
            if (selectedSource === "all" || status.id === selectedSource)
                total += status.hidden || 0;
        }
        return total;
    }
    readonly property string emptyError: selectedSource === "all" ? OnlineWallpaperService.error : (selectedStatus ? selectedStatus.error : "")
    readonly property bool skippedSelected: selectedSource !== "all" && selectedStatus !== null && selectedStatus.skipped === true
    readonly property bool emptyLoading: selectedSource === "all" ? OnlineWallpaperService.loading : (selectedStatus ? selectedStatus.loading : false)
    readonly property var sortOptions: {
        if (selectedSource === "all")
            return [];
        return OnlineWallpaperService.sortsOf(selectedSource).map(item => ({ label: item.label, value: item.id }));
    }
    readonly property var fitOptions: OnlineWallpaperService.fits.map(item => ({ label: item.label, value: item.id }))
    readonly property string viewSubtitle: {
        if (landing)
            return "Discover";
        const parts = [];
        const exact = OnlineWallpaperService.exactTag;
        if (OnlineWallpaperService.query.length > 0)
            parts.push(exact ? "Tag #" + exact.name : "Results for “" + OnlineWallpaperService.query + "”");
        else if (selectedSource !== "all")
            parts.push(OnlineWallpaperService.sourceLabel(selectedSource));
        if (topicNames.length > 0)
            parts.push(topicNames);
        return parts.length > 0 ? parts.join(" · ") : OnlineWallpaperService.sourceLabel(selectedSource);
    }
    readonly property string landingFocusPath: {
        if (landFocus === "hero")
            return heroPath;
        const info = shelfInfo[landFocus];
        if (!info || info.paths.length === 0)
            return "";
        return info.paths[cursorOf(landFocus)] || "";
    }
    readonly property string gridFocusPath: gridModel.count > 0 && gridView.currentIndex >= 0 && gridView.currentIndex < gridModel.count ? gridModel.get(gridView.currentIndex).path : ""
    readonly property string focusPath: previewing ? previewPath : (landing ? landingFocusPath : gridFocusPath)
    readonly property bool focusSavable: focusPath.length > 0 && OnlineWallpaperService.isPending(focusPath)
    readonly property var previewEntry: lastPreview.length > 0 ? OnlineWallpaperService.entryFor(lastPreview) : null
    readonly property var emptyActions: {
        const out = [];
        if (emptyLoading)
            return out;
        if (emptyError === "nokey") {
            out.push({ label: "Open Sources", kind: "sources" });
        } else if (emptyError.length > 0) {
            out.push({ label: "Try again", kind: "retry" });
        } else {
            if (hiddenCount > 0 && OnlineWallpaperService.fit !== "any")
                out.push({ label: "Show all " + hiddenCount + " hidden", kind: "fit" });
            if (OnlineWallpaperService.suggestion.length > 0)
                out.push({ label: "Search “" + OnlineWallpaperService.suggestion + "”", kind: "suggest" });
            if (topicCount > 0)
                out.push({ label: "Clear topics", kind: "topics" });
        }
        return out;
    }
    readonly property var hintGroups: {
        if (searchFocused)
            return [{ keys: ["↵"], label: "Search" }, { keys: ["↓"], label: "Results" }, { keys: ["Tab"], label: "Source" }, { keys: ["Esc"], label: "Close" }];
        if (topicFocused)
            return [{ keys: ["←", "→"], label: "Move" }, { keys: ["Space", "↵"], label: "Toggle" }, { keys: ["Esc", "↓"], label: "Back" }];
        const save = focusSavable ? [{ keys: ["S"], label: "Save" }] : [];
        if (previewing) {
            if (tagNav)
                return [{ keys: ["←", "→"], label: "Tag" }, { keys: ["↵"], label: "Search tag" }, { keys: ["↑", "Esc"], label: "Back" }];
            const tags = previewTags.length > 0 ? [{ keys: ["↓"], label: "Tags" }] : [];
            return [{ keys: ["←", "→"], label: "Browse" }].concat(save).concat([{ keys: ["A"], label: "Apply" }]).concat(tags).concat([{ keys: ["Esc"], label: "Back" }]);
        }
        return [{ keys: ["←", "↑", "↓", "→"], label: "Move" }, { keys: ["↵"], label: "Preview" }].concat(save).concat([
            { keys: ["A"], label: "Apply" },
            { keys: ["Tab"], label: "Source" },
            { keys: ["T"], label: "Topics" },
            { keys: ["/"], label: "Search" },
            { keys: ["Esc"], label: "Back" }
        ]);
    }

    function statusFor(id) {
        for (const status of statusList) {
            if (status.id === id)
                return status;
        }
        return null;
    }

    function wallhavenSubtitle() {
        if (OnlineWallpaperService.chosenSort("wallhaven") === "toplist")
            return "Top this month";
        return OnlineWallpaperService.sortLabelFor("wallhaven");
    }

    function errorLabel(code) {
        if (code === "offline")
            return "Offline";
        if (code === "limited")
            return "Rate limited";
        if (code === "nokey")
            return "Needs key";
        if (code === "failed")
            return "Search failed";
        return "";
    }

    function errorDetail(code) {
        if (code === "offline")
            return "Check your connection and try again.";
        if (code === "limited")
            return "Too many requests. Give it a moment.";
        if (code === "nokey")
            return "This source needs an API key.";
        return "Something went wrong while loading.";
    }

    function iconFor(id) {
        switch (id) {
        case "all": return "sparkles";
        case "wallhaven": return "monitor";
        case "commons": return "folder-open";
        case "openverse": return "badge-check";
        case "cleveland": return "palette";
        case "bing": return "sun";
        case "spotlight": return "star";
        case "picsum": return "image";
        case "apod": return "rocket";
        case "unsplash": return "cloud-sun";
        case "pexels": return "layout-grid";
        default: return "image";
        }
    }

    function fitLabel() {
        const match = OnlineWallpaperService.fits.find(item => item.id === OnlineWallpaperService.fit);
        return match ? match.label : OnlineWallpaperService.fit;
    }

    function hasMoreFor() {
        if (selectedSource === "all")
            return OnlineWallpaperService.hasMore;
        return selectedStatus ? selectedStatus.hasMore : false;
    }

    function focusEntry() {
        searchInput.forceActiveFocus();
    }

    function focusGrid() {
        keyCatcher.forceActiveFocus();
    }

    function focusTopics() {
        chipIndex = Math.max(0, Math.min(chipIndex, chipCount - 1));
        topicCatcher.forceActiveFocus();
    }

    function resetGridPosition() {
        gridView.currentIndex = 0;
        gridView.positionViewAtBeginning();
    }

    function toggleTopic(id) {
        previewPath = "";
        OnlineWallpaperService.toggleTopic(id);
        resetGridPosition();
    }

    function clearTopics() {
        previewPath = "";
        OnlineWallpaperService.clearTopics();
        chipIndex = Math.max(0, Math.min(chipIndex, chipCount - 1));
        resetGridPosition();
    }

    function activateChip(index) {
        const list = OnlineWallpaperService.topics;
        if (index >= 0 && index < list.length)
            toggleTopic(list[index].id);
        else if (topicCount > 0)
            clearTopics();
    }

    // A preview tag was chosen: search it (exactly, where the source knows the tag) and show the grid.
    function pickTag(tag) {
        if (!tag || !tag.name)
            return;
        debounce.stop();
        tagsActive = false;
        previewPath = "";
        searchInput.text = tag.name;
        rememberQuery(tag.name);
        const source = OnlineWallpaperService.sourceById(selectedSource);
        if (selectedSource !== "all" && source && !source.search)
            selectSource("all");
        OnlineWallpaperService.searchTag(tag);
        resetGridPosition();
        focusGrid();
    }

    function beginSession() {
        previewPath = "";
        applyAfterDownload = "";
        cropSource = "";
        pendingCrops = ({});
        cropWaitInfo = "";
        selectedSource = "all";
        resetLanding();
        const needsAll = OnlineWallpaperService.source !== "all";
        if (needsAll)
            OnlineWallpaperService.setSource("all", true);
        searchInput.text = OnlineWallpaperService.query;
        if (needsAll || !OnlineWallpaperService.started)
            OnlineWallpaperService.search(searchInput.text.trim());
        syncModel(true);
        gridView.currentIndex = 0;
        focusEntry();
    }

    function endSession() {
        debounce.stop();
        cropSource = "";
        pendingCrops = ({});
        cropWaitInfo = "";
        previewPath = "";
        gridModel.clear();
    }

    function resetLanding() {
        landFocus = "hero";
        shelfCursor = ({});
        heroIndex = 0;
        landingFlick.contentY = 0;
    }

    // Appends what the service published since the last call; anything that is not a pure append
    // (new search, other rail source) refills. Delegates survive appends, so images do not reload.
    // The landing has its own shelf models, so the grid stays empty there.
    function syncModel(reset) {
        if (!active)
            return;
        if (landing) {
            if (gridModel.count > 0)
                gridModel.clear();
            return;
        }
        const list = OnlineWallpaperService.entriesFor(selectedSource) || [];
        let have = gridModel.count;
        if (reset || have > list.length || (have > 0 && (gridModel.get(0).path !== list[0].path || gridModel.get(have - 1).path !== list[have - 1].path))) {
            gridModel.clear();
            have = 0;
        }
        for (let i = have; i < list.length; i++)
            gridModel.append({ path: list[i].path });
        if (gridView.currentIndex >= gridModel.count)
            gridView.currentIndex = Math.max(0, gridModel.count - 1);
    }

    function dropSourceRows(sourceId) {
        for (let i = gridModel.count - 1; i >= 0; i--) {
            const entry = OnlineWallpaperService.entryFor(gridModel.get(i).path);
            if (entry && entry.source === sourceId)
                gridModel.remove(i);
        }
        if (gridView.currentIndex >= gridModel.count)
            gridView.currentIndex = Math.max(0, gridModel.count - 1);
        const shelf = shelfItem(sourceId);
        if (shelf)
            shelf.sync();
    }

    function scheduleMore() {
        Qt.callLater(browser.maybeLoadMore);
    }

    function maybeLoadMore() {
        if (!active || landing || OnlineWallpaperService.busy || gridModel.count === 0 || !hasMoreFor())
            return;
        const remaining = gridView.contentHeight - gridView.contentY - gridView.height;
        const nearEnd = remaining < gridView.cellHeight * 2 || gridView.currentIndex >= gridModel.count - columns * 2;
        if (nearEnd)
            OnlineWallpaperService.loadMore(selectedSource === "all" ? undefined : selectedSource);
    }

    function rememberQuery(text) {
        const wanted = text.trim();
        if (wanted.length === 0)
            return;
        recentQueries = [wanted].concat(recentQueries.filter(item => item !== wanted)).slice(0, recentLimit);
    }

    function searchNow() {
        debounce.stop();
        const wanted = searchInput.text.trim();
        if (OnlineWallpaperService.started && wanted === OnlineWallpaperService.query && OnlineWallpaperService.error.length === 0)
            return;
        previewPath = "";
        OnlineWallpaperService.search(wanted);
    }

    function searchFor(text) {
        searchInput.text = text;
        rememberQuery(text);
        const source = OnlineWallpaperService.sourceById(selectedSource);
        if (selectedSource !== "all" && source && !source.search)
            selectSource("all");
        searchNow();
    }

    function selectSource(id) {
        if (id === selectedSource)
            return;
        selectedSource = id;
        previewPath = "";
        syncModel(true);
        gridView.currentIndex = 0;
        gridView.positionViewAtBeginning();
        scheduleMore();
    }

    function cycleSource(step) {
        const list = railItems;
        let at = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === selectedSource)
                at = i;
        }
        selectSource(list[(at + step + list.length) % list.length].id);
    }

    function runEmptyAction(kind) {
        if (kind === "fit")
            OnlineWallpaperService.setFit("any");
        else if (kind === "suggest")
            searchFor(OnlineWallpaperService.suggestion);
        else if (kind === "retry")
            OnlineWallpaperService.retry();
        else if (kind === "sources")
            settingsRequested();
        else if (kind === "topics")
            clearTopics();
    }

    // ---- landing navigation ---------------------------------------------
    function cursorOf(id) {
        const info = shelfInfo[id];
        const count = info ? info.paths.length : 0;
        return Math.max(0, Math.min(shelfCursor[id] || 0, count - 1));
    }

    function setCursor(id, index) {
        const next = Object.assign({}, shelfCursor);
        next[id] = index;
        shelfCursor = next;
    }

    function shelfItem(id) {
        for (let i = 0; i < shelfDefs.length; i++) {
            if (shelfDefs[i].id === id)
                return shelfRepeater.itemAt(i);
        }
        return null;
    }

    function landingOrder() {
        const out = ["hero"];
        for (const def of shelfDefs) {
            const info = shelfInfo[def.id];
            if (info && info.visible)
                out.push(def.id);
        }
        return out;
    }

    function revealRow(id) {
        const item = id === "hero" ? heroBox : shelfItem(id);
        if (!item)
            return;
        const top = landingColumn.y + item.y - ringOutset;
        const bottom = landingColumn.y + item.y + item.height + gap;
        let target = landingFlick.contentY;
        if (top < target)
            target = top;
        else if (bottom > target + landingFlick.height)
            target = bottom - landingFlick.height;
        target = Math.max(0, Math.min(Math.max(0, landingFlick.contentHeight - landingFlick.height), target));
        scrollAnim.stop();
        scrollAnim.to = target;
        scrollAnim.start();
    }

    function moveLandRow(step) {
        const order = landingOrder();
        const at = Math.max(0, order.indexOf(landFocus));
        if (step < 0 && at === 0) {
            focusEntry();
            return;
        }
        landFocus = order[Math.max(0, Math.min(order.length - 1, at + step))];
        revealRow(landFocus);
    }

    function cycleHero(step) {
        const count = heroPaths.length;
        if (count > 1)
            heroIndex = (heroIndex + step + count) % count;
    }

    function moveLandColumn(step) {
        if (landFocus === "hero") {
            cycleHero(step);
            return;
        }
        const info = shelfInfo[landFocus];
        if (!info || info.paths.length === 0)
            return;
        const next = Math.max(0, Math.min(info.paths.length - 1, cursorOf(landFocus) + step));
        setCursor(landFocus, next);
        const item = shelfItem(landFocus);
        if (item)
            item.view.positionViewAtIndex(next, ListView.Contain);
    }

    function openLandingPreview() {
        if (landFocus === "hero") {
            previewSnapshot = heroPaths.slice();
            previewIdx = Math.min(heroIndex, heroPaths.length - 1);
        } else {
            const info = shelfInfo[landFocus];
            if (!info)
                return;
            previewSnapshot = info.paths.slice();
            previewIdx = cursorOf(landFocus);
        }
        if (previewIdx < 0 || previewIdx >= previewSnapshot.length) {
            previewSnapshot = [];
            return;
        }
        previewOrigin = landFocus;
        previewPath = previewSnapshot[previewIdx];
    }

    function stepSnapshot(delta) {
        const next = Math.max(0, Math.min(previewSnapshot.length - 1, previewIdx + delta));
        previewIdx = next;
        previewPath = previewSnapshot[next];
        if (previewOrigin === "hero") {
            heroIndex = next;
        } else {
            setCursor(previewOrigin, next);
            const item = shelfItem(previewOrigin);
            if (item)
                item.view.positionViewAtIndex(next, ListView.Contain);
        }
    }

    // ---- grid navigation ------------------------------------------------
    function moveCurrent(delta) {
        if (previewing && previewSnapshot.length > 0) {
            stepSnapshot(delta);
            return;
        }
        const count = gridModel.count;
        if (count === 0)
            return;
        const next = Math.max(0, Math.min(count - 1, gridView.currentIndex + delta));
        gridView.currentIndex = next;
        gridView.positionViewAtIndex(next, GridView.Contain);
        if (previewing)
            previewPath = gridModel.get(next).path;
        scheduleMore();
    }

    function openPreviewAt(index) {
        if (index < 0 || index >= gridModel.count)
            return;
        previewSnapshot = [];
        gridView.currentIndex = index;
        previewPath = gridModel.get(index).path;
    }

    // Thumbs/photos of saved items show their stored range; reading cropRevision re-runs bindings
    // when a render lands.
    function thumbOf(path) {
        WallpaperService.cropRevision;
        return WallpaperService.thumbFor(path);
    }

    function fullUrl(path) {
        WallpaperService.cropRevision;
        if (OnlineWallpaperService.isPending(path))
            return WallpaperService.fileUrl(path);
        return WallpaperService.displayUrl(path);
    }

    // Receiving an online result (Save or Apply): a portrait one gets its range chosen first, on the
    // remote image; nothing is downloaded if that is cancelled.
    function receive(path, thenApply) {
        const entry = OnlineWallpaperService.entryFor(path);
        if (entry && entry.width > 0 && entry.height > 0 && WallpaperService.needsCrop(entry.width, entry.height)) {
            beginCrop(path, entry.width, entry.height, thenApply, null);
            return;
        }
        if (thenApply)
            applyAfterDownload = path;
        OnlineWallpaperService.download(path);
    }

    function savePath(path) {
        if (path.length > 0 && cropSource.length === 0 && OnlineWallpaperService.isPending(path))
            receive(path, false);
    }

    // The same call the classic picker and the board end in; shell.qml's WallpaperService
    // Connections (onApplied) then run the accent update. A result that is not on disk yet is
    // received first (cropper for portrait ones) and applied when the download lands.
    function applyPath(path) {
        if (path.length === 0 || cropSource.length > 0)
            return;
        if (OnlineWallpaperService.isPending(path)) {
            receive(path, true);
            return;
        }
        applyLocal(path);
    }

    // A saved photo: apply it, asking for a range first when it is not wide enough for the screen
    // and has none yet.
    function applyLocal(path) {
        const info = WallpaperService.imageInfo(path);
        if (!(info.width > 0 && info.height > 0)) {
            cropWaitInfo = path;
            WallpaperService.requestImageInfo(path);
            infoTimeout.restart();
            return;
        }
        cropWaitInfo = "";
        infoTimeout.stop();
        if (WallpaperService.needsCrop(info.width, info.height) && !WallpaperService.cropFor(path))
            beginCrop(path, info.width, info.height, true, null);
        else
            WallpaperService.apply(path);
    }

    function beginCrop(path, width, height, thenApply, initial) {
        cropReturnToSearch = searchFocused;
        cropWidth = width;
        cropHeight = height;
        cropThenApply = thenApply;
        cropInitial = initial;
        cropSource = path;
        cropper.start();
    }

    // The range was confirmed. A saved photo stores it now; a result is downloaded first and
    // stores it when the file lands (onDownloaded).
    function cropAccepted(rect) {
        const path = cropSource;
        const thenApply = cropThenApply;
        if (path.length === 0)
            return;
        if (OnlineWallpaperService.isPending(path)) {
            const crops = Object.assign({}, pendingCrops);
            crops[path] = rect;
            pendingCrops = crops;
            if (thenApply)
                applyAfterDownload = path;
            OnlineWallpaperService.download(path);
            endCrop();
            return;
        }
        endCrop();
        WallpaperService.setCrop(path, rect);
        if (thenApply)
            WallpaperService.apply(path);
    }

    function dropPendingCrop(path) {
        if (!pendingCrops.hasOwnProperty(path))
            return;
        const crops = Object.assign({}, pendingCrops);
        delete crops[path];
        pendingCrops = crops;
    }

    // Back to the panel.
    function endCrop() {
        cropSource = "";
        cropInitial = null;
        cropThenApply = false;
        if (cropReturnToSearch)
            focusEntry();
        else
            focusGrid();
    }

    function handleEscape() {
        if (tagNav)
            tagsActive = false;
        else if (previewing)
            previewPath = "";
        else if (searchFocused)
            closeRequested();
        else
            focusEntry();
    }

    function keyLabel(key) {
        switch (key) {
        case Qt.Key_Left: return "←";
        case Qt.Key_Right: return "→";
        case Qt.Key_Up: return "↑";
        case Qt.Key_Down: return "↓";
        case Qt.Key_Return:
        case Qt.Key_Enter: return "↵";
        case Qt.Key_Escape: return "Esc";
        case Qt.Key_Tab:
        case Qt.Key_Backtab: return "Tab";
        case Qt.Key_Slash: return "/";
        case Qt.Key_Space: return "Space";
        case Qt.Key_T: return "T";
        case Qt.Key_S: return "S";
        case Qt.Key_A: return "A";
        default: return "";
        }
    }

    onPreviewPathChanged: {
        tagsActive = false;
        if (previewPath.length > 0) {
            lastPreview = previewPath;
            OnlineWallpaperService.requestTags(previewPath);
        } else
            previewSnapshot = [];
    }
    onLandingChanged: {
        if (!active)
            return;
        previewPath = "";
        syncModel(true);
        gridView.currentIndex = 0;
        if (landing)
            resetLanding();
    }
    onActiveChanged: {
        if (active)
            beginSession();
        else
            endSession();
    }
    Component.onCompleted: {
        if (active)
            beginSession();
    }

    ListModel {
        id: gridModel
    }

    Timer {
        id: debounce

        interval: 500
        onTriggered: browser.searchNow()
    }

    Connections {
        target: OnlineWallpaperService

        function onEntriesChanged() {
            browser.syncModel(false);
            browser.scheduleMore();
        }

        // One source was reloaded (sort change): drop its rows here and in its shelf.
        function onSourceReset(sourceId) {
            browser.dropSourceRows(sourceId);
        }

        function onSourceStatusChanged() {
            if (browser.selectedSource !== "all" && browser.selectedStatus === null)
                browser.selectSource("all");
            browser.scheduleMore();
        }

        function onDownloaded(path) {
            if (browser.pendingCrops.hasOwnProperty(path)) {
                const rect = browser.pendingCrops[path];
                browser.dropPendingCrop(path);
                WallpaperService.setCrop(path, rect);
                if (browser.applyAfterDownload === path) {
                    browser.applyAfterDownload = "";
                    WallpaperService.apply(path);
                }
                return;
            }
            if (browser.applyAfterDownload === path) {
                browser.applyAfterDownload = "";
                browser.applyLocal(path);
            }
        }

        function onDownloadFailed(path) {
            browser.dropPendingCrop(path);
            if (browser.applyAfterDownload === path)
                browser.applyAfterDownload = "";
        }
    }

    Connections {
        target: WallpaperService

        function onImageInfoCacheChanged() {
            if (browser.cropWaitInfo.length > 0 && WallpaperService.imageInfo(browser.cropWaitInfo).width > 0)
                browser.applyLocal(browser.cropWaitInfo);
        }
    }

    // A photo whose size never arrives is applied as it is rather than leaving the click dead.
    Timer {
        id: infoTimeout

        interval: 4000
        onTriggered: {
            const path = browser.cropWaitInfo;
            browser.cropWaitInfo = "";
            if (path.length > 0)
                WallpaperService.apply(path);
        }
    }

    // Keyboard owner while the grid (not the search field) has focus.
    Item {
        id: keyCatcher

        focus: true

        Keys.onPressed: function(event) {
            const label = browser.keyLabel(event.key);
            if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) {
                if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
                    browser.focusEntry();
                    event.accepted = true;
                }
                return;
            }
            const onLanding = browser.landing && !browser.previewing;
            let handled = true;
            switch (event.key) {
            case Qt.Key_Left:
                if (browser.tagNav)
                    browser.tagIndex = Math.max(0, browser.tagIndex - 1);
                else if (onLanding)
                    browser.moveLandColumn(-1);
                else
                    browser.moveCurrent(-1);
                break;
            case Qt.Key_Right:
                if (browser.tagNav)
                    browser.tagIndex = Math.min(browser.previewTags.length - 1, browser.tagIndex + 1);
                else if (onLanding)
                    browser.moveLandColumn(1);
                else
                    browser.moveCurrent(1);
                break;
            case Qt.Key_Up:
                if (browser.tagNav)
                    browser.tagsActive = false;
                else if (browser.previewing)
                    handled = false;
                else if (onLanding)
                    browser.moveLandRow(-1);
                else if (gridView.currentIndex < browser.columns)
                    browser.focusEntry();
                else
                    browser.moveCurrent(-browser.columns);
                break;
            case Qt.Key_Down:
                if (browser.previewing && !browser.tagNav && browser.previewTags.length > 0) {
                    browser.tagIndex = 0;
                    browser.tagsActive = true;
                } else if (browser.previewing)
                    handled = false;
                else if (onLanding)
                    browser.moveLandRow(1);
                else
                    browser.moveCurrent(browser.columns);
                break;
            case Qt.Key_PageUp:
                if (onLanding)
                    browser.moveLandRow(-1);
                else
                    browser.moveCurrent(-browser.columns * 3);
                break;
            case Qt.Key_PageDown:
                if (onLanding)
                    browser.moveLandRow(1);
                else
                    browser.moveCurrent(browser.columns * 3);
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
                if (browser.tagNav)
                    browser.pickTag(browser.previewTags[Math.min(browser.tagIndex, browser.previewTags.length - 1)]);
                else if (onLanding)
                    browser.openLandingPreview();
                else if (!browser.previewing)
                    browser.openPreviewAt(gridView.currentIndex);
                break;
            case Qt.Key_S:
                browser.savePath(browser.focusPath);
                break;
            case Qt.Key_A:
                browser.applyPath(browser.focusPath);
                break;
            case Qt.Key_Tab:
                browser.cycleSource(1);
                break;
            case Qt.Key_Backtab:
                browser.cycleSource(-1);
                break;
            case Qt.Key_Slash:
                browser.focusEntry();
                break;
            case Qt.Key_T:
                browser.focusTopics();
                break;
            case Qt.Key_Escape:
                browser.handleEscape();
                break;
            default:
                handled = false;
            }
            event.accepted = handled;
            if (handled)
                hints.press(label);
        }

        Keys.onReleased: function(event) {
            if (!event.isAutoRepeat)
                hints.release(browser.keyLabel(event.key));
        }
    }

    // Keyboard owner while the topic chip row has focus.
    Item {
        id: topicCatcher

        Keys.onPressed: function(event) {
            const label = browser.keyLabel(event.key);
            if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                return;
            let handled = true;
            switch (event.key) {
            case Qt.Key_Left:
                browser.chipIndex = Math.max(0, browser.chipIndex - 1);
                break;
            case Qt.Key_Right:
                browser.chipIndex = Math.min(browser.chipCount - 1, browser.chipIndex + 1);
                break;
            case Qt.Key_Space:
            case Qt.Key_Return:
            case Qt.Key_Enter:
                browser.activateChip(browser.chipIndex);
                break;
            case Qt.Key_Down:
            case Qt.Key_Escape:
                browser.focusGrid();
                break;
            case Qt.Key_Up:
            case Qt.Key_Slash:
                browser.focusEntry();
                break;
            default:
                handled = false;
            }
            event.accepted = handled;
            if (handled)
                hints.press(label);
        }

        Keys.onReleased: function(event) {
            if (!event.isAutoRepeat)
                hints.release(browser.keyLabel(event.key));
        }
    }

    // One card for the grid and the shelves. The hosting view supplies cellWidth/cellHeight/focusIndex
    // and the activated/focusRequested signals, so the grid and the shelves share the same look.
    Component {
        id: cardDelegate

        Item {
            id: cell

            required property int index
            required property string path
            readonly property var owner: ListView.view || GridView.view
            readonly property var entry: OnlineWallpaperService.entryFor(path)
            readonly property bool pending: OnlineWallpaperService.isPending(path)
            readonly property bool current: owner !== null && owner.focusIndex === index
            // Hidden views (landing while the grid shows, either while previewing) load nothing.
            readonly property bool live: owner !== null && owner.visible
            readonly property bool hot: tileMouse.containsMouse || saveMouse.containsMouse || applyMouse.containsMouse
            readonly property bool saving: OnlineWallpaperService.downloadingPath === path || OnlineWallpaperService.downloadQueue.indexOf(path) >= 0
            readonly property bool showInfo: hot || current
            readonly property string infoText: {
                if (!entry)
                    return "";
                const parts = [OnlineWallpaperService.sourceLabel(entry.source)];
                if (entry.width > 0 && entry.height > 0)
                    parts.push(entry.width + " × " + entry.height);
                return parts.join(" · ");
            }

            width: owner ? owner.cellWidth : 0
            height: owner ? owner.cellHeight : 0

            Item {
                id: tile

                anchors.fill: parent
                anchors.margins: browser.gap / 2

                Item {
                    id: art

                    anchors.fill: parent

                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.radiusTile
                        color: browser.settings.cardColor
                    }

                    // Decoded at thumbnail size (Spotlight's thumbs are the 3840 originals) and
                    // drawn by the rounded-image shader instead of a layer + OpacityMask.
                    Image {
                        id: thumbImage

                        visible: false
                        source: cell.live ? browser.thumbOf(cell.path) : ""
                        asynchronous: true
                        cache: true
                        sourceSize.width: 480
                        sourceSize.height: 270
                    }

                    ShaderEffect {
                        anchors.fill: parent
                        visible: thumbImage.status === Image.Ready
                        property var src: thumbImage
                        property size itemSize: Qt.size(width, height)
                        property real radius: Tokens.radiusTile
                        property real imageAspect: thumbImage.implicitHeight > 0 ? thumbImage.implicitWidth / thumbImage.implicitHeight : 0
                        fragmentShader: Qt.resolvedUrl("../shaders/rounded-image.frag.qsb")
                    }

                    Rectangle {
                        radius: Tokens.radiusTile
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: Tokens.tileMedium + Tokens.space6
                        opacity: cell.showInfo ? 1 : 0
                        gradient: Gradient {
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 1; color: browser.scrimColor }
                        }

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Tokens.durFast
                            }
                        }
                    }
                }

                MouseArea {
                    id: tileMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        cell.owner.activated(cell.index);
                        browser.focusGrid();
                    }
                }

                Item {
                    id: infoRow

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: Tokens.space2
                    height: Tokens.tileSmall - Tokens.space1
                    opacity: cell.showInfo ? 1 : 0
                    visible: opacity > 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Tokens.durFast
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.right: chips.left
                        anchors.rightMargin: Tokens.space2
                        anchors.verticalCenter: parent.verticalCenter
                        text: cell.infoText
                        elide: Text.ElideRight
                        color: browser.photoText
                        font.family: browser.settings.textFamily
                        font.pixelSize: Tokens.textCaption
                    }

                    Row {
                        id: chips

                        spacing: Tokens.space1
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            visible: cell.pending
                            width: infoRow.height
                            height: infoRow.height
                            radius: width / 2
                            opacity: cell.saving ? 0.6 : 1
                            color: saveMouse.containsMouse ? browser.chipHoverColor : browser.chipColor

                            SvgIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                iconName: cell.saving ? "refresh-cw" : "download"
                                iconSize: Tokens.iconSmall
                                iconColor: browser.photoText
                            }

                            MouseArea {
                                id: saveMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    cell.owner.focusRequested(cell.index);
                                    browser.savePath(cell.path);
                                }
                            }
                        }

                        Rectangle {
                            width: infoRow.height
                            height: infoRow.height
                            radius: width / 2
                            color: applyMouse.containsMouse ? browser.chipHoverColor : browser.chipColor

                            SvgIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                iconName: "monitor"
                                iconSize: Tokens.iconSmall
                                iconColor: browser.photoText
                            }

                            MouseArea {
                                id: applyMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    cell.owner.focusRequested(cell.index);
                                    browser.applyPath(cell.path);
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: !cell.pending
                    width: Tokens.iconLarge
                    height: Tokens.iconLarge
                    radius: width / 2
                    color: browser.settings.accentColor
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Tokens.space2

                    Text {
                        anchors.centerIn: parent
                        text: "✓"
                        color: browser.settings.backgroundColor
                        font.family: browser.settings.textFamily
                        font.pixelSize: Tokens.textSmall
                        font.weight: Tokens.weightTitle
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -browser.ringOutset
                    radius: Tokens.radiusTile + browser.ringOutset
                    color: "transparent"
                    border.width: Tokens.borderThick
                    border.color: browser.settings.accentColor
                    opacity: cell.current ? 1 : 0
                    visible: opacity > 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Tokens.durFast
                        }
                    }
                }
            }
        }
    }

    // ---- header ---------------------------------------------------------
    Item {
        id: header

        height: Tokens.wallpaperBrowserHeaderHeight
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            leftMargin: browser.pad
            rightMargin: browser.pad
        }

        Column {
            id: titleBlock

            width: Tokens.wallpaperBrowserTitleWidth
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            Text {
                text: "Wallpapers"
                color: browser.settings.textColor
                font.family: browser.settings.titleFamily
                font.pixelSize: Tokens.textTitle
                font.weight: Tokens.weightTitle
            }

            Text {
                width: parent.width
                text: browser.viewSubtitle
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: browser.settings.mutedTextColor
                font.family: browser.settings.textFamily
                font.pixelSize: Tokens.textSmall
            }
        }

        Rectangle {
            id: searchBox

            width: Tokens.wallpaperBrowserSearchWidth
            height: Tokens.tileMedium + Tokens.space2
            radius: Tokens.radiusTile
            color: browser.settings.mutedCardColor
            border.color: searchInput.activeFocus ? browser.settings.accentColor : browser.settings.softBorderColor
            border.width: Tokens.borderThin
            anchors {
                left: titleBlock.right
                leftMargin: Tokens.space5
                verticalCenter: parent.verticalCenter
            }

            SvgIcon {
                id: searchIcon

                iconName: "search"
                iconSize: Tokens.iconMedium
                iconColor: browser.settings.mutedTextColor
                anchors.left: parent.left
                anchors.leftMargin: Tokens.space3
            }

            // "#" prefix while the query is an exact tag picked in the preview.
            Rectangle {
                id: tagBadge

                readonly property bool tagged: OnlineWallpaperService.exactTag !== null && searchInput.text.trim() === OnlineWallpaperService.exactTag.name

                visible: tagged
                width: height
                height: Tokens.iconMedium + Tokens.space1
                radius: height / 2
                color: browser.settings.accentColor
                anchors.left: searchIcon.right
                anchors.leftMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "#"
                    color: browser.settings.backgroundColor
                    font.family: browser.settings.textFamily
                    font.pixelSize: Tokens.textSmall
                    font.weight: Tokens.weightTitle
                }
            }

            TextInput {
                id: searchInput

                color: browser.settings.textColor
                selectionColor: browser.settings.accentColor
                selectedTextColor: browser.settings.backgroundColor
                font.family: browser.settings.textFamily
                font.pixelSize: Tokens.textBodyLarge
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                anchors {
                    left: tagBadge.visible ? tagBadge.right : searchIcon.right
                    leftMargin: Tokens.space2
                    right: parent.right
                    rightMargin: Tokens.space3
                    top: parent.top
                    bottom: parent.bottom
                }
                onTextEdited: debounce.restart()
                onActiveFocusChanged: browser.settings.englishInputFocusChanged(activeFocus)

                Keys.onPressed: function(event) {
                    const label = browser.keyLabel(event.key);
                    let handled = true;
                    switch (event.key) {
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        browser.rememberQuery(searchInput.text);
                        browser.searchNow();
                        browser.focusGrid();
                        break;
                    case Qt.Key_Down:
                        browser.focusGrid();
                        break;
                    case Qt.Key_Escape:
                        browser.handleEscape();
                        break;
                    case Qt.Key_Tab:
                        browser.cycleSource(1);
                        break;
                    case Qt.Key_Backtab:
                        browser.cycleSource(-1);
                        break;
                    default:
                        handled = false;
                    }
                    event.accepted = handled;
                    if (handled)
                        hints.press(label);
                }

                Keys.onReleased: function(event) {
                    if (!event.isAutoRepeat)
                        hints.release(browser.keyLabel(event.key));
                }

                Text {
                    visible: searchInput.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Search wallpapers"
                    color: browser.settings.mutedTextColor
                    font: searchInput.font
                }
            }
        }

        IconButton {
            id: closeButton

            buttonSize: Tokens.tileSmall
            iconName: "x"
            iconSize: Tokens.iconSmall
            backgroundColor: "transparent"
            hoverColor: browser.settings.backgroundColorAlt
            pressedColor: browser.settings.backgroundColorAlt
            borderColor: "transparent"
            iconColor: browser.settings.textColor
            tooltipText: "Close"
            tooltipDirection: "left"
            tooltipBackgroundColor: browser.settings.backgroundColor
            tooltipBorderColor: browser.settings.borderColor
            tooltipTextColor: browser.settings.textColor
            tooltipTextFamily: browser.settings.textFamily
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            onClicked: browser.closeRequested()
        }

        Row {
            id: controls

            spacing: Tokens.space3
            anchors.right: closeButton.left
            anchors.rightMargin: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                id: sortControl

                visible: browser.sortOptions.length > 0
                height: Tokens.tileSmall
                width: sortRow.width + Tokens.space1 * 2
                radius: Tokens.radiusTile
                color: browser.settings.mutedCardColor

                Row {
                    id: sortRow

                    anchors.centerIn: parent

                    Repeater {
                        model: browser.sortOptions

                        Rectangle {
                            id: sortSegment

                            required property var modelData
                            readonly property bool selected: modelData.value === OnlineWallpaperService.chosenSort(browser.selectedSource)

                            height: sortControl.height - Tokens.space1 * 2
                            width: sortLabel.implicitWidth + Tokens.space4
                            radius: Tokens.radiusTile - Tokens.space1
                            color: selected ? browser.settings.activeFillColor : "transparent"

                            Text {
                                id: sortLabel

                                anchors.centerIn: parent
                                text: sortSegment.modelData.label
                                color: sortSegment.selected ? browser.settings.textColor : browser.settings.mutedTextColor
                                font.family: browser.settings.textFamily
                                font.pixelSize: Tokens.textSmall
                                font.weight: Tokens.weightEmphasis
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: OnlineWallpaperService.setSort(browser.selectedSource, sortSegment.modelData.value)
                            }
                        }
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Fit"
                color: browser.settings.mutedTextColor
                font.family: browser.settings.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightEmphasis
            }

            Rectangle {
                id: fitControl

                height: Tokens.tileSmall
                width: fitRow.width + Tokens.space1 * 2
                radius: Tokens.radiusTile
                color: browser.settings.mutedCardColor

                Row {
                    id: fitRow

                    anchors.centerIn: parent

                    Repeater {
                        model: browser.fitOptions

                        Rectangle {
                            id: fitSegment

                            required property var modelData
                            readonly property bool selected: modelData.value === OnlineWallpaperService.fit

                            height: fitControl.height - Tokens.space1 * 2
                            width: fitLabelText.implicitWidth + Tokens.space4
                            radius: Tokens.radiusTile - Tokens.space1
                            color: selected ? browser.settings.activeFillColor : "transparent"

                            Text {
                                id: fitLabelText

                                anchors.centerIn: parent
                                text: fitSegment.modelData.label
                                color: fitSegment.selected ? browser.settings.textColor : browser.settings.mutedTextColor
                                font.family: browser.settings.textFamily
                                font.pixelSize: Tokens.textSmall
                                font.weight: Tokens.weightEmphasis
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: OnlineWallpaperService.setFit(fitSegment.modelData.value)
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: headerRule

        height: 1
        color: Qt.rgba(browser.settings.textColor.r, browser.settings.textColor.g, browser.settings.textColor.b, 0.333)
        opacity: 0.36
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
        }
    }

    // ---- topics ---------------------------------------------------------
    Item {
        id: topicBar

        height: Tokens.tileSmall
        anchors {
            top: headerRule.bottom
            topMargin: Tokens.space3
            left: parent.left
            right: parent.right
            leftMargin: browser.pad
            rightMargin: browser.pad
        }

        Row {
            spacing: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter

            Repeater {
                model: OnlineWallpaperService.topics

                Rectangle {
                    id: topicChip

                    required property var modelData
                    required property int index
                    readonly property bool on: OnlineWallpaperService.activeTopics.indexOf(modelData.id) >= 0
                    readonly property bool ringed: browser.topicFocused && browser.chipIndex === index

                    height: Tokens.tileSmall - Tokens.space1
                    width: topicText.implicitWidth + Tokens.space5
                    radius: height / 2
                    color: on ? browser.settings.accentColor : topicMouse.containsMouse ? browser.settings.activeFillColor : browser.settings.mutedCardColor
                    border.width: ringed ? Tokens.borderThick : 0
                    border.color: on ? browser.settings.textColor : browser.settings.accentColor

                    Text {
                        id: topicText

                        anchors.centerIn: parent
                        text: topicChip.modelData.label
                        color: topicChip.on ? browser.settings.backgroundColor : browser.settings.textColor
                        font.family: browser.settings.textFamily
                        font.pixelSize: Tokens.textSmall
                        font.weight: topicChip.on ? Tokens.weightTitle : Tokens.weightEmphasis
                    }

                    MouseArea {
                        id: topicMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            browser.chipIndex = topicChip.index;
                            browser.toggleTopic(topicChip.modelData.id);
                            browser.focusGrid();
                        }
                    }
                }
            }

            Rectangle {
                id: clearChip

                readonly property bool ringed: browser.topicFocused && browser.chipIndex === OnlineWallpaperService.topics.length

                visible: browser.topicCount > 0
                height: Tokens.tileSmall - Tokens.space1
                width: clearText.implicitWidth + Tokens.space5
                radius: height / 2
                color: clearMouse.containsMouse ? browser.settings.activeFillColor : "transparent"
                border.width: ringed ? Tokens.borderThick : 0
                border.color: browser.settings.accentColor

                Text {
                    id: clearText

                    anchors.centerIn: parent
                    text: "Clear"
                    color: browser.settings.accentColor
                    font.family: browser.settings.textFamily
                    font.pixelSize: Tokens.textSmall
                    font.weight: Tokens.weightEmphasis
                }

                MouseArea {
                    id: clearMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        browser.clearTopics();
                        browser.focusGrid();
                    }
                }
            }
        }
    }

    // ---- body -----------------------------------------------------------
    Item {
        id: body

        anchors {
            top: topicBar.bottom
            topMargin: Tokens.space3
            bottom: hintBar.top
            left: parent.left
            right: parent.right
            leftMargin: browser.pad
            rightMargin: browser.pad
        }

        Item {
            id: rail

            width: Tokens.wallpaperBrowserRailWidth
            height: parent.height
            visible: !browser.previewing

            Column {
                id: railList

                spacing: Tokens.space1
                width: parent.width

                Repeater {
                    model: browser.railItems

                    Rectangle {
                        id: railRow

                        required property var modelData
                        readonly property bool selected: modelData.id === browser.selectedSource
                        readonly property bool showCount: modelData.count > 0 && !modelData.skipped && (modelData.id !== "all" || browser.filtered)
                        readonly property string badge: modelData.skipped ? "—" : modelData.error ? browser.errorLabel(modelData.error) : (modelData.count === 0 && !modelData.loading && modelData.hidden > 0 ? modelData.hidden + " hidden" : "")

                        width: rail.width
                        height: Tokens.tileMedium + Tokens.space1
                        opacity: modelData.skipped ? 0.45 : 1
                        radius: Tokens.radiusTile
                        color: selected ? browser.settings.activeFillColor : railMouse.containsMouse ? browser.settings.mutedCardColor : "transparent"

                        SvgIcon {
                            id: railIcon

                            iconName: browser.iconFor(railRow.modelData.id)
                            iconSize: Tokens.iconMedium
                            iconColor: railRow.selected ? browser.settings.accentColor : browser.settings.mutedTextColor
                            anchors.left: parent.left
                            anchors.leftMargin: Tokens.space3
                        }

                        Text {
                            id: railLabel

                            text: railRow.modelData.label
                            color: railRow.selected ? browser.settings.textColor : browser.settings.mutedTextColor
                            font.family: browser.settings.textFamily
                            font.pixelSize: Tokens.textBody
                            font.weight: railRow.selected ? Tokens.weightTitle : Tokens.weightEmphasis
                            anchors.left: railIcon.right
                            anchors.leftMargin: Tokens.space2
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Row {
                            spacing: Tokens.space2
                            anchors.right: parent.right
                            anchors.rightMargin: Tokens.space2
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                id: loadingDot

                                width: Tokens.space2
                                height: Tokens.space2
                                radius: width / 2
                                visible: railRow.modelData.loading
                                color: browser.settings.accentColor
                                anchors.verticalCenter: parent.verticalCenter

                                SequentialAnimation on opacity {
                                    running: loadingDot.visible
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 1; to: 0.25; duration: Tokens.durSlow * 3 }
                                    NumberAnimation { from: 0.25; to: 1; duration: Tokens.durSlow * 3 }
                                }
                            }

                            Rectangle {
                                visible: railRow.badge.length > 0 || railRow.showCount
                                height: countText.implicitHeight + Tokens.space1
                                width: countText.implicitWidth + Tokens.space3
                                radius: height / 2
                                color: Qt.rgba(browser.settings.textColor.r, browser.settings.textColor.g, browser.settings.textColor.b, 0.1)
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    id: countText

                                    anchors.centerIn: parent
                                    text: railRow.badge.length > 0 ? railRow.badge : String(railRow.modelData.count)
                                    color: railRow.modelData.error ? browser.settings.warningColor : browser.settings.mutedTextColor
                                    font.family: browser.settings.textFamily
                                    font.pixelSize: Tokens.textCaption
                                }
                            }
                        }

                        MouseArea {
                            id: railMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                browser.selectSource(railRow.modelData.id);
                                browser.focusGrid();
                            }
                        }
                    }
                }
            }

            Item {
                id: recents

                clip: true
                anchors {
                    top: railList.bottom
                    topMargin: Tokens.space4
                    left: parent.left
                    right: parent.right
                    bottom: sourcesRow.top
                    bottomMargin: Tokens.space2
                }

                Text {
                    id: recentsTitle

                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.space3
                    text: "Recent searches"
                    color: browser.settings.mutedTextColor
                    opacity: 0.8
                    font.family: browser.settings.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightEmphasis
                }

                Text {
                    visible: browser.recentQueries.length === 0
                    anchors.top: recentsTitle.bottom
                    anchors.topMargin: Tokens.space2
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.space3
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.space3
                    text: "Searches you run show up here."
                    wrapMode: Text.Wrap
                    color: browser.settings.mutedTextColor
                    opacity: 0.6
                    font.family: browser.settings.textFamily
                    font.pixelSize: Tokens.textSmall
                }

                Column {
                    anchors.top: recentsTitle.bottom
                    anchors.topMargin: Tokens.space1
                    width: parent.width

                    Repeater {
                        model: browser.recentQueries

                        Rectangle {
                            id: recentRow

                            required property string modelData

                            width: recents.width
                            height: Tokens.tileSmall
                            radius: Tokens.radiusTile
                            color: recentMouse.containsMouse ? browser.settings.mutedCardColor : "transparent"

                            SvgIcon {
                                id: recentIcon

                                iconName: "search"
                                iconSize: Tokens.iconSmall
                                iconColor: browser.settings.mutedTextColor
                                anchors.left: parent.left
                                anchors.leftMargin: Tokens.space3
                            }

                            Text {
                                anchors.left: recentIcon.right
                                anchors.leftMargin: Tokens.space2
                                anchors.right: parent.right
                                anchors.rightMargin: Tokens.space2
                                anchors.verticalCenter: parent.verticalCenter
                                text: recentRow.modelData
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: browser.settings.textColor
                                font.family: browser.settings.textFamily
                                font.pixelSize: Tokens.textSmall
                            }

                            MouseArea {
                                id: recentMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    browser.searchFor(recentRow.modelData);
                                    browser.focusGrid();
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: sourcesRow

                height: Tokens.tileMedium
                radius: Tokens.radiusTile
                color: sourcesMouse.containsMouse ? browser.settings.mutedCardColor : "transparent"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom

                SvgIcon {
                    id: sourcesIcon

                    iconName: "settings"
                    iconSize: Tokens.iconMedium
                    iconColor: browser.settings.mutedTextColor
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.space3
                }

                Text {
                    anchors.left: sourcesIcon.right
                    anchors.leftMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Sources"
                    color: browser.settings.mutedTextColor
                    font.family: browser.settings.textFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightEmphasis
                }

                MouseArea {
                    id: sourcesMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: browser.settingsRequested()
                }
            }
        }

        Item {
            id: gridArea

            visible: !browser.previewing
            anchors {
                left: rail.right
                leftMargin: Tokens.space4
                right: parent.right
                top: parent.top
                bottom: parent.bottom
            }

            // ---- landing --------------------------------------------------
            Flickable {
                id: landingFlick

                visible: browser.landing && !browser.landingEmpty
                anchors.fill: parent
                clip: true
                contentWidth: width
                contentHeight: landingColumn.height + browser.ringOutset * 2 + browser.gap
                boundsBehavior: Flickable.StopAtBounds

                NumberAnimation {
                    id: scrollAnim

                    target: landingFlick
                    property: "contentY"
                    duration: Tokens.durMedium
                    easing.type: Tokens.easeStandard
                }

                Column {
                    id: landingColumn

                    x: browser.gap / 2
                    y: browser.ringOutset
                    width: landingFlick.width - browser.gap
                    spacing: Tokens.space5

                    // Hero: today's Bing image; left/right cycles Bing + Spotlight.
                    Item {
                        id: heroBox

                        readonly property string path: browser.heroPath
                        readonly property var entry: path.length > 0 ? OnlineWallpaperService.entryFor(path) : null
                        readonly property bool pending: path.length > 0 && OnlineWallpaperService.isPending(path)
                        readonly property bool saving: OnlineWallpaperService.downloadingPath === path || OnlineWallpaperService.downloadQueue.indexOf(path) >= 0
                        readonly property bool current: browser.landFocus === "hero" && keyCatcher.activeFocus && !browser.previewing
                        readonly property bool hovered: heroMouse.containsMouse || arrowHover
                        property bool arrowHover: false
                        property bool aFront: true
                        property string shownPath: ""

                        width: landingColumn.width
                        height: Tokens.wallpaperBrowserHeroHeight

                        // Loads into whichever image is behind; it fades in once decoded.
                        function showPath() {
                            if (!live || path.length === 0 || path === shownPath)
                                return;
                            const back = aFront ? heroB : heroA;
                            back.pendingPath = path;
                            back.source = browser.fullUrl(path);
                            commit(back);
                        }

                        function commit(image) {
                            if (image.pendingPath !== path || image.status !== Image.Ready)
                                return;
                            shownPath = image.pendingPath;
                            aFront = image === heroA;
                        }

                        // Hidden landing (grid or preview showing): release the decoded images.
                        readonly property bool live: landingFlick.visible

                        function releaseImages() {
                            heroA.source = "";
                            heroB.source = "";
                            heroA.pendingPath = "";
                            heroB.pendingPath = "";
                            shownPath = "";
                        }

                        onLiveChanged: {
                            if (live)
                                showPath();
                            else
                                releaseImages();
                        }
                        onPathChanged: showPath()
                        Component.onCompleted: showPath()

                        Item {
                            id: heroArt

                            anchors.fill: parent

                            Rectangle {
                                id: heroPlaceholder

                                anchors.fill: parent
                                radius: Tokens.radiusCard
                                color: browser.settings.cardColor

                                SequentialAnimation on opacity {
                                    running: heroBox.shownPath.length === 0 && browser.landing
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 1; to: 0.55; duration: Tokens.durSlow * 3 }
                                    NumberAnimation { from: 0.55; to: 1; duration: Tokens.durSlow * 3 }
                                }
                            }

                            Image {
                                id: heroA

                                property string pendingPath: ""

                                visible: false
                                asynchronous: true
                                cache: false
                                sourceSize.width: 1600
                                sourceSize.height: 1600
                                onStatusChanged: heroBox.commit(heroA)
                            }

                            Image {
                                id: heroB

                                property string pendingPath: ""

                                visible: false
                                asynchronous: true
                                cache: false
                                sourceSize.width: 1600
                                sourceSize.height: 1600
                                onStatusChanged: heroBox.commit(heroB)
                            }

                            ShaderEffect {
                                anchors.fill: parent
                                opacity: heroBox.aFront ? 1 : 0
                                visible: heroA.status === Image.Ready && opacity > 0
                                property var src: heroA
                                property size itemSize: Qt.size(width, height)
                                property real radius: Tokens.radiusCard
                                property real imageAspect: heroA.implicitHeight > 0 ? heroA.implicitWidth / heroA.implicitHeight : 0
                                fragmentShader: Qt.resolvedUrl("../shaders/rounded-image.frag.qsb")

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Tokens.durModalEnter
                                        easing.type: Tokens.easeStandard
                                    }
                                }
                            }

                            ShaderEffect {
                                anchors.fill: parent
                                opacity: heroBox.aFront ? 0 : 1
                                visible: heroB.status === Image.Ready && opacity > 0
                                property var src: heroB
                                property size itemSize: Qt.size(width, height)
                                property real radius: Tokens.radiusCard
                                property real imageAspect: heroB.implicitHeight > 0 ? heroB.implicitWidth / heroB.implicitHeight : 0
                                fragmentShader: Qt.resolvedUrl("../shaders/rounded-image.frag.qsb")

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Tokens.durModalEnter
                                        easing.type: Tokens.easeStandard
                                    }
                                }
                            }

                            Rectangle {
                                radius: Tokens.radiusCard
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: parent.height * 0.7
                                gradient: Gradient {
                                    GradientStop { position: 0; color: "transparent" }
                                    GradientStop { position: 1; color: browser.scrimColor }
                                }
                            }
                        }

                        MouseArea {
                            id: heroMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                browser.landFocus = "hero";
                                browser.openLandingPreview();
                                browser.focusGrid();
                            }
                        }

                        Column {
                            id: heroText

                            spacing: Tokens.space1
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            anchors.margins: Tokens.space5
                            width: parent.width * 0.6

                            Text {
                                width: parent.width
                                text: heroBox.entry ? OnlineWallpaperService.sourceLabel(heroBox.entry.source) + (browser.heroPaths.length > 1 ? " · " + (browser.heroIndex + 1) + " / " + browser.heroPaths.length : "") : ""
                                elide: Text.ElideRight
                                color: browser.photoText
                                opacity: 0.8
                                font.family: browser.settings.textFamily
                                font.pixelSize: Tokens.textSmall
                                font.weight: Tokens.weightEmphasis
                            }

                            Text {
                                width: parent.width
                                text: heroBox.entry ? (heroBox.entry.title ? heroBox.entry.title : heroBox.entry.name) : ""
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: browser.photoText
                                font.family: browser.settings.titleFamily
                                font.pixelSize: Tokens.textHeading
                                font.weight: Tokens.weightTitle
                            }

                            Text {
                                width: parent.width
                                visible: text.length > 0
                                text: heroBox.entry ? heroBox.entry.credit : ""
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: browser.photoText
                                opacity: 0.8
                                font.family: browser.settings.textFamily
                                font.pixelSize: Tokens.textBody
                            }

                            Item {
                                width: 1
                                height: Tokens.space2
                            }

                            Row {
                                visible: heroBox.path.length > 0
                                spacing: Tokens.space2

                                Rectangle {
                                    visible: heroBox.pending
                                    width: heroSaveRow.width + Tokens.space5
                                    height: Tokens.tileMedium
                                    radius: height / 2
                                    opacity: heroBox.saving ? 0.6 : 1
                                    color: heroSaveMouse.containsMouse ? browser.chipHoverColor : browser.chipColor

                                    Row {
                                        id: heroSaveRow

                                        spacing: Tokens.space2
                                        anchors.centerIn: parent

                                        SvgIcon {
                                            iconName: heroBox.saving ? "refresh-cw" : "download"
                                            iconSize: Tokens.iconSmall
                                            iconColor: browser.photoText
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: heroBox.saving ? "Saving…" : "Save"
                                            color: browser.photoText
                                            font.family: browser.settings.textFamily
                                            font.pixelSize: Tokens.textBody
                                        }
                                    }

                                    MouseArea {
                                        id: heroSaveMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            browser.landFocus = "hero";
                                            browser.savePath(heroBox.path);
                                        }
                                    }
                                }

                                Rectangle {
                                    width: heroApplyRow.width + Tokens.space5
                                    height: Tokens.tileMedium
                                    radius: height / 2
                                    color: heroApplyMouse.containsMouse ? Qt.lighter(browser.settings.accentColor, 1.15) : browser.settings.accentColor

                                    Row {
                                        id: heroApplyRow

                                        spacing: Tokens.space2
                                        anchors.centerIn: parent

                                        SvgIcon {
                                            iconName: "monitor"
                                            iconSize: Tokens.iconSmall
                                            iconColor: browser.settings.backgroundColor
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Apply"
                                            color: browser.settings.backgroundColor
                                            font.family: browser.settings.textFamily
                                            font.pixelSize: Tokens.textBody
                                            font.weight: Tokens.weightTitle
                                        }
                                    }

                                    MouseArea {
                                        id: heroApplyMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            browser.landFocus = "hero";
                                            browser.applyPath(heroBox.path);
                                        }
                                    }
                                }
                            }
                        }

                        Repeater {
                            model: [-1, 1]

                            Rectangle {
                                id: heroArrow

                                required property int modelData

                                width: Tokens.tileMedium
                                height: Tokens.tileMedium
                                radius: width / 2
                                opacity: browser.heroPaths.length > 1 && heroBox.hovered ? 1 : 0
                                visible: opacity > 0
                                anchors.verticalCenter: parent.verticalCenter
                                x: modelData < 0 ? Tokens.space3 : heroBox.width - width - Tokens.space3
                                color: heroArrowMouse.containsMouse ? browser.chipHoverColor : browser.chipColor

                                SvgIcon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    iconName: heroArrow.modelData < 0 ? "chevron-left" : "chevron-right"
                                    iconSize: Tokens.iconMedium
                                    iconColor: browser.photoText
                                }

                                MouseArea {
                                    id: heroArrowMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onContainsMouseChanged: heroBox.arrowHover = containsMouse
                                    onClicked: browser.cycleHero(heroArrow.modelData)
                                }
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -browser.ringOutset
                            radius: Tokens.radiusCard + browser.ringOutset
                            color: "transparent"
                            border.width: Tokens.borderThick
                            border.color: browser.settings.accentColor
                            opacity: heroBox.current ? 1 : 0
                            visible: opacity > 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Tokens.durFast
                                }
                            }
                        }
                    }

                    Repeater {
                        id: shelfRepeater

                        model: browser.shelfDefs

                        Item {
                            id: shelf

                            required property var modelData
                            readonly property var info: browser.shelfInfo[modelData.id] || null
                            readonly property bool shown: info !== null && info.visible
                            readonly property var paths: info ? info.paths : []
                            property alias view: shelfList

                            visible: shown
                            width: landingColumn.width
                            height: shown ? shelfHeader.height + shelfList.height : 0

                            function sync() {
                                const list = paths;
                                let have = shelfModel.count;
                                if (have > list.length || (have > 0 && (shelfModel.get(0).path !== list[0] || shelfModel.get(have - 1).path !== list[have - 1]))) {
                                    shelfModel.clear();
                                    have = 0;
                                }
                                for (let i = have; i < list.length; i++)
                                    shelfModel.append({ path: list[i] });
                            }

                            onPathsChanged: sync()
                            Component.onCompleted: sync()

                            ListModel {
                                id: shelfModel
                            }

                            Item {
                                id: shelfHeader

                                width: parent.width
                                height: shelfTitle.implicitHeight + Tokens.space3

                                Row {
                                    id: shelfTitle

                                    spacing: Tokens.space2
                                    anchors.left: parent.left
                                    anchors.top: parent.top

                                    Text {
                                        text: OnlineWallpaperService.sourceLabel(shelf.modelData.id)
                                        color: browser.settings.textColor
                                        font.family: browser.settings.titleFamily
                                        font.pixelSize: Tokens.textBodyLarge
                                        font.weight: Tokens.weightTitle
                                    }

                                    Text {
                                        text: "·  " + (shelf.info ? shelf.info.subtitle : "")
                                        color: browser.settings.mutedTextColor
                                        font.family: browser.settings.textFamily
                                        font.pixelSize: Tokens.textBodyLarge
                                    }
                                }

                                Text {
                                    id: seeAll

                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    text: "See all →"
                                    color: seeAllMouse.containsMouse ? browser.settings.textColor : browser.settings.accentColor
                                    font.family: browser.settings.textFamily
                                    font.pixelSize: Tokens.textBody
                                    font.weight: Tokens.weightEmphasis

                                    MouseArea {
                                        id: seeAllMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            browser.selectSource(shelf.modelData.id);
                                            browser.focusGrid();
                                        }
                                    }
                                }
                            }

                            // Placeholder tiles while the source is still answering.
                            Row {
                                visible: shelf.info !== null && shelf.info.loading
                                x: 0
                                y: shelfHeader.height + browser.gap / 2
                                spacing: browser.gap

                                Repeater {
                                    model: browser.columns

                                    Rectangle {
                                        width: (shelf.width - browser.gap * (browser.columns - 1)) / browser.columns
                                        height: shelfList.cellHeight - browser.gap
                                        radius: Tokens.radiusTile
                                        color: browser.settings.cardColor

                                        SequentialAnimation on opacity {
                                            running: parent.visible
                                            loops: Animation.Infinite
                                            NumberAnimation { from: 1; to: 0.45; duration: Tokens.durSlow * 3 }
                                            NumberAnimation { from: 0.45; to: 1; duration: Tokens.durSlow * 3 }
                                        }
                                    }
                                }
                            }

                            ListView {
                                id: shelfList

                                readonly property real cellWidth: (shelf.width + browser.gap) / browser.columns
                                readonly property real cellHeight: Math.round((cellWidth - browser.gap) * 9 / 16) + browser.gap
                                readonly property int focusIndex: browser.landFocus === shelf.modelData.id && keyCatcher.activeFocus && !browser.previewing ? browser.cursorOf(shelf.modelData.id) : -1

                                signal activated(int index)
                                signal focusRequested(int index)

                                x: -browser.gap / 2
                                y: shelfHeader.height
                                width: shelf.width + browser.gap
                                height: cellHeight
                                orientation: ListView.Horizontal
                                clip: true
                                model: shelfModel
                                delegate: cardDelegate
                                boundsBehavior: Flickable.StopAtBounds
                                keyNavigationEnabled: false

                                onActivated: function(index) {
                                    browser.landFocus = shelf.modelData.id;
                                    browser.setCursor(shelf.modelData.id, index);
                                    browser.openLandingPreview();
                                }
                                onFocusRequested: function(index) {
                                    browser.landFocus = shelf.modelData.id;
                                    browser.setCursor(shelf.modelData.id, index);
                                }
                            }
                        }
                    }
                }
            }

            // ---- grid -----------------------------------------------------
            GridView {
                id: gridView

                readonly property int focusIndex: keyCatcher.activeFocus && !browser.previewing ? currentIndex : -1

                signal activated(int index)
                signal focusRequested(int index)

                visible: !browser.landing
                anchors.fill: parent
                clip: true
                model: gridModel
                cellWidth: Math.floor(width / browser.columns)
                cellHeight: Math.round((cellWidth - browser.gap) * 9 / 16) + browser.gap
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                currentIndex: 0
                delegate: cardDelegate
                onContentYChanged: browser.scheduleMore()
                onHeightChanged: browser.scheduleMore()
                onActivated: function(index) { browser.openPreviewAt(index); }
                onFocusRequested: function(index) { gridView.currentIndex = index; }
            }

            // Why nothing is shown (contract 7): loading, a source problem, Fit hiding results,
            // or a spelling suggestion.
            Column {
                id: emptyBlock

                visible: browser.landing ? browser.landingEmpty : gridModel.count === 0
                spacing: Tokens.space3
                anchors.centerIn: parent

                Item {
                    width: Tokens.iconLarge * 2
                    height: Tokens.iconLarge * 2
                    anchors.horizontalCenter: parent.horizontalCenter

                    SvgIcon {
                        iconName: browser.emptyError === "offline" ? "wifi-off" : browser.emptyError.length > 0 ? "circle-alert" : browser.emptyLoading ? "search" : "search-x"
                        iconSize: Tokens.iconLarge * 2
                        iconColor: browser.emptyError.length > 0 ? browser.settings.warningColor : browser.settings.mutedTextColor
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: browser.emptyError.length > 0 ? browser.errorLabel(browser.emptyError) : browser.emptyLoading ? "Searching…" : "No results"
                    color: browser.emptyError.length > 0 ? browser.settings.warningColor : browser.settings.textColor
                    font.family: browser.settings.titleFamily
                    font.pixelSize: Tokens.textTitle
                    font.weight: Tokens.weightTitle
                }

                Text {
                    visible: text.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: {
                        if (browser.emptyError.length > 0)
                            return browser.errorDetail(browser.emptyError);
                        if (browser.emptyLoading)
                            return "";
                        if (browser.skippedSelected)
                            return OnlineWallpaperService.sourceLabel(browser.selectedSource) + " has nothing for " + browser.topicNames + ".";
                        if (browser.topicCount > 0) {
                            const hide = browser.hiddenCount > 0 && OnlineWallpaperService.fit !== "any" ? " Fit: " + browser.fitLabel() + " hides " + browser.hiddenCount + "." : "";
                            return "No results for " + browser.topicNames + (OnlineWallpaperService.query.length > 0 ? " with “" + OnlineWallpaperService.query + "”" : "") + "." + hide;
                        }
                        if (browser.hiddenCount > 0 && OnlineWallpaperService.fit !== "any")
                            return "Fit: " + browser.fitLabel() + " hides " + browser.hiddenCount + " results.";
                        return OnlineWallpaperService.query.length > 0 ? "Nothing found for “" + OnlineWallpaperService.query + "”." : "Nothing to show here yet.";
                    }
                    textFormat: Text.PlainText
                    color: browser.settings.mutedTextColor
                    font.family: browser.settings.textFamily
                    font.pixelSize: Tokens.textBodyLarge
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Tokens.space2

                    Repeater {
                        model: browser.emptyActions

                        Rectangle {
                            id: actionButton

                            required property var modelData

                            width: actionText.implicitWidth + Tokens.space5
                            height: Tokens.tileMedium
                            radius: Tokens.radiusTile
                            color: actionMouse.containsMouse ? browser.settings.accentColor : browser.settings.activeFillColor

                            Text {
                                id: actionText

                                anchors.centerIn: parent
                                text: actionButton.modelData.label
                                textFormat: Text.PlainText
                                color: actionMouse.containsMouse ? browser.settings.backgroundColor : browser.settings.textColor
                                font.family: browser.settings.textFamily
                                font.pixelSize: Tokens.textBody
                                font.weight: Tokens.weightTitle
                            }

                            MouseArea {
                                id: actionMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: browser.runEmptyAction(actionButton.modelData.kind)
                            }
                        }
                    }
                }
            }
        }

        // ---- preview ----------------------------------------------------
        Item {
            id: previewLayer

            anchors.fill: parent
            opacity: browser.previewing ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Tokens.durFade
                    easing.type: Tokens.easeStandard
                }
            }

            Item {
                id: stage

                anchors {
                    left: parent.left
                    top: parent.top
                    bottom: parent.bottom
                    right: previewInfo.left
                    rightMargin: Tokens.space4
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusCard
                    color: browser.settings.cardColor
                }

                // Both images live in one rect with the photo's real aspect (the entry's size, else
                // what has decoded), so a thumb cropped differently from the original (Wallhaven
                // 3:2, Bing 5:3) can never show a band around the full image.
                Item {
                    id: photoRect

                    readonly property real boxWidth: Math.max(1, stage.width - Tokens.space2 * 2)
                    readonly property real boxHeight: Math.max(1, stage.height - Tokens.space2 * 2)
                    readonly property var entry: browser.previewEntry
                    readonly property var storedCrop: browser.previewing && !OnlineWallpaperService.isPending(browser.lastPreview)
                        ? (WallpaperService.cropRevision >= 0 ? WallpaperService.cropFor(browser.lastPreview) : null) : null
                    readonly property real aspect: {
                        if (storedCrop && storedCrop.w > 0 && storedCrop.h > 0)
                            return storedCrop.w / storedCrop.h;
                        if (entry && entry.width > 0 && entry.height > 0)
                            return entry.width / entry.height;
                        if (fullImage.implicitWidth > 0 && fullImage.implicitHeight > 0)
                            return fullImage.implicitWidth / fullImage.implicitHeight;
                        if (thumbPreview.implicitWidth > 0 && thumbPreview.implicitHeight > 0)
                            return thumbPreview.implicitWidth / thumbPreview.implicitHeight;
                        return 16 / 9;
                    }

                    anchors.centerIn: parent
                    width: aspect > boxWidth / boxHeight ? boxWidth : boxHeight * aspect
                    height: aspect > boxWidth / boxHeight ? boxWidth / aspect : boxHeight

                    Image {
                        id: thumbPreview

                        anchors.fill: parent
                        source: browser.previewing ? browser.thumbOf(browser.lastPreview) : ""
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 480
                        sourceSize.height: 270
                        opacity: fullImage.status === Image.Ready ? 0 : 1

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Tokens.durFade
                            }
                        }
                    }

                    Image {
                        id: fullImage

                        anchors.fill: parent
                        source: browser.previewing ? browser.fullUrl(browser.lastPreview) : ""
                        asynchronous: true
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: 1600
                        sourceSize.height: 1600
                        opacity: status === Image.Ready ? 1 : 0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Tokens.durFade
                            }
                        }
                    }
                }

                Text {
                    visible: fullImage.status === Image.Loading
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Tokens.space3
                    text: "Loading full image…"
                    color: browser.photoText
                    font.family: browser.settings.textFamily
                    font.pixelSize: Tokens.textSmall
                }
            }

            Column {
                id: previewInfo

                width: Tokens.wallpaperBrowserRailWidth + Tokens.space6 * 4
                spacing: Tokens.space3
                anchors.right: parent.right
                anchors.top: parent.top

                Text {
                    width: parent.width
                    text: browser.previewEntry && browser.previewEntry.title ? browser.previewEntry.title : (browser.previewEntry ? browser.previewEntry.name : "")
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    color: browser.settings.textColor
                    font.family: browser.settings.titleFamily
                    font.pixelSize: Tokens.textHeading
                    font.weight: Tokens.weightTitle
                }

                Text {
                    width: parent.width
                    visible: text.length > 0
                    text: browser.previewEntry ? browser.previewEntry.credit : ""
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    color: browser.settings.mutedTextColor
                    font.family: browser.settings.textFamily
                    font.pixelSize: Tokens.textBody
                }

                Text {
                    width: parent.width
                    text: {
                        const entry = browser.previewEntry;
                        if (!entry)
                            return "";
                        const parts = [];
                        if (entry.width > 0 && entry.height > 0)
                            parts.push(entry.width + " × " + entry.height);
                        parts.push(OnlineWallpaperService.sourceLabel(entry.source));
                        if (!OnlineWallpaperService.isPending(browser.lastPreview))
                            parts.push("Saved");
                        return parts.join(" · ");
                    }
                    color: browser.settings.mutedTextColor
                    font.family: browser.settings.textFamily
                    font.pixelSize: Tokens.textSmall
                }

                Text {
                    visible: browser.previewEntry !== null && /^https?:\/\//.test(browser.previewEntry.page || "")
                    text: "Open source page ↗"
                    color: browser.settings.accentColor
                    font.family: browser.settings.textFamily
                    font.pixelSize: Tokens.textBody

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally(browser.previewEntry.page)
                    }
                }

                Row {
                    spacing: Tokens.space2

                    Rectangle {
                        width: Tokens.tileMedium
                        height: Tokens.tileMedium
                        radius: Tokens.radiusTile
                        color: prevMouse.containsMouse ? browser.settings.activeFillColor : browser.settings.mutedCardColor

                        SvgIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            iconName: "chevron-left"
                            iconSize: Tokens.iconMedium
                            iconColor: browser.settings.textColor
                        }

                        MouseArea {
                            id: prevMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: browser.moveCurrent(-1)
                        }
                    }

                    Rectangle {
                        width: Tokens.tileMedium
                        height: Tokens.tileMedium
                        radius: Tokens.radiusTile
                        color: nextMouse.containsMouse ? browser.settings.activeFillColor : browser.settings.mutedCardColor

                        SvgIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            iconName: "chevron-right"
                            iconSize: Tokens.iconMedium
                            iconColor: browser.settings.textColor
                        }

                        MouseArea {
                            id: nextMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: browser.moveCurrent(1)
                        }
                    }

                    Rectangle {
                        visible: browser.focusSavable
                        width: previewSaveText.implicitWidth + Tokens.space5
                        height: Tokens.tileMedium
                        radius: Tokens.radiusTile
                        color: previewSaveMouse.containsMouse ? browser.settings.activeFillColor : browser.settings.mutedCardColor

                        Text {
                            id: previewSaveText

                            anchors.centerIn: parent
                            text: OnlineWallpaperService.downloadingPath === browser.previewPath ? "Saving…" : "Save"
                            color: browser.settings.textColor
                            font.family: browser.settings.textFamily
                            font.pixelSize: Tokens.textBody
                        }

                        MouseArea {
                            id: previewSaveMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: browser.savePath(browser.previewPath)
                        }
                    }

                    Rectangle {
                        width: previewApplyText.implicitWidth + Tokens.space5
                        height: Tokens.tileMedium
                        radius: Tokens.radiusTile
                        color: previewApplyMouse.containsMouse ? browser.settings.accentColor : browser.settings.activeFillColor

                        Text {
                            id: previewApplyText

                            anchors.centerIn: parent
                            text: "Apply"
                            color: previewApplyMouse.containsMouse ? browser.settings.backgroundColor : browser.settings.textColor
                            font.family: browser.settings.textFamily
                            font.pixelSize: Tokens.textBody
                            font.weight: Tokens.weightTitle
                        }

                        MouseArea {
                            id: previewApplyMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: browser.applyPath(browser.previewPath)
                        }
                    }
                }

                Item {
                    id: tagArea

                    width: parent.width
                    height: Math.max(tagFlow.height, tagLoading.height)
                    visible: browser.tagsLoading || browser.previewTags.length > 0

                    Row {
                        id: tagLoading

                        visible: browser.tagsLoading
                        spacing: Tokens.space2

                        Rectangle {
                            id: tagDot

                            width: Tokens.space2
                            height: Tokens.space2
                            radius: width / 2
                            color: browser.settings.accentColor
                            anchors.verticalCenter: parent.verticalCenter

                            SequentialAnimation on opacity {
                                running: tagDot.visible && tagLoading.visible
                                loops: Animation.Infinite
                                NumberAnimation { from: 1; to: 0.25; duration: Tokens.durSlow * 3 }
                                NumberAnimation { from: 0.25; to: 1; duration: Tokens.durSlow * 3 }
                            }
                        }

                        Text {
                            text: "Loading tags"
                            color: browser.settings.mutedTextColor
                            font.family: browser.settings.textFamily
                            font.pixelSize: Tokens.textSmall
                        }
                    }

                    Flow {
                        id: tagFlow

                        width: parent.width
                        spacing: Tokens.space2

                        Repeater {
                            model: browser.previewTags

                            Rectangle {
                                id: tagChip

                                required property var modelData
                                required property int index
                                readonly property bool ringed: browser.tagNav && browser.tagIndex === index

                                height: Tokens.tileSmall - Tokens.space1
                                width: Math.min(tagText.implicitWidth + Tokens.space4, tagFlow.width)
                                radius: height / 2
                                color: tagMouse.containsMouse || ringed ? browser.settings.activeFillColor : browser.settings.mutedCardColor
                                border.width: ringed ? Tokens.borderThick : 0
                                border.color: browser.settings.accentColor

                                Text {
                                    id: tagText

                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, parent.width - Tokens.space4)
                                    text: "#" + tagChip.modelData.name
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: browser.settings.textColor
                                    font.family: browser.settings.textFamily
                                    font.pixelSize: Tokens.textSmall
                                }

                                MouseArea {
                                    id: tagMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: browser.pickTag(tagChip.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- key hints ------------------------------------------------------
    Item {
        id: hintBar

        height: Tokens.wallpaperBrowserHintHeight
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }

        KeycapHintRow {
            id: hints

            groups: browser.hintGroups
            textColor: browser.settings.textColor
            accentColor: browser.settings.accentColor
            fontFamily: browser.settings.textFamily
            anchors.centerIn: parent
        }
    }

    // Sits over the whole panel (hints included); its own keys replace the panel's while it is up.
    WallpaperCropper {
        id: cropper

        anchors.fill: parent
        z: 100
        visible: browser.cropSource.length > 0
        source: visible ? WallpaperService.fileUrl(browser.cropSource) : ""
        imageWidth: browser.cropWidth
        imageHeight: browser.cropHeight
        initialRect: browser.cropInitial
        targetAspect: WallpaperService.screenPixels().width / WallpaperService.screenPixels().height
        textColor: browser.settings.textColor
        mutedTextColor: browser.settings.mutedTextColor
        accentColor: browser.settings.accentColor
        backgroundColor: browser.settings.backgroundColor
        textFamily: browser.settings.textFamily
        onCancelled: browser.endCrop()
        onAccepted: function(rect) { browser.cropAccepted(rect); }
    }
}

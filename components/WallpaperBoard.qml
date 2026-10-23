import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// Wallpaper Board: the curtain-open picker (see plans/wallpaper-board-implementation.md).
// Everything here is laid out in window pixels; the stored board positions use the same space.
PanelWindow {
    id: board

    // ---- public API ------------------------------------------------------
    // `open` is true from show() until the closing animation has finished.
    property bool open: false
    property string boardState: "closed"
    property string currentPath: ""
    property string colorScheme: "dark"
    property rect barRect: Qt.rect(0, 0, 0, 0)
    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color faintTextColor: "#8FA886"
    property color accentColor: "#8FEA63"
    property color borderColor: "#33FFFFFF"
    property color backgroundColor: "#101713"
    property color warningColor: "#F26D6D"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property string monoFamily: "SF Mono"

    signal englishInputRequested()
    // The Online folder opens the large online panel instead of a fan; the shell closes the board.
    signal onlineBrowserRequested()

    function toggle() {
        if (open)
            close();
        else
            show();
    }

    // ---- window ----------------------------------------------------------
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: open
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-wallpaper-board"
    // A closing board lets go of the keyboard at once, so the overlay that replaced it gets the keys.
    WlrLayershell.keyboardFocus: open && boardState !== "closing" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // ---- geometry --------------------------------------------------------
    readonly property real edgeMargin: Tokens.wallpaperBoardEdgeMargin
    readonly property real topMargin: Tokens.wallpaperBoardTopMargin
    readonly property real boardLeft: edgeMargin
    readonly property real boardRight: width - edgeMargin
    readonly property real boardTop: topMargin
    readonly property real boardBottom: height - Tokens.wallpaperBoardTrayHeight
    readonly property real trayTop: boardBottom
    readonly property real photoW: Tokens.wallpaperBoardPhotoWidth + Tokens.wallpaperBoardPrintBorder * 2
    readonly property real photoH: Tokens.wallpaperBoardPhotoHeight + Tokens.wallpaperBoardPrintBorder * 2
    // The drawer: every folder in one row of WallpaperBoardFolder, ending space3 above the hint row
    // and scrolling sideways (drawerScroll) when the row is wider than the board.
    readonly property real stackBottom: hints.y - Tokens.space3
    readonly property real stackTop: stackBottom - Tokens.wallpaperBoardFolderHeight
    // Where a folder's front print sits, and its size relative to a board print: cards are dealt
    // from there and gathered back into it.
    readonly property real stackScale: Tokens.wallpaperBoardFolderPhotoWidth / Tokens.wallpaperBoardPhotoWidth
    readonly property real stackPhotoCentreY: stackTop + Tokens.wallpaperBoardFolderTabHeight + 6 + Tokens.wallpaperBoardFolderPhotoWidth * 9 / 32
    readonly property int maxStacks: 64
    readonly property real folderPitch: Tokens.wallpaperBoardFolderWidth + Tokens.wallpaperBoardFolderGap
    readonly property real drawerWidth: stackList.length * folderPitch - Tokens.wallpaperBoardFolderGap
    readonly property real drawerOffset: Math.max(0, (boardRight - boardLeft - drawerWidth) / 2)
    readonly property real drawerMaxScroll: Math.max(0, drawerWidth - (boardRight - boardLeft))
    property real drawerScrollTarget: 0
    // Focus as it was when the current folder opened; clearFan() returns to it.
    property var focusBeforeFan: ({ kind: "", path: "" })
    property real drawerScroll: drawerScrollTarget
    Behavior on drawerScroll { NumberAnimation { duration: Tokens.durModalEnter; easing.type: Easing.OutCubic } }

    // The contact sheet an open folder is laid out on: a grid of full-size prints that fills the
    // board below the search chip, so a page is as many prints as fit (6 x 4 at 1080p).
    readonly property real sheetPad: Tokens.space5
    readonly property real sheetHeader: 30
    readonly property real sheetGap: 22
    readonly property real sheetGapY: 26                    // room for the frame numbers
    readonly property real sheetTopGap: 40                  // keeps the search chip clear
    readonly property real sheetTilt: 0.8
    readonly property int sheetColumns: Math.max(3, Math.min(6, Math.floor((boardRight - boardLeft - sheetPad * 2 + sheetGap) / (photoW + sheetGap))))
    readonly property int sheetRows: Math.max(2, Math.min(4, Math.floor((boardBottom - boardTop - sheetTopGap - sheetPad * 2 - sheetHeader + sheetGapY) / (photoH + sheetGapY))))
    readonly property int pageSize: sheetColumns * sheetRows
    readonly property real sheetW: sheetColumns * photoW + (sheetColumns - 1) * sheetGap + sheetPad * 2
    readonly property real sheetH: sheetRows * photoH + (sheetRows - 1) * sheetGapY + sheetPad * 2 + sheetHeader
    readonly property real sheetX: (boardLeft + boardRight - sheetW) / 2
    readonly property real sheetY: boardTop + sheetTopGap + Math.max(0, (boardBottom - boardTop - sheetTopGap - sheetH) / 2)
    // A full sheet would take a second to deal at the fan's stagger; the whole page deals in ~320 ms.
    readonly property real dealStagger: Math.min(Tokens.wallpaperBoardFanStagger, 320 / Math.max(1, pageEntries.length))
    readonly property real fanTotal: Tokens.wallpaperBoardFanDuration + Math.max(0, pageEntries.length - 1) * dealStagger
    readonly property var curve: [0.2, 0.8, 0.2, 1, 1, 1]
    readonly property color paperColor: "#F4F1EA"
    // Text drawn straight on the backdrop (blurred wallpaper under a black dim) stays light in every
    // theme: the backdrop is dark whatever the mode, so the theme's dark light-mode text vanishes on it.
    readonly property color backdropTextColor: "#F4FAEE"

    // ---- state -----------------------------------------------------------
    property var windows: []
    property real curtainProgress: 0
    property real boardFade: 0
    property real backdropFade: 0
    property real viewfinderReveal: 0
    property real liftT: 0
    property real liftOpacity: 1
    property bool liftActive: false
    // True from the moment the shutter is fully closed over an apply until the board resets.
    property bool shutterCovered: false
    // Any part of the shutter on screen; popups (notifications) step aside meanwhile.
    readonly property bool shutterActive: viewfinder.irisOpenness < 1
    // The top bar stays out of the way during a preview, and is back home behind the closed shutter.
    readonly property bool barTucked: liftActive && !shutterCovered && boardState !== "closing"
    // While the board is up the bar's layer sits above it (shell.qml), so the compositor blurs the
    // board itself under the bar, in the same frame as the bar moves. Only behind the closed shutter
    // does the bar drop back under the board and show through the bar hole, so the opening iris
    // reveals it in place.
    readonly property bool barRaised: open && !shutterCovered
    property var liftSrc: ({ x: 0, y: 0, w: Tokens.wallpaperBoardPhotoWidth + Tokens.wallpaperBoardPrintBorder * 2, h: Tokens.wallpaperBoardPhotoHeight + Tokens.wallpaperBoardPrintBorder * 2, angle: 0 })
    property bool gridOn: false
    property string inspectPath: ""
    property var inspectEntry: ({})
    property var contextPaths: []

    property var pinned: []
    property var stackList: []
    // The drawer's Repeater model. It changes only when the set of folders does: the list itself
    // is rebuilt whenever an async source lands (the index, online results), and a Repeater
    // over it recreated every folder at its resting spot with no entrance.
    property var stackIds: []
    property var indexMap: ({})
    property string query: ""
    // `/` toggles it: only while it is on do typed characters go into the query.
    property bool searchMode: false
    property string openStack: ""
    property var fanItems: []
    // The search fan's matches: the local library only.
    property var localMatches: []
    property var pageEntries: []
    property var fanCards: []
    property real fanAnchorX: 0
    property real fanAnchorY: 0
    property int fanPage: 0
    property real fanTime: 0
    property string focusPath: ""
    property string focusKind: "pin"
    // Photos in the order they were last focused or carried, most recent last. A touched photo stays
    // on top of the ones it overlaps, as on a real board, instead of sinking back when focus moves on.
    property var raisedPaths: []
    onFocusPathChanged: raisePhoto(focusPath)

    function raisePhoto(path) {
        if (path.length === 0 || raisedPaths[raisedPaths.length - 1] === path)
            return;
        raisedPaths = raisedPaths.filter(p => p !== path).concat([path]);
    }

    // Stacking within one band [base, base + 0.9): untouched photos keep creation order at base.
    function raisedZ(base, path) {
        const rank = raisedPaths.indexOf(path);
        return rank < 0 ? base : base + 0.9 * (rank + 1) / (raisedPaths.length + 1);
    }

    property bool dragging: false
    property string dragKind: ""
    property string dragKey: ""
    property real dragGrabX: 0
    property real dragGrabY: 0
    property real dragX: 0
    property real dragY: 0
    property real carryLastX: 0
    property real carryTilt: 0

    property bool snapshotDone: false
    property bool fallbackElapsed: false
    property real topReserved: 0
    property real windowRounding: 0
    property int borderSize: 0

    Behavior on carryTilt { NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }

    // ---- motion pass state (M1-M27) --------------------------------------
    readonly property real stackTilt: -1                                         // matches the front print of WallpaperBoardFolder
    readonly property real stackEnterLag: Tokens.wallpaperBoardDropStagger * 4.8 // stacks trail the first pinned drop by ~120 ms
    readonly property int fanLandingOvershoot: 4                                 // px a fan card runs past its slot on landing
    readonly property real vanishScale: 0.4                                      // scale a photo shrinks to while it leaves for the tray
    readonly property int inspectSlideDistance: 120                              // px the inspected photo travels on browse
    readonly property int focusRingOutset: 5                                     // 3 px gap + 2 px border, as WallpaperBoardPhoto draws its own ring
    readonly property real trayCentreY: trayTop + Tokens.wallpaperBoardTrayHeight / 2
    readonly property real backdropScale: Tokens.wallpaperBoardAmbientMotion ? 1.02 : 1
    readonly property real parallaxX: -(pointerX - width / 2) / Math.max(1, width / 2) * Tokens.wallpaperBoardParallax * pointerPresence
    readonly property real parallaxY: -(pointerY - height / 2) / Math.max(1, height / 2) * Tokens.wallpaperBoardParallax * pointerPresence
    readonly property bool trayGlowOn: dragging && dragKind === "pin" && dragY >= boardBottom
    readonly property bool pinGhostOn: dragging && dragKind === "fan" && dragY >= boardTop && dragY < boardBottom && !WallpaperService.isFavorite(dragKey)
    readonly property var focusGeom: focusGeometry()
    readonly property var pinnedOrder: pinnedBoardOrder()
    property real pointerX: width / 2
    property real pointerY: height / 2
    property real pointerPresence: Tokens.wallpaperBoardAmbientMotion && boardPointer.hovered && boardState === "board" ? 1 : 0
    property bool dropsStarted: false
    property bool sweeping: false
    property real sweepTime: 0
    readonly property real sweepTotal: Tokens.durFast + Math.max(0, pageEntries.length - 1) * dealStagger / 2
    property int pendingPage: 0
    property int pendingDelta: 0
    property real vanishTime: 0
    property real focusBlur: 0
    readonly property real focusBlurPeak: 0.4
    // Browsing in inspect: the outgoing photo stays on top, covering the screen, until the next one
    // has loaded, then slides away over it; the next one settles from a slight zoom. Nothing behind
    // the photos (the print paper, the board) is ever exposed.
    property real inspectEnterScale: 1
    property bool slidePending: false
    property real slideOutX: 0
    property real slideOutOpacity: 0
    property int slideStep: 1
    // The outgoing image is the thumb when the full image never decoded; its sourceSize must match
    // the one it was loaded with, so it comes straight from the pixmap cache instead of reloading.
    property bool slideOutIsThumb: false
    // Online results (OnlineWallpaperService) that must be saved before the action can run.
    property var pinAfterDownload: ({})
    property string applyAfterDownload: ""
    property string onlineNotice: ""
    // Delete confirm: the photo asked about and where it was focused (pin | fan | inspect).
    property string confirmPath: ""
    property string confirmKind: ""
    // The delete in flight, kept until the service answers.
    property var trashCtx: null
    // Set while a trashed last inspect photo returns to the board, so focus lands on a real photo.
    property bool returnRefocus: false
    // Crop before apply: the portrait photo being cropped, and whether magick is running.
    property bool cropping: false
    property string cropSource: ""
    // Stored crop shown when re-positioning (null = start from the default frame), and whether
    // the shutter fires once the range is set (C in inspect only re-positions).
    property var cropInitial: null
    property bool cropThenApply: false
    // Inspect's save button for an online photo; see WallpaperViewfinder.saveState.
    readonly property string inspectSaveState: !OnlineWallpaperService.isRemote(inspectPath) ? ""
        : OnlineWallpaperService.isPending(inspectPath)
            ? (OnlineWallpaperService.downloadingPath === inspectPath || OnlineWallpaperService.downloadQueue.indexOf(inspectPath) >= 0 ? "saving" : "save")
            : "saved"

    function showNotice(text) {
        onlineNotice = text;
        onlineNoticeTimer.restart();
    }

    // Saves an online photo into the library without applying or pinning it.
    function saveToLibrary(path) {
        if (OnlineWallpaperService.isPending(path))
            OnlineWallpaperService.download(path);
    }
    // Inspect browsing pre-decodes the photos around the current one (full image and thumb, with
    // the exact url/sourceSize/fillMode of liftFull/liftThumb), so a browse finds them Ready in the
    // pixmap cache. A slot keeps its path while that path stays in the window: re-pointing a slot
    // would drop the only reference, and full-size pixmaps are evicted from the cache at once.
    readonly property int prefetchReach: 3
    property var prefetchSlots: []
    onInspectPathChanged: Qt.callLater(updatePrefetch)
    onLiftActiveChanged: Qt.callLater(updatePrefetch)
    onContextPathsChanged: Qt.callLater(updatePrefetch)

    function updatePrefetch() {
        const want = [];
        const n = contextPaths.length;
        const at = contextPaths.indexOf(inspectPath);
        if (liftActive && at >= 0) {
            for (let d = 0; d <= prefetchReach; ++d) {
                [at + d, at - d].forEach(i => {
                    const path = contextPaths[((i % n) + n) % n];
                    if (want.indexOf(path) < 0)
                        want.push(path);
                });
            }
            WallpaperService.requestThumbs(want);
            // Accent samples and image info too, nearest first: queued from the far end to the
            // front, the current photo ends up first in line.
            want.slice().reverse().forEach(path => WallpaperService.queuePalette(path, true));
            want.forEach(path => WallpaperService.requestImageInfo(path));
        }
        const slots = [];
        for (let i = 0; i < prefetchReach * 2 + 1; ++i) {
            const held = prefetchSlots[i] || "";
            slots.push(want.indexOf(held) >= 0 ? held : "");
        }
        want.forEach(path => {
            if (slots.indexOf(path) < 0 && slots.indexOf("") >= 0)
                slots[slots.indexOf("")] = path;
        });
        prefetchSlots = slots;
    }
    property int flyIndex: -1
    property real flyToX: 0
    property real flyToY: 0

    Behavior on pointerX { NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }
    Behavior on pointerY { NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }
    Behavior on pointerPresence { NumberAnimation { duration: Tokens.durFast } }

    // One entry per typed character of the search chip (M19).
    ListModel { id: charModel }

    // ---- helpers: data ---------------------------------------------------
    function normalizeAddress(value) {
        const text = String(value || "");
        if (text.length === 0)
            return "";
        return text.indexOf("0x") === 0 ? text : "0x" + text;
    }

    function normalizedAppKey(value) {
        return String(value || "").toLowerCase().replace(/\.desktop$/, "").replace(/[^a-z0-9]/g, "");
    }

    function appIconSource(iconName) {
        if (!iconName)
            return "";
        const resolved = Quickshell.iconPath(iconName, true);
        return resolved.length > 0 ? resolved : Qt.resolvedUrl("../assets/icons/app-window.svg");
    }

    function iconFor(client) {
        const candidates = [client.initialClass, client.class, client.initialTitle, client.title].filter(value => value && String(value).length > 0);
        const apps = DesktopEntries.applications.values || [];
        for (let i = 0; i < apps.length; i++) {
            const app = apps[i];
            if (!app || !app.icon)
                continue;
            const keys = [app.id, app.name, app.genericName, app.icon].map(value => normalizedAppKey(value));
            for (let c = 0; c < candidates.length; c++) {
                const candidate = normalizedAppKey(candidates[c]);
                if (candidate.length === 0)
                    continue;
                for (let k = 0; k < keys.length; k++) {
                    if (keys[k].length > 0 && (keys[k] === candidate || keys[k].indexOf(candidate) !== -1 || candidate.indexOf(keys[k]) !== -1))
                        return appIconSource(app.icon);
                }
            }
        }
        for (let c = 0; c < candidates.length; c++) {
            const direct = appIconSource(candidates[c]);
            if (direct.length > 0)
                return direct;
        }
        return "";
    }

    function toplevelFor(address, toplevels) {
        for (let i = 0; i < toplevels.length; i++) {
            const toplevel = toplevels[i];
            if (toplevel.HyprlandToplevel && normalizeAddress(toplevel.HyprlandToplevel.address) === address)
                return toplevel;
        }
        return null;
    }

    function entryFor(path) {
        if (indexMap[path])
            return indexMap[path];
        const remote = OnlineWallpaperService.entryFor(path);
        if (remote)
            return remote;
        const slash = path.lastIndexOf("/");
        return { name: path.slice(slash + 1), path: path, folder: slash > 0 ? path.slice(0, slash) : "", size: 0 };
    }

    function rebuildIndexMap() {
        const next = {};
        (WallpaperService.imageIndex || []).forEach(entry => { next[entry.path] = entry; });
        indexMap = next;
    }

    function stackIndexOf(id) {
        for (let i = 0; i < stackList.length; i++) {
            if (stackList[i].id === id)
                return i;
        }
        return -1;
    }

    function rebuildModels() {
        const favorites = WallpaperService.favorites || [];
        const slots = Tokens.wallpaperBoardSlots;
        pinned = favorites.slice(0, slots);
        const overflow = favorites.slice(slots).map(path => entryFor(path));
        const stacks = [];
        const recentPaths = WallpaperService.recent || [];
        if (recentPaths.length > 0)
            stacks.push({ id: "recent", label: "Recent", icon: "history", items: recentPaths.map(path => entryFor(path)) });
        WallpaperService.folderGroups().forEach(group => stacks.push({ id: group.folder, label: group.name, icon: "folder", items: group.items }));
        if (overflow.length > 0)
            stacks.push({ id: "pinned", label: "Pinned", icon: "star", items: overflow });
        stacks.forEach(stack => { stack.count = stack.items.length; });
        // The online stack always takes the last place.
        const online = OnlineWallpaperService.entries || [];
        stackList = stacks.slice(0, maxStacks - 1).concat([{ id: "online", label: "Online", icon: "cloud", items: online, count: online.length }]);
        const ids = stackList.map(stack => stack.id);
        if (ids.join("\n") !== stackIds.join("\n"))
            stackIds = ids;

        const warm = pinned.slice();
        stackList.forEach(stack => stack.items.slice(0, 3).forEach(entry => warm.push(entry.path)));
        WallpaperService.requestThumbs(warm);

        if (openStack !== "" && openStack !== "search" && stackIndexOf(openStack) < 0)
            clearFan();
        else if (openStack === "search")
            syncSearchFan();
        else if (openStack !== "")
            computeFanCards();
    }

    // The index changed while the search fan is open: deal the page again only if what it shows
    // changed.
    function syncSearchFan() {
        fanItems = localMatches;
        if (liftActive)
            contextPaths = fanItems.map(entry => entry.path);
        if (fanPage > lastPage())
            fanPage = lastPage();
        const start = fanPage * pageSize;
        const nextEntries = fanItems.slice(start, start + pageSize);
        const next = nextEntries.map(entry => entry.path);
        const current = pageEntries.map(entry => entry.path);
        if (next.join("\n") === current.join("\n") || sweeping || fanGatherAnim.running) {
            computeFanCards();
            return;
        }
        setPage();
        if (focusKind === "fan" && !pageEntries.some(entry => entry.path === focusPath))
            focusPath = pageEntries.length > 0 ? pageEntries[0].path : "";
        fanTime = 0;
        fanInAnim.restart();
    }

    function stackThumbs(stack) {
        return stack.items.slice(0, 3).map(entry => board.thumbOf(entry.path));
    }

    function paletteOrNull(path) {
        if (!path)
            return null;
        const palette = WallpaperService.paletteFor(path);
        return palette && palette.accent ? palette : null;
    }

    // ---- helpers: layout -------------------------------------------------
    function hash01(text, salt) {
        let h = 2166136261 ^ salt;
        for (let i = 0; i < text.length; ++i) {
            h ^= text.charCodeAt(i);
            h = Math.imul(h, 16777619);
        }
        return ((h >>> 0) % 100000) / 50000 - 1;
    }

    function slotCell(index) {
        const columns = Tokens.wallpaperBoardColumns;
        const rows = Math.ceil(Tokens.wallpaperBoardSlots / columns);
        const col = index % columns;
        const row = Math.floor(index / columns);
        return {
            x: boardLeft + (boardRight - boardLeft) * (col + 0.5) / columns,
            y: boardTop + (boardBottom - boardTop) * (row + 0.5) / rows
        };
    }

    function jitteredSlot(path, index) {
        const cell = slotCell(index);
        return {
            x: cell.x + hash01(path, 17) * Tokens.wallpaperBoardJitter,
            y: cell.y + hash01(path, 31) * Tokens.wallpaperBoardJitter
        };
    }

    function savedPosition(path) {
        const saved = (Preferences.wallpaperBoardPositions || {})[path];
        return Array.isArray(saved) && saved.length === 2 ? { x: saved[0], y: saved[1] } : null;
    }

    function pinnedHome(path, index) {
        return savedPosition(path) || jitteredSlot(path, index);
    }

    function pinnedTilt(path) {
        return hash01(path, 53) * Tokens.wallpaperBoardMaxTilt;
    }

    function stackCentreX(index) {
        return boardLeft + drawerOffset + index * folderPitch + Tokens.wallpaperBoardFolderWidth / 2 - drawerScroll;
    }

    // Scrolls the drawer just enough to show folder `index` with half a folder of room beside it.
    function revealStack(index) {
        if (index < 0)
            return;
        const view = boardRight - boardLeft;
        const margin = folderPitch / 2;
        const left = index * folderPitch;
        const right = left + Tokens.wallpaperBoardFolderWidth;
        let target = drawerScrollTarget;
        if (left - target < margin)
            target = left - margin;
        if (right - target > view - margin)
            target = right - view + margin;
        drawerScrollTarget = Math.max(0, Math.min(drawerMaxScroll, target));
    }

    function scrollDrawer(delta) {
        drawerScrollTarget = Math.max(0, Math.min(drawerMaxScroll, drawerScrollTarget + delta));
    }

    // Folders fade out over the last stretch before the board's edges.
    function drawerFade(centreX) {
        const half = Tokens.wallpaperBoardFolderWidth / 2;
        const inside = Math.min(centreX - half - boardLeft, boardRight - centreX - half);
        return Math.max(0, Math.min(1, 1 + inside / (Tokens.wallpaperBoardFolderWidth * 0.6)));
    }

    function stackLabel(id) {
        if (id === "search")
            return "Search";
        if (id === "online")
            return "Online";
        const index = stackIndexOf(id);
        return index < 0 ? "" : stackList[index].label;
    }

    function fanAnchor() {
        if (openStack === "search")
            return { x: width / 2, y: trayTop + photoH / 2 };
        const index = stackIndexOf(openStack);
        return { x: index < 0 ? width / 2 : stackCentreX(index), y: stackPhotoCentreY };
    }

    // Half extent of a tilted photo along one axis (mockup fan clamp).
    function halfSpan(tiltDegrees, horizontal) {
        const rad = Math.abs(tiltDegrees) * Math.PI / 180;
        const c = Math.cos(rad), s = Math.sin(rad);
        return horizontal ? (photoW * c + photoH * s) / 2 : (photoH * c + photoW * s) / 2;
    }

    function computeFanCards() {
        const n = pageEntries.length;
        if (openStack === "" || n === 0) {
            fanCards = [];
            return;
        }
        const anchor = fanAnchor();
        fanAnchorX = anchor.x;
        fanAnchorY = anchor.y;
        fanCards = pageEntries.map((entry, i) => sheetCell(i, entry.path));
    }

    // Centre of print `index` on the contact sheet, row-major.
    function sheetCell(index, path) {
        const col = index % sheetColumns;
        const row = Math.floor(index / sheetColumns);
        return {
            x: sheetX + sheetPad + col * (photoW + sheetGap) + photoW / 2,
            y: sheetY + sheetHeader + sheetPad + row * (photoH + sheetGapY) + photoH / 2,
            tilt: hash01(path || "", 71) * sheetTilt
        };
    }

    function dealFor(index) {
        const local = (fanTime - index * dealStagger) / Tokens.wallpaperBoardFanDuration;
        const t = Math.max(0, Math.min(1, local));
        return 1 - Math.pow(1 - t, 3);
    }

    function pageText() {
        const total = fanItems.length;
        if (openStack === "" || total === 0)
            return "";
        const first = fanPage * pageSize + 1;
        const last = Math.min(total, first + pageSize - 1);
        return first + "–" + last + " / " + total;
    }

    function lastPage() {
        return Math.max(0, Math.ceil(fanItems.length / pageSize) - 1);
    }

    function hiddenPath(path) {
        return liftActive && inspectPath === path;
    }

    // ---- helpers: motion pass --------------------------------------------
    // Lean is a falloff around the smoothed pointer; pointerPresence fades it out when the pointer leaves.
    function leanFor(cx, cy) {
        if (pointerPresence <= 0)
            return 0;
        const dx = pointerX - cx, dy = pointerY - cy;
        const radius = Tokens.wallpaperBoardLeanRadius;
        const distance = Math.hypot(dx, dy);
        if (distance >= radius)
            return 0;
        const f = 1 - distance / radius;
        return Tokens.wallpaperBoardLeanMax * Math.max(-1, Math.min(1, dx / radius)) * f * f * (3 - 2 * f) * pointerPresence;
    }

    // Board order is row-major, top-left first. Open drops and the Escape flight both use it.
    function pinnedBoardOrder() {
        const rows = Math.ceil(Tokens.wallpaperBoardSlots / Tokens.wallpaperBoardColumns);
        const pitch = (boardBottom - boardTop) / rows;
        return pinned.map((path, index) => ({ index: index, home: pinnedHome(path, index) }))
            .sort((a, b) => Math.floor((a.home.y - boardTop) / pitch) - Math.floor((b.home.y - boardTop) / pitch) || a.home.x - b.home.x)
            .map(entry => entry.index);
    }

    function matchesQuery(path) {
        const needle = query.toLowerCase();
        if (needle.length === 0)
            return true;
        const entry = entryFor(path);
        return entry.name.toLowerCase().indexOf(needle) >= 0 || path.toLowerCase().indexOf(needle) >= 0;
    }

    // Escape flight: rank 0 leaves first. Each photo starts within the first half of vanishTime and takes the other half.
    function vanishProgressFor(rank, count) {
        const start = count > 1 ? 0.5 * rank / count : 0;
        const local = Math.max(0, Math.min(1, (vanishTime - start) / 0.5));
        return 1 - Math.pow(1 - local, 3);
    }

    function pinVanish(index) {
        const at = Math.max(0, pinnedOrder.indexOf(index));
        return vanishProgressFor(pinned.length - 1 - at, pinned.length);
    }

    function fanVanish(index) {
        return vanishProgressFor(pageEntries.length - 1 - index, pageEntries.length);
    }

    // Fan landing: a card runs fanLandingOvershoot px past its slot during the last 30% of its deal, then settles.
    function landingFor(index) {
        if (sweeping)
            return 0;
        const local = (fanTime - index * dealStagger) / Tokens.wallpaperBoardFanDuration;
        if (local <= 0.7 || local >= 1)
            return 0;
        return Math.sin(Math.PI * (local - 0.7) / 0.3);
    }

    function fanLanding(index, horizontal) {
        const card = fanCards[index];
        if (!card)
            return 0;
        const dx = card.x - fanAnchorX, dy = card.y - fanAnchorY;
        const distance = Math.hypot(dx, dy);
        if (distance === 0)
            return 0;
        return (horizontal ? dx / distance : dy / distance) * fanLandingOvershoot * landingFor(index);
    }

    // Reverse deal for the page change: the last card leaves first, each taking durFast.
    function sweepDeal(index) {
        const start = (pageEntries.length - 1 - index) * dealStagger / 2;
        const t = Math.max(0, Math.min(1, (sweepTime - start) / Tokens.durFast));
        return Math.pow(1 - t, 3);
    }

    function stopSweep() {
        pageSweepAnim.stop();
        sweeping = false;
    }

    // The focus ring follows whichever photo currently holds focus, so it reads the delegates' live geometry.
    function focusGeometry() {
        const none = { valid: false, x: 0, y: 0, angle: 0 };
        if (focusPath.length === 0)
            return none;
        const onBoard = openStack === "";
        if (focusKind !== (onBoard ? "pin" : "fan"))
            return none;
        const repeater = onBoard ? pinnedRepeater : fanRepeater;
        for (let i = 0; i < repeater.count; ++i) {
            const item = repeater.itemAt(i);
            // scale and lift are what the slot and the photo add on top (hover, search hit, drop):
            // the photo's lift Translate sits outside its own scale, so only the slot's scales it.
            if (item && item.path === focusPath)
                return { valid: true, x: item.x, y: item.y, angle: item.tiltNow,
                    scale: item.scale * item.photo.scale, lift: item.scale * (item.photo.hoverLift + item.photo.dropY) };
        }
        return none;
    }

    // Called the moment the curtain starts opening: dropIn()/enter() hide each photo and stack
    // right away and only start moving after their delay, so nothing is visible before it drops.
    // The first drop lands its start at 70% of the curtain.
    function startOpenDrops() {
        dropsStarted = true;
        const lead = Math.round(0.7 * Tokens.wallpaperBoardCurtainDuration);
        pinnedOrder.forEach((index, rank) => {
            const item = pinnedRepeater.itemAt(index);
            if (item)
                item.photo.dropIn(lead + rank * Tokens.wallpaperBoardDropStagger);
        });
        for (let i = 0; i < stackRepeater.count; ++i) {
            const stack = stackRepeater.itemAt(i);
            if (stack)
                stack.enter(lead + stackEnterLag + i * Tokens.wallpaperBoardDropStagger);
        }
    }

    function pinInPhoto(path) {
        for (let i = 0; i < pinnedRepeater.count; ++i) {
            const item = pinnedRepeater.itemAt(i);
            if (item && item.path === path) {
                item.photo.pinIn();
                return;
            }
        }
        for (let i = 0; i < fanRepeater.count; ++i) {
            const item = fanRepeater.itemAt(i);
            if (item && item.path === path) {
                item.photo.pinIn();
                return;
            }
        }
    }

    // An unpinned photo flies from the tray to the stack it came from (its folder, else Recent).
    function flyUnpinned(path, centreX, centreY) {
        const entry = entryFor(path);
        let index = stackIndexOf(entry.folder);
        if (index < 0)
            index = stackIndexOf("recent");
        if (index < 0)
            return;
        flyAnim.stop();
        flyIndex = index;
        flyToX = stackCentreX(index) - photoW / 2;
        flyToY = stackPhotoCentreY - photoH / 2;
        flyerPhoto.source = thumbOf(path);
        flyer.x = centreX - photoW / 2;
        flyer.y = centreY - photoH / 2;
        flyer.rotation = 0;
        flyer.scale = 1;
        flyer.opacity = 1;
        flyer.visible = true;
        flyAnim.restart();
    }

    function flyLanded() {
        flyer.visible = false;
        const stack = stackRepeater.itemAt(flyIndex);
        if (stack)
            stack.absorb();
    }

    // Search chip: characters that were typed stay in the model until their shrink-out has finished.
    function syncQueryChars() {
        const live = [];
        for (let i = 0; i < charModel.count; ++i) {
            if (!charModel.get(i).leaving)
                live.push(i);
        }
        let kept = 0;
        while (kept < live.length && kept < query.length && charModel.get(live[kept]).ch === query.charAt(kept))
            kept++;
        for (let k = kept; k < live.length; ++k)
            charModel.setProperty(live[k], "leaving", true);
        for (let k = kept; k < query.length; ++k)
            charModel.append({ ch: query.charAt(k), leaving: false });
    }

    function removeChar(index) {
        if (index >= 0 && index < charModel.count && charModel.get(index).leaving)
            charModel.remove(index);
    }

    function pullFocus() {
        focusPullAnim.restart();
    }

    // ---- helpers: pins --------------------------------------------------
    function materializePositions() {
        const map = Object.assign({}, Preferences.wallpaperBoardPositions || {});
        let changed = false;
        pinned.forEach((path, i) => {
            if (!Array.isArray(map[path])) {
                const home = jitteredSlot(path, i);
                map[path] = [Math.round(home.x), Math.round(home.y)];
                changed = true;
            }
        });
        if (changed)
            Preferences.wallpaperBoardPositions = map;
    }

    function savePosition(path, x, y) {
        const map = Object.assign({}, Preferences.wallpaperBoardPositions || {});
        map[path] = [Math.round(x), Math.round(y)];
        Preferences.wallpaperBoardPositions = map;
    }

    function firstFreeCell() {
        const taken = pinned.map((path, i) => pinnedHome(path, i));
        for (let k = 0; k < Tokens.wallpaperBoardSlots; ++k) {
            const cell = slotCell(k);
            if (!taken.some(t => Math.hypot(t.x - cell.x, t.y - cell.y) < 40))
                return cell;
        }
        return slotCell(pinned.length);
    }

    function pin(path, point) {
        if (!path || WallpaperService.isFavorite(path))
            return;
        // The board holds one photo per slot; past that a pin would only land in the Pinned stack.
        if ((WallpaperService.favorites || []).length + Object.keys(pinAfterDownload).length >= Tokens.wallpaperBoardSlots) {
            showNotice("Board is full · unpin one first");
            return;
        }
        if (OnlineWallpaperService.isPending(path)) {
            const waiting = Object.assign({}, pinAfterDownload);
            waiting[path] = point || null;
            pinAfterDownload = waiting;
            OnlineWallpaperService.download(path);
            return;
        }
        materializePositions();
        const place = point ? point : firstFreeCell();
        savePosition(path, place.x, place.y);
        WallpaperService.toggleFavorite(path);
    }

    function unpin(path) {
        if (!path || !WallpaperService.isFavorite(path))
            return;
        materializePositions();
        const map = Object.assign({}, Preferences.wallpaperBoardPositions || {});
        delete map[path];
        Preferences.wallpaperBoardPositions = map;
        WallpaperService.toggleFavorite(path);
    }

    function toggleFavoriteFor(path) {
        if (!path)
            return;
        if (WallpaperService.isFavorite(path))
            unpin(path);
        else
            pin(path, null);
    }

    function clampX(value) {
        return Math.max(boardLeft + photoW / 2, Math.min(boardRight - photoW / 2, value));
    }

    function clampY(value) {
        return Math.max(boardTop + photoH / 2, Math.min(boardBottom - photoH / 2, value));
    }

    // ---- sounds ----------------------------------------------------------
    function playCarrySound() {
        SoundService.play("carry-pick");
    }

    function playShutterSound() {
        SoundService.play("shutter");
    }

    // ---- carry -----------------------------------------------------------
    function beginCarry(kind, path, grabX, grabY, centreX, centreY) {
        raisePhoto(path);
        dragKind = kind;
        dragKey = path;
        dragGrabX = grabX;
        dragGrabY = grabY;
        dragX = centreX;
        dragY = centreY;
        carryLastX = centreX + grabX - photoW / 2;
        carryTilt = 0;
        dragging = true;
        playCarrySound();
    }

    function moveCarry(sceneX, sceneY) {
        if (!dragging)
            return;
        dragX = sceneX - dragGrabX + photoW / 2;
        dragY = sceneY - dragGrabY + photoH / 2;
        const velocity = sceneX - carryLastX;
        carryLastX = sceneX;
        carryTilt = Math.max(-Tokens.wallpaperBoardCarryTilt, Math.min(Tokens.wallpaperBoardCarryTilt, velocity * 0.6));
        carryStill.restart();
    }

    function endCarry(sceneX, sceneY) {
        if (!dragging)
            return;
        const kind = dragKind;
        const path = dragKey;
        const centreX = sceneX - dragGrabX + photoW / 2;
        const centreY = sceneY - dragGrabY + photoH / 2;
        dragging = false;
        dragKey = "";
        dragKind = "";
        carryStill.stop();
        carryTilt = 0;
        playCarrySound();

        if (centreY >= boardBottom) {
            if (kind === "pin") {
                unpin(path);
                flyUnpinned(path, centreX, centreY);
            }
            return;
        }
        if (centreY < boardTop || centreY >= boardBottom)
            return;

        const x = clampX(centreX), y = clampY(centreY);
        if (kind === "fan" && !WallpaperService.isFavorite(path))
            pin(path, { x: x, y: y });
        else if (WallpaperService.isFavorite(path))
            savePosition(path, x, y);
        else
            return;
        Qt.callLater(pinInPhoto, path);
    }

    Timer {
        id: carryStill
        interval: Tokens.durFast
        repeat: false
        onTriggered: board.carryTilt = 0
    }

    // ---- fan -------------------------------------------------------------
    function setPage() {
        const start = fanPage * pageSize;
        pageEntries = fanItems.slice(start, start + pageSize);
        WallpaperService.requestThumbs(pageEntries.map(entry => entry.path));
        computeFanCards();
    }

    // keepFocus: the drawer keeps the keyboard (switching folders with ←/→ while one is open).
    function openFan(id, items, keepFocus) {
        if (boardState !== "board")
            return;
        fanGatherAnim.stop();
        fanInAnim.stop();
        stopSweep();
        if (openStack === "")
            focusBeforeFan = { kind: focusKind, path: focusPath };
        openStack = id;
        fanPage = 0;
        fanItems = items;
        setPage();
        fanTime = 0;
        if (!keepFocus) {
            if (!items.some(entry => entry.path === focusPath))
                focusPath = items.length > 0 ? items[0].path : "";
            focusKind = "fan";
        }
        fanInAnim.restart();
    }

    function gatherFan() {
        if (openStack === "" || boardState !== "board")
            return;
        searchMode = false;
        fanInAnim.stop();
        if (sweeping) {
            stopSweep();
            fanTime = 0;
        }
        if (fanTime <= 0) {
            clearFan();
            return;
        }
        fanGatherAnim.duration = Math.max(1, fanTime);
        fanGatherAnim.restart();
    }

    function clearFan() {
        fanInAnim.stop();
        fanGatherAnim.stop();
        stopSweep();
        const closedStack = openStack;
        openStack = "";
        fanItems = [];
        pageEntries = [];
        fanCards = [];
        fanPage = 0;
        fanTime = 0;
        // Focus goes back where it was before the folder opened: the folder itself when it was
        // opened from the drawer, else the pinned photo that had focus.
        if (focusKind === "fan") {
            const before = focusBeforeFan;
            if (before.kind === "stack" && stackIndexOf(closedStack) >= 0) {
                focusKind = "stack";
                focusPath = closedStack;
                revealStack(stackIndexOf(closedStack));
            } else {
                focusKind = "pin";
                focusPath = before.kind === "pin" && pinned.indexOf(before.path) >= 0 ? before.path
                    : pinned.indexOf(focusPath) >= 0 ? focusPath : (pinned.length > 0 ? pinned[0] : "");
            }
        }
        focusBeforeFan = ({ kind: "", path: "" });
    }

    // A page change sweeps the current cards back into the stack first; pageSwept deals the next page.
    function pageBy(delta) {
        if (openStack === "" || sweeping)
            return;
        const next = Math.max(0, Math.min(lastPage(), fanPage + delta));
        if (next === fanPage)
            return;
        fanGatherAnim.stop();
        fanInAnim.stop();
        pendingPage = next;
        pendingDelta = delta;
        sweepTime = 0;
        sweeping = true;
        pageSweepAnim.restart();
    }

    function pageSwept() {
        fanTime = 0;
        sweeping = false;
        fanPage = pendingPage;
        setPage();
        if (focusKind !== "stack") {
            focusKind = "fan";
            focusPath = pageEntries.length > 0 ? (pendingDelta > 0 ? pageEntries[0].path : pageEntries[pageEntries.length - 1].path) : "";
        }
        fanInAnim.restart();
    }

    function stackClicked(stack) {
        if (boardState !== "board")
            return;
        if (openStack === stack.id) {
            gatherFan();
            return;
        }
        openFolder(stack, false);
    }

    function openFolder(stack, keepFocus) {
        if (stack.id === "online") {
            onlineBrowserRequested();
            return;
        }
        openFan(stack.id, stack.items, keepFocus);
        revealStack(stackIndexOf(stack.id));
    }

    // ---- drawer keyboard -------------------------------------------------
    // Down off the bottom of the board or the sheet lands on a folder: the open one, else the one
    // nearest below the photo that had focus.
    function focusDrawer() {
        if (stackList.length === 0)
            return false;
        let index = stackIndexOf(openStack);
        if (index < 0) {
            const fromX = focusGeom.valid ? focusGeom.x + photoW / 2 : width / 2;
            let best = Infinity;
            stackList.forEach((stack, i) => {
                const distance = Math.abs(stackCentreX(i) - fromX);
                if (distance < best) {
                    best = distance;
                    index = i;
                }
            });
        }
        focusKind = "stack";
        focusPath = stackList[index].id;
        revealStack(index);
        return true;
    }

    function hasFocus() {
        if (focusKind === "stack")
            return stackIndexOf(focusPath) >= 0;
        return candidatesForFocus().some(c => c.path === focusPath && c.kind === focusKind);
    }

    // The open folder, else the first one.
    function focusFolderFromNothing() {
        if (stackList.length === 0)
            return false;
        const open = stackIndexOf(openStack);
        const index = open >= 0 ? open : 0;
        focusKind = "stack";
        focusPath = stackList[index].id;
        revealStack(index);
        return true;
    }

    function moveStackFocus(direction) {
        const index = stackIndexOf(focusPath);
        if (direction === "left" || direction === "right") {
            const next = index + (direction === "left" ? -1 : 1);
            if (index < 0 || next < 0 || next >= stackList.length)
                return;
            focusPath = stackList[next].id;
            revealStack(next);
            // With a folder open, moving along the drawer leafs through the folders.
            if (openStack !== "" && openStack !== "search")
                openFolder(stackList[next], true);
        } else if (direction === "down") {
            enterFocusedStack();
        } else {
            leaveDrawerUp(index);
        }
    }

    // Opens the focused folder (or keeps it open) and hands the keyboard to its first print.
    function enterFocusedStack() {
        const index = stackIndexOf(focusPath);
        if (index < 0)
            return;
        if (openStack !== stackList[index].id)
            openFolder(stackList[index], false);
        else if (pageEntries.length > 0)
            setFocus({ path: pageEntries[0].path, kind: "fan" });
    }

    // Up from the drawer: to the bottom row of the open sheet, else the board, nearest in x.
    function leaveDrawerUp(index) {
        const fromX = index >= 0 ? stackCentreX(index) : width / 2;
        const list = candidatesForFocus();
        if (list.length === 0)
            return;
        const lowest = Math.max(...list.map(c => c.y));
        let best = null, score = Infinity;
        list.forEach(c => {
            const s = Math.abs(c.x - fromX) / photoW + (lowest - c.y) / photoH * 2;
            if (s < score) {
                score = s;
                best = c;
            }
        });
        setFocus(best);
    }

    function pinnedClicked(path) {
        if (boardState !== "board")
            return;
        if (openStack !== "") {
            gatherFan();
            return;
        }
        contextPaths = pinned.slice();
        liftPhoto(path);
    }

    function fanClicked(path) {
        if (boardState !== "board" || openStack === "")
            return;
        contextPaths = fanItems.map(entry => entry.path);
        liftPhoto(path);
    }

    function backgroundClicked() {
        if (openStack !== "")
            gatherFan();
    }

    // ---- search ----------------------------------------------------------
    function setQuery(value) {
        query = value;
        if (value.length > 0) {
            const needle = value.toLowerCase();
            localMatches = (WallpaperService.imageIndex || []).filter(entry =>
                entry.name.toLowerCase().indexOf(needle) >= 0 || entry.path.toLowerCase().indexOf(needle) >= 0);
            openFan("search", localMatches);
        } else {
            localMatches = [];
            if (openStack === "search")
                gatherFan();
        }
    }

    // ---- focus -----------------------------------------------------------
    function candidatesForFocus() {
        if (openStack !== "")
            return pageEntries.map((entry, i) => ({ path: entry.path, kind: "fan", x: fanCards[i] ? fanCards[i].x : 0, y: fanCards[i] ? fanCards[i].y : 0 }));
        return pinned.map((path, i) => {
            const home = pinnedHome(path, i);
            return { path: path, kind: "pin", x: home.x, y: home.y };
        });
    }

    function setFocus(candidate) {
        focusPath = candidate.path;
        focusKind = candidate.kind;
    }

    function moveFocus(direction) {
        const list = candidatesForFocus();
        if (list.length === 0)
            return false;
        const current = list.find(c => c.path === focusPath && c.kind === focusKind);
        if (!current) {
            setFocus(list[0]);
            return true;
        }
        // Offsets are measured in photo sizes, so a row neighbour a little lower on a scattered board
        // (wide photos: big dx, small dy) is not "below". First look inside a 45° cone around the
        // direction; only if that is empty take anything clearly on that side.
        const horizontal = direction === "left" || direction === "right";
        const sign = direction === "left" || direction === "up" ? -1 : 1;
        function pick(minPrimary, maxRatio, weight) {
            let best = null, score = Infinity;
            list.forEach(c => {
                if (c === current)
                    return;
                const nx = (c.x - current.x) / photoW, ny = (c.y - current.y) / photoH;
                const primary = (horizontal ? nx : ny) * sign;
                const secondary = Math.abs(horizontal ? ny : nx);
                if (primary < minPrimary || secondary > primary * maxRatio)
                    return;
                const s = primary + secondary * weight;
                if (s < score) {
                    score = s;
                    best = c;
                }
            });
            return best;
        }
        // Down never takes the wide fallback: a photo far off to the side and a little lower kept
        // ↓ on the board, and the drawer below was only reachable from the very lowest photo.
        const best = pick(0.2, 1, 2) || (direction === "down" ? null : pick(0.3, 3, 3));
        if (!best)
            return false;
        setFocus(best);
        return true;
    }

    function inspectFocused() {
        if (focusPath.length === 0)
            return;
        contextPaths = openStack !== "" ? fanItems.map(entry => entry.path) : pinned.slice();
        liftPhoto(focusPath);
    }

    // ---- inspect / lift --------------------------------------------------
    function rectOf(path) {
        for (let i = 0; i < pinnedRepeater.count; ++i) {
            const item = pinnedRepeater.itemAt(i);
            if (item && item.path === path)
                return { x: item.x, y: item.y, w: photoW, h: photoH, angle: item.tiltNow };
        }
        for (let i = 0; i < fanRepeater.count; ++i) {
            const item = fanRepeater.itemAt(i);
            if (item && item.path === path)
                return { x: item.x, y: item.y, w: photoW, h: photoH, angle: item.tiltNow };
        }
        return { x: width / 2 - photoW / 2, y: height / 2 - photoH / 2, w: photoW, h: photoH, angle: 0 };
    }

    function setInspect(path) {
        if (applyAfterDownload.length > 0 && applyAfterDownload !== path)
            applyAfterDownload = "";
        inspectPath = path;
        inspectEntry = entryFor(path);
        focusPath = path;
        WallpaperService.queuePalette(path);
        WallpaperService.requestImageInfo(path);
    }

    function liftPhoto(path) {
        liftSrc = rectOf(path);
        setInspect(path);
        shutterCovered = false;
        liftActive = true;
        liftT = 0;
        liftOpacity = 1;
        boardState = "lifting";
        liftAnim.restart();
    }

    function browse(step) {
        if (contextPaths.length < 2)
            return;
        const index = contextPaths.indexOf(inspectPath);
        browseTo(contextPaths[(index + step + contextPaths.length) % contextPaths.length], step);
    }

    function browseTo(next, step) {
        slideAnim.stop();
        // The outgoing layer must hold pixels that are already on screen: a photo that hadn't
        // decoded yet (fast browsing) left it empty, and the board showed through the gap. When
        // nothing new has decoded since the last browse, it keeps the frame it already holds.
        if (liftFull.status === Image.Ready || liftThumb.status === Image.Ready) {
            slideOutIsThumb = liftFull.status !== Image.Ready;
            slideOutImage.source = slideOutIsThumb ? liftThumb.source : liftFull.source;
        }
        slideOutX = 0;
        slideOutOpacity = 1;
        slideStep = step;
        slidePending = true;
        setInspect(next);
        slideFallback.restart();
        startSlideIfReady();
    }

    function startSlideIfReady() {
        if (!slidePending)
            return;
        // Wait for the incoming photo; the outgoing one covers the screen until then. Only a load
        // that failed outright (or a stalled one, via slideFallback) slides on without it.
        const settled = liftFull.status === Image.Ready || liftThumb.status === Image.Ready
            || (liftFull.status !== Image.Loading && liftThumb.status !== Image.Loading);
        if (!settled && slideFallback.running)
            return;
        slidePending = false;
        slideFallback.stop();
        slideAnim.restart();
        pullFocus();
    }

    function returnToBoard() {
        if (boardState !== "inspect")
            return;
        boardState = "returning";
        liftSrc = rectOf(inspectPath);
        returnAnim.restart();
    }

    function returnSettled() {
        liftActive = false;
        liftT = 0;
        viewfinderReveal = 0;
        focusPullAnim.stop();
        focusBlur = 0;
        boardState = "board";
        const inFan = openStack !== "" && fanItems.some(entry => entry.path === inspectPath);
        focusKind = inFan ? "fan" : "pin";
        focusPath = inspectPath;
        pinInPhoto(inspectPath);
        if (returnRefocus) {
            returnRefocus = false;
            if (openStack !== "" && pageEntries.length > 0) {
                focusKind = "fan";
                focusPath = pageEntries[0].path;
            } else {
                focusKind = "pin";
                focusPath = pinned.length > 0 ? pinned[0] : "";
            }
        }
    }

    // Cropped range aware sources. Reading cropRevision makes bindings re-run when a render lands.
    function thumbOf(path) {
        WallpaperService.cropRevision;
        return WallpaperService.thumbFor(path);
    }

    function fullUrl(path) {
        const revision = WallpaperService.cropRevision;
        if (revision < 0 || OnlineWallpaperService.isPending(path))
            return WallpaperService.fileUrl(path);
        return WallpaperService.displayUrl(path);
    }

    // True for a saved photo that doesn't fill the screen.
    function inspectNeedsCrop() {
        if (inspectPath.length === 0 || OnlineWallpaperService.isPending(inspectPath))
            return false;
        const info = WallpaperService.imageInfo(inspectPath);
        return info.width > 0 && info.height > 0 && WallpaperService.needsCrop(info.width, info.height);
    }

    function beginCrop(thenApply) {
        cropSource = inspectPath;
        cropInitial = WallpaperService.cropFor(inspectPath) || null;
        cropThenApply = thenApply;
        cropping = true;
    }

    function applyCurrent() {
        if (boardState !== "inspect" || inspectPath.length === 0 || cropping)
            return;
        // An online photo is saved into the library first; the shutter fires once it is on disk.
        if (OnlineWallpaperService.isPending(inspectPath)) {
            applyAfterDownload = inspectPath;
            OnlineWallpaperService.download(inspectPath);
            return;
        }
        // A photo that doesn't fill the screen gets its range first (unless it already has one).
        if (inspectNeedsCrop() && !WallpaperService.cropFor(inspectPath)) {
            beginCrop(true);
            return;
        }
        applyInspected();
    }

    // C in inspect: move the stored range of a photo that needs one.
    function recropCurrent() {
        if (boardState !== "inspect" || cropping || !inspectNeedsCrop())
            return;
        beginCrop(false);
    }

    function endCrop() {
        cropping = false;
        cropSource = "";
        cropInitial = null;
        cropThenApply = false;
        keyTarget.forceActiveFocus();
    }

    function cropAccepted(rect) {
        if (!cropping)
            return;
        const path = cropSource;
        const thenApply = cropThenApply;
        endCrop();
        WallpaperService.setCrop(path, rect);
        if (thenApply && boardState === "inspect" && inspectPath === path)
            applyInspected();
    }

    // The service finished rendering a crop; the photo being applied shows it under the iris.
    function cropRenderedFor(path) {
        if (boardState === "applying" && inspectPath === path)
            baseImage.source = fullUrl(path);
    }

    function applyInspected() {
        if (boardState !== "inspect" || inspectPath.length === 0)
            return;
        boardState = "applying";
        // Load the new wallpaper now, hidden under the full-screen photo, so it is ready the
        // moment the iris is closed.
        baseImage.source = fullUrl(inspectPath);
        viewfinder.shutter();
        playShutterSound();
        applyAnim.restart();
    }

    // ---- delete ----------------------------------------------------------
    function requestDelete() {
        let path = "";
        let kind = "";
        if (boardState === "inspect" && !cropping) {
            path = inspectPath;
            kind = "inspect";
        } else if (boardState === "board" && !sweeping && focusKind !== "stack" && hasFocus()) {
            path = focusPath;
            kind = focusKind;
        }
        if (path.length === 0 || trashCtx !== null || OnlineWallpaperService.isPending(path))
            return;
        if (path === Preferences.lastWallpaperPath) {
            showNotice("Current wallpaper can't be deleted");
            return;
        }
        confirmPath = path;
        confirmKind = kind;
    }

    function cancelDelete() {
        confirmPath = "";
        confirmKind = "";
    }

    function confirmDelete() {
        if (confirmPath.length === 0)
            return;
        trashCtx = { path: confirmPath, kind: confirmKind };
        WallpaperService.trash(confirmPath);
        cancelDelete();
    }

    function trashFailedFor(path, reason) {
        if (!trashCtx || trashCtx.path !== path)
            return;
        trashCtx = null;
        showNotice(reason === "current" ? "Current wallpaper can't be deleted" : "Couldn't delete");
    }

    // The open fan (or the search matches) loses a card; the page is dealt again in place.
    function dropFromFan(path) {
        localMatches = localMatches.filter(entry => entry.path !== path);
        if (openStack === "" || !fanItems.some(entry => entry.path === path))
            return;
        const oldIndex = pageEntries.findIndex(entry => entry.path === path);
        fanItems = fanItems.filter(entry => entry.path !== path);
        if (fanItems.length === 0) {
            clearFan();
            return;
        }
        if (fanPage > lastPage())
            fanPage = lastPage();
        setPage();
        if (focusKind === "fan" && focusPath === path)
            focusPath = pageEntries.length > 0 ? pageEntries[Math.max(0, Math.min(oldIndex, pageEntries.length - 1))].path : "";
    }

    function trashedFor(path) {
        const ctx = trashCtx;
        if (!ctx || ctx.path !== path)
            return;
        trashCtx = null;
        showNotice("Moved to Trash");
        const pinIndex = pinned.indexOf(path);
        const remaining = pinned.filter(p => p !== path);
        unpin(path);
        if (ctx.kind === "inspect" && boardState === "inspect" && inspectPath === path) {
            const at = contextPaths.indexOf(path);
            const rest = contextPaths.filter(p => p !== path);
            dropFromFan(path);
            contextPaths = rest;
            if (rest.length === 0) {
                returnRefocus = true;
                returnToBoard();
                return;
            }
            const forward = at >= 0 && at < rest.length;
            browseTo(rest[forward ? at : rest.length - 1], forward ? 1 : -1);
            return;
        }
        dropFromFan(path);
        if (focusKind === "pin" && focusPath === path)
            focusPath = remaining.length > 0 ? remaining[Math.max(0, Math.min(pinIndex, remaining.length - 1))] : "";
    }

    // Runs when the iris is fully closed (viewfinder.shutterClosed); the image swaps behind the blades.
    function applyWallpaperNow() {
        if (boardState !== "applying" || inspectPath.length === 0)
            return;
        WallpaperService.apply(inspectPath, "none");
        shutterCovered = true;
        // Behind the closed iris the screen is put back the way it will be after the board:
        // windows in place, nothing of the board left, the new wallpaper between them.
        closeAnim.stop();
        vanishAnim.stop();
        curtainProgress = 0;
        boardFade = 0;
        backdropFade = 0;
        liftOpacity = 0;
        viewfinderReveal = 0;
    }

    // ---- state transitions ----------------------------------------------
    function stopTransitions() {
        openAnim.stop();
        closeAnim.stop();
        liftAnim.stop();
        returnAnim.stop();
        applyAnim.stop();
        fanInAnim.stop();
        fanGatherAnim.stop();
        vanishAnim.stop();
        focusPullAnim.stop();
        slideAnim.stop();
        stopSweep();
        flyAnim.stop();
        flyer.visible = false;
    }

    function resetState() {
        stopTransitions();
        watchdog.stop();
        query = "";
        localMatches = [];
        searchMode = false;
        openStack = "";
        fanItems = [];
        pageEntries = [];
        fanCards = [];
        fanPage = 0;
        fanTime = 0;
        focusPath = "";
        focusKind = "pin";
        inspectPath = "";
        inspectEntry = ({});
        contextPaths = [];
        confirmPath = "";
        confirmKind = "";
        trashCtx = null;
        returnRefocus = false;
        cropping = false;
        cropSource = "";
        cropInitial = null;
        cropThenApply = false;
        windows = [];
        curtainProgress = 0;
        boardFade = 0;
        backdropFade = 0;
        viewfinderReveal = 0;
        liftT = 0;
        liftOpacity = 1;
        liftActive = false;
        shutterCovered = false;
        gridOn = false;
        dragging = false;
        dragKey = "";
        dragKind = "";
        carryTilt = 0;
        snapshotDone = false;
        fallbackElapsed = false;
        dropsStarted = false;
        vanishTime = 0;
        focusBlur = 0;
        inspectEnterScale = 1;
        slidePending = false;
        slideOutX = 0;
        slideOutOpacity = 0;
        flyer.visible = false;
        charModel.clear();
    }

    function show() {
        if (open)
            return;
        resetState();
        boardState = "capturing";
        open = true;
        englishInputRequested();
        // Rescanned on every open so files copied in by hand show up; parseIndex keeps the old
        // array when nothing changed, so an unchanged folder doesn't rebuild the drawer.
        WallpaperService.refreshIndex();
        rebuildIndexMap();
        rebuildModels();
        const url = currentPath.length > 0 ? fullUrl(currentPath) : "";
        baseImage.source = url;
        backdropImage.source = url;
        if (!snapshotProcess.running)
            snapshotProcess.exec(["/usr/bin/bash", "-c", snapshotCommand()]);
        const tops = [];
        stackList.forEach(stack => stack.items.slice(0, 3).forEach(entry => tops.push(entry.path)));
        WallpaperService.requestThumbs(tops);
        fallbackTimer.restart();
        watchdog.restart();
    }

    // Every exit animates, including one forced by another overlay opening (closeOverlaysExcept);
    // only a board that has drawn nothing yet goes at once. While applying, the shutter is already
    // reopening onto the desktop and finishes by itself.
    function close() {
        if (!open || boardState === "closing" || boardState === "applying")
            return;
        if (boardState === "capturing") {
            finishClose();
            return;
        }
        beginClosing();
    }

    function beginClosing() {
        const fromBoard = boardState === "board";
        stopTransitions();
        boardState = "closing";
        closeAnim.restart();
        if (fromBoard)
            vanishAnim.restart();
    }

    function closeImmediately() {
        if (!open)
            return;
        finishClose();
    }

    function finishClose() {
        resetState();
        open = false;
        boardState = "closed";
    }

    function tryOpen() {
        if (boardState !== "capturing" || !snapshotDone || !curtain.ready)
            return;
        const baseReady = baseImage.status === Image.Ready || baseImage.status === Image.Error || fallbackElapsed;
        if (!baseReady)
            return;
        boardState = "opening";
        startOpenDrops();
        openAnim.restart();
    }

    function openSettled() {
        boardState = "board";
        if (pinned.indexOf(focusPath) < 0)
            focusPath = pinned.length > 0 ? pinned[0] : "";
        focusKind = "pin";
    }

    function liftSettled() {
        boardState = "inspect";
        pullFocus();
    }

    // ---- window snapshot -------------------------------------------------
    function snapshotCommand() {
        return "echo '@monitors'; hyprctl -j monitors; "
            + "echo '@activeworkspace'; hyprctl -j activeworkspace; "
            + "echo '@clients'; hyprctl -j clients; "
            + "echo '@activewindow'; hyprctl -j activewindow; "
            + "echo '@rounding'; hyprctl -j getoption decoration:rounding; "
            + "echo '@border'; hyprctl -j getoption general:border_size";
    }

    function applySnapshot(text) {
        const sections = {};
        let key = "";
        text.split("\n").forEach(line => {
            if (line.indexOf("@") === 0) {
                key = line.slice(1).trim();
                sections[key] = "";
            } else if (key.length > 0) {
                sections[key] += line + "\n";
            }
        });
        const parse = (name, fallback) => {
            try {
                const value = JSON.parse(sections[name] || "null");
                return value === null || value === undefined ? fallback : value;
            } catch (error) {
                return fallback;
            }
        };

        const screenName = board.screen ? board.screen.name : "";
        const monitors = parse("monitors", []);
        let monitor = null;
        for (let i = 0; i < monitors.length && !monitor; i++) {
            if (monitors[i].name === screenName)
                monitor = monitors[i];
        }
        for (let i = 0; i < monitors.length && !monitor; i++) {
            if (monitors[i].focused)
                monitor = monitors[i];
        }
        const ox = monitor ? monitor.x : 0;
        const oy = monitor ? monitor.y : 0;
        topReserved = monitor && monitor.reserved ? (Number(monitor.reserved[1]) || 0) : 0;

        const workspaceId = parse("activeworkspace", {}).id;
        const activeAddress = normalizeAddress(parse("activewindow", {}).address);
        const rounding = Number(parse("rounding", {}).int);
        const border = Number(parse("border", {}).int);
        windowRounding = rounding >= 0 ? rounding : 0;
        borderSize = border >= 0 ? border : 0;

        const toplevels = ToplevelManager.toplevels.values || [];
        const list = [];
        parse("clients", []).forEach(client => {
            if (!client || !client.mapped || client.hidden)
                return;
            if (!client.workspace || client.workspace.id !== workspaceId)
                return;
            if (monitor && client.monitor !== monitor.id)
                return;
            const address = normalizeAddress(client.address);
            list.push({
                address: address,
                x: client.at[0] - ox,
                y: client.at[1] - oy,
                width: client.size[0],
                height: client.size[1],
                title: client.title || client.class || "",
                iconSource: iconFor(client),
                focused: address === activeAddress,
                toplevel: toplevelFor(address, toplevels)
            });
        });
        windows = list;
        snapshotDone = true;
        tryOpen();
    }

    // ---- key handling ----------------------------------------------------
    function keyLabel(key, letter) {
        switch (key) {
        case Qt.Key_Left: return "←";
        case Qt.Key_Right: return "→";
        case Qt.Key_Up: return "↑";
        case Qt.Key_Down: return "↓";
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space: return "↵";
        case Qt.Key_Escape: return "Esc";
        case Qt.Key_Delete: return "Del";
        case Qt.Key_Tab:
        case Qt.Key_Backtab: return "Tab";
        }
        return letter === "F" || letter === "G" || letter === "O" || letter === "C" || letter === "/" ? letter : "";
    }

    function handleKey(event) {
        const key = event.key;
        const text = event.text || "";
        const letter = text.toUpperCase();
        const label = keyLabel(key, letter);
        hints.press(label);

        // The confirm card and the cropper own the keyboard: nothing reaches the board.
        if (confirmPath.length > 0) {
            if (key === Qt.Key_Return || key === Qt.Key_Enter)
                confirmDelete();
            else if (key === Qt.Key_Escape)
                cancelDelete();
            event.accepted = true;
            return;
        }
        if (cropping) {
            if (key === Qt.Key_Escape)
                endCrop();
            event.accepted = true;
            return;
        }

        if (boardState === "capturing" || boardState === "opening") {
            if (key === Qt.Key_Escape) {
                if (boardState === "capturing")
                    closeImmediately();
                else
                    beginClosing();
                event.accepted = true;
            }
            return;
        }
        if (boardState === "inspect") {
            if (key === Qt.Key_Escape)
                returnToBoard();
            else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space)
                applyCurrent();
            else if (key === Qt.Key_Left)
                browse(-1);
            else if (key === Qt.Key_Right)
                browse(1);
            else if (letter === "G")
                gridOn = !gridOn;
            else if (letter === "F")
                toggleFavoriteFor(inspectPath);
            else if (letter === "S")
                saveToLibrary(inspectPath);
            else if (letter === "C")
                recropCurrent();
            else if (key === Qt.Key_Delete)
                requestDelete();
            event.accepted = true;
            return;
        }
        if (boardState !== "board")
            return;
        if (sweeping && key !== Qt.Key_Escape)
            return;

        const directions = { [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down" };
        if (key === Qt.Key_Escape) {
            if (searchMode) {
                searchMode = false;
                setQuery("");
            } else if (query.length > 0)
                setQuery("");
            else if (openStack !== "")
                gatherFan();
            else
                beginClosing();
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            if (focusKind === "stack")
                enterFocusedStack();
            else
                inspectFocused();
        } else if (key === Qt.Key_Delete) {
            requestDelete();
        } else if (key === Qt.Key_Backspace) {
            if (searchMode && query.length > 0)
                setQuery(query.slice(0, -1));
        } else if (key === Qt.Key_PageDown) {
            pageBy(1);
        } else if (key === Qt.Key_PageUp) {
            pageBy(-1);
        } else if (directions[key] !== undefined) {
            const direction = directions[key];
            if (focusKind === "stack") {
                moveStackFocus(direction);
            } else if ((direction === "left" || direction === "right") && !hasFocus() && focusFolderFromNothing()) {
                // Nothing focused yet: ← / → go straight to the drawer instead of a photo.
            } else if (!moveFocus(direction)) {
                if (direction === "down")
                    focusDrawer();
                else if (openStack !== "" && direction === "left" && fanPage > 0)
                    pageBy(-1);
                else if (openStack !== "" && direction === "right" && fanPage < lastPage())
                    pageBy(1);
            }
        } else if (text === "/") {
            searchMode = !searchMode;
        } else if (searchMode) {
            if (text.length === 1 && text.charCodeAt(0) >= 0x20)
                setQuery(query + text);
            else
                return;
        } else if (letter === "F") {
            if (focusKind !== "stack")
                toggleFavoriteFor(focusPath);
        } else {
            return;
        }
        event.accepted = true;
    }

    function hintGroups() {
        if (confirmPath.length > 0)
            return [{ keys: ["↵"], label: "Delete" }, { keys: ["Esc"], label: "Cancel" }];
        const move = { keys: ["←", "→", "↑", "↓"], label: "Move" };
        const inspectHint = { keys: ["↵"], label: "Inspect" };
        const pinHint = { keys: ["F"], label: "Pin" };
        if (boardState === "inspect" || boardState === "lifting" || boardState === "returning" || boardState === "applying") {
            const save = OnlineWallpaperService.isPending(inspectPath) ? [{ keys: ["S"], label: "Save" }] : [{ keys: ["Del"], label: "Delete" }];
            const crop = inspectNeedsCrop() ? [{ keys: ["C"], label: "Crop" }] : [];
            return [
                { keys: ["←", "→"], label: "Browse" },
                { keys: ["G"], label: "Grid" },
                { keys: ["F"], label: "Pin" }].concat(save).concat(crop).concat([
                { keys: ["↵"], label: "Shutter" },
                { keys: ["Esc"], label: "Back" }
            ]);
        }
        if (focusKind === "stack")
            return [
                { keys: ["←", "→"], label: "Folders" },
                { keys: ["↵"], label: "Open" },
                { keys: ["↑"], label: openStack !== "" ? "Sheet" : "Board" },
                { keys: ["Esc"], label: openStack !== "" ? "Close Folder" : "Close" }
            ];
        const searchHint = { keys: ["/"], label: "Search" };
        const deleteHint = { keys: ["Del"], label: "Delete" };
        if (searchMode)
            return [move, inspectHint, { keys: ["/"], label: "Done" }, { keys: ["Esc"], label: "Cancel" }];
        if (openStack === "search")
            return [move, inspectHint, pinHint, deleteHint, searchHint, { keys: ["Esc"], label: "Clear" }];
        if (openStack !== "")
            return [move, inspectHint, pinHint, deleteHint, searchHint, { keys: ["Esc"], label: "Gather" }];
        return [move, inspectHint, pinHint, deleteHint, searchHint, { keys: ["Esc"], label: "Close" }];
    }

    // ---- index / favourites ---------------------------------------------
    Connections {
        target: OnlineWallpaperService
        function onEntriesChanged() { board.rebuildModels(); }
        function onDownloaded(path) {
            WallpaperService.queuePalette(path, true);
            if (board.applyAfterDownload !== path)
                board.showNotice("Saved to library");
            if (board.pinAfterDownload.hasOwnProperty(path)) {
                const point = board.pinAfterDownload[path];
                const waiting = Object.assign({}, board.pinAfterDownload);
                delete waiting[path];
                board.pinAfterDownload = waiting;
                board.pin(path, point);
            }
            if (board.applyAfterDownload === path) {
                board.applyAfterDownload = "";
                if (board.inspectPath === path)
                    board.applyCurrent();
            }
        }
        function onDownloadFailed(path) {
            const waiting = Object.assign({}, board.pinAfterDownload);
            delete waiting[path];
            board.pinAfterDownload = waiting;
            if (board.applyAfterDownload === path)
                board.applyAfterDownload = "";
            board.showNotice("Download failed");
        }
    }

    Connections {
        target: WallpaperService
        function onTrashed(path) { board.trashedFor(path); }
        function onTrashFailed(path, reason) { board.trashFailedFor(path, reason); }
        function onCropRendered(path) { board.cropRenderedFor(path); }
    }

    Timer {
        id: onlineNoticeTimer
        interval: 2500
        onTriggered: board.onlineNotice = ""
    }

    Connections {
        target: WallpaperService
        function onFavoritesChanged() { board.rebuildModels(); }
        function onRecentChanged() { board.rebuildModels(); }
        function onImageIndexChanged() {
            board.rebuildIndexMap();
            board.rebuildModels();
        }
    }

    Process {
        id: snapshotProcess
        stdout: StdioCollector {
            id: snapshotStdout
            waitForEnd: true
        }
        onExited: {
            if (board.boardState === "capturing")
                board.applySnapshot(snapshotStdout.text);
        }
    }

    Timer {
        id: watchdog
        interval: 1500
        repeat: false
        onTriggered: {
            if (board.boardState !== "capturing")
                return;
            // A snapshot process that never started (or exited silently) must not leave the capture waiting.
            if (!snapshotProcess.running && !board.snapshotDone)
                board.applySnapshot("");
            if (board.boardState === "capturing")
                board.closeImmediately();
        }
    }

    Timer {
        id: fallbackTimer
        interval: 150
        repeat: false
        onTriggered: {
            board.fallbackElapsed = true;
            board.tryOpen();
        }
    }

    // ---- animations (explicit, chained by ScriptAction / onFinished) -----
    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: board; property: "curtainProgress"; from: 0; to: 1; duration: Tokens.wallpaperBoardCurtainDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: board.curve }
        NumberAnimation { target: board; property: "boardFade"; from: 0; to: 1; duration: Tokens.wallpaperBoardCurtainDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: board.curve }
        NumberAnimation { target: board; property: "backdropFade"; from: 0; to: 1; duration: Tokens.wallpaperBoardCurtainDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: board.curve }
        onFinished: board.openSettled()
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: board; property: "curtainProgress"; to: 0; duration: Tokens.wallpaperBoardCurtainDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: board.curve }
        NumberAnimation { target: board; property: "boardFade"; to: 0; duration: Tokens.wallpaperBoardCurtainDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: board.curve }
        NumberAnimation { target: board; property: "backdropFade"; to: 0; duration: Tokens.wallpaperBoardCurtainDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: board.curve }
        // Closing from a lifted photo: it fades with the board instead of staying on top to the end.
        NumberAnimation { target: board; property: "liftOpacity"; to: 0; duration: Tokens.wallpaperBoardCurtainDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: board.curve }
        NumberAnimation { target: board; property: "viewfinderReveal"; to: 0; duration: Tokens.durFast }
        onFinished: board.finishClose()
    }

    SequentialAnimation {
        id: liftAnim
        ParallelAnimation {
            NumberAnimation { target: board; property: "liftT"; from: 0; to: 1; duration: Tokens.wallpaperBoardLiftDuration; easing.type: Easing.OutBack; easing.overshoot: 0.55 }
            // The photo goes soft while it grows, so the rack focus after it lands starts from where
            // the eye already is instead of popping from sharp to blurred.
            NumberAnimation { target: board; property: "focusBlur"; from: 0; to: board.focusBlurPeak; duration: Tokens.wallpaperBoardLiftDuration; easing.type: Easing.InQuad }
        }
        ScriptAction { script: { board.liftSettled(); } }
        NumberAnimation { target: board; property: "viewfinderReveal"; to: 1; duration: Tokens.durModalEnter; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: returnAnim
        NumberAnimation { target: board; property: "viewfinderReveal"; to: 0; duration: Tokens.durFast }
        NumberAnimation { target: board; property: "liftT"; to: 0; duration: Tokens.wallpaperBoardLiftDuration; easing.type: Easing.OutCubic }
        ScriptAction { script: { board.returnSettled(); } }
    }

    SequentialAnimation {
        id: applyAnim
        // The iris is fully open one shutter duration after it starts; by then the windows are
        // already back in place over the new wallpaper (see applyWallpaperNow).
        PauseAnimation { duration: Tokens.wallpaperBoardShutterDuration }
        ScriptAction { script: board.finishClose() }
    }

    NumberAnimation {
        id: fanInAnim
        target: board
        property: "fanTime"
        from: 0
        to: board.fanTotal
        duration: board.fanTotal
        easing.type: Easing.Linear
    }

    NumberAnimation {
        id: fanGatherAnim
        target: board
        property: "fanTime"
        to: 0
        easing.type: Easing.Linear
        onFinished: board.clearFan()
    }

    // Escape flight: pinned photos and fan cards leave for the tray during the first 60% of the close.
    NumberAnimation {
        id: vanishAnim
        target: board
        property: "vanishTime"
        from: 0
        to: 1
        duration: Math.round(Tokens.wallpaperBoardCurtainDuration * 0.6)
        easing.type: Easing.Linear
    }

    // Rack focus on the inspected photo: it starts blurred and sharpens once the lift has settled.
    NumberAnimation {
        id: focusPullAnim
        target: board
        property: "focusBlur"
        from: board.focusBlurPeak
        to: 0
        duration: Tokens.wallpaperBoardFocusPullDuration
        easing.type: Easing.OutCubic
    }

    // Slide anyway if the next photo is slow to decode, rather than freezing the browse.
    Timer {
        id: slideFallback
        interval: 1200
        onTriggered: board.startSlideIfReady()
    }

    ParallelAnimation {
        id: slideAnim
        NumberAnimation { target: board; property: "inspectEnterScale"; from: 1.04; to: 1; duration: Tokens.durModalEnter; easing.type: Easing.OutCubic }
        NumberAnimation { target: board; property: "slideOutX"; from: 0; to: -board.slideStep * board.inspectSlideDistance; duration: Tokens.durModalEnter; easing.type: Easing.OutCubic }
        NumberAnimation { target: board; property: "slideOutOpacity"; from: 1; to: 0; duration: Tokens.durModalEnter; easing.type: Easing.OutCubic }
    }

    // Page change: the current cards sweep back into the stack before the next page deals.
    NumberAnimation {
        id: pageSweepAnim
        target: board
        property: "sweepTime"
        from: 0
        to: board.sweepTotal
        duration: Math.round(board.sweepTotal)
        easing.type: Easing.Linear
        onFinished: board.pageSwept()
    }

    // The unpinned photo flies to its stack, turning over on the way.
    ParallelAnimation {
        id: flyAnim
        NumberAnimation { target: flyer; property: "x"; to: board.flyToX; duration: Tokens.durModalEnter; easing.type: Easing.OutCubic }
        NumberAnimation { target: flyer; property: "y"; to: board.flyToY; duration: Tokens.durModalEnter; easing.type: Easing.OutCubic }
        NumberAnimation { target: flyer; property: "rotation"; from: 0; to: 180; duration: Tokens.durModalEnter; easing.type: Easing.OutCubic }
        NumberAnimation { target: flyer; property: "scale"; from: 1; to: 0.3; duration: Tokens.durModalEnter; easing.type: Easing.OutCubic }
        NumberAnimation { target: flyer; property: "opacity"; from: 1; to: 0; duration: Tokens.durModalEnter; easing.type: Easing.OutCubic }
        onFinished: board.flyLanded()
    }

    // ---- content ---------------------------------------------------------
    // Frame 0 must equal the real screen: the sharp wallpaper and the curtain at progress 0
    // (the real windows); the bar itself is never drawn here.
    // The real top bar is drawn above the board while it is raised (barRaised); once it drops back
    // under this Overlay behind the closed shutter, it shows through a bar-shaped hole, so it stays
    // live instead of being a stale capture.
    Item {
        id: barHole
        anchors.fill: parent
        visible: false
        layer.enabled: true

        // Follows the bar when it slides up off screen (CenterBar.tuckedAway).
        Rectangle {
            x: board.barRect.x
            y: board.barRect.y
            width: board.barRect.width
            height: board.barRect.height
            radius: height / 2
            color: "white"
        }
    }

    Item {
        id: surface
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: !board.barRaised
            maskInverted: true
            maskSource: barHole
        }

        // Attached to the bottom-most item, so it blocks no hover below it. It feeds lean and parallax.
        HoverHandler {
            id: boardPointer
            onPointChanged: {
                board.pointerX = point.position.x;
                board.pointerY = point.position.y;
            }
        }

        Image {
            id: baseImage
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(board.width, board.height)
            opacity: board.boardState === "capturing" ? 0 : 1
            onStatusChanged: board.tryOpen()
        }

        Item {
            id: backdrop
            anchors.fill: parent
            opacity: board.backdropFade

            Image {
                id: backdropImage
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(board.width, board.height)
                layer.enabled: true
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blurMax: 64
                    blur: Tokens.wallpaperBoardBackdropBlur / 64
                }
                transform: [
                    Translate { x: board.parallaxX; y: board.parallaxY },
                    Scale { origin.x: backdropImage.width / 2; origin.y: backdropImage.height / 2; xScale: board.backdropScale; yScale: board.backdropScale }
                ]
            }
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                opacity: Tokens.wallpaperBoardBackdropDim
            }
        }

        WallpaperBoardCurtain {
            id: curtain
            anchors.fill: parent
            windows: board.windows
            progress: board.curtainProgress
            windowRounding: board.windowRounding
            borderSize: board.borderSize
            activeBorderColor: board.accentColor
            inactiveBorderColor: Qt.rgba(board.textColor.r, board.textColor.g, board.textColor.b, 0.12)
            textColor: board.textColor
            windowFillColor: board.backgroundColor
            textFamily: board.textFamily
            // The captures only fill while the item is rendered, so capturing stays at near-zero opacity, not zero.
            opacity: board.boardState === "capturing" ? 0.01 : 1
            onReadyChanged: board.tryOpen()
        }

        Item {
            id: boardItems
            anchors.fill: parent
            opacity: board.boardFade

            MouseArea {
                anchors.fill: parent
                onClicked: board.backgroundClicked()
            }

            WheelHandler {
                onWheel: event => {
                    // Over the drawer the wheel scrolls the folders; elsewhere it turns sheet pages.
                    if (board.pointerY >= board.stackTop || board.openStack === "")
                        board.scrollDrawer(-(event.angleDelta.y || event.angleDelta.x));
                    else
                        board.pageBy(event.angleDelta.y < 0 ? 1 : -1);
                }
            }

            Repeater {
                id: stackRepeater
                model: board.stackIds

                delegate: WallpaperBoardFolder {
                    id: stackItem
                    required property string modelData
                    required property int index
                    // stackIds is derived from stackList in the same order.
                    readonly property var stack: board.stackList[index] || ({ id: modelData, label: "", icon: "folder", items: [], count: 0 })
                    x: board.stackCentreX(index) - width / 2
                    y: board.stackTop
                    z: 2
                    thumbs: { WallpaperService.thumbRevision; return board.stackThumbs(stack); }
                    focused: board.focusKind === "stack" && board.focusPath === modelData
                    count: stack.count
                    label: stack.label
                    iconName: stack.icon
                    open: board.openStack === modelData
                    pageText: open ? board.pageText() : ""
                    accentColor: board.accentColor
                    textColor: board.textColor
                    fontFamily: board.textFamily
                    // No Behavior: the fade follows the drawer's scroll frame by frame.
                    opacity: board.drawerFade(x + width / 2) * (board.openStack !== "" && !open ? 0.55 : 1)
                    visible: opacity > 0
                    onClicked: board.stackClicked(stack)
                    // A folder that turns up after the open drops started (its source landed
                    // late) drops in on its own instead of appearing at rest.
                    Component.onCompleted: {
                        if (board.boardState === "opening")
                            enter(Math.round(0.7 * Tokens.wallpaperBoardCurtainDuration) + board.stackEnterLag + index * Tokens.wallpaperBoardDropStagger);
                        else if (board.boardState === "board")
                            enter(index * Tokens.wallpaperBoardDropStagger);
                    }
                }
            }

            Repeater {
                id: pinnedRepeater
                model: board.pinned

                delegate: Item {
                    id: pinSlot
                    required property string modelData
                    required property int index
                    readonly property string path: modelData
                    readonly property var home: board.pinnedHome(path, index)
                    readonly property bool dragged: board.dragging && board.dragKind === "pin" && board.dragKey === path
                    readonly property bool searchHit: board.query.length > 0 && board.matchesQuery(path)
                    readonly property bool searchMiss: board.query.length > 0 && !board.matchesQuery(path)
                    readonly property real vanish: board.pinVanish(index)
                    readonly property real tiltNow: pinPhoto.rotation
                    readonly property var photo: pinPhoto
                    width: board.photoW
                    height: board.photoH
                    x: dragged ? board.dragX - width / 2 : home.x + (board.width / 2 - home.x) * vanish - width / 2
                    y: dragged ? board.dragY - height / 2 : home.y + (board.trayCentreY - home.y) * vanish - height / 2
                    scale: (searchHit ? 1.03 : 1) * (1 - (1 - board.vanishScale) * vanish)
                    // The focused photo comes up over the photos it overlaps (else the ring, z 7, is drawn
                    // over a neighbour while its photo stays buried) and stays up after focus moves on.
                    z: dragged ? 30 : board.raisedZ(searchHit ? 5 : 4, path)
                    opacity: (board.hiddenPath(path) ? 0 : 1) * (1 - vanish)

                    WallpaperBoardPhoto {
                        id: pinPhoto
                        source: board.thumbOf(pinSlot.path)
                        tilt: pinSlot.dragged ? board.carryTilt : board.pinnedTilt(pinSlot.path)
                        lean: pinSlot.dragged ? 0 : board.leanFor(pinSlot.x + pinSlot.width / 2, pinSlot.y + pinSlot.height / 2)
                        swayAmount: Tokens.wallpaperBoardAmbientMotion && !hovered && !focused && !flipped && !pinSlot.dragged ? Tokens.wallpaperBoardSwayAmount : 0
                        swayPhase: (board.hash01(pinSlot.path, 13) + 1) / 2
                        flipped: pinSlot.searchMiss
                        showFocusRing: false
                        favorite: false
                        focused: board.openStack === "" && board.focusKind === "pin" && board.focusPath === pinSlot.path
                        dimmed: board.openStack !== ""
                        accentColor: board.accentColor
                        paperColor: board.paperColor
                        onClicked: board.pinnedClicked(pinSlot.path)
                        onCarryStarted: (grabX, grabY) => {
                            pinPhoto.popPin();
                            board.beginCarry("pin", pinSlot.path, grabX, grabY, pinSlot.x + pinSlot.width / 2, pinSlot.y + pinSlot.height / 2);
                        }
                        onCarryMoved: (sceneX, sceneY) => board.moveCarry(sceneX, sceneY)
                        onCarryEnded: (sceneX, sceneY) => board.endCarry(sceneX, sceneY)
                    }
                }
            }

            // More folders past either end of the drawer.
            Repeater {
                model: [-1, 1]
                SvgIcon {
                    required property int modelData
                    readonly property bool more: modelData < 0 ? board.drawerScroll > 1 : board.drawerScroll < board.drawerMaxScroll - 1
                    anchors.verticalCenter: undefined
                    x: modelData < 0 ? board.boardLeft - Tokens.space5 - iconSize / 2 : board.boardRight + Tokens.space5 - iconSize / 2
                    y: board.stackTop + Tokens.wallpaperBoardFolderHeight / 2 - iconSize / 2
                    z: 2
                    iconName: modelData < 0 ? "chevron-left" : "chevron-right"
                    iconSize: Tokens.iconMedium
                    iconColor: board.backdropTextColor
                    opacity: more ? 0.7 : 0
                    Behavior on opacity { NumberAnimation { duration: Tokens.durFast } }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -Tokens.space2
                        enabled: parent.more
                        onClicked: board.scrollDrawer(parent.modelData * (board.boardRight - board.boardLeft) * 0.8)
                    }
                }
            }

            // The contact sheet the open folder's prints are laid out on, with frame numbers.
            Item {
                id: contactSheet
                x: board.sheetX
                y: board.sheetY
                width: board.sheetW
                height: board.sheetH
                z: 5.95
                opacity: board.openStack !== "" && !fanGatherAnim.running ? 1 : 0
                visible: opacity > 0
                scale: 0.98 + 0.02 * opacity
                Behavior on opacity { NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: "#EB121212"
                    border.width: 1
                    border.color: "#1FFFFFFF"
                    layer.enabled: true
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#99000000"; shadowBlur: 0.8; shadowVerticalOffset: 10 }
                }
                Text {
                    x: board.sheetPad
                    y: (board.sheetHeader + board.sheetPad - height) / 2
                    text: board.stackLabel(board.openStack).toUpperCase()
                    color: "#D9A441"
                    font.family: board.monoFamily
                    font.pixelSize: Tokens.textSmall
                    font.letterSpacing: 1.6
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: board.sheetPad
                    y: (board.sheetHeader + board.sheetPad - height) / 2
                    text: board.pageText() + (board.lastPage() > 0 ? "   PgUp / PgDn" : "")
                    color: "#99FFFFFF"
                    font.family: board.monoFamily
                    font.pixelSize: Tokens.textCaption
                }
                Repeater {
                    model: board.pageEntries.length
                    Text {
                        required property int index
                        readonly property var cell: board.sheetCell(index, "")
                        x: cell.x - board.sheetX - board.photoW / 2 + Tokens.space0
                        y: cell.y - board.sheetY + board.photoH / 2 + Tokens.space1
                        text: String(board.fanPage * board.pageSize + index + 1).padStart(2, "0")
                        color: "#B3D9A441"
                        font.family: board.monoFamily
                        font.pixelSize: Tokens.textCaption
                    }
                }
            }

            Repeater {
                id: fanRepeater
                model: board.pageEntries

                delegate: Item {
                    id: fanSlot
                    required property var modelData
                    required property int index
                    readonly property string path: modelData.path
                    readonly property var card: index < board.fanCards.length ? board.fanCards[index] : ({ x: board.fanAnchorX, y: board.fanAnchorY, tilt: 0 })
                    readonly property real deal: (board.sweeping ? board.sweepDeal(index) : board.dealFor(index)) * ownDeal
                    readonly property real vanish: board.fanVanish(index)
                    readonly property bool dragged: board.dragging && board.dragKind === "fan" && board.dragKey === path
                    readonly property real tiltNow: fanPhoto.rotation
                    readonly property var photo: fanPhoto
                    // An online print waits hidden in the folder until its thumbnail has downloaded,
                    // then deals out on its own clock like the rest; otherwise it would land blank.
                    readonly property bool revealed: !OnlineWallpaperService.isPending(path) || fanPhoto.imageReady
                    property real ownDeal: revealed ? 1 : 0
                    Behavior on ownDeal { NumberAnimation { duration: Tokens.wallpaperBoardFanDuration; easing.type: Easing.OutCubic } }
                    // Dealt cards leave the stack's photo centre and land with a small overshoot.
                    readonly property real baseX: board.fanAnchorX + (card.x - board.fanAnchorX) * deal + board.fanLanding(index, true)
                    readonly property real baseY: board.fanAnchorY + (card.y - board.fanAnchorY) * deal + board.fanLanding(index, false)
                    width: board.photoW
                    height: board.photoH
                    x: dragged ? board.dragX - width / 2 : baseX + (board.width / 2 - baseX) * vanish - width / 2
                    y: dragged ? board.dragY - height / 2 : baseY + (board.trayCentreY - baseY) * vanish - height / 2
                    scale: (dragged ? 1 : board.stackScale + (1 - board.stackScale) * deal) * (1 - (1 - board.vanishScale) * vanish)
                    z: dragged ? 31 : board.raisedZ(6, path)
                    opacity: (board.hiddenPath(path) || !revealed ? 0 : 1) * (1 - vanish)

                    WallpaperBoardPhoto {
                        id: fanPhoto
                        source: board.thumbOf(fanSlot.path)
                        tilt: fanSlot.dragged ? board.carryTilt : board.stackTilt * (1 - fanSlot.deal) + fanSlot.card.tilt * fanSlot.deal
                        lean: fanSlot.dragged ? 0 : board.leanFor(fanSlot.x + fanSlot.width / 2, fanSlot.y + fanSlot.height / 2)
                        showFocusRing: false
                        favorite: WallpaperService.isFavorite(fanSlot.path)
                        focused: board.focusKind === "fan" && board.focusPath === fanSlot.path
                        accentColor: board.accentColor
                        paperColor: board.paperColor
                        onClicked: board.fanClicked(fanSlot.path)
                        onCarryStarted: (grabX, grabY) => {
                            fanPhoto.popPin();
                            board.beginCarry("fan", fanSlot.path, grabX, grabY, fanSlot.x + fanSlot.width / 2, fanSlot.y + fanSlot.height / 2);
                        }
                        onCarryMoved: (sceneX, sceneY) => board.moveCarry(sceneX, sceneY)
                        onCarryEnded: (sceneX, sceneY) => board.endCarry(sceneX, sceneY)
                    }
                }
            }

            // One focus ring that glides between focused photos (M9).
            Rectangle {
                id: focusRing
                // The last valid spot is kept, so a ring fading out stays on its photo instead of
                // dropping to 0,0.
                readonly property var liveGeom: board.focusGeom
                property var geom: liveGeom
                onLiveGeomChanged: if (liveGeom.valid) geom = liveGeom
                // Only the centre glides; size and lift follow the photo frame by frame, so a hovered
                // (scaled, lifted) photo never outgrows its ring.
                property real centreX: geom.x + board.photoW / 2
                property real centreY: geom.y + board.photoH / 2
                readonly property real fit: geom.scale || 1
                x: centreX - width / 2
                y: centreY - (geom.lift || 0) - height / 2
                width: board.photoW * fit + board.focusRingOutset * 2
                height: board.photoH * fit + board.focusRingOutset * 2
                rotation: geom.angle
                radius: board.focusRingOutset
                color: "transparent"
                border.width: 2
                border.color: board.accentColor
                // Appearing (board entry, back from a stack) the ring starts on its photo and fades in
                // with a slight settle; gliding from the last spot (0,0 on entry) read as flying in from
                // the top-left corner. Only moves between focused photos glide.
                readonly property bool shown: liveGeom.valid && board.boardState === "board"
                property bool glide: false
                opacity: shown ? 1 : 0
                visible: opacity > 0
                z: 7
                onShownChanged: {
                    glide = false;
                    if (shown) {
                        appearAnim.restart();
                        Qt.callLater(() => focusRing.glide = focusRing.shown);
                    }
                }
                NumberAnimation { id: appearAnim; target: focusRing; property: "scale"; from: 1.06; to: 1; duration: Tokens.durModalEnter; easing.type: Easing.OutCubic }
                Behavior on opacity { NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }
                Behavior on centreX { enabled: focusRing.glide; NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }
                Behavior on centreY { enabled: focusRing.glide; NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }
                Behavior on rotation { enabled: focusRing.glide; NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }
            }

            // Where a carried fan card would land if released on the board (M16).
            Item {
                id: dropGhost
                x: board.clampX(board.dragX) - board.photoW / 2
                y: board.clampY(board.dragY) - board.photoH / 2
                width: board.photoW
                height: board.photoH
                opacity: board.pinGhostOn ? 1 : 0
                visible: opacity > 0
                z: 1
                Behavior on opacity { NumberAnimation { duration: Tokens.durFast } }

                Image {
                    anchors.fill: parent
                    anchors.margins: Tokens.wallpaperBoardPrintBorder
                    source: board.dragKey.length > 0 ? board.thumbOf(board.dragKey) : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    opacity: 0.2
                }
                Shape {
                    anchors.fill: parent
                    ShapePath {
                        strokeColor: board.accentColor
                        strokeWidth: 1
                        fillColor: "transparent"
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [4, 3]
                        startX: 0.5
                        startY: 0.5
                        PathLine { x: dropGhost.width - 0.5; y: 0.5 }
                        PathLine { x: dropGhost.width - 0.5; y: dropGhost.height - 0.5 }
                        PathLine { x: 0.5; y: dropGhost.height - 0.5 }
                        PathLine { x: 0.5; y: 0.5 }
                    }
                }
            }

            // Soft accent glow along the tray top: a released pinned photo would unpin here (M16).
            Rectangle {
                id: trayGlow
                x: 0
                y: board.trayTop - height
                width: board.width
                height: Tokens.space4
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(board.accentColor.r, board.accentColor.g, board.accentColor.b, 0) }
                    GradientStop { position: 1; color: board.accentColor }
                }
                opacity: board.trayGlowOn ? 0.8 : 0
                z: 9
                Behavior on opacity { NumberAnimation { duration: Tokens.durFast } }
            }

            // The unpinned photo in flight to its stack (M17). It sits in its own Item so Photo's behaviours stay out of the flight.
            Item {
                id: flyer
                width: board.photoW
                height: board.photoH
                transformOrigin: Item.Center
                visible: false
                z: 29
                WallpaperBoardPhoto {
                    id: flyerPhoto
                    accentColor: board.accentColor
                    paperColor: board.paperColor
                    showFocusRing: false
                }
            }

            Text {
                id: boardLabel
                x: board.boardLeft
                y: board.topMargin - (Tokens.space5 - Tokens.space1)
                text: "WALLPAPERS"
                color: Qt.rgba(board.backdropTextColor.r, board.backdropTextColor.g, board.backdropTextColor.b, 0.7)
                font.family: board.textFamily
                font.pixelSize: Tokens.textCaption
                font.letterSpacing: 1.4
                z: 8
            }

            Text {
                x: board.boardLeft
                y: board.topMargin
                text: board.pinned.length + " pinned · " + board.stackList.length + " folders"
                color: Qt.rgba(board.backdropTextColor.r, board.backdropTextColor.g, board.backdropTextColor.b, 0.55)
                font.family: board.textFamily
                font.pixelSize: Tokens.textSmall
                z: 8
            }

            Rectangle {
                id: searchChip
                x: board.boardLeft
                y: board.topMargin + Tokens.space5
                visible: board.searchMode || board.query.length > 0 || charModel.count > 0
                height: Tokens.controlSmall + Tokens.space0
                width: chipRow.implicitWidth + Tokens.space4
                radius: height / 2
                color: Qt.rgba(board.backgroundColor.r, board.backgroundColor.g, board.backgroundColor.b, 0.58)
                border.width: Tokens.borderThin
                border.color: Qt.rgba(board.textColor.r, board.textColor.g, board.textColor.b, 0.10)
                z: 8

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (board.boardState === "board")
                            board.searchMode = true;
                    }
                }

                Row {
                    id: chipRow
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.space3
                    spacing: Tokens.space2
                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "search"
                        iconSize: Tokens.iconSmall
                        iconColor: board.textColor
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        Repeater {
                            model: charModel
                            delegate: Text {
                                id: charText
                                required property string ch
                                required property bool leaving
                                required property int index
                                text: ch
                                color: board.textColor
                                font.family: board.textFamily
                                font.pixelSize: Tokens.textSmall
                                transformOrigin: Item.Center
                                Component.onCompleted: {
                                    if (leaving)
                                        shrinkChar.start();
                                    else
                                        popChar.start();
                                }
                                onLeavingChanged: {
                                    if (leaving)
                                        shrinkChar.start();
                                }
                                NumberAnimation { id: popChar; target: charText; property: "scale"; from: 1.4; to: 1; duration: Tokens.durFast; easing.type: Easing.OutCubic }
                                NumberAnimation {
                                    id: shrinkChar
                                    target: charText
                                    property: "scale"
                                    to: 0
                                    duration: Tokens.durFast
                                    easing.type: Easing.InCubic
                                    onFinished: Qt.callLater(board.removeChar, charText.index)
                                }
                            }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: board.searchMode && board.query.length === 0 && charModel.count === 0
                        text: "Search"
                        color: board.faintTextColor
                        font.family: board.textFamily
                        font.pixelSize: Tokens.textSmall
                    }
                    Rectangle {
                        id: caret
                        anchors.verticalCenter: parent.verticalCenter
                        visible: board.searchMode
                        width: Tokens.borderThin * 2
                        height: Tokens.textSmall
                        color: board.textColor
                        SequentialAnimation on opacity {
                            running: board.searchMode
                            loops: Animation.Infinite
                            NumberAnimation { to: 0; duration: Tokens.durSlow * 3 }
                            NumberAnimation { to: 1; duration: Tokens.durSlow * 3 }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: board.query.length > 0
                        text: " · " + board.fanItems.length + (board.fanItems.length === 1 ? " match" : " matches")
                        color: board.textColor
                        font.family: board.textFamily
                        font.pixelSize: Tokens.textSmall
                    }
                }
            }
        }

        // The lifted photo: FLIP from the board rect to the full screen. Its
        // print border shrinks with the lift; the thumb stays under the full image.
        Item {
            id: liftLayer
            readonly property real t: board.liftT
            readonly property real printInset: Tokens.wallpaperBoardPrintBorder * (1 - t)
            x: board.liftSrc.x * (1 - t)
            y: board.liftSrc.y * (1 - t)
            width: board.liftSrc.w + (board.width - board.liftSrc.w) * t
            height: board.liftSrc.h + (board.height - board.liftSrc.h) * t
            rotation: board.liftSrc.angle * (1 - t)
            visible: board.liftActive
            opacity: board.liftOpacity
            z: 10

            Rectangle {
                anchors.fill: parent
                color: board.paperColor
                radius: 3 * (1 - liftLayer.t)
                // Paper is only the print border while lifting; full screen it must never show.
                opacity: 1 - liftLayer.t
            }
            // Full screen, nothing of the board may show through the photo: not while the next one
            // fades in, nor at the edges the focus-pull blur turns translucent.
            Rectangle {
                anchors.fill: parent
                color: "black"
                visible: liftLayer.t >= 1
            }
            Image {
                id: liftThumb
                anchors.fill: parent
                anchors.margins: liftLayer.printInset
                source: board.inspectPath.length > 0 ? board.thumbOf(board.inspectPath) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                scale: board.inspectEnterScale
                onStatusChanged: board.startSlideIfReady()
            }
            Image {
                id: liftFull
                anchors.fill: parent
                anchors.margins: liftLayer.printInset
                source: board.inspectPath.length > 0 ? board.fullUrl(board.inspectPath) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(board.width, board.height)
                opacity: status === Image.Ready ? 1 : 0
                // Fades in over the thumb only; with no thumb underneath the fade is a see-through gap.
                Behavior on opacity { enabled: liftThumb.status === Image.Ready; NumberAnimation { duration: Tokens.durFast } }
                scale: board.inspectEnterScale
                onStatusChanged: board.startSlideIfReady()
                // Focus pull (M20).
                layer.enabled: true
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blurMax: 64
                    blur: board.focusBlur
                }
            }
            // The outgoing photo while browsing slides away (M23).
            Image {
                id: slideOutImage
                anchors.fill: parent
                anchors.margins: liftLayer.printInset
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: board.slideOutIsThumb ? undefined : Qt.size(board.width, board.height)
                opacity: board.slideOutOpacity
                visible: opacity > 0
                transform: Translate { x: board.slideOutX }
                z: 2
            }
        }

        Repeater {
            model: board.prefetchReach * 2 + 1

            Item {
                required property int index
                readonly property string path: board.prefetchSlots[index] || ""
                visible: false

                Image {
                    source: parent.path.length > 0 ? board.fullUrl(parent.path) : ""
                    sourceSize: Qt.size(board.width, board.height)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                Image {
                    // Only real thumbs: thumbFor falls back to the original at full size.
                    source: parent.path.length > 0 && WallpaperService.hasThumb(parent.path) ? board.thumbOf(parent.path) : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
        }

        WallpaperViewfinder {
            id: viewfinder
            anchors.fill: parent
            visible: board.liftActive
            z: 11
            entry: board.inspectEntry
            wallpaperPalette: board.paletteOrNull(board.inspectPath)
            info: WallpaperService.imageInfo(board.inspectPath)
            favorite: WallpaperService.isFavorite(board.inspectPath)
            saveState: board.inspectSaveState
            gridVisible: board.gridOn
            colorScheme: board.colorScheme
            reveal: board.viewfinderReveal
            textColor: board.textColor
            mutedTextColor: board.mutedTextColor
            faintTextColor: board.faintTextColor
            fontFamily: board.textFamily
            titleFamily: board.titleFamily
            onFavoriteToggled: board.toggleFavoriteFor(board.inspectPath)
            onSaveRequested: board.saveToLibrary(board.inspectPath)
            onShutterClosed: board.applyWallpaperNow()
        }

        // Portrait photo about to be applied: crop it to the screen first. Above the viewfinder,
        // below the key hints and the shutter; the cropper brings its own hint row.
        Loader {
            id: cropperLoader
            anchors.fill: parent
            z: 12.5
            active: board.cropping
            onLoaded: item.start()
            sourceComponent: Component {
                Item {
                    function start() { cropper.start(); }
                    Rectangle {
                        anchors.fill: parent
                        color: "black"
                    }
                    WallpaperCropper {
                        id: cropper
                        anchors.fill: parent
                        source: WallpaperService.fileUrl(board.cropSource)
                        initialRect: board.cropInitial
                        imageWidth: WallpaperService.imageInfo(board.cropSource).width || 0
                        imageHeight: WallpaperService.imageInfo(board.cropSource).height || 0
                        targetAspect: board.height > 0 ? board.width / board.height : 16 / 9
                        textColor: board.textColor
                        mutedTextColor: board.mutedTextColor
                        accentColor: board.accentColor
                        backgroundColor: "black"
                        textFamily: board.textFamily
                        onAccepted: rect => board.cropAccepted(rect)
                        onCancelled: board.endCrop()
                    }
                }
            }
        }

        // "Move to Trash?" over the board (or the inspected photo).
        Item {
            id: confirmLayer
            anchors.fill: parent
            z: 15
            visible: board.confirmPath.length > 0

            // Ink with the higher WCAG contrast against fill c (relative luminance, sRGB linearised).
            function readableOn(c) {
                function lin(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }
                var L = 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
                var contrastWithBlack = (L + 0.05) / 0.05;
                var contrastWithWhite = 1.05 / (L + 0.05);
                return contrastWithBlack >= contrastWithWhite ? "#101010" : "#FFFFFF";
            }
            readonly property color dangerInk: readableOn(board.warningColor)

            MouseArea {
                anchors.fill: parent
                onClicked: board.cancelDelete()
            }
            Rectangle {
                anchors.fill: parent
                color: "#66000000"
            }
            Rectangle {
                id: confirmCard
                anchors.centerIn: parent
                width: 360
                height: confirmColumn.implicitHeight + Tokens.space5 * 2
                radius: Tokens.radiusCard
                color: Qt.rgba(board.backgroundColor.r, board.backgroundColor.g, board.backgroundColor.b, 0.92)
                border.width: Tokens.borderThin
                border.color: board.borderColor
                MouseArea { anchors.fill: parent }

                Column {
                    id: confirmColumn
                    anchors.centerIn: parent
                    width: parent.width - Tokens.space5 * 2
                    spacing: Tokens.space3

                    Text {
                        text: "Move to Trash?"
                        color: board.textColor
                        font.family: board.titleFamily
                        font.pixelSize: Tokens.textBody + 5
                        font.bold: true
                    }
                    Row {
                        spacing: Tokens.space3
                        Rectangle {
                            id: thumbFrame
                            width: 96
                            height: 54
                            color: "transparent"
                            border.width: Tokens.borderThin
                            border.color: board.borderColor
                            Image {
                                anchors.fill: parent
                                anchors.margins: Tokens.borderThin
                                source: board.confirmPath.length > 0 ? board.thumbOf(board.confirmPath) : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                        }
                        Text {
                            width: confirmColumn.width - thumbFrame.width - Tokens.space3
                            anchors.verticalCenter: parent.verticalCenter
                            text: board.confirmPath.split("/").pop()
                            color: board.mutedTextColor
                            font.family: board.textFamily
                            font.pixelSize: Tokens.textSmall
                            wrapMode: Text.WrapAnywhere
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }
                    }
                    Row {
                        spacing: Tokens.space2
                        Repeater {
                            model: [{ key: "↵", label: "Delete", danger: true }, { key: "Esc", label: "Cancel", danger: false }]
                            delegate: Rectangle {
                                id: confirmButton
                                required property var modelData
                                width: buttonRow.implicitWidth + Tokens.space3 * 2
                                height: Tokens.textBody + Tokens.space3 * 2
                                radius: height / 2
                                color: modelData.danger
                                    ? (buttonArea.containsMouse ? Qt.darker(board.warningColor, 1.12) : board.warningColor)
                                    : Qt.rgba(board.textColor.r, board.textColor.g, board.textColor.b, buttonArea.containsMouse ? 0.14 : 0.08)
                                Row {
                                    id: buttonRow
                                    anchors.centerIn: parent
                                    spacing: Tokens.space2
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: keyText.implicitWidth + Tokens.space2 * 2
                                        height: keyText.implicitHeight + 2
                                        radius: 4
                                        color: "transparent"
                                        border.width: Tokens.borderThin
                                        border.color: confirmButton.modelData.danger
                                            ? Qt.rgba(confirmLayer.dangerInk.r, confirmLayer.dangerInk.g, confirmLayer.dangerInk.b, 0.8)
                                            : Qt.rgba(board.textColor.r, board.textColor.g, board.textColor.b, 0.35)
                                        Text {
                                            id: keyText
                                            anchors.centerIn: parent
                                            text: confirmButton.modelData.key
                                            color: confirmButton.modelData.danger ? confirmLayer.dangerInk : board.mutedTextColor
                                            font.family: board.textFamily
                                            font.pixelSize: Tokens.textSmall - 1
                                        }
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: confirmButton.modelData.label
                                        color: confirmButton.modelData.danger ? confirmLayer.dangerInk : board.textColor
                                        font.family: board.textFamily
                                        font.pixelSize: Tokens.textSmall
                                    }
                                }
                                MouseArea {
                                    id: buttonArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: confirmButton.modelData.danger ? board.confirmDelete() : board.cancelDelete()
                                }
                            }
                        }
                    }
                }
            }
        }

        KeycapHintRow {
            id: hints
            anchors.right: parent.right
            anchors.rightMargin: Tokens.keyHintRightMargin
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.keyHintBottomMargin
            groups: board.hintGroups()
            textColor: board.textColor
            accentColor: board.accentColor
            fontFamily: board.textFamily
            // Above the lifted photo and the viewfinder, so the keys stay visible in inspect.
            z: 13
            visible: !board.cropping
            opacity: board.boardFade
        }
    }

    // Keyboard owner. Keys are ignored while a transition is running.
    Item {
        id: keyTarget
        anchors.fill: parent
        focus: board.open
        z: 12
        Keys.onPressed: event => board.handleKey(event)
        Keys.onReleased: event => {
            if (!event.isAutoRepeat)
                hints.release(board.keyLabel(event.key, (event.text || "").toUpperCase()));
        }
    }

    // Saving an online photo before it can be pinned or applied, or a failed save.
    Rectangle {
        readonly property string text: board.onlineNotice.length > 0 ? board.onlineNotice
            : OnlineWallpaperService.downloadingPath.length > 0 ? "Saving to library…" : ""
        visible: text.length > 0 && board.open
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.space5 * 3
        width: noticeText.implicitWidth + Tokens.space4 * 2
        height: noticeText.implicitHeight + Tokens.space2 * 2
        radius: height / 2
        color: "#C0000000"
        z: 14

        Text {
            id: noticeText
            anchors.centerIn: parent
            text: parent.text
            color: "white"
            font.family: board.textFamily
            font.pixelSize: Tokens.textSmall
        }
    }

    // Outside `surface`, so the bar hole doesn't cut through it: the iris covers the HUD, the key
    // hints and the bar alike while the wallpaper swaps.
    WallpaperShutter {
        anchors.fill: parent
        z: 20
        openness: viewfinder.irisOpenness
    }

    onWidthChanged: computeFanCards()
    onHeightChanged: computeFanCards()
    onQueryChanged: syncQueryChars()
}

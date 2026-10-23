import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import ".."

Item {
    id: launchPage

    required property var host
    readonly property bool active: host.active && visible
    readonly property int selectedTab: host.launchMode === "files" ? 1 : host.launchMode === "clipboard" ? 2 : 0
    property int selectedAppIndex: 0
    property int selectedFileIndex: 0
    property int selectedClipIndex: 0
    property string appQuery: ""
    property var calculatorResult: null
    property var filteredApplications: []
    property var fileResults: []
    readonly property var clipResults: appQuery.trim().length === 0 ? ClipboardService.entries
        : ClipboardService.entries.filter(entry => String(entry.preview).toLowerCase().indexOf(appQuery.trim().toLowerCase()) !== -1)
    readonly property var selectedClip: clipResults.length > 0 ? clipResults[Math.max(0, Math.min(selectedClipIndex, clipResults.length - 1))] : null
    property bool applicationsReady: false
    property int applicationLoadAttempts: 0
    property bool fileSearchPending: false
    property string fileSearchQuery: ""
    property string previewEntryId: ""
    property string loadedPreviewId: ""
    property string loadedPreviewText: ""
    property string runningPreviewId: ""
    property bool previewImageReady: false
    property bool previewTruncated: false
    readonly property bool previewLoaded: !!selectedClip && loadedPreviewId === previewEntryId
    readonly property bool previewEditable: previewLoaded && !selectedClip.isImage && !previewTruncated
        && loadedPreviewText.length <= ClipboardService.maxEditableChars
    readonly property bool previewDirty: previewEditable && previewEditor.text !== loadedPreviewText
    readonly property var results: selectedTab === 0 ? filteredApplications : selectedTab === 1 ? fileResults : clipResults
    readonly property int selectedIndex: selectedTab === 0 ? selectedAppIndex : selectedTab === 1 ? selectedFileIndex : selectedClipIndex
    readonly property bool searchingFiles: selectedTab === 1 && appQuery.trim().length >= 2
        && (fileSearchPending || fileSearchProcess.running)

    function requestMode(index) {
        host.tabRequested("launch", index === 1 ? "files" : index === 2 ? "clipboard" : "apps");
    }

    function focusSearch() {
        if (!active)
            return;
        searchInput.forceActiveFocus();
        searchInput.cursorPosition = searchInput.text.length;
    }

    function activate() {
        host.englishInputRequested();
        applicationLoadAttempts = 0;
        applicationsReady = false;
        selectedAppIndex = 0;
        selectedFileIndex = 0;
        selectedClipIndex = 0;
        fileResults = [];
        fileSearchPending = false;
        appQuery = "";
        resultList.contentY = 0;
        refreshApplications();
        resetPreview();
        if (selectedTab === 2)
            ClipboardService.refresh();
        Qt.callLater(focusSearch);
    }

    function appMatchScore(app, query) {
        if (query.length === 0)
            return 0;

        const name = String(app.name || "").toLowerCase();
        if (name === query)
            return 100;

        if (name.indexOf(query) === 0)
            return 90;

        const words = name.split(/[\s\-_.]+/);
        for (let i = 0; i < words.length; i++) {
            if (words[i].length > 0 && words[i].indexOf(query) === 0)
                return 70;
        }
        if (name.indexOf(query) !== -1)
            return 50;

        const generic = String(app.genericName || "").toLowerCase();
        if (generic.indexOf(query) === 0)
            return 40;
        if (generic.indexOf(query) !== -1)
            return 25;

        const haystack = [app.comment || "", app.id || "", (app.keywords || []).join(" ")].join(" ").toLowerCase();
        return haystack.indexOf(query) !== -1 ? 10 : -1;
    }

    function calculatorTokens(text) {
        const tokens = [];
        const source = String(text).replace(/\s+/g, "");
        let i = 0;
        while (i < source.length) {
            const rest = source.substring(i);
            const number = /^(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?/.exec(rest);
            const log2 = /^log2(?![A-Za-z])/i.exec(rest);
            const word = /^[A-Za-z]+/.exec(rest);
            if (number) {
                tokens.push({ type: "number", value: Number(number[0]) });
                i += number[0].length;
            }
            else if (source[i] === "π") {
                tokens.push({ type: "word", value: "pi" });
                i++;
            }
            else if (log2) {
                tokens.push({ type: "word", value: log2[0].toLowerCase() });
                i += log2[0].length;
            }
            else if (word) {
                tokens.push({ type: "word", value: word[0].toLowerCase() });
                i += word[0].length;
            }
            else if (source.substring(i, i + 2) === "**") {
                tokens.push({ type: "op", value: "^" });
                i += 2;
            }
            else if ("+-*/%^!()×÷·".indexOf(source[i]) !== -1) {
                const c = source[i++];
                tokens.push({ type: c === "(" || c === ")" ? c : "op", value: c === "×" || c === "·" ? "*" : c === "÷" ? "/" : c });
            } else {
                throw new Error("Invalid token");
            }
        }
        return tokens;
    }

    function evaluateExpression(text) {
        try {
            const tokens = calculatorTokens(String(text).trim().replace(/=$/, ""));
            let at = 0;
            const funcs = {
                sqrt: Math.sqrt,
                cbrt: Math.cbrt,
                abs: Math.abs,
                round: Math.round,
                floor: Math.floor,
                ceil: Math.ceil,
                sin: Math.sin,
                cos: Math.cos,
                tan: Math.tan,
                asin: Math.asin,
                acos: Math.acos,
                atan: Math.atan,
                ln: Math.log,
                log: Math.log10,
                log2: Math.log2,
                exp: Math.exp
            };
            function peek() {
                return tokens[at];
            }
            function take(value) {
                if (peek() && peek().value === value) {
                    at++;
                    return true;
                }
                return false;
            }
            function primary() {
                const token = peek();
                if (!token) throw new Error("Expected value");
                if (take("(")) {
                    const value = add();
                    if (!take(")")) throw new Error("Expected )");
                    return value;
                }
                if (token.type === "number") {
                    at++;
                    return token.value;
                }
                if (token.type === "word") {
                    at++;
                    if (token.value === "pi") return Math.PI;
                    if (token.value === "e") return Math.E;
                    if (token.value === "tau") return Math.PI * 2;
                    if (!funcs[token.value] || !take("(")) throw new Error("Unknown word");
                    const arg = add();
                    if (!take(")")) throw new Error("Expected )");
                    return funcs[token.value](arg);
                }
                throw new Error("Expected value");
            }
            function factorial() {
                let n = primary();
                while (take("!")) {
                    if (!Number.isInteger(n) || n < 0 || n > 170)
                        throw new Error("Invalid factorial");
                    let r = 1;
                    for (let j = 2; j <= n; j++)
                        r *= j;
                    n = r;
                }
                return n;
            }
            function power() {
                let n = factorial();
                if (take("^"))
                    n = Math.pow(n, unary());
                return n;
            }
            function unary() {
                if (take("+"))
                    return unary();
                if (take("-"))
                    return -unary();
                return power();
            }
            function startsPrimary() {
                return peek() && (peek().type === "number" || peek().type === "word" || peek().value === "(");
            }
            function multiply() {
                let n = unary();
                while (peek() && (peek().value === "*" || peek().value === "/" || peek().value === "%" || startsPrimary())) {
                    const op = startsPrimary() ? "*" : tokens[at++].value;
                    const r = unary();
                    n = op === "*" ? n * r : op === "/" ? n / r : op === "%" ? n % r : n * r;
                }
                return n;
            }
            function add() {
                let n = multiply();
                while (peek() && (peek().value === "+" || peek().value === "-")) {
                    const op = tokens[at++].value;
                    const r = multiply();
                    n = op === "+" ? n + r : n - r;
                }
                return n;
            }
            const value = add();
            if (at !== tokens.length || !Number.isFinite(value)) return { ok: false };
            return { ok: true, value: value };
        } catch (error) {
            return { ok: false };
        }
    }

    function calculatorCandidate(text) {
        const source = String(text).trim().replace(/=$/, "");
        if (!/[0-9]|\b(?:pi|e|tau|sqrt|cbrt|abs|round|floor|ceil|sin|cos|tan|asin|acos|atan|ln|log2?|exp)\b|π/i.test(source)) return false;
        const triggerText = source.replace(/^[+-]/, "");
        if (!/[*/%^!×÷·()+-]/.test(triggerText)) return false;
        return evaluateExpression(source).ok;
    }

    function formatCalculatorValue(value) {
        let v = Number(Number(value).toPrecision(12));
        if (Object.is(v, -0)) v = 0;
        if (Math.abs(v) >= 1e15 || (v !== 0 && Math.abs(v) < 1e-9))
            return v.toExponential().replace(/(\.\d*?[1-9])0+e/, "$1e").replace(/\.0+e/, "e");
        return String(v);
    }

    function refreshApplications() {
        const calcText = appQuery.trim().replace(/=$/, "");
        const evaluated = calculatorCandidate(appQuery) ? evaluateExpression(calcText) : { ok: false };
        calculatorResult = evaluated.ok ? { calculator: true, expression: calcText, value: formatCalculatorValue(evaluated.value) } : null;
        const query = appQuery.toLowerCase().trim();
        const apps = DesktopEntries.applications.values || [];
        const scored = [];
        applicationLoadAttempts++;
        applicationsReady = apps.length > 0 || applicationLoadAttempts >= 12;
        for (let i = 0; i < apps.length; i++) {
            const app = apps[i];
            if (!app || app.noDisplay || !app.name)
                continue;

            const score = appMatchScore(app, query);
            if (score >= 0)
                scored.push({
                    "app": app,
                    "score": score,
                    "order": i
                });
        }
        // Stable by construction (ties keep DesktopEntries order) since the
        // index tiebreak is explicit rather than relying on sort stability.
        scored.sort(function(a, b) {
            return b.score - a.score || a.order - b.order;
        });
        const appResults = scored.slice(0, 42).map(function(entry) {
            return entry.app;
        });
        filteredApplications = calculatorResult ? [calculatorResult].concat(appResults) : appResults;
        selectedAppIndex = Math.max(0, Math.min(selectedAppIndex, filteredApplications.length - 1));
    }

    function refreshFiles() {
        if (!active || selectedTab !== 1)
            return;

        const query = appQuery.trim();

        selectedFileIndex = 0;
        fileResults = [];

        if (query.length < 2) {
            fileSearchPending = false;
            if (!fileSearchProcess.running)
                fileSearchQuery = "";
            return;
        }

        fileSearchPending = true;
        if (fileSearchProcess.running) {
            fileSearchTimer.restart();
            return;
        }

        fileSearchQuery = query;
        fileSearchProcess.exec(["/usr/bin/bash", "-lc", "find \"$HOME\" \\( -path \"$HOME/.cache\" -o -path \"$HOME/.local/share/Trash\" -o -path \"$HOME/.git\" \\) -prune -o -iname \"*$1*\" -print 2>/dev/null | head -n 40", "_", query]);
    }

    function parseFileResults(rawText) {
        const lines = String(rawText || "").split("\n").filter((line) => {
            return line.length > 0;
        });

        fileResults = lines.slice(0, 40);
        selectedFileIndex = Math.max(0, Math.min(selectedFileIndex, fileResults.length - 1));
    }

    function escapeMarkup(value) {
        return String(value || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    function highlightedLabel(text, query, matchColor) {
        const raw = String(text || "");
        const trimmedQuery = String(query || "").trim();
        if (trimmedQuery.length === 0)
            return escapeMarkup(raw);

        const index = raw.toLowerCase().indexOf(trimmedQuery.toLowerCase());
        if (index === -1)
            return escapeMarkup(raw);

        const before = escapeMarkup(raw.substring(0, index));
        const match = escapeMarkup(raw.substring(index, index + trimmedQuery.length));
        const after = escapeMarkup(raw.substring(index + trimmedQuery.length));
        return before + "<font color=\"" + matchColor + "\">" + match + "</font>" + after;
    }

    function appInitial(name) {
        if (!name || name.length === 0)
            return "?";

        return name.charAt(0).toUpperCase();
    }

    function appIconSource(iconName) {
        if (!iconName)
            return "";

        const resolved = Quickshell.iconPath(iconName, true);
        return resolved.length > 0 ? resolved : Qt.resolvedUrl("../../assets/icons/app-window.svg");
    }

    function wrapIndex(index, delta, length) {
        return ((index + delta) % length + length) % length;
    }

    function fileName(path) {
        const parts = String(path || "").split("/");
        return parts.length > 0 ? parts[parts.length - 1] : String(path || "");
    }

    function parentPath(path) {
        const value = String(path || "");
        const index = value.lastIndexOf("/");
        return index > 0 ? value.substring(0, index) : value;
    }

    // Everything launched from here gets its own systemd scope. Left in
    // quickshell.service's cgroup it would be killed with every shell
    // restart or crash (the unit's KillMode is the default control-group).
    function runInOwnScope(command, name, workingDirectory) {
        const unit = "app-quickshell-" + String(name || "app").replace(/[^A-Za-z0-9_.]/g, "_")
            + "-" + Date.now().toString(36) + ".scope";
        const args = ["/usr/bin/systemd-run", "--user", "--scope", "--collect", "--quiet",
            "--slice=app.slice", "--unit=" + unit, "--"];
        // DesktopEntry.command is a sequence, which concat() would not spread.
        for (let i = 0; i < command.length; i++)
            args.push(String(command[i]));
        const context = { "command": args };
        if (workingDirectory && workingDirectory.length > 0)
            context.workingDirectory = workingDirectory;
        Quickshell.execDetached(context);
    }

    function launchApp(app) {
        if (!app)
            return ;

        if (app.command && app.command.length > 0)
            runInOwnScope(app.command, app.id, app.workingDirectory);
        else
            app.execute();
        host.closeRequested();
    }

    function openFile(path) {
        if (!path || path.length === 0)
            return;

        runInOwnScope(["xdg-open", path], "xdg-open", "");
        host.closeRequested();
    }

    function pageStep() {
        return Math.max(1, Math.floor(resultList.height / (Tokens.rowHeightCompact + Tokens.space1)));
    }

    function revealSelection() {
        if (active && results.length > 0)
            resultList.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    function moveAppSelection(delta) {
        if (results.length === 0)
            return;
        if (selectedTab === 0)
            selectedAppIndex = wrapIndex(selectedAppIndex, delta, results.length);
        else if (selectedTab === 1)
            selectedFileIndex = wrapIndex(selectedFileIndex, delta, results.length);
        else
            selectedClipIndex = wrapIndex(selectedClipIndex, delta, results.length);
        revealSelection();
    }

    function launchSelectedApp() {
        if (results.length === 0)
            return;
        const result = results[Math.max(0, Math.min(selectedIndex, results.length - 1))];
        if (selectedTab === 0)
            result && result.calculator ? copyCalculatorResult(result) : launchApp(result);
        else if (selectedTab === 1)
            openFile(result);
        else
            pickClip(result);
    }

    function copyCalculatorResult(entry) {
        if (!entry || !entry.calculator) return;
        ClipboardService.copyText(entry.value);
        host.closeRequested();
    }

    function pickClip(entry) {
        ClipboardService.select(entry);
        host.closeRequested();
    }

    // The loaded text is kept per entry id, so without this an edit abandoned
    // by closing the panel would still be in the editor on the next open.
    function resetPreview() {
        loadedPreviewId = "";
        previewTimer.restart();
    }

    function copyPreview() {
        if (!selectedClip)
            return;
        if (previewDirty) {
            if (previewEditor.text.length === 0 || previewEditor.text.length > ClipboardService.maxEditableChars)
                return;
            ClipboardService.copyText(previewEditor.text);
            host.closeRequested();
        } else {
            pickClip(selectedClip);
        }
    }

    function refreshSelectedPreview() {
        const entry = selectedClip;
        if (selectedTab !== 2 || !entry)
            return;
        if (previewEntryId === entry.id && loadedPreviewId === entry.id)
            return;
        previewEntryId = entry.id;
        if (!previewProcess.running) {
            runningPreviewId = entry.id;
            previewImageReady = false;
            previewTruncated = false;
            if (entry.isImage)
                previewProcess.exec(ClipboardService.imageDecodeCommand(entry));
            else
                previewProcess.exec(["/usr/bin/bash", "-lc", "printf '%s\\n' \"$(/usr/bin/cliphist decode \"$1\" | wc -c)\"; /usr/bin/cliphist decode \"$1\" | head -c \"$2\"", "_", entry.id, String(ClipboardService.maxPreviewBytes)]);
        }
    }

    onActiveChanged: {
        if (active)
            activate();
        else
            fileSearchTimer.stop();
    }
    onAppQueryChanged: {
        selectedAppIndex = 0;
        selectedClipIndex = 0;
        refreshApplications();
        if (active && selectedTab === 1) {
            fileSearchPending = appQuery.trim().length >= 2;
            fileSearchTimer.restart();
        }
        Qt.callLater(revealSelection);
    }
    onSelectedTabChanged: {
        if (active && selectedTab === 2) {
            selectedClipIndex = 0;
            resetPreview();
            ClipboardService.refresh();
        }
        if (active && selectedTab === 1)
            fileSearchTimer.restart();
        else
            fileSearchTimer.stop();
        Qt.callLater(focusSearch);
        Qt.callLater(revealSelection);
    }

    onClipResultsChanged: selectedClipIndex = Math.max(0, Math.min(selectedClipIndex, clipResults.length - 1))
    // Forgotten along with the last entry: a wiped history may hand its ids
    // out again, and a new entry must not inherit what was loaded for an old one.
    onSelectedClipChanged: {
        previewEntryId = selectedClip ? selectedClip.id : "";
        if (!selectedClip)
            loadedPreviewId = "";
        previewTimer.restart();
    }

    Timer {
        interval: Tokens.durSlow
        repeat: true
        running: launchPage.active && !launchPage.applicationsReady
        onTriggered: launchPage.refreshApplications()
    }

    Timer {
        id: fileSearchTimer

        interval: Tokens.durBarResize
        onTriggered: launchPage.refreshFiles()
    }

    Timer {
        id: previewTimer
        interval: Tokens.durFast
        onTriggered: launchPage.refreshSelectedPreview()
    }

    Process {
        id: previewProcess
        onExited: {
            if (launchPage.runningPreviewId === launchPage.previewEntryId) {
                launchPage.loadedPreviewId = launchPage.runningPreviewId;
                if (launchPage.selectedClip && launchPage.selectedClip.isImage) {
                    launchPage.loadedPreviewText = "";
                } else {
                    const separator = previewStdout.text.indexOf("\n");
                    const size = separator >= 0 ? Number(previewStdout.text.substring(0, separator).trim()) : 0;
                    launchPage.loadedPreviewText = separator >= 0 ? previewStdout.text.substring(separator + 1) : "";
                    launchPage.previewTruncated = size > ClipboardService.maxPreviewBytes;
                    previewEditor.text = launchPage.loadedPreviewText;
                }
                launchPage.previewImageReady = true;
            } else {
                previewTimer.restart();
            }
        }
        stdout: StdioCollector { id: previewStdout; waitForEnd: true }
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            if (launchPage.active)
                launchPage.refreshApplications();
        }
    }

    Process {
        id: fileSearchProcess

        onExited: {
            if (!launchPage.active || launchPage.selectedTab !== 1)
                return;
            if (launchPage.fileSearchQuery === launchPage.appQuery.trim()) {
                launchPage.parseFileResults(fileSearchStdout.text);
                launchPage.fileSearchPending = false;
                Qt.callLater(launchPage.revealSelection);
            } else {
                fileSearchTimer.restart();
            }
        }
        stdout: StdioCollector {
            id: fileSearchStdout
            waitForEnd: true
        }
    }

    ControlCenterPageHeader {
        id: launchHeader

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        host: launchPage.host
        title: "Launch"
        countText: String(launchPage.selectedTab === 0 && launchPage.calculatorResult ? launchPage.results.length - 1 : launchPage.results.length)

        ControlCenterSmallButton {
            host: launchPage.host
            label: "Apps"
            iconName: "layout-grid"
            selected: launchPage.selectedTab === 0
            onClicked: {
                launchPage.requestMode(0);
                launchPage.focusSearch();
            }
        }

        ControlCenterSmallButton {
            host: launchPage.host
            label: "Files"
            iconName: "folder"
            selected: launchPage.selectedTab === 1
            onClicked: {
                launchPage.requestMode(1);
                launchPage.focusSearch();
            }
        }

        ControlCenterSmallButton {
            host: launchPage.host
            label: "Clipboard"
            iconName: "clipboard"
            selected: launchPage.selectedTab === 2
            onClicked: {
                launchPage.requestMode(2);
                launchPage.focusSearch();
            }
        }

        ControlCenterIconButton {
            host: launchPage.host
            anchors.verticalCenter: parent.verticalCenter
            iconName: "trash-2"
            tooltipText: "Clear history"
            visible: launchPage.selectedTab === 2 && ClipboardService.entries.length > 0
            onClicked: ClipboardService.wipeAll()
        }
    }

    Rectangle {
        id: searchBox

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: launchHeader.bottom
        anchors.topMargin: Tokens.space3
        height: Tokens.rowHeightCompact
        radius: Tokens.radiusRow
        color: launchPage.host.panelMutedCardColor
        border.color: searchInput.activeFocus ? launchPage.host.accentColor : launchPage.host.softBorderColor
        border.width: Tokens.borderThin

        SvgIcon {
            anchors.left: parent.left
            anchors.leftMargin: Tokens.padCard
            iconName: "search"
            iconSize: Tokens.iconMedium
            iconColor: launchPage.host.mutedTextColor
        }

        TextInput {
            id: searchInput

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Tokens.padCard + Tokens.iconMedium + Tokens.space3
            anchors.rightMargin: Tokens.padCard
            height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            text: launchPage.appQuery
            color: launchPage.host.textColor
            selectionColor: launchPage.host.panelActiveFillColor
            selectedTextColor: launchPage.host.textColor
            font.family: launchPage.host.textFamily
            font.pixelSize: Tokens.textBodyLarge
            clip: true
            focus: launchPage.active
            Accessible.name: launchPage.selectedTab === 0 ? "Search apps or calculate" : launchPage.selectedTab === 1 ? "Search files" : "Search clipboard"
            onTextChanged: launchPage.appQuery = text
            Keys.onEscapePressed: launchPage.host.closeRequested()
            Keys.onUpPressed: launchPage.moveAppSelection(-1)
            Keys.onDownPressed: launchPage.moveAppSelection(1)
            Keys.onReturnPressed: launchPage.selectedTab === 2 ? launchPage.copyPreview() : launchPage.launchSelectedApp()
            Keys.onEnterPressed: launchPage.selectedTab === 2 ? launchPage.copyPreview() : launchPage.launchSelectedApp()
            Keys.onTabPressed: launchPage.requestMode((launchPage.selectedTab + 1) % 3)
            Keys.onBacktabPressed: launchPage.requestMode((launchPage.selectedTab + 2) % 3)
            Keys.onPressed: event => {
                if (launchPage.selectedTab === 2 && event.key === Qt.Key_E && (event.modifiers & Qt.ControlModifier)) {
                    if (launchPage.previewEditable) {
                        previewEditor.forceActiveFocus();
                        previewEditor.cursorPosition = previewEditor.text.length;
                    }
                    event.accepted = true;
                    return;
                }
                if (launchPage.selectedTab === 2 && launchPage.appQuery.length === 0
                        && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                    const digit = event.key >= Qt.Key_1 && event.key <= Qt.Key_9 ? event.key - Qt.Key_1
                        : event.key === Qt.Key_0 ? 9 : -1;
                    if (digit >= 0 && digit < launchPage.clipResults.length) {
                        launchPage.pickClip(launchPage.clipResults[digit]);
                        event.accepted = true;
                        return;
                    }
                }
                if (launchPage.selectedTab === 2 && event.key === Qt.Key_Delete && (event.modifiers & Qt.ShiftModifier)) {
                    ClipboardService.deleteEntry(launchPage.selectedClip);
                    event.accepted = true;
                } else if (event.key === Qt.Key_PageDown) {
                    launchPage.moveAppSelection(launchPage.pageStep());
                    event.accepted = true;
                } else if (event.key === Qt.Key_PageUp) {
                    launchPage.moveAppSelection(-launchPage.pageStep());
                    event.accepted = true;
                }
            }
        }

        Text {
            anchors.left: searchInput.left
            anchors.verticalCenter: parent.verticalCenter
            visible: searchInput.text.length === 0
            text: launchPage.selectedTab === 0 ? "Search apps or calculate" : launchPage.selectedTab === 1 ? "Search files" : "Search clipboard"
            color: launchPage.host.faintTextColor
            font.family: launchPage.host.textFamily
            font.pixelSize: Tokens.textBodyLarge
        }
    }

    ControlCenterCard {
        id: resultsCard

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: searchBox.bottom
        anchors.topMargin: Tokens.space3
        anchors.bottom: parent.bottom
        host: launchPage.host

        ListView {
            id: resultList

            anchors.left: parent.left
            anchors.leftMargin: Tokens.space1
            anchors.top: parent.top
            anchors.topMargin: Tokens.space1
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.space1
            width: launchPage.selectedTab === 2 ? Math.round((parent.width - Tokens.space1 * 3) * 0.44) : parent.width - Tokens.space1 * 2
            model: launchPage.results
            currentIndex: launchPage.selectedIndex
            spacing: Tokens.space1
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false

            delegate: launchPage.selectedTab === 2 ? clipDelegate : resultDelegate

            Component {
                id: resultDelegate
                Rectangle {
                id: resultRow

                required property var modelData
                required property int index
                readonly property bool calculatorResult: !!(modelData && modelData.calculator)
                readonly property bool appResult: launchPage.selectedTab === 0 && !calculatorResult
                readonly property bool selected: index === launchPage.selectedIndex

                width: ListView.view.width
                height: Tokens.rowHeightCompact
                radius: Tokens.radiusRow
                color: selected ? launchPage.host.panelActiveFillColor
                    : resultMouse.containsMouse ? launchPage.host.panelMutedCardColor : "transparent"
                border.color: selected ? launchPage.host.borderColor : "transparent"
                border.width: selected ? Tokens.borderThin : 0

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padCard
                    anchors.rightMargin: Tokens.padCard
                    spacing: Tokens.space3

                    Rectangle {
                        width: Tokens.tileSmall
                        height: Tokens.tileSmall
                        radius: Tokens.radiusTile
                        anchors.verticalCenter: parent.verticalCenter
                        color: launchPage.host.panelMutedCardColor

                        IconImage {
                            id: appIcon

                            anchors.centerIn: parent
                            visible: resultRow.appResult
                            width: Tokens.iconLarge
                            height: Tokens.iconLarge
                            source: resultRow.appResult ? launchPage.appIconSource(resultRow.modelData.icon) : ""
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: resultRow.appResult && (String(appIcon.source).length === 0 || appIcon.status === Image.Error)
                            text: resultRow.appResult ? launchPage.appInitial(resultRow.modelData.name) : ""
                            color: launchPage.host.textColor
                            font.family: launchPage.host.titleFamily
                            font.weight: Tokens.weightTitle
                            font.pixelSize: Tokens.textBody
                        }

                        SvgIcon {
                            anchors.centerIn: parent
                            visible: !resultRow.appResult && !resultRow.calculatorResult
                            iconName: "files"
                            iconSize: Tokens.iconMedium
                            iconColor: launchPage.host.mutedTextColor
                        }
                        SvgIcon {
                            anchors.centerIn: parent
                            visible: resultRow.calculatorResult
                            iconName: "calculator"
                            iconSize: Tokens.iconMedium
                            iconColor: launchPage.host.accentColor
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.tileSmall - Tokens.space3
                        spacing: Tokens.space0

                        Text {
                            width: parent.width
                            textFormat: Text.StyledText
                            text: resultRow.calculatorResult ? "= " + launchPage.escapeMarkup(resultRow.modelData.value)
                                : launchPage.highlightedLabel(resultRow.appResult ? resultRow.modelData.name
                                : launchPage.fileName(resultRow.modelData), launchPage.appQuery, launchPage.host.accentColor)
                            color: launchPage.host.textColor
                            font.family: resultRow.calculatorResult ? launchPage.host.titleFamily : launchPage.host.textFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBody
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: resultRow.calculatorResult ? resultRow.modelData.expression + "  ·  Enter to copy"
                                : resultRow.appResult ? resultRow.modelData.genericName || resultRow.modelData.comment || resultRow.modelData.id
                                : launchPage.parentPath(resultRow.modelData)
                            color: resultRow.appResult || resultRow.calculatorResult ? launchPage.host.mutedTextColor : launchPage.host.faintTextColor
                            font.family: launchPage.host.textFamily
                            font.pixelSize: Tokens.textCaption
                            elide: resultRow.appResult ? Text.ElideRight : Text.ElideMiddle
                        }
                    }
                }

                MouseArea {
                    id: resultMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        if (resultRow.calculatorResult || resultRow.appResult)
                            launchPage.selectedAppIndex = resultRow.index;
                        else
                            launchPage.selectedFileIndex = resultRow.index;
                    }
                    onClicked: {
                        if (resultRow.calculatorResult)
                            launchPage.copyCalculatorResult(resultRow.modelData);
                        else if (resultRow.appResult)
                            launchPage.launchApp(resultRow.modelData);
                        else
                            launchPage.openFile(resultRow.modelData);
                    }
                }

                Behavior on color {
                    ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                }
                }
            }

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
                width: Tokens.space1
                contentItem: Rectangle {
                    implicitWidth: Tokens.space0
                    radius: Tokens.radiusChip
                    color: launchPage.host.softBorderColor
                }
                background: Item {}
            }
        }

        Component {
            id: clipDelegate
            Rectangle {
                id: clipRow
                required property var modelData
                required property int index
                readonly property string previewPath: ClipboardService.imagePath(modelData)
                property bool thumbnailReady: false
                readonly property bool selected: index === launchPage.selectedClipIndex
                // The ListView swaps model and delegate in no fixed order on
                // a mode change, so this can briefly be handed an app or a
                // file path instead of a clipboard entry.
                readonly property bool isImage: !!(modelData && modelData.isImage)
                readonly property string previewText: String(modelData && modelData.preview || "")
                readonly property string metaText: String(modelData && modelData.meta || "")
                readonly property bool concealed: PrivacyModeService.enabled
                width: resultList.width
                height: Tokens.rowHeightCompact
                radius: Tokens.radiusRow
                color: selected ? launchPage.host.panelActiveFillColor : rowHover.hovered ? launchPage.host.panelMutedCardColor : "transparent"
                border.color: selected ? launchPage.host.borderColor : "transparent"
                border.width: selected ? Tokens.borderThin : 0
                Component.onCompleted: {
                    if (isImage)
                        rowDecode.exec(ClipboardService.imageDecodeCommand(modelData));
                }
                Process {
                    id: rowDecode
                    onExited: clipRow.thumbnailReady = true
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.space1
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.space4
                    horizontalAlignment: Text.AlignHCenter
                    visible: launchPage.appQuery.trim().length === 0 && clipRow.index < 10
                    text: String((clipRow.index + 1) % 10)
                    color: launchPage.host.faintTextColor
                    font.family: launchPage.host.textFamily
                    font.pixelSize: Tokens.textCaption
                }

                Item {
                    id: clipImageSlot
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.space4 + Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.iconLarge
                    height: Tokens.iconLarge
                    visible: clipRow.isImage
                    Image {
                        id: clipThumbnail
                        anchors.fill: parent
                        source: clipRow.thumbnailReady && !clipRow.concealed ? "file://" + clipRow.previewPath : ""
                        sourceSize.width: width * 2
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }
                    SvgIcon {
                        anchors.centerIn: parent
                        iconName: "image"
                        iconSize: Tokens.iconMedium
                        iconColor: launchPage.host.mutedTextColor
                        visible: clipThumbnail.status !== Image.Ready
                    }
                }

                Column {
                    anchors.left: clipRow.isImage ? clipImageSlot.right : parent.left
                    anchors.leftMargin: clipRow.isImage ? Tokens.space2 : Tokens.space4 + Tokens.space2
                    anchors.right: clipDelete.left
                    anchors.rightMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space0
                    Text {
                        width: parent.width
                        text: clipRow.isImage ? "Image" : clipRow.concealed ? "Hidden text" : clipRow.previewText
                        textFormat: Text.PlainText
                        color: launchPage.host.textColor
                        font.family: launchPage.host.textFamily
                        font.pixelSize: Tokens.textBody
                        maximumLineCount: clipRow.isImage ? 1 : 2
                        wrapMode: clipRow.isImage ? Text.NoWrap : Text.WrapAnywhere
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        visible: clipRow.isImage
                        text: clipRow.isImage ? String(clipRow.modelData && clipRow.modelData.imageDimensions || clipRow.metaText) : ""
                        textFormat: Text.PlainText
                        color: launchPage.host.mutedTextColor
                        font.family: launchPage.host.textFamily
                        font.pixelSize: Tokens.textCaption
                        elide: Text.ElideRight
                    }
                }

                ControlCenterIconButton {
                    id: clipDelete
                    host: launchPage.host
                    z: 2
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.space1
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Tokens.controlSmall
                    iconSize: Tokens.iconSmall
                    iconName: "x"
                    iconColor: launchPage.host.mutedTextColor
                    backgroundColor: "transparent"
                    hoverColor: launchPage.host.panelMutedCardColor
                    pressedColor: launchPage.host.panelBackgroundAltColor
                    borderColor: "transparent"
                    visible: rowHover.hovered
                    onClicked: ClipboardService.deleteEntry(clipRow.modelData)
                }
                HoverHandler {
                    id: rowHover
                    onHoveredChanged: if (hovered && !launchPage.previewDirty && !previewEditor.activeFocus) launchPage.selectedClipIndex = clipRow.index
                }
                MouseArea {
                    anchors.fill: parent
                    z: 1
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: launchPage.pickClip(clipRow.modelData)
                }
            }
        }

        Rectangle {
            id: previewPane
            anchors.left: resultList.right
            anchors.leftMargin: Tokens.space1
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space1
            anchors.top: parent.top
            anchors.topMargin: Tokens.space1
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.space1
            visible: launchPage.selectedTab === 2 && launchPage.clipResults.length > 0
            radius: Tokens.radiusRow
            color: launchPage.host.panelMutedCardColor
            clip: true
            Column {
                anchors.centerIn: previewContent
                visible: PrivacyModeService.enabled
                spacing: Tokens.space2
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Tokens.iconLarge
                    height: Tokens.iconLarge
                    SvgIcon {
                        anchors.centerIn: parent
                        iconName: "eye-off"
                        iconSize: Tokens.iconLarge
                        iconColor: launchPage.host.mutedTextColor
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Hidden by Privacy Mode"
                    color: launchPage.host.mutedTextColor
                    font.family: launchPage.host.textFamily
                    font.pixelSize: Tokens.textSmall
                }
            }

            Item {
                id: previewContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: previewFooter.top
                // Privacy mode still lists the entries and shows none of them.
                visible: !PrivacyModeService.enabled

                Flickable {
                    id: previewFlickable
                    anchors.fill: parent
                    visible: launchPage.previewLoaded && !launchPage.selectedClip.isImage
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.VerticalFlick
                    contentWidth: width
                    contentHeight: previewEditor.height
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: Tokens.space1
                        contentItem: Rectangle {
                            implicitWidth: Tokens.space0
                            radius: Tokens.radiusChip
                            color: launchPage.host.softBorderColor
                        }
                        background: Item {}
                    }
                    TextEdit {
                        id: previewEditor
                        width: previewFlickable.width
                        height: Math.max(implicitHeight, previewFlickable.height)
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        font.family: launchPage.host.textFamily
                        font.pixelSize: Tokens.textBody
                        color: launchPage.host.textColor
                        selectionColor: launchPage.host.panelActiveFillColor
                        selectedTextColor: launchPage.host.textColor
                        readOnly: !launchPage.previewEditable
                        padding: Tokens.padCard
                        onCursorRectangleChanged: {
                            const top = cursorRectangle.y;
                            const bottom = top + cursorRectangle.height;
                            if (top < previewFlickable.contentY)
                                previewFlickable.contentY = top;
                            else if (bottom > previewFlickable.contentY + previewFlickable.height)
                                previewFlickable.contentY = bottom - previewFlickable.height;
                        }
                        Keys.onEscapePressed: launchPage.focusSearch()
                        Keys.onPressed: event => {
                            if ((event.modifiers & Qt.ControlModifier)
                                    && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                                launchPage.copyPreview();
                                event.accepted = true;
                            }
                        }
                    }
                }

                Text {
                    anchors.fill: parent
                    anchors.margins: Tokens.padCard
                    visible: !!launchPage.selectedClip && !launchPage.selectedClip.isImage && !launchPage.previewLoaded
                    text: launchPage.selectedClip ? String(launchPage.selectedClip.preview || "") : ""
                    textFormat: Text.PlainText
                    color: launchPage.host.textColor
                    font.family: launchPage.host.textFamily
                    font.pixelSize: Tokens.textCaption
                    wrapMode: Text.WrapAnywhere
                    clip: true
                }

                Image {
                    anchors.fill: parent
                    anchors.margins: Tokens.padCard
                    visible: !!launchPage.selectedClip && launchPage.selectedClip.isImage
                        && launchPage.previewLoaded && launchPage.previewImageReady
                    source: visible ? "file://" + ClipboardService.imagePath(launchPage.selectedClip) : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
                SvgIcon {
                    anchors.centerIn: parent
                    visible: !!launchPage.selectedClip && launchPage.selectedClip.isImage
                        && (!launchPage.previewLoaded || !launchPage.previewImageReady)
                    iconName: "image"
                    iconSize: Tokens.iconLarge
                    iconColor: launchPage.host.faintTextColor
                }
            }

            Row {
                id: previewFooter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: Tokens.padCard
                anchors.rightMargin: Tokens.padCard
                anchors.bottomMargin: Tokens.space0
                height: Tokens.tileSmall + Tokens.space2 * 2
                spacing: Tokens.space2

                Text {
                    width: parent.width - footerButtons.width - parent.spacing
                    height: Tokens.tileSmall
                    anchors.verticalCenter: parent.verticalCenter
                    verticalAlignment: Text.AlignVCenter
                    visible: !!launchPage.selectedClip
                    text: {
                        const entry = launchPage.selectedClip;
                        if (!entry)
                            return "";
                        if (entry.isImage) {
                            const parts = [entry.imageFormat, entry.imageDimensions, entry.imageSize].filter(part => String(part || "").length > 0);
                            return parts.length > 0 ? parts.join(" · ") : String(entry.meta || "");
                        }
                        if (previewEditor.activeFocus)
                            return "Ctrl+Enter copy · Esc back";
                        if (launchPage.previewTruncated)
                            return "Read-only · first " + Math.floor(ClipboardService.maxPreviewBytes / 1000) + " KB shown";
                        if (launchPage.previewLoaded && !launchPage.previewEditable)
                            return "Read-only · too long to edit";
                        return launchPage.previewLoaded ? String(previewEditor.text.length) + " chars · "
                            + String(previewEditor.text.split("\n").length) + " lines"
                            + (launchPage.previewDirty ? " · edited" : "") : "";
                    }
                    color: launchPage.host.mutedTextColor
                    font.family: launchPage.host.textFamily
                    font.pixelSize: Tokens.textCaption
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }
                Row {
                    id: footerButtons
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2
                    visible: !!launchPage.selectedClip
                    ControlCenterSmallButton {
                        host: launchPage.host
                        label: "Reset"
                        visible: launchPage.previewDirty
                        onClicked: previewEditor.text = launchPage.loadedPreviewText
                    }
                    ControlCenterSmallButton {
                        host: launchPage.host
                        label: launchPage.previewDirty ? "Copy edited" : "Copy"
                        primary: launchPage.previewDirty
                        enabled: !launchPage.previewDirty || (previewEditor.text.length > 0
                            && previewEditor.text.length <= ClipboardService.maxEditableChars)
                        onClicked: launchPage.copyPreview()
                    }
                }
            }
        }

        Column {
            anchors.centerIn: parent
            width: parent.width - Tokens.padCard * 2
            spacing: Tokens.space2
            visible: launchPage.results.length === 0

            SvgIcon {
                anchors.verticalCenter: undefined
                anchors.horizontalCenter: parent.horizontalCenter
                iconName: launchPage.selectedTab === 0 ? launchPage.applicationsReady ? "search-x" : "layout-grid"
                    : launchPage.selectedTab === 1 ? launchPage.searchingFiles ? "search" : launchPage.appQuery.trim().length < 2 ? "folder-open" : "search-x"
                    : ClipboardService.entries.length === 0 ? "layers" : "search-x"
                iconSize: Tokens.iconLarge
                iconColor: launchPage.host.faintTextColor
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: launchPage.selectedTab === 0 ? launchPage.applicationsReady ? "No apps found" : "Loading apps…"
                    : launchPage.selectedTab === 1 ? launchPage.appQuery.trim().length < 2 ? "Search files" : launchPage.searchingFiles ? "Searching files…" : "No files found"
                    : ClipboardService.entries.length === 0 ? "No clipboard history yet" : "No matches"
                color: launchPage.host.textColor
                font.family: launchPage.host.textFamily
                font.weight: Tokens.weightEmphasis
                font.pixelSize: Tokens.textBody
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                visible: launchPage.selectedTab === 1 || launchPage.selectedTab === 2 || launchPage.applicationsReady
                text: launchPage.selectedTab === 0 ? launchPage.appQuery.trim().length > 0 ? "Try a different search" : "No applications available"
                    : launchPage.selectedTab === 2 ? ClipboardService.entries.length === 0 ? "Copy something to see it here" : "Try a different search"
                    : launchPage.appQuery.trim().length < 2 ? "Type at least 2 characters"
                    : launchPage.searchingFiles ? "Looking in your home folder" : "Try a different search"
                color: launchPage.host.mutedTextColor
                font.family: launchPage.host.textFamily
                font.pixelSize: Tokens.textCaption
            }
        }
    }
}

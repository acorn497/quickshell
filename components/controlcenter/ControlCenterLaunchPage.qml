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
    property int selectedTab: 0
    property int selectedAppIndex: 0
    property int selectedFileIndex: 0
    property string appQuery: ""
    property var filteredApplications: []
    property var fileResults: []
    property bool applicationsReady: false
    property int applicationLoadAttempts: 0
    property bool fileSearchPending: false
    property string fileSearchQuery: ""
    readonly property var results: selectedTab === 0 ? filteredApplications : fileResults
    readonly property int selectedIndex: selectedTab === 0 ? selectedAppIndex : selectedFileIndex
    readonly property bool searchingFiles: selectedTab === 1 && appQuery.trim().length >= 2
        && (fileSearchPending || fileSearchProcess.running)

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
        fileResults = [];
        fileSearchPending = false;
        appQuery = "";
        selectedTab = host.launcherDefaultTab;
        resultList.contentY = 0;
        refreshApplications();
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

    function refreshApplications() {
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
        filteredApplications = scored.slice(0, 42).map(function(entry) {
            return entry.app;
        });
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

    function launchApp(app) {
        if (!app)
            return ;

        app.execute();
        host.closeRequested();
    }

    function openFile(path) {
        if (!path || path.length === 0)
            return;

        openFileProcess.exec(["xdg-open", path]);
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
        else
            selectedFileIndex = wrapIndex(selectedFileIndex, delta, results.length);
        revealSelection();
    }

    function launchSelectedApp() {
        if (results.length === 0)
            return;
        const result = results[Math.max(0, Math.min(selectedIndex, results.length - 1))];
        if (selectedTab === 0)
            launchApp(result);
        else
            openFile(result);
    }

    onActiveChanged: {
        if (active)
            activate();
        else
            fileSearchTimer.stop();
    }
    onAppQueryChanged: {
        selectedAppIndex = 0;
        refreshApplications();
        if (active && selectedTab === 1) {
            fileSearchPending = appQuery.trim().length >= 2;
            fileSearchTimer.restart();
        }
        Qt.callLater(revealSelection);
    }
    onSelectedTabChanged: {
        if (active && selectedTab === 1)
            fileSearchTimer.restart();
        else
            fileSearchTimer.stop();
        Qt.callLater(focusSearch);
        Qt.callLater(revealSelection);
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

    Process {
        id: openFileProcess
    }

    ControlCenterPageHeader {
        id: launchHeader

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        host: launchPage.host
        title: "Launch"
        countText: String(launchPage.results.length)

        ControlCenterSmallButton {
            host: launchPage.host
            label: "Apps"
            iconName: "layout-grid"
            selected: launchPage.selectedTab === 0
            onClicked: {
                launchPage.selectedTab = 0;
                launchPage.focusSearch();
            }
        }

        ControlCenterSmallButton {
            host: launchPage.host
            label: "Files"
            iconName: "folder"
            selected: launchPage.selectedTab === 1
            onClicked: {
                launchPage.selectedTab = 1;
                launchPage.focusSearch();
            }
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
            Accessible.name: launchPage.selectedTab === 0 ? "Search apps" : "Search files"
            onTextChanged: launchPage.appQuery = text
            Keys.onEscapePressed: launchPage.host.closeRequested()
            Keys.onUpPressed: launchPage.moveAppSelection(-1)
            Keys.onDownPressed: launchPage.moveAppSelection(1)
            Keys.onReturnPressed: launchPage.launchSelectedApp()
            Keys.onEnterPressed: launchPage.launchSelectedApp()
            Keys.onTabPressed: launchPage.selectedTab = launchPage.selectedTab === 0 ? 1 : 0
            Keys.onBacktabPressed: launchPage.selectedTab = launchPage.selectedTab === 0 ? 1 : 0
            Keys.onPressed: event => {
                if (event.key === Qt.Key_PageDown) {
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
            text: launchPage.selectedTab === 0 ? "Search apps" : "Search files"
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

            anchors.fill: parent
            anchors.margins: Tokens.space1
            model: launchPage.results
            currentIndex: launchPage.selectedIndex
            spacing: Tokens.space1
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false

            delegate: Rectangle {
                id: resultRow

                required property var modelData
                required property int index
                readonly property bool appResult: launchPage.selectedTab === 0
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
                            visible: !resultRow.appResult
                            iconName: "files"
                            iconSize: Tokens.iconMedium
                            iconColor: launchPage.host.mutedTextColor
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.tileSmall - Tokens.space3
                        spacing: Tokens.space0

                        Text {
                            width: parent.width
                            textFormat: Text.StyledText
                            text: launchPage.highlightedLabel(resultRow.appResult ? resultRow.modelData.name
                                : launchPage.fileName(resultRow.modelData), launchPage.appQuery, launchPage.host.accentColor)
                            color: launchPage.host.textColor
                            font.family: launchPage.host.textFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBody
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: resultRow.appResult ? resultRow.modelData.genericName || resultRow.modelData.comment || resultRow.modelData.id
                                : launchPage.parentPath(resultRow.modelData)
                            color: resultRow.appResult ? launchPage.host.mutedTextColor : launchPage.host.faintTextColor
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
                        if (resultRow.appResult)
                            launchPage.selectedAppIndex = resultRow.index;
                        else
                            launchPage.selectedFileIndex = resultRow.index;
                    }
                    onClicked: {
                        if (resultRow.appResult)
                            launchPage.launchApp(resultRow.modelData);
                        else
                            launchPage.openFile(resultRow.modelData);
                    }
                }

                Behavior on color {
                    ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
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

        Column {
            anchors.centerIn: parent
            width: parent.width - Tokens.padCard * 2
            spacing: Tokens.space2
            visible: launchPage.results.length === 0

            SvgIcon {
                anchors.verticalCenter: undefined
                anchors.horizontalCenter: parent.horizontalCenter
                iconName: launchPage.selectedTab === 0 ? launchPage.applicationsReady ? "search-x" : "layout-grid"
                    : launchPage.searchingFiles ? "search" : launchPage.appQuery.trim().length < 2 ? "folder-open" : "search-x"
                iconSize: Tokens.iconLarge
                iconColor: launchPage.host.faintTextColor
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: launchPage.selectedTab === 0 ? launchPage.applicationsReady ? "No apps found" : "Loading apps…"
                    : launchPage.appQuery.trim().length < 2 ? "Search files" : launchPage.searchingFiles ? "Searching files…" : "No files found"
                color: launchPage.host.textColor
                font.family: launchPage.host.textFamily
                font.weight: Tokens.weightEmphasis
                font.pixelSize: Tokens.textBody
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                visible: launchPage.selectedTab === 1 || launchPage.applicationsReady
                text: launchPage.selectedTab === 0 ? launchPage.appQuery.trim().length > 0 ? "Try a different search" : "No applications available"
                    : launchPage.appQuery.trim().length < 2 ? "Type at least 2 characters"
                    : launchPage.searchingFiles ? "Looking in your home folder" : "Try a different search"
                color: launchPage.host.mutedTextColor
                font.family: launchPage.host.textFamily
                font.pixelSize: Tokens.textCaption
            }
        }
    }
}

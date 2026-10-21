import QtQuick
import QtQuick.Controls

Item {
    id: search

    required property var settings
    property bool searchActive: false
    property string query: ""
    property int highlightedIndex: 0
    readonly property int resultRowHeight: Tokens.rowHeightCompact + Tokens.space1
    readonly property var results: {
        const terms = query.trim().toLowerCase().split(/\s+/).filter(term => term.length > 0);
        if (terms.length === 0)
            return [];
        const phrase = query.trim().toLowerCase();
        return settings.searchIndex.map((entry, index) => {
            const tabLabel = settings.railTabs[entry.tab].label;
            const searchable = (entry.title + " " + entry.section + " " + tabLabel + " " + entry.keywords).toLowerCase();
            return { entry: entry, index: index, searchable: searchable, title: entry.title.toLowerCase(), tabLabel: tabLabel };
        }).filter(result => terms.every(term => result.searchable.indexOf(term) >= 0)).sort((a, b) => {
            const aRank = a.title.startsWith(phrase) ? 0 : a.title.indexOf(phrase) >= 0 ? 1 : 2;
            const bRank = b.title.startsWith(phrase) ? 0 : b.title.indexOf(phrase) >= 0 ? 1 : 2;
            return aRank - bRank || a.index - b.index;
        });
    }

    signal resultActivated(var entry)

    function activateSearch() {
        searchActive = true;
        Qt.callLater(() => searchField.forceActiveFocus());
    }

    function leaveSearch() {
        searchActive = false;
        query = "";
        highlightedIndex = 0;
        settings.englishInputFocusChanged(false);
        searchField.focus = false;
    }

    onResultsChanged: highlightedIndex = 0
    onHighlightedIndexChanged: {
        if (results.length > 0)
            resultsList.positionViewAtIndex(highlightedIndex, ListView.Contain);
    }

    TextField {
        id: searchField

        visible: search.searchActive
        width: parent.width - (Tokens.padPanel + Tokens.tileSmall + Tokens.space2 + Tokens.tileSmall + Tokens.space2) * 2
        height: search.settings.headerHeight
        leftPadding: Tokens.space3
        rightPadding: Tokens.space3
        topPadding: 0
        bottomPadding: 0
        placeholderText: "Search settings"
        placeholderTextColor: search.settings.mutedTextColor
        color: search.settings.textColor
        selectionColor: search.settings.accentColor
        selectedTextColor: search.settings.textColor
        font.family: search.settings.textFamily
        font.pixelSize: Tokens.textBody
        verticalAlignment: TextInput.AlignVCenter
        text: search.query
        z: 12
        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
        }
        onTextChanged: search.query = text
        onActiveFocusChanged: search.settings.englishInputFocusChanged(activeFocus && search.searchActive)
        background: Rectangle {
            radius: Tokens.radiusTile
            color: search.settings.mutedCardColor
            border.color: searchField.activeFocus ? search.settings.accentColor : search.settings.softBorderColor
            border.width: Tokens.borderThin
        }
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                if (search.query.length > 0)
                    search.query = "";
                else
                    search.leaveSearch();
                event.accepted = true;
            } else if (event.key === Qt.Key_Down && search.results.length > 0) {
                search.highlightedIndex = (search.highlightedIndex + 1) % search.results.length;
                event.accepted = true;
            } else if (event.key === Qt.Key_Up && search.results.length > 0) {
                search.highlightedIndex = (search.highlightedIndex - 1 + search.results.length) % search.results.length;
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (search.results.length > 0)
                    search.resultActivated(search.results[search.highlightedIndex].entry);
                event.accepted = true;
            }
        }
    }

    IconButton {
        id: searchButton
        buttonSize: Tokens.tileSmall
        iconName: search.searchActive ? "x" : "search"
        iconSize: Tokens.iconSmall
        backgroundColor: "transparent"
        hoverColor: search.settings.backgroundColorAlt
        pressedColor: search.settings.backgroundColorAlt
        borderColor: "transparent"
        hoverBorderWidth: 0
        tooltipText: search.searchActive ? "Close search" : "Search settings"
        tooltipDirection: "left"
        tooltipBackgroundColor: search.settings.backgroundColor
        tooltipBorderColor: search.settings.borderColor
        tooltipTextColor: search.settings.textColor
        tooltipTextFamily: search.settings.textFamily
        z: 12
        anchors {
            right: parent.right
            top: parent.top
            rightMargin: Tokens.padPanel + Tokens.tileSmall + Tokens.space2
            topMargin: Math.round((search.settings.headerHeight - height) / 2)
        }
        onClicked: search.searchActive ? search.leaveSearch() : search.activateSearch()
    }

    Rectangle {
        visible: search.searchActive && search.query.length > 0 && search.results.length === 0
        z: 11
        height: Tokens.rowHeightCompact
        radius: Tokens.radiusCard
        color: search.settings.backgroundColor
        border.color: search.settings.borderColor
        border.width: Tokens.borderThin
        anchors {
            top: parent.top
            topMargin: search.settings.headerHeight + Tokens.space3
            left: parent.left
            right: parent.right
            leftMargin: Tokens.space5
            rightMargin: Tokens.space5
        }
        Text {
            anchors.fill: parent
            text: "No settings match"
            textFormat: Text.PlainText
            color: search.settings.mutedTextColor
            font.family: search.settings.textFamily
            font.pixelSize: Tokens.textBody
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    Rectangle {
        visible: search.searchActive && search.query.length > 0 && search.results.length > 0
        z: 11
        x: Tokens.space5
        y: search.settings.headerHeight + Tokens.space3
        width: parent.width - Tokens.space5 * 2
        height: Math.min(search.results.length, 8) * search.resultRowHeight + Tokens.space2 * 2
        radius: Tokens.radiusCard
        color: search.settings.backgroundColor
        border.color: search.settings.borderColor
        border.width: Tokens.borderThin
        clip: true

        ListView {
            id: resultsList
            anchors.fill: parent
            anchors.margins: Tokens.space2
            clip: true
            model: search.results
            currentIndex: search.highlightedIndex
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: resultsList.width
                height: search.resultRowHeight
                radius: Tokens.radiusTile
                color: index === search.highlightedIndex ? search.settings.backgroundColorAlt : "transparent"

                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.space3
                    anchors.rightMargin: Tokens.space3
                    spacing: Tokens.space0

                    Text {
                        width: parent.width
                        text: modelData.entry.title
                        textFormat: Text.PlainText
                        color: search.settings.textColor
                        font.family: search.settings.textFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBody
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: modelData.tabLabel + " › " + modelData.entry.section
                        textFormat: Text.PlainText
                        color: search.settings.mutedTextColor
                        font.family: search.settings.textFamily
                        font.pixelSize: Tokens.textSmall
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: search.highlightedIndex = index
                    onClicked: search.resultActivated(modelData.entry)
                }
            }
        }
    }
}

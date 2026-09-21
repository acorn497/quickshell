import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: picker

    signal englishInputFocusChanged(bool focused)

    property bool open: false
    property color backgroundColor
    property color cardColor
    property color borderColor
    property color textColor
    property color mutedTextColor
    property color accentColor
    property string textFamily
    property string titleFamily
    property string currentPath: ""
    property bool gridMode: false
    property bool foldersOpen: false
    property bool collectionsOpen: false
    property string searchQuery: ""
    property string aspectFilter: "all"
    property int selectedIndex: 0
    property string selectionPath: ""
    property real wheelTravel: 0
    readonly property var sourceImages: WallpaperService.listModel().filter(entry => entry.type === "image")
    readonly property var images: sourceImages.filter(function(entry) {
        const query = picker.searchQuery.trim().toLowerCase();
        const matchesQuery = query.length === 0 || entry.name.toLowerCase().indexOf(query) >= 0 || entry.path.toLowerCase().indexOf(query) >= 0;
        const matchesAspect = picker.aspectFilter === "all" || WallpaperService.aspectFor(entry.path) === picker.aspectFilter;
        return matchesQuery && matchesAspect;
    })
    readonly property var folders: WallpaperService.entries.filter(entry => entry.type === "dir")
    readonly property var selectedEntry: images.length > 0 ? images[Math.min(selectedIndex, images.length - 1)] : null
    readonly property real cardWidth: Math.min(Tokens.wallpaperCardWidth, width * 0.52, height * 0.54)
    readonly property real cardHeight: cardWidth / Tokens.wallpaperCardAspect

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    visible: open
    color: "transparent"

    function select(index) {
        selectedIndex = Math.max(0, Math.min(images.length - 1, index));
        selectionPath = selectedEntry ? selectedEntry.path : "";
        grid.positionViewAtIndex(selectedIndex, GridView.Contain);
    }

    function applySelection() {
        if (!selectedEntry)
            return;
        WallpaperService.apply(selectedEntry.path);
        open = false;
    }

    function selectRandom() {
        if (images.length === 0)
            return;
        picker.select(Math.floor(Math.random() * images.length));
    }

    function selectTopMode(index) {
        if (index === 0) {
            WallpaperService.viewMode = "explore";
            WallpaperService.loadDir(WallpaperService.dir);
        } else if (index === 1) {
            WallpaperService.viewMode = "favorites";
        } else if (index === 2) {
            WallpaperService.viewMode = "recent";
        }
        keyboard.forceActiveFocus();
    }

    function animateShortcutHint(key) {
        if (key === "left")
            leftShortcut.press(-1, 0);
        else if (key === "right")
            rightShortcut.press(1, 0);
        else if (key === "enter")
            enterShortcut.press(0, 0);
        else if (key === "escape")
            escapeShortcut.press(0, 0);
    }

    function browse(path) {
        if (!path || path.charAt(0) !== "/")
            return;
        WallpaperService.viewMode = "explore";
        WallpaperService.loadDir(path);
        keyboard.forceActiveFocus();
    }

    onImagesChanged: {
        const index = images.findIndex(entry => entry.path === selectionPath);
        selectedIndex = index >= 0 ? index : Math.max(0, Math.min(selectedIndex, images.length - 1));
    }

    onOpenChanged: {
        if (open) {
            if (WallpaperService.favorites.length === 0)
                WallpaperService.viewMode = "explore";
            WallpaperService.loadDir(WallpaperService.dir);
            const index = images.findIndex(entry => entry.path === currentPath);
            selectedIndex = index >= 0 ? index : 0;
            selectionPath = selectedEntry ? selectedEntry.path : "";
            foldersOpen = false;
            collectionsOpen = false;
            wheelTravel = 0;
            keyboard.forceActiveFocus();
        } else {
            if (WallpaperService.viewMode === "recent" || WallpaperService.viewMode === "collections")
                WallpaperService.viewMode = "favorites";
            englishInputFocusChanged(false);
        }
    }

    // The full-screen surface handles outside clicks itself. A second focus
    // grab can be cleared while Settings releases its grab during handoff.

    Item {
        id: keyboard
        anchors.fill: parent
        focus: picker.open
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                picker.animateShortcutHint("escape");
                if (picker.foldersOpen) {
                    picker.foldersOpen = false;
                    keyboard.forceActiveFocus();
                } else {
                    picker.open = false;
                }
            } else if (event.key === Qt.Key_Left) {
                picker.animateShortcutHint("left");
                picker.select(picker.selectedIndex - 1);
            } else if (event.key === Qt.Key_Right) {
                picker.animateShortcutHint("right");
                picker.select(picker.selectedIndex + 1);
            } else if (event.key === Qt.Key_1) {
                picker.selectTopMode(0);
            } else if (event.key === Qt.Key_2) {
                picker.selectTopMode(1);
            } else if (event.key === Qt.Key_3) {
                picker.selectTopMode(2);
            } else if (picker.gridMode && event.key === Qt.Key_Up) {
                picker.select(picker.selectedIndex - Math.max(1, Math.round(grid.width / grid.cellWidth)));
            } else if (picker.gridMode && event.key === Qt.Key_Down) {
                picker.select(picker.selectedIndex + Math.max(1, Math.round(grid.width / grid.cellWidth)));
            } else if (event.key === Qt.Key_Home) {
                picker.select(0);
            } else if (event.key === Qt.Key_End) {
                picker.select(picker.images.length - 1);
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                picker.animateShortcutHint("enter");
                picker.applySelection();
            } else {
                return;
            }
            event.accepted = true;
        }

        MouseArea {
            anchors.fill: parent
            onClicked: picker.open = false
            onWheel: wheel => {
                const delta = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x;
                picker.wheelTravel += delta;
                if (Math.abs(picker.wheelTravel) >= Tokens.wallpaperWheelThreshold) {
                    picker.select(picker.selectedIndex + (picker.wheelTravel < 0 ? 1 : -1));
                    picker.wheelTravel = 0;
                }
                wheel.accepted = true;
            }
        }

        Rectangle {
            anchors.fill: parent
            color: picker.backgroundColor
            opacity: 0.16
        }

        Item {
            id: stage
            anchors.fill: parent
            opacity: picker.open ? 1 : 0
            scale: picker.open ? 1 : Tokens.scaleModalEnter
            Behavior on opacity { NumberAnimation { duration: Tokens.durModalEnter } }
            Behavior on scale {
                NumberAnimation {
                    duration: Tokens.durModalEnter
                    easing.type: Tokens.easeEmphasis
                    easing.overshoot: Tokens.overshootModal
                }
            }

            Column {
                id: heading
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(Tokens.space6, (parent.height - picker.cardHeight) * 0.18)
                spacing: Tokens.space2

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "WALLPAPERS"
                    color: picker.textColor
                    font.family: picker.titleFamily
                    font.pixelSize: Tokens.textHeading
                    font.letterSpacing: Tokens.space1
                    style: Text.Outline
                    styleColor: picker.backgroundColor
                }

                Rectangle {
                    width: toolbar.width + Tokens.padCard * 2
                    height: Tokens.controlLarge + Tokens.space2 * 2
                    radius: height / 2
                    color: picker.backgroundColor
                    border.color: picker.borderColor
                    border.width: Tokens.borderThin
                    MouseArea { anchors.fill: parent }

                    Row {
                        id: toolbar
                        anchors.centerIn: parent
                        spacing: Tokens.space1
                        DeckButton {
                            label: "1 Browse"
                            selected: WallpaperService.viewMode === "explore"
                            onClicked: picker.selectTopMode(0)
                        }
                        DeckButton {
                            label: "2 Favorites"
                            selected: WallpaperService.viewMode === "favorites"
                            onClicked: picker.selectTopMode(1)
                        }
                        DeckButton {
                            label: "3 Recent"
                            selected: WallpaperService.viewMode === "recent"
                            onClicked: picker.selectTopMode(2)
                        }
                        DeckButton {
                            label: "Collections"
                            selected: picker.collectionsOpen || WallpaperService.viewMode === "collections"
                            onClicked: {
                                picker.foldersOpen = false;
                                picker.collectionsOpen = !picker.collectionsOpen;
                                if (picker.collectionsOpen && WallpaperService.collectionNames().length > 0) {
                                    WallpaperService.viewMode = "collections";
                                    if (!WallpaperService.collectionName)
                                        WallpaperService.collectionName = WallpaperService.collectionNames()[0];
                                }
                            }
                        }
                        DeckButton { label: "Folder"; selected: picker.foldersOpen; onClicked: { picker.collectionsOpen = false; picker.foldersOpen = !picker.foldersOpen } }
                        DeckButton { label: picker.gridMode ? "Deck" : "Grid"; onClicked: picker.gridMode = !picker.gridMode }
                        DeckButton { label: "Random"; accessibleLabel: "Select a random wallpaper"; onClicked: picker.selectRandom() }
                        DeckButton { label: "×"; accessibleLabel: "Close wallpaper deck"; onClicked: picker.open = false }
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Tokens.space2
                    TextField {
                        id: searchInput
                        width: Math.min(picker.width - Tokens.space6 * 2, 360)
                        height: Tokens.controlLarge
                        placeholderText: "Search wallpapers…"
                        text: picker.searchQuery
                        color: picker.textColor
                        placeholderTextColor: picker.mutedTextColor
                        font.family: picker.textFamily
                        font.pixelSize: Tokens.textBody
                        selectByMouse: true
                        onTextChanged: picker.searchQuery = text
                        onActiveFocusChanged: picker.englishInputFocusChanged(activeFocus && picker.open)
                        background: Rectangle { radius: Tokens.radiusChip; color: picker.cardColor; border.color: picker.borderColor }
                    }
                    DeckButton { label: "All"; selected: picker.aspectFilter === "all"; onClicked: picker.aspectFilter = "all" }
                    DeckButton { label: "Wide"; selected: picker.aspectFilter === "landscape"; onClicked: picker.aspectFilter = "landscape" }
                    DeckButton { label: "Tall"; selected: picker.aspectFilter === "portrait"; onClicked: picker.aspectFilter = "portrait" }
                    DeckButton { label: "Square"; selected: picker.aspectFilter === "square"; onClicked: picker.aspectFilter = "square" }
                }
            }

            Rectangle {
                id: folderPanel
                z: 20
                visible: picker.foldersOpen
                anchors.horizontalCenter: parent.horizontalCenter
                y: heading.y + heading.height + Tokens.space3
                width: Math.min(parent.width - Tokens.space6 * 2, Tokens.wallpaperCardWidth + Tokens.space6 * 2)
                height: Tokens.wallpaperFolderHeight
                radius: Tokens.radiusPanel
                color: picker.backgroundColor
                border.color: picker.borderColor
                border.width: Tokens.borderThin
                MouseArea { anchors.fill: parent }

                Column {
                    anchors.fill: parent
                    anchors.margins: Tokens.padCard
                    spacing: Tokens.space2
                    Row {
                        width: parent.width
                        spacing: Tokens.space2
                        DeckButton { id: upButton; label: "↑"; accessibleLabel: "Parent folder"; onClicked: picker.browse(WallpaperService.parentDir(WallpaperService.dir)) }
                        TextField {
                            id: folderInput
                            width: parent.width - upButton.width - goButton.width - parent.spacing * 2
                            height: Tokens.controlLarge
                            text: WallpaperService.dir
                            color: picker.textColor
                            font.family: picker.textFamily
                            font.pixelSize: Tokens.textBody
                            selectByMouse: true
                            onActiveFocusChanged: picker.englishInputFocusChanged(activeFocus && picker.open)
                            onAccepted: picker.browse(text.trim())
                            background: Rectangle { radius: Tokens.radiusChip; color: picker.cardColor; border.color: picker.borderColor }
                        }
                        DeckButton { id: goButton; label: "Go"; onClicked: picker.browse(folderInput.text.trim()) }
                    }
                    ListView {
                        width: parent.width
                        height: Tokens.controlLarge
                        orientation: ListView.Horizontal
                        spacing: Tokens.space2
                        clip: true
                        model: picker.folders
                        delegate: DeckButton {
                            required property var modelData
                            label: modelData.name
                            onClicked: picker.browse(modelData.path)
                        }
                    }
                    Text {
                        width: parent.width
                        text: picker.folders.length ? "Choose a folder, or enter its full path above." : "No subfolders · enter a full path to browse elsewhere."
                        color: picker.mutedTextColor
                        font.family: picker.textFamily
                        font.pixelSize: Tokens.textCaption
                        elide: Text.ElideRight
                    }
                }
            }

            Rectangle {
                id: collectionsPanel
                z: 20
                visible: picker.collectionsOpen
                anchors.horizontalCenter: parent.horizontalCenter
                y: heading.y + heading.height + Tokens.space3
                width: Math.min(parent.width - Tokens.space6 * 2, Tokens.wallpaperCardWidth + Tokens.space6 * 2)
                height: Tokens.wallpaperFolderHeight
                radius: Tokens.radiusPanel
                color: picker.backgroundColor
                border.color: picker.borderColor
                border.width: Tokens.borderThin
                MouseArea { anchors.fill: parent }
                Column {
                    anchors.fill: parent
                    anchors.margins: Tokens.padCard
                    spacing: Tokens.space2
                    Row {
                        width: parent.width
                        spacing: Tokens.space2
                        TextField {
                            id: collectionInput
                            width: parent.width - createCollectionButton.width - parent.spacing
                            height: Tokens.controlLarge
                            placeholderText: "New collection name"
                            color: picker.textColor
                            placeholderTextColor: picker.mutedTextColor
                            font.family: picker.textFamily
                            font.pixelSize: Tokens.textBody
                            onAccepted: createCollectionButton.clicked()
                            background: Rectangle { radius: Tokens.radiusChip; color: picker.cardColor; border.color: picker.borderColor }
                        }
                        DeckButton {
                            id: createCollectionButton
                            label: "Create"
                            onClicked: {
                                if (WallpaperService.createCollection(collectionInput.text))
                                    collectionInput.text = "";
                                WallpaperService.viewMode = "collections";
                            }
                        }
                    }
                    ListView {
                        width: parent.width
                        height: Tokens.controlLarge
                        orientation: ListView.Horizontal
                        spacing: Tokens.space2
                        clip: true
                        model: WallpaperService.collectionNames()
                        delegate: DeckButton {
                            required property string modelData
                            label: modelData
                            selected: WallpaperService.collectionName === modelData
                            onClicked: {
                                WallpaperService.collectionName = modelData;
                                WallpaperService.viewMode = "collections";
                            }
                        }
                    }
                    Text {
                        width: parent.width
                        text: WallpaperService.collectionNames().length > 0 ? "Select a collection, then use the footer button to add the current wallpaper." : "Create a collection to group wallpapers by mood or project."
                        color: picker.mutedTextColor
                        font.family: picker.textFamily
                        font.pixelSize: Tokens.textCaption
                        elide: Text.ElideRight
                    }
                }
            }

            Item {
                id: deck
                visible: !picker.gridMode
                anchors.fill: parent

                Repeater {
                    model: picker.open ? picker.images : []
                    delegate: Loader {
                        id: slot
                        required property int index
                        required property var modelData
                        property real targetPosition: index - picker.selectedIndex
                        property real visualPosition: targetPosition
                        readonly property real visualDistance: Math.abs(visualPosition)
                        active: Math.abs(targetPosition) < 4 || visualDistance < 4
                        visible: active
                        width: picker.cardWidth
                        height: picker.cardHeight + Tokens.rowHeightCompact
                        x: (deck.width - width) / 2 + visualPosition * width * Tokens.wallpaperCardStep
                        y: deck.height - height - (footerPanel.height + Tokens.space5 + selectionInfo.anchors.bottomMargin + selectionInfo.height + Tokens.space2 + Tokens.wallpaperCardDrop * 3) + visualDistance * visualDistance * Tokens.wallpaperCardDrop - (visualDistance < 0.5 ? Tokens.wallpaperSelectedLift : 0)
                        rotation: visualPosition * Tokens.wallpaperCardAngle
                        scale: Math.max(0.5, 1 - visualDistance * Tokens.wallpaperCardShrink)
                        opacity: Math.max(0, 1 - Math.max(0, visualDistance - 2))
                        z: 10 - visualDistance
                        Behavior on visualPosition { NumberAnimation { duration: Tokens.durModalEnter; easing.type: Tokens.easeStandard } }
                        sourceComponent: PhotoCard {
                            entry: slot.modelData
                            selected: slot.index === picker.selectedIndex
                            onClicked: {
                                if (selected)
                                    picker.applySelection();
                                else
                                    picker.select(slot.index);
                            }
                        }
                    }
                }
            }

            GridView {
                id: grid
                visible: picker.gridMode
                anchors.horizontalCenter: parent.horizontalCenter
                y: heading.y + heading.height + Tokens.space5
                width: Math.min(parent.width - Tokens.space6 * 2, Tokens.wallpaperCardWidth * 2)
                height: Math.max(0, parent.height - y - Tokens.wallpaperDeckBottom)
                cellWidth: width / Math.max(1, Math.floor(width / Tokens.wallpaperThumbWidth))
                cellHeight: cellWidth / Tokens.wallpaperCardAspect + Tokens.rowHeightCompact
                clip: true
                model: picker.open && picker.gridMode ? picker.images : []
                delegate: Item {
                    required property var modelData
                    required property int index
                    width: grid.cellWidth
                    height: grid.cellHeight
                    PhotoCard {
                        anchors.fill: parent
                        anchors.margins: Tokens.space2
                        entry: parent.modelData
                        selected: parent.index === picker.selectedIndex
                        onClicked: picker.select(parent.index)
                    }
                }
                ScrollBar.vertical: ScrollBar {}
            }

            Rectangle {
                visible: picker.images.length === 0
                anchors.centerIn: parent
                width: Math.min(parent.width - Tokens.space6 * 2, Tokens.wallpaperCardWidth)
                height: Tokens.rowHeight * 2
                color: picker.backgroundColor
                radius: Tokens.radiusPanel
                border.color: picker.borderColor
                MouseArea { anchors.fill: parent; onClicked: picker.foldersOpen = true }
                Text {
                    anchors.fill: parent
                    anchors.margins: Tokens.padCard
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: WallpaperService.viewMode === "favorites" ? "No favorites yet.\nBrowse and star a wallpaper to keep it here." : "No images in this folder.\nOpen Folder to choose another collection."
                    color: picker.textColor
                    font.family: picker.textFamily
                    font.pixelSize: Tokens.textBodyLarge
                    wrapMode: Text.WordWrap
                }
            }

            Rectangle {
                id: selectionInfo
                visible: picker.selectedEntry !== null
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: footerPanel.top
                anchors.bottomMargin: Tokens.space2
                width: Math.min(parent.width - Tokens.space6 * 2, Tokens.wallpaperInfoWidth)
                height: infoColumn.implicitHeight + Tokens.space3 * 2
                radius: Tokens.radiusPanel
                color: picker.backgroundColor
                border.color: picker.borderColor
                border.width: Tokens.borderThin
                MouseArea { anchors.fill: parent }

                Column {
                    id: infoColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Tokens.space3
                    spacing: Tokens.space1

                    Text {
                        width: parent.width
                        text: picker.selectedEntry ? picker.selectedEntry.name : ""
                        color: picker.textColor
                        font.family: picker.titleFamily
                        font.pixelSize: Tokens.textBodyLarge
                        font.bold: true
                        elide: Text.ElideMiddle
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Image {
                        id: selectedInfoImage
                        visible: false
                        source: picker.selectedEntry ? WallpaperService.fileUrl(picker.selectedEntry.path) : ""
                        asynchronous: true
                        onStatusChanged: if (status === Image.Ready && picker.selectedEntry) WallpaperService.setDimension(picker.selectedEntry.path, sourceSize.width, sourceSize.height)
                    }
                    Text {
                        width: parent.width
                        text: picker.selectedEntry ? WallpaperService.metaText(picker.selectedEntry, selectedInfoImage.sourceSize.width, selectedInfoImage.sourceSize.height) + (WallpaperService.aspectFor(picker.selectedEntry.path) !== "unknown" ? " · " + WallpaperService.aspectFor(picker.selectedEntry.path) : "") : ""
                        color: picker.mutedTextColor
                        font.family: picker.textFamily
                        font.pixelSize: Tokens.textCaption
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Text {
                        width: parent.width
                        text: picker.selectedEntry ? picker.selectedEntry.path : ""
                        color: picker.mutedTextColor
                        font.family: picker.textFamily
                        font.pixelSize: Tokens.textCaption
                        elide: Text.ElideMiddle
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }

            Rectangle {
                id: footerPanel
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.space5
                width: footer.width + Tokens.padCard * 2
                height: Tokens.controlLarge + Tokens.space2 * 2
                radius: height / 2
                color: picker.backgroundColor
                border.color: picker.borderColor
                MouseArea { anchors.fill: parent }
                Row {
                    id: footer
                    anchors.centerIn: parent
                    spacing: Tokens.space2
                    DeckButton { label: "‹"; accessibleLabel: "Previous wallpaper"; enabled: picker.selectedIndex > 0; onClicked: picker.select(picker.selectedIndex - 1) }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: picker.images.length ? (picker.selectedIndex + 1) + " / " + picker.images.length : "0 / 0"
                        color: picker.mutedTextColor
                        font.family: picker.textFamily
                        font.pixelSize: Tokens.textSmall
                    }
                    DeckButton { label: "›"; accessibleLabel: "Next wallpaper"; enabled: picker.selectedIndex < picker.images.length - 1; onClicked: picker.select(picker.selectedIndex + 1) }
                    DeckButton {
                        label: picker.selectedEntry && WallpaperService.isFavorite(picker.selectedEntry.path) ? "★" : "☆"
                        accessibleLabel: "Toggle favorite"
                        enabled: picker.selectedEntry !== null
                        onClicked: WallpaperService.toggleFavorite(picker.selectedEntry.path)
                    }
                    DeckButton {
                        label: picker.selectedEntry && WallpaperService.inCollection(WallpaperService.collectionName, picker.selectedEntry.path) ? "Remove" : "Collect"
                        accessibleLabel: "Toggle wallpaper collection"
                        enabled: picker.selectedEntry !== null && WallpaperService.collectionNames().length > 0
                        onClicked: WallpaperService.toggleCollectionPath(WallpaperService.collectionName, picker.selectedEntry.path)
                    }
                    DeckButton {
                        label: "Undo"
                        accessibleLabel: "Restore previous wallpaper"
                        enabled: WallpaperService.previousPath().length > 0
                        onClicked: {
                            WallpaperService.apply(WallpaperService.previousPath());
                            picker.open = false;
                        }
                    }
                    DeckButton {
                        label: picker.selectedEntry && picker.selectedEntry.path === picker.currentPath ? "Applied" : "Apply ↵"
                        selected: true
                        enabled: picker.selectedEntry !== null
                        onClicked: picker.applySelection()
                    }
                }
            }

            Row {
                id: shortcutHint

                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Tokens.space4
                spacing: Tokens.space2

                Row {
                    spacing: Tokens.space1

                    ShortcutHintKey {
                        id: leftShortcut

                        text: "←"
                        hintColor: picker.mutedTextColor
                        hintFontFamily: picker.textFamily
                        hintOutlineColor: picker.backgroundColor
                    }

                    ShortcutHintKey {
                        id: rightShortcut

                        text: "→"
                        hintColor: picker.mutedTextColor
                        hintFontFamily: picker.textFamily
                        hintOutlineColor: picker.backgroundColor
                    }

                    Text {
                        text: "browse"
                        color: picker.mutedTextColor
                        font.family: picker.textFamily
                        font.pixelSize: Tokens.textCaption
                        style: Text.Outline
                        styleColor: picker.backgroundColor
                    }
                }

                Text {
                    text: "·"
                    color: picker.mutedTextColor
                    font.family: picker.textFamily
                    font.pixelSize: Tokens.textCaption
                    style: Text.Outline
                    styleColor: picker.backgroundColor
                }

                Row {
                    spacing: Tokens.space1

                    ShortcutHintKey {
                        id: enterShortcut

                        text: "Enter"
                        hintColor: picker.mutedTextColor
                        hintFontFamily: picker.textFamily
                        hintOutlineColor: picker.backgroundColor
                    }

                    Text {
                        text: "apply"
                        color: picker.mutedTextColor
                        font.family: picker.textFamily
                        font.pixelSize: Tokens.textCaption
                        style: Text.Outline
                        styleColor: picker.backgroundColor
                    }
                }

                Text {
                    text: "·"
                    color: picker.mutedTextColor
                    font.family: picker.textFamily
                    font.pixelSize: Tokens.textCaption
                    style: Text.Outline
                    styleColor: picker.backgroundColor
                }

                Row {
                    spacing: Tokens.space1

                    ShortcutHintKey {
                        id: escapeShortcut

                        text: "Esc"
                        hintColor: picker.mutedTextColor
                        hintFontFamily: picker.textFamily
                        hintOutlineColor: picker.backgroundColor
                    }

                    Text {
                        text: "close"
                        color: picker.mutedTextColor
                        font.family: picker.textFamily
                        font.pixelSize: Tokens.textCaption
                        style: Text.Outline
                        styleColor: picker.backgroundColor
                    }
                }
            }
        }
    }

    component DeckButton: Rectangle {
        id: button
        property string label
        property string accessibleLabel: label
        property bool selected: false
        signal clicked()
        implicitWidth: buttonText.implicitWidth + Tokens.space3 * 2
        implicitHeight: Tokens.controlLarge
        width: implicitWidth
        height: implicitHeight
        radius: height / 2
        color: selected || buttonMouse.containsMouse ? picker.cardColor : "transparent"
        border.color: selected ? picker.accentColor : "transparent"
        border.width: Tokens.borderThin
        opacity: enabled ? 1 : 0.4
        Accessible.role: Accessible.Button
        Accessible.name: accessibleLabel
        Accessible.onPressAction: if (enabled) clicked()
        Text {
            id: buttonText
            anchors.centerIn: parent
            text: button.label
            color: picker.textColor
            font.family: picker.textFamily
            font.pixelSize: Tokens.textBody
        }
        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    component PhotoCard: Rectangle {
        id: photo
        property var entry
        property bool selected: false
        signal clicked()
        radius: Tokens.radiusCard
        color: picker.backgroundColor
        border.color: selected ? picker.accentColor : picker.borderColor
        border.width: selected ? Tokens.borderThick : Tokens.borderThin

        Rectangle {
            visible: photo.selected
            anchors.fill: parent
            anchors.margins: -Tokens.space2
            radius: photo.radius + Tokens.space2
            color: "transparent"
            border.color: picker.accentColor
            border.width: Tokens.borderThin
            opacity: 0.32
        }

        Item {
            anchors.fill: parent
            anchors.margins: Tokens.space1
            anchors.bottomMargin: Tokens.rowHeightCompact
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle { width: preview.width; height: preview.height; radius: Tokens.radiusTile }
            }
            Image {
                id: preview
                anchors.fill: parent
                source: WallpaperService.fileUrl(photo.entry.path)
                asynchronous: true
                sourceSize.width: Math.round(picker.cardWidth * (picker.screen ? picker.screen.devicePixelRatio : 1))
                fillMode: Image.PreserveAspectCrop
                onStatusChanged: if (status === Image.Ready && photo.entry) WallpaperService.setDimension(photo.entry.path, sourceSize.width, sourceSize.height)
                Text {
                    anchors.centerIn: parent
                    visible: preview.status === Image.Error || preview.status === Image.Loading
                    text: preview.status === Image.Error ? "Image unavailable" : "Loading…"
                    color: picker.mutedTextColor
                    font.family: picker.textFamily
                    font.pixelSize: Tokens.textSmall
                }
            }
        }
        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
            text: (photo.entry.path === picker.currentPath ? "●  " : "") + photo.entry.name
            elide: Text.ElideMiddle
            color: picker.textColor
            font.family: picker.textFamily
            font.pixelSize: Tokens.textBody
        }
        Rectangle {
            visible: photo.entry && WallpaperService.isFavorite(photo.entry.path)
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Tokens.space3
            width: favoriteMark.implicitWidth + Tokens.space2 * 2
            height: Tokens.controlSmall
            radius: height / 2
            color: picker.backgroundColor
            border.color: picker.borderColor
            Text {
                id: favoriteMark
                anchors.centerIn: parent
                text: "★"
                color: picker.accentColor
                font.family: picker.textFamily
                font.pixelSize: Tokens.textSmall
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: photo.clicked()
        }
    }
}

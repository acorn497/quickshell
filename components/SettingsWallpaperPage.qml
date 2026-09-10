import QtQuick
import Qt5Compat.GraphicalEffects

Column {
    id: wallpaperPage

    property var settings

    spacing: Tokens.space3

    Rectangle {
        width: parent.width
        height: Tokens.rowHeight
        radius: Tokens.radiusCard
        color: openPickerMouse.containsMouse ? wallpaperPage.settings.backgroundColorAlt : wallpaperPage.settings.cardColor
        border.width: Tokens.borderThin
        border.color: wallpaperPage.settings.softBorderColor

        Text {
            anchors.centerIn: parent
            text: "Open wallpaper deck  ↗"
            color: wallpaperPage.settings.textColor
            font.family: wallpaperPage.settings.textFamily
            font.pixelSize: Tokens.textBodyLarge
        }

        MouseArea {
            id: openPickerMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: wallpaperPage.settings.wallpaperPickerRequested()
        }
    }

    SectionLabel {
        text: WallpaperService.viewMode === "favorites" ? "FAVORITES" : "BROWSE"
        textColor: wallpaperPage.settings.textColor
        textFamily: wallpaperPage.settings.textFamily
    }

    SettingsCard {
        fillColor: wallpaperPage.settings.cardColor
        strokeColor: wallpaperPage.settings.softBorderColor
        strokeWidth: Tokens.borderThin
        width: parent.width
        // Fixed rather than filling the parent: a Settings page is sized by
        // its content inside a ScrollView, so the browser has to declare how
        // much room its list gets instead of inheriting a panel's height.
        height: 460
        clip: true

        Row {
            id: wallpaperTabs

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padCard
            height: Tokens.controlMedium
            spacing: Tokens.space2

            WallpaperTabButton {
                width: (wallpaperTabs.width - wallpaperTabs.spacing) / 2
                settings: wallpaperPage.settings
                label: "Favorites"
                selected: WallpaperService.viewMode === "favorites"
                onClicked: WallpaperService.viewMode = "favorites"
            }

            WallpaperTabButton {
                width: (wallpaperTabs.width - wallpaperTabs.spacing) / 2
                settings: wallpaperPage.settings
                label: "Explore"
                selected: WallpaperService.viewMode === "explore"
                onClicked: {
                    WallpaperService.viewMode = "explore";
                    WallpaperService.loadDir(WallpaperService.dir);
                }
            }
        }

        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: wallpaperTabs.bottom
            anchors.bottom: parent.bottom
            anchors.leftMargin: Tokens.padCard
            anchors.rightMargin: Tokens.padCard
            anchors.topMargin: Tokens.space3
            anchors.bottomMargin: Tokens.padCard
            clip: true

            ListView {
                id: wallpaperList

                anchors.fill: parent
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: WallpaperService.listModel()
                spacing: Tokens.space2
                cacheBuffer: 420
                reuseItems: true

                header: Item {
                    width: wallpaperList.width
                    height: WallpaperService.viewMode === "explore" && WallpaperService.dir !== WallpaperService.rootDir ? Tokens.rowHeightCompact + Tokens.space2 : 0

                    Rectangle {
                        width: parent.width
                        height: WallpaperService.viewMode === "explore" && WallpaperService.dir !== WallpaperService.rootDir ? Tokens.rowHeightCompact : 0
                        visible: WallpaperService.viewMode === "explore" && WallpaperService.dir !== WallpaperService.rootDir
                        radius: Tokens.radiusRow
                        color: parentDirMouse.pressed ? settings.backgroundColorAlt : parentDirMouse.containsMouse ? settings.mutedCardColor : settings.cardColor
                        border.color: parentDirMouse.containsMouse ? settings.borderColor : settings.softBorderColor
                        border.width: Tokens.borderThin
                        clip: true

                        Rectangle {
                            width: Tokens.tileSmall
                            height: Tokens.tileSmall
                            anchors.left: parent.left
                            anchors.leftMargin: Tokens.padRow
                            anchors.verticalCenter: parent.verticalCenter
                            radius: Tokens.radiusTile
                            color: settings.activeFillColor

                            SvgIcon {
                                anchors.centerIn: parent
                                iconName: "folder-up"
                                iconSize: Tokens.iconMedium
                                opacity: 0.86
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Tokens.padRow * 2 + Tokens.tileSmall
                            anchors.rightMargin: Tokens.padCard
                            text: "Parent folder"
                            color: settings.textColor
                            font.family: settings.textFamily
                            font.pixelSize: Tokens.textBody
                            font.weight: Tokens.weightEmphasis
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignLeft
                        }

                        MouseArea {
                            id: parentDirMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WallpaperService.loadDir(WallpaperService.parentDir(WallpaperService.dir))
                        }
                    }
                }

                delegate: Rectangle {
                    id: wallpaperEntry

                    required property var modelData
                    property bool folderEntry: modelData.type === "dir"
                    property var previewPalette: WallpaperService.paletteFor(modelData.path)

                    width: wallpaperList.width
                    height: folderEntry ? Tokens.rowHeightCompact : 178
                    radius: Tokens.radiusCard
                    color: folderEntry ? entryMouse.pressed ? settings.backgroundColorAlt : entryMouse.containsMouse ? settings.mutedCardColor : settings.cardColor : "transparent"
                    border.color: folderEntry && entryMouse.containsMouse ? settings.borderColor : settings.softBorderColor
                    border.width: folderEntry ? 1 : 0
                    clip: true

                    Item {
                        id: wallpaperPreviewClip

                        anchors.fill: parent
                        visible: !wallpaperEntry.folderEntry

                        Image {
                            id: wallpaperPreviewImage

                            anchors.fill: parent
                            source: wallpaperPreviewClip.visible ? WallpaperService.fileUrl(wallpaperEntry.modelData.path) : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            visible: false
                            onStatusChanged: {
                                if (status === Image.Ready && !wallpaperEntry.folderEntry)
                                    WallpaperService.queuePalette(wallpaperEntry.modelData.path);
                            }
                        }

                        Rectangle {
                            id: wallpaperPreviewMask

                            anchors.fill: parent
                            radius: wallpaperEntry.radius
                            visible: false
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: wallpaperEntry.radius
                            color: settings.mutedCardColor
                        }

                        OpacityMask {
                            anchors.fill: parent
                            source: wallpaperPreviewImage
                            maskSource: wallpaperPreviewMask
                            cached: false
                        }
                    }

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 36
                        spacing: 5
                        visible: !parent.folderEntry && wallpaperEntry.previewPalette.accent !== undefined

                        Repeater {
                            model: [
                                wallpaperEntry.previewPalette.accent || settings.accentColor,
                                wallpaperEntry.previewPalette.secondary || settings.accentAltColor,
                                wallpaperEntry.previewPalette.tertiary || settings.accentColor,
                                wallpaperEntry.previewPalette.neutral || settings.mutedCardColor
                            ]

                            Rectangle {
                                required property var modelData

                                width: 22
                                height: 14
                                radius: 5
                                color: modelData
                                border.color: settings.softBorderColor
                                border.width: Tokens.borderThin
                            }
                        }
                    }

                    Rectangle {
                        width: Tokens.tileSmall
                        height: Tokens.tileSmall
                        anchors.left: parent.left
                        anchors.leftMargin: Tokens.padRow
                        anchors.verticalCenter: parent.verticalCenter
                        radius: Tokens.radiusTile
                        visible: parent.folderEntry
                        color: settings.activeFillColor

                        SvgIcon {
                            anchors.centerIn: parent
                            iconName: "folder"
                            iconSize: Tokens.iconMedium
                            opacity: 0.86
                        }
                    }

                    Text {
                        id: wallpaperMeta

                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.padCard
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Tokens.padPanel
                        visible: !parent.folderEntry
                        text: WallpaperService.metaText(wallpaperEntry.modelData, wallpaperPreviewImage.sourceSize.width, wallpaperPreviewImage.sourceSize.height)
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightEmphasis
                        horizontalAlignment: Text.AlignRight
                    }

                    Rectangle {
                        id: favoriteButton

                        z: 4
                        width: Tokens.controlMedium
                        height: Tokens.controlMedium
                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.padRow
                        anchors.top: parent.top
                        anchors.topMargin: Tokens.padRow
                        visible: !parent.folderEntry
                        radius: Tokens.radiusTile
                        color: "transparent"
                        border.width: 0

                        SvgIcon {
                            anchors.centerIn: parent
                            iconName: WallpaperService.isFavorite(wallpaperEntry.modelData.path) ? "star-filled" : "star"
                            iconSize: 24
                        }

                        MinimalTooltip {
                            parent: favoriteButton
                            visible: favoriteMouse.containsMouse
                            text: WallpaperService.isFavorite(wallpaperEntry.modelData.path) ? "Unfavorite" : "Favorite"
                            direction: "left"
                            backgroundColor: settings.backgroundColor
                            borderColor: settings.borderColor
                            textColor: settings.textColor
                            textFamily: settings.textFamily
                        }

                        MouseArea {
                            id: favoriteMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(mouse) {
                                WallpaperService.toggleFavorite(wallpaperEntry.modelData.path);
                                mouse.accepted = true;
                            }
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.folderEntry ? undefined : parent.bottom
                        anchors.verticalCenter: parent.folderEntry ? parent.verticalCenter : undefined
                        anchors.leftMargin: parent.folderEntry ? Tokens.padRow * 2 + Tokens.tileSmall : Tokens.padCard
                        anchors.right: parent.folderEntry ? parent.right : wallpaperMeta.left
                        anchors.rightMargin: parent.folderEntry ? Tokens.padCard : Tokens.padRow
                        anchors.bottomMargin: parent.folderEntry ? 0 : Tokens.padPanel
                        text: wallpaperEntry.modelData.name
                        color: settings.textColor
                        font.family: settings.textFamily
                        font.pixelSize: Tokens.textBody
                        font.weight: Tokens.weightEmphasis
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignLeft
                    }

                    MouseArea {
                        id: entryMouse

                        z: 1
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (wallpaperEntry.modelData.type === "dir")
                                WallpaperService.loadDir(wallpaperEntry.modelData.path);
                            else
                                WallpaperService.apply(wallpaperEntry.modelData.path);
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 44
                visible: WallpaperService.listModel().length === 0
                text: WallpaperService.viewMode === "favorites" ? "No favorite wallpapers" : "No wallpapers found"
                color: settings.mutedTextColor
                font.family: settings.textFamily
                font.pixelSize: Tokens.textBody
                font.weight: Tokens.weightBody
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
            }

        }
    }

    component WallpaperTabButton: Rectangle {
        id: wallpaperTabButton

        property var settings
        property string label: ""
        property bool selected: false

        signal clicked()

        height: Tokens.controlMedium
        radius: Tokens.radiusTile
        color: selected ? settings.activeFillColor : tabMouse.pressed ? settings.backgroundColorAlt : tabMouse.containsMouse ? settings.cardColor : settings.mutedCardColor
        border.color: selected || tabMouse.containsMouse ? settings.borderColor : settings.softBorderColor
        border.width: Tokens.borderThin

        Text {
            id: tabLabel

            anchors.fill: parent
            anchors.leftMargin: Tokens.padRow
            anchors.rightMargin: Tokens.padRow
            text: wallpaperTabButton.label
            color: wallpaperTabButton.selected ? settings.textColor : settings.mutedTextColor
            font.family: settings.textFamily
            font.pixelSize: Tokens.textSmall
            font.weight: Tokens.weightEmphasis
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        MouseArea {
            id: tabMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: wallpaperTabButton.clicked()
        }
    }
}

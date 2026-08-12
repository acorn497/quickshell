import QtQuick
import Qt5Compat.GraphicalEffects
import ".."

Column {
    id: wallpaperPage

    property var panel
    spacing: Tokens.space3

    // Same vertical metrics as SidePanelPageHeader-based pages: back button,
    // gap, then an 82px header band, so the card below starts at
    // Tokens.pageContentTop just like Activity/Volume/Notifications.
    Item {
        width: parent.width
        height: Tokens.backButtonHeight + Tokens.space3 + Tokens.pageHeaderHeight

        SidePanelBackButton {
            id: wallpaperBackButton

            panel: wallpaperPage.panel
            width: Tokens.backButtonWidth
            anchors.left: parent.left
            anchors.top: parent.top
            onClicked: panel.closeLaunchPage()
        }

        Column {
            id: wallpaperTitleBlock

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: wallpaperBackButton.bottom
            anchors.topMargin: Tokens.space3 + Math.max(0, Math.round((Tokens.pageHeaderHeight - height) / 2))
            spacing: Tokens.space0

            Text {
                width: parent.width
                text: "Wallpapers"
                color: panel.textColor
                font.family: panel.titleFamily
                font.pixelSize: Tokens.textHeading
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: panel.wallpaperViewMode === "favorites" ? panel.favoriteWallpapers.length + " favorite wallpapers" : panel.wallpaperFolderLabel()
                color: panel.mutedTextColor
                font.family: panel.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightBody
                elide: Text.ElideRight
            }
        }
    }

    SidePanelCard {
        panel: wallpaperPage.panel
        width: parent.width
        height: parent.height - Tokens.pageContentTop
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
                panel: wallpaperPage.panel
                label: "Favorites"
                selected: panel.wallpaperViewMode === "favorites"
                onClicked: panel.wallpaperViewMode = "favorites"
            }

            WallpaperTabButton {
                width: (wallpaperTabs.width - wallpaperTabs.spacing) / 2
                panel: wallpaperPage.panel
                label: "Explore"
                selected: panel.wallpaperViewMode === "explore"
                onClicked: {
                    panel.wallpaperViewMode = "explore";
                    panel.loadWallpaperDir(panel.wallpaperDir);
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
                model: panel.wallpaperListModel()
                spacing: Tokens.space2
                cacheBuffer: 420
                reuseItems: true

                header: Item {
                    width: wallpaperList.width
                    height: panel.wallpaperViewMode === "explore" && panel.wallpaperDir !== panel.wallpaperRoot ? Tokens.rowHeightCompact + Tokens.space2 : 0

                    Rectangle {
                        width: parent.width
                        height: panel.wallpaperViewMode === "explore" && panel.wallpaperDir !== panel.wallpaperRoot ? Tokens.rowHeightCompact : 0
                        visible: panel.wallpaperViewMode === "explore" && panel.wallpaperDir !== panel.wallpaperRoot
                        radius: Tokens.radiusRow
                        color: parentDirMouse.pressed ? panel.panelBackgroundAltColor : parentDirMouse.containsMouse ? panel.panelMutedCardColor : panel.panelCardColor
                        border.color: parentDirMouse.containsMouse ? panel.panelActiveBorderColor : panel.softBorderColor
                        border.width: Tokens.borderThin
                        clip: true

                        Rectangle {
                            width: Tokens.tileSmall
                            height: Tokens.tileSmall
                            anchors.left: parent.left
                            anchors.leftMargin: Tokens.padRow
                            anchors.verticalCenter: parent.verticalCenter
                            radius: Tokens.radiusTile
                            color: panel.panelActiveFillColor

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
                            color: panel.textColor
                            font.family: panel.textFamily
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
                            onClicked: panel.loadWallpaperDir(panel.parentDir(panel.wallpaperDir))
                        }
                    }
                }

                delegate: Rectangle {
                    id: wallpaperEntry

                    required property var modelData
                    property bool folderEntry: modelData.type === "dir"
                    property var previewPalette: panel.wallpaperPalette(modelData.path)

                    width: wallpaperList.width
                    height: folderEntry ? Tokens.rowHeightCompact : 178
                    radius: Tokens.radiusCard
                    color: folderEntry ? entryMouse.pressed ? panel.panelBackgroundAltColor : entryMouse.containsMouse ? panel.panelMutedCardColor : panel.panelCardColor : "transparent"
                    border.color: folderEntry && entryMouse.containsMouse ? panel.panelActiveBorderColor : panel.softBorderColor
                    border.width: folderEntry ? 1 : 0
                    clip: true

                    Item {
                        id: wallpaperPreviewClip

                        anchors.fill: parent
                        visible: !wallpaperEntry.folderEntry

                        Image {
                            id: wallpaperPreviewImage

                            anchors.fill: parent
                            source: wallpaperPreviewClip.visible ? panel.fileUrl(wallpaperEntry.modelData.path) : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            visible: false
                            onStatusChanged: {
                                if (status === Image.Ready && !wallpaperEntry.folderEntry)
                                    panel.queueWallpaperPalette(wallpaperEntry.modelData.path);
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
                            color: panel.panelMutedCardColor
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
                                wallpaperEntry.previewPalette.accent || panel.accentColor,
                                wallpaperEntry.previewPalette.secondary || panel.accentAltColor,
                                wallpaperEntry.previewPalette.tertiary || panel.accentColor,
                                wallpaperEntry.previewPalette.neutral || panel.panelMutedCardColor
                            ]

                            Rectangle {
                                required property var modelData

                                width: 22
                                height: 14
                                radius: 5
                                color: modelData
                                border.color: panel.softBorderColor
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
                        color: panel.panelActiveFillColor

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
                        text: panel.wallpaperMetaText(wallpaperEntry.modelData, wallpaperPreviewImage.sourceSize.width, wallpaperPreviewImage.sourceSize.height)
                        color: panel.mutedTextColor
                        font.family: panel.textFamily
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
                            iconName: panel.isFavoriteWallpaper(wallpaperEntry.modelData.path) ? "star-filled" : "star"
                            iconSize: 24
                        }

                        MinimalTooltip {
                            parent: favoriteButton
                            visible: favoriteMouse.containsMouse
                            text: panel.isFavoriteWallpaper(wallpaperEntry.modelData.path) ? "Unfavorite" : "Favorite"
                            direction: "left"
                            backgroundColor: panel.panelBackgroundColor
                            borderColor: panel.borderColor
                            textColor: panel.textColor
                            textFamily: panel.textFamily
                        }

                        MouseArea {
                            id: favoriteMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(mouse) {
                                panel.toggleFavoriteWallpaper(wallpaperEntry.modelData.path);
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
                        color: panel.textColor
                        font.family: panel.textFamily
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
                                panel.loadWallpaperDir(wallpaperEntry.modelData.path);
                            else
                                panel.selectWallpaper(wallpaperEntry.modelData.path);
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 44
                visible: panel.wallpaperListModel().length === 0
                text: panel.wallpaperViewMode === "favorites" ? "No favorite wallpapers" : "No wallpapers found"
                color: panel.mutedTextColor
                font.family: panel.textFamily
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

        property var panel
        property string label: ""
        property bool selected: false

        signal clicked()

        height: Tokens.controlMedium
        radius: Tokens.radiusTile
        color: selected ? panel.panelActiveFillColor : tabMouse.pressed ? panel.panelBackgroundAltColor : tabMouse.containsMouse ? panel.panelCardColor : panel.panelMutedCardColor
        border.color: selected || tabMouse.containsMouse ? panel.panelActiveBorderColor : panel.softBorderColor
        border.width: Tokens.borderThin

        Text {
            id: tabLabel

            anchors.fill: parent
            anchors.leftMargin: Tokens.padRow
            anchors.rightMargin: Tokens.padRow
            text: wallpaperTabButton.label
            color: wallpaperTabButton.selected ? panel.textColor : panel.mutedTextColor
            font.family: panel.textFamily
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

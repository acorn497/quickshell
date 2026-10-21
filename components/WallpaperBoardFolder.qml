import QtQuick
import QtQuick.Effects

// One folder in the board's drawer: a manila folder with its first prints peeking out, the photo
// count on the tab and the name on a label. Opening it lifts the prints out; the board then lays
// them out on the contact sheet. Same interface the board used for its old photo stacks
// (enter / absorb / open / pageText).
Item {
    id: root

    property var thumbs: []
    property int count: 0
    property string label: ""
    property string iconName: "folder"
    property bool open: false
    property bool focused: false
    property string pageText: ""
    property color accentColor: "#8FEA63"
    property color textColor: "#F2F5F7"
    property string fontFamily: ""

    signal clicked()

    readonly property int bodyTop: Tokens.wallpaperBoardFolderTabHeight
    readonly property int photoWidth: Tokens.wallpaperBoardFolderPhotoWidth
    readonly property int photoHeight: Math.round(photoWidth * 9 / 16)
    readonly property int frontTop: bodyTop + Tokens.wallpaperBoardFolderFrontTop
    readonly property color manilaBack: "#B8955A"
    readonly property color manilaFront: "#DDBE84"
    readonly property color manilaEdge: "#F0DAAA"

    width: Tokens.wallpaperBoardFolderWidth
    height: Tokens.wallpaperBoardFolderHeight
    transformOrigin: Item.Bottom

    property real enterY: 0
    property real enterAlpha: 1
    property real absorbScale: 1
    // Prints rise out of an open folder and the front flap tips forward.
    property real openT: open ? 1 : 0
    Behavior on openT { NumberAnimation { duration: Tokens.durModalEnter; easing.type: Easing.OutCubic } }
    property real hoverT: pointer.containsMouse ? 1 : 0
    Behavior on hoverT { NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }

    scale: absorbScale

    function enter(delayMs) {
        enterAnim.stop();
        enterY = 80;
        enterAlpha = 0;
        enterAnim.delayMs = Math.max(0, delayMs);
        enterAnim.start();
    }

    function absorb() {
        absorbAnim.restart();
    }

    SequentialAnimation {
        id: enterAnim
        property int delayMs: 0
        PauseAnimation { duration: enterAnim.delayMs }
        ParallelAnimation {
            NumberAnimation { target: root; property: "enterY"; to: 0; duration: Tokens.wallpaperBoardDropDuration; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "enterAlpha"; to: 1; duration: Tokens.wallpaperBoardDropDuration; easing.type: Easing.OutCubic }
        }
    }

    NumberAnimation {
        id: absorbAnim
        target: root
        property: "absorbScale"
        from: 1.06
        to: 1
        duration: Tokens.durFast
        easing.type: Easing.OutCubic
    }

    Item {
        id: body
        anchors.fill: parent
        opacity: root.enterAlpha
        transform: Translate { y: root.enterY }

        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#B3000000"; shadowBlur: 0.5; shadowVerticalOffset: 6 }

        // Back panel with the tab.
        Rectangle {
            x: Tokens.space2
            width: Math.max(44, tabRow.implicitWidth + Tokens.space2 * 2)
            height: root.bodyTop + 6
            radius: 5
            color: root.open || root.focused ? root.accentColor : root.manilaBack

            Row {
                id: tabRow
                x: Tokens.space2
                height: root.bodyTop
                spacing: Tokens.space1
                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: root.iconName
                    iconSize: Tokens.iconSmall - 2
                    iconColor: "#3B2F1B"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(root.count)
                    color: "#3B2F1B"
                    font.family: root.fontFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightTitle
                }
            }
        }
        Rectangle {
            y: root.bodyTop
            width: parent.width
            height: parent.height - root.bodyTop
            radius: 5
            color: root.manilaBack
        }

        // Prints inside: the second one sits a little askew behind the first.
        Repeater {
            model: Math.min(2, root.thumbs ? root.thumbs.length : 0)
            delegate: Rectangle {
                required property int index
                width: root.photoWidth + 6
                height: root.photoHeight + 6
                x: (root.width - width) / 2 + (index === 1 ? 6 : 0)
                y: root.bodyTop + 6 - (index === 0 ? 1 : 0.4) * (root.openT * 26 + root.hoverT * 6)
                rotation: index === 1 ? 3 : -1
                z: 2 - index
                radius: 2
                color: "#F4F1EA"
                Image {
                    anchors.fill: parent
                    anchors.margins: 3
                    source: root.thumbs[index]
                    sourceSize: Qt.size(root.photoWidth * 2, root.photoHeight * 2)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
        }

        // Front panel: tips forward a little when open.
        Item {
            id: front
            y: root.frontTop
            width: parent.width
            height: parent.height - root.frontTop
            z: 3
            transform: Rotation {
                origin.x: front.width / 2
                origin.y: front.height
                axis { x: 1; y: 0; z: 0 }
                angle: -18 * root.openT
            }

            Rectangle {
                anchors.fill: parent
                radius: 5
                gradient: Gradient {
                    GradientStop { position: 0; color: root.manilaEdge }
                    GradientStop { position: 0.12; color: root.manilaFront }
                    GradientStop { position: 1; color: Qt.darker(root.manilaFront, 1.08) }
                }
            }

            // Name label, with the page range while the folder is open.
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Tokens.space3 * 2
                height: labelColumn.implicitHeight + Tokens.space1 * 2
                radius: 2
                color: "#F4F1EA"
                border.width: 1
                border.color: "#22000000"

                Column {
                    id: labelColumn
                    anchors.centerIn: parent
                    width: parent.width - Tokens.space2 * 2
                    Text {
                        width: parent.width
                        text: root.label
                        color: "#2E2618"
                        font.family: root.fontFamily
                        font.pixelSize: Tokens.textSmall
                        font.weight: Tokens.weightTitle
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        visible: root.pageText.length > 0
                        text: root.pageText
                        color: "#7B6A4A"
                        font.family: root.fontFamily
                        font.pixelSize: Tokens.textCaption
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }
    }

    // Keyboard focus in the drawer.
    Rectangle {
        visible: root.focused
        x: -Tokens.space1
        y: -Tokens.space1
        width: parent.width + Tokens.space1 * 2
        height: parent.height + Tokens.space1 * 2
        radius: 8
        color: "transparent"
        border.width: 2
        border.color: root.accentColor
        opacity: root.enterAlpha
        transform: Translate { y: root.enterY }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}

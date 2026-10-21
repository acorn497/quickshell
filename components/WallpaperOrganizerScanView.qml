import QtQuick

// Scan step: a dense grid of small slides develops row by row behind a sweeping light bar.
// The root starts the scan; this view only reflects progress and leaves on scanFinished.
Item {
    id: root

    property var organizer: null

    readonly property string fontFamily: organizer && organizer.textFamily ? organizer.textFamily : ""
    readonly property string monoFamily: organizer && organizer.monoFamily ? organizer.monoFamily : ""

    // Grid geometry from the mockup, in table coordinates (page position minus the 64/72 table offset).
    readonly property int gridCols: 19
    readonly property int gridRows: 9
    readonly property real stepX: 90
    readonly property real stepY: 70
    readonly property real originX: 47
    readonly property real originY: 81
    readonly property real cellScale: 0.5
    readonly property real cellW: 156 * cellScale
    readonly property real cellH: 116 * cellScale
    readonly property real barHeight: 52
    readonly property real sweepHeight: 780

    readonly property real progress: WallpaperOrganizerService.scanTotal > 0
        ? Math.min(1, WallpaperOrganizerService.scanDone / WallpaperOrganizerService.scanTotal) : 0
    property real shownProgress: progress
    readonly property real barY: shownProgress * sweepHeight
    readonly property var report: organizer ? organizer.report : null
    readonly property var images: report && report.images ? report.images : []
    property bool finished: false
    property bool sawScanning: false

    Behavior on shownProgress {
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }

    function handleKey(event) {
        return false;
    }

    function pathForCell(index) {
        if (images.length === 0)
            return "";
        return images[(index * 7) % images.length].path;
    }

    function requestGridThumbs() {
        const paths = [];
        for (let i = 0; i < gridCols * gridRows; i++) {
            const path = pathForCell(i);
            if (path)
                paths.push(path);
        }
        if (paths.length > 0)
            WallpaperService.requestThumbs(paths);
    }

    function finish() {
        if (finished)
            return;
        finished = true;
        settleTimer.restart();
    }

    onImagesChanged: requestGridThumbs()
    Component.onCompleted: requestGridThumbs()

    Binding {
        target: root.organizer
        property: "headerText"
        value: "Scanning " + WallpaperOrganizerService.scanDone.toLocaleString(Qt.locale("en_US"), "f", 0)
            + " / " + WallpaperOrganizerService.scanTotal.toLocaleString(Qt.locale("en_US"), "f", 0)
        when: root.organizer !== null
    }

    Connections {
        target: WallpaperOrganizerService
        function onScanFinished() {
            root.finish();
        }
        function onScanningChanged() {
            if (WallpaperOrganizerService.scanning)
                root.sawScanning = true;
            else if (root.sawScanning && WallpaperOrganizerService.report)
                root.finish();
        }
    }

    // Covers a scan that ended before this view existed; a real scan always shows up as `scanning` first.
    Timer {
        interval: 2500
        running: !root.finished
        onTriggered: {
            if (!root.sawScanning && !WallpaperOrganizerService.scanning && WallpaperOrganizerService.report)
                root.finish();
        }
    }

    // Lets the bar reach the bottom before the pile view takes over.
    Timer {
        id: settleTimer
        interval: 400
        onTriggered: if (root.organizer) root.organizer.go("summary")
    }

    Repeater {
        model: root.gridCols * root.gridRows

        delegate: Item {
            id: cell
            required property int index

            readonly property int row: Math.floor(index / root.gridCols)
            readonly property int col: index % root.gridCols
            readonly property real cellY: root.originY + row * root.stepY
            readonly property string path: root.pathForCell(index)
            readonly property bool developed: root.finished || cellY + root.cellH / 2 < root.barY - 40

            x: root.originX + col * root.stepX + root.cellW / 2
            y: cellY + root.cellH / 2
            width: 0
            height: 0
            opacity: developed ? 1 : 0
            scale: developed ? 1 : 0.92

            Behavior on opacity {
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            Behavior on scale {
                NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
            }

            // Before the first report there are no paths: draw an undeveloped mount instead of an empty Image.
            Rectangle {
                visible: cell.path === ""
                anchors.centerIn: parent
                width: 156
                height: 116
                scale: root.cellScale
                radius: 6
                color: "#ece8dc"
                border.width: 1
                border.color: "#c9c3b2"

                Rectangle {
                    x: 14
                    y: 12
                    width: 128
                    height: 72
                    color: "#6e6d68"
                }
            }

            Loader {
                active: cell.path !== "" && cell.developed
                anchors.centerIn: parent
                sourceComponent: WallpaperOrganizerSlide {
                    textFamily: root.fontFamily
                    monoFamily: root.monoFamily
                    path: cell.path
                    slideScale: root.cellScale
                    seed: cell.index
                }
            }
        }
    }

    Rectangle {
        y: root.barY - root.barHeight / 2
        width: parent.width
        height: root.barHeight
        opacity: root.finished ? 0 : 1
        z: 3

        Behavior on opacity {
            NumberAnimation { duration: 200 }
        }

        gradient: Gradient {
            GradientStop { position: 0.00; color: "#00ffffff" }
            GradientStop { position: 0.45; color: "#8cffffff" }
            GradientStop { position: 0.50; color: "#f2ffffff" }
            GradientStop { position: 0.55; color: "#8cffffff" }
            GradientStop { position: 1.00; color: "#00ffffff" }
        }
    }
}

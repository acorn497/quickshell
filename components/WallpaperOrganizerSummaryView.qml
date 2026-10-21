import QtQuick

// Summary step: five piles of real category members, each with a tape label. Enter starts Clean,
// clicking a pile jumps to its queue (or straight to Sort).
Item {
    id: root

    property var organizer: null

    readonly property var report: organizer ? organizer.report : null
    readonly property var sortPaths: organizer && report ? organizer.inboxPaths() : []
    readonly property var piles: buildPiles()
    readonly property real pileScale: 1.15
    readonly property real pileY: 428
    readonly property real tapeY: 300
    readonly property var shownCounts: [3, 4, 4, 3, 5]
    readonly property color hintInk: "#99141414"
    readonly property string fontFamily: organizer && organizer.textFamily ? organizer.textFamily : ""
    readonly property string monoFamily: organizer && organizer.monoFamily ? organizer.monoFamily : ""

    function handleKey(event) {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            openPile("");
            return true;
        }
        return false;
    }

    function hashOf(text) {
        let h = 2166136261;
        for (let i = 0; i < text.length; i++) {
            h ^= text.charCodeAt(i);
            h = Math.imul(h, 16777619);
        }
        return h >>> 0;
    }

    // Small deterministic generator so every pile looks the same on each visit.
    function rngFor(seed) {
        let state = (seed >>> 0) || 1;
        return function () {
            state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
            return state / 4294967296;
        };
    }

    function buildPiles() {
        const r = report;
        if (!r)
            return [];
        const identical = [];
        for (const group of r.exactDupes || []) {
            identical.push(group.keep);
            for (const other of group.others)
                identical.push(other);
        }
        // Pairs and singles whose slide is already headed for the bin are no longer up for comparison.
        const live = (kind, paths) => !organizer.cleanSettled(kind, paths);
        const nearPairs = (r.nearDupes || []).filter(pair => live("near", [pair.a, pair.b]));
        const near = nearPairs.map(pair => pair.a);
        const lowRes = (r.lowRes || []).filter(path => live("lowres", [path]));
        const broken = (r.broken || []).filter(path => live("broken", [path]));
        const cx = [266, 581, 896, 1211, 1526];
        return [
            { kind: "identical", label: "Identical", count: (r.exactDupes || []).length, paths: identical, broken: false, x: cx[0] },
            { kind: "near", label: "Look-alikes", count: nearPairs.length, paths: near, broken: false, x: cx[1] },
            { kind: "lowres", label: "Too small", count: lowRes.length, paths: lowRes, broken: false, x: cx[2] },
            { kind: "broken", label: "Broken", count: broken.length, paths: broken, broken: true, x: cx[3] },
            { kind: "sort", label: "To sort", count: sortPaths.length, paths: sortPaths, broken: false, x: cx[4] }
        ];
    }

    function openPile(kind) {
        if (!organizer)
            return;
        if (kind === "sort") {
            organizer.go("sort");
            return;
        }
        // cleanStart is read by the Clean view to begin at that kind's first item.
        if (organizer.cleanStart !== undefined)
            organizer.cleanStart = kind;
        organizer.go("clean");
    }

    function requestPileThumbs() {
        const paths = [];
        for (let k = 0; k < piles.length; k++) {
            const pile = piles[k];
            if (pile.broken)
                continue;
            for (let j = 0; j < Math.min(shownCounts[k], pile.paths.length); j++)
                paths.push(pile.paths[j]);
        }
        if (paths.length > 0)
            WallpaperService.requestThumbs(paths);
    }

    onPilesChanged: requestPileThumbs()
    Component.onCompleted: requestPileThumbs()

    Binding {
        target: root.organizer
        property: "headerText"
        value: (root.report ? root.report.count : 0).toLocaleString(Qt.locale("en_US"), "f", 0) + " slides · 5 piles"
        when: root.organizer !== null
    }

    Repeater {
        model: root.piles

        delegate: Item {
            id: pile
            required property var modelData
            required property int index

            readonly property int shown: pile.modelData.paths.length > 0 ? root.shownCounts[index] : 0

            Repeater {
                model: pile.shown

                delegate: Item {
                    id: pileSlide
                    required property int index

                    readonly property var rolls: {
                        const next = root.rngFor(root.hashOf("pile" + (pile.index + pileSlide.index * 5)));
                        return [next(), next(), next()];
                    }
                    readonly property real jitterX: (rolls[0] - 0.5) * 56
                    readonly property real jitterY: (rolls[1] - 0.5) * 34
                    readonly property real tilt: (rolls[2] - 0.5) * 14
                    readonly property string path: pile.modelData.paths[pileSlide.index % pile.modelData.paths.length]
                    property bool appeared: false

                    x: pile.modelData.x + jitterX
                    y: root.pileY + jitterY
                    width: 0
                    height: 0
                    rotation: tilt
                    // The first slide of a pile is the top of the stack.
                    z: 300 - pileSlide.index
                    opacity: appeared ? 1 : 0
                    scale: appeared ? 1 : 0.9

                    Behavior on opacity {
                        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
                    }

                    Timer {
                        interval: 40 + pile.index * 60 + (4 - pileSlide.index) * 50
                        running: true
                        onTriggered: pileSlide.appeared = true
                    }

                    WallpaperOrganizerSlide {
                        textFamily: root.fontFamily
                        monoFamily: root.monoFamily
                        anchors.centerIn: parent
                        path: pileSlide.path
                        slideScale: root.pileScale
                        broken: pile.modelData.broken
                        seed: root.hashOf(pileSlide.path)
                    }
                }
            }

            WallpaperOrganizerTape {
                textFamily: root.fontFamily
                id: label
                size: "big"
                text: pile.modelData.label + " " + pile.modelData.count
                rotation: pile.index % 2 ? 1.5 : -1.5
                x: pile.modelData.x - width / 2
                y: root.tapeY - height / 2
                z: 400
            }

            MouseArea {
                x: pile.modelData.x - 130
                y: 318
                width: 260
                height: 240
                enabled: pile.modelData.count > 0
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openPile(pile.modelData.kind)
            }
        }
    }

    Row {
        x: 48
        y: 754
        spacing: 18

        Repeater {
            model: [
                { key: "Enter", label: "Start cleaning" },
                { key: "Click", label: "Jump to a pile" }
            ]

            delegate: Row {
                id: hint
                required property var modelData
                spacing: 6
                height: 20

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(20, keyText.implicitWidth + 10)
                    height: 20
                    radius: 5
                    color: "#fbfaf6"

                    Text {
                        id: keyText
                        anchors.centerIn: parent
                        text: hint.modelData.key
                        color: "#b3141414"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.family: root.fontFamily
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: hint.modelData.label
                    color: root.hintInk
                    font.pixelSize: 12
                    font.family: root.fontFamily
                }
            }
        }
    }
}

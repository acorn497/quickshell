import QtQuick
import QtQuick.Shapes

// 35 mm slide in a cream plastic mount. Outer size is 156x116 at slideScale 1.
Item {
    id: slide

    property string path: ""
    property real slideScale: 1
    property string caption: defaultCaption()   // new name in the Name view
    property string caption2: ""                 // old name, struck through, shown above caption
    property string mark: ""                     // "" | "keep" | "reject" | "1".."9"
    property bool focused: false
    property bool broken: false
    property string tapeTag: ""
    property real seed: 0
    property int imageWidth: 0
    property int imageHeight: 0
    property string textFamily: "SF Pro Text"
    property string monoFamily: "SF Mono"

    readonly property real baseWidth: Tokens.wallpaperOrganizerSlideWidth
    readonly property real baseHeight: Tokens.wallpaperOrganizerSlideHeight
    readonly property color creamInk: "#7B7462"
    readonly property color markRed: "#D6332E"
    readonly property real seedValue: seed !== 0 ? seed : hashStr(path)
    readonly property bool isDigit: mark.length === 1 && mark >= "1" && mark <= "9"
    readonly property var geom: buildGeom(mark, seedValue)

    property real markProgress: 1

    width: baseWidth * slideScale
    height: baseHeight * slideScale

    function hashStr(str) {
        let h = 2166136261;
        for (let i = 0; i < str.length; i++) {
            h ^= str.charCodeAt(i);
            h = Math.imul(h, 16777619);
        }
        return (h >>> 0) + 1;
    }

    function rng(seedNumber) {
        let a = Math.floor(seedNumber) >>> 0;
        return function () {
            a = (a + 0x6D2B79F5) >>> 0;
            let t = a;
            t = Math.imul(t ^ (t >>> 15), t | 1);
            t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
            return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
        };
    }

    function defaultCaption() {
        const name = path.length > 0 ? path.substring(path.lastIndexOf("/") + 1) : "";
        return imageWidth > 0 ? name + " · " + imageWidth + "×" + imageHeight : name;
    }

    // Circle = keep: one smooth loop with a slow wobble, a slight tilt, and an overshoot that tucks
    // inside its own start instead of hooking outwards. No per-point noise, which reads as a jagged line.
    function circlePoints(r) {
        const cx = 78, cy = 49, rx = 70, ry = 47, steps = 72;
        const start = -2.5 + r() * 0.4;
        const span = Math.PI * 2 + 0.45;
        const tilt = (r() - 0.5) * 0.12;
        const p1 = r() * Math.PI * 2, p2 = r() * Math.PI * 2;
        const cosT = Math.cos(tilt), sinT = Math.sin(tilt);
        const out = [];
        for (let i = 0; i <= steps; i++) {
            const f = i / steps;
            const t = start + span * f;
            const k = (1 + 0.03 * Math.sin(2 * t + p1) + 0.015 * Math.sin(3 * t + p2)) * (1 - 0.06 * f * f);
            const ex = rx * k * Math.cos(t), ey = ry * k * Math.sin(t);
            out.push(Qt.point(cx + ex * cosT - ey * sinT, cy + ex * sinT + ey * cosT));
        }
        return out;
    }

    // X = reject: two strokes, each a slightly bowed quadratic.
    function strokePoints(r, which) {
        const jit = () => (r() - 0.5) * 6;
        const x0 = (which ? 122 : 34) + jit(), x1 = (which ? 36 : 120) + jit();
        const y0 = (which ? 22 : 24) + jit(), y1 = 84 + jit();
        const mx = (x0 + x1) / 2 + (r() - 0.5) * 6;
        const my = (y0 + y1) / 2 + (r() - 0.5) * 6;
        const out = [];
        for (let i = 0; i <= 14; i++) {
            const t = i / 14;
            const u = 1 - t;
            out.push(Qt.point(u * u * x0 + 2 * u * t * mx + t * t * x1, u * u * y0 + 2 * u * t * my + t * t * y1));
        }
        return out;
    }

    function buildGeom(kind, seedNumber) {
        const r = rng(seedNumber);
        if (kind === "keep")
            return { circle: circlePoints(r), x1: [], x2: [] };
        if (kind === "reject")
            return { circle: [], x1: strokePoints(r, 0), x2: strokePoints(r, 1) };
        return { circle: [], x1: [], x2: [] };
    }

    // The first fraction p of a polyline, so the grease pencil appears to be drawn.
    function reveal(points, p) {
        if (points.length < 2)
            return [Qt.point(0, 0), Qt.point(0, 0)];
        const n = Math.max(0, Math.min(1, p)) * (points.length - 1);
        const k = Math.floor(n);
        const out = points.slice(0, k + 1);
        if (k < points.length - 1) {
            const a = points[k];
            const b = points[k + 1];
            const f = n - k;
            out.push(Qt.point(a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f));
        }
        return out.length < 2 ? [out[0], out[0]] : out;
    }

    // On-screen pencil width stays near 2–4 px whether the slide is a strip thumbnail or a big mount.
    readonly property real strokeWidth: 3.4 / Math.sqrt(Math.max(0.3, slideScale))

    function numberRotation() {
        return (hashStr(path + mark) % 1200) / 100 - 6;
    }

    onMarkChanged: {
        if (mark === "keep" || mark === "reject")
            markAnim.restart();
        else
            markProgress = 1;
    }

    NumberAnimation {
        id: markAnim
        target: slide
        property: "markProgress"
        from: 0
        to: 1
        duration: Tokens.wallpaperOrganizerMarkDuration
        easing.type: Easing.OutQuad
    }

    Item {
        id: body
        width: slide.baseWidth
        height: slide.baseHeight
        scale: slide.slideScale
        transformOrigin: Item.TopLeft

        Rectangle {
            x: 0
            y: 2
            width: parent.width
            height: parent.height
            radius: 6
            color: "#2E000000"
        }

        Rectangle {
            id: sheet
            anchors.fill: parent
            radius: 6
            border.width: 1
            border.color: "#C9C3B2"
            gradient: Gradient {
                GradientStop { position: 0; color: "#F7F4EA" }
                GradientStop { position: 0.5; color: "#ECE8DC" }
                GradientStop { position: 1; color: "#E2DCCB" }
            }
        }

        Rectangle {
            id: windowFrame
            x: 14
            y: 12
            width: Tokens.wallpaperOrganizerWindowWidth
            height: Tokens.wallpaperOrganizerWindowHeight
            color: slide.broken ? "#8F8E89" : "#6E6D68"
            clip: true

            Image {
                anchors.fill: parent
                visible: !slide.broken && slide.path.length > 0
                source: visible ? WallpaperService.thumbFor(slide.path) : ""
                sourceSize: Qt.size(256, 144)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
            }

            SvgIcon {
                visible: slide.broken
                anchors.horizontalCenter: parent.horizontalCenter
                iconName: "image"
                iconSize: 28
                iconColor: "#73282828"
            }
        }

        Column {
            x: 14
            y: slide.caption2.length > 0 ? 90 : 92
            width: Tokens.wallpaperOrganizerWindowWidth
            visible: slide.caption.length > 0 || slide.caption2.length > 0

            Text {
                visible: slide.caption2.length > 0
                width: parent.width
                text: slide.caption2
                color: Qt.rgba(0.482, 0.455, 0.384, 0.45)
                font.family: slide.monoFamily
                font.pixelSize: 11
                font.strikeout: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                width: parent.width
                height: slide.caption2.length > 0 ? 15 : 14
                text: slide.caption
                color: slide.caption2.length > 0 ? "#3B3426" : slide.creamInk
                font.family: slide.monoFamily
                font.pixelSize: slide.caption2.length > 0 ? 12 : 11
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
            }
        }

        // Separate shapes per mark: an empty ShapePath would still stamp a round-cap dot at 0,0.
        Shape {
            visible: slide.mark === "keep"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: slide.markRed
                strokeWidth: slide.strokeWidth
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathPolyline { path: slide.reveal(slide.geom.circle, slide.markProgress) }
            }
        }

        // The two strokes of the X are drawn one after the other, like a hand would.
        Shape {
            visible: slide.mark === "reject"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: slide.markRed
                strokeWidth: slide.strokeWidth
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathPolyline { path: slide.reveal(slide.geom.x1, slide.markProgress * 2) }
            }
            ShapePath {
                strokeColor: slide.markProgress > 0.5 ? slide.markRed : "transparent"
                strokeWidth: slide.strokeWidth
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathPolyline { path: slide.reveal(slide.geom.x2, slide.markProgress * 2 - 1) }
            }
        }

        Text {
            visible: slide.isDigit
            x: parent.width - 6 - implicitWidth
            y: -8
            text: slide.mark
            color: slide.markRed
            font.family: "Nimbus Sans Narrow"
            font.pixelSize: 22
            font.weight: Font.ExtraBold
            rotation: slide.numberRotation()
        }

        Row {
            x: 6
            y: slide.baseHeight - 8
            spacing: 4
            visible: slide.tapeTag.length > 0

            WallpaperOrganizerTape {
                text: slide.tapeTag
                size: "small"
                seed: slide.seedValue
                textFamily: slide.textFamily
                monoFamily: slide.monoFamily
            }
        }

        Rectangle {
            visible: slide.focused
            x: -5
            y: -5
            width: parent.width + 10
            height: parent.height + 10
            radius: 9
            color: "transparent"
            border.width: 2
            border.color: "#2ABDF2"
        }
    }
}

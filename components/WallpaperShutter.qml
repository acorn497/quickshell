import QtQuick

// Lens iris drawn over the whole wallpaper board (above the viewfinder HUD and the key hints), so
// the shutter covers every UI element while the wallpaper swaps behind it.
//
// The blades are drawn by shaders/wallpaper-shutter.frag: curved edges around a round aperture,
// stacked as one seamless pinwheel, each matte blade shaded by its angle to the light. Closing is the edge
// distance shrinking to 0 while the aperture turns, the way real blades sweep. Rebuild the .qsb
// with /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 after editing the .frag.
Item {
    id: shutter

    // 1 = aperture fully open (blades off screen), 0 = closed over the whole board.
    property real openness: 1
    property int bladeCount: 8
    // How far the aperture turns between fully open and fully closed.
    property real sweepDegrees: 38

    // Open, the edges sit past the corners by the width of the shade they cast into the aperture.
    readonly property real openApothem: Math.sqrt(width * width + height * height) / 2 + 40

    visible: openness < 1

    ShaderEffect {
        anchors.fill: parent
        property size size: Qt.size(width, height)
        property real apothem: shutter.openness * shutter.openApothem
        property real sweep: (1 - shutter.openness) * shutter.sweepDegrees * Math.PI / 180
        property real closedness: 1 - shutter.openness
        property real bladeCount: shutter.bladeCount
        fragmentShader: Qt.resolvedUrl("../shaders/wallpaper-shutter.frag.qsb")
    }
}

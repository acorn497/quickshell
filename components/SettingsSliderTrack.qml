import QtQuick

Item {
    id: sliderTrack

    required property var settings
    required property real pendingValue
    required property real from
    required property real to
    property bool interactive: true
    signal dragStarted()
    signal positionChanged(real position)
    signal dragReleased()
    signal dragCanceled()

    implicitHeight: 24

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 3
        radius: 2
        color: sliderTrack.settings.softBorderColor

        Rectangle {
            width: parent.width * (sliderTrack.pendingValue - sliderTrack.from) / (sliderTrack.to - sliderTrack.from)
            height: parent.height
            radius: parent.radius
            color: sliderTrack.settings.accentColor
        }
    }

    Rectangle {
        x: Math.max(0, Math.min(parent.width - width, parent.width * (sliderTrack.pendingValue - sliderTrack.from) / (sliderTrack.to - sliderTrack.from) - width / 2))
        anchors.verticalCenter: parent.verticalCenter
        width: Tokens.settingsSliderThumbSize
        height: Tokens.settingsSliderThumbSize
        radius: height / 2
        color: sliderTrack.settings.textColor
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -Tokens.settingsSliderHitMargin
        enabled: sliderTrack.interactive
        cursorShape: Qt.PointingHandCursor
        onPressed: function(mouse) {
            sliderTrack.dragStarted();
            sliderTrack.positionChanged(mouse.x - Tokens.settingsSliderHitMargin);
        }
        onPositionChanged: function(mouse) {
            if (pressed)
                sliderTrack.positionChanged(mouse.x - Tokens.settingsSliderHitMargin);
        }
        onReleased: sliderTrack.dragReleased()
        onCanceled: sliderTrack.dragCanceled()
    }
}

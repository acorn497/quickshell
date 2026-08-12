import QtQuick

Row {
    id: waveform

    property color waveColor: "#D8DDD2"
    property var bars: [5, 8, 12, 17, 21, 18, 12, 8, 5, 8, 13, 18, 22, 17, 11, 7, 5, 8]

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    spacing: 2

    Repeater {
        model: waveform.bars

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: modelData
            radius: 1
            color: waveform.waveColor
            opacity: 0.82
        }

    }

}

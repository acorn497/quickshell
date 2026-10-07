import QtQuick
import QtQuick.Controls
import QtQml.Models
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import ".."

Item {
    id: volumePage

    property var host
    readonly property bool pageActive: visible && host.active
    readonly property var audioNodes: Pipewire.nodes.values.filter(n => n.audio)
    readonly property var sinks: audioNodes.filter(n => !n.isStream && n.isSink)
    // The type is known before binding; filtering on ready here would prevent
    // new streams from ever receiving their properties and volume parameters.
    readonly property var playbackNodes: audioNodes.filter(n => n.type === PwNodeType.AudioOutStream)
    readonly property var streams: playbackNodes.filter(n => {
        if (!n.ready)
            return false;
        const props = n.properties;
        const monitorNames = ["quickshell peak detect", "quickshell-peak-monitor", "quickshell"];
        return props["media.class"] === "Stream/Output/Audio"
            && ![props["application.name"], props["node.name"], n.name]
                .some(name => monitorNames.indexOf(String(name || "").toLowerCase()) !== -1);
    })
    readonly property string streamCount: String(streams.length).padStart(2, "0")
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool hasOutput: !!(sink && sink.ready && sink.audio && sink.audio.volumes.length > 0)
    readonly property bool outputMuted: hasOutput && sink.audio.muted
    readonly property real outputVolume: hasOutput ? host.clamp01(sink.audio.volume) : 0
    readonly property var sinkProperties: sink && sink.ready ? sink.properties : ({})
    readonly property bool headphones: /headphone|headset|earphone|earbud|buds/i.test(String(sinkProperties["device.form-factor"] || "") + " " + host.nodeTitle(sink))
    // Numeric peaks are initialized when capture format negotiation succeeds,
    // including zeros for silence; an enum channel map isn't a liveness signal.
    readonly property bool levelAvailable: peakMonitor.enabled && peakMonitor.peaks.length > 0
    // PwPeakStream::handleProcess (Quickshell 0.3.1) returns cbrt(amplitude),
    // with software volume normalized out: 20*log10(peak^3) = 60*log10(peak).
    readonly property real levelDb: outputMuted || peakMonitor.peak <= 0 ? -Infinity : 60 * Math.log10(peakMonitor.peak)
    property var levelHistory: []
    property int sampleRate: 0

    onPageActiveChanged: {
        levelHistory = [];
        if (pageActive) {
            sampleRate = 0;
            rateQuery.running = true;
        } else {
            devicePicker.popup.close();
        }
    }
    onSinkChanged: levelHistory = []
    onLevelAvailableChanged: { if (!levelAvailable) levelHistory = []; }
    onLevelHistoryChanged: levelGraph.requestPaint()

    // Keep the default devices bound independently of discovery/list updates.
    PwObjectTracker {
        objects: volumePage.pageActive ? [volumePage.sink, Pipewire.defaultAudioSource] : []
    }

    Instantiator {
        model: ScriptModel { values: volumePage.pageActive ? volumePage.sinks.concat(volumePage.playbackNodes) : [] }
        delegate: PwObjectTracker {
            required property PwNode modelData
            objects: [modelData]
        }
    }

    PwNodePeakMonitor {
        id: peakMonitor
        // The monitor captures a sink's monitor ports itself (stream.capture.sink).
        // Assign the node before gating capture on its initial parameter sync.
        node: volumePage.pageActive && Pipewire.ready ? volumePage.sink : null
        enabled: volumePage.pageActive && Pipewire.ready && volumePage.hasOutput
    }

    Timer {
        interval: 100
        running: volumePage.levelAvailable
        repeat: true
        onTriggered: {
            const history = volumePage.levelHistory.slice(-31);
            history.push(volumePage.levelDb);
            volumePage.levelHistory = history;
        }
    }

    Process {
        id: rateQuery
        command: ["pw-metadata", "-n", "settings", "0", "clock.rate"]
        stdout: StdioCollector { id: rateOutput }
        stderr: StdioCollector {}
        onExited: exitCode => {
            const match = rateOutput.text.match(/key:'clock\.rate'\s+value:'(\d+)'/);
            volumePage.sampleRate = exitCode === 0 && match ? Number(match[1]) : 0;
        }
    }

    ControlCenterPageHeader {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        host: volumePage.host
        title: "Volume Mixer"
        countText: volumePage.streamCount

        Rectangle {
            width: rateLabel.implicitWidth + Tokens.space2 * 2
            height: Tokens.space5
            visible: volumePage.sampleRate > 0
            radius: Tokens.radiusChip
            color: volumePage.host.panelActiveFillColor
            border.color: volumePage.host.softBorderColor
            border.width: Tokens.borderThin

            Text {
                id: rateLabel
                anchors.centerIn: parent
                text: "PIPEWIRE · " + Number((volumePage.sampleRate / 1000).toFixed(1)) + " kHz"
                color: volumePage.host.accentColor
                font.family: volumePage.host.textFamily
                font.pixelSize: Tokens.textCaption
                font.features: { "tnum": 1 }
            }
        }
    }

    Item {
        id: summaryColumn
        anchors.left: parent.left
        anchors.top: header.bottom
        anchors.topMargin: Tokens.space3
        anchors.bottom: parent.bottom
        width: Tokens.space6 * 6 + Tokens.space4

        ControlCenterCard {
            id: outputCard
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: inputRow.top
            anchors.bottomMargin: Tokens.space3
            host: volumePage.host

            Item {
                anchors.fill: parent
                anchors.margins: Tokens.padCard

                ControlCenterSectionLabel {
                    id: outputLabel
                    anchors.left: parent.left
                    anchors.right: parent.right
                    host: volumePage.host
                    label: "Output device"
                }

                ComboBox {
                    id: devicePicker
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: outputLabel.bottom
                    anchors.topMargin: Tokens.space1
                    height: Tokens.tileSmall
                    model: volumePage.sinks
                    currentIndex: volumePage.sinks.indexOf(volumePage.sink)
                    displayText: volumePage.host.nodeTitle(volumePage.sink)
                    enabled: volumePage.sinks.length > 0
                    activeFocusOnTab: true
                    Accessible.name: "Output device"
                    onActivated: index => { Pipewire.preferredDefaultAudioSink = volumePage.sinks[index]; }
                    leftPadding: Tokens.space3
                    rightPadding: Tokens.space6
                    font.family: volumePage.host.textFamily
                    font.pixelSize: Tokens.textCaption

                    contentItem: Text {
                        text: devicePicker.displayText
                        font: devicePicker.font
                        color: volumePage.host.textColor
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                    indicator: SvgIcon {
                        x: devicePicker.width - width - Tokens.space2
                        anchors.verticalCenter: devicePicker.verticalCenter
                        iconName: "chevron-down"
                        iconSize: Tokens.iconSmall
                        iconColor: volumePage.host.mutedTextColor
                    }
                    background: Rectangle {
                        radius: Tokens.radiusChip
                        color: volumePage.host.panelBackgroundColor
                        border.color: devicePicker.activeFocus ? volumePage.host.accentColor : volumePage.host.softBorderColor
                        border.width: Tokens.borderThin
                    }
                    delegate: ItemDelegate {
                        id: deviceOption
                        required property var modelData
                        required property int index
                        width: devicePicker.width - Tokens.space2
                        height: Tokens.controlMedium
                        highlighted: devicePicker.highlightedIndex === index
                        contentItem: Text {
                            text: volumePage.host.nodeTitle(modelData)
                            color: volumePage.host.textColor
                            font.family: volumePage.host.textFamily
                            font.pixelSize: Tokens.textCaption
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                        }
                        background: Rectangle {
                            radius: Tokens.radiusChip
                            color: deviceOption.highlighted ? volumePage.host.panelActiveFillColor : "transparent"
                        }
                    }
                    popup: Popup {
                        y: devicePicker.height + Tokens.space1
                        width: devicePicker.width
                        height: Math.min(deviceList.contentHeight + padding * 2, outputCard.height - devicePicker.y - devicePicker.height - Tokens.padCard * 2)
                        padding: Tokens.space1
                        contentItem: ListView {
                            id: deviceList
                            clip: true
                            model: devicePicker.delegateModel
                            currentIndex: devicePicker.highlightedIndex
                            boundsBehavior: Flickable.StopAtBounds
                        }
                        background: Rectangle {
                            radius: Tokens.radiusRow
                            color: volumePage.host.panelBackgroundColor
                            border.color: volumePage.host.softBorderColor
                            border.width: Tokens.borderThin
                        }
                    }
                }

                Rectangle {
                    id: emblem
                    anchors.top: devicePicker.bottom
                    anchors.topMargin: Tokens.space1
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Tokens.space5 * 2
                    height: width
                    radius: width / 2
                    color: volumePage.host.panelActiveFillColor
                    border.color: volumePage.host.softBorderColor
                    border.width: Tokens.borderThin

                    SvgIcon {
                        anchors.centerIn: parent
                        visible: !volumePage.headphones || volumePage.outputMuted
                        iconName: volumePage.outputMuted ? "volume-x" : "volume-2"
                        iconSize: Tokens.space6
                        iconColor: volumePage.outputMuted || !volumePage.hasOutput ? volumePage.host.faintTextColor : volumePage.host.accentColor
                    }

                    Canvas {
                        id: headphoneIcon
                        anchors.centerIn: parent
                        width: Tokens.space6
                        height: width
                        visible: volumePage.headphones && !volumePage.outputMuted
                        onVisibleChanged: requestPaint()
                        Connections {
                            target: volumePage.host
                            function onAccentColorChanged() { headphoneIcon.requestPaint(); }
                        }
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            ctx.strokeStyle = volumePage.host.accentColor;
                            ctx.lineWidth = Tokens.borderThick;
                            ctx.lineCap = "round";
                            ctx.lineJoin = "round";
                            ctx.beginPath();
                            ctx.arc(width / 2, height / 2, width * 3 / 8, Math.PI, 0);
                            ctx.lineTo(width * 7 / 8, height * 7 / 8);
                            ctx.lineTo(width * 5 / 8, height * 7 / 8);
                            ctx.lineTo(width * 5 / 8, height * 5 / 8);
                            ctx.lineTo(width * 7 / 8, height * 5 / 8);
                            ctx.moveTo(width / 8, height / 2);
                            ctx.lineTo(width / 8, height * 7 / 8);
                            ctx.lineTo(width * 3 / 8, height * 7 / 8);
                            ctx.lineTo(width * 3 / 8, height * 5 / 8);
                            ctx.lineTo(width / 8, height * 5 / 8);
                            ctx.stroke();
                        }
                    }
                }

                Item {
                    id: reading
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: emblem.bottom
                    anchors.topMargin: Tokens.space1
                    height: Tokens.textDisplay

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            id: outputNumber
                            text: volumePage.hasOutput ? Math.round(volumePage.outputVolume * 100) : "—"
                            color: volumePage.outputMuted || !volumePage.hasOutput ? volumePage.host.faintTextColor : volumePage.host.accentColor
                            font.family: volumePage.host.monoFamily
                            font.pixelSize: Tokens.textDisplay
                            font.weight: Tokens.weightEmphasis
                            font.features: { "tnum": 1 }
                        }
                        Text {
                            anchors.baseline: outputNumber.baseline
                            text: "%"
                            visible: volumePage.hasOutput
                            color: outputNumber.color
                            font.family: volumePage.host.monoFamily
                            font.pixelSize: Tokens.textCaption
                        }
                    }
                    ControlCenterVolumeRow.MuteButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        host: volumePage.host
                        node: volumePage.sink
                        accessibleName: "Output"
                    }
                }

                ControlCenterVolumeRow.VolumeSlider {
                    id: outputSlider
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: reading.bottom
                    host: volumePage.host
                    node: volumePage.sink
                    accessibleName: "Output volume"
                }

                Row {
                    id: volumeScale
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: outputSlider.bottom
                    height: Tokens.space4
                    Repeater {
                        model: [0, 50, 100]
                        Text {
                            required property int modelData
                            required property int index
                            width: volumeScale.width / 3
                            text: modelData
                            horizontalAlignment: index === 0 ? Text.AlignLeft : index === 1 ? Text.AlignHCenter : Text.AlignRight
                            color: volumePage.host.faintTextColor
                            font.family: volumePage.host.monoFamily
                            font.pixelSize: Tokens.textCaption
                            font.features: { "tnum": 1 }
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: volumeScale.bottom
                    height: Tokens.borderThin
                    color: volumePage.host.softBorderColor
                }

                // This slot and the smaller emblem reserve a graph even before
                // capture starts; the scale has a full space3 gap below it.
                Item {
                    id: levelBlock
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: volumeScale.bottom
                    anchors.topMargin: Tokens.space3
                    height: Tokens.space4 + Tokens.space1 + Tokens.space5

                    ControlCenterSectionLabel {
                        id: levelLabel
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        host: volumePage.host
                        label: "Output level"
                        countText: volumePage.levelAvailable ? (isFinite(volumePage.levelDb) ? volumePage.levelDb.toFixed(1) : "−∞") + " dBFS" : "—"
                    }

                    Canvas {
                        id: levelGraph
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: levelLabel.bottom
                        anchors.topMargin: Tokens.space1
                        height: Tokens.space5
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                        Connections {
                            target: volumePage.host
                            function onAccentColorChanged() { levelGraph.requestPaint(); }
                            function onFaintTextColorChanged() { levelGraph.requestPaint(); }
                        }
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            ctx.strokeStyle = volumePage.host.softBorderColor;
                            ctx.lineWidth = Tokens.borderThin;
                            ctx.beginPath();
                            ctx.moveTo(0, height - Tokens.borderThin);
                            ctx.lineTo(width, height - Tokens.borderThin);
                            ctx.stroke();
                            const history = volumePage.levelHistory;
                            if (history.length < 2 || height <= 0)
                                return;
                            ctx.strokeStyle = volumePage.outputMuted ? volumePage.host.faintTextColor : volumePage.host.accentColor;
                            ctx.lineWidth = Tokens.borderThin;
                            ctx.beginPath();
                            for (let i = 0; i < history.length; ++i) {
                                const x = width * (32 - history.length + i) / 31;
                                const level = Math.max(0, Math.min(1, (history[i] + 60) / 60));
                                const y = Tokens.borderThin + (1 - level) * (height - Tokens.borderThin * 2);
                                if (i === 0) ctx.moveTo(x, y);
                                else ctx.lineTo(x, y);
                            }
                            ctx.stroke();
                            ctx.lineTo(width, height);
                            ctx.lineTo(width * (32 - history.length) / 31, height);
                            ctx.closePath();
                            ctx.fillStyle = volumePage.outputMuted ? volumePage.host.panelOffFillColor : volumePage.host.panelActiveFillColor;
                            ctx.fill();
                        }
                    }
                }
            }
        }

        ControlCenterVolumeRow {
            id: inputRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            host: volumePage.host
            node: Pipewire.defaultAudioSource
            iconName: "mic"
            title: "Input"
        }
    }

    ControlCenterCard {
        id: streamsCard
        anchors.left: summaryColumn.right
        anchors.leftMargin: Tokens.space3
        anchors.right: parent.right
        anchors.top: summaryColumn.top
        anchors.bottom: parent.bottom
        host: volumePage.host
        clip: true

        ControlCenterSectionLabel {
            id: streamsLabel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padCard
            host: volumePage.host
            label: "Application streams"
            countText: volumePage.streamCount
        }

        Item {
            id: streamViewport
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: streamsLabel.bottom
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
            clip: true

            Flickable {
                id: streamFlickable
                anchors.fill: parent
                clip: true
                contentHeight: streamGrid.height
                boundsBehavior: Flickable.StopAtBounds

                Grid {
                    id: streamGrid
                    width: parent.width
                    columns: 2
                    spacing: Tokens.space3

                    Repeater {
                        model: ScriptModel { values: volumePage.streams }
                        ControlCenterVolumeRow {
                            required property var modelData
                            width: (streamGrid.width - Tokens.space3) / 2
                            // Four streams occupy the same viewport as the empty state.
                            height: (streamViewport.height - Tokens.space3) / 2
                            host: volumePage.host
                            node: modelData
                            streamMode: true
                            scrollViewport: streamFlickable
                        }
                    }
                }
            }

            Text {
                anchors.fill: parent
                visible: volumePage.streams.length === 0
                text: "No application streams"
                color: volumePage.host.mutedTextColor
                font.family: volumePage.host.textFamily
                font.pixelSize: Tokens.textBody
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Tokens.barHeight
                visible: streamFlickable.contentHeight > streamFlickable.height + Tokens.borderThin
                    && streamFlickable.contentY < streamFlickable.contentHeight - streamFlickable.height - Tokens.borderThin
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(volumePage.host.panelBackgroundColor, 0) }
                    GradientStop { position: 0.5; color: Qt.alpha(volumePage.host.panelBackgroundColor, volumePage.host.panelBackgroundColor.a / 2) }
                    GradientStop { position: 1; color: volumePage.host.panelBackgroundColor }
                }
            }
        }
    }
}

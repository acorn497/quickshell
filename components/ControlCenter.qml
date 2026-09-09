import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell.Services.Pipewire

// Body of the expanded control center: the area below CenterBar's header
// row (that row fades out while open and this reclaims its 44px, see
// CenterBar.qml). Three columns, sized as fractions of the approved mockup
// (190:270:164 out of 624 content px) rather than fixed pixels so it
// reflows when maxExpandedWidth shrinks on a smaller monitor.
//
// System metrics (CPU/memory/brightness) and Pipewire volume are Quickshell
// singletons/services read directly here - only sidePanel-sourced data
// (weather, Wi-Fi/Bluetooth status, per-instance state) comes in as
// properties threaded through CenterBar, since sidePanel is a specific
// instance rather than a globally reachable singleton.
Item {
    id: controlCenter

    property color backgroundColor: "#80202A20"
    property color borderColor: "#33FFFFFF"
    property color softBorderColor: "#22FFFFFF"
    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color accentColor: "#8FEA63"
    property color secondaryAccentColor: "#78E6B0"
    property color tertiaryAccentColor: "#D7A6FF"
    property color cardColor: "#2F596351"
    property color activeFillColor: "#52D8E7B0"
    property color offFillColor: "#28FFFFFF"
    property color warningColor: "#F26D6D"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"

    property real batteryPercentage: 100
    property bool batteryCharging: false
    property string batteryTimeText: ""

    property bool weatherAvailable: false
    property string weatherTemperatureText: ""
    property string weatherSummary: ""
    property string weatherIconName: "cloud"

    property bool wifiEnabled: false
    property bool wifiConnected: false
    property string wifiStatusText: "Checking"
    property bool vpnActive: false
    property bool bluetoothEnabled: false
    property bool bluetoothAvailable: true
    property string bluetoothStatusText: "Checking"
    property var bluetoothDevices: []

    property var mprisPlayer: null
    // UI-only for now: doesn't yet filter which player mprisPlayer resolves
    // to (that's still MediaVinyl's own "prefer Spotify" pick). A real
    // per-target switch needs Mpris.players exposed and threaded down.
    property string playerTargetMode: "Spotify"

    signal wifiToggleRequested()
    signal bluetoothToggleRequested()
    signal lockRequested()
    signal powerRequested()

    readonly property real leftColumnFraction: 190 / 624
    readonly property real rightColumnFraction: 164 / 624

    readonly property int bluetoothConnectedCount: {
        let count = 0;
        const devices = bluetoothDevices || [];
        for (let i = 0; i < devices.length; i++) {
            if (devices[i] && devices[i].connected)
                count++;
        }
        return count;
    }

    readonly property var pwSink: Pipewire.defaultAudioSink
    readonly property bool pwHasSink: pwSink && pwSink.audio
    readonly property real pwVolume: pwHasSink ? Math.max(0, Math.min(1, pwSink.audio.volume)) : 0
    readonly property bool pwMuted: pwHasSink && pwSink.audio.muted

    function mixColor(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
    }

    // Desaturated blend of accentColor toward mutedTextColor, used only for
    // on/off state cues (Wi-Fi/Bluetooth/VPN). Keeps "this is on" visually
    // distinct from the saturated accentColor/secondaryAccentColor/
    // tertiaryAccentColor trio used for data fills (gauge major/minor arcs,
    // sliders, player progress) so the same hue doesn't carry two meanings.
    readonly property color stateColor: mixColor(accentColor, mutedTextColor, 0.5)

    // Third text tier below textColor/mutedTextColor, for figures that are
    // context rather than content: uptime, desktop name, weekday initials,
    // the slow-moving companion figure on a throughput row. Two tiers had these
    // sitting at the same weight as the values they qualify, which is what
    // made every card read as equally important. Alpha rather than a mixed
    // colour so it stays correct over both the panel and a card fill.
    readonly property color faintTextColor: Qt.rgba(mutedTextColor.r, mutedTextColor.g, mutedTextColor.b, 0.6)

    // Mirrors CenterBar's controlCenterOpen. Only the calendar needs it, to
    // drop whatever month the user browsed to last time - reopening the panel
    // onto last August because that is where it was left is a bug.
    property bool active: false

    onActiveChanged: {
        if (active)
            calendar.returnToToday();

    }

    // SlidingClock takes an injected Date, not a live clock of its own -
    // this Timer is that source (mirrors the collapsed header's own Clock).
    property var nowTime: new Date()

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: controlCenter.nowTime = new Date()
    }

    Row {
        id: bodyRow

        anchors.fill: parent
        anchors.margins: Tokens.padPanel
        spacing: Tokens.space3

        // Not a plain Column: this column's content is shorter than the other
        // two, so stacking it from the top alone leaves the slack dangling as
        // one large gap at the bottom. The clock/date/calendar block stays top
        // aligned and everything else is pinned to the bottom, which puts the
        // slack between two groups that are already unrelated and lines the
        // lower edge up with the media panel and the sliders beside it.
        Item {
            id: leftColumn

            width: (bodyRow.width - bodyRow.spacing * 2) * controlCenter.leftColumnFraction
            height: parent.height

            Column {
                id: leftColumnTop

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Tokens.space3

                // Tight (negative) spacing so the date reads as attached to
                // the clock instead of floating at the column's default
                // space3 gap - the 42px display font carries enough internal
                // leading on its own that space0 alone still looks
                // disconnected.
                //
                // Centred rather than left-aligned like the cards below it.
                // Both children are content-width, so this Column is exactly
                // as wide as the clock and everything else in the column runs
                // the full width - flush left, the clock read as hanging off
                // the edge of a block it was not part of. The date is centred
                // inside the block too, so it sits under the clock's middle
                // rather than under its first digit.
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: -Tokens.space1

                    SlidingClock {
                        anchors.horizontalCenter: parent.horizontalCenter
                        time: controlCenter.nowTime
                        textColor: controlCenter.textColor
                        mutedTextColor: controlCenter.mutedTextColor
                        titleFamily: controlCenter.titleFamily
                    }

                    DateText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        format: "dddd, MM/dd"
                        textColor: controlCenter.mutedTextColor
                        textFamily: controlCenter.textFamily
                        textSize: Tokens.textBody
                    }
                }

                // Uncarded, unlike everything else in this column. It is the
                // same subject as the clock and date above it, and an outline
                // would break that group in half and put the month grid in
                // competition with the weather card instead.
                MiniCalendar {
                    id: calendar

                    width: parent.width
                    date: controlCenter.nowTime
                    textColor: controlCenter.textColor
                    mutedTextColor: controlCenter.mutedTextColor
                    faintTextColor: controlCenter.faintTextColor
                    accentColor: controlCenter.accentColor
                    hoverColor: controlCenter.offFillColor
                    textFamily: controlCenter.textFamily
                }
            }

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: Tokens.space3

                // Bottom group rather than under the calendar: the calendar is
                // six week rows in some months and five in others, so anything
                // stacked below it moves by a row height between months. Down
                // here the whole group's feet are on the panel's baseline and
                // only the gap above it breathes.
                //
                // Sized to its content rather than to rowHeight + space4,
                // which left the card two thirds empty. The calendar needs
                // that height.
                SettingsCard {
                    width: parent.width
                    height: weatherContent.height + Tokens.padRow * 2
                    cardRadius: Tokens.radiusRow
                    fillColor: controlCenter.cardColor
                    strokeColor: controlCenter.softBorderColor
                    strokeWidth: Tokens.borderThin
                    visible: controlCenter.weatherAvailable

                    // Top/left/right rather than fill: the card's height is
                    // this Row's height, so filling the card would be a loop.
                    Row {
                        id: weatherContent

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Tokens.padRow
                        spacing: Tokens.space2

                        SvgIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: controlCenter.weatherIconName
                            iconSize: Tokens.iconLarge
                            iconColor: controlCenter.textColor
                        }

                        // One line, and no locality. It used to have a row of
                        // its own below the reading; at this column's width
                        // there is no share of one line that fits a place name
                        // next to a temperature and a condition, and a
                        // permanent "Uiseon…" says less than nothing. The
                        // height goes to the calendar above, which needs it.
                        Row {
                            width: parent.width - Tokens.iconLarge - parent.spacing
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Tokens.space1

                            Text {
                                id: weatherTempText

                                anchors.verticalCenter: parent.verticalCenter
                                text: controlCenter.weatherTemperatureText
                                color: controlCenter.textColor
                                font.family: controlCenter.textFamily
                                font.pixelSize: Tokens.textBody
                                font.weight: Tokens.weightTitle
                            }

                            Text {
                                id: weatherSummaryText

                                anchors.verticalCenter: parent.verticalCenter
                                // Capped so a long condition cannot push the
                                // locality out entirely - past that it elides
                                width: parent.width - weatherTempText.implicitWidth - parent.spacing
                                text: controlCenter.weatherSummary
                                color: controlCenter.mutedTextColor
                                font.family: controlCenter.textFamily
                                font.pixelSize: Tokens.textCaption
                                font.weight: Tokens.weightBody
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                SettingsCard {
                    width: parent.width
                    // Content-sized, like the weather card. At the fixed
                    // rowHeight + space2 it was a 66px box around 29px of
                    // text, and a Column anchored to fill it stacks from the
                    // top - so the whole card read as top-jammed with a hole
                    // under it.
                    height: sessionContent.height + Tokens.padRow * 2
                    cardRadius: Tokens.radiusRow
                    fillColor: controlCenter.cardColor
                    strokeColor: controlCenter.softBorderColor
                    strokeWidth: Tokens.borderThin

                    Column {
                        id: sessionContent

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Tokens.padRow
                        spacing: Tokens.space0

                        Row {
                            width: parent.width
                            height: sessionUser.implicitHeight

                            Text {
                                id: sessionUser

                                width: parent.width - sessionDesktop.implicitWidth
                                text: SystemMetrics.userName.length > 0 ? SystemMetrics.userName : "…"
                                color: controlCenter.textColor
                                font.family: controlCenter.textFamily
                                font.pixelSize: Tokens.textBody
                                font.weight: Tokens.weightEmphasis
                                elide: Text.ElideRight
                            }

                            Text {
                                id: sessionDesktop

                                text: "Hyprland"
                                color: controlCenter.faintTextColor
                                font.family: controlCenter.textFamily
                                font.pixelSize: Tokens.textCaption
                                font.weight: Tokens.weightBody
                                horizontalAlignment: Text.AlignRight
                            }
                        }

                        Text {
                            width: parent.width
                            text: SystemMetrics.uptimeText
                            color: controlCenter.faintTextColor
                            font.family: controlCenter.textFamily
                            font.pixelSize: Tokens.textCaption
                            font.weight: Tokens.weightBody
                            elide: Text.ElideRight
                        }
                    }
                }

                // Deliberately not Wi-Fi/Bluetooth: those already have full
                // toggle rows in the right column, and a second control for
                // the same state is how a panel starts disagreeing with
                // itself. Two modes with no other UI anywhere in the shell,
                // then the two session actions.
                Row {
                    id: quickActions

                    width: parent.width
                    spacing: Tokens.space2

                    readonly property int tileSize: (width - spacing * 3) / 4

                    QuickAction {
                        iconName: "ban"
                        tooltipText: NotificationService.doNotDisturb ? "Do Not Disturb · on" : "Do Not Disturb"
                        active: NotificationService.doNotDisturb
                        // The one mode that suppresses something the user
                        // would otherwise have seen, so it gets the same red
                        // the panel uses for a low battery.
                        activeColor: controlCenter.warningColor
                        onActivated: NotificationService.toggleDoNotDisturb()
                    }

                    QuickAction {
                        iconName: "moon"
                        tooltipText: NightLightService.enabled ? "Night Light · on" : "Night Light"
                        active: NightLightService.enabled
                        // Literally the shader's own multiply applied to the
                        // text colour, so the tile previews what the screen is
                        // about to look like instead of guessing an amber.
                        activeColor: NightLightService.tint(controlCenter.textColor)
                        onActivated: NightLightService.toggle()
                    }

                    QuickAction {
                        iconName: "lock"
                        tooltipText: "Lock"
                        onActivated: controlCenter.lockRequested()
                    }

                    QuickAction {
                        iconName: "power"
                        tooltipText: "Power"
                        danger: true
                        onActivated: controlCenter.powerRequested()
                    }
                }
            }
        }

        // Two groups, not one list: everything under the SYSTEM label belongs
        // together and the media panel does not. A single uniform gap down the
        // whole column gave the label, the gauges, the graphs and the player
        // the same relationship to each other, so the eye had nothing to
        // group on. space4 marks the group boundary, space3 within it.
        Item {
            id: centerColumn

            width: bodyRow.width - leftColumn.width - rightColumn.width - bodyRow.spacing * 2
            height: parent.height

            Column {
                id: systemGroup

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Tokens.space3

                SectionLabel {
                    text: "SYSTEM"
                    textColor: controlCenter.mutedTextColor
                    textFamily: controlCenter.textFamily
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Tokens.space5

                    CircularGauge {
                        label: "CPU"
                        majorValue: SystemMetrics.cpuTemp
                        majorMax: 100
                        majorSuffix: "°"
                        minorValue: SystemMetrics.cpuLoad * 100
                        minorMax: 100
                        minorSuffix: "%"
                        available: SystemMetrics.cpuAvailable
                        diameter: Tokens.gaugeDiameter
                        majorColor: controlCenter.tertiaryAccentColor
                        minorColor: controlCenter.accentColor
                        trackColor: controlCenter.borderColor
                        textColor: controlCenter.textColor
                        mutedTextColor: controlCenter.mutedTextColor
                        textFamily: controlCenter.textFamily
                        titleFamily: controlCenter.titleFamily
                    }

                    CircularGauge {
                        label: "MEM"
                        majorValue: SystemMetrics.memoryUsed * 100
                        majorMax: 100
                        majorSuffix: "%"
                        minorValue: SystemMetrics.swapUsed * 100
                        minorMax: 100
                        minorSuffix: "%"
                        available: SystemMetrics.memoryAvailable
                        diameter: Tokens.gaugeDiameter
                        majorColor: controlCenter.accentColor
                        minorColor: controlCenter.secondaryAccentColor
                        trackColor: controlCenter.borderColor
                        textColor: controlCenter.textColor
                        mutedTextColor: controlCenter.mutedTextColor
                        textFamily: controlCenter.textFamily
                        titleFamily: controlCenter.titleFamily
                    }
                }

                Column {
                    width: parent.width
                    spacing: Tokens.space2

                    MetricGraph {
                        width: parent.width
                        label: "DISK"
                        detail: SystemMetrics.diskUsageAvailable ? Math.round(SystemMetrics.diskUsed * 100) + "%" : ""
                        value: SystemMetrics.diskIoAvailable ? SystemMetrics.formatBytes(SystemMetrics.diskReadBps + SystemMetrics.diskWriteBps, "/s") : "–"
                        values: SystemMetrics.diskHistory
                        available: SystemMetrics.diskIoAvailable
                        // An idle NVMe still ticks over with journal and metadata
                        // writes; without a floor the axis rescales to those and
                        // draws them as if the disk were busy.
                        minimumScale: 4 * 1024 * 1024
                        lineColor: controlCenter.tertiaryAccentColor
                    }

                    MetricGraph {
                        width: parent.width
                        label: "NET"
                        detail: SystemMetrics.netInterface
                        value: SystemMetrics.netAvailable ? "↓ " + SystemMetrics.formatBytes(SystemMetrics.netRxBps, "") + "  ↑ " + SystemMetrics.formatBytes(SystemMetrics.netTxBps, "/s") : "–"
                        values: SystemMetrics.netHistory
                        available: SystemMetrics.netAvailable
                        minimumScale: 256 * 1024
                        lineColor: controlCenter.secondaryAccentColor
                    }
                }
            }

            // Stretched to the baseline for the same reason as the right
            // column's slider card: this column's content is fixed except for
            // the player, so the leftover lands here instead of hanging under
            // it as a gap. The player is also the one thing here that takes
            // extra height for free - it just uncrops more of the vinyl.
            MediaLpPanel {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.top: systemGroup.bottom
                anchors.topMargin: Tokens.space4
                player: controlCenter.mprisPlayer
                textColor: controlCenter.textColor
                mutedTextColor: controlCenter.mutedTextColor
                accentColor: controlCenter.accentColor
                softBorderColor: controlCenter.softBorderColor
                cardColor: controlCenter.cardColor
                textFamily: controlCenter.textFamily
                playerTargetMode: controlCenter.playerTargetMode
                onPlayerTargetToggled: controlCenter.playerTargetMode = controlCenter.playerTargetMode === "Spotify" ? "All" : "Spotify"
            }
        }

        // Same reasoning as the left column: status and toggles stay top
        // aligned and the slider pair is pinned to the bottom, so its feet
        // land on the same line as the media panel and the session card.
        Item {
            id: rightColumn

            width: (bodyRow.width - bodyRow.spacing * 2) * controlCenter.rightColumnFraction
            height: parent.height

            Column {
                id: rightColumnTop

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Tokens.space3

                Item {
                    width: parent.width
                    // The runtime caption hangs below the chip rather than beside
                    // it: at this column's width a "2h 31m to full" alongside the
                    // VPN badge and the chip would elide down to nothing.
                    height: Tokens.controlLarge + (batteryTime.visible ? batteryTime.height + Tokens.space0 : 0)

                    VpnBadge {
                        anchors.left: parent.left
                        y: (Tokens.controlLarge - height) / 2
                        active: controlCenter.vpnActive
                        stateColor: controlCenter.stateColor
                        mutedTextColor: controlCenter.mutedTextColor
                        textColor: controlCenter.textColor
                        textFamily: controlCenter.textFamily
                    }

                    BatteryGauge {
                        id: batteryChip

                        anchors.right: parent.right
                        y: (Tokens.controlLarge - height) / 2
                        percentage: controlCenter.batteryPercentage
                        charging: controlCenter.batteryCharging
                        textColor: controlCenter.textColor
                        mutedTextColor: controlCenter.mutedTextColor
                        warningColor: controlCenter.warningColor
                        fillColor: controlCenter.accentColor
                        textFamily: controlCenter.textFamily
                    }

                    Text {
                        id: batteryTime

                        anchors.right: parent.right
                        anchors.top: batteryChip.bottom
                        anchors.topMargin: Tokens.space0
                        text: controlCenter.batteryTimeText
                        color: controlCenter.faintTextColor
                        font.family: controlCenter.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightBody
                        visible: text.length > 0
                    }
                }

                ToggleRow {
                    width: parent.width
                    theme: controlCenter
                    iconName: controlCenter.wifiEnabled ? "wifi" : "wifi-off"
                    title: "Wi-Fi"
                    status: controlCenter.wifiStatusText
                    active: controlCenter.wifiEnabled
                    onToggled: controlCenter.wifiToggleRequested()
                }

                ToggleRow {
                    width: parent.width
                    theme: controlCenter
                    iconName: "bluetooth"
                    title: "Bluetooth"
                    status: controlCenter.bluetoothEnabled ? controlCenter.bluetoothConnectedCount + (controlCenter.bluetoothConnectedCount === 1 ? " device" : " devices") : "Off"
                    active: controlCenter.bluetoothEnabled
                    onToggled: controlCenter.bluetoothToggleRequested()
                }
            }

            // Carded like the toggle rows above it. The bare sliders read as
            // two objects floating loose under the stack of cards rather than
            // as the third control in it, which is what made this column look
            // like it ran out partway down.
            //
            // Stretched between the toggles and the baseline rather than sized
            // by its own content. This column holds three things where the
            // left holds five, so whatever is left over lands here - and the
            // amount moves with the panel height *and* with whether UPower has
            // a runtime estimate to show above. Chasing that with a fixed
            // track height left an 82px hole the first time and would need
            // retuning on every layout change; the sliders are the one control
            // here that simply gets better with height, so they take it.
            SettingsCard {
                id: sliderCard

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.top: rightColumnTop.bottom
                anchors.topMargin: Tokens.space4
                cardRadius: Tokens.radiusRow
                fillColor: controlCenter.cardColor
                strokeColor: controlCenter.softBorderColor
                strokeWidth: Tokens.borderThin

                Row {
                    id: sliderRow

                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space5

                    VerticalSlider {
                        availableHeight: sliderCard.height - Tokens.padRow * 2
                        iconName: controlCenter.pwMuted ? "volume-x" : "volume-2"
                        value: controlCenter.pwVolume
                        muted: controlCenter.pwMuted
                        fillColor: controlCenter.accentColor
                        trackColor: controlCenter.softBorderColor
                        textColor: controlCenter.textColor
                        textFamily: controlCenter.textFamily
                        interactive: controlCenter.pwHasSink
                        onMoved: function(v) {
                            if (controlCenter.pwHasSink)
                                controlCenter.pwSink.audio.volume = v;
                        }
                    }

                    // Same color family as the volume slider above - both are
                    // "how much of this value is set", so they should read as
                    // the same kind of control and differ only by value, not
                    // by hue. tertiaryAccentColor stays reserved for gauge
                    // temperature instead of doing double duty here.
                    VerticalSlider {
                        availableHeight: sliderCard.height - Tokens.padRow * 2
                        iconName: "sun"
                        value: SystemMetrics.brightness
                        fillColor: controlCenter.accentColor
                        trackColor: controlCenter.softBorderColor
                        textColor: controlCenter.textColor
                        textFamily: controlCenter.textFamily
                        interactive: SystemMetrics.brightnessAvailable
                        onMoved: function(v) {
                            SystemMetrics.setBrightness(v);
                        }
                    }
                }
            }
        }
    }

    // Read-only-looking but clickable row: icon badge + title/status. The
    // card's own MouseArea owns the click so the whole row is a hit target -
    // there is no separate switch control. `toggled` only requests the flip;
    // actual state comes back down through `active` once the async
    // wifi/bluetooth script resolves. On/off is legible from the icon tint,
    // the badge fill density, and the status text color/title weight alone,
    // so it still reads at a glance without a knob. The card shell itself
    // (fill/stroke) stays in the same quiet, translucent language as the
    // weather/session cards regardless of `active` - only the content
    // inside signals state, so this row doesn't out-shout the rest of the
    // panel just because it's on.
    component ToggleRow: SettingsCard {
        id: toggleRow

        property var theme
        property string iconName: ""
        property string title: ""
        property string status: ""
        property bool active: false

        signal toggled()

        height: Tokens.rowHeight
        cardRadius: Tokens.radiusRow
        fillColor: toggleMouse.pressed ? Qt.darker(theme.cardColor, 1.08) : toggleMouse.containsMouse ? Qt.lighter(theme.cardColor, 1.12) : theme.cardColor
        strokeColor: toggleMouse.containsMouse ? theme.stateColor : theme.softBorderColor
        strokeWidth: Tokens.borderThin

        Behavior on fillColor {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Behavior on strokeColor {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Item {
            anchors.fill: parent
            anchors.margins: Tokens.padRow

            Rectangle {
                id: toggleBadge

                width: Tokens.tileSmall
                height: Tokens.tileSmall
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                radius: Tokens.radiusTile
                color: Qt.rgba(toggleRow.theme.stateColor.r, toggleRow.theme.stateColor.g, toggleRow.theme.stateColor.b, toggleRow.active ? 0.24 : 0.1)

                SvgIcon {
                    anchors.centerIn: parent
                    iconName: toggleRow.iconName
                    iconSize: Tokens.iconMedium
                    iconColor: toggleRow.active ? toggleRow.theme.stateColor : toggleRow.theme.mutedTextColor
                }
            }

            // No knob to anchor against anymore - the text column now runs
            // all the way to the card edge, which is what actually fixes
            // the "Blueto…" / "us_gbsw…" truncation (more than any font
            // change would).
            Column {
                anchors.left: toggleBadge.right
                anchors.leftMargin: Tokens.space2
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space0

                Text {
                    width: parent.width
                    text: toggleRow.title
                    color: toggleRow.theme.textColor
                    font.family: toggleRow.theme.textFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: toggleRow.active ? Tokens.weightTitle : Tokens.weightEmphasis
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: toggleRow.status
                    color: toggleRow.active ? toggleRow.theme.stateColor : toggleRow.theme.mutedTextColor
                    font.family: toggleRow.theme.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    elide: Text.ElideRight
                }
            }
        }

        MouseArea {
            id: toggleMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: toggleRow.toggled()
        }
    }

    // Square icon tile in the quick-action strip. Sized by its parent Row so
    // the four of them divide the column exactly, rather than each carrying a
    // width that has to be kept in sync with the count.
    //
    // Half of them are modes and half are one-shot actions, so `active` has to
    // read at 40px with no room for a label. Same cue as ToggleRow: the tile
    // is the badge here, so the tint that lands on the badge there lands on
    // the tile fill.
    //
    // Unlike ToggleRow each mode brings its own `activeColor` rather than all
    // of them sharing stateColor. Two unlabelled tiles side by side that light
    // up in the same colour tell you *a* mode is on but not which one; the
    // colour is the only thing distinguishing them at a glance, so it has to
    // say something about the mode itself.
    component QuickAction: SettingsCard {
        id: quickAction

        property string iconName: ""
        property string tooltipText: ""
        property bool active: false
        property color activeColor: controlCenter.stateColor
        // Reserved for the one action that cannot be undone by clicking again.
        property bool danger: false

        signal activated()

        readonly property color restFillColor: active ? Qt.rgba(activeColor.r, activeColor.g, activeColor.b, 0.22) : controlCenter.cardColor

        width: quickActions.tileSize
        height: quickActions.tileSize
        cardRadius: Tokens.radiusTile
        fillColor: quickActionMouse.pressed ? Qt.darker(restFillColor, 1.08) : quickActionMouse.containsMouse ? Qt.lighter(restFillColor, 1.12) : restFillColor
        strokeColor: quickActionMouse.containsMouse ? (danger ? controlCenter.warningColor : activeColor) : active ? Qt.rgba(activeColor.r, activeColor.g, activeColor.b, 0.45) : controlCenter.softBorderColor
        strokeWidth: Tokens.borderThin

        Behavior on fillColor {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Behavior on strokeColor {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        SvgIcon {
            anchors.centerIn: parent
            iconName: quickAction.iconName
            iconSize: Tokens.iconMedium
            // Danger only colours on hover: a permanently red power button
            // would be the loudest thing in a panel full of quiet cards.
            iconColor: quickAction.danger && quickActionMouse.containsMouse ? controlCenter.warningColor : quickAction.active ? quickAction.activeColor : controlCenter.textColor
        }

        MinimalTooltip {
            text: quickAction.tooltipText
            // Upward: these tiles sit on the panel's bottom edge.
            direction: "top"
            visible: quickActionMouse.containsMouse && text.length > 0
            backgroundColor: controlCenter.backgroundColor
            borderColor: controlCenter.borderColor
            textColor: controlCenter.textColor
            textFamily: controlCenter.textFamily
        }

        MouseArea {
            id: quickActionMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: quickAction.activated()
        }
    }

    // A throughput readout over its own rolling graph. Uncarded on purpose,
    // like the gauges above it: the sparkline's baseline already delimits the
    // row, and a card outline around each would out-weigh the CPU/MEM pair
    // these sit under.
    //
    // `detail` is the slow-moving companion figure (disk fill, interface
    // name) and `value` the live rate, so the row answers "how full" and
    // "how busy" without the two competing for the same slot.
    component MetricGraph: Column {
        id: metricGraph

        property string label: ""
        property string detail: ""
        property string value: ""
        property var values: []
        property bool available: true
        property real minimumScale: 1
        property color lineColor: controlCenter.accentColor

        spacing: Tokens.space0

        Row {
            width: parent.width
            spacing: Tokens.space1

            Text {
                id: metricGraphLabel

                text: metricGraph.label
                color: controlCenter.textColor
                font.family: controlCenter.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightTitle
                font.letterSpacing: 0.4
            }

            Text {
                id: metricGraphDetail

                text: metricGraph.detail
                color: controlCenter.faintTextColor
                font.family: controlCenter.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightBody
            }

            Text {
                // Takes whatever the two labels left behind rather than a
                // fixed share, so a long interface name shortens the rate
                // instead of overlapping it.
                width: parent.width - metricGraphLabel.implicitWidth - metricGraphDetail.implicitWidth - parent.spacing * 2
                text: metricGraph.value
                color: controlCenter.mutedTextColor
                font.family: controlCenter.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightBody
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
            }
        }

        Sparkline {
            width: parent.width
            height: Tokens.sparklineHeight
            values: metricGraph.values
            capacity: SystemMetrics.historyLength
            minimumScale: metricGraph.minimumScale
            available: metricGraph.available
            lineColor: metricGraph.lineColor
            baselineColor: controlCenter.softBorderColor
        }
    }

    // Vertical fill track (volume/brightness). Drag or click anywhere in
    // the track to set `value` immediately - no separate thumb, matching
    // the flat style of the toggle rows above.
    //
    // The icon lives *inside* the bottom of the track and the reading sits
    // above it, rather than both hanging under the track as a caption row.
    // The track is the control; a caption beside it made the icon look like a
    // legend for a chart. That also lets the track be wide enough to be a
    // comfortable drag target without a 26px ribbon carrying a 14px glyph
    // underneath it.
    component VerticalSlider: Column {
        id: slider

        property string iconName: ""
        property real value: 0
        // Distinct from `value === 0`: a muted sink can sit at any volume
        // internally, and even at true zero the readout should say why
        // rather than look like a stuck/disconnected control.
        property bool muted: false
        property color fillColor: "#8FEA63"
        property color trackColor: "#22FFFFFF"
        property color textColor: "#E7ECD8"
        property string textFamily: "SF Pro Text"
        property bool interactive: true
        // What the enclosing card can give this control. The track takes
        // whatever is left after the readout above it, so the caller does not
        // have to know how tall that readout is.
        property int availableHeight: 0

        signal moved(real value)

        spacing: Tokens.space2

        Text {
            id: sliderReadout

            width: Tokens.sliderTrackWidth
            horizontalAlignment: Text.AlignHCenter
            text: slider.muted ? "Muted" : Math.round(slider.value * 100) + "%"
            color: slider.textColor
            font.family: slider.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightEmphasis
            elide: Text.ElideRight
            opacity: slider.interactive ? 1 : 0.4
        }

        // Pill the track's layer is masked to. A sibling rather than a child:
        // it must not be part of the layer it is masking.
        Rectangle {
            id: trackMask

            width: Tokens.sliderTrackWidth
            height: track.height
            radius: width / 2
            visible: false
            layer.enabled: true
        }

        Rectangle {
            id: track

            // Fill height measured from the bottom, which is what decides
            // whether the icon below is sitting on the fill or on the empty
            // track - and therefore which colour it has to be to stay legible.
            readonly property real fillHeight: height * slider.value
            readonly property bool iconOnFill: fillHeight > Tokens.space3 + Tokens.iconMedium / 2

            anchors.horizontalCenter: parent.horizontalCenter
            width: Tokens.sliderTrackWidth
            height: Math.max(Tokens.sliderTrackHeight, slider.availableHeight - sliderReadout.height - slider.spacing)
            // Full pill. The cards around this are rounded rectangles, but a
            // track is a single continuous run rather than a container, and a
            // partial radius on something this narrow reads as a mistake.
            radius: width / 2
            color: trackMouse.containsMouse ? Qt.lighter(slider.trackColor, 1.5) : slider.trackColor
            opacity: slider.interactive ? 1 : 0.4
            // `clip: true` clips to the bounding RECT, not to the rounded
            // corners, so it cannot hold the fill inside the pill on its own -
            // below ~10% Qt clamps the fill's corner radius to half its own
            // height, which makes its bottom corners far squarer than the
            // track's and pushes them out past the outline. The layer mask
            // below is what actually confines it; the clip stays because the
            // mask only rounds what is already inside the layer's bounds.
            clip: true
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: trackMask
            }

            Behavior on color {
                ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: track.fillHeight
                radius: track.radius
                color: slider.fillColor

                Behavior on height {
                    NumberAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                }
            }

            SvgIcon {
                // SvgIcon anchors itself to its parent's verticalCenter by
                // default; leaving that set alongside a bottom anchor is the
                // "cannot specify both" case Qt warns about and drops.
                anchors.verticalCenter: undefined
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.space3
                iconName: slider.iconName
                iconSize: Tokens.iconMedium
                // Flips as the fill passes the glyph's own midline: over the
                // accent fill the panel's light text colour has almost no
                // contrast left.
                iconColor: track.iconOnFill ? Qt.darker(slider.fillColor, 4) : slider.textColor

                Behavior on iconColor {
                    ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                }
            }

            MouseArea {
                id: trackMouse

                anchors.fill: parent
                hoverEnabled: true
                enabled: slider.interactive
                cursorShape: Qt.PointingHandCursor
                onPressed: function(mouse) {
                    slider.moved(Math.max(0, Math.min(1, 1 - mouse.y / height)));
                }
                onPositionChanged: function(mouse) {
                    if (pressed)
                        slider.moved(Math.max(0, Math.min(1, 1 - mouse.y / height)));
                }
            }
        }
    }
}

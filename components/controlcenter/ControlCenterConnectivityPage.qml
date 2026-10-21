import QtQuick
import Qt5Compat.GraphicalEffects
import ".."

Item {
    id: wifiPage

    property var host
    readonly property var link: ConnectivityService.wifiLink
    readonly property bool radioOn: ConnectivityService.wifiEnabled
    readonly property bool connected: radioOn && (ConnectivityService.wifiLinkReady ? link.connected : ConnectivityService.wifiConnected)
    readonly property bool connecting: radioOn && ConnectivityService.wifiBusy && ConnectivityService.wifiPendingAction === "connect"
    readonly property string linkName: connected ? (link.ssid || ConnectivityService.wifiStatusText) : connecting ? ConnectivityService.wifiPendingSsid : radioOn ? "No active network" : "Wireless offline"
    property string usernameDraft: ""
    property string passwordDraft: ""
    property bool passwordRevealed: false

    // Signal of the connected network, from the sorted scan list ("" when none).
    readonly property string activeSignal: {
        const n = ConnectivityService.wifiNetworks.find(network => network.active);
        return n ? n.signal : "";
    }

    // 4-step Lucide set; thresholds are percent of signal strength.
    function signalIcon(percent) {
        const p = parseInt(percent);
        if (isNaN(p))
            return "wifi-zero";
        return p >= 75 ? "wifi" : p >= 50 ? "wifi-high" : p >= 25 ? "wifi-low" : "wifi-zero";
    }

    // dBm bands: -60 and above is good, -70 and above fair, below that poor.
    function signalQualityColor(dbm) {
        if (dbm === null || dbm === undefined)
            return host.faintTextColor;
        return dbm >= -60 ? host.secondaryAccentColor : dbm >= -70 ? host.accentColor : host.warningColor;
    }

    function keepRowVisible(row) {
        networkFlickable.contentY = Math.max(0, Math.min(networkFlickable.contentHeight - networkFlickable.height,
            Math.max(row.y + row.height - networkFlickable.height, Math.min(networkFlickable.contentY, row.y))));
    }

    Connections {
        target: ConnectivityService
        function onWifiPasswordRequested() {
            wifiPage.passwordDraft = "";
            wifiPage.passwordRevealed = false;
            Qt.callLater(() => {
                if (!wifiPage.visible)
                    return;
                for (let i = 0; i < networkRepeater.count; ++i) {
                    const row = networkRepeater.itemAt(i);
                    if (row && row.prompt)
                        row.focusPassword();
                }
            });
        }
        function onWifiPasswordSsidChanged() {
            if (ConnectivityService.wifiPasswordSsid.length === 0) {
                wifiPage.usernameDraft = "";
                wifiPage.passwordDraft = "";
                wifiPage.passwordRevealed = false;
            }
        }
    }

    ControlCenterPageHeader {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        host: wifiPage.host
        title: "Wi-Fi"

        ControlCenterSmallButton {
            host: wifiPage.host
            label: ConnectivityService.wifiScanBusy ? "Scanning…" : "Scan"
            iconName: "refresh-cw"
            enabled: wifiPage.radioOn && !ConnectivityService.wifiScanBusy && !ConnectivityService.wifiBusy
            onClicked: ConnectivityService.refreshWifiNetworks(true)
        }

        ControlCenterSmallButton {
            host: wifiPage.host
            label: "AP Mode"
            iconName: "radio-tower"
            selected: ConnectivityService.apActive
            enabled: ConnectivityService.apStatusReady && !ConnectivityService.apBusy
                && (ConnectivityService.apActive || ConnectivityService.apCapable)
            onClicked: ConnectivityService.toggleAp()
        }

        ToggleSwitch {
            id: radioToggle
            width: Tokens.controlLarge
            height: Tokens.space5
            checked: wifiPage.radioOn
            interactive: ConnectivityService.ready && !ConnectivityService.wifiBusy
            onColor: wifiPage.host.accentColor
            offColor: wifiPage.host.panelOffFillColor
            knobColor: checked ? wifiPage.host.panelBackgroundColor : wifiPage.host.mutedTextColor
            activeFocusOnTab: true
            Accessible.role: Accessible.CheckBox
            Accessible.name: "Wi-Fi radio"
            Accessible.checked: checked
            Accessible.onPressAction: { if (interactive) ConnectivityService.toggleWifi(); }
            Keys.onPressed: event => {
                if (interactive && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                    ConnectivityService.toggleWifi();
                    event.accepted = true;
                }
            }
            onToggled: ConnectivityService.toggleWifi()
            Rectangle {
                anchors.fill: parent
                anchors.margins: -Tokens.borderThick
                radius: Tokens.radiusTile
                color: "transparent"
                border.width: Tokens.borderThin
                border.color: wifiPage.host.accentColor
                visible: radioToggle.activeFocus
            }
        }
    }

    ControlCenterCard {
        id: summaryCard
        anchors.left: parent.left
        anchors.top: header.bottom
        anchors.topMargin: Tokens.space3
        anchors.bottom: parent.bottom
        width: Tokens.wifiSummaryWidth
        host: wifiPage.host

        Column {
            id: summaryTop
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padCard
            spacing: Tokens.space3

            Column {
                width: parent.width
                spacing: Tokens.space0

                Item {
                    width: parent.width
                    height: Tokens.space4
                    ControlCenterSectionLabel {
                        anchors.left: parent.left
                        anchors.right: linkGlyph.left
                        anchors.rightMargin: Tokens.space2
                        host: wifiPage.host
                        label: "Active link"
                    }
                    SvgIcon {
                        id: linkGlyph
                        anchors.right: parent.right
                        iconName: wifiPage.radioOn ? wifiPage.signalIcon(wifiPage.activeSignal) : "wifi-off"
                        iconSize: Tokens.iconSmall
                        iconColor: wifiPage.connected || wifiPage.connecting ? wifiPage.host.accentColor : wifiPage.host.faintTextColor
                    }
                }
                Text {
                    width: parent.width
                    height: Tokens.space5
                    text: wifiPage.linkName
                    color: wifiPage.host.textColor
                    font.family: wifiPage.host.titleFamily
                    font.pixelSize: Tokens.textBodyLarge
                    font.weight: Tokens.weightTitle
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    height: Tokens.space4
                    text: !ConnectivityService.ready ? "Checking…" : wifiPage.connecting ? "Connecting…" : wifiPage.connected ? "Connected" : wifiPage.radioOn ? "Disconnected" : "Radio off"
                    color: wifiPage.connected || wifiPage.connecting ? wifiPage.host.accentColor : wifiPage.host.mutedTextColor
                    font.family: wifiPage.host.textFamily
                    font.pixelSize: Tokens.textCaption
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    height: Tokens.space4
                    text: !wifiPage.radioOn ? "Wireless adapter disabled" : wifiPage.connected ? [wifiPage.link.band, wifiPage.link.channel ? "Channel " + wifiPage.link.channel : ""].filter(Boolean).join(" · ") || "—" : wifiPage.link.iface || "—"
                    color: wifiPage.host.faintTextColor
                    font.family: wifiPage.host.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.features: { "tnum": 1 }
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                width: parent.width
                height: Tokens.borderThin
                color: wifiPage.host.softBorderColor
            }

            Row {
                width: parent.width
                height: Tokens.space4 + Tokens.space1 + Tokens.space5
                spacing: Tokens.space3
                LinkMetric {
                    width: (parent.width - parent.spacing) / 2
                    label: "Signal"
                    value: wifiPage.connected && wifiPage.link.signalDbm !== null ? String(wifiPage.link.signalDbm) : "—"
                    unit: "dBm"
                    valueColor: wifiPage.signalQualityColor(wifiPage.connected ? wifiPage.link.signalDbm : null)
                }
                LinkMetric {
                    width: (parent.width - parent.spacing) / 2
                    label: "Link rate"
                    valueColor: wifiPage.host.textColor
                    value: wifiPage.connected && wifiPage.link.linkRate !== null ? String(Math.round(wifiPage.link.linkRate)) : "—"
                    unit: "Mbps"
                }
            }

            Column {
                width: parent.width
                spacing: Tokens.space1
                Item {
                    width: parent.width
                    height: Tokens.space4
                    Text {
                        anchors.left: parent.left
                        text: "Signal / 60 sec"
                        color: wifiPage.host.faintTextColor
                        font.family: wifiPage.host.textFamily
                        font.pixelSize: Tokens.textCaption
                    }
                    Text {
                        anchors.right: parent.right
                        text: wifiPage.connected && wifiPage.link.signalDbm !== null ? wifiPage.link.signalDbm + " dBm" : "—"
                        color: wifiPage.signalQualityColor(wifiPage.connected ? wifiPage.link.signalDbm : null)
                        font.family: wifiPage.host.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.features: { "tnum": 1 }
                    }
                }
                Canvas {
                    id: signalGraph
                    width: parent.width
                    height: Tokens.wifiSignalGraphHeight
                    property var samples: wifiPage.connected ? ConnectivityService.wifiSignalHistory : []
                    property color lineColor: wifiPage.host.secondaryAccentColor
                    property color gridColor: wifiPage.host.softBorderColor
                    onSamplesChanged: requestPaint()
                    onLineColorChanged: requestPaint()
                    onGridColorChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.lineWidth = Tokens.borderThin;
                        ctx.strokeStyle = gridColor;
                        for (let i = 1; i <= Tokens.wifiSignalGridLines; ++i) {
                            const y = (height - Tokens.borderThin) * i / Tokens.wifiSignalGridLines;
                            ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(width, y); ctx.stroke();
                        }
                        // The fixed dBm scale and right-aligned 60 slots keep
                        // reconnects and missing driver samples honest.
                        const points = samples.map((value, i) => value === null ? null : ({
                            x: (ConnectivityService.wifiSignalSampleCount - samples.length + i) * width / (ConnectivityService.wifiSignalSampleCount - 1),
                            y: Tokens.borderThin + (height - Tokens.borderThick) * (1 - Math.max(0, Math.min(1, (value + 100) / 70)))
                        }));
                        let start = 0;
                        while (start < points.length) {
                            if (points[start] === null) { ++start; continue; }
                            let end = start;
                            while (end + 1 < points.length && points[end + 1] !== null) ++end;
                            ctx.beginPath(); ctx.moveTo(points[start].x, height);
                            for (let i = start; i <= end; ++i) ctx.lineTo(points[i].x, points[i].y);
                            ctx.lineTo(points[end].x, height); ctx.closePath();
                            // Vertical fade of the line colour: 0.28 alpha at the top (area fill), 0 at the baseline.
                            const fill = ctx.createLinearGradient(0, 0, 0, height);
                            const rgb = Math.round(lineColor.r * 255) + "," + Math.round(lineColor.g * 255) + "," + Math.round(lineColor.b * 255);
                            fill.addColorStop(0, "rgba(" + rgb + ",0.28)");
                            fill.addColorStop(1, "rgba(" + rgb + ",0)");
                            ctx.fillStyle = fill; ctx.fill();
                            ctx.beginPath(); ctx.moveTo(points[start].x, points[start].y);
                            for (let i = start + 1; i <= end; ++i) ctx.lineTo(points[i].x, points[i].y);
                            ctx.strokeStyle = lineColor; ctx.stroke();
                            start = end + 1;
                        }
                    }
                }
            }
        }

        // Feedback occupies a fixed gap between telemetry and link details,
        // preserving the full nearby-network viewport through every state.
        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: summaryTop.bottom
            anchors.leftMargin: Tokens.padCard
            anchors.rightMargin: Tokens.padCard
            anchors.topMargin: Tokens.space2
            height: Tokens.space4
            text: ConnectivityService.actionStatus || ConnectivityService.wifiListMessage
            color: ConnectivityService.wifiBusy ? wifiPage.host.accentColor : wifiPage.host.mutedTextColor
            font.family: wifiPage.host.textFamily
            font.pixelSize: Tokens.textCaption
            elide: Text.ElideRight
        }

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
            spacing: Tokens.space2
            InfoRow { width: parent.width; label: "IP address"; value: wifiPage.connected ? wifiPage.link.ipv4 || "—" : "—" }
            InfoRow { width: parent.width; label: "Security"; value: wifiPage.connected ? wifiPage.link.security || "—" : "—" }
            InfoRow { width: parent.width; label: "Interface"; value: wifiPage.link.iface || "—" }
        }
    }

    ControlCenterCard {
        anchors.left: summaryCard.right
        anchors.leftMargin: Tokens.space3
        anchors.right: parent.right
        anchors.top: summaryCard.top
        anchors.bottom: summaryCard.bottom
        host: wifiPage.host

        ControlCenterSectionLabel {
            id: networksLabel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padCard
            host: wifiPage.host
            label: "Nearby networks"
            countText: String(wifiPage.radioOn ? ConnectivityService.wifiNetworkModel.count : 0).padStart(2, "0")
        }

        Rectangle {
            id: statusBanner
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: networksLabel.bottom
            anchors.leftMargin: Tokens.padCard
            anchors.rightMargin: Tokens.padCard
            anchors.topMargin: Tokens.padCard
            // Content height plus the border on both sides.
            height: !visible ? 0 : (ConnectivityService.apActive
                ? Tokens.space4 + Tokens.space1 + Tokens.tileSmall : Tokens.space4 * 2) + Tokens.borderThin * 2
            visible: ConnectivityService.apBusy
                || (ConnectivityService.apActive && ConnectivityService.apStatusReady)
                || (!ConnectivityService.apActive && !ConnectivityService.apCapable && ConnectivityService.apStatusReady
                    && wifiPage.radioOn && ConnectivityService.apMessage.length > 0)
            radius: Tokens.radiusTile
            color: wifiPage.host.panelMutedCardColor
            border.width: Tokens.borderThin
            border.color: wifiPage.host.softBorderColor

            // Warning for a channel mismatch, info for every other state.
            SvgIcon {
                id: bannerIcon
                readonly property bool firstRowOnly: ConnectivityService.apBusy || ConnectivityService.apActive
                anchors.verticalCenter: undefined
                anchors.left: parent.left
                anchors.leftMargin: Tokens.space2
                y: bannerColumn.y + ((firstRowOnly ? Tokens.space4 : bannerColumn.height) - height) / 2
                iconName: ConnectivityService.apMismatch && ConnectivityService.apActive ? "circle-alert" : "info"
                iconSize: Tokens.iconSmall
                iconColor: iconName === "circle-alert" ? wifiPage.host.warningColor : wifiPage.host.mutedTextColor
            }

            Column {
                id: bannerColumn
                anchors.left: bannerIcon.right
                anchors.leftMargin: Tokens.space2
                anchors.right: parent.right
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space1

                Item {
                    width: parent.width
                    height: Tokens.space4
                    visible: ConnectivityService.apBusy || ConnectivityService.apActive

                    Rectangle {
                        id: apModeDot
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.space1
                        height: width
                        radius: width / 2
                        color: wifiPage.host.accentColor
                        visible: ConnectivityService.apActive && !ConnectivityService.apBusy && !ConnectivityService.apMismatch
                    }

                    Text {
                        id: apLineText
                        anchors.left: parent.left
                        anchors.leftMargin: apModeDot.visible ? Tokens.space2 : 0
                        anchors.right: apClientText.visible ? apClientText.left : parent.right
                        anchors.rightMargin: apClientText.visible ? Tokens.space2 : 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: ConnectivityService.apBusy ? "Waiting for authorization…"
                            : ConnectivityService.apMismatch ? "AP Mode channel changed — turn it off"
                            : "AP Mode on · " + ConnectivityService.apSsid
                        color: ConnectivityService.apBusy ? wifiPage.host.mutedTextColor
                            : ConnectivityService.apMismatch ? (wifiPage.host.warningColor || wifiPage.host.accentColor)
                            : wifiPage.host.textColor
                        font.family: wifiPage.host.textFamily
                        font.pixelSize: Tokens.textCaption
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        id: apClientText
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: ConnectivityService.apActive && !ConnectivityService.apBusy && !ConnectivityService.apMismatch
                        text: ConnectivityService.apClients + (ConnectivityService.apClients === 1 ? " client" : " clients")
                        color: wifiPage.host.mutedTextColor
                        font.family: wifiPage.host.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.features: { "tnum": 1 }
                    }
                }

                Text {
                    width: parent.width
                    height: Tokens.space4 * 2
                    visible: !ConnectivityService.apActive && !ConnectivityService.apBusy
                    text: ConnectivityService.apMessage
                    color: wifiPage.host.mutedTextColor
                    font.family: wifiPage.host.textFamily
                    font.pixelSize: Tokens.textCaption
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    verticalAlignment: Text.AlignVCenter
                }

                Item {
                    width: parent.width
                    height: Tokens.tileSmall
                    visible: ConnectivityService.apActive

                    Text {
                        id: passwordLabel
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Password"
                        color: wifiPage.host.faintTextColor
                        font.family: wifiPage.host.textFamily
                        font.pixelSize: Tokens.textCaption
                    }

                    Text {
                        anchors.left: passwordLabel.right
                        anchors.leftMargin: Tokens.space2
                        anchors.right: passphraseButton.left
                        anchors.rightMargin: Tokens.space2
                        anchors.verticalCenter: parent.verticalCenter
                        text: ConnectivityService.apPassphraseVisible ? ConnectivityService.apPassphrase : "••••••••••••"
                        color: wifiPage.host.faintTextColor
                        font.family: wifiPage.host.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.features: { "tnum": 1 }
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    // No copy action: clipboard history would retain the AP password.
                    ControlCenterSmallButton {
                        id: passphraseButton
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        host: wifiPage.host
                        label: ConnectivityService.apPassphraseVisible ? "Hide" : "Show"
                        onClicked: ConnectivityService.apPassphraseVisible
                            ? ConnectivityService.hideApPassphrase() : ConnectivityService.revealApPassphrase()
                    }
                }
            }
        }

        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: statusBanner.visible ? statusBanner.bottom : networksLabel.bottom
            anchors.topMargin: statusBanner.visible ? Tokens.space2 : Tokens.padCard
            anchors.bottom: parent.bottom
            anchors.leftMargin: Tokens.padCard
            anchors.rightMargin: Tokens.padCard
            anchors.bottomMargin: Tokens.padCard
            clip: true

            Flickable {
                id: networkFlickable
                anchors.fill: parent
                contentHeight: networkList.height
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                // Alpha mask instead of a painted overlay: the card behind is translucent.
                layer.enabled: true
                layer.effect: OpacityMask { maskSource: fadeMask }
                Column {
                    id: networkList
                    width: parent.width
                    spacing: Tokens.space3
                    visible: wifiPage.radioOn
                    Repeater {
                        id: networkRepeater
                        model: ConnectivityService.wifiNetworkModel
                        NetworkRow { width: networkList.width }
                    }
                    // Keeps the last card's border off the viewport edge at the end of the scroll.
                    Item { width: networkList.width; height: Tokens.space2 }
                }
            }

            Text {
                anchors.fill: parent
                visible: !wifiPage.radioOn || ConnectivityService.wifiNetworkModel.count === 0
                text: !ConnectivityService.ready ? "Checking Wi-Fi…" : !wifiPage.radioOn ? "Wi-Fi is off" : ConnectivityService.wifiListMessage || (ConnectivityService.wifiScanBusy ? "Scanning for networks…" : "No networks found")
                color: wifiPage.host.mutedTextColor
                font.family: wifiPage.host.textFamily
                font.pixelSize: Tokens.textBody
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
            }

            Rectangle {
                id: fadeMask
                anchors.fill: networkFlickable
                visible: false
                readonly property real fadeStop: Math.min(0.5, Tokens.space4 / Math.max(1, height))
                readonly property bool fadeTop: networkFlickable.contentY > Tokens.borderThin
                readonly property bool fadeBottom: networkFlickable.contentY < networkFlickable.contentHeight - networkFlickable.height - Tokens.borderThin
                gradient: Gradient {
                    GradientStop { position: 0; color: fadeMask.fadeTop ? "transparent" : "black" }
                    GradientStop { position: fadeMask.fadeStop; color: "black" }
                    GradientStop { position: 1 - fadeMask.fadeStop; color: "black" }
                    GradientStop { position: 1; color: fadeMask.fadeBottom ? "transparent" : "black" }
                }
            }
        }

    }

    component LinkMetric: Column {
        id: metric
        property string label
        property string value
        property string unit
        property color valueColor: wifiPage.host.textColor
        spacing: Tokens.space1
        ControlCenterSectionLabel { width: parent.width; host: wifiPage.host; label: metric.label }
        Row {
            spacing: Tokens.space2
            Text {
                id: metricValue
                text: metric.value
                color: metric.valueColor
                font.family: wifiPage.host.textFamily
                font.pixelSize: Tokens.textTitle
                font.weight: Tokens.weightTitle
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.baseline: metricValue.baseline
                text: metric.unit
                color: metric.valueColor
                font.family: wifiPage.host.textFamily
                font.pixelSize: Tokens.textCaption
            }
        }
    }

    component InfoRow: Item {
        id: info
        property string label
        property string value
        height: Tokens.space4
        Text {
            id: infoLabel
            anchors.left: parent.left
            text: info.label
            color: wifiPage.host.faintTextColor
            font.family: wifiPage.host.textFamily
            font.pixelSize: Tokens.textCaption
        }
        Text {
            anchors.left: infoLabel.right
            anchors.leftMargin: Tokens.space2
            anchors.right: parent.right
            text: info.value
            horizontalAlignment: Text.AlignRight
            color: wifiPage.host.textColor
            font.family: wifiPage.host.textFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
            elide: Text.ElideRight
        }
    }

    component NetworkRow: Rectangle {
        id: networkRow
        required property string ssid
        required property bool active
        required property bool saved
        required property bool secured
        required property string signal
        required property string security
        required property string band
        required property string frequency
        readonly property bool pending: ConnectivityService.wifiBusy && ConnectivityService.wifiPendingSsid === ssid && ConnectivityService.wifiPendingBand === band
        readonly property bool prompt: ConnectivityService.wifiPasswordSsid === ssid && ConnectivityService.wifiPasswordBand === band
        readonly property string status: pending ? (ConnectivityService.wifiPendingAction === "forget" ? "Forgetting…" : ConnectivityService.wifiPendingAction === "disconnect" ? "Disconnecting…" : "Connecting…") : prompt ? (ConnectivityService.wifiPasswordEnterprise ? "Sign-in required" : "Password required") : active ? "Connected" : saved ? "Saved network" : secured ? "Secured" : "Open network"

        readonly property bool showPill: active && !pending && !prompt
        readonly property bool rowHovered: rowHover.hovered

        function focusPassword() {
            if (ConnectivityService.wifiPasswordEnterprise && wifiPage.usernameDraft.length === 0)
                usernameInput.forceActiveFocus();
            else
                passwordInput.forceActiveFocus();
            wifiPage.keepRowVisible(networkRow);
        }

        function cancelPassword() {
            forceActiveFocus();
            ConnectivityService.closeWifiPasswordPrompt();
        }

        function activate() {
            if (!wifiPage.radioOn || ConnectivityService.wifiBusy)
                return;
            if (prompt)
                focusPassword();
            else
                ConnectivityService.connectWifi({ ssid: ssid, band: band, active: active, saved: saved, secured: secured, security: security });
        }

        height: Tokens.rowHeight + (prompt ? passwordForm.height + Tokens.padCard : 0)
        radius: Tokens.radiusRow
        color: active || prompt || pending ? wifiPage.host.panelActiveFillColor : wifiPage.host.panelMutedCardColor
        border.width: Tokens.borderThin
        border.color: activeFocus || prompt || pending ? wifiPage.host.accentColor : active ? wifiPage.host.panelActiveBorderColor : wifiPage.host.softBorderColor
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: ssid + ", " + status + (active ? ", disconnect" : ", connect")
        Accessible.onPressAction: activate()
        onActiveFocusChanged: { if (activeFocus) wifiPage.keepRowVisible(networkRow); }
        onPromptChanged: {
            if (!prompt && (usernameInput.activeFocus || passwordInput.activeFocus))
                forceActiveFocus();
        }
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                activate();
                event.accepted = true;
            }
        }

        HoverHandler { id: rowHover }

        MouseArea {
            anchors.left: parent.left
            anchors.right: rowActions.left
            height: Tokens.rowHeight
            cursorShape: Qt.PointingHandCursor
            onClicked: { networkRow.forceActiveFocus(Qt.MouseFocusReason); networkRow.activate(); }
        }
        SvgIcon {
            id: networkGlyph
            anchors.left: parent.left
            anchors.leftMargin: Tokens.padCard
            anchors.verticalCenter: undefined
            y: (Tokens.rowHeight - height) / 2
            iconName: wifiPage.signalIcon(networkRow.signal)
            iconSize: Tokens.iconSmall
            iconColor: networkRow.active ? wifiPage.host.accentColor : wifiPage.host.mutedTextColor
        }
        Column {
            anchors.left: networkGlyph.right
            anchors.leftMargin: Tokens.space2
            anchors.right: rowActions.left
            anchors.rightMargin: Tokens.space2
            y: (Tokens.rowHeight - height) / 2
            spacing: Tokens.space0
            Item {
                width: parent.width
                height: ssidText.implicitHeight
                Text {
                    id: ssidText
                    width: Math.min(implicitWidth, parent.width - (connectedPill.visible ? connectedPill.width + Tokens.space2 : 0))
                    text: networkRow.ssid
                    color: wifiPage.host.textColor
                    font.family: wifiPage.host.textFamily
                    font.pixelSize: Tokens.textSmall
                    font.weight: Tokens.weightTitle
                    elide: Text.ElideRight
                }
                Rectangle {
                    id: connectedPill
                    anchors.left: ssidText.right
                    anchors.leftMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    visible: networkRow.showPill
                    width: pillText.implicitWidth + Tokens.space2 * 2
                    height: pillText.implicitHeight + Tokens.space0 * 2
                    radius: Tokens.radiusChip
                    color: Qt.alpha(wifiPage.host.accentColor, 0.16)
                    Text {
                        id: pillText
                        anchors.centerIn: parent
                        text: "Connected"
                        color: wifiPage.host.accentColor
                        font.family: wifiPage.host.textFamily
                        font.pixelSize: Tokens.textCaption
                    }
                }
            }
            Text {
                width: parent.width
                // The connected state is the pill; the status line keeps only the band.
                text: [networkRow.showPill ? "" : networkRow.status, networkRow.band ? networkRow.band + " GHz" : ""].filter(Boolean).join(" · ")
                color: networkRow.pending || networkRow.prompt ? wifiPage.host.accentColor : wifiPage.host.mutedTextColor
                font.family: wifiPage.host.textFamily
                font.pixelSize: Tokens.textCaption
                font.features: { "tnum": 1 }
                elide: Text.ElideRight
            }
        }
        Row {
            id: rowActions
            anchors.right: parent.right
            anchors.rightMargin: Tokens.padCard
            y: (Tokens.rowHeight - height) / 2
            spacing: Tokens.space2
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space1
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: networkRow.signal.length > 0 ? networkRow.signal + "%" : "—"
                    color: wifiPage.host.faintTextColor
                    font.family: wifiPage.host.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.features: { "tnum": 1 }
                }
                SvgIcon {
                    visible: networkRow.secured
                    iconName: "lock"
                    iconSize: Tokens.iconSmall
                    iconColor: wifiPage.host.faintTextColor
                }
            }
            ControlCenterIconButton {
                id: forgetButton
                host: wifiPage.host
                // Faint resting fill only while the row is hovered or focused; hover/press wash on top.
                backgroundColor: networkRow.rowHovered || networkRow.activeFocus || activeFocus
                    ? Qt.rgba(wifiPage.host.offFillColor.r, wifiPage.host.offFillColor.g, wifiPage.host.offFillColor.b, wifiPage.host.offFillColor.a * 0.5)
                    : "transparent"
                hoverColor: wifiPage.host.panelMutedCardColor
                pressedColor: wifiPage.host.cardWash(wifiPage.host.panelMutedCardColor, 0.10)
                visible: networkRow.saved
                buttonSize: Tokens.controlSmall
                iconSize: Tokens.iconSmall
                iconName: "trash-2"
                tooltipText: "Forget " + networkRow.ssid
                iconColor: wifiPage.host.mutedTextColor
                enabled: wifiPage.radioOn && !ConnectivityService.wifiBusy
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: tooltipText
                Accessible.onPressAction: { if (enabled) ConnectivityService.forgetWifi(networkRow.ssid); }
                Keys.onPressed: event => {
                    if (enabled && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                        ConnectivityService.forgetWifi(networkRow.ssid);
                        event.accepted = true;
                    }
                }
                onClicked: ConnectivityService.forgetWifi(networkRow.ssid)
                onActiveFocusChanged: { if (activeFocus) wifiPage.keepRowVisible(networkRow); }
                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusTile
                    color: "transparent"
                    border.width: Tokens.borderThin
                    border.color: wifiPage.host.accentColor
                    visible: parent.activeFocus
                }
            }
        }

        Column {
            id: passwordForm
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Tokens.padCard
            anchors.rightMargin: Tokens.padCard
            y: Tokens.rowHeight
            spacing: Tokens.space2
            visible: networkRow.prompt
            Text {
                width: parent.width
                height: Tokens.space4
                text: ConnectivityService.wifiPasswordError || (ConnectivityService.wifiPasswordEnterprise ? "Sign in to " : "Password for ") + networkRow.ssid
                color: ConnectivityService.wifiPasswordError ? wifiPage.host.warningColor : wifiPage.host.mutedTextColor
                font.family: wifiPage.host.textFamily
                font.pixelSize: Tokens.textCaption
                elide: Text.ElideRight
            }
            Rectangle {
                visible: ConnectivityService.wifiPasswordEnterprise
                width: parent.width
                height: Tokens.controlMedium
                radius: Tokens.radiusTile
                color: wifiPage.host.panelBackgroundAltColor
                border.width: Tokens.borderThin
                border.color: usernameInput.activeFocus ? wifiPage.host.accentColor : wifiPage.host.softBorderColor
                TextInput {
                    id: usernameInput
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padCard
                    anchors.rightMargin: Tokens.padCard
                    text: wifiPage.usernameDraft
                    onTextEdited: wifiPage.usernameDraft = text
                    color: wifiPage.host.textColor
                    selectionColor: wifiPage.host.panelActiveFillColor
                    selectedTextColor: wifiPage.host.textColor
                    font.family: wifiPage.host.textFamily
                    font.pixelSize: Tokens.textBody
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    activeFocusOnTab: true
                    enabled: !ConnectivityService.wifiBusy
                    Accessible.name: "Username for " + networkRow.ssid
                    onActiveFocusChanged: {
                        wifiPage.host.englishInputFocusChanged(activeFocus);
                        if (activeFocus) wifiPage.keepRowVisible(networkRow);
                    }
                    onAccepted: passwordInput.forceActiveFocus()
                    Keys.onEscapePressed: networkRow.cancelPassword()
                    Text {
                        anchors.fill: parent
                        text: "Username"
                        visible: usernameInput.text.length === 0
                        color: wifiPage.host.faintTextColor
                        font.family: wifiPage.host.textFamily
                        font.pixelSize: Tokens.textBody
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
            Rectangle {
                width: parent.width
                height: Tokens.controlMedium
                radius: Tokens.radiusTile
                color: wifiPage.host.panelBackgroundAltColor
                border.width: Tokens.borderThin
                border.color: passwordInput.activeFocus ? wifiPage.host.accentColor : wifiPage.host.softBorderColor
                TextInput {
                    id: passwordInput
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padCard
                    anchors.rightMargin: Tokens.padCard
                    text: wifiPage.passwordDraft
                    onTextEdited: wifiPage.passwordDraft = text
                    echoMode: wifiPage.passwordRevealed ? TextInput.Normal : TextInput.Password
                    color: wifiPage.host.textColor
                    selectionColor: wifiPage.host.panelActiveFillColor
                    selectedTextColor: wifiPage.host.textColor
                    font.family: wifiPage.host.textFamily
                    font.pixelSize: Tokens.textBody
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    activeFocusOnTab: true
                    enabled: !ConnectivityService.wifiBusy
                    Accessible.name: "Password for " + networkRow.ssid
                    onActiveFocusChanged: {
                        wifiPage.host.englishInputFocusChanged(activeFocus);
                        if (activeFocus) wifiPage.keepRowVisible(networkRow);
                    }
                    onAccepted: ConnectivityService.submitWifiCredentials(wifiPage.usernameDraft, text)
                    Keys.onEscapePressed: networkRow.cancelPassword()
                    Text {
                        anchors.fill: parent
                        text: "Network password"
                        visible: passwordInput.text.length === 0
                        color: wifiPage.host.faintTextColor
                        font.family: wifiPage.host.textFamily
                        font.pixelSize: Tokens.textBody
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
            Row {
                anchors.right: parent.right
                spacing: Tokens.space2
                ControlCenterSmallButton {
                    host: wifiPage.host
                    label: wifiPage.passwordRevealed ? "Hide" : "Show"
                    accessibleName: label + " password"
                    onClicked: wifiPage.passwordRevealed = !wifiPage.passwordRevealed
                }
                ControlCenterSmallButton {
                    host: wifiPage.host
                    label: "Cancel"
                    enabled: !ConnectivityService.wifiBusy
                    onClicked: networkRow.cancelPassword()
                }
                ControlCenterSmallButton {
                    host: wifiPage.host
                    label: networkRow.pending ? "Wait" : "Connect"
                    primary: true
                    enabled: !ConnectivityService.wifiBusy
                    onClicked: ConnectivityService.submitWifiCredentials(wifiPage.usernameDraft, passwordInput.text)
                }
            }
        }
    }
}

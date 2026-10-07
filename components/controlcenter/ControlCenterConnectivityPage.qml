import QtQuick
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

        Item {
            width: radioLabel.implicitWidth + Tokens.space2 + radioToggle.width
            height: Tokens.tileSmall

            Text {
                id: radioLabel
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Wi-Fi"
                color: wifiPage.host.mutedTextColor
                font.family: wifiPage.host.textFamily
                font.pixelSize: Tokens.textCaption
            }

            ToggleSwitch {
                id: radioToggle
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.controlMedium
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
                        iconName: wifiPage.radioOn ? "wifi" : "wifi-off"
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
                    valueColor: wifiPage.connected && wifiPage.link.signalDbm !== null ? wifiPage.host.accentColor : wifiPage.host.faintTextColor
                }
                LinkMetric {
                    width: (parent.width - parent.spacing) / 2
                    label: "Link rate"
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
                        text: "SIGNAL / 60 SEC"
                        color: wifiPage.host.faintTextColor
                        font.family: wifiPage.host.textFamily
                        font.pixelSize: Tokens.textCaption
                    }
                    Text {
                        anchors.right: parent.right
                        text: wifiPage.connected && wifiPage.link.signalDbm !== null ? wifiPage.link.signalDbm + " dBm" : "—"
                        color: wifiPage.host.faintTextColor
                        font.family: wifiPage.host.monoFamily
                        font.pixelSize: Tokens.textCaption
                        font.features: { "tnum": 1 }
                    }
                }
                Canvas {
                    id: signalGraph
                    width: parent.width
                    height: Tokens.wifiSignalGraphHeight
                    property var samples: wifiPage.connected ? ConnectivityService.wifiSignalHistory : []
                    property color lineColor: wifiPage.host.accentColor
                    property color gridColor: wifiPage.host.softBorderColor
                    property color areaColor: wifiPage.host.panelActiveFillColor
                    onSamplesChanged: requestPaint()
                    onLineColorChanged: requestPaint()
                    onGridColorChanged: requestPaint()
                    onAreaColorChanged: requestPaint()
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
                            ctx.fillStyle = areaColor; ctx.fill();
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
            InfoRow { width: parent.width; label: "IP ADDRESS"; value: wifiPage.connected ? wifiPage.link.ipv4 || "—" : "—" }
            InfoRow { width: parent.width; label: "SECURITY"; value: wifiPage.connected ? wifiPage.link.security || "—" : "—"; monospace: false }
            InfoRow { width: parent.width; label: "INTERFACE"; value: wifiPage.link.iface || "—" }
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

        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: networksLabel.bottom
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
            clip: true

            Flickable {
                id: networkFlickable
                anchors.fill: parent
                contentHeight: networkList.height
                boundsBehavior: Flickable.StopAtBounds
                clip: true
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
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Tokens.barHeight
                visible: networkFlickable.contentHeight > networkFlickable.height + Tokens.borderThin
                    && networkFlickable.contentY < networkFlickable.contentHeight - networkFlickable.height - Tokens.borderThin
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(wifiPage.host.panelBackgroundColor, 0) }
                    GradientStop { position: 0.5; color: Qt.alpha(wifiPage.host.panelBackgroundColor, wifiPage.host.panelBackgroundColor.a / 2) }
                    GradientStop { position: 1; color: wifiPage.host.panelBackgroundColor }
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
                font.family: wifiPage.host.monoFamily
                font.pixelSize: Tokens.textTitle
                font.weight: Tokens.weightTitle
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.baseline: metricValue.baseline
                text: metric.unit
                color: metric.valueColor
                font.family: wifiPage.host.monoFamily
                font.pixelSize: Tokens.textCaption
            }
        }
    }

    component InfoRow: Item {
        id: info
        property string label
        property string value
        property bool monospace: true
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
            font.family: info.monospace ? wifiPage.host.monoFamily : wifiPage.host.textFamily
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
        readonly property bool pending: ConnectivityService.wifiBusy && ConnectivityService.wifiPendingSsid === ssid
        readonly property bool prompt: ConnectivityService.wifiPasswordSsid === ssid
        readonly property string status: pending ? (ConnectivityService.wifiPendingAction === "forget" ? "Forgetting…" : ConnectivityService.wifiPendingAction === "disconnect" ? "Disconnecting…" : "Connecting…") : prompt ? (ConnectivityService.wifiPasswordEnterprise ? "Sign-in required" : "Password required") : active ? "Connected" : saved ? "Saved network" : secured ? "Secured" : "Open network"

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
                ConnectivityService.connectWifi({ ssid: ssid, active: active, saved: saved, secured: secured, security: security });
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
            iconName: "wifi"
            iconSize: Tokens.iconSmall
            iconColor: wifiPage.host.accentColor
        }
        Column {
            anchors.left: networkGlyph.right
            anchors.leftMargin: Tokens.space2
            anchors.right: rowActions.left
            anchors.rightMargin: Tokens.space2
            y: (Tokens.rowHeight - height) / 2
            spacing: Tokens.space0
            Text {
                width: parent.width
                text: networkRow.ssid
                color: wifiPage.host.textColor
                font.family: wifiPage.host.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: networkRow.status + (networkRow.band ? " · " + networkRow.band : "")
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
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: networkRow.signal.length > 0 ? networkRow.signal + "%" : "—"
                color: wifiPage.host.mutedTextColor
                font.family: wifiPage.host.monoFamily
                font.pixelSize: Tokens.textCaption
                font.features: { "tnum": 1 }
            }
            SvgIcon {
                visible: networkRow.secured
                iconName: "lock"
                iconSize: Tokens.iconSmall
                iconColor: wifiPage.host.faintTextColor
            }
            ControlCenterIconButton {
                host: wifiPage.host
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

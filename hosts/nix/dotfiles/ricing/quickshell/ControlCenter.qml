import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Widgets

Item {
    id: root
    required property var shell
    required property string section
    property bool panelVisible: false
    readonly property string activeTab: section === "network" ? "network" : section === "bluetooth" ? "bluetooth" : "audio"
    implicitWidth: 388
    implicitHeight: Math.min(620, tabBar.implicitHeight + quickBar.implicitHeight + Math.max(1, content.implicitHeight) + 24)
    property string networkError: ""
    property string bluetoothError: ""
    property string vpnNode: ""
    property string nightTemp: ""
    property int probeGeneration: 0
    readonly property bool hasWifi: Networking.devices.values.some(device => device.type === DeviceType.Wifi)
    readonly property bool wifiOn: root.hasWifi && Networking.wifiHardwareEnabled && Networking.wifiEnabled
    property bool requestedWifi: false
    property WifiNetwork wifiJoinNetwork: null
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var outputs: Pipewire.nodes.values.filter(node => node.audio && node.isSink && !node.isStream)
    readonly property var inputs: Pipewire.nodes.values.filter(node => node.audio && !node.isSink && !node.isStream)

    onPanelVisibleChanged: {
        if (panelVisible) {
            probeGeneration++;
            if (!vpnProbe.running) {
                vpnProbe.generation = probeGeneration;
                vpnProbe.exec(["vpn", "status"]);
            }
            if (!sunProbe.running) {
                sunProbe.generation = probeGeneration;
                sunProbe.exec(["hyprctl", "hyprsunset", "temperature"]);
            }
        }
    }

    Process {
        id: vpnProbe
        environment: Theme.externalProcessEnvironment
        property int generation: -1
        stdout: StdioCollector { id: vpnProbeOut }
        onExited: (code, status) => {
            if (generation !== root.probeGeneration)
                return;
            root.vpnNode = code === 0 && status === 0 ? vpnProbeOut.text.trim() : "";
        }
    }

    Process {
        id: sunProbe
        environment: Theme.externalProcessEnvironment
        property int generation: -1
        stdout: StdioCollector { id: sunProbeOut }
        onExited: (code, status) => {
            if (generation !== root.probeGeneration)
                return;
            const raw = sunProbeOut.text.trim();
            root.nightTemp = code === 0 && status === 0 && /^\d+$/.test(raw) ? raw + " K" : "";
        }
    }

    function launch(command) {
        shell.closePanel();
        Quickshell.execDetached({ command, environment: Theme.externalProcessEnvironment });
    }

    function needsWifiSetup(network) {
        return network?.device?.type === DeviceType.Wifi && !network.known
            && network.security !== WifiSecurityType.Open && network.security !== WifiSecurityType.Owe;
    }

    function acceptsWifiPassword(network) {
        const security = network?.security;
        return security === WifiSecurityType.WpaPsk || security === WifiSecurityType.Wpa2Psk || security === WifiSecurityType.Sae;
    }

    function wifiDetails(network) {
        if (!network)
            return "";
        const security = network.security === WifiSecurityType.Unknown ? "Unknown security" : WifiSecurityType.toString(network.security);
        return Math.round(network.signalStrength * 100) + "% · " + security;
    }

    function activateNetwork(network) {
        if (!network?.device?.nmManaged || network.stateChanging)
            return;
        networkError = "";
        if (network.connected)
            network.disconnect();
        else if (!needsWifiSetup(network))
            network.connect();
        else if (acceptsWifiPassword(network))
            wifiJoinNetwork = network;
        else
            launch(["foot", "-e", "nmtui"]);
    }

    function finishWifiJoin(error) {
        wifiJoinRequest.stop();
        networkError = error;
        if (!error || activeTab !== "network" || !panelVisible || !wifiOn)
            wifiJoinNetwork = null;
    }

    onWifiJoinNetworkChanged: if (!wifiJoinNetwork && wifiJoinRequest.running)
        finishWifiJoin("The Wi-Fi network is no longer available.")
    onWifiOnChanged: if (!wifiOn && wifiJoinNetwork) {
        if (wifiJoinRequest.running)
            finishWifiJoin("Wi-Fi turned off before the connection was confirmed.");
        else
            wifiJoinNetwork = null;
    }

    Timer {
        id: wifiJoinRequest
        interval: 45000
        onTriggered: root.finishWifiJoin("Wi-Fi connection was not confirmed. Check the password or open Network settings.")
    }

    Connections {
        target: root.wifiJoinNetwork
        function onConnectedChanged() {
            if (root.wifiJoinNetwork?.connected)
                root.finishWifiJoin("");
        }
    }

    Connections {
        target: root.shell
        function onPanelChanged() {
            if (root.activeTab !== "network" && !wifiJoinRequest.running)
                root.wifiJoinNetwork = null;
        }
    }

    Timer {
        id: wifiRequest
        interval: 5000
        onTriggered: root.networkError = root.requestedWifi ? "Wi-Fi did not turn on. Open Network settings to check the adapter." : "Wi-Fi did not turn off. Open Network settings to check the adapter."
    }

    Connections {
        target: Networking
        function onWifiEnabledChanged() {
            if (wifiRequest.running && Networking.wifiEnabled === root.requestedWifi)
                wifiRequest.stop();
        }
    }

    function connectBluetooth(device) {
        for (let index = 0; index < bluetoothObservers.count; index++) {
            const observer = bluetoothObservers.objectAt(index);
            if (observer && observer.target === device) {
                observer.connecting = true;
                device.connect();
                return;
            }
        }
        bluetoothError = "Bluetooth device is no longer available.";
    }

    Instantiator {
        model: Networking.devices
        delegate: Instantiator {
            id: deviceObserver
            required property var modelData
            property Binding scanner: Binding {
                target: deviceObserver.modelData?.type === DeviceType.Wifi ? deviceObserver.modelData : null
                property: "scannerEnabled"
                value: root.panelVisible && root.activeTab === "network" && root.wifiOn && (deviceObserver.modelData?.nmManaged ?? false)
            }
            model: deviceObserver.modelData?.networks || null
            delegate: Connections {
                required property var modelData
                target: modelData
                function onConnectionFailed(reason) {
                    const failure = (modelData.name || "Network") + ": " + ConnectionFailReason.toString(reason) + ".";
                    if (modelData === root.wifiJoinNetwork && wifiJoinRequest.running)
                        root.finishWifiJoin(reason === ConnectionFailReason.NoSecrets ? "The password could not be used. Check it and try again." : failure);
                    else
                        root.networkError = failure + " Open Network settings to check the connection.";
                }
            }
        }
    }

    Instantiator {
        id: bluetoothObservers
        model: Bluetooth.devices
        delegate: Connections {
            required property var modelData
            property bool connecting: false
            target: modelData
            function onStateChanged() {
                if (!connecting)
                    return;
                if (modelData.state === BluetoothDeviceState.Connected)
                    connecting = false;
                else if (modelData.state === BluetoothDeviceState.Disconnected) {
                    connecting = false;
                    root.bluetoothError = "Could not connect to " + (modelData.name || modelData.address) + ". Open Bluetooth settings for details or pairing.";
                }
            }
        }
    }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource].filter(node => node !== null)
    }

    component Label: Text {
        color: Theme.textOnSurface
        font.family: Theme.fontFamily
        font.styleName: "Rounded"
        font.pixelSize: 13
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        Accessible.role: Accessible.StaticText
        Accessible.name: text
    }

    component PanelSwitch: Switch {
        id: toggle
        required property bool settledChecked
        readonly property real thumbPosition: pressed ? visualPosition : (mirrored !== settledChecked ? 1 : 0)
        signal changeRequested(bool targetChecked)

        checked: settledChecked
        onToggled: {
            const target = checked;
            checked = Qt.binding(() => toggle.settledChecked);
            changeRequested(target);
        }
        implicitWidth: 50
        implicitHeight: 48
        padding: 0
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        contentItem: null
        background: Rectangle {
            color: "transparent"
            radius: Theme.radiusMedium
            border.width: toggle.visualFocus ? 2 : 0
            border.color: Theme.primary
        }
        indicator: Rectangle {
            implicitWidth: 48
            implicitHeight: 28
            x: (toggle.width - width) / 2
            y: (toggle.height - height) / 2
            radius: height / 2
            color: toggle.settledChecked ? Theme.primary : Theme.surfaceContainerHighest
            border.width: toggle.settledChecked ? 0 : 1
            border.color: Theme.outline
            opacity: toggle.enabled ? 1 : 0.38
            Behavior on color {
                enabled: !Theme.morphing
                ColorAnimation {
                    duration: Theme.motionDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.2, 0, 0, 1, 1, 1]
                }
            }
            Rectangle {
                width: 24
                height: 24
                radius: 12
                x: Math.max(2, Math.min(parent.width - 2 - width, toggle.thumbPosition * parent.width - width / 2))
                y: (parent.height - height) / 2
                color: toggle.settledChecked ? Theme.textOnPrimary : Theme.outline
                scale: (toggle.pressed ? 24 : toggle.settledChecked ? 20 : 14) / 24
                Behavior on x {
                    enabled: !Theme.reducedMotion && !toggle.pressed
                    NumberAnimation {
                        duration: Theme.motionDuration
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    enabled: !Theme.reducedMotion
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on color {
                    enabled: !Theme.morphing
                    ColorAnimation {
                        duration: Theme.motionDuration
                    }
                }
            }
        }
    }

    component DeviceRow: Rectangle {
        id: row
        required property string title
        required property string detail
        required property string iconName
        property bool active: false
        property Component trailingControl: null
        Layout.fillWidth: true
        implicitHeight: rowLayout.implicitHeight + 12
        radius: Theme.radiusMedium
        color: active ? Theme.secondaryContainer : Theme.surfaceContainerHigh
        border.width: 1
        border.color: active ? Theme.primary : Theme.borderSubtle

        RowLayout {
            id: rowLayout
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 10
            BoxIcon {
                width: 18
                height: 18
                name: row.iconName
                tint: row.active ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2
                Label {
                    Layout.fillWidth: true
                    text: row.title
                    font.pixelSize: 14
                    font.styleName: "Bold Rounded"
                    color: row.active ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    text: row.detail
                    font.pixelSize: 12
                    color: row.active ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }
            Loader {
                active: row.trailingControl !== null
                visible: active
                sourceComponent: row.trailingControl
            }
        }
    }

    component PlaybackButton: ExpressiveButton {
        id: button
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        contentItem: Item {
            BoxIcon {
                anchors.centerIn: parent
                width: 22
                height: 22
                name: button.iconName
                tint: button.prominent ? Theme.textOnPrimary : Theme.textOnSurface
            }
        }
    }

    component VolumeCard: Rectangle {
        id: card
        required property string title
        required property string iconName
        required property string mutedIconName
        required property var node
        required property var devices
        required property bool input
        property bool highlighted: false
        readonly property var audio: node && node.ready ? node.audio : null
        readonly property bool muted: audio ? audio.muted : true
        readonly property int percent: audio ? Math.round(audio.volume * 100) : 0
        Layout.fillWidth: true
        implicitHeight: cardColumn.implicitHeight + 24
        radius: Theme.radiusMedium
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: highlighted ? Theme.primary : Theme.borderSubtle

        ColumnLayout {
            id: cardColumn
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                BoxIcon {
                    width: 18
                    height: 18
                    name: card.muted ? card.mutedIconName : card.iconName
                    tint: card.muted ? Theme.error : card.input ? Theme.tertiary : Theme.primary
                }
                Label {
                    Layout.fillWidth: true
                    text: card.title
                    font.pixelSize: 14
                    font.styleName: "Bold Rounded"
                }
                Text {
                    text: !card.audio ? "--" : card.muted ? "MUTED" : card.percent + "%"
                    color: !card.audio ? Theme.textOnSurfaceVariant : card.muted ? Theme.error : card.input ? Theme.tertiary : Theme.primary
                    font.family: Theme.monoFamily
                    font.pixelSize: 13
                    font.bold: true
                    Accessible.role: Accessible.StaticText
                    Accessible.name: card.title + " level " + text
                }
                PanelSwitch {
                    enabled: !!card.audio
                    settledChecked: card.audio ? !card.audio.muted : false
                    Accessible.name: card.input ? "Microphone enabled" : "Sound enabled"
                    Accessible.description: settledChecked ? "Turn off to mute" : "Turn on to unmute"
                    onChangeRequested: targetChecked => {
                        if (card.audio)
                            card.audio.muted = !targetChecked;
                    }
                }
            }
            ExpressiveComboBox {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                enabled: card.devices.length > 1
                model: card.devices
                textRole: "description"
                currentIndex: card.devices.indexOf(card.node)
                displayText: card.node ? (card.node.description || card.node.nickname || card.node.name) : (Pipewire.ready ? "No audio device" : "PipeWire unavailable")
                Accessible.name: "Select " + card.title.toLowerCase() + " device"
                onActivated: index => {
                    if (card.input)
                        Pipewire.preferredDefaultAudioSource = card.devices[index];
                    else
                        Pipewire.preferredDefaultAudioSink = card.devices[index];
                }
            }
            ExpressiveSlider {
                id: volumeSlider
                Layout.fillWidth: true
                Layout.minimumHeight: 48
                enabled: !!card.audio
                from: 0
                to: 1
                stepSize: 0.01
                value: card.audio ? card.audio.volume : 0
                Accessible.name: card.title + " volume"
                Accessible.description: "Use left and right arrow keys to adjust the volume"
                onMoved: if (card.audio)
                    card.audio.volume = value
            }
        }
    }

    component TabButtonItem: ExpressiveButton {
        id: tabBtn
        required property string tabId
        required property string targetSection
        required property string labelText
        Layout.fillWidth: true
        implicitHeight: 48
        flat: true
        checked: root.activeTab === tabId
        description: labelText + " controls"
        onClicked: root.shell.switchControlSection(targetSection)
        contentItem: RowLayout {
            spacing: 6
            Item { Layout.fillWidth: true }
            BoxIcon {
                width: 16
                height: 16
                name: tabBtn.iconName
                tint: tabBtn.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
            }
            Text {
                text: tabBtn.labelText
                color: tabBtn.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
                font.family: Theme.fontFamily
                font.styleName: tabBtn.checked ? "Bold Rounded" : "Rounded"
                font.pixelSize: 13
                font.weight: tabBtn.checked ? Font.DemiBold : Font.Medium
            }
            Item { Layout.fillWidth: true }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        Rectangle {
            id: tabBar
            Layout.fillWidth: true
            implicitHeight: 54
            radius: Theme.radiusMedium
            color: Theme.surfaceContainerHigh
            border.width: 1
            border.color: Theme.borderSubtle
            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 4
                TabButtonItem {
                    tabId: "audio"
                    targetSection: "sound"
                    iconName: "boxicons-speaker-filled"
                    labelText: "Audio"
                }
                TabButtonItem {
                    tabId: "network"
                    targetSection: "network"
                    iconName: "boxicons-wifi-filled"
                    labelText: "Network"
                }
                TabButtonItem {
                    tabId: "bluetooth"
                    targetSection: "bluetooth"
                    iconName: "boxicons-bluetooth-filled"
                    labelText: "Bluetooth"
                }
            }
        }

        RowLayout {
            id: quickBar
            Layout.fillWidth: true
            spacing: 8
            ExpressiveButton {
                Layout.fillWidth: true
                implicitHeight: 48
                leftPadding: 12
                rightPadding: 12
                description: "Open VPN picker" + (root.vpnNode ? ". Active: " + root.vpnNode : "")
                onClicked: root.shell.togglePanel("vpn", root.shell.panelScreen, null)
                contentItem: RowLayout {
                    spacing: 8
                    BoxIcon {
                        width: 18
                        height: 18
                        name: "boxicons-shield-filled"
                        tint: root.vpnNode ? Theme.primary : Theme.textOnSurfaceVariant
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: "VPN"
                            color: Theme.textOnSurface
                            font.family: Theme.fontFamily
                            font.styleName: "Bold Rounded"
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.vpnNode || "Select node"
                            color: Theme.textOnSurfaceVariant
                            font.family: Theme.monoFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                }
            }
            ExpressiveButton {
                Layout.fillWidth: true
                implicitHeight: 48
                leftPadding: 12
                rightPadding: 12
                description: "Open Blue-light filter" + (root.nightTemp ? ". Current: " + root.nightTemp : "")
                onClicked: root.shell.togglePanel("night-light", root.shell.panelScreen, null)
                contentItem: RowLayout {
                    spacing: 8
                    BoxIcon {
                        width: 18
                        height: 18
                        name: "boxicons-night-light-filled"
                        tint: root.nightTemp && root.nightTemp !== "6000 K" ? Theme.tertiary : Theme.textOnSurfaceVariant
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: "Night light"
                            color: Theme.textOnSurface
                            font.family: Theme.fontFamily
                            font.styleName: "Bold Rounded"
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.nightTemp || "Schedule"
                            color: Theme.textOnSurfaceVariant
                            font.family: Theme.monoFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }

        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ColumnLayout {
                id: content
                width: scroll.availableWidth
                spacing: 10

                ColumnLayout {
                    id: audioTab
                    Layout.fillWidth: true
                    visible: root.activeTab === "audio"
                    spacing: 10

                    VolumeCard {
                        title: "Output"
                        iconName: "boxicons-speaker-filled"
                        mutedIconName: "boxicons-speaker-filled"
                        node: Pipewire.defaultAudioSink
                        devices: root.outputs
                        input: false
                        highlighted: root.section === "sound"
                    }

                    VolumeCard {
                        title: "Microphone"
                        iconName: "boxicons-microphone-filled"
                        mutedIconName: "boxicons-microphone-slash-filled"
                        node: Pipewire.defaultAudioSource
                        devices: root.inputs
                        input: true
                        highlighted: root.section === "microphone"
                    }

                    Loader {
                        id: mediaPanel
                        readonly property var players: Mpris.players.values
                        property string selectedPlayer: ""
                        Layout.fillWidth: true
                        active: root.activeTab === "audio" && players.length > 0
                        visible: active
                        onPlayersChanged: if (selectedPlayer && !players.some(player => player?.dbusName === selectedPlayer))
                            selectedPlayer = ""

                        sourceComponent: Rectangle {
                            id: media
                            readonly property MprisPlayer player: mediaPanel.players.find(player => player?.dbusName === mediaPanel.selectedPlayer)
                                ?? mediaPanel.players.find(player => player?.isPlaying) ?? mediaPanel.players[0] ?? null
                            readonly property string playerName: player?.identity || "Media player"
                            implicitHeight: mediaContent.implicitHeight + 24
                            radius: Theme.radiusMedium
                            color: Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: Theme.borderSubtle
                            ColumnLayout {
                                id: mediaContent
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 10
                                ExpressiveComboBox {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    visible: mediaPanel.players.length > 1
                                    model: visible ? mediaPanel.players.map(player => {
                                        const name = player?.identity || "Media player";
                                        return player?.trackTitle ? name + " · " + player.trackTitle : name;
                                    }) : []
                                    currentIndex: mediaPanel.players.indexOf(media.player)
                                    displayText: media.playerName
                                    Accessible.name: "Select media player"
                                    onActivated: index => mediaPanel.selectedPlayer = mediaPanel.players[index]?.dbusName ?? ""
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12
                                    Item {
                                        id: coverSlot
                                        Layout.preferredWidth: 64
                                        Layout.preferredHeight: 64
                                        ClippingRectangle {
                                            anchors.centerIn: parent
                                            width: artwork.paintedWidth
                                            height: artwork.paintedHeight
                                            visible: artwork.usableCover
                                            radius: Theme.radiusSmall
                                            color: "transparent"
                                            Image {
                                                id: artwork
                                                readonly property bool usableCover: status === Image.Ready && paintedHeight > 0 && paintedWidth < paintedHeight * 1.5
                                                anchors.centerIn: parent
                                                width: coverSlot.width
                                                height: coverSlot.height
                                                source: media.player?.trackArtUrl ?? ""
                                                sourceSize.width: 128
                                                sourceSize.height: 128
                                                asynchronous: true
                                                fillMode: Image.PreserveAspectFit
                                            }
                                        }
                                        Rectangle {
                                            anchors.fill: parent
                                            visible: !artwork.usableCover
                                            radius: Theme.radiusSmall
                                            color: Theme.surfaceContainerHighest
                                            BoxIcon {
                                                anchors.centerIn: parent
                                                name: "boxicons-music-library-filled"
                                                width: 28
                                                height: 28
                                                tint: Theme.textOnSurfaceVariant
                                            }
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        spacing: 2
                                        Label {
                                            Layout.fillWidth: true
                                            text: (mediaPanel.players.length > 1 ? "" : media.playerName + " · ")
                                                + MprisPlaybackState.toString(media.player?.playbackState ?? MprisPlaybackState.Stopped)
                                            font.pixelSize: 11
                                            color: Theme.textOnSurfaceVariant
                                        }
                                        Label {
                                            Layout.fillWidth: true
                                            text: media.player?.trackTitle || "No track title"
                                            font.pixelSize: 16
                                            font.styleName: "Bold Rounded"
                                            maximumLineCount: 2
                                            elide: Text.ElideRight
                                            color: Theme.textOnSurface
                                        }
                                        Label {
                                            Layout.fillWidth: true
                                            text: media.player?.trackArtist || media.player?.trackAlbum || "Unknown artist"
                                            font.pixelSize: 13
                                            maximumLineCount: 1
                                            elide: Text.ElideRight
                                            color: Theme.textOnSurfaceVariant
                                        }
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Accessible.role: Accessible.Grouping
                                    Accessible.name: "Playback controls for " + media.playerName
                                    PlaybackButton {
                                        iconName: "boxicons-skip-previous-filled"
                                        description: "Previous track in " + media.playerName
                                        enabled: !!media.player?.canControl && media.player.canGoPrevious
                                        onClicked: media.player?.previous()
                                    }
                                    PlaybackButton {
                                        iconName: media.player?.isPlaying ? "boxicons-pause-filled" : "boxicons-play-filled"
                                        prominent: true
                                        description: (media.player?.isPlaying ? "Pause" : "Play") + " in " + media.playerName
                                        enabled: !!media.player?.canControl && media.player.canTogglePlaying
                                        onClicked: media.player?.togglePlaying()
                                    }
                                    PlaybackButton {
                                        iconName: "boxicons-skip-next-filled"
                                        description: "Next track in " + media.playerName
                                        enabled: !!media.player?.canControl && media.player.canGoNext
                                        onClicked: media.player?.next()
                                    }
                                }
                            }
                        }
                    }

                    ExpressiveButton {
                        Layout.fillWidth: true
                        text: "Audio settings"
                        description: "Manage applications, audio devices and profiles"
                        onClicked: root.launch(["pavucontrol"])
                    }
                }

                ColumnLayout {
                    id: internet
                    Layout.fillWidth: true
                    visible: root.activeTab === "network" && !wifiJoin.active
                    spacing: 8
                    readonly property bool networkService: Networking.backend !== NetworkBackendType.None
                    readonly property var wifiDevices: root.activeTab === "network" ? Networking.devices.values.filter(device => device.type === DeviceType.Wifi) : []
                    readonly property bool canDiscoverWifi: wifiDevices.some(device => device?.nmManaged)
                    readonly property bool wifiListEmpty: wifiDevices.every(device => device.networks.values.length === 0)
                    readonly property var wiredDevices: root.activeTab === "network" ? Networking.devices.values.filter(device => device.type === DeviceType.Wired) : []
                    readonly property var connectionStatus: Networking.connectivity

                    Label {
                        Layout.fillWidth: true
                        visible: text !== ""
                        color: Theme.textOnSurfaceVariant
                        text: !internet.networkService ? "Network service unavailable"
                            : Networking.devices.values.length === 0 ? "No network devices available"
                            : internet.connectionStatus === NetworkConnectivity.Portal ? "Network sign-in required"
                            : internet.connectionStatus === NetworkConnectivity.Limited ? "Limited internet access"
                            : internet.connectionStatus === NetworkConnectivity.None ? "No internet connection"
                            : internet.connectionStatus === NetworkConnectivity.Unknown ? "Internet status unknown" : ""
                    }
                    Repeater {
                        model: internet.wiredDevices
                        delegate: DeviceRow {
                            id: wiredRow
                            required property var modelData
                            readonly property var net: modelData.network
                            readonly property bool canActivate: (net?.device?.nmManaged ?? false) && !net.stateChanging
                            title: "Ethernet"
                            iconName: "boxicons-ethernet-filled"
                            active: net?.connected ?? false
                            detail: modelData.name + " · " + (!modelData.nmManaged ? "Unmanaged"
                                : !modelData.hasLink ? "Cable unplugged"
                                : ConnectionState.toString(net?.state ?? modelData.state))
                                + (modelData.hasLink && modelData.linkSpeed > 0
                                    ? " · " + (modelData.linkSpeed >= 1000 ? modelData.linkSpeed / 1000 + " Gb/s" : modelData.linkSpeed + " Mb/s") : "")
                            trailingControl: Component {
                                PanelSwitch {
                                    enabled: wiredRow.canActivate
                                    settledChecked: wiredRow.active
                                    Accessible.name: wiredRow.title + " connection"
                                    onChangeRequested: root.activateNetwork(wiredRow.net)
                                }
                            }
                        }
                    }
                    DeviceRow {
                        visible: internet.networkService
                        title: "Wi-Fi"
                        iconName: "boxicons-wifi-filled"
                        active: false
                        detail: !root.hasWifi ? "No Wi-Fi adapter" : !Networking.wifiHardwareEnabled ? "Blocked by hardware"
                            : wifiRequest.running ? (root.requestedWifi ? "Turning on…" : "Turning off…") : root.wifiOn ? "Enabled" : "Disabled"
                        trailingControl: Component {
                            PanelSwitch {
                                id: wifiSwitch
                                enabled: root.hasWifi && Networking.wifiHardwareEnabled && !wifiRequest.running
                                settledChecked: root.wifiOn
                                Accessible.name: "Wi-Fi"
                                onChangeRequested: targetChecked => {
                                    root.requestedWifi = targetChecked;
                                    root.networkError = "";
                                    wifiRequest.restart();
                                    Networking.wifiEnabled = root.requestedWifi;
                                }
                            }
                        }
                    }
                    Repeater {
                        model: internet.wifiDevices
                        delegate: ColumnLayout {
                            id: wifiDevice
                            required property var modelData
                            Layout.fillWidth: true
                            visible: root.wifiOn && (modelData?.networks.values.length ?? 0) > 0
                            spacing: 6
                            Repeater {
                                model: wifiDevice.modelData?.networks ?? null
                                delegate: DeviceRow {
                                    id: wifiRow
                                    required property var modelData
                                    readonly property bool needsSetup: root.needsWifiSetup(modelData)
                                    readonly property bool canActivate: (modelData?.device?.nmManaged ?? false) && !modelData.stateChanging
                                    title: modelData.name || "Unnamed Wi-Fi network"
                                    iconName: "boxicons-wifi-filled"
                                    active: modelData.connected
                                    detail: (modelData.connected || modelData.stateChanging ? ConnectionState.toString(modelData.state) + " · " : "")
                                        + root.wifiDetails(modelData)
                                    trailingControl: Component {
                                        ExpressiveButton {
                                            enabled: wifiRow.canActivate
                                            text: wifiRow.active ? "Disconnect" : !wifiRow.needsSetup ? "Connect" : root.acceptsWifiPassword(wifiRow.modelData) ? "Join…" : "Settings"
                                            description: wifiRow.active ? "Disconnect " + wifiRow.title
                                                : text === "Settings" ? "Open Network settings for " + wifiRow.title
                                                : "Connect to " + wifiRow.title
                                            onClicked: root.activateNetwork(wifiRow.modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    ExpressiveLoadingIndicator {
                        Layout.alignment: Qt.AlignHCenter
                        visible: root.wifiOn && internet.wifiListEmpty && internet.canDiscoverWifi
                        running: root.panelVisible && root.activeTab === "network"
                        Accessible.role: Accessible.ProgressBar
                        Accessible.name: "Looking for Wi-Fi networks"
                    }
                    Label {
                        Layout.fillWidth: true
                        visible: root.wifiOn && internet.wifiListEmpty && !internet.canDiscoverWifi
                        text: "No Wi-Fi networks found."
                        color: Theme.textOnSurfaceVariant
                    }
                    Label {
                        Layout.fillWidth: true
                        visible: root.networkError.length > 0
                        text: root.networkError
                        color: Theme.error
                    }
                    ExpressiveButton {
                        Layout.fillWidth: true
                        text: "Network settings"
                        description: "Open Network settings in nmtui"
                        onClicked: root.launch(["foot", "-e", "nmtui"])
                    }
                }

                Loader {
                    id: wifiJoin
                    Layout.fillWidth: true
                    active: root.panelVisible && root.activeTab === "network" && !!root.wifiJoinNetwork
                    visible: active
                    sourceComponent: ColumnLayout {
                        id: form
                        spacing: 10
                        readonly property bool canJoin: passphrase.length > 0 && !wifiJoinRequest.running
                            && root.acceptsWifiPassword(root.wifiJoinNetwork)
                            && !!root.wifiJoinNetwork.device?.nmManaged
                            && !root.wifiJoinNetwork.stateChanging && !root.wifiJoinNetwork.connected

                        function submit() {
                            if (!canJoin)
                                return;
                            const password = passphrase.text;
                            passphrase.clear();
                            root.networkError = "";
                            wifiJoinRequest.restart();
                            root.wifiJoinNetwork.connectWithPsk(password);
                        }

                        Label {
                            Layout.fillWidth: true
                            text: "Join " + (root.wifiJoinNetwork?.name || "Wi-Fi network")
                            font.styleName: "Bold Rounded"
                            font.pixelSize: 16
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        Label {
                            Layout.fillWidth: true
                            color: Theme.textOnSurfaceVariant
                            text: {
                                const network = root.wifiJoinNetwork;
                                const adapter = network?.device?.name;
                                return root.wifiDetails(network) + (adapter ? " · Adapter: " + adapter : "");
                            }
                        }
                        TextField {
                            id: passphrase
                            Layout.fillWidth: true
                            Layout.preferredHeight: 48
                            leftPadding: 14
                            rightPadding: 14
                            placeholderText: "Wi-Fi password"
                            placeholderTextColor: Theme.textOnSurfaceVariant
                            color: Theme.textOnSurface
                            selectionColor: Theme.primary
                            selectedTextColor: Theme.textOnPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                            echoMode: TextInput.Password
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                            readOnly: wifiJoinRequest.running
                            Accessible.name: placeholderText
                            background: Rectangle {
                                radius: Theme.radiusMedium
                                color: Theme.surfaceContainerHigh
                                border.width: passphrase.activeFocus && passphrase.focusReason !== Qt.MouseFocusReason ? 2 : 1
                                border.color: passphrase.activeFocus && passphrase.focusReason !== Qt.MouseFocusReason ? Theme.primary : Theme.borderSubtle
                            }
                            onAccepted: form.submit()
                            Component.onCompleted: forceActiveFocus(Qt.ShortcutFocusReason)
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: wifiJoinRequest.running ? "Connecting…" : root.networkError
                            color: wifiJoinRequest.running ? Theme.textOnSurfaceVariant : Theme.error
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            ExpressiveButton {
                                Layout.fillWidth: true
                                text: "Cancel"
                                enabled: !wifiJoinRequest.running
                                onClicked: {
                                    passphrase.clear();
                                    root.networkError = "";
                                    root.wifiJoinNetwork = null;
                                }
                            }
                            ExpressiveButton {
                                Layout.fillWidth: true
                                text: "Join"
                                prominent: true
                                enabled: form.canJoin
                                onClicked: form.submit()
                            }
                        }
                    }
                }

                ColumnLayout {
                    id: bluetoothTab
                    Layout.fillWidth: true
                    visible: root.activeTab === "bluetooth"
                    spacing: 8

                    DeviceRow {
                        title: "Bluetooth"
                        iconName: "boxicons-bluetooth-filled"
                        active: false
                        detail: !root.adapter ? "No Bluetooth adapter available"
                            : root.adapter.state === BluetoothAdapterState.Blocked ? "Blocked by hardware radio switch"
                            : BluetoothAdapterState.toString(root.adapter.state)
                        trailingControl: Component {
                            PanelSwitch {
                                enabled: root.adapter !== null && root.adapter.state !== BluetoothAdapterState.Blocked && root.adapter.state !== BluetoothAdapterState.Enabling && root.adapter.state !== BluetoothAdapterState.Disabling
                                settledChecked: root.adapter ? root.adapter.enabled : false
                                Accessible.name: "Bluetooth adapter"
                                onChangeRequested: targetChecked => {
                                    if (root.adapter)
                                        root.adapter.enabled = targetChecked;
                                }
                            }
                        }
                    }

                    Repeater {
                        model: root.activeTab === "bluetooth" ? Bluetooth.devices : null
                        delegate: DeviceRow {
                            id: btRow
                            required property var modelData
                            visible: modelData.connected || modelData.paired || modelData.bonded
                            title: modelData.name || modelData.address
                            iconName: "boxicons-bluetooth-filled"
                            active: modelData.connected
                            detail: BluetoothDeviceState.toString(modelData.state)
                            trailingControl: Component {
                                ExpressiveButton {
                                    enabled: btRow.modelData.adapter && btRow.modelData.adapter.enabled && btRow.modelData.state !== BluetoothDeviceState.Connecting && btRow.modelData.state !== BluetoothDeviceState.Disconnecting
                                    text: btRow.modelData.connected ? "Disconnect" : "Connect"
                                    description: (btRow.modelData.connected ? "Disconnect " : "Connect ") + btRow.title
                                    onClicked: {
                                        root.bluetoothError = "";
                                        if (btRow.modelData.connected)
                                            btRow.modelData.disconnect();
                                        else
                                            root.connectBluetooth(btRow.modelData);
                                    }
                                }
                            }
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        visible: root.bluetoothError.length > 0
                        text: root.bluetoothError
                        color: Theme.error
                    }

                    ExpressiveButton {
                        Layout.fillWidth: true
                        text: "Bluetooth settings & pairing"
                        description: "Discover, pair and manage Bluetooth devices in Blueman"
                        onClicked: root.launch(["blueman-manager"])
                    }
                }

                Item {
                    Layout.preferredHeight: 2
                }
            }
        }
    }
}

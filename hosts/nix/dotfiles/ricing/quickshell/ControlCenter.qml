import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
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
    implicitWidth: 440
    implicitHeight: Math.min(580, tabGroup.implicitHeight + Math.max(1, content.implicitHeight) + 16)
    property string networkError: ""
    property string bluetoothError: ""
    readonly property bool hasWifi: Networking.devices.values.some(device => device.type === DeviceType.Wifi)
    readonly property bool wifiOn: root.hasWifi && Networking.wifiHardwareEnabled && Networking.wifiEnabled
    property bool requestedWifi: false
    property WifiNetwork wifiJoinNetwork: null
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var outputs: Pipewire.nodes.values.filter(node => node.audio && node.isSink && !node.isStream)
    readonly property var inputs: Pipewire.nodes.values.filter(node => node.audio && !node.isSink && !node.isStream)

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

    function wifiSecurityLabel(network) {
        if (!network)
            return "";
        return network.security === WifiSecurityType.Unknown ? "Unknown security" : WifiSecurityType.toString(network.security);
    }

    function wifiDetails(network) {
        if (!network)
            return "";
        const security = wifiSecurityLabel(network);
        return (network.known && !network.connected ? "Saved · " : "") + security;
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
        if (!error || shell.panel !== "control" || section !== "network" || !wifiOn)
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
    onSectionChanged: if (section !== "network" && !wifiJoinRequest.running)
        wifiJoinNetwork = null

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
            if (root.shell.panel !== "control" && !wifiJoinRequest.running)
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
                value: root.shell.panel === "control" && root.section === "network" && root.wifiOn && (deviceObserver.modelData?.nmManaged ?? false)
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
        font.pixelSize: 14
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        Accessible.role: Accessible.StaticText
        Accessible.name: text
    }

    component WifiSignalIcon: Item {
        id: wifiGlyph
        required property real strength
        property color activeTint: Theme.textOnSurface
        property color inactiveTint: Qt.rgba(activeTint.r, activeTint.g, activeTint.b, 0.22)
        readonly property int bars: strength >= 0.75 ? 4 : strength >= 0.5 ? 3 : strength >= 0.25 ? 2 : 1
        implicitWidth: 20
        implicitHeight: 20

        Shape {
            id: signalShape
            anchors.centerIn: parent
            width: Math.min(wifiGlyph.width, wifiGlyph.height)
            height: width
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                scale: Qt.size(signalShape.width / 24, signalShape.height / 24)
                strokeWidth: -1
                fillRule: ShapePath.WindingFill
                fillColor: wifiGlyph.activeTint
                PathSvg {
                    path: "M10 19c0 1.1.89 2 2 2s2-.9 2-2s-.9-2-2-2s-2 .9-2 2"
                }
            }
            ShapePath {
                scale: Qt.size(signalShape.width / 24, signalShape.height / 24)
                strokeWidth: -1
                fillRule: ShapePath.WindingFill
                fillColor: wifiGlyph.bars >= 2 ? wifiGlyph.activeTint : wifiGlyph.inactiveTint
                PathSvg {
                    path: "M17.66 15.39c-1.51-1.51-3.52-2.34-5.66-2.34s-4.15.83-5.66 2.34l1.41 1.41c1.13-1.13 2.64-1.76 4.24-1.76s3.11.62 4.24 1.76l1.41-1.41Z"
                }
            }
            ShapePath {
                scale: Qt.size(signalShape.width / 24, signalShape.height / 24)
                strokeWidth: -1
                fillRule: ShapePath.WindingFill
                fillColor: wifiGlyph.bars >= 3 ? wifiGlyph.activeTint : wifiGlyph.inactiveTint
                PathSvg {
                    path: "M20.49 12.57C18.22 10.3 15.21 9.05 12 9.05s-6.22 1.25-8.49 3.52l1.42 1.41c1.89-1.89 4.4-2.93 7.07-2.93s5.18 1.04 7.07 2.93z"
                }
            }
            ShapePath {
                scale: Qt.size(signalShape.width / 24, signalShape.height / 24)
                strokeWidth: -1
                fillRule: ShapePath.WindingFill
                fillColor: wifiGlyph.bars >= 4 ? wifiGlyph.activeTint : wifiGlyph.inactiveTint
                PathSvg {
                    path: "M.69 9.69L2.1 11.1C4.74 8.46 8.26 7 12 7s7.25 1.46 9.9 4.1l1.41-1.41C20.29 6.67 16.27 5 12 5S3.71 6.66.69 9.69"
                }
            }
        }
    }

    component GroupButton: ExpressiveButton {
        id: button
        property bool onActiveRow: false
        implicitHeight: 48
        implicitWidth: Math.max(64, contentItem.implicitWidth + 32)
        background: Item {
            Rectangle {
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                height: 36
                radius: button.down ? Theme.radiusSmall : height / 2
                color: button.prominent ? Theme.primary
                    : button.onActiveRow ? (button.hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                    : button.hovered ? Theme.secondaryContainer : Theme.surfaceContainerHighest
                border.width: button.visualFocus ? 2 : 0
                border.color: Theme.primary
                Behavior on radius {
                    NumberAnimation {
                        duration: Theme.motionDuration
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

    component SegmentTab: ExpressiveButton {
        id: tab
        required property int position
        required property string tabId
        required property string labelText
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        scale: 1
        checked: root.section === tabId
        description: labelText + " controls"
        onClicked: root.shell.controlTab = tabId
        background: Rectangle {
            radius: tab.down ? 12 : 8
            topLeftRadius: tab.position === 0 ? 24 : radius
            bottomLeftRadius: topLeftRadius
            topRightRadius: tab.position === 2 ? 24 : radius
            bottomRightRadius: topRightRadius
            color: tab.checked ? Theme.secondaryContainer : tab.hovered ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
            border.width: tab.visualFocus ? 2 : 0
            border.color: Theme.primary
            Behavior on radius {
                NumberAnimation {
                    duration: Theme.reducedMotion ? 0 : 150
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.31, 0.94, 0.34, 1, 1, 1]
                }
            }
            Behavior on color {
                enabled: !Theme.morphing
                ColorAnimation {
                    duration: Theme.motionDuration
                }
            }
        }
        contentItem: RowLayout {
            spacing: 6
            Item { Layout.fillWidth: true }
            BoxIcon {
                width: 18
                height: 18
                name: tab.iconName
                tint: tab.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
            }
            Text {
                text: tab.labelText
                color: tab.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                font.family: Theme.fontFamily
                font.styleName: tab.checked ? "Bold Rounded" : "Rounded"
                font.pixelSize: 14
                font.weight: tab.checked ? Font.DemiBold : Font.Medium
            }
            Item { Layout.fillWidth: true }
        }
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
        implicitWidth: 52
        implicitHeight: 48
        padding: 0
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        contentItem: null
        background: Rectangle {
            color: "transparent"
            radius: 20
            border.width: toggle.visualFocus ? 2 : 0
            border.color: Theme.primary
        }
        indicator: Rectangle {
            implicitWidth: 52
            implicitHeight: 32
            x: (toggle.width - width) / 2
            y: (toggle.height - height) / 2
            radius: height / 2
            color: toggle.settledChecked ? Theme.primary : Theme.surfaceContainerHighest
            border.width: toggle.settledChecked ? 0 : 2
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
                width: 28
                height: 28
                radius: 14
                x: Math.max(2, Math.min(parent.width - 2 - width, toggle.thumbPosition * parent.width - width / 2))
                y: (parent.height - height) / 2
                color: toggle.settledChecked ? Theme.textOnPrimary : Theme.outline
                scale: (toggle.pressed ? 28 : toggle.settledChecked ? 24 : 16) / 28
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
                        duration: 150
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: [0.31, 0.94, 0.34, 1, 1]
                    }
                }
                Behavior on color {
                    enabled: !Theme.morphing
                    ColorAnimation {
                        duration: Theme.motionDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: [0.2, 0, 0, 1, 1, 1]
                    }
                }
            }
        }
    }

    component DeviceRow: Rectangle {
        id: row
        required property string title
        required property string detail
        property string iconName: ""
        property real signalStrength: -1
        property bool active: false
        property Component trailingControl: null
        Layout.fillWidth: true
        implicitHeight: Math.max(64, connectionRow.implicitHeight + 16)
        radius: Theme.radiusMedium
        color: active ? Theme.secondaryContainer : Theme.surfaceContainerHigh

        RowLayout {
            id: connectionRow
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 12
            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: 19
                color: row.active
                    ? Qt.rgba(Theme.textOnSecondaryContainer.r, Theme.textOnSecondaryContainer.g, Theme.textOnSecondaryContainer.b, 0.14)
                    : Theme.surfaceContainerHighest
                BoxIcon {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    visible: row.signalStrength < 0 && row.iconName !== ""
                    name: row.iconName
                    tint: row.active ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
                }
                WifiSignalIcon {
                    anchors.centerIn: parent
                    visible: row.signalStrength >= 0
                    strength: Math.max(0, row.signalStrength)
                    activeTint: row.active ? Theme.textOnSecondaryContainer : Theme.primary
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2
                Label {
                    Layout.fillWidth: true
                    text: row.title
                    font.pixelSize: 15
                    font.styleName: "Bold Rounded"
                    color: row.active ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    text: row.detail
                    font.pixelSize: 13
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
        required property int position
        Layout.fillWidth: true
        Layout.preferredHeight: 56
        scale: 1
        contentItem: Item {
            BoxIcon {
                anchors.centerIn: parent
                width: 28
                height: 28
                name: button.iconName
                tint: button.prominent ? Theme.textOnPrimary : Theme.textOnSecondaryContainer
            }
        }
        background: Rectangle {
            radius: button.down ? 12 : 8
            topLeftRadius: button.position === 0 ? 28 : radius
            bottomLeftRadius: topLeftRadius
            topRightRadius: button.position === 2 ? 28 : radius
            bottomRightRadius: topRightRadius
            color: button.prominent ? Theme.primary : Theme.secondaryContainer
            border.width: button.visualFocus ? 2 : 0
            border.color: Theme.textOnSurface
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                topLeftRadius: parent.topLeftRadius
                bottomLeftRadius: parent.bottomLeftRadius
                topRightRadius: parent.topRightRadius
                bottomRightRadius: parent.bottomRightRadius
                color: button.prominent ? Theme.textOnPrimary : Theme.textOnSecondaryContainer
                opacity: button.down ? 0.1 : button.hovered ? 0.08 : 0
            }
            Behavior on radius {
                NumberAnimation {
                    duration: Theme.reducedMotion ? 0 : 150
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.31, 0.94, 0.34, 1, 1, 1]
                }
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
        readonly property var audio: node && node.ready ? node.audio : null
        readonly property bool muted: audio ? audio.muted : true
        readonly property int percent: audio ? Math.round(audio.volume * 100) : 0
        Layout.fillWidth: true
        implicitHeight: volumeColumn.implicitHeight + 28
        radius: Theme.radiusMedium
        color: Theme.surfaceContainerHigh

        ColumnLayout {
            id: volumeColumn
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                BoxIcon {
                    width: 20
                    height: 20
                    name: card.muted ? card.mutedIconName : card.iconName
                    tint: card.muted ? Theme.textOnSurfaceVariant : Theme.primary
                }
                Label {
                    Layout.fillWidth: true
                    text: card.title
                    font.pixelSize: 15
                    font.styleName: "Bold Rounded"
                }
                Label {
                    text: !card.audio ? "" : card.muted ? "Muted" : card.percent + "%"
                    color: card.muted ? Theme.error : Theme.textOnSurfaceVariant
                    font.styleName: "Bold Rounded"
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
                Layout.minimumHeight: 56
                enabled: !!card.audio
                from: 0
                to: 1
                stepSize: 0.01
                value: card.audio ? card.audio.volume : 0
                Accessible.name: card.title + " volume"
                Accessible.description: "Use left and right arrow keys to adjust the volume"
                onMoved: if (card.audio)
                    card.audio.volume = value
                BoxIcon {
                    readonly property int inset: 12
                    readonly property bool inFill: volumeSlider.inactiveTrack.width < width + 2 * inset
                    parent: inFill ? volumeSlider.activeTrack : volumeSlider.inactiveTrack
                    x: volumeSlider.mirrored ? inset : parent.width - width - inset
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !card.input && volumeSlider.enabled && parent.width >= width + 2 * inset
                    name: card.input ? "" : "material-music-note-filled"
                    tint: inFill ? Theme.textOnPrimary : Theme.textOnSecondaryContainer
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 14

        RowLayout {
            id: tabGroup
            Layout.fillWidth: true
            spacing: 2
            Accessible.role: Accessible.Grouping
            Accessible.name: "Control Center sections"
            SegmentTab {
                position: 0
                tabId: "audio"
                iconName: "boxicons-speaker-filled"
                labelText: "Audio"
            }
            SegmentTab {
                position: 1
                tabId: "network"
                iconName: "boxicons-wifi-filled"
                labelText: "Internet"
            }
            SegmentTab {
                position: 2
                tabId: "bluetooth"
                iconName: "boxicons-bluetooth-filled"
                labelText: "Bluetooth"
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
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.section === "audio"
                    spacing: 12

                    VolumeCard {
                        title: "Output"
                        iconName: "boxicons-speaker-filled"
                        mutedIconName: "boxicons-speaker-filled"
                        node: Pipewire.defaultAudioSink
                        devices: root.outputs
                        input: false
                    }

                    VolumeCard {
                        title: "Microphone"
                        iconName: "boxicons-microphone-filled"
                        mutedIconName: "boxicons-microphone-slash-filled"
                        node: Pipewire.defaultAudioSource
                        devices: root.inputs
                        input: true
                    }

                    Loader {
                        id: mediaPanel
                        readonly property var players: Mpris.players.values
                        property string selectedPlayer: ""
                        Layout.fillWidth: true
                        active: root.section === "audio" && players.length > 0
                        visible: active
                        onPlayersChanged: if (selectedPlayer && !players.some(player => player?.dbusName === selectedPlayer))
                            selectedPlayer = ""

                        sourceComponent: Rectangle {
                            id: media
                            readonly property MprisPlayer player: mediaPanel.players.find(player => player?.dbusName === mediaPanel.selectedPlayer)
                                ?? mediaPanel.players.find(player => player?.isPlaying) ?? mediaPanel.players[0] ?? null
                            readonly property string playerName: player?.identity || "Media player"
                            implicitHeight: mediaContent.implicitHeight + 28
                            radius: Theme.radiusMedium
                            color: Theme.surfaceContainerHigh
                            ColumnLayout {
                                id: mediaContent
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 12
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
                                        Layout.preferredWidth: 72
                                        Layout.preferredHeight: 72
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
                                                sourceSize.width: 144
                                                sourceSize.height: 144
                                                asynchronous: true
                                                fillMode: Image.PreserveAspectFit
                                            }
                                        }
                                        BoxIcon {
                                            anchors.centerIn: parent
                                            visible: !artwork.usableCover
                                            name: "boxicons-music-library-filled"
                                            width: 34
                                            height: 34
                                            tint: Theme.textOnSurfaceVariant
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        spacing: 4
                                        Label {
                                            Layout.fillWidth: true
                                            text: (mediaPanel.players.length > 1 ? "" : media.playerName + " · ")
                                                + MprisPlaybackState.toString(media.player?.playbackState ?? MprisPlaybackState.Stopped)
                                            font.pixelSize: 12
                                            color: Theme.textOnSurfaceVariant
                                        }
                                        Label {
                                            Layout.fillWidth: true
                                            text: media.player?.trackTitle || "No track title"
                                            font.pixelSize: 19
                                            font.styleName: "Bold Rounded"
                                            maximumLineCount: 2
                                            elide: Text.ElideRight
                                            color: Theme.textOnSurface
                                        }
                                        Label {
                                            Layout.fillWidth: true
                                            text: media.player?.trackArtist || media.player?.trackAlbum || "Unknown artist"
                                            maximumLineCount: 1
                                            elide: Text.ElideRight
                                            color: Theme.textOnSurfaceVariant
                                        }
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Accessible.role: Accessible.Grouping
                                    Accessible.name: "Playback controls for " + media.playerName
                                    PlaybackButton {
                                        position: 0
                                        iconName: "boxicons-skip-previous-filled"
                                        description: "Previous track in " + media.playerName
                                        enabled: !!media.player?.canControl && media.player.canGoPrevious
                                        onClicked: media.player?.previous()
                                    }
                                    PlaybackButton {
                                        position: 1
                                        iconName: media.player?.isPlaying ? "boxicons-pause-filled" : "boxicons-play-filled"
                                        prominent: true
                                        description: (media.player?.isPlaying ? "Pause" : "Play") + " in " + media.playerName
                                        enabled: !!media.player?.canControl && media.player.canTogglePlaying
                                        onClicked: media.player?.togglePlaying()
                                    }
                                    PlaybackButton {
                                        position: 2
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
                    visible: root.section === "network" && !wifiJoin.active
                    spacing: 10
                    readonly property bool networkService: Networking.backend !== NetworkBackendType.None
                    readonly property var wifiDevices: root.section === "network" ? Networking.devices.values.filter(device => device.type === DeviceType.Wifi) : []
                    readonly property bool canDiscoverWifi: wifiDevices.some(device => device?.nmManaged)
                    readonly property bool wifiListEmpty: wifiDevices.every(device => device.networks.values.length === 0)
                    readonly property var wiredDevices: root.section === "network" ? Networking.devices.values.filter(device => device.type === DeviceType.Wired) : []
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
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        spacing: 12
                        visible: internet.networkService
                        Rectangle {
                            Layout.preferredWidth: 38
                            Layout.preferredHeight: 38
                            radius: 19
                            color: root.wifiOn ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                            BoxIcon {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                name: "boxicons-wifi-filled"
                                tint: root.wifiOn ? Theme.primary : Theme.textOnSurfaceVariant
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 2
                            Label {
                                Layout.fillWidth: true
                                text: "Wi-Fi"
                                font.pixelSize: 15
                                font.styleName: "Bold Rounded"
                            }
                            Label {
                                Layout.fillWidth: true
                                font.pixelSize: 13
                                color: Theme.textOnSurfaceVariant
                                text: !root.hasWifi ? "No Wi-Fi adapter" : !Networking.wifiHardwareEnabled ? "Blocked by hardware"
                                    : wifiRequest.running ? (root.requestedWifi ? "Turning on…" : "Turning off…") : root.wifiOn ? "On" : "Off"
                            }
                        }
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
                    Repeater {
                        model: internet.wifiDevices
                        delegate: ColumnLayout {
                            id: wifiDevice
                            required property var modelData
                            Layout.fillWidth: true
                            visible: root.wifiOn && (modelData?.networks.values.length ?? 0) > 0
                            spacing: 6
                            Repeater {
                                model: (wifiDevice.modelData?.networks.values ?? []).slice().sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength))
                                delegate: DeviceRow {
                                    id: wifiRow
                                    required property var modelData
                                    readonly property bool needsSetup: root.needsWifiSetup(modelData)
                                    readonly property bool canActivate: (modelData?.device?.nmManaged ?? false) && !modelData.stateChanging
                                    title: modelData.name || "Unnamed Wi-Fi network"
                                    signalStrength: modelData.signalStrength
                                    active: modelData.connected
                                    detail: (modelData.connected || modelData.stateChanging ? ConnectionState.toString(modelData.state) + " · " : "")
                                        + root.wifiDetails(modelData)
                                    trailingControl: Component {
                                        GroupButton {
                                            enabled: wifiRow.canActivate
                                            onActiveRow: wifiRow.active
                                            text: wifiRow.active ? "Disconnect" : !wifiRow.needsSetup ? "Connect" : root.acceptsWifiPassword(wifiRow.modelData) ? "Join" : "Settings"
                                            description: (wifiRow.active ? "Disconnect " : text === "Settings" ? "Open Network settings for " : "Connect to ")
                                                + wifiRow.title + ", " + Math.round(wifiRow.modelData.signalStrength * 100) + "% signal"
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
                        running: root.shell.panel === "control" && root.section === "network"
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
                    active: root.shell.panel === "control" && root.section === "network" && !!root.wifiJoinNetwork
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
                            font.pixelSize: 18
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
                            leftPadding: 16
                            rightPadding: 16
                            placeholderText: "Wi-Fi password"
                            placeholderTextColor: Theme.textOnSurfaceVariant
                            color: Theme.textOnSurface
                            selectionColor: Theme.primary
                            selectedTextColor: Theme.textOnPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 15
                            echoMode: TextInput.Password
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                            readOnly: wifiJoinRequest.running
                            Accessible.name: placeholderText
                            background: Rectangle {
                                radius: Theme.radiusMedium
                                color: Theme.surfaceContainerHigh
                                border.width: passphrase.activeFocus && passphrase.focusReason !== Qt.MouseFocusReason ? 2 : 0
                                border.color: Theme.primary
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
                                    wifiSwitch.forceActiveFocus(Qt.TabFocusReason);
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
                    Layout.fillWidth: true
                    visible: root.section === "bluetooth"
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        spacing: 12
                        Rectangle {
                            Layout.preferredWidth: 38
                            Layout.preferredHeight: 38
                            radius: 19
                            color: root.adapter && root.adapter.enabled ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                            BoxIcon {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                name: "boxicons-bluetooth-filled"
                                tint: root.adapter && root.adapter.enabled ? Theme.primary : Theme.textOnSurfaceVariant
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 2
                            Label {
                                Layout.fillWidth: true
                                text: "Bluetooth"
                                font.pixelSize: 15
                                font.styleName: "Bold Rounded"
                            }
                            Label {
                                Layout.fillWidth: true
                                font.pixelSize: 13
                                color: root.adapter && root.adapter.state === BluetoothAdapterState.Blocked ? Theme.error : Theme.textOnSurfaceVariant
                                text: !root.adapter ? "No Bluetooth adapter"
                                    : root.adapter.state === BluetoothAdapterState.Blocked ? "Blocked by hardware"
                                    : BluetoothAdapterState.toString(root.adapter.state)
                            }
                        }
                        PanelSwitch {
                            enabled: root.adapter !== null && root.adapter.state !== BluetoothAdapterState.Blocked && root.adapter.state !== BluetoothAdapterState.Enabling && root.adapter.state !== BluetoothAdapterState.Disabling
                            settledChecked: root.adapter ? root.adapter.enabled : false
                            Accessible.name: "Bluetooth"
                            onChangeRequested: targetChecked => {
                                if (root.adapter)
                                    root.adapter.enabled = targetChecked;
                            }
                        }
                    }

                    Repeater {
                        model: root.section === "bluetooth" ? Bluetooth.devices : null
                        delegate: DeviceRow {
                            id: btRow
                            required property var modelData
                            visible: modelData.connected || modelData.paired || modelData.bonded
                            title: modelData.name || modelData.address
                            iconName: "boxicons-bluetooth-filled"
                            active: modelData.connected
                            detail: BluetoothDeviceState.toString(modelData.state)
                            trailingControl: Component {
                                GroupButton {
                                    enabled: btRow.modelData.adapter && btRow.modelData.adapter.enabled && btRow.modelData.state !== BluetoothDeviceState.Connecting && btRow.modelData.state !== BluetoothDeviceState.Disconnecting
                                    onActiveRow: btRow.active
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
                    Layout.preferredHeight: 4
                }
            }
        }
    }
}

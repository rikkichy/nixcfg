import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import Quickshell.Networking
import Quickshell.Bluetooth

Item {
    id: root
    required property var shell
    required property string section
    implicitWidth: 440
    implicitHeight: Math.min(560, content.implicitHeight)
    property bool showNetworks: true
    property bool showBluetooth: true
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
        Quickshell.execDetached(command);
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
        return Math.round(network.signalStrength * 100) + "% signal · " + security;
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
        if (!error || shell.panel !== "network" || !wifiOn)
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
            if (root.shell.panel !== "network" && !wifiJoinRequest.running)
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
                value: root.shell.panel === "network" && root.showNetworks && root.wifiOn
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

    component GroupButton: ExpressiveButton {
        id: button
        background: Rectangle {
            radius: button.down ? 8 : Theme.radiusSmall
            color: button.prominent ? Theme.primary : button.checked ? Theme.secondaryContainer : button.hovered ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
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

    component PanelSwitch: Switch {
        id: toggle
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
            color: toggle.checked ? Theme.primary : Theme.surfaceContainerHighest
            border.width: toggle.checked ? 0 : 2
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
                x: Math.max(2, Math.min(parent.width - 2 - width, toggle.visualPosition * parent.width - width / 2))
                y: (parent.height - height) / 2
                color: toggle.checked ? Theme.textOnPrimary : Theme.outline
                scale: (toggle.pressed ? 28 : toggle.checked ? 24 : 16) / 28
                Behavior on x {
                    enabled: !Theme.reducedMotion && !toggle.pressed
                    NumberAnimation {
                        duration: 350
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: [0.27, 1.06, 0.18, 1, 1]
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

    component NetworkRow: Rectangle {
        id: row
        required property string title
        required property string detail
        required property string iconName
        required property var network
        property bool wired: false
        readonly property bool connected: network?.connected ?? false
        readonly property bool needsSetup: root.needsWifiSetup(network)
        readonly property bool canActivate: (network?.device?.nmManaged ?? false) && !network.stateChanging
        Layout.fillWidth: true
        implicitHeight: connectionRow.implicitHeight + 12
        radius: Theme.radiusMedium
        color: connected ? Theme.secondaryContainer : Theme.surfaceContainerHigh

        RowLayout {
            id: connectionRow
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 10
            BoxIcon {
                name: row.iconName
                tint: row.connected ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2
                Label {
                    Layout.fillWidth: true
                    text: row.title
                    font.styleName: "Bold Rounded"
                    color: row.connected ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    text: row.detail
                    font.pixelSize: 13
                    color: row.connected ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }
            Loader {
                active: row.wired || !!row.network
                visible: active
                sourceComponent: row.wired ? ethernetControl : wifiControl
            }
        }

        Component {
            id: ethernetControl
            PanelSwitch {
                enabled: row.canActivate
                checked: row.connected
                Accessible.name: row.title + " connection"
                onToggled: {
                    checked = Qt.binding(() => row.connected);
                    root.activateNetwork(row.network);
                }
            }
        }
        Component {
            id: wifiControl
            GroupButton {
                enabled: row.canActivate
                text: row.connected ? "Disconnect" : !row.needsSetup ? "Connect" : root.acceptsWifiPassword(row.network) ? "Join…" : "Settings"
                description: row.connected ? "Disconnect " + row.title
                    : text === "Settings" ? "Open Network settings for " + row.title
                    : "Connect to " + row.title
                onClicked: root.activateNetwork(row.network)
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

    component VolumeControl: ColumnLayout {
        id: volumeControl
        required property string title
        required property var node
        required property var devices
        required property bool input
        readonly property var audio: node && node.ready ? node.audio : null
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            ExpressiveComboBox {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                enabled: volumeControl.devices.length > 1
                model: volumeControl.devices
                textRole: "description"
                currentIndex: volumeControl.devices.indexOf(volumeControl.node)
                displayText: volumeControl.node ? (volumeControl.node.description || volumeControl.node.nickname || volumeControl.node.name) : (Pipewire.ready ? "No audio device" : "PipeWire unavailable")
                Accessible.name: "Select " + volumeControl.title.toLowerCase() + " device"
                onActivated: index => {
                    if (volumeControl.input)
                        Pipewire.preferredDefaultAudioSource = volumeControl.devices[index];
                    else
                        Pipewire.preferredDefaultAudioSink = volumeControl.devices[index];
                }
            }
            PanelSwitch {
                enabled: !!volumeControl.audio
                checked: volumeControl.audio ? !volumeControl.audio.muted : false
                Accessible.name: volumeControl.input ? "Microphone enabled" : "Sound enabled"
                Accessible.description: checked ? "Turn off to mute" : "Turn on to unmute"
                onToggled: if (volumeControl.audio)
                    volumeControl.audio.muted = !checked
            }
        }
        ExpressiveSlider {
            Layout.fillWidth: true
            Layout.minimumHeight: 56
            enabled: !!volumeControl.audio
            from: 0
            to: 1
            stepSize: 0.01
            value: volumeControl.audio ? volumeControl.audio.volume : 0
            Accessible.name: volumeControl.title + " volume"
            Accessible.description: "Use left and right arrow keys to adjust the volume"
            onMoved: if (volumeControl.audio)
                volumeControl.audio.volume = value
        }
    }

    ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            id: content
            width: scroll.availableWidth
            spacing: 12

            ColumnLayout {
                id: internet
                Layout.fillWidth: true
                visible: root.section === "network" && !wifiJoin.active
                spacing: 10
                readonly property bool networkService: Networking.backend !== NetworkBackendType.None
                readonly property var wifiDevices: root.section === "network" ? Networking.devices.values.filter(device => device.type === DeviceType.Wifi) : []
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
                    delegate: NetworkRow {
                        required property var modelData
                        title: "Ethernet"
                        iconName: "boxicons-ethernet-filled"
                        wired: true
                        network: modelData.network
                        detail: modelData.name + " · " + (!modelData.nmManaged ? "Unmanaged"
                            : !modelData.hasLink ? "Cable unplugged"
                            : ConnectionState.toString(network?.state ?? modelData.state))
                            + (modelData.hasLink && modelData.linkSpeed > 0
                                ? " · " + (modelData.linkSpeed >= 1000 ? modelData.linkSpeed / 1000 + " Gb/s" : modelData.linkSpeed + " Mb/s") : "")
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                    spacing: 10
                    visible: internet.networkService
                    BoxIcon {
                        name: "boxicons-wifi-filled"
                        tint: root.wifiOn ? Theme.primary : Theme.textOnSurfaceVariant
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Label {
                            Layout.fillWidth: true
                            text: "Wi-Fi"
                            font.styleName: "Bold Rounded"
                        }
                        Label {
                            Layout.fillWidth: true
                            color: Theme.textOnSurfaceVariant
                            text: !root.hasWifi ? "No Wi-Fi adapter" : !Networking.wifiHardwareEnabled ? "Blocked by hardware"
                                : wifiRequest.running ? (root.requestedWifi ? "Turning on…" : "Turning off…") : root.wifiOn ? "On" : "Off"
                        }
                    }
                    PanelSwitch {
                        id: wifiSwitch
                        enabled: root.hasWifi && Networking.wifiHardwareEnabled && !wifiRequest.running
                        checked: root.wifiOn
                        Accessible.name: "Wi-Fi"
                        onToggled: {
                            root.requestedWifi = checked;
                            checked = Qt.binding(() => root.wifiOn);
                            root.networkError = "";
                            wifiRequest.restart();
                            Networking.wifiEnabled = root.requestedWifi;
                        }
                    }
                }
                ExpressiveButton {
                    Layout.fillWidth: true
                    visible: root.wifiOn
                    text: (root.showNetworks ? "Hide" : "Show") + " available Wi-Fi networks"
                    onClicked: root.showNetworks = !root.showNetworks
                }
                Repeater {
                    model: internet.wifiDevices
                    delegate: ColumnLayout {
                        id: wifiDevice
                        required property var modelData
                        Layout.fillWidth: true
                        visible: root.wifiOn
                        spacing: 4
                        Repeater {
                            model: wifiDevice.modelData?.networks ?? null
                            delegate: NetworkRow {
                                required property var modelData
                                visible: modelData.connected || modelData.stateChanging || root.showNetworks
                                title: modelData.name || "Unnamed Wi-Fi network"
                                iconName: "boxicons-wifi-filled"
                                network: modelData
                                detail: (modelData.connected || modelData.stateChanging ? ConnectionState.toString(modelData.state) + " · " : "")
                                    + root.wifiDetails(modelData)
                            }
                        }
                    }
                }
                Label {
                    Layout.fillWidth: true
                    visible: root.wifiOn && root.showNetworks && internet.wifiDevices.every(device => device.networks.values.length === 0)
                    text: "No Wi-Fi networks found yet."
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
                active: root.shell.panel === "network" && !!root.wifiJoinNetwork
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

            Rectangle {
                visible: root.section === "bluetooth"
                Layout.fillWidth: true
                implicitHeight: connectivity.implicitHeight + 24
                radius: Theme.radiusLarge
                color: Theme.surfaceContainer
                ColumnLayout {
                    id: connectivity
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: root.section === "bluetooth"
                        spacing: 10
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            GroupButton {
                                Layout.fillWidth: true
                                text: root.adapter ? "Bluetooth · " + BluetoothAdapterState.toString(root.adapter.state) : "Bluetooth unavailable"
                                checked: root.adapter ? root.adapter.enabled : false
                                enabled: root.adapter !== null && root.adapter.state !== BluetoothAdapterState.Blocked && root.adapter.state !== BluetoothAdapterState.Enabling && root.adapter.state !== BluetoothAdapterState.Disabling
                                description: "Toggle Bluetooth adapter"
                                onClicked: root.adapter.enabled = !root.adapter.enabled
                            }
                            GroupButton {
                                Layout.preferredWidth: 88
                                text: root.showBluetooth ? "Less" : "Devices"
                                checked: root.showBluetooth
                                description: "Show Bluetooth devices"
                                onClicked: root.showBluetooth = !root.showBluetooth
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: !root.adapter || root.adapter.state === BluetoothAdapterState.Blocked
                            text: root.adapter ? "Bluetooth is blocked by the hardware radio switch." : "No Bluetooth adapter available"
                            color: root.adapter ? Theme.error : Theme.textOnSurfaceVariant
                        }
                        Repeater {
                            model: root.section === "bluetooth" ? Bluetooth.devices : null
                            delegate: GroupButton {
                                required property var modelData
                                Layout.fillWidth: true
                                visible: modelData.connected || (root.showBluetooth && (modelData.paired || modelData.bonded))
                                text: (modelData.name || modelData.address) + " · " + BluetoothDeviceState.toString(modelData.state)
                                checked: modelData.connected
                                enabled: modelData.adapter && modelData.adapter.enabled && modelData.state !== BluetoothDeviceState.Connecting && modelData.state !== BluetoothDeviceState.Disconnecting
                                description: (modelData.connected ? "Disconnect " : "Connect ") + (modelData.name || modelData.address)
                                onClicked: {
                                    root.bluetoothError = "";
                                    if (modelData.connected)
                                        modelData.disconnect();
                                    else
                                        root.connectBluetooth(modelData);
                                }
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: root.bluetoothError.length > 0
                            text: root.bluetoothError
                            color: Theme.error
                        }
                        GroupButton {
                            Layout.fillWidth: true
                            text: "Bluetooth settings & pairing"
                            description: "Discover, pair and manage Bluetooth devices in Blueman"
                            onClicked: root.launch(["blueman-manager"])
                        }
                    }
                }
            }

            Rectangle {
                visible: root.section === "microphone" || root.section === "sound"
                Layout.fillWidth: true
                implicitHeight: audioControls.implicitHeight + 32
                radius: Theme.radiusLarge
                color: Theme.surfaceContainer
                ColumnLayout {
                    id: audioControls
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 16
                    VolumeControl {
                        Layout.fillWidth: true
                        title: root.section === "microphone" ? "Input" : "Output"
                        node: root.section === "microphone" ? Pipewire.defaultAudioSource : Pipewire.defaultAudioSink
                        devices: root.section === "microphone" ? root.inputs : root.outputs
                        input: root.section === "microphone"
                    }
                    ExpressiveButton {
                        Layout.fillWidth: true
                        text: "Audio settings"
                        description: "Manage applications, audio devices and profiles"
                        onClicked: root.launch(["pavucontrol"])
                    }
                }
            }

            Label {
                visible: root.section === "sound" && Mpris.players.values.length === 0
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                text: "Nothing playing · Open a media app to see playback controls."
                color: Theme.textOnSurfaceVariant
            }
            Repeater {
                model: root.section === "sound" ? Mpris.players : null
                delegate: Rectangle {
                    id: media
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: mediaContent.implicitHeight + 32
                    radius: Theme.radiusExtraLarge
                    color: Theme.surfaceContainerHigh
                    ColumnLayout {
                        id: mediaContent
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 12
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            Rectangle {
                                Layout.preferredWidth: 80
                                Layout.preferredHeight: 80
                                radius: Theme.radiusMedium
                                color: Theme.surfaceContainerHigh
                                Image {
                                    id: artwork
                                    readonly property bool usableCover: status === Image.Ready && paintedHeight > 0 && paintedWidth < paintedHeight * 1.5
                                    opacity: usableCover ? 1 : 0
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    source: media.modelData.trackArtUrl
                                    sourceSize.width: 144
                                    sourceSize.height: 144
                                    asynchronous: true
                                    fillMode: Image.PreserveAspectFit
                                }
                                BoxIcon {
                                    anchors.centerIn: parent
                                    visible: !artwork.usableCover
                                    name: "boxicons-music-library-filled"
                                    width: 36
                                    height: 36
                                    tint: Theme.textOnSurfaceVariant
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Label {
                                    Layout.fillWidth: true
                                    text: media.modelData.identity + " · " + MprisPlaybackState.toString(media.modelData.playbackState)
                                    font.pixelSize: 12
                                    color: Theme.textOnSurfaceVariant
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: media.modelData.trackTitle || "No track title"
                                    font.pixelSize: 21
                                    font.styleName: "Bold Rounded"
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    color: Theme.textOnSurface
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: media.modelData.trackArtist || media.modelData.trackAlbum || "Unknown artist"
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
                            Accessible.name: "Playback controls for " + media.modelData.identity
                            PlaybackButton {
                                position: 0
                                iconName: "boxicons-skip-previous-filled"
                                description: "Previous track in " + media.modelData.identity
                                enabled: media.modelData.canControl && media.modelData.canGoPrevious
                                onClicked: media.modelData.previous()
                            }
                            PlaybackButton {
                                position: 1
                                iconName: media.modelData.isPlaying ? "boxicons-pause-filled" : "boxicons-play-filled"
                                prominent: true
                                description: (media.modelData.isPlaying ? "Pause" : "Play") + " in " + media.modelData.identity
                                enabled: media.modelData.canControl && media.modelData.canTogglePlaying
                                onClicked: media.modelData.togglePlaying()
                            }
                            PlaybackButton {
                                position: 2
                                iconName: "boxicons-skip-next-filled"
                                description: "Next track in " + media.modelData.identity
                                enabled: media.modelData.canControl && media.modelData.canGoNext
                                onClicked: media.modelData.next()
                            }
                        }
                    }
                }
            }

            Item {
                Layout.preferredHeight: 4
            }
        }
    }
}

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Networking
import Quickshell.Bluetooth

PanelWindow {
    id: bar

    required property var shell
    required property var modelData
    property bool trayExpanded: false
    onVisibleChanged: if (!visible)
        trayExpanded = false
    screen: modelData
    visible: shell.barsVisible
    anchors {
        left: true
        top: true
        bottom: true
    }
    implicitWidth: 64
    exclusiveZone: 64
    color: "transparent"
    WlrLayershell.namespace: "expressive-bar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    readonly property var monitor: Hyprland.monitors.values.find(candidate => candidate.name === screen.name) || null
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var outputAudio: sink && sink.ready ? sink.audio : null
    readonly property var inputAudio: source && source.ready ? source.audio : null
    readonly property var networkDevice: Networking.devices.values.find(device => device.connected) || null
    readonly property bool bluetoothEnabled: Bluetooth.adapters.values.some(adapter => adapter.enabled)
    readonly property int bluetoothConnections: Bluetooth.devices.values.filter(device => device.connected).length
    readonly property var activeWorkspace: {
        const specialName = monitor?.lastIpcObject.specialWorkspace?.name;
        return (specialName ? Hyprland.workspaces.values.find(workspace => workspace.name === specialName) : null) || monitor?.activeWorkspace || null;
    }
    readonly property var occupiedWorkspaces: Hyprland.workspaces.values.filter(workspace => workspace.monitor === monitor && workspace.toplevels.values.length > 0).sort((a, b) => a.id - b.id)

    PwObjectTracker {
        objects: [bar.sink, bar.source].filter(node => node !== null)
    }
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    function triggerForPanel(name) {
        return name === "calendar" ? clockButton
            : name === "notifications" ? notificationsButton
            : name === "microphone" ? microphoneButton
            : name === "network" ? networkButton
            : name === "bluetooth" ? bluetoothButton
            : volumeButton;
    }

    function changeVolume(delta) {
        if (outputAudio)
            outputAudio.volume = Math.max(0, Math.min(1, outputAudio.volume + delta));
    }

    component RailButton: ExpressiveButton {
        width: 48
        implicitWidth: 48
        implicitHeight: 48
        flat: true
    }

    component StatusRailButton: RailButton {
        id: statusButton
        property color iconTint: statusButton.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface
        property string badgeName: ""
        property color badgeColor: Theme.surfaceContainerHighest
        property color badgeTint: Theme.textOnSurface
        property bool liveDot: false
        property color liveDotColor: Theme.tertiary

        contentItem: Item {
            BoxIcon {
                anchors.centerIn: parent
                width: 20
                height: 20
                name: statusButton.iconName
                tint: statusButton.iconTint
            }
            Rectangle {
                visible: statusButton.liveDot && statusButton.badgeName === ""
                z: 1
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: 9
                anchors.verticalCenterOffset: -9
                width: 7
                height: 7
                radius: 3.5
                color: statusButton.liveDotColor
                border.width: 1
                border.color: Theme.surface
            }
            Rectangle {
                visible: statusButton.badgeName !== ""
                z: 1
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: 9
                anchors.verticalCenterOffset: 9
                width: 15
                height: 15
                radius: 7.5
                color: statusButton.badgeColor
                border.width: 1
                border.color: Theme.surface
                BoxIcon {
                    anchors.centerIn: parent
                    width: 10
                    height: 10
                    name: statusButton.badgeName
                    tint: statusButton.badgeTint
                }
            }
        }
    }

    Rectangle {
        id: railFrame
        anchors {
            fill: parent
            leftMargin: 8
            topMargin: 10
            bottomMargin: 10
        }
        radius: Theme.radiusLarge
        color: Theme.surface
        border.width: 1
        border.color: Theme.borderSubtle
        clip: true

        Keys.onEscapePressed: {
            if (bar.trayExpanded) {
                bar.trayExpanded = false;
                trayToggle.forceActiveFocus();
            }
        }

        ColumnLayout {
            anchors {
                fill: parent
                topMargin: 6
                bottomMargin: 6
            }
            spacing: 4

            Flickable {
                id: workspaceScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: workspaceButtons.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick
                ScrollBar.vertical: ScrollBar {
                    policy: workspaceScroll.contentHeight > workspaceScroll.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                }

                Column {
                    id: workspaceButtons
                    width: workspaceScroll.width
                    spacing: 4
                    Repeater {
                        model: ScriptModel {
                            comparisonMode: ObjectComparison.Identity
                            values: bar.occupiedWorkspaces
                        }
                        delegate: RailButton {
                            id: workspaceButton
                            required property var modelData
                            readonly property bool selected: modelData === bar.activeWorkspace
                            readonly property string workspaceIcon: modelData.name === "special:communication" ? "boxicons-message-circle-dots-2-filled"
                                : modelData.name === "special:music" ? "boxicons-music-library-filled"
                                : modelData.name === "special:sysmon" ? "boxicons-slider-filled"
                                : modelData.id < 0 ? "boxicons-layers-filled" : ""
                            anchors.horizontalCenter: parent.horizontalCenter
                            checked: selected
                            prominent: selected
                            text: workspaceIcon ? "" : String(modelData.id)
                            description: "Workspace " + modelData.name + (modelData.toplevels.values.length > 0 ? "\n" + modelData.toplevels.values.map(window => window.title).join("\n") : "")
                            onClicked: modelData.activate()
                            onActiveFocusChanged: {
                                if (!activeFocus)
                                    return;
                                const top = mapToItem(workspaceButtons, 0, 0).y;
                                if (top < workspaceScroll.contentY)
                                    workspaceScroll.contentY = top;
                                else if (top + height > workspaceScroll.contentY + workspaceScroll.height)
                                    workspaceScroll.contentY = top + height - workspaceScroll.height;
                            }
                            background: Rectangle {
                                radius: workspaceButton.down ? 6 : Theme.radiusMedium
                                color: workspaceButton.selected ? Theme.primary
                                    : workspaceButton.modelData.urgent ? Theme.tertiaryContainer
                                    : workspaceButton.hovered ? Theme.surfaceContainerHigh
                                    : "transparent"
                                border.width: workspaceButton.visualFocus ? 2 : workspaceButton.modelData.urgent && !workspaceButton.selected ? 1 : 0
                                border.color: workspaceButton.visualFocus ? Theme.outline : Theme.tertiary
                                Behavior on radius {
                                    enabled: !Theme.reducedMotion
                                    NumberAnimation {
                                        duration: 120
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
                            contentItem: Item {
                                Text {
                                    anchors.fill: parent
                                    visible: !workspaceButton.workspaceIcon
                                    text: workspaceButton.text
                                    color: workspaceButton.selected ? Theme.textOnPrimary
                                        : workspaceButton.modelData.urgent ? Theme.textOnTertiaryContainer
                                        : Theme.textOnSurfaceVariant
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 15
                                    font.bold: workspaceButton.selected || workspaceButton.modelData.urgent
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                BoxIcon {
                                    anchors.centerIn: parent
                                    width: 20
                                    height: 20
                                    visible: workspaceButton.workspaceIcon !== ""
                                    name: workspaceButton.workspaceIcon
                                    tint: workspaceButton.selected ? Theme.textOnPrimary
                                        : workspaceButton.modelData.urgent ? Theme.textOnTertiaryContainer
                                        : Theme.textOnSurfaceVariant
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: trayCapsule
                visible: SystemTray.items.values.length > 0
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 48
                implicitHeight: trayToggle.height + trayViewport.height
                radius: Theme.radiusMedium
                color: bar.trayExpanded ? Theme.surfaceContainerHigh : "transparent"
                border.width: bar.trayExpanded ? 1 : 0
                border.color: Theme.borderSubtle
                property real expansion: bar.trayExpanded ? 1 : 0
                Behavior on expansion {
                    enabled: !Theme.reducedMotion
                    NumberAnimation {
                        duration: 170
                        easing.type: Easing.OutCubic
                    }
                }
                ScrollView {
                    id: trayViewport
                    readonly property real maximumHeight: Math.max(48, Math.min(240, railFrame.height * 0.34))
                    anchors.top: parent.top
                    width: parent.width
                    height: Math.min(maximumHeight, Math.min(trayIcons.implicitHeight + 8, maximumHeight) * Math.max(0, trayCapsule.expansion))
                    topPadding: 4
                    bottomPadding: 4
                    clip: true
                    enabled: bar.trayExpanded
                    visible: height > 0
                    contentWidth: availableWidth
                    opacity: Math.max(0, Math.min(1, trayCapsule.expansion))
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    Column {
                        id: trayIcons
                        width: trayViewport.availableWidth
                        spacing: 2
                        Repeater {
                            model: SystemTray.items
                            delegate: ExpressiveButton {
                                id: trayButton
                                width: 48
                                implicitWidth: 48
                                implicitHeight: 48
                                flat: true
                                anchors.horizontalCenter: parent.horizontalCenter
                                required property var modelData
                                description: modelData.tooltipTitle || modelData.title || modelData.id
                                checked: modelData.status === Status.NeedsAttention
                                onClicked: modelData.onlyMenu && modelData.hasMenu ? trayMenu.open() : modelData.activate()
                                contentItem: Item {
                                    Image {
                                        anchors.centerIn: parent
                                        width: Math.min(22, parent.width, parent.height)
                                        height: width
                                        source: trayButton.modelData.icon
                                        sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
                                        fillMode: Image.PreserveAspectFit
                                    }
                                }
                                TrayMenu {
                                    id: trayMenu
                                    menuHandle: trayButton.modelData.menu
                                    x: trayButton.width + 12
                                    y: 0
                                }
                                TapHandler {
                                    acceptedButtons: Qt.RightButton
                                    onTapped: if (trayButton.modelData.hasMenu)
                                        trayMenu.open()
                                }
                                TapHandler {
                                    acceptedButtons: Qt.MiddleButton
                                    onTapped: trayButton.modelData.secondaryActivate()
                                }
                                WheelHandler {
                                    onWheel: event => {
                                        trayButton.modelData.scroll(event.angleDelta.y || event.angleDelta.x, event.angleDelta.y === 0);
                                        event.accepted = true;
                                    }
                                }
                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && event.modifiers & Qt.ShiftModifier)) {
                                        if (modelData.hasMenu)
                                            trayMenu.open();
                                        event.accepted = true;
                                    }
                                }
                            }
                        }
                    }
                }
                RailButton {
                    id: trayToggle
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    checked: bar.trayExpanded
                    enabled: SystemTray.items.values.length > 0
                    description: (bar.trayExpanded ? "Fold" : "Show") + " system tray · " + SystemTray.items.values.length + " items"
                    onClicked: bar.trayExpanded = !bar.trayExpanded
                    contentItem: Item {
                        BoxIcon {
                            anchors.centerIn: parent
                            width: 18
                            height: 18
                            name: "boxicons-chevron-up-filled"
                            tint: trayToggle.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
                            rotation: bar.trayExpanded ? 180 : 0
                            Behavior on rotation {
                                enabled: !Theme.reducedMotion
                                NumberAnimation {
                                    duration: 150
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 28
                implicitHeight: 1
                color: Theme.borderSubtle
            }

            Column {
                id: lower
                Layout.alignment: Qt.AlignHCenter
                spacing: 2

                StatusRailButton {
                    id: microphoneButton
                    iconName: bar.inputAudio?.muted ? "boxicons-microphone-slash-filled" : "boxicons-microphone-filled"
                    checked: shell.panel === "microphone" && shell.panelScreen === bar.screen
                    liveDot: bar.inputAudio !== null && !bar.inputAudio.muted
                    liveDotColor: Theme.tertiary
                    iconTint: bar.inputAudio && !bar.inputAudio.muted ? Theme.tertiary : checked ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
                    description: bar.inputAudio ? "Microphone" + (bar.inputAudio.muted ? ", muted" : ", live") + ". Open audio controls; right click to mute" : "Microphone controls; no input device available"
                    onClicked: shell.togglePanel("microphone", bar.screen, microphoneButton)
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: if (bar.inputAudio)
                            bar.inputAudio.muted = !bar.inputAudio.muted
                    }
                }

                StatusRailButton {
                    id: volumeButton
                    readonly property real level: bar.outputAudio ? Math.max(0, Math.min(1, bar.outputAudio.volume)) : 0
                    iconName: "boxicons-speaker-filled"
                    badgeName: bar.outputAudio?.muted ? "boxicons-x-filled" : ""
                    badgeColor: Theme.error
                    badgeTint: Theme.surface
                    iconTint: bar.outputAudio?.muted ? Theme.error : checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                    checked: shell.panel === "sound" && shell.panelScreen === bar.screen
                    description: bar.outputAudio ? "Volume " + Math.round(bar.outputAudio.volume * 100) + "%" + (bar.outputAudio.muted ? ", muted" : "") + ". Open sound controls; scroll to adjust; right click or M to mute" : "Sound controls; no audio output"
                    onClicked: shell.togglePanel("sound", bar.screen, volumeButton)
                    Rectangle {
                        visible: bar.outputAudio !== null && !bar.outputAudio.muted
                        z: 1
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 5
                        width: 24
                        height: 3
                        radius: 1.5
                        color: Theme.surfaceContainerHighest
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.width * volumeButton.level
                            radius: parent.radius
                            color: Theme.primary
                        }
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: if (bar.outputAudio)
                            bar.outputAudio.muted = !bar.outputAudio.muted
                    }
                    WheelHandler {
                        onWheel: event => {
                            bar.changeVolume(event.angleDelta.y / 120 * 0.05);
                            event.accepted = true;
                        }
                    }
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_M && bar.outputAudio) {
                            bar.outputAudio.muted = !bar.outputAudio.muted;
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                            bar.changeVolume(event.key === Qt.Key_Up ? 0.05 : -0.05);
                            event.accepted = true;
                        }
                    }
                }

                StatusRailButton {
                    id: networkButton
                    readonly property bool degraded: bar.networkDevice !== null && (Networking.connectivity === NetworkConnectivity.Portal || Networking.connectivity === NetworkConnectivity.Limited)
                    iconName: !bar.networkDevice ? "boxicons-plug-connect-filled" : degraded ? "boxicons-wifi-filled" : bar.networkDevice.type === DeviceType.Wired ? "boxicons-ethernet-filled" : "boxicons-wifi-filled"
                    badgeName: degraded ? "boxicons-alert-triangle-filled" : ""
                    badgeColor: Theme.tertiaryContainer
                    badgeTint: Theme.textOnTertiaryContainer
                    iconTint: !bar.networkDevice ? Theme.error : checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                    checked: shell.panel === "network" && shell.panelScreen === bar.screen
                    description: (bar.networkDevice ? bar.networkDevice.name + ": " + NetworkConnectivity.toString(Networking.connectivity) : "Network disconnected") + ". Open network controls"
                    onClicked: shell.togglePanel("network", bar.screen, networkButton)
                }

                StatusRailButton {
                    id: bluetoothButton
                    iconName: "boxicons-bluetooth-filled"
                    badgeName: !bar.bluetoothEnabled ? "boxicons-x-filled" : bar.bluetoothConnections > 0 ? "boxicons-check-filled" : ""
                    badgeColor: bar.bluetoothConnections > 0 ? Theme.primary : Theme.surfaceContainerHighest
                    badgeTint: bar.bluetoothConnections > 0 ? Theme.textOnPrimary : Theme.textOnSurfaceVariant
                    iconTint: !bar.bluetoothEnabled ? Theme.textOnSurfaceVariant : bar.bluetoothConnections > 0 ? Theme.primary : checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                    checked: shell.panel === "bluetooth" && shell.panelScreen === bar.screen
                    description: (bar.bluetoothEnabled ? "Bluetooth on, " + bar.bluetoothConnections + " connected devices" : "Bluetooth off") + ". Open Bluetooth controls"
                    onClicked: shell.togglePanel("bluetooth", bar.screen, bluetoothButton)
                }

                StatusRailButton {
                    id: notificationsButton
                    iconName: shell.notifications.dnd ? "boxicons-bell-slash-filled" : shell.notifications.count > 0 ? "boxicons-bell-filled" : "boxicons-bell-check-filled"
                    iconTint: shell.notifications.dnd ? Theme.tertiary : checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                    checked: shell.panel === "notifications" && shell.panelScreen === bar.screen
                    description: (shell.notifications.dnd ? "Do not disturb. " : "") + shell.notifications.count + " notifications"
                    onClicked: shell.togglePanel("notifications", bar.screen, notificationsButton)
                    Rectangle {
                        visible: shell.notifications.count > 0
                        z: 2
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: 10
                        anchors.verticalCenterOffset: -10
                        width: Math.max(17, countLabel.implicitWidth + 6)
                        height: 17
                        radius: 8.5
                        color: Theme.primary
                        border.width: 1
                        border.color: Theme.surface
                        Text {
                            id: countLabel
                            anchors.centerIn: parent
                            text: shell.notifications.count > 9 ? "9+" : shell.notifications.count
                            color: Theme.textOnPrimary
                            font.family: Theme.monoFamily
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 28
                implicitHeight: 1
                color: Theme.borderSubtle
            }

            RailButton {
                id: clockButton
                Layout.alignment: Qt.AlignHCenter
                implicitHeight: 68
                checked: shell.panel === "calendar" && shell.panelScreen === bar.screen
                description: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy, HH:mm") + ". Open calendar"
                onClicked: shell.togglePanel("calendar", bar.screen, clockButton)
                contentItem: Item {
                    Column {
                        anchors.centerIn: parent
                        spacing: 2
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(clock.date, "HH\nmm")
                            color: clockButton.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                            font.family: Theme.monoFamily
                            font.pixelSize: 17
                            font.bold: true
                            lineHeight: 0.92
                            horizontalAlignment: Text.AlignHCenter
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(clock.date, "dd/MM")
                            color: clockButton.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
                            font.family: Theme.monoFamily
                            font.pixelSize: 10
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                }
            }
        }
    }
}

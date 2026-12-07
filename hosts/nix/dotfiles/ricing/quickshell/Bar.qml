import QtQuick
import QtQuick.Controls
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
    property bool eventsArmed: false
    property bool sinkArmed: false
    property bool sourceArmed: false
    property bool lastSinkMuted: false
    property bool lastSourceMuted: false
    property bool lastBtEnabled: false
    property int lastBtConnections: 0
    property string lastNetworkStateKey: ""
    property var eventQueue: []
    property var activeEvent: null
    property var displayedEvent: null
    property var pendingEvent: null
    property real iconMorphScale: 1
    property real iconMorphOpacity: 1

    onVisibleChanged: {
        if (!visible) {
            trayExpanded = false;
            clearEventMorph();
        }
    }
    screen: modelData
    visible: shell.barsVisible
    anchors {
        left: true
        top: true
        bottom: true
    }
    implicitWidth: 72
    exclusiveZone: 72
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
    readonly property string networkStateKey: !networkDevice ? "down"
        : (Networking.connectivity === NetworkConnectivity.Portal || Networking.connectivity === NetworkConnectivity.Limited) ? "limited"
        : networkDevice.type === DeviceType.Wired ? "wired" : "wifi"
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

    Timer {
        id: eventsArmTimer
        interval: 600
        running: true
        onTriggered: {
            bar.lastBtEnabled = bar.bluetoothEnabled;
            bar.lastBtConnections = bar.bluetoothConnections;
            bar.lastNetworkStateKey = bar.networkStateKey;
            if (bar.outputAudio) {
                bar.lastSinkMuted = bar.outputAudio.muted;
                bar.sinkArmed = true;
            }
            if (bar.inputAudio) {
                bar.lastSourceMuted = bar.inputAudio.muted;
                bar.sourceArmed = true;
            }
            bar.eventsArmed = true;
        }
    }

    onSinkChanged: sinkArmed = false
    onSourceChanged: sourceArmed = false
    onOutputAudioChanged: {
        if (outputAudio) {
            lastSinkMuted = outputAudio.muted;
            sinkArmed = true;
        } else {
            sinkArmed = false;
        }
    }
    onInputAudioChanged: {
        if (inputAudio) {
            lastSourceMuted = inputAudio.muted;
            sourceArmed = true;
        } else {
            sourceArmed = false;
        }
    }

    Connections {
        target: bar.outputAudio
        function onMutedChanged() {
            if (!bar.eventsArmed || !bar.sinkArmed || !bar.outputAudio)
                return;
            const muted = bar.outputAudio.muted;
            if (muted === bar.lastSinkMuted)
                return;
            bar.lastSinkMuted = muted;
            bar.enqueueEvent(
                "audio",
                "sound",
                "boxicons-speaker-filled",
                muted ? "boxicons-x-filled" : "",
                muted ? "muted" : "secondary"
            );
        }
    }

    Connections {
        target: bar.inputAudio
        function onMutedChanged() {
            if (!bar.eventsArmed || !bar.sourceArmed || !bar.inputAudio)
                return;
            const muted = bar.inputAudio.muted;
            if (muted === bar.lastSourceMuted)
                return;
            bar.lastSourceMuted = muted;
            bar.enqueueEvent(
                "mic",
                "microphone",
                muted ? "boxicons-microphone-slash-filled" : "boxicons-microphone-filled",
                "",
                muted ? "muted" : "tertiary"
            );
        }
    }

    onBluetoothConnectionsChanged: {
        if (!eventsArmed || bluetoothConnections === lastBtConnections)
            return;
        const connected = bluetoothConnections > lastBtConnections;
        lastBtConnections = bluetoothConnections;
        enqueueEvent(
            "bluetooth",
            "bluetooth",
            "boxicons-bluetooth-filled",
            connected ? "boxicons-check-filled" : "boxicons-x-filled",
            connected ? "primary" : "neutral"
        );
    }

    onBluetoothEnabledChanged: {
        if (!eventsArmed || bluetoothEnabled === lastBtEnabled)
            return;
        lastBtEnabled = bluetoothEnabled;
        enqueueEvent(
            "bluetooth",
            "bluetooth",
            "boxicons-bluetooth-filled",
            bluetoothEnabled ? "" : "boxicons-x-filled",
            bluetoothEnabled ? "secondary" : "neutral"
        );
    }

    onNetworkStateKeyChanged: {
        if (!eventsArmed || networkStateKey === lastNetworkStateKey)
            return;
        lastNetworkStateKey = networkStateKey;
        if (networkStateKey === "down")
            enqueueEvent("network", "network", "boxicons-plug-connect-filled", "boxicons-x-filled", "muted");
        else if (networkStateKey === "limited")
            enqueueEvent("network", "network", "boxicons-wifi-filled", "boxicons-alert-triangle-filled", "tertiary");
        else if (networkStateKey === "wired")
            enqueueEvent("network", "network", "boxicons-ethernet-filled", "boxicons-check-filled", "primary");
        else
            enqueueEvent("network", "network", "boxicons-wifi-filled", "boxicons-check-filled", "primary");
    }

    function clearEventMorph() {
        eventHoldTimer.stop();
        morphSwap.stop();
        eventQueue = [];
        activeEvent = null;
        displayedEvent = null;
        pendingEvent = null;
        iconMorphScale = 1;
        iconMorphOpacity = 1;
    }

    function transitionTo(nextEvent) {
        pendingEvent = nextEvent;
        if (Theme.reducedMotion) {
            morphSwap.stop();
            displayedEvent = nextEvent;
            iconMorphScale = 1;
            iconMorphOpacity = 1;
            return;
        }
        morphSwap.restart();
    }

    function enqueueEvent(category, tab, icon, badge, tone) {
        if (!eventsArmed || !visible)
            return;
        const item = { category: category, tab: tab, icon: icon, badge: badge, tone: tone };
        if (activeEvent === null) {
            activeEvent = item;
            transitionTo(item);
            eventHoldTimer.restart();
            return;
        }
        if (activeEvent.category === category && eventQueue.length === 0) {
            activeEvent = item;
            transitionTo(item);
            eventHoldTimer.restart();
            return;
        }
        const nextQueue = eventQueue.slice();
        const existingIndex = nextQueue.findIndex(entry => entry.category === category);
        if (existingIndex >= 0)
            nextQueue[existingIndex] = item;
        else if (nextQueue.length < 6)
            nextQueue.push(item);
        eventQueue = nextQueue;
    }

    Timer {
        id: eventHoldTimer
        interval: 1400
        onTriggered: {
            if (bar.eventQueue.length > 0) {
                const next = bar.eventQueue[0];
                bar.eventQueue = bar.eventQueue.slice(1);
                bar.activeEvent = next;
                bar.transitionTo(next);
                eventHoldTimer.restart();
            } else {
                bar.activeEvent = null;
                bar.transitionTo(null);
            }
        }
    }

    SequentialAnimation {
        id: morphSwap
        ParallelAnimation {
            NumberAnimation {
                target: bar
                property: "iconMorphScale"
                to: 0.55
                duration: 90
                easing.type: Easing.InCubic
            }
            NumberAnimation {
                target: bar
                property: "iconMorphOpacity"
                to: 0
                duration: 80
                easing.type: Easing.InCubic
            }
        }
        ScriptAction {
            script: bar.displayedEvent = bar.pendingEvent
        }
        ParallelAnimation {
            NumberAnimation {
                target: bar
                property: "iconMorphScale"
                from: 0.55
                to: 1
                duration: 240
                easing.type: Easing.OutBack
                easing.overshoot: 1.5
            }
            NumberAnimation {
                target: bar
                property: "iconMorphOpacity"
                from: 0
                to: 1
                duration: 140
                easing.type: Easing.OutCubic
            }
        }
    }

    function triggerForPanel(name) {
        return name === "calendar" ? clockButton
            : name === "notifications" ? notificationsButton
            : controlCenterButton;
    }

    function changeVolume(delta) {
        if (outputAudio)
            outputAudio.volume = Math.max(0, Math.min(1, outputAudio.volume + delta));
    }

    component CapsuleButton: ExpressiveButton {
        id: capsuleButton
        width: 48
        implicitWidth: 48
        implicitHeight: 48
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        background: Rectangle {
            radius: capsuleButton.down ? Theme.radiusSmall : capsuleButton.checked ? 16 : 24
            color: capsuleButton.prominent ? Theme.primary
                : capsuleButton.checked ? Theme.secondaryContainer
                : capsuleButton.hovered ? Theme.surfaceContainerHighest
                : "transparent"
            border.width: capsuleButton.visualFocus ? 2 : 0
            border.color: Theme.primary
            Behavior on radius {
                enabled: !Theme.reducedMotion
                SpringAnimation {
                    spring: 4
                    damping: 0.8
                    epsilon: 0.05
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

    Item {
        id: rail
        anchors {
            fill: parent
            topMargin: 12
            bottomMargin: 12
        }
        Keys.onEscapePressed: {
            bar.trayExpanded = false;
            trayToggle.forceActiveFocus();
        }

        Rectangle {
            id: workspaceCapsule
            visible: bar.occupiedWorkspaces.length > 0
            anchors {
                top: parent.top
                horizontalCenter: parent.horizontalCenter
            }
            width: 56
            height: Math.min(workspaceList.implicitHeight + 8, Math.max(56, clockButton.y - 12))
            radius: 28
            color: Theme.surfaceContainer
            clip: true

            Flickable {
                id: workspaceScroll
                anchors {
                    fill: parent
                    margins: 4
                }
                clip: true
                contentWidth: width
                contentHeight: workspaceList.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick
                ScrollBar.vertical: ScrollBar {
                    policy: workspaceScroll.contentHeight > workspaceScroll.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                }

                Column {
                    id: workspaceList
                    width: workspaceScroll.width
                    spacing: 4
                    Repeater {
                        model: ScriptModel {
                            comparisonMode: ObjectComparison.Identity
                            values: bar.occupiedWorkspaces
                        }
                        delegate: CapsuleButton {
                            id: workspaceButton
                            required property var modelData
                            readonly property bool selected: modelData === bar.activeWorkspace
                            readonly property string workspaceIcon: modelData.name === "special:communication" ? "boxicons-message-circle-dots-2-filled" : modelData.name === "special:music" ? "boxicons-music-library-filled" : modelData.id < 0 ? "boxicons-layers-filled" : ""
                            implicitHeight: selected ? 56 : 48
                            checked: selected
                            prominent: selected
                            text: workspaceIcon ? "" : String(modelData.id)
                            description: "Workspace " + modelData.name + "\n" + modelData.toplevels.values.map(window => window.title).join("\n")
                            onClicked: modelData.activate()
                            onActiveFocusChanged: {
                                if (!activeFocus)
                                    return;
                                const top = mapToItem(workspaceList, 0, 0).y;
                                if (top < workspaceScroll.contentY)
                                    workspaceScroll.contentY = top;
                                else if (top + height > workspaceScroll.contentY + workspaceScroll.height)
                                    workspaceScroll.contentY = top + height - workspaceScroll.height;
                            }
                            background: Rectangle {
                                radius: workspaceButton.down ? Theme.radiusSmall : 24
                                color: workspaceButton.selected ? Theme.primary : workspaceButton.modelData.urgent ? Theme.tertiaryContainer : workspaceButton.hovered ? Theme.surfaceContainerHighest : "transparent"
                                border.width: workspaceButton.visualFocus ? 2 : 0
                                border.color: Theme.outline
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
                            contentItem: Item {
                                Text {
                                    anchors.fill: parent
                                    visible: !workspaceButton.workspaceIcon
                                    text: workspaceButton.text
                                    color: workspaceButton.selected ? Theme.textOnPrimary : workspaceButton.modelData.urgent ? Theme.textOnTertiaryContainer : Theme.textOnSurfaceVariant
                                    font.family: Theme.fontFamily
                                    font.styleName: workspaceButton.selected ? "Bold Rounded" : "Rounded"
                                    font.pixelSize: 17
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                BoxIcon {
                                    anchors.centerIn: parent
                                    width: 22
                                    height: 22
                                    visible: workspaceButton.workspaceIcon !== ""
                                    name: workspaceButton.workspaceIcon
                                    tint: workspaceButton.selected ? Theme.textOnPrimary : workspaceButton.modelData.urgent ? Theme.textOnTertiaryContainer : Theme.textOnSurfaceVariant
                                }
                            }
                            Behavior on implicitHeight {
                                NumberAnimation {
                                    duration: Theme.motionDuration
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }
        }

        ExpressiveButton {
            id: clockButton
            anchors.centerIn: parent
            width: 56
            implicitWidth: 56
            implicitHeight: 92
            checked: shell.panel === "calendar" && shell.panelScreen === bar.screen
            description: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy, HH:mm") + ". Open calendar"
            onClicked: shell.togglePanel("calendar", bar.screen, clockButton)
            background: Rectangle {
                radius: clockButton.down ? Theme.radiusMedium : clockButton.checked ? Theme.radiusLarge : 28
                color: clockButton.checked ? Theme.secondaryContainer : clockButton.hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainer
                border.width: clockButton.visualFocus ? 2 : 0
                border.color: Theme.primary
                Behavior on radius {
                    enabled: !Theme.reducedMotion
                    SpringAnimation {
                        spring: 4
                        damping: 0.8
                        epsilon: 0.05
                    }
                }
                Behavior on color {
                    enabled: !Theme.morphing
                    ColorAnimation {
                        duration: Theme.motionDuration
                    }
                }
            }
            contentItem: Text {
                text: Qt.formatDateTime(clock.date, "HH\nmm")
                color: clockButton.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                font.family: Theme.fontFamily
                font.styleName: "Bold Rounded"
                font.pixelSize: 26
                font.weight: Font.DemiBold
                lineHeight: 0.94
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }

        Rectangle {
            id: bottomCapsule
            anchors {
                bottom: parent.bottom
                horizontalCenter: parent.horizontalCenter
            }
            width: 56
            height: bottomColumn.implicitHeight + 8
            radius: 28
            color: Theme.surfaceContainer

            Column {
                id: bottomColumn
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                    margins: 4
                }
                spacing: 4

                Rectangle {
                    id: trayCapsule
                    property real expansion: bar.trayExpanded ? 1 : 0
                    Behavior on expansion {
                        enabled: !Theme.reducedMotion
                        NumberAnimation {
                            duration: 170
                            easing.type: Easing.OutCubic
                        }
                    }
                    width: parent.width
                    height: trayToggle.height + trayViewport.height
                    radius: 24 - 6 * expansion
                    color: bar.trayExpanded ? Theme.surfaceContainerHigh : "transparent"
                    Behavior on color {
                        enabled: !Theme.morphing
                        ColorAnimation {
                            duration: Theme.motionDuration
                        }
                    }

                    ScrollView {
                        id: trayViewport
                        readonly property real fixedBottomHeight: trayToggle.height + notificationsButton.height + controlCenterButton.height + 16
                        readonly property real maximumHeight: Math.max(48, rail.height - (clockButton.y + clockButton.height) - fixedBottomHeight - 16)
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
                                delegate: CapsuleButton {
                                    id: trayButton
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

                    CapsuleButton {
                        id: trayToggle
                        anchors.bottom: parent.bottom
                        checked: bar.trayExpanded
                        enabled: SystemTray.items.values.length > 0
                        description: (bar.trayExpanded ? "Fold" : "Show") + " system tray · " + SystemTray.items.values.length + " items"
                        onClicked: bar.trayExpanded = !bar.trayExpanded
                        contentItem: Item {
                            BoxIcon {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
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

                CapsuleButton {
                    id: notificationsButton
                    iconName: shell.notifications.dnd ? "boxicons-bell-slash-filled" : shell.notifications.count > 0 ? "boxicons-bell-filled" : "boxicons-bell-check-filled"
                    checked: shell.panel === "notifications" && shell.panelScreen === bar.screen
                    description: (shell.notifications.dnd ? "Do not disturb. " : "") + shell.notifications.count + " notifications"
                    onClicked: shell.togglePanel("notifications", bar.screen, notificationsButton)
                    Rectangle {
                        visible: shell.notifications.count > 0
                        z: 1
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: 10
                        anchors.verticalCenterOffset: -10
                        width: Math.max(18, countLabel.implicitWidth + 8)
                        height: 18
                        radius: 9
                        color: Theme.primary
                        Text {
                            id: countLabel
                            anchors.centerIn: parent
                            text: shell.notifications.count > 9 ? "9+" : shell.notifications.count
                            color: Theme.textOnPrimary
                            font.family: Theme.fontFamily
                            font.styleName: "Rounded"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }

                CapsuleButton {
                    id: controlCenterButton
                    readonly property var shownEvent: bar.displayedEvent
                    readonly property string currentIcon: shownEvent ? shownEvent.icon : "boxicons-slider-filled"
                    readonly property string currentBadge: shownEvent ? shownEvent.badge : ((bar.outputAudio?.muted ?? false) ? "boxicons-x-filled" : "")
                    readonly property string currentTone: shownEvent ? shownEvent.tone : ""
                    checked: shell.panel === "control" && shell.panelScreen === bar.screen
                    description: "Control Center" + (bar.outputAudio ? ", volume " + Math.round(bar.outputAudio.volume * 100) + "%" + (bar.outputAudio.muted ? ", muted" : "") + ". Scroll to adjust volume; right click or M to mute" : "")
                    onClicked: shell.togglePanel(bar.activeEvent ? bar.activeEvent.tab : "control", bar.screen, controlCenterButton)
                    background: Rectangle {
                        radius: controlCenterButton.down ? Theme.radiusSmall : bar.activeEvent ? 14 : controlCenterButton.checked ? 16 : 24
                        color: {
                            if (controlCenterButton.currentTone === "primary")
                                return Theme.primary;
                            if (controlCenterButton.currentTone === "secondary")
                                return Theme.secondaryContainer;
                            if (controlCenterButton.currentTone === "tertiary")
                                return Theme.tertiaryContainer;
                            if (controlCenterButton.currentTone === "muted" || controlCenterButton.currentTone === "neutral")
                                return Theme.surfaceContainerHighest;
                            return controlCenterButton.checked ? Theme.secondaryContainer
                                : controlCenterButton.hovered ? Theme.surfaceContainerHighest
                                : "transparent";
                        }
                        border.width: controlCenterButton.visualFocus ? 2 : 0
                        border.color: Theme.primary
                        Behavior on radius {
                            enabled: !Theme.reducedMotion
                            SpringAnimation {
                                spring: 4
                                damping: 0.72
                                epsilon: 0.05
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
                        Item {
                            anchors.centerIn: parent
                            width: parent.width
                            height: parent.height
                            scale: bar.iconMorphScale
                            opacity: bar.iconMorphOpacity

                            BoxIcon {
                                anchors.centerIn: parent
                                width: 22
                                height: 22
                                name: controlCenterButton.currentIcon
                                tint: {
                                    if (controlCenterButton.currentTone === "primary")
                                        return Theme.textOnPrimary;
                                    if (controlCenterButton.currentTone === "secondary")
                                        return Theme.textOnSecondaryContainer;
                                    if (controlCenterButton.currentTone === "tertiary")
                                        return Theme.textOnTertiaryContainer;
                                    if (controlCenterButton.currentTone === "muted")
                                        return Theme.error;
                                    if (controlCenterButton.currentTone === "neutral")
                                        return Theme.textOnSurfaceVariant;
                                    return controlCenterButton.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface;
                                }
                            }
                            Rectangle {
                                visible: controlCenterButton.currentBadge !== ""
                                z: 1
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: 10
                                anchors.verticalCenterOffset: 10
                                width: 14
                                height: 14
                                radius: 7
                                color: controlCenterButton.currentTone === "primary" ? Theme.textOnPrimary
                                    : controlCenterButton.currentTone === "tertiary" ? Theme.textOnTertiaryContainer
                                    : controlCenterButton.currentTone === "muted" || (!controlCenterButton.shownEvent && (bar.outputAudio?.muted ?? false)) ? Theme.error
                                    : Theme.surfaceContainerHigh
                                BoxIcon {
                                    anchors.centerIn: parent
                                    width: 9
                                    height: 9
                                    name: controlCenterButton.currentBadge
                                    tint: controlCenterButton.currentTone === "primary" ? Theme.primary
                                        : controlCenterButton.currentTone === "tertiary" ? Theme.tertiaryContainer
                                        : controlCenterButton.currentTone === "muted" || (!controlCenterButton.shownEvent && (bar.outputAudio?.muted ?? false)) ? Theme.surface
                                        : Theme.textOnSurface
                                }
                            }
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
            }
        }
    }
}

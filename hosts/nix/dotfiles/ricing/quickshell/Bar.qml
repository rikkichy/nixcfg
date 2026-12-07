import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray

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
    implicitWidth: 72
    exclusiveZone: 72
    color: "transparent"
    WlrLayershell.namespace: "expressive-bar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    readonly property var monitor: Hyprland.monitors.values.find(candidate => candidate.name === screen.name) || null
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var outputAudio: sink && sink.ready ? sink.audio : null
    readonly property var activeWorkspace: {
        const specialName = monitor?.lastIpcObject.specialWorkspace?.name;
        return (specialName ? Hyprland.workspaces.values.find(workspace => workspace.name === specialName) : null) || monitor?.activeWorkspace || null;
    }
    readonly property var occupiedWorkspaces: Hyprland.workspaces.values.filter(workspace => workspace.monitor === monitor && workspace.toplevels.values.length > 0).sort((a, b) => a.id - b.id)

    PwObjectTracker {
        objects: bar.sink ? [bar.sink] : []
    }
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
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
            property real expansion: bar.trayExpanded ? 1 : 0
            Behavior on expansion {
                enabled: !Theme.reducedMotion
                SpringAnimation {
                    spring: 3.04
                    damping: 0.2495
                    mass: 0.5
                    epsilon: 0.001
                }
            }
            property real inkOpacity: bar.trayExpanded ? 1 : 0
            Behavior on inkOpacity {
                enabled: !Theme.reducedMotion
                SpringAnimation {
                    spring: 3.2
                    damping: 0.16
                    mass: 0.125
                    epsilon: 0.001
                }
            }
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

                ScrollView {
                    id: trayViewport
                    readonly property real fixedBottomHeight: trayToggle.height + notificationsButton.height + controlCenterButton.height + 16
                    readonly property real maximumHeight: Math.max(48, rail.height - (clockButton.y + clockButton.height) - fixedBottomHeight - 16)
                    width: parent.width
                    height: Math.min(maximumHeight, Math.min(trayIcons.implicitHeight + 4, maximumHeight) * Math.max(0, bottomCapsule.expansion))
                    topPadding: 2
                    bottomPadding: 2
                    clip: true
                    enabled: bar.trayExpanded
                    visible: height > 0
                    contentWidth: availableWidth
                    opacity: Math.max(0, Math.min(1, bottomCapsule.inkOpacity))
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    Column {
                        id: trayIcons
                        width: trayViewport.availableWidth
                        spacing: 4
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
                                SpringAnimation {
                                    spring: 3.2
                                    damping: 0.13576
                                    mass: 0.25
                                    epsilon: 0.05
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
                    iconName: "boxicons-slider-filled"
                    checked: shell.panel === "control" && shell.panelScreen === bar.screen
                    description: "Control Center" + (bar.outputAudio ? ", volume " + Math.round(bar.outputAudio.volume * 100) + "%" + (bar.outputAudio.muted ? ", muted" : "") + ". Scroll to adjust volume; right click or M to mute" : "")
                    onClicked: shell.togglePanel("control", bar.screen, controlCenterButton)
                    Rectangle {
                        visible: bar.outputAudio?.muted ?? false
                        z: 1
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: 10
                        anchors.verticalCenterOffset: 10
                        width: 14
                        height: 14
                        radius: 7
                        color: Theme.error
                        BoxIcon {
                            anchors.centerIn: parent
                            width: 9
                            height: 9
                            name: "boxicons-x-filled"
                            tint: Theme.surface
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

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

ShellRoot {
    id: desktop
    property string panel: ""
    property string presentedPanel: "calendar"
    property var panelScreen: null
    property PanelWindow panelWindow: null
    property Item panelTrigger: null
    property rect origin: Qt.rect(8, 10, 48, 48)
    property bool barsVisible: true
    property alias notifications: notificationCenter
    readonly property bool isControlPanel: ["microphone", "sound", "network", "bluetooth"].includes(presentedPanel)
    readonly property var focusedScreen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) || Quickshell.screens[0] || null

    onPanelWindowChanged: if (!panelWindow && popover)
        closePanel()
    onPanelTriggerChanged: if (!panelTrigger && popover)
        closePanel()

    function switchControlSection(name) {
        if (!["microphone", "sound", "network", "bluetooth"].includes(name))
            return;
        if (panelWindow) {
            const button = panelWindow.triggerForPanel(name);
            if (button)
                panelTrigger = button;
        }
        presentedPanel = name;
        panel = name;
    }

    function togglePanel(name, targetScreen, trigger) {
        if (["launcher", "tools", "night-light", "vpn", "emoji"].includes(name)) {
            const mode = name === "launcher" ? "apps" : name;
            const screen = targetScreen || focusedScreen;
            if (!screen)
                return;
            if (appLauncher.opened && appLauncher.mode === mode && appLauncher.screen === screen) {
                closePanel();
            } else {
                closePanel();
                appLauncher.open(screen, mode);
            }
            return;
        }
        if (!["microphone", "sound", "network", "bluetooth", "notifications", "calendar"].includes(name))
            return;
        appLauncher.close();
        const screen = targetScreen || focusedScreen;
        const rail = bars.instances.find(instance => instance.screen === screen);
        if (!rail)
            return;
        const button = trigger || rail.triggerForPanel(name);
        if (panel === name && panelTrigger === button) {
            closePanel();
            return;
        }

        if (name === "calendar")
            calendar.resetToToday();

        origin = button.mapToItem(rail.contentItem, 0, 0, button.width, button.height);
        panelScreen = screen;
        panelWindow = rail;
        panelTrigger = button;
        presentedPanel = name;
        panel = name;
        Qt.callLater(() => {
            if (panel !== "")
                sheet.forceActiveFocus();
        });
    }

    function closePanel() {
        panel = "";
        appLauncher.close();
    }

    component PanelShortcut: GlobalShortcut {
        appid: "nixcfg-expressive"
        property bool triggerOnRelease: false
        onPressed: if (!triggerOnRelease)
            desktop.togglePanel(name, null, null)
        onReleased: if (triggerOnRelease)
            desktop.togglePanel(name, null, null)
    }

    PanelShortcut {
        name: "launcher"
        triggerOnRelease: true
    }
    PanelShortcut {
        name: "tools"
        triggerOnRelease: true
    }
    PanelShortcut { name: "sound" }
    PanelShortcut { name: "vpn" }
    PanelShortcut { name: "emoji" }

    Launcher {
        id: appLauncher
    }

    NotificationCenter {
        id: notificationCenter
        shell: desktop
        osdRail: {
            if (!notificationCenter.osdScreen)
                return null;
            return bars.instances.find(rail => rail.screen === notificationCenter.osdScreen) || null;
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activespecial" || event.name === "activespecialv2")
                Hyprland.refreshMonitors();
        }
    }
    Variants {
        id: bars
        model: Quickshell.screens
        Bar {
            shell: desktop
        }
    }
    IpcHandler {
        target: "desktop"
        function toggle(name: string): void {
            desktop.togglePanel(name, null, null);
        }
        function wallpaper(mode: string, directory: string): void {
            if (!["wallpapers", "animated-wallpapers"].includes(mode))
                return;
            const screen = desktop.focusedScreen;
            if (!screen)
                return;
            desktop.panel = "";
            appLauncher.open(screen, mode, directory);
        }
        function close(): void {
            desktop.closePanel();
        }
        function hide(): void {
            desktop.closePanel();
            desktop.barsVisible = false;
        }
        function reveal(): void {
            desktop.barsVisible = true;
        }
        function dismissAll(): void {
            notificationCenter.dismissAll();
        }
        function dnd(): bool {
            notificationCenter.dnd = !notificationCenter.dnd;
            return notificationCenter.dnd;
        }
        function status(): string {
            return JSON.stringify({
                panel: appLauncher.opened ? (appLauncher.mode === "apps" ? "launcher" : appLauncher.mode) : desktop.panel,
                barsVisible: desktop.barsVisible,
                notifications: notificationCenter.count,
                dnd: notificationCenter.dnd
            });
        }
    }

    HyprlandFocusGrab {
        active: desktop.panel !== "" && popover.backingWindowVisible
        windows: [popover]
        onCleared: desktop.panel = ""
    }
    PanelWindow {
        id: popover
        readonly property real screenWidth: desktop.panelScreen ? desktop.panelScreen.width : 1920
        readonly property real screenHeight: desktop.panelScreen ? desktop.panelScreen.height : 1080
        readonly property real targetWidth: Math.max(1, Math.min(desktop.presentedPanel === "calendar" ? 360 : desktop.presentedPanel === "notifications" ? 400 : 420, screenWidth - 88))
        readonly property real contentHeight: desktop.presentedPanel === "calendar" ? calendar.implicitHeight : desktop.presentedPanel === "notifications" ? inbox.implicitHeight : controls.implicitHeight
        readonly property real targetHeight: Math.max(1, Math.min(contentHeight + header.implicitHeight + 44, screenHeight - 20))
        readonly property real targetX: Math.max(10, Math.min((desktop.panelWindow ? desktop.panelWindow.width : 64) + 10, screenWidth - targetWidth - 10))
        readonly property real targetY: Math.max(10, Math.min(desktop.origin.y + desktop.origin.height / 2 - targetHeight / 2, screenHeight - targetHeight - 10))
        visible: desktop.panelWindow !== null && desktop.panel !== ""
        screen: desktop.panelScreen
        anchors {
            top: true
            left: true
        }
        implicitWidth: targetWidth
        implicitHeight: targetHeight
        margins.left: targetX
        margins.top: targetY
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Theme.reducedMotion ? "expressive-panel-static" : "expressive-panel"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: desktop.panel !== "" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        Rectangle {
            id: sheet
            anchors.fill: parent
            clip: true
            radius: Theme.radiusLarge
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.borderSubtle
            focus: true
            Keys.onEscapePressed: desktop.closePanel()
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12
                RowLayout {
                    id: header
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        text: desktop.isControlPanel ? "Control Center"
                            : desktop.presentedPanel === "notifications" ? "Notifications"
                            : Qt.formatDate(calendar.today, "ddd, d MMM yyyy")
                        color: Theme.textOnSurface
                        font.family: desktop.presentedPanel === "calendar" ? Theme.monoFamily : Theme.fontFamily
                        font.styleName: desktop.presentedPanel === "calendar" ? "" : "Bold Rounded"
                        font.pixelSize: desktop.presentedPanel === "calendar" ? 15 : 19
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }
                    ExpressiveButton {
                        id: dndButton
                        visible: desktop.presentedPanel === "notifications"
                        implicitWidth: 48
                        flat: true
                        description: notificationCenter.dnd ? "Turn off Do not disturb" : "Turn on Do not disturb"
                        checkable: true
                        checked: notificationCenter.dnd
                        onClicked: notificationCenter.dnd = !notificationCenter.dnd
                        contentItem: Item {
                            BoxIcon {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                name: notificationCenter.dnd ? "boxicons-bell-slash-filled" : "boxicons-bell-filled"
                                tint: dndButton.checked ? Theme.tertiary : Theme.textOnSurfaceVariant
                            }
                        }
                    }
                    ExpressiveButton {
                        implicitWidth: 48
                        flat: true
                        iconName: "boxicons-x-filled"
                        description: "Close panel"
                        onClicked: desktop.closePanel()
                    }
                }
                StackLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    currentIndex: desktop.presentedPanel === "notifications" ? 1 : desktop.presentedPanel === "calendar" ? 2 : 0
                    ControlCenter {
                        id: controls
                        shell: desktop
                        section: desktop.presentedPanel
                        panelVisible: popover.visible && desktop.isControlPanel
                    }
                    NotificationPanel {
                        id: inbox
                        center: notificationCenter
                    }
                    ScrollView {
                        id: calendarScroll
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                        CalendarPanel {
                            id: calendar
                            width: calendarScroll.availableWidth
                        }
                    }
                }
            }
        }
    }
}

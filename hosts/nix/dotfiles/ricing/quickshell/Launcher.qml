pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
    id: launcher

    property bool opened: false
    property string mode: "apps"
    property string directory: ""
    property int generation: 0
    readonly property bool wallpaperMode: mode === "wallpapers" || mode === "animated-wallpapers"
    readonly property bool utilityMode: ["night-light", "vpn", "emoji"].includes(mode)
    readonly property bool listMode: mode === "vpn" || mode === "night-light"
    readonly property bool emojiMode: mode === "emoji"
    readonly property string wallpaperHelper: mode === "animated-wallpapers" ? "awpp" : "wpp"
    property var wallpapers: []
    property bool wallpaperLoading: false
    property var visibleIds: ({ apps: new Set(), tools: new Set() })
    property bool visibilityDirty: true
    property var previewStates: new Map()
    property var previewCache: new Map()
    property var launchCounts: ({})
    property var pendingPower: null
    property var hoveredItem: null
    property string errorMessage: ""
    readonly property var modeTabs: [
        { id: "apps", label: "Apps", icon: "boxicons-layers-filled" },
        { id: "tools", label: "Tools", icon: "boxicons-slider-filled" },
        { id: "vpn", label: "VPN", icon: "boxicons-shield-filled" },
        { id: "night-light", label: "Night light", icon: "boxicons-night-light-filled" },
        { id: "emoji", label: "Emoji", icon: "boxicons-smile-filled" }
    ]
    readonly property var toolIcons: new Map([
        ["awpp", "boxicons-movie-play-filled"],
        ["sunp", "boxicons-night-light-filled"],
        ["nix-clean", "boxicons-trash-filled"],
        ["hyprpicker", "boxicons-eyedropper-filled"],
        ["bemoji", "boxicons-smile-filled"],
        ["reboot", "boxicons-rotate-cw-filled"],
        ["shutdown", "boxicons-power-filled"],
        ["nix-switch", "boxicons-swap-horizontal-filled"],
        ["nix-update", "boxicons-arrow-big-down-line-filled"],
        ["vpnp", "boxicons-shield-filled"],
        ["wpp", "boxicons-image-landscape-filled"]
    ])
    readonly property var applications: DesktopEntries.applications.values
        .filter(entry => entry && !entry.noDisplay && visibleIds[mode]?.has(entry.id + ".desktop"))
        .reduce((apps, entry) => {
            const app = {
                id: entry.id,
                action: "",
                name: entry.name,
                icon: entry.icon,
                nameKey: entry.name.toLocaleLowerCase(),
                keywords: [entry.id, entry.genericName, entry.execString, ...entry.keywords].join(" ").toLocaleLowerCase()
            };
            apps.push(app, ...(mode === "tools" ? [...entry.actions].filter(action => action).map(action => ({
                id: app.id,
                keywords: app.keywords,
                action: action.id,
                name: entry.name + " · " + action.name,
                nameKey: (entry.name + " " + action.name).toLocaleLowerCase(),
                icon: action.icon || entry.icon
            })) : []));
            return apps;
        }, [])
        .sort((a, b) => a.name.localeCompare(b.name))
    readonly property string query: search.text.trim().toLocaleLowerCase()
    readonly property var entries: wallpaperMode ? wallpapers : utilityMode ? utilities.entries : applications
    readonly property var results: {
        const counts = launchCounts;
        if (!query) {
            if (mode !== "apps")
                return entries;
            return entries.slice().sort((a, b) => {
                const diff = (counts["apps:" + b.id] || 0) - (counts["apps:" + a.id] || 0);
                return diff !== 0 ? diff : a.name.localeCompare(b.name);
            });
        }
        const matches = [];
        for (const app of entries) {
            let rank = score(app.nameKey, query) || (app.keywords.includes(query) ? 1 : 0);
            if (rank > 0) {
                if (mode === "apps")
                    rank += Math.min(80, (counts["apps:" + app.id] || 0) * 10);
                matches.push({ app, score: rank });
            }
        }
        matches.sort((a, b) => b.score - a.score || a.app.name.localeCompare(b.app.name));
        return matches.map(result => result.app);
    }
    readonly property int activeIndex: listMode ? listView.currentIndex : grid.currentIndex
    readonly property var activeItem: activeIndex >= 0 && activeIndex < results.length ? results[activeIndex] : null

    function recordLaunch(key) {
        const next = {};
        for (const existing in launchCounts)
            next[existing] = launchCounts[existing];
        next[key] = (next[key] || 0) + 1;
        launchCounts = next;
    }

    function isPowerAction(item) {
        return mode === "tools" && item && !item.action && (item.id === "reboot" || item.id === "shutdown");
    }

    function score(name, query) {
        const start = name.indexOf(query);
        if (start >= 0)
            return start === 0 ? 1000 : 500 / (start + 1);
        let at = 0;
        for (const character of query) {
            at = name.indexOf(character, at);
            if (at < 0)
                return 0;
            at++;
        }
        return 2;
    }

    function resetSelection() {
        const idx = results.length ? 0 : -1;
        grid.currentIndex = idx;
        grid.positionViewAtBeginning();
        listView.currentIndex = idx;
        listView.positionViewAtBeginning();
    }

    function open(targetScreen, targetMode, targetDirectory) {
        generation++;
        previewStates = new Map();
        pendingPower = null;
        hoveredItem = null;
        screen = targetScreen;
        mode = targetMode;
        directory = targetDirectory || "";
        wallpapers = [];
        wallpaperLoading = wallpaperMode;
        search.text = "";
        errorMessage = "";
        resetSelection();
        opened = true;
        if (wallpaperMode) {
            refresh.stop();
            loadWallpapers();
        } else if (utilityMode) {
            refresh.stop();
            utilities.open("");
        } else {
            loadApplications();
        }
        search.forceActiveFocus(Qt.ShortcutFocusReason);
    }

    function loadWallpapers() {
        if (!opened || !wallpaperMode || wallpaperListProcess.running)
            return;
        wallpaperListProcess.generation = generation;
        wallpaperListProcess.run([wallpaperHelper, "--list", directory]);
    }

    function fileUrl(path, revision) {
        return "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/")
            + "?revision=" + encodeURIComponent(revision);
    }

    function loadApplications() {
        if (!visibilityDirty || visibilityProcess.running)
            return;
        visibilityDirty = false;
        visibilityProcess.running = true;
    }

    function previewKey(path, revision) {
        return JSON.stringify([mode, path, revision]);
    }

    function loadPreviews() {
        if (!opened || !wallpaperMode || grid.height <= 0)
            return;
        let end = grid.visibleEnd;
        let visiblePending = false;
        for (let index = grid.previewStart; index < grid.visibleEnd; index++) {
            const entry = results[index];
            const state = previewStates.get(entry.previewKey);
            if (!entry.preview && state !== null && !state) {
                visiblePending = true;
                break;
            }
        }
        if (!visiblePending)
            end = grid.previewEnd;
        for (let index = grid.previewStart; index < end; index++) {
            const entry = results[index];
            if (entry.preview || previewStates.has(entry.previewKey))
                continue;
            let worker = null;
            for (let slot = 0; slot < previewWorkers.count; slot++) {
                const candidate = previewWorkers.objectAt(slot);
                if (candidate && !candidate.key && !candidate.running) {
                    worker = candidate;
                    break;
                }
            }
            if (!worker)
                break;
            previewStates.set(entry.previewKey, "");
            worker.key = entry.previewKey;
            worker.revision = entry.revision;
            worker.generation = generation;
            worker.run([wallpaperHelper, "--preview", entry.path, directory]);
        }
    }

    function close() {
        if (opened)
            generation++;
        pendingPower = null;
        hoveredItem = null;
        opened = false;
    }

    function handleEscape() {
        if (pendingPower) {
            pendingPower = null;
            search.forceActiveFocus(Qt.ShortcutFocusReason);
            return;
        }
        if (mode === "vpn" && utilities.page !== "") {
            utilities.open("");
            return;
        }
        close();
    }

    function confirmPower() {
        if (!pendingPower || launchProcess.running)
            return;
        const target = pendingPower;
        pendingPower = null;
        errorMessage = "";
        launchProcess.generation = generation;
        launchProcess.closeOnSuccess = true;
        launchProcess.exec(["systemctl", target.id === "shutdown" ? "poweroff" : "reboot"]);
    }

    function launch(index) {
        if (pendingPower) {
            confirmPower();
            return;
        }
        const app = results[index];
        if (!opened || !app || (wallpaperMode && wallpaperLoading))
            return;
        if (utilityMode) {
            utilities.activate(app);
            return;
        }
        const utilityTool = !app.action && ({ sunp: "night-light", vpnp: "vpn", bemoji: "emoji" })[app.id];
        if (mode === "tools" && utilityTool) {
            open(screen, utilityTool);
            return;
        }
        if (wallpaperMode) {
            if (wallpaperApply.running)
                return;
            wallpaperApply.run([wallpaperHelper, "--apply", app.path, directory]);
            close();
            return;
        }
        if (isPowerAction(app)) {
            pendingPower = { id: app.id, name: app.name };
            return;
        }
        if (launchProcess.running)
            return;
        errorMessage = "";
        launchProcess.generation = generation;
        const wallpaperTool = !app.action && (app.id === "wpp" || app.id === "awpp");
        launchProcess.closeOnSuccess = !wallpaperTool;
        if (mode === "apps")
            recordLaunch("apps:" + app.id);
        if (wallpaperTool)
            launchProcess.exec([app.id]);
        else
            launchProcess.exec(["expressive-apps", mode, app.id + ".desktop", ...(app.action ? [app.action] : [])]);
    }

    onQueryChanged: {
        pendingPower = null;
        hoveredItem = null;
        resetSelection();
    }
    onResultsChanged: {
        const clamped = results.length ? Math.max(0, Math.min(activeIndex, results.length - 1)) : -1;
        grid.currentIndex = clamped;
        listView.currentIndex = clamped;
        Qt.callLater(loadPreviews);
    }
    onOpenedChanged: Qt.callLater(loadPreviews)
    Component.onCompleted: loadApplications()
    onBackingWindowVisibleChanged: if (backingWindowVisible)
        search.forceActiveFocus(Qt.ShortcutFocusReason)
    onScreenChanged: if (!screen)
        close()

    UtilityPicker {
        id: utilities
        host: launcher
        onResetSearch: {
            search.text = "";
            launcher.resetSelection();
            search.forceActiveFocus(Qt.ShortcutFocusReason);
        }
    }

    Timer {
        id: refresh
        interval: 100
        onTriggered: launcher.loadApplications()
    }
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            launcher.visibilityDirty = true;
            refresh.restart();
        }
    }
    Process {
        id: visibilityProcess
        environment: Theme.externalProcessEnvironment
        command: ["expressive-apps"]
        stdout: StdioCollector { id: visibilityOutput }
        onExited: (exitCode, exitStatus) => {
            if (launcher.visibilityDirty)
                refresh.restart();
            try {
                if (exitCode !== 0 || exitStatus !== 0)
                    throw new Error("expressive-apps failed (exit code " + exitCode + ", status " + exitStatus + ")");
                const ids = JSON.parse(visibilityOutput.text);
                if (!ids || !["apps", "tools"].every(mode => Array.isArray(ids[mode]) && ids[mode].every(id => typeof id === "string")))
                    throw new Error("Invalid desktop-entry lists");
                launcher.visibleIds = { apps: new Set(ids.apps), tools: new Set(ids.tools) };
            } catch (error) {
                launcher.visibilityDirty = true;
                if (launcher.opened && !launcher.wallpaperMode && !launcher.utilityMode)
                    launcher.errorMessage = "Could not read installed applications.";
                console.warn(error);
            }
        }
    }
    component WallpaperProcess: Process {
        environment: Theme.externalProcessEnvironment
        property bool pending: false
        signal completed(int code, int status)

        function run(args) {
            pending = true;
            exec(args);
        }

        function finish(code, status) {
            if (!pending)
                return;
            pending = false;
            completed(code, status);
        }

        onExited: (code, status) => finish(code, status)
        onRunningChanged: if (!running)
            finish(-1, -1)
    }

    WallpaperProcess {
        id: wallpaperListProcess
        property int generation: -1
        stdout: StdioCollector { id: wallpaperListOutput }
        stderr: StdioCollector { id: wallpaperListErrors }
        onCompleted: (exitCode, exitStatus) => {
            if (!launcher.opened || generation !== launcher.generation) {
                Qt.callLater(launcher.loadWallpapers);
                return;
            }
            launcher.wallpaperLoading = false;
            if (exitCode !== 0 || exitStatus !== 0) {
                launcher.errorMessage = (exitCode < 0 ? "" : wallpaperListErrors.text.trim()) || "Could not read wallpapers.";
                return;
            }
            try {
                const entries = JSON.parse(wallpaperListOutput.text);
                if (!Array.isArray(entries) || !entries.every(entry => entry
                        && typeof entry.name === "string"
                        && typeof entry.path === "string" && entry.path.startsWith("/")
                        && typeof entry.preview === "string"
                        && (entry.preview.startsWith("/") || entry.preview === "")
                        && typeof entry.revision === "string"))
                    throw new Error("Invalid wallpaper list");
                launcher.wallpapers = entries.map(entry => ({
                    name: entry.name,
                    nameKey: entry.name.toLocaleLowerCase(),
                    keywords: "",
                    path: entry.path,
                    revision: entry.revision,
                    previewKey: launcher.previewKey(entry.path, entry.revision),
                    preview: entry.preview ? launcher.fileUrl(entry.preview, entry.revision)
                        : launcher.previewCache.get(launcher.previewKey(entry.path, entry.revision)) || ""
                }));
            } catch (error) {
                launcher.errorMessage = "Could not read wallpapers.";
                console.warn(error);
            }
        }
    }
    Instantiator {
        id: previewWorkers
        model: 4
        delegate: WallpaperProcess {
            property string key: ""
            property string revision: ""
            property int generation: -1
            stdout: StdioCollector { id: previewOutput }
            stderr: StdioCollector { id: previewErrors }
            onCompleted: (exitCode, exitStatus) => {
                if (launcher.opened && generation === launcher.generation) {
                    let preview = null;
                    if (exitCode === 0 && exitStatus === 0) {
                        try {
                            const result = JSON.parse(previewOutput.text);
                            if (!result || typeof result.preview !== "string" || !result.preview.startsWith("/") || result.revision !== revision)
                                throw new Error("Wallpaper preview does not match the listed revision");
                            preview = launcher.fileUrl(result.preview, revision);
                        } catch (error) {
                            console.warn(error);
                        }
                    } else {
                        console.warn((exitCode < 0 ? "" : previewErrors.text.trim()) || "Wallpaper preview unavailable: " + command[2]);
                    }
                    launcher.previewStates.set(key, preview);
                    launcher.previewCache.delete(key);
                    if (preview) {
                        launcher.previewCache.set(key, preview);
                        if (launcher.previewCache.size > 128)
                            launcher.previewCache.delete(launcher.previewCache.keys().next().value);
                    }
                    launcher.previewStatesChanged();
                }
                key = "";
                Qt.callLater(launcher.loadPreviews);
            }
        }
    }
    WallpaperProcess {
        id: wallpaperApply
        stderr: StdioCollector { id: applyErrors }
        onCompleted: (exitCode, exitStatus) => {
            if (exitCode === 0 && exitStatus === 0)
                return;
            const reason = (exitCode < 0 ? "" : applyErrors.text.trim()) || "The wallpaper could not be applied.";
            console.warn(reason);
            Quickshell.execDetached({
                command: ["notify-send", "--app-name=Wallpaper", "--urgency=critical", "--", "Wallpaper could not be applied", reason],
                environment: Theme.externalProcessEnvironment
            });
        }
    }
    Process {
        id: launchProcess
        environment: Theme.externalProcessEnvironment
        property int generation: -1
        property bool closeOnSuccess: true
        stderr: StdioCollector { id: launchErrors }
        onExited: (exitCode, exitStatus) => {
            if (!launcher.opened || generation !== launcher.generation)
                return;
            if (exitCode === 0 && exitStatus === 0) {
                if (closeOnSuccess)
                    launcher.close();
            } else {
                launcher.errorMessage = launchErrors.text.trim() || "The application could not be started.";
                console.warn(launcher.errorMessage);
            }
        }
    }

    visible: opened
    implicitWidth: Math.max(1, Math.min(wallpaperMode ? 1120 : listMode || emojiMode ? 720 : 780, (screen ? screen.width : 1920) - 96))
    implicitHeight: Math.max(1, Math.min(wallpaperMode ? 780 : listMode || emojiMode ? 560 : 500, (screen ? screen.height : 1080) - 48))
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Theme.reducedMotion ? "expressive-panel-static" : "expressive-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    HyprlandFocusGrab {
        active: launcher.opened && launcher.backingWindowVisible
        windows: [launcher]
        onCleared: launcher.close()
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusLarge
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.borderSubtle
        clip: true
        Keys.onEscapePressed: launcher.handleEscape()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            RowLayout {
                visible: !launcher.wallpaperMode
                Layout.fillWidth: true
                spacing: 6

                ExpressiveButton {
                    visible: launcher.mode === "vpn" && utilities.page !== ""
                    flat: true
                    leftPadding: 10
                    rightPadding: 12
                    description: "Back to VPN"
                    onClicked: utilities.open("")
                    contentItem: RowLayout {
                        spacing: 4
                        BoxIcon {
                            width: 18
                            height: 18
                            name: "boxicons-chevron-left-filled"
                            tint: Theme.textOnSurface
                        }
                        Text {
                            text: "VPN"
                            color: Theme.textOnSurface
                            font.family: Theme.fontFamily
                            font.styleName: "Bold Rounded"
                            font.pixelSize: 13
                        }
                    }
                }

                Repeater {
                    model: launcher.modeTabs
                    delegate: ExpressiveButton {
                        id: modeTab
                        required property var modelData
                        readonly property bool selected: launcher.mode === modelData.id
                        Layout.fillWidth: true
                        implicitHeight: 48
                        flat: !selected
                        checked: selected
                        description: "Switch to " + modelData.label
                        onClicked: {
                            if (launcher.mode !== modelData.id || (modelData.id === "vpn" && utilities.page !== ""))
                                launcher.open(launcher.screen, modelData.id);
                        }
                        contentItem: RowLayout {
                            spacing: 6
                            Item { Layout.fillWidth: true }
                            BoxIcon {
                                width: 16
                                height: 16
                                name: modeTab.modelData.icon
                                tint: modeTab.selected ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
                            }
                            Text {
                                text: modeTab.modelData.label
                                color: modeTab.selected ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
                                font.family: Theme.fontFamily
                                font.styleName: modeTab.selected ? "Bold Rounded" : "Rounded"
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                TextField {
                    id: search
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    leftPadding: 16
                    rightPadding: clearSearch.visible ? 52 : 16
                    placeholderText: launcher.utilityMode
                        ? (launcher.mode === "emoji" ? "Search emoji to copy…" : "Search " + utilities.title.toLocaleLowerCase() + "…")
                        : launcher.wallpaperMode ? "Search wallpapers…"
                        : launcher.mode === "tools" ? "Search system tools…" : "Search applications…"
                    placeholderTextColor: Theme.textOnSurfaceVariant
                    color: Theme.textOnSurface
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.textOnPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    selectByMouse: true
                    Accessible.name: placeholderText
                    background: Rectangle {
                        radius: Theme.radiusMedium
                        color: Theme.surfaceContainerHigh
                        border.width: search.activeFocus && [Qt.TabFocusReason, Qt.BacktabFocusReason, Qt.ShortcutFocusReason].includes(search.focusReason) ? 2 : 1
                        border.color: search.activeFocus && [Qt.TabFocusReason, Qt.BacktabFocusReason, Qt.ShortcutFocusReason].includes(search.focusReason) ? Theme.primary : Theme.borderSubtle
                    }
                    onTextEdited: forceActiveFocus(Qt.OtherFocusReason)
                    onAccepted: launcher.launch(launcher.activeIndex)
                    Keys.onEscapePressed: launcher.handleEscape()
                    Keys.onDownPressed: {
                        if (launcher.listMode && listView.count)
                            listView.forceActiveFocus(Qt.TabFocusReason);
                        else if (!launcher.listMode && grid.count)
                            grid.forceActiveFocus(Qt.TabFocusReason);
                    }
                    ExpressiveButton {
                        id: clearSearch
                        visible: search.text.length > 0
                        flat: true
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 48
                        height: 48
                        description: "Clear search"
                        onClicked: {
                            search.clear();
                            search.forceActiveFocus(Qt.TabFocusReason);
                        }
                        contentItem: Item {
                            BoxIcon {
                                anchors.centerIn: parent
                                width: 18
                                height: 18
                                name: "boxicons-x-filled"
                                tint: Theme.textOnSurfaceVariant
                            }
                        }
                    }
                }

                Text {
                    visible: launcher.wallpaperMode && !launcher.wallpaperLoading && !launcher.errorMessage
                    text: grid.count + ""
                    color: Theme.textOnSurfaceVariant
                    font.family: Theme.monoFamily
                    font.pixelSize: 13
                    Accessible.role: Accessible.StaticText
                    Accessible.name: "Wallpaper results: " + text
                }
            }

            Rectangle {
                id: powerConfirm
                visible: launcher.pendingPower !== null
                Layout.fillWidth: true
                implicitHeight: powerConfirmRow.implicitHeight + 16
                radius: Theme.radiusMedium
                color: Theme.errorContainer
                border.width: 1
                border.color: Theme.error
                RowLayout {
                    id: powerConfirmRow
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 10
                    BoxIcon {
                        width: 20
                        height: 20
                        name: "boxicons-alert-triangle-filled"
                        tint: Theme.error
                    }
                    Text {
                        Layout.fillWidth: true
                        text: launcher.pendingPower ? "Confirm " + launcher.pendingPower.name + "?" : ""
                        color: Theme.error
                        font.family: Theme.fontFamily
                        font.styleName: "Bold Rounded"
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }
                    ExpressiveButton {
                        text: "Cancel"
                        description: "Cancel power action"
                        onClicked: {
                            launcher.pendingPower = null;
                            search.forceActiveFocus(Qt.ShortcutFocusReason);
                        }
                    }
                    ExpressiveButton {
                        text: launcher.pendingPower ? launcher.pendingPower.name : "Confirm"
                        danger: true
                        prominent: true
                        description: launcher.pendingPower ? "Confirm " + launcher.pendingPower.name : "Confirm"
                        onClicked: launcher.confirmPower()
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: {
                    if (launcher.errorMessage)
                        return launcher.errorMessage;
                    if (launcher.utilityMode && utilities.busy)
                        return "Working…";
                    return launcher.wallpaperMode && wallpaperApply.running ? "Applying wallpaper…" : "";
                }
                color: launcher.errorMessage ? Theme.error : Theme.textOnSurfaceVariant
                font.family: Theme.fontFamily
                font.pixelSize: 13
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                Accessible.role: Accessible.StaticText
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: listView
                    anchors.fill: parent
                    visible: launcher.listMode
                    model: launcher.listMode ? launcher.results : []
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    keyNavigationEnabled: true
                    activeFocusOnTab: visible
                    highlightMoveDuration: 0
                    ScrollBar.vertical: ScrollBar { }
                    Keys.priority: Keys.AfterItem
                    Keys.forwardTo: [search]
                    Keys.onReturnPressed: launcher.launch(currentIndex)
                    Keys.onEnterPressed: launcher.launch(currentIndex)
                    Keys.onEscapePressed: launcher.handleEscape()

                    delegate: ExpressiveButton {
                        id: rowItem
                        required property var modelData
                        required property int index
                        width: listView.width
                        implicitHeight: 48
                        leftPadding: 12
                        rightPadding: 12
                        checked: ListView.isCurrentItem
                        activeFocusOnTab: false
                        enabled: !utilities.busy
                        description: modelData.name + (modelData.meta ? ", " + modelData.meta : "")
                        onClicked: {
                            listView.currentIndex = index;
                            launcher.launch(index);
                        }
                        background: Rectangle {
                            radius: Theme.radiusMedium
                            color: rowItem.checked ? Theme.secondaryContainer
                                : rowItem.modelData.active ? Theme.surfaceContainerHighest
                                : rowItem.hovered ? Theme.surfaceContainerHighest
                                : Theme.surfaceContainerHigh
                            border.width: rowItem.visualFocus || (listView.activeFocus && rowItem.checked) ? 2 : 1
                            border.color: rowItem.visualFocus || rowItem.checked || rowItem.modelData.active ? Theme.primary : Theme.borderSubtle
                            Behavior on color { enabled: !Theme.morphing; ColorAnimation { duration: Theme.motionDuration } }
                        }
                        contentItem: RowLayout {
                            spacing: 10
                            BoxIcon {
                                width: 18
                                height: 18
                                name: rowItem.modelData.icon || "boxicons-layers-filled"
                                tint: rowItem.checked ? Theme.textOnSecondaryContainer
                                    : rowItem.modelData.active ? Theme.primary : Theme.textOnSurfaceVariant
                            }
                            Text {
                                Layout.fillWidth: true
                                text: rowItem.modelData.name
                                color: rowItem.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                                font.family: Theme.fontFamily
                                font.styleName: rowItem.checked || rowItem.modelData.active ? "Bold Rounded" : "Rounded"
                                font.pixelSize: 14
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                            Rectangle {
                                visible: !!rowItem.modelData.active
                                implicitWidth: activeTag.implicitWidth + 12
                                implicitHeight: 22
                                radius: 6
                                color: Theme.primary
                                Text {
                                    id: activeTag
                                    anchors.centerIn: parent
                                    text: "ACTIVE"
                                    color: Theme.textOnPrimary
                                    font.family: Theme.monoFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                            Text {
                                visible: !!rowItem.modelData.meta && !(rowItem.modelData.active && rowItem.modelData.meta === "Active")
                                text: rowItem.modelData.meta || ""
                                color: rowItem.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurfaceVariant
                                font.family: Theme.monoFamily
                                font.pixelSize: 13
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }

                GridView {
                    id: grid
                    anchors.fill: parent
                    visible: !launcher.listMode
                    readonly property int columns: Math.max(1, Math.floor(width / (launcher.wallpaperMode ? 300 : launcher.emojiMode ? 68 : 122)))
                    cellWidth: width / columns
                    cellHeight: launcher.wallpaperMode ? (cellWidth - 8) * 9 / 16 + 8 : launcher.emojiMode ? 60 : 104
                    readonly property int previewStart: Math.max(0, Math.floor((contentY - originY) / cellHeight)) * columns
                    readonly property int visibleEnd: Math.min(count, Math.max(0, Math.ceil((contentY - originY + height) / cellHeight)) * columns)
                    readonly property int previewEnd: Math.min(count, visibleEnd + columns)
                    onVisibleEndChanged: Qt.callLater(launcher.loadPreviews)
                    onPreviewStartChanged: Qt.callLater(launcher.loadPreviews)
                    onPreviewEndChanged: Qt.callLater(launcher.loadPreviews)
                    model: launcher.listMode ? [] : launcher.results
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    keyNavigationEnabled: true
                    activeFocusOnTab: visible
                    highlightMoveDuration: 0
                    ScrollBar.vertical: ScrollBar { }
                    Keys.priority: Keys.AfterItem
                    Keys.forwardTo: [search]
                    Keys.onReturnPressed: launcher.launch(currentIndex)
                    Keys.onEnterPressed: launcher.launch(currentIndex)
                    Keys.onEscapePressed: launcher.handleEscape()

                    delegate: ExpressiveButton {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property var previewState: launcher.previewStates.get(modelData.previewKey)
                        readonly property string toolIcon: launcher.mode === "tools" && !modelData.action ? launcher.toolIcons.get(modelData.id) ?? "" : ""
                        readonly property bool powerTile: launcher.isPowerAction(modelData)
                        width: grid.cellWidth - 8
                        height: grid.cellHeight - 8
                        checked: GridView.isCurrentItem
                        danger: powerTile
                        activeFocusOnTab: false
                        enabled: launcher.utilityMode ? !utilities.busy : !launcher.wallpaperMode || !wallpaperApply.running
                        description: (launcher.mode === "emoji" ? "Copy emoji " : launcher.wallpaperMode ? "Apply wallpaper " : "Open ") + modelData.name
                            + (launcher.wallpaperMode && (previewState === null || wallpaperFrame.item?.failed) ? ". Preview unavailable" : "")
                        onClicked: {
                            grid.currentIndex = index;
                            launcher.launch(index);
                        }
                        onHoveredChanged: {
                            if (hovered)
                                launcher.hoveredItem = modelData;
                            else if (launcher.hoveredItem === modelData)
                                launcher.hoveredItem = null;
                        }
                        background: Rectangle {
                            visible: !launcher.wallpaperMode
                            radius: tile.down ? 6 : Theme.radiusMedium
                            color: tile.powerTile
                                ? (tile.checked || tile.hovered ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.24) : Theme.errorContainer)
                                : tile.checked ? Theme.secondaryContainer
                                : tile.hovered ? Theme.surfaceContainerHighest
                                : Theme.surfaceContainerHigh
                            border.width: tile.visualFocus || (grid.activeFocus && tile.checked) ? 2 : 1
                            border.color: tile.powerTile ? Theme.error
                                : tile.visualFocus || tile.checked ? Theme.primary
                                : Theme.borderSubtle
                            Behavior on color { enabled: !Theme.morphing; ColorAnimation { duration: Theme.motionDuration } }
                        }
                        contentItem: Column {
                            spacing: launcher.emojiMode ? 0 : 6
                            topPadding: launcher.wallpaperMode ? 0 : launcher.emojiMode ? (height - artwork.height) / 2 : (height - artwork.height - spacing - caption.height) / 2
                            Item {
                                id: artwork
                                width: parent.width
                                height: launcher.wallpaperMode ? tile.height : launcher.emojiMode ? 36 : 44
                                Loader {
                                    id: wallpaperFrame
                                    anchors.fill: parent
                                    active: launcher.wallpaperMode
                                    sourceComponent: ClippingRectangle {
                                        readonly property bool failed: wallpaperPreview.status === Image.Error
                                        radius: Theme.radiusMedium
                                        color: Theme.surfaceContainerHighest
                                        contentUnderBorder: true
                                        border.width: tile.checked ? (grid.activeFocus ? 3 : 2) : 1
                                        border.color: tile.checked ? Theme.primary : tile.hovered ? Theme.outline : Theme.borderSubtle
                                        Image {
                                            id: wallpaperPreview
                                            anchors.fill: parent
                                            Binding {
                                                target: wallpaperPreview
                                                property: "source"
                                                value: launcher.wallpaperMode && tile.index >= grid.previewStart && tile.index < grid.visibleEnd
                                                    && tile.previewState !== null ? tile.modelData.preview || tile.previewState || "" : ""
                                                when: launcher.opened
                                                restoreMode: Binding.RestoreNone
                                            }
                                            sourceSize: Qt.size(640, 360)
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            cache: true
                                            autoTransform: true
                                            onStatusChanged: {
                                                if (status === Image.Error && launcher.opened && launcher.wallpaperMode) {
                                                    launcher.previewCache.delete(tile.modelData.previewKey);
                                                    launcher.previewStates.set(tile.modelData.previewKey, null);
                                                    launcher.previewStatesChanged();
                                                }
                                            }
                                        }
                                        Text {
                                            anchors.centerIn: parent
                                            visible: wallpaperPreview.status !== Image.Ready
                                            text: tile.previewState === null || wallpaperPreview.status === Image.Error ? "Preview unavailable" : "Loading preview…"
                                            color: Theme.textOnSurfaceVariant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                        }
                                    }
                                }
                                Loader {
                                    anchors.centerIn: parent
                                    active: !launcher.wallpaperMode
                                    sourceComponent: tile.modelData.glyph ? glyphArtwork
                                        : launcher.mode !== "tools" ? iconArtwork
                                        : tile.toolIcon ? builtInToolArtwork : themedToolArtwork
                                }
                                Component {
                                    id: builtInToolArtwork
                                    BoxIcon {
                                        width: Math.min(30, artwork.width, artwork.height)
                                        height: width
                                        name: tile.toolIcon
                                        tint: tile.powerTile ? Theme.error : tile.checked ? Theme.textOnSecondaryContainer : Theme.primary
                                    }
                                }
                                Component {
                                    id: themedToolArtwork
                                    Item {
                                        width: Math.min(32, artwork.width, artwork.height)
                                        height: width
                                        Image {
                                            id: toolImage
                                            anchors.fill: parent
                                            source: tile.modelData.icon ? Quickshell.iconPath(tile.modelData.icon, true) : ""
                                            sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                        }
                                        BoxIcon {
                                            anchors.centerIn: parent
                                            width: Math.min(26, parent.width)
                                            height: width
                                            visible: toolImage.status !== Image.Ready
                                            name: visible ? "boxicons-layers-filled" : ""
                                            tint: tile.checked ? Theme.textOnSecondaryContainer : Theme.primary
                                        }
                                    }
                                }
                                Component {
                                    id: iconArtwork
                                    Item {
                                        width: 40
                                        height: 40
                                        Image {
                                            id: appIcon
                                            anchors.fill: parent
                                            source: tile.modelData.icon ? Quickshell.iconPath(tile.modelData.icon, true) : ""
                                            sourceSize: Qt.size(48, 48)
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                        }
                                        BoxIcon {
                                            anchors.centerIn: parent
                                            width: 32
                                            height: 32
                                            visible: appIcon.status !== Image.Ready
                                            name: "boxicons-layers-filled"
                                            tint: tile.checked ? Theme.textOnSecondaryContainer : Theme.primary
                                        }
                                    }
                                }
                                Component {
                                    id: glyphArtwork
                                    Text {
                                        text: tile.modelData.glyph || ""
                                        font.pixelSize: 28
                                    }
                                }
                            }
                            Text {
                                id: caption
                                visible: !launcher.wallpaperMode && !launcher.emojiMode
                                width: parent.width - 12
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tile.modelData.name
                                color: tile.powerTile ? Theme.error : tile.checked ? Theme.textOnSecondaryContainer : Theme.textOnSurface
                                font.family: Theme.fontFamily
                                font.styleName: tile.checked || tile.powerTile ? "Bold Rounded" : "Rounded"
                                font.pixelSize: 12
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.NoWrap
                                maximumLineCount: 1
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: launcher.results.length === 0
                    text: launcher.utilityMode ? (launcher.errorMessage ? "Entries unavailable" : utilities.status.startsWith("Loading") ? utilities.status : launcher.query ? "No matching entries" : "No entries available")
                        : launcher.wallpaperMode ? (launcher.wallpaperLoading ? "Loading wallpapers…" : launcher.errorMessage ? "Wallpapers could not be loaded" : launcher.query ? "No matching wallpapers" : "No wallpapers in this directory")
                        : visibilityProcess.running ? "Loading…" : launcher.query ? "No matching entries" : "No entries available"
                    color: Theme.textOnSurfaceVariant
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.borderSubtle
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: {
                        if (launcher.wallpaperMode)
                            return launcher.activeItem ? launcher.activeItem.name : "";
                        if (launcher.emojiMode) {
                            const shown = launcher.hoveredItem || launcher.activeItem;
                            return shown ? shown.glyph + "  " + shown.name : "";
                        }
                        if (launcher.listMode)
                            return utilities.status || (launcher.results.length + " entries");
                        return launcher.activeItem ? launcher.activeItem.name : launcher.results.length + " entries";
                    }
                    color: Theme.textOnSurface
                    font.family: launcher.listMode ? Theme.monoFamily : Theme.fontFamily
                    font.pixelSize: 12
                    elide: launcher.wallpaperMode ? Text.ElideLeft : Text.ElideRight
                    textFormat: Text.PlainText
                }
                Text {
                    text: launcher.pendingPower ? "Enter Confirm · Esc Cancel"
                        : launcher.wallpaperMode ? (grid.count > 0 && !wallpaperApply.running ? "Enter Apply · Esc Close" : "Esc Close")
                        : launcher.emojiMode ? "Enter Copy · Esc Close"
                        : launcher.mode === "vpn" && utilities.page !== "" ? "Enter Select · Esc Back"
                        : "Enter Open · Esc Close"
                    color: Theme.textOnSurfaceVariant
                    font.family: Theme.monoFamily
                    font.pixelSize: 12
                    Accessible.name: text
                }
            }
        }
    }
}

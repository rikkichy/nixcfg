import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import Quickshell.Services.Pipewire

Scope {
    id: root
    required property var shell
    property PanelWindow osdRail: null
    onOsdRailChanged: if (!osdRail)
        osdVisible = false

    property bool dnd: false
    readonly property var entries: items.filter(entry => !entry.notification.transient)
    readonly property int count: entries.length
    property var items: []

    function remove(entry, userDismissed) {
        if (!entry || entry.removing)
            return;
        entry.removing = true;
        entry.popup = false;
        items = items.filter(item => item !== entry);
        if (entry.active) {
            if (userDismissed)
                entry.notification.dismiss();
            else
                entry.notification.expire();
        }
        entry.destroy();
    }

    function dismiss(entry) {
        remove(entry, true);
    }

    function dismissAll() {
        for (const entry of items.slice())
            remove(entry, true);
    }

    onDndChanged: {
        if (dnd) {
            for (const entry of items)
                entry.popup = false;
        }
    }

    NotificationServer {
        keepOnReload: false
        persistenceSupported: true
        actionsSupported: true
        imageSupported: true
        onNotification: notification => {
            notification.tracked = true;
            const entry = entryFactory.createObject(root, {
                notification: notification
            });
            root.items = [entry].concat(root.items);
            entry.refresh();
            while (root.items.length > 100)
                root.remove(root.items[root.items.length - 1], false);
        }
    }

    Component {
        id: entryFactory
        Scope {
            id: entry
            required property var notification
            property bool active: true
            property bool popup: false
            property bool removing: false
            property bool held: false
            property string screenName: ""
            property date receivedAt: new Date()

            function setHeld(activeHold) {
                held = !!activeHold;
                if (held) {
                    expiration.stop();
                } else if (popup && active && !removing) {
                    const timeout = notification.expireTimeout;
                    if (timeout !== 0 && notification.urgency !== NotificationUrgency.Critical) {
                        expiration.interval = Math.min(3000, timeout < 0 ? 3000 : Math.max(1000, timeout));
                        expiration.restart();
                    }
                }
            }

            function refresh() {
                if (removing || !active)
                    return;
                receivedAt = new Date();
                const screen = root.shell.focusedScreen;
                screenName = screen ? screen.name : "";
                popup = !root.dnd;
                expiration.stop();
                if (held)
                    return;
                const timeout = notification.expireTimeout;
                if (timeout !== 0 && notification.urgency !== NotificationUrgency.Critical) {
                    expiration.interval = timeout < 0 ? 7000 : Math.max(1, timeout);
                    expiration.start();
                }
            }

            RetainableLock {
                object: entry.notification
                locked: true
            }

            Timer {
                id: expiration
                onTriggered: {
                    if (entry.active && !entry.held)
                        entry.notification.expire();
                }
            }

            Connections {
                target: entry.notification
                function onSummaryChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onBodyChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onAppNameChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onAppIconChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onImageChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onActionsChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onHintsChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onExpireTimeoutChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onUrgencyChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onResidentChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onTransientChanged() {
                    Qt.callLater(entry.refresh);
                }
                function onClosed(reason) {
                    entry.active = false;
                    entry.popup = false;
                    entry.held = false;
                    expiration.stop();
                    if (reason !== NotificationCloseReason.Expired || entry.notification.transient)
                        root.remove(entry, false);
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: popupWindow
            required property var modelData
            readonly property var popups: root.items.filter(entry => entry.popup && entry.screenName === modelData.name)
            screen: modelData
            visible: popups.length > 0
            color: "transparent"
            anchors {
                top: true
                right: true
            }
            margins {
                top: 12
                right: 12
            }
            implicitWidth: Math.max(160, Math.min(392, modelData.width - 88))
            implicitHeight: Math.min(popupColumn.implicitHeight, modelData.height - 24)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "expressive-notification"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            ScrollView {
                anchors.fill: parent
                clip: true
                contentWidth: availableWidth
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                Column {
                    id: popupColumn
                    width: popupWindow.width
                    spacing: 10
                    Repeater {
                        model: ScriptModel {
                            comparisonMode: ObjectComparison.Identity
                            values: popupWindow.popups
                        }
                        delegate: NotificationPanel.Card {
                            required property var modelData
                            width: popupColumn.width
                            center: root
                            entry: modelData
                            compact: true
                        }
                    }
                }
            }
        }
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink ? sink.audio : null
    property bool audioArmed: false
    property var osdScreen: null
    property bool osdVisible: false
    property rect osdAnchor: Qt.rect(8, 10, 48, 48)
    property real lastVolume: -1
    property bool lastMuted: false
    readonly property bool soundOpen: shell.panel === "sound" || shell.panel === "microphone"
    onSoundOpenChanged: {
        if (soundOpen) {
            osdVisible = false;
            osdTimeout.stop();
        }
    }

    function armAudio() {
        audioArmed = false;
        osdVisible = false;
        if (osdTimeout)
            osdTimeout.stop();
        if (audioSettled)
            audioSettled.restart();
    }

    function showAudioChange() {
        if (!audioArmed || !sink || !sink.ready || !audio)
            return;
        const volume = Math.round(audio.volume * 100);
        if (volume === lastVolume && audio.muted === lastMuted)
            return;
        lastVolume = volume;
        lastMuted = audio.muted;
        if (soundOpen)
            return;
        if (!volumeSlider.pressed) {
            osdScreen = root.shell.focusedScreen;
            if (!osdRail)
                return;
            const speaker = osdRail.triggerForPanel("sound");
            osdAnchor = speaker.mapToItem(osdRail.contentItem, 0, 0, speaker.width, speaker.height);
        }
        osdVisible = true;
        osdTimeout.restart();
    }

    onSinkChanged: armAudio()
    Component.onCompleted: armAudio()
    PwObjectTracker {
        objects: root.sink ? [root.sink] : []
    }
    Connections {
        target: root.sink
        function onReadyChanged() {
            root.armAudio();
        }
    }
    Connections {
        target: root.audio
        function onVolumesChanged() {
            root.showAudioChange();
        }
        function onMutedChanged() {
            root.showAudioChange();
        }
    }
    Timer {
        id: audioSettled
        interval: 500
        onTriggered: {
            if (root.sink && root.sink.ready && root.audio) {
                root.lastVolume = Math.round(root.audio.volume * 100);
                root.lastMuted = root.audio.muted;
                root.audioArmed = true;
            }
        }
    }
    Timer {
        id: osdTimeout
        interval: 2000
        onTriggered: {
            if (volumeSlider.pressed || muteButton.pressed || settingsButton.pressed || osdHover.hovered)
                restart();
            else
                root.osdVisible = false;
        }
    }

    PanelWindow {
        id: osd
        screen: root.osdScreen
        visible: root.osdVisible && root.osdRail !== null && root.osdScreen !== null
        anchors {
            top: true
            left: true
        }
        implicitWidth: 64
        implicitHeight: Math.min(312, (root.osdScreen ? root.osdScreen.height : 1080) - 20)
        margins.left: Math.max(10, Math.min((root.osdRail ? root.osdRail.width : 64) + 10, (root.osdScreen ? root.osdScreen.width : 1920) - width - 10))
        margins.top: Math.max(10, Math.min(root.osdAnchor.y + root.osdAnchor.height / 2 - height / 2, (root.osdScreen ? root.osdScreen.height : 1080) - height - 10))
        color: "transparent"
        mask: Region {
            item: pill
            radius: Math.round(pill.radius)
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Theme.reducedMotion ? "expressive-osd-static" : "expressive-osd"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Rectangle {
            id: pill
            anchors.fill: parent
            radius: Theme.radiusLarge
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.borderSubtle
            Accessible.role: Accessible.Grouping
            Accessible.name: root.lastMuted ? "Volume controls, muted" : "Volume controls"
            focus: true
            Keys.onEscapePressed: {
                root.osdVisible = false;
                osdTimeout.stop();
            }
            HoverHandler {
                id: osdHover
                onHoveredChanged: if (!hovered && root.osdVisible)
                    osdTimeout.restart()
            }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6
                ExpressiveButton {
                    id: muteButton
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    flat: !root.lastMuted
                    danger: root.lastMuted
                    enabled: !!root.sink && root.sink.ready && !!root.audio
                    description: root.lastMuted ? "Unmute sound" : "Mute sound"
                    onPressedChanged: osdTimeout.restart()
                    onClicked: {
                        root.audio.muted = !root.audio.muted;
                        osdTimeout.restart();
                    }
                    contentItem: Item {
                        BoxIcon {
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            name: "boxicons-speaker-filled"
                            tint: root.lastMuted ? Theme.error : Theme.primary
                        }
                        Rectangle {
                            visible: root.lastMuted
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: 9
                            anchors.verticalCenterOffset: 9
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
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.lastMuted ? "MUTE" : root.lastVolume + "%"
                    color: root.lastMuted ? Theme.error : Theme.textOnSurface
                    font.family: Theme.monoFamily
                    font.pixelSize: 11
                    font.bold: true
                    Accessible.role: Accessible.StaticText
                }
                ExpressiveSlider {
                    id: volumeSlider
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 48
                    Layout.fillHeight: true
                    orientation: Qt.Vertical
                    handleLength: 36
                    endRadius: Theme.radiusSmall
                    inactiveColor: Theme.surfaceContainerHighest
                    from: 0
                    to: 100
                    stepSize: 1
                    value: Math.max(0, Math.min(100, root.lastVolume))
                    enabled: !!root.sink && root.sink.ready && !!root.audio
                    wheelEnabled: true
                    Accessible.name: "Sound volume"
                    Accessible.description: root.lastMuted ? "Muted" : root.lastVolume + " percent"
                    onPressedChanged: osdTimeout.restart()
                    onMoved: {
                        root.audio.muted = false;
                        root.audio.volume = value / 100;
                        osdTimeout.restart();
                    }
                }
                ExpressiveButton {
                    id: settingsButton
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    flat: true
                    description: "Open sound controls"
                    onPressedChanged: osdTimeout.restart()
                    onClicked: {
                        root.osdVisible = false;
                        osdTimeout.stop();
                        if (root.osdRail)
                            root.shell.togglePanel("sound", root.osdScreen, root.osdRail.triggerForPanel("sound"));
                    }
                    contentItem: Item {
                        BoxIcon {
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            name: "boxicons-slider-filled"
                            tint: Theme.textOnSurfaceVariant
                        }
                    }
                }
            }
        }
    }
}

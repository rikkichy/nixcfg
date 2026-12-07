import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Widgets

Item {
    id: root
    required property var center
    implicitWidth: 440
    implicitHeight: center.count > 0 ? Math.min(560, Math.max(1, notificationList.contentHeight) + clearAll.implicitHeight + 14) : emptyState.implicitHeight + 48

    ColumnLayout {
        anchors.fill: parent
        spacing: 14
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            ColumnLayout {
                id: emptyState
                anchors.centerIn: parent
                width: parent.width - 32
                spacing: 8
                visible: root.center.count === 0
                BoxIcon {
                    Layout.alignment: Qt.AlignHCenter
                    name: root.center.dnd ? "boxicons-bell-slash-filled" : "boxicons-bell-check-filled"
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    tint: root.center.dnd ? Theme.tertiary : Theme.textOnSurfaceVariant
                }
                Text {
                    text: root.center.dnd ? "Do not disturb" : "All caught up"
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontFamily
                    font.styleName: "Bold Rounded"
                    font.pixelSize: 18
                    color: Theme.textOnSurface
                }
                Text {
                    text: root.center.dnd ? "New notifications are silenced" : "No notifications"
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontFamily
                    font.styleName: "Rounded"
                    font.pixelSize: 13
                    color: Theme.textOnSurfaceVariant
                }
            }
            ScrollView {
                id: history
                anchors.fill: parent
                visible: root.center.count > 0
                contentWidth: availableWidth
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ListView {
                    id: notificationList
                    width: history.availableWidth
                    height: history.availableHeight
                    spacing: 10
                    reuseItems: true
                    model: ScriptModel {
                        comparisonMode: ObjectComparison.Identity
                        values: root.center.entries
                    }
                    delegate: Card {
                        required property var modelData
                        width: notificationList.width
                        center: root.center
                        entry: modelData
                    }
                }
            }
        }
        ExpressiveButton {
            id: clearAll
            Layout.fillWidth: true
            text: "Clear all"
            description: "Dismiss all notifications"
            visible: root.center.count > 0
            onClicked: root.center.dismissAll()
            contentItem: RowLayout {
                spacing: 8
                Item { Layout.fillWidth: true }
                BoxIcon {
                    width: 20
                    height: 20
                    name: "boxicons-checks-filled"
                    tint: Theme.textOnSurface
                }
                Text {
                    text: clearAll.text
                    color: Theme.textOnSurface
                    font.family: Theme.fontFamily
                    font.styleName: "Bold Rounded"
                    font.pixelSize: 15
                }
                Item { Layout.fillWidth: true }
            }
        }
    }

    component Card: Rectangle {
        id: card
        required property var center
        required property var entry
        property bool compact: false
        readonly property var notification: entry ? entry.notification : null
        readonly property bool critical: notification && notification.urgency === NotificationUrgency.Critical
        readonly property string imageSource: notification && notification.image ? notification.image.toString() : ""
        readonly property color primaryText: critical ? Theme.textOnTertiaryContainer : Theme.textOnSurface
        readonly property color secondaryText: critical ? Theme.textOnTertiaryContainer : Theme.textOnSurfaceVariant

        function formatBody(raw) {
            if (!raw)
                return "";
            const escaped = raw
                .replace(/&/g, "&amp;")
                .replace(/</g, "&lt;")
                .replace(/>/g, "&gt;")
                .replace(/\n/g, "<br>");
            return escaped
                .replace(/&lt;(\/?)(b|i|u)&gt;/gi, "<$1$2>")
                .replace(/&amp;(amp|lt|gt|quot|#39);/g, "&$1;");
        }

        implicitHeight: cardContent.implicitHeight + 32
        radius: Theme.radiusMedium
        color: critical ? Theme.tertiaryContainer : compact ? Theme.surfaceContainer : Theme.surfaceContainerHigh
        border.width: critical ? 1 : 0
        border.color: Theme.tertiary
        Accessible.role: Accessible.Grouping
        Accessible.name: notification ? notification.appName + ": " + notification.summary : "Notification"

        HoverHandler {
            id: cardHover
            onHoveredChanged: if (card.compact && card.entry)
                card.entry.setHeld(hovered)
        }

        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: {
                if (!card.entry || !card.entry.active || !card.notification)
                    return;
                const actions = card.notification.actions;
                for (let i = 0; i < actions.length; ++i) {
                    if (actions[i].identifier === "default") {
                        actions[i].invoke();
                        return;
                    }
                }
            }
        }

        TapHandler {
            acceptedButtons: Qt.MiddleButton
            onTapped: card.center.dismiss(card.entry)
        }

        ExpressiveButton {
            id: dismissButton
            z: 2
            anchors {
                top: parent.top
                right: parent.right
                topMargin: 2
                rightMargin: 4
            }
            implicitWidth: 48
            implicitHeight: 48
            description: "Dismiss " + (card.notification ? card.notification.summary : "notification")
            onClicked: card.center.dismiss(card.entry)
            background: Item {
                Rectangle {
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    radius: dismissButton.down ? 8 : 14
                    color: dismissButton.hovered
                        ? (card.critical
                            ? Qt.rgba(Theme.textOnTertiaryContainer.r, Theme.textOnTertiaryContainer.g, Theme.textOnTertiaryContainer.b, 0.18)
                            : Theme.surfaceContainerHighest)
                        : "transparent"
                    border.width: dismissButton.visualFocus ? 2 : 0
                    border.color: Theme.primary
                    Behavior on color {
                        enabled: !Theme.morphing
                        ColorAnimation {
                            duration: Theme.motionDuration
                        }
                    }
                }
            }
            contentItem: Item {
                BoxIcon {
                    anchors.centerIn: parent
                    width: 15
                    height: 15
                    name: "boxicons-x-filled"
                    tint: card.secondaryText
                }
            }
        }

        ColumnLayout {
            id: cardContent
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 16
            }
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Layout.rightMargin: 32
                Layout.minimumHeight: 20
                spacing: 8
                ClippingRectangle {
                    visible: appIconImage.icon !== "" && appIconImage.status !== Image.Error
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    radius: 6
                    color: card.critical
                        ? Qt.rgba(Theme.textOnTertiaryContainer.r, Theme.textOnTertiaryContainer.g, Theme.textOnTertiaryContainer.b, 0.14)
                        : Theme.surfaceContainerHighest
                    Image {
                        id: appIconImage
                        readonly property string icon: card.notification ? card.notification.appIcon : ""
                        anchors.fill: parent
                        anchors.margins: 2
                        source: icon === "" ? "" : icon.startsWith("/") ? "file://" + icon : icon.startsWith("file:") || icon.startsWith("image:") ? icon : Quickshell.iconPath(icon)
                        asynchronous: true
                        sourceSize: Qt.size(20, 20)
                        fillMode: Image.PreserveAspectFit
                    }
                }
                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: (card.notification && card.notification.appName ? card.notification.appName : "Notification")
                        + " · " + Qt.formatTime(card.entry.receivedAt, "HH:mm")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.styleName: "Bold Rounded"
                    font.pixelSize: 12
                    color: card.secondaryText
                }
                Rectangle {
                    visible: card.critical
                    implicitWidth: urgentLabel.implicitWidth + 12
                    implicitHeight: 20
                    radius: 10
                    color: Theme.tertiary
                    Text {
                        id: urgentLabel
                        anchors.centerIn: parent
                        text: "Urgent"
                        font.family: Theme.fontFamily
                        font.styleName: "Bold Rounded"
                        font.pixelSize: 11
                        color: Theme.surface
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        text: card.notification ? card.notification.summary : ""
                        visible: text !== ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: card.compact ? 2 : 2147483647
                        elide: card.compact ? Text.ElideRight : Text.ElideNone
                        font.family: Theme.fontFamily
                        font.styleName: "Bold Rounded"
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: card.primaryText
                    }
                    Text {
                        Layout.fillWidth: true
                        text: card.notification ? card.formatBody(card.notification.body) : ""
                        visible: text !== ""
                        textFormat: Text.StyledText
                        wrapMode: Text.Wrap
                        lineHeight: 1.22
                        maximumLineCount: card.compact ? 3 : 2147483647
                        elide: card.compact ? Text.ElideRight : Text.ElideNone
                        font.family: Theme.fontFamily
                        font.styleName: "Rounded"
                        font.pixelSize: 13
                        color: card.secondaryText
                    }
                }
                Loader {
                    id: toastThumb
                    active: card.compact && card.imageSource !== ""
                    visible: active && (!item || item.visible)
                    Layout.alignment: Qt.AlignVCenter
                    sourceComponent: ClippingRectangle {
                        implicitWidth: 64
                        implicitHeight: 64
                        radius: Theme.radiusSmall
                        color: Theme.surfaceContainerHighest
                        visible: thumbImage.status !== Image.Error
                        Image {
                            id: thumbImage
                            anchors.fill: parent
                            source: card.imageSource
                            asynchronous: true
                            sourceSize: Qt.size(160, 160)
                            fillMode: Image.PreserveAspectCrop
                        }
                    }
                }
            }

            Loader {
                id: inboxBanner
                active: !card.compact && card.imageSource !== ""
                visible: active && (!item || item.visible)
                Layout.fillWidth: true
                Layout.topMargin: 2
                sourceComponent: ClippingRectangle {
                    readonly property real aspect: bannerImage.implicitHeight > 0 ? bannerImage.implicitWidth / bannerImage.implicitHeight : 16 / 9
                    implicitHeight: bannerImage.status === Image.Ready ? Math.round(Math.min(180, Math.max(72, width / aspect))) : 0
                    radius: Theme.radiusSmall
                    color: Theme.surfaceContainerHighest
                    visible: bannerImage.status !== Image.Error
                    Image {
                        id: bannerImage
                        anchors.fill: parent
                        source: card.imageSource
                        asynchronous: true
                        sourceSize {
                            width: 768
                            height: 360
                        }
                        fillMode: Image.PreserveAspectCrop
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 8
                visible: actionButtons.count > 0
                Repeater {
                    id: actionButtons
                    model: card.entry && card.entry.active && card.notification ? card.notification.actions : []
                    delegate: ExpressiveButton {
                        id: actionBtn
                        required property var modelData
                        width: Math.min(Math.max(72, contentItem.implicitWidth + 28), cardContent.width)
                        implicitHeight: 48
                        text: modelData.text || (modelData.identifier === "default" ? "Open" : "Action")
                        description: text
                        prominent: modelData.identifier === "default"
                        onClicked: {
                            if (card.entry.active)
                                modelData.invoke();
                        }
                        background: Item {
                            Rectangle {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                }
                                height: 36
                                radius: actionBtn.down ? Theme.radiusSmall : height / 2
                                color: actionBtn.prominent ? Theme.primary
                                    : actionBtn.hovered ? Theme.secondaryContainer : Theme.surfaceContainerHighest
                                border.width: actionBtn.visualFocus ? 2 : 0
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
                }
            }
        }
    }
}

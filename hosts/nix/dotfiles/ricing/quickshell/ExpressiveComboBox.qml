import QtQuick
import QtQuick.Controls
import QtQuick.Window

ComboBox {
    id: control
    implicitHeight: 48
    padding: 14
    spacing: 10
    readonly property real inlinePadding: Math.min(padding, width / 4)
    readonly property real arrowPadding: Math.min(width - inlinePadding, inlinePadding + (indicator?.width ?? 0) + spacing)
    leftPadding: mirrored ? arrowPadding : inlinePadding
    rightPadding: mirrored ? inlinePadding : arrowPadding
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    font.family: Theme.fontFamily
    font.pixelSize: 14
    font.styleName: "Rounded"

    contentItem: Text {
        text: control.displayText
        visible: width > 0
        font: control.font
        color: Theme.textOnSurface
        opacity: control.enabled ? 1 : 0.38
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    indicator: BoxIcon {
        width: Math.min(18, control.width - 2 * control.inlinePadding, control.height)
        height: width
        x: control.availableWidth <= 0 ? (control.width - width) / 2
            : control.mirrored ? control.inlinePadding : control.width - width - control.inlinePadding
        y: (control.height - height) / 2
        rotation: control.popup.visible ? 180 : 0
        opacity: control.enabled ? 1 : 0.38
        name: "boxicons-chevron-down-filled"
        tint: Theme.textOnSurfaceVariant
        Behavior on rotation {
            NumberAnimation {
                duration: Theme.reducedMotion ? 0 : 140
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.31, 0.94, 0.34, 1, 1, 1]
            }
        }
    }
    background: Rectangle {
        radius: Theme.radiusMedium
        color: Theme.surfaceContainerHighest
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? Theme.primary : Theme.borderSubtle
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.textOnSurface
            opacity: control.down ? 0.1 : control.hovered ? 0.06 : 0
        }
    }
    delegate: ItemDelegate {
        id: option
        required property int index
        readonly property bool selected: control.currentIndex === index
        width: ListView.view.width
        height: 48
        padding: 12
        text: control.textAt(index)
        font: control.font
        highlighted: control.highlightedIndex === index
        hoverEnabled: true
        Accessible.name: text
        Accessible.role: Accessible.ListItem
        Accessible.selected: selected
        contentItem: MenuStyle.RowContent {
            button: option
            selected: option.selected
        }
        background: MenuStyle.RowBackground {
            button: option
            selected: option.selected
            first: option.index === 0
            last: option.index === control.count - 1
            keyboardFocus: control.visualFocus
        }
    }
    popup: Popup {
        y: control.height + 4
        width: control.width
        height: Math.min(list.contentHeight + topPadding + bottomPadding, 260, Math.max(0, control.Window.height - 16))
        padding: 6
        margins: 8
        popupType: Popup.Item
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        contentItem: ListView {
            id: list
            clip: true
            spacing: 2
            model: control.delegateModel
            currentIndex: control.highlightedIndex
            highlightMoveDuration: 0
            boundsBehavior: Flickable.StopAtBounds
            ScrollIndicator.vertical: ScrollIndicator {}
        }
        background: MenuStyle.Surface {}
        enter: MenuStyle.Enter {}
        exit: MenuStyle.Exit {}
    }
}

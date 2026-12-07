import QtQuick
import QtQuick.Controls

AbstractButton {
    id: control
    property bool prominent: false
    property bool danger: false
    property bool flat: false
    property string description: text
    property string iconName: ""
    implicitWidth: Math.max(48, label.implicitWidth + 28)
    implicitHeight: 48
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: description
    opacity: enabled ? 1 : 0.38
    scale: down ? 0.97 : 1
    Behavior on scale {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: 110
            easing.type: Easing.OutCubic
        }
    }
    background: Rectangle {
        radius: control.down ? 6 : Theme.radiusMedium
        color: control.danger
            ? (control.prominent ? Theme.error : control.hovered ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.24) : Theme.errorContainer)
            : control.prominent ? Theme.primary
            : control.checked ? Theme.secondaryContainer
            : control.hovered ? Theme.surfaceContainerHighest
            : control.flat ? "transparent"
            : Theme.surfaceContainerHigh
        border.width: control.visualFocus ? 2 : control.danger ? 1 : (!control.flat && !control.prominent) || control.checked ? 1 : 0
        border.color: control.visualFocus ? Theme.primary
            : control.danger ? Theme.error
            : control.checked ? Theme.primary
            : Theme.borderSubtle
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
    contentItem: Text {
        id: label
        text: control.text
        color: control.danger
            ? (control.prominent ? Theme.surface : Theme.error)
            : control.prominent ? Theme.textOnPrimary
            : control.checked ? Theme.textOnSecondaryContainer
            : Theme.textOnSurface
        font.family: Theme.fontFamily
        font.styleName: control.prominent || control.checked || control.danger ? "Bold Rounded" : "Rounded"
        font.pixelSize: 14
        font.weight: control.prominent || control.checked || control.danger ? Font.DemiBold : Font.Medium
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        Loader {
            anchors.centerIn: parent
            active: control.iconName !== "" && control.contentItem === label
            sourceComponent: BoxIcon {
                width: Math.min(20, label.width, label.height)
                height: width
                name: control.iconName
                tint: label.color
            }
        }
    }
}

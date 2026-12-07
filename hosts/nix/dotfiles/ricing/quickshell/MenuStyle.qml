import QtQuick
import QtQuick.Templates as T
import QtQuick.Shapes

QtObject {
    component Surface: Rectangle {
        radius: Theme.radiusLarge
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.borderSubtle
    }
    component RowBackground: Rectangle {
        required property T.AbstractButton button
        property bool selected: false
        property bool first: false
        property bool last: false
        property bool keyboardFocus: button.visualFocus
        radius: Theme.radiusSmall
        topLeftRadius: first ? Theme.radiusMedium : radius
        topRightRadius: topLeftRadius
        bottomLeftRadius: last ? Theme.radiusMedium : radius
        bottomRightRadius: bottomLeftRadius
        color: button.hovered || button.highlighted && !selected ? Theme.surfaceContainerHighest : selected ? Theme.surfaceContainerHigh : "transparent"
        border.width: keyboardFocus && button.highlighted ? 1 : 0
        border.color: Theme.primary
        opacity: button.enabled ? 1 : 0.38
    }
    component RowContent: Item {
        required property T.AbstractButton button
        property bool selected: false
        property bool partial: false
        property bool radio: false
        property url iconSource
        readonly property bool leading: selected || partial || iconSource.toString() !== ""
        implicitHeight: 24
        implicitWidth: label.implicitWidth + (leading ? 30 : 0)
        opacity: button.enabled ? 1 : 0.38
        Text {
            id: label
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: !button.mirrored && parent.leading ? 30 : 0
            anchors.rightMargin: button.mirrored && parent.leading ? 30 : 0
            anchors.verticalCenter: parent.verticalCenter
            text: button.text
            font: button.font
            color: Theme.textOnSurface
            elide: Text.ElideRight
        }
        Item {
            width: Math.min(18, parent.width, parent.height)
            height: width
            x: button.mirrored ? parent.width - width : 0
            anchors.verticalCenter: parent.verticalCenter
            Image {
                anchors.fill: parent
                source: iconSource
                visible: !selected && !partial
                sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
                fillMode: Image.PreserveAspectFit
            }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * (partial ? 0.6 : 0.4)
                height: parent.height * (partial ? 0.12 : 0.4)
                radius: height / 2
                color: Theme.textOnSurface
                visible: partial || selected && radio
            }
            Shape {
                id: checkmark
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                visible: selected && !partial && !radio
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Theme.primary
                    scale: Qt.size(checkmark.width / 20, checkmark.height / 20)
                    strokeWidth: checkmark.width / 10
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 4
                    startY: 10
                    PathLine {
                        x: 8
                        y: 14
                    }
                    PathLine {
                        x: 16
                        y: 6
                    }
                }
            }
        }
    }
    component Enter: Transition {
        NumberAnimation {
            property: "scale"
            from: 0.96
            to: 1
            duration: Theme.reducedMotion ? 0 : 130
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: Theme.reducedMotion ? 0 : 130
            easing.type: Easing.OutCubic
        }
    }
    component Exit: Transition {
        NumberAnimation {
            property: "scale"
            to: 0.98
            duration: Theme.reducedMotion ? 0 : 90
        }
        NumberAnimation {
            property: "opacity"
            to: 0
            duration: Theme.reducedMotion ? 0 : 90
        }
    }
}

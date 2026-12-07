import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: calendar
    property date displayed: new Date()
    spacing: 16
    RowLayout {
        Layout.fillWidth: true
        ExpressiveButton {
            iconName: "boxicons-chevron-left-filled"
            description: "Previous month"
            onClicked: calendar.displayed = new Date(calendar.displayed.getFullYear(), calendar.displayed.getMonth() - 1, 1)
        }
        Text {
            Layout.fillWidth: true
            text: Qt.formatDate(calendar.displayed, "MMMM yyyy")
            horizontalAlignment: Text.AlignHCenter
            color: Theme.textOnSurface
            font.family: Theme.fontFamily
            font.pixelSize: 22
            font.weight: Font.DemiBold
        }
        ExpressiveButton {
            iconName: "boxicons-chevron-right-filled"
            description: "Next month"
            onClicked: calendar.displayed = new Date(calendar.displayed.getFullYear(), calendar.displayed.getMonth() + 1, 1)
        }
    }
    DayOfWeekRow {
        Layout.fillWidth: true
        locale: grid.locale
        delegate: Text {
            required property string shortName
            text: shortName
            color: Theme.textOnSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            font.family: Theme.fontFamily
            font.pixelSize: 14
        }
    }
    MonthGrid {
        id: grid
        Layout.fillWidth: true
        Layout.preferredHeight: 288
        month: calendar.displayed.getMonth()
        year: calendar.displayed.getFullYear()
        locale: Qt.locale("en_GB")
        delegate: Rectangle {
            required property var model
            radius: model.today ? 16 : 24
            color: model.today ? Theme.surfaceContainerHigh : "transparent"
            opacity: model.month === grid.month ? 1 : 0.38
            Text {
                anchors.centerIn: parent
                text: parent.model.day
                color: parent.model.today ? Theme.textOnSurfaceVariant : Theme.textOnSurface
                font.family: Theme.fontFamily
                font.pixelSize: 17
                font.bold: parent.model.today
                Accessible.role: Accessible.StaticText
                Accessible.name: parent.model.today ? "Today, " + text : text
            }
        }
    }
}

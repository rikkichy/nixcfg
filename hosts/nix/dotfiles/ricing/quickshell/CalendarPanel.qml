import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: calendar
    property date today: new Date()
    property date displayed: new Date()
    readonly property bool viewingToday: displayed.getFullYear() === today.getFullYear() && displayed.getMonth() === today.getMonth()
    spacing: 12

    function resetToToday() {
        const now = new Date();
        today = now;
        displayed = now;
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 4
        Text {
            Layout.fillWidth: true
            text: Qt.formatDate(calendar.displayed, "MMMM yyyy")
            color: Theme.textOnSurface
            font.family: Theme.fontFamily
            font.styleName: "Bold Rounded"
            font.pixelSize: 17
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        ExpressiveButton {
            visible: !calendar.viewingToday
            text: "Today"
            description: "Jump to current month"
            onClicked: calendar.resetToToday()
        }
        ExpressiveButton {
            flat: true
            iconName: "boxicons-chevron-left-filled"
            description: "Previous month"
            onClicked: calendar.displayed = new Date(calendar.displayed.getFullYear(), calendar.displayed.getMonth() - 1, 1)
        }
        ExpressiveButton {
            flat: true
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
            font.family: Theme.monoFamily
            font.pixelSize: 11
        }
    }
    MonthGrid {
        id: grid
        Layout.fillWidth: true
        Layout.preferredHeight: 252
        month: calendar.displayed.getMonth()
        year: calendar.displayed.getFullYear()
        locale: Qt.locale("en_GB")
        delegate: Rectangle {
            required property var model
            radius: Theme.radiusSmall
            color: model.today ? Theme.primary : "transparent"
            opacity: model.month === grid.month ? 1 : 0.34
            Text {
                anchors.centerIn: parent
                text: parent.model.day
                color: parent.model.today ? Theme.textOnPrimary : Theme.textOnSurface
                font.family: Theme.monoFamily
                font.pixelSize: 13
                font.bold: parent.model.today
                Accessible.role: Accessible.StaticText
                Accessible.name: parent.model.today ? "Today, " + text : text
            }
        }
    }
}

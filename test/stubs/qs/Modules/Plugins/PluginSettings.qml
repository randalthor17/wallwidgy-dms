import QtQuick

Item {
    property string pluginId: ""
    default property alias content: holder.data
    Column { id: holder }
}

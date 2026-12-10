import QtQuick

Item {
    property var pluginData: ({})
    property var pluginService: null
    property string pluginId: "wallwidgy"
    property Component horizontalBarPill: null
    property Component verticalBarPill: null
    property Component popoutContent: null
    property int popoutWidth: 400
    property int popoutHeight: 400
}

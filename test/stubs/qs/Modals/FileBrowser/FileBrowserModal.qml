import QtQuick

QtObject {
    property string browserTitle: ""
    property string browserIcon: ""
    property string browserType: ""
    property bool folderMode: false
    property bool showHiddenFiles: false
    property bool allowStacking: false
    signal fileSelected(string path)
    function open() {}
    function close() {}
}

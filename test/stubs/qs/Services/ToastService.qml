pragma Singleton
import QtQuick

QtObject {
    property var messages: []
    function showInfo(title, message) { messages.push(["info", title]) }
    function showError(title, message) { messages.push(["error", title]) }
}

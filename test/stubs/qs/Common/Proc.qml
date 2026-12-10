pragma Singleton
import QtQuick

QtObject {
    function runCommand(id, command, callback, debounceMs, timeoutMs, owner) {
        const r = Mock.respond(command)
        callback(r.out, r.code)
    }
}

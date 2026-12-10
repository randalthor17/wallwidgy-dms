pragma Singleton
import QtQuick

// Test double: records every command the plugin tries to run and answers it.
QtObject {
    property var log: []
    property var failOn: ""
    property string apiJson: '{"wallpapers":["https://wallwidgy.app/wallpapers/nature_001.jpg","https://wallwidgy.app/wallpapers/space_002.webp"],"count":2}'

    function respond(command) {
        log.push(command.slice())
        const joined = command.join(" ")
        if (failOn !== "" && joined.indexOf(failOn) !== -1)
            return { "code": 1, "out": "", "err": "forced failure" }
        if (joined.indexOf("/api/wallpapers") !== -1)
            return { "code": 0, "out": apiJson, "err": "" }
        return { "code": 0, "out": "", "err": "" }
    }
}

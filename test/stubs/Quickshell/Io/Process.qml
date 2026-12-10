import QtQuick
import qs.Common

// Test double for Quickshell.Io.Process: "runs" instantly via Mock.respond.
QtObject {
    id: proc
    property var command: []
    property bool running: false
    property QtObject stdout: null
    property QtObject stderr: null
    signal exited(int code)

    onRunningChanged: {
        if (!running)
            return
        const r = Mock.respond(command)
        if (stdout)
            stdout.text = r.out
        if (stderr)
            stderr.text = r.err
        running = false
        exited(r.code)
    }
}

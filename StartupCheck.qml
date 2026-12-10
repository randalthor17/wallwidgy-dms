import QtQuick
import qs.Common

QtObject {
    function check(done) {
        Proc.runCommand("wallwidgy.depCheck", ["sh", "-c", "command -v curl >/dev/null 2>&1 && command -v dms >/dev/null 2>&1"], (stdout, exitCode) => {
            if (exitCode === 0) {
                done(null)
                return
            }

            done({
                "title": I18n.tr("curl and dms are required"),
                "details": I18n.tr("Install curl and make sure the dms CLI is on PATH, then re-enable the Wallwidgy plugin.")
            })
        })
    }
}

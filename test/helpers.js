// Loads lib/wallwidgy.js (a QML ".pragma library" file) into a node vm context.
const fs = require("fs")
const path = require("path")
const vm = require("vm")

function loadLib() {
    const file = path.join(__dirname, "..", "lib", "wallwidgy.js")
    const source = fs.readFileSync(file, "utf8").replace(/^\.pragma .*$/m, "")
    const sandbox = {}
    vm.runInNewContext(source, sandbox, { filename: file })
    return sandbox
}

// Objects built inside the vm context have a different Object.prototype, which
// breaks deepStrictEqual. A JSON round trip gives plain host-realm values.
function plain(value) {
    return JSON.parse(JSON.stringify(value))
}

module.exports = { loadLib, plain }

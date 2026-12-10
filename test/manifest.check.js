// Validates plugin.json and that every file it references exists.
const fs = require("fs")
const path = require("path")

const root = path.join(__dirname, "..")
const m = JSON.parse(fs.readFileSync(path.join(root, "plugin.json"), "utf8"))
const errors = []

for (const key of ["id", "name", "description", "version", "author", "type", "component"])
    if (!m[key]) errors.push("missing field: " + key)
if (!/^[a-z][A-Za-z0-9]*$/.test(m.id || "")) errors.push("id must be camelCase letters/digits starting lowercase")
if (!/^\d+\.\d+\.\d+$/.test(m.version || "")) errors.push("version must be semver")
if (!["widget", "daemon", "launcher", "desktop", "composite"].includes(m.type)) errors.push("bad type")

for (const key of ["component", "settings", "startupCheck"]) {
    if (m[key] && !fs.existsSync(path.join(root, m[key])))
        errors.push(key + " points at a missing file: " + m[key])
}
if (m.settings && fs.existsSync(path.join(root, m.settings))) {
    const src = fs.readFileSync(path.join(root, m.settings), "utf8")
    if (!src.includes('pluginId: "' + m.id + '"')) errors.push("settings pluginId does not match manifest id")
    if (!(m.permissions || []).includes("settings_write")) errors.push("settings_write permission required for a settings component")
}

if (errors.length) {
    console.error(errors.map(e => "FAIL: " + e).join("\n"))
    process.exit(1)
}
console.log("manifest ok: " + m.id + " " + m.version)

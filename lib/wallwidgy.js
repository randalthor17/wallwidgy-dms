.pragma library

// Pure helpers for the Wallwidgy plugin. No QML or Quickshell types in here,
// so the file can be tested with node (see test/helpers.js).

var DEFAULT_BASE = "https://wallwidgy.app"
var MAX_BATCH = 10
var IMAGE_EXTENSIONS = ["webp", "jpg", "jpeg", "png", "avif"]

// Category names are the ones listed in the Wallwidgy API docs.
var CATEGORIES = [
    "nature", "abstract", "space", "anime", "amoled", "architecture",
    "art", "cars", "minimal", "tech"
]

var COLORS = [
    "black", "white", "gray", "red", "orange", "yellow",
    "green", "blue", "purple", "pink"
]

var TYPES = ["desktop", "mobile"]

function normalizeBase(value) {
    var base = String(value === undefined || value === null ? "" : value).trim()
    if (!/^https?:\/\//i.test(base))
        return DEFAULT_BASE
    return base.replace(/\/+$/, "")
}

function clampCount(value) {
    var n = parseInt(value, 10)
    if (!isFinite(n))
        return MAX_BATCH
    return Math.min(MAX_BATCH, Math.max(1, n))
}

function normalizeType(value) {
    return TYPES.indexOf(value) >= 0 ? value : "desktop"
}

// Filters use "" for "any". The API treats a missing param as "all".
function buildUrl(base, filters) {
    var f = filters || {}
    var params = []
    params.push("type=" + encodeURIComponent(normalizeType(f.type)))
    if (f.category)
        params.push("category=" + encodeURIComponent(String(f.category).toLowerCase()))
    if (f.color)
        params.push("color=" + encodeURIComponent(String(f.color).toLowerCase()))
    params.push("count=" + clampCount(f.count))
    return normalizeBase(base) + "/api/wallpapers?" + params.join("&")
}

function absoluteUrl(base, value) {
    var url = String(value === undefined || value === null ? "" : value).trim()
    if (/^https?:\/\//i.test(url))
        return url
    if (url.charAt(0) === "/" && url.charAt(1) !== "/")
        return normalizeBase(base) + url
    return ""
}

// Keep only characters that are safe in a file name. Never returns "" or a dot-only name.
function sanitizeId(value) {
    var id = String(value).replace(/[^A-Za-z0-9._-]/g, "_").replace(/^\.+/, "").slice(0, 96)
    return id === "" ? "wallpaper" : id
}

function pathOf(url) {
    return String(url).replace(/[?#].*$/, "")
}

function extensionOf(url) {
    var match = /\.([A-Za-z0-9]+)$/.exec(pathOf(url))
    var ext = match ? match[1].toLowerCase() : ""
    return IMAGE_EXTENSIONS.indexOf(ext) >= 0 ? ext : "webp"
}

function idOf(url) {
    var path = pathOf(url)
    var name = path.slice(path.lastIndexOf("/") + 1).replace(/\.[A-Za-z0-9]+$/, "")
    return sanitizeId(name)
}

function toItem(url) {
    var id = idOf(url)
    var ext = extensionOf(url)
    return {
        "wallpaperId": id,
        "imageUrl": url,
        "extension": ext,
        "label": id
    }
}

// Returns { ok, items, error }. `items` are plain objects ready for a ListModel.
function parseResponse(raw, base) {
    var parsed
    try {
        parsed = JSON.parse(raw)
    } catch (e) {
        return { "ok": false, "items": [], "error": "Wallwidgy returned invalid JSON." }
    }

    if (!parsed || typeof parsed !== "object")
        return { "ok": false, "items": [], "error": "Wallwidgy returned an unexpected response." }

    if (parsed.error !== undefined)
        return { "ok": false, "items": [], "error": "Wallwidgy: " + String(parsed.error).slice(0, 200) }

    if (!Array.isArray(parsed.wallpapers))
        return { "ok": false, "items": [], "error": "Wallwidgy returned an unexpected response." }

    var items = []
    for (var i = 0; i < parsed.wallpapers.length; i++) {
        var url = absoluteUrl(base, parsed.wallpapers[i])
        if (url)
            items.push(toItem(url))
    }
    return { "ok": true, "items": items, "error": "" }
}

// Drops items already shown (by id) and duplicates inside `items` itself.
function dedupe(knownIds, items) {
    var seen = {}
    for (var i = 0; i < knownIds.length; i++)
        seen[knownIds[i]] = true

    var fresh = []
    for (var j = 0; j < items.length; j++) {
        var id = items[j].wallpaperId
        if (seen[id])
            continue
        seen[id] = true
        fresh.push(items[j])
    }
    return fresh
}

function normalizeDir(value) {
    var path = String(value === undefined || value === null ? "" : value).trim().replace(/^file:\/\//, "")
    if (path.length > 1)
        path = path.replace(/\/+$/, "")
    return path
}

function localPath(dir, item) {
    return normalizeDir(dir) + "/wallwidgy-" + sanitizeId(item.wallpaperId) + "." + item.extension
}

// 404 from the API means "no wallpaper matches these filters".
function friendlyError(raw, fallback) {
    var text = String(raw === undefined || raw === null ? "" : raw).replace(/\s+/g, " ").trim()
    if (text.indexOf("Could not resolve host") !== -1)
        return "Could not reach Wallwidgy. Check your internet or DNS, then retry."
    if (text.indexOf("timed out") !== -1 || text.indexOf("Timeout") !== -1)
        return "Wallwidgy timed out. Please retry."
    if (/\b404\b/.test(text))
        return "No wallpapers matched these filters."
    if (/\b5\d\d\b/.test(text))
        return "Wallwidgy server error. Please retry."
    return text ? text.slice(0, 180) : fallback
}

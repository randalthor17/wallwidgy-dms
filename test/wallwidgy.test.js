const test = require("node:test")
const assert = require("node:assert/strict")
const { loadLib, plain } = require("./helpers")

const W = loadLib()

test("normalizeBase trims, strips trailing slashes, falls back on junk", () => {
    assert.equal(W.normalizeBase("https://example.com///"), "https://example.com")
    assert.equal(W.normalizeBase("  http://localhost:3000/ "), "http://localhost:3000")
    assert.equal(W.normalizeBase(""), "https://wallwidgy.app")
    assert.equal(W.normalizeBase(undefined), "https://wallwidgy.app")
    assert.equal(W.normalizeBase("javascript:alert(1)"), "https://wallwidgy.app")
    assert.equal(W.normalizeBase("file:///etc/passwd"), "https://wallwidgy.app")
})

test("clampCount keeps 1..10 and defaults to 10", () => {
    assert.equal(W.clampCount(0), 1)
    assert.equal(W.clampCount(-5), 1)
    assert.equal(W.clampCount(99), 10)
    assert.equal(W.clampCount("4"), 4)
    assert.equal(W.clampCount("abc"), 10)
    assert.equal(W.clampCount(undefined), 10)
})

test("buildUrl always sends type and count, omits empty filters", () => {
    assert.equal(
        W.buildUrl("https://wallwidgy.app", {}),
        "https://wallwidgy.app/api/wallpapers?type=desktop&count=10")
    assert.equal(
        W.buildUrl("https://wallwidgy.app/", { type: "mobile", category: "Nature", color: "Green", count: 5 }),
        "https://wallwidgy.app/api/wallpapers?type=mobile&category=nature&color=green&count=5")
})

test("buildUrl rejects unknown type and encodes values", () => {
    assert.match(W.buildUrl("", { type: "tv" }), /type=desktop/)
    assert.match(W.buildUrl("", { category: "a&b=c" }), /category=a%26b%3Dc/)
})

test("absoluteUrl accepts http(s) and root-relative, rejects the rest", () => {
    const base = "https://wallwidgy.app"
    assert.equal(W.absoluteUrl(base, "https://x.io/a.webp"), "https://x.io/a.webp")
    assert.equal(W.absoluteUrl(base, "/wallpapers/a.webp"), "https://wallwidgy.app/wallpapers/a.webp")
    assert.equal(W.absoluteUrl(base, "//evil.io/a.webp"), "")
    assert.equal(W.absoluteUrl(base, "-o /etc/passwd"), "")
    assert.equal(W.absoluteUrl(base, "file:///etc/passwd"), "")
    assert.equal(W.absoluteUrl(base, null), "")
})

test("idOf / extensionOf derive a safe name from the URL", () => {
    assert.equal(W.idOf("https://wallwidgy.app/wallpapers/wallpapers_abc123.webp"), "wallpapers_abc123")
    assert.equal(W.extensionOf("https://wallwidgy.app/wallpapers/a.WEBP?x=1"), "webp")
    assert.equal(W.extensionOf("https://wallwidgy.app/wallpapers/a.jpg"), "jpg")
    assert.equal(W.extensionOf("https://wallwidgy.app/wallpapers/noext"), "webp")
    assert.equal(W.extensionOf("https://wallwidgy.app/wallpapers/a.sh"), "webp")
})

test("sanitizeId blocks traversal and empty names", () => {
    assert.equal(W.sanitizeId("../../etc/passwd"), "_.._etc_passwd")
    assert.ok(!W.sanitizeId("../x").includes("/"))
    assert.ok(!W.sanitizeId("..").startsWith("."))
    assert.equal(W.sanitizeId(""), "wallpaper")
    assert.equal(W.sanitizeId("...."), "wallpaper")
    assert.equal(W.sanitizeId("a b;c"), "a_b_c")
})

test("parseResponse maps urls to items and drops bad entries", () => {
    const raw = JSON.stringify({
        wallpapers: [
            "https://wallwidgy.app/wallpapers/nature_001.jpg",
            "/wallpapers/space_002.webp",
            "javascript:alert(1)",
            42
        ],
        count: 4, category: "all", type: "desktop", color: "all"
    })
    const r = W.parseResponse(raw, "https://wallwidgy.app")
    assert.equal(r.ok, true)
    assert.equal(r.items.length, 2)
    assert.deepEqual(plain(r.items[0]), {
        wallpaperId: "nature_001",
        imageUrl: "https://wallwidgy.app/wallpapers/nature_001.jpg",
        extension: "jpg",
        label: "nature_001"
    })
    assert.equal(r.items[1].imageUrl, "https://wallwidgy.app/wallpapers/space_002.webp")
})

test("parseResponse reports API errors and malformed payloads", () => {
    const err = W.parseResponse('{"error":"Category \'x\' not found"}', "")
    assert.equal(err.ok, false)
    assert.match(err.error, /not found/)
    assert.equal(W.parseResponse("not json", "").ok, false)
    assert.equal(W.parseResponse("null", "").ok, false)
    assert.equal(W.parseResponse('{"wallpapers":"nope"}', "").ok, false)
    const empty = W.parseResponse('{"wallpapers":[]}', "")
    assert.equal(empty.ok, true)
    assert.equal(empty.items.length, 0)
})

test("dedupe drops known ids and repeats within the batch", () => {
    const mk = id => ({ wallpaperId: id })
    const out = W.dedupe(["a", "b"], [mk("b"), mk("c"), mk("c"), mk("d")])
    assert.deepEqual(plain(out.map(i => i.wallpaperId)), ["c", "d"])
})

test("normalizeDir and localPath", () => {
    assert.equal(W.normalizeDir("file:///home/u/Pictures/"), "/home/u/Pictures")
    assert.equal(W.normalizeDir("/"), "/")
    assert.equal(W.normalizeDir(null), "")
    assert.equal(
        W.localPath("file:///home/u/walls/", { wallpaperId: "nature_001", extension: "webp" }),
        "/home/u/walls/wallwidgy-nature_001.webp")
    // A hostile id must not add path components: "/d/wallwidgy-<id>.jpg" has exactly 3 segments.
    const hostile = W.localPath("/d", { wallpaperId: "../../x", extension: "jpg" })
    assert.equal(hostile.split("/").length, 3)
    assert.ok(hostile.startsWith("/d/wallwidgy-"))
})

test("friendlyError maps common curl/API failures", () => {
    assert.match(W.friendlyError("curl: (6) Could not resolve host: x", "f"), /Could not reach/)
    assert.match(W.friendlyError("Operation timed out", "f"), /timed out/)
    assert.match(W.friendlyError("curl: (22) The requested URL returned error: 404", "f"), /No wallpapers matched/)
    assert.match(W.friendlyError("returned error: 502", "f"), /server error/)
    assert.equal(W.friendlyError("", "fallback"), "fallback")
})

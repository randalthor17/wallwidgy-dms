import QtQuick
import qs.Common
import qs.Services
import ".."

// Drives Wallwidgy.qml against the stubbed Process/Proc. Everything the stubs
// do is synchronous, so each step can be asserted right after it is triggered.
Item {
    id: host
    width: 920
    height: 700

    property string imgBase: ""
    property string result: ""
    property var sample: ({})

    QtObject {
        id: svc
        property var data: ({})
        property var runtimeState: ({})
        function savePluginData(id, key, value) { data[key] = value }
        function savePluginState(id, key, value) { runtimeState[key] = value }
    }

    Wallwidgy {
        id: w
        pluginService: svc
        pluginData: ({ "downloadDir": "/tmp/ww-test-dl" })
    }

    // Saved filters present when the component completes.
    Wallwidgy {
        id: wSaved
        pluginService: svc
        pluginData: ({ "type": "mobile", "category": "anime", "color": "red" })
    }

    // Saved filters that only arrive after completion (pluginData filled in late).
    Wallwidgy {
        id: wLate
        pluginService: svc
    }

    function cmds() { return Mock.log.map(c => c.join(" ")) }

    function runAll() {
        const failures = []
        function check(name, cond, detail) {
            if (!cond)
                failures.push(name + (detail !== undefined ? " :: " + detail : ""))
        }

        Mock.apiJson = JSON.stringify({
            wallpapers: [imgBase + "/wallpapers/nature_001.png", imgBase + "/wallpapers/space_002.png"],
            count: 2
        })

        // 1. initial reload
        Mock.log = []
        w.reload()
        sample.fetch = Mock.log[0].slice()
        check("reload populates", w.photoCount === 2, w.photoCount)
        check("reload url", cmds()[0].indexOf("/api/wallpapers?type=desktop&count=10") !== -1, cmds()[0])
        check("reload uses curl --url", cmds()[0].indexOf("curl ") === 0 && cmds()[0].indexOf(" --url ") !== -1)
        check("not loading after reload", w.loading === false)
        check("no error after reload", w.errorText === "", w.errorText)

        // 2. category filter, toggle off
        Mock.log = []
        w.setCategory("nature")
        check("category in url", cmds()[0].indexOf("category=nature") !== -1, cmds()[0])
        check("category persisted", svc.data["category"] === "nature")
        Mock.log = []
        w.setCategory("nature")
        check("category toggled off", cmds()[0].indexOf("category=") === -1, cmds()[0])
        check("category cleared in settings", svc.data["category"] === "")

        // 3. colour + type
        Mock.log = []
        w.setColor("blue")
        check("color in url", cmds()[0].indexOf("color=blue") !== -1, cmds()[0])
        Mock.log = []
        w.setType("mobile")
        check("type in url", cmds()[0].indexOf("type=mobile") !== -1, cmds()[0])
        w.setType("desktop")
        w.setColor("blue")

        // 4. load more dedupes identical batch
        w.reload()
        Mock.log = []
        w.loadMore()
        check("loadMore keeps count", w.photoCount === 2, w.photoCount)
        check("loadMore reports no-new", w.errorText.indexOf("No new wallpapers") === 0, w.errorText)

        // 5. apply chain
        w.reload()
        Mock.log = []
        w.applyByIndex(0)
        const c = cmds()
        sample.apply = Mock.log.map(x => x.slice())
        check("apply: 3 steps", c.length === 3, JSON.stringify(c))
        check("apply: mkdir", c[0] === "mkdir -p /tmp/ww-test-dl", c[0])
        check("apply: download target", c[1].indexOf("-o /tmp/ww-test-dl/wallwidgy-nature_001.png") !== -1, c[1])
        check("apply: download url", c[1].indexOf("--url " + imgBase + "/wallpapers/nature_001.png") !== -1, c[1])
        check("apply: dms set", c[2] === "dms ipc call wallpaper set /tmp/ww-test-dl/wallwidgy-nature_001.png", c[2])
        check("apply: cleared state", w.applying === false && w.pendingItem === null)
        check("apply: state saved", svc.runtimeState["currentWallpaper"] && svc.runtimeState["currentWallpaper"].id === "nature_001")
        check("apply: toast", ToastService.messages.some(m => m[1] === "Wallpaper applied"))

        // 6. failure paths release the busy flag and report
        Mock.failOn = "curl"
        Mock.log = []
        w.applyByIndex(1)
        check("download failure stops chain", cmds().length === 2, JSON.stringify(cmds()))
        check("download failure resets applying", w.applying === false)
        check("download failure message", w.errorText !== "", w.errorText)
        Mock.failOn = "dms ipc"
        w.errorText = ""
        w.applyByIndex(1)
        check("dms failure resets applying", w.applying === false)
        check("dms failure message", w.errorText !== "", w.errorText)
        Mock.failOn = ""

        // 7. surprise me: fetch one, then apply
        Mock.log = []
        w.surpriseMe()
        const s = cmds()
        check("surprise: count=1", s[0].indexOf("count=1") !== -1, s[0])
        check("surprise: then applies", s.length === 4 && s[3].indexOf("dms ipc call wallpaper set") === 0, JSON.stringify(s))
        check("surprise: not applying", w.applying === false)

        // 8. fetch failure surfaces a friendly error
        Mock.failOn = "/api/wallpapers"
        w.reload()
        check("fetch failure error", w.errorText !== "" && w.photoCount === 0, w.errorText)
        Mock.failOn = ""
        Mock.apiJson = '{"error":"Category \'x\' not found"}'
        w.reload()
        check("api error surfaced", w.errorText.indexOf("not found") !== -1, w.errorText)
        Mock.apiJson = JSON.stringify({ wallpapers: [imgBase + "/wallpapers/nature_001.png"], count: 1 })
        w.reload()
        check("recovers after error", w.photoCount === 1 && w.errorText === "", w.errorText)

        // 9. stale responses are dropped, current ones applied
        w.reload()
        const before = w.photoCount
        w.handleFetchDone(w.requestSerial - 1, false, 0, JSON.stringify({ wallpapers: [imgBase + "/wallpapers/stale_999.png"] }), "")
        check("stale response ignored", w.photoCount === before, w.photoCount)
        w.handleFetchDone(w.requestSerial, true, 0, JSON.stringify({ wallpapers: [imgBase + "/wallpapers/extra_003.png"] }), "")
        check("current response applied", w.photoCount === before + 1, w.photoCount)

        // 10. saved filters load whether pluginData is ready at completion or later
        check("saved filters at completion", wSaved.deviceType === "mobile" && wSaved.categoryFilter === "anime" && wSaved.colorFilter === "red",
              wSaved.deviceType + "/" + wSaved.categoryFilter + "/" + wSaved.colorFilter)
        check("defaults before data", wLate.deviceType === "desktop" && wLate.categoryFilter === "" && wLate.filtersLoaded === false)
        wLate.pluginData = ({ "type": "mobile", "category": "space" })
        check("late saved filters", wLate.deviceType === "mobile" && wLate.categoryFilter === "space",
              wLate.deviceType + "/" + wLate.categoryFilter)
        wLate.pluginData = ({ "type": "desktop", "category": "nature" })
        check("later changes do not clobber local state", wLate.deviceType === "mobile" && wLate.categoryFilter === "space")

        // 11. visual components instantiate
        check("bar pill", w.horizontalBarPill.createObject(host) !== null)
        check("vertical pill", w.verticalBarPill.createObject(host) !== null)
        const popout = w.popoutContent.createObject(host)
        check("popout", popout !== null)

        return failures
    }

    // A parent's Component.onCompleted fires before its children's, so wait until
    // every Wallwidgy instance below has completed before asserting anything.
    Component.onCompleted: Qt.callLater(() => {
        const failures = runAll()
        result = JSON.stringify({ "failures": failures, "sample": sample })
    })
}

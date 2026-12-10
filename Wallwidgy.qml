import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins
import qs.Modals.FileBrowser
import "lib/wallwidgy.js" as WW

PluginComponent {
    id: root

    // ---- settings (live, read from pluginData) ----
    readonly property string baseUrl: WW.normalizeBase(pluginData ? pluginData.baseUrl : "")
    readonly property int batchSize: WW.clampCount(pluginData && pluginData.batchSize !== undefined ? pluginData.batchSize : 10)
    readonly property string defaultDownloadDir: {
        if (SessionData.wallpaperCyclingFolderPath)
            return WW.normalizeDir(SessionData.wallpaperCyclingFolderPath)

        const current = String(SessionData.wallpaperPath || "").replace(/^file:\/\//, "")
        if (current && !current.startsWith("#") && current.lastIndexOf("/") > 0)
            return current.slice(0, current.lastIndexOf("/"))

        return Quickshell.env("HOME") + "/Pictures"
    }
    readonly property string downloadDir: {
        const configured = WW.normalizeDir(pluginData ? pluginData.downloadDir : "")
        return configured !== "" ? configured : defaultDownloadDir
    }

    // ---- filters (loaded from saved data on start, changed from the popout) ----
    property string deviceType: "desktop"
    property string categoryFilter: ""
    property string colorFilter: ""

    // ---- runtime state ----
    property bool loading: false
    property bool loadingMore: false
    property bool applying: false
    property string errorText: ""
    property int requestSerial: 0
    property var pendingItem: null
    property string pendingPath: ""
    property var activeFetch: null
    property bool filtersLoaded: false

    readonly property var colorSwatches: ({
        "black": "#111111", "white": "#f2f2f2", "gray": "#8a8a8a",
        "red": "#e53935", "orange": "#fb8c00", "yellow": "#fdd835",
        "green": "#43a047", "blue": "#1e88e5", "purple": "#8e24aa", "pink": "#ec407a"
    })

    ListModel {
        id: photoModel
    }

    readonly property int photoCount: photoModel.count

    function saveSetting(key, value) {
        if (pluginService)
            pluginService.savePluginData(pluginId, key, value)
    }

    function knownIds() {
        const ids = []
        for (let i = 0; i < photoModel.count; i++)
            ids.push(photoModel.get(i).wallpaperId)
        return ids
    }

    function currentFilters(count) {
        return {
            "type": deviceType,
            "category": categoryFilter,
            "color": colorFilter,
            "count": count
        }
    }

    // ---- filter actions ----
    function setType(value) {
        const next = WW.normalizeType(value)
        if (next === deviceType)
            return
        deviceType = next
        saveSetting("type", deviceType)
        reload()
    }

    // Clicking the active category or colour clears it.
    function setCategory(value) {
        categoryFilter = value === categoryFilter ? "" : value
        saveSetting("category", categoryFilter)
        reload()
    }

    function setColor(value) {
        colorFilter = value === colorFilter ? "" : value
        saveSetting("color", colorFilter)
        reload()
    }

    function setDownloadDir(value) {
        const path = WW.normalizeDir(value)
        if (!path)
            return
        saveSetting("downloadDir", path)
        ToastService.showInfo("Download folder updated")
    }

    // ---- fetching ----
    function curlArgs(url, outputPath) {
        const args = [
            "curl", "-fsSL",
            "--connect-timeout", "10",
            "--max-time", outputPath ? "120" : "30",
            "--retry", "3",
            "--retry-delay", "2",
            "--retry-all-errors",
            "--user-agent", "WallwidgyDMS/0.1.0"
        ]
        if (outputPath) {
            args.push("--remove-on-error")
            args.push("-o")
            args.push(outputPath)
        }
        args.push("--url")
        args.push(url)
        return args
    }

    function reload() {
        runFetch(false)
    }

    function loadMore() {
        if (loading || loadingMore || photoModel.count === 0)
            return
        runFetch(true)
    }

    function runFetch(appendMode) {
        const serial = ++requestSerial

        // Stop the superseded request. Its exit is ignored: handleFetchDone drops stale serials.
        if (activeFetch && activeFetch.running)
            activeFetch.running = false

        if (appendMode) {
            loadingMore = true
        } else {
            photoModel.clear()
            loading = true
            loadingMore = false
        }
        errorText = ""

        activeFetch = fetchComponent.createObject(root, {
            "serial": serial,
            "append": appendMode,
            "command": curlArgs(WW.buildUrl(baseUrl, currentFilters(batchSize)), "")
        })
        activeFetch.running = true
    }

    function handleFetchDone(serial, appendMode, code, out, err) {
        // A newer request supersedes this one completely.
        if (serial !== requestSerial)
            return

        loading = false
        loadingMore = false

        if (code !== 0) {
            errorText = WW.friendlyError(err || out, "Wallwidgy request failed.")
            return
        }

        const result = WW.parseResponse(out, baseUrl)
        if (!result.ok) {
            errorText = result.error
            return
        }

        const fresh = WW.dedupe(knownIds(), result.items)
        for (let i = 0; i < fresh.length; i++)
            photoModel.append(fresh[i])

        if (fresh.length === 0 && photoModel.count === 0)
            errorText = "No wallpapers matched these filters."
        else if (fresh.length === 0 && appendMode)
            errorText = "No new wallpapers in that batch. Try again."
    }

    // ---- apply ----
    function applyItem(item) {
        if (!item || !item.imageUrl || applying)
            return

        const dir = downloadDir
        if (!dir) {
            failApply("Choose a download folder first.")
            return
        }

        pendingItem = item
        pendingPath = WW.localPath(dir, item)
        applying = true
        errorText = ""

        mkdirProcess.command = ["mkdir", "-p", dir]
        mkdirProcess.running = true
    }

    function applyByIndex(index) {
        if (index < 0 || index >= photoModel.count)
            return
        const row = photoModel.get(index)
        applyItem({
            "wallpaperId": row.wallpaperId,
            "imageUrl": row.imageUrl,
            "extension": row.extension
        })
    }

    function surpriseMe() {
        if (applying || randomProcess.running)
            return
        errorText = ""
        applying = true
        randomProcess.command = curlArgs(WW.buildUrl(baseUrl, currentFilters(1)), "")
        randomProcess.running = true
    }

    function failApply(message) {
        applying = false
        pendingItem = null
        pendingPath = ""
        errorText = message
        ToastService.showError(message)
    }

    // pluginData can be filled in after this component completes, so load the saved
    // filters whichever happens first, and only once.
    function loadSavedFilters() {
        if (filtersLoaded || !pluginData || Object.keys(pluginData).length === 0)
            return
        deviceType = WW.normalizeType(pluginData.type)
        categoryFilter = pluginData.category ? String(pluginData.category) : ""
        colorFilter = pluginData.color ? String(pluginData.color) : ""
        filtersLoaded = true
    }

    onPluginDataChanged: loadSavedFilters()
    Component.onCompleted: loadSavedFilters()

    FileBrowserModal {
        id: downloadFolderBrowser
        browserTitle: "Choose wallpaper download folder"
        browserIcon: "folder"
        browserType: "wallpaper"
        folderMode: true
        showHiddenFiles: true
        allowStacking: true
        onFileSelected: path => {
            root.setDownloadDir(path)
            close()
        }
    }

    // One Process per request, so a late exit from a stopped request can never be
    // mistaken for the current one.
    Component {
        id: fetchComponent

        Process {
            id: fetchProc
            property int serial: 0
            property bool append: false
            command: []

            stdout: StdioCollector {
                id: fetchOut
                waitForEnd: true
            }

            stderr: StdioCollector {
                id: fetchErr
                waitForEnd: true
            }

            onExited: function(code) {
                root.handleFetchDone(serial, append, code, fetchOut.text, fetchErr.text)
                fetchProc.destroy()
            }
        }
    }

    Process {
        id: randomProcess
        command: []

        stdout: StdioCollector {
            id: randomOut
            waitForEnd: true
        }

        stderr: StdioCollector {
            id: randomErr
            waitForEnd: true
        }

        onExited: function(code) {
            if (code !== 0) {
                root.failApply(WW.friendlyError(randomErr.text || randomOut.text, "Could not fetch a random wallpaper."))
                return
            }

            const result = WW.parseResponse(randomOut.text, root.baseUrl)
            if (!result.ok || result.items.length === 0) {
                root.failApply(result.ok ? "No wallpaper matched these filters." : result.error)
                return
            }

            // applyItem refuses while `applying`, so release the flag first.
            root.applying = false
            root.applyItem(result.items[0])
        }
    }

    Process {
        id: mkdirProcess
        command: []

        onExited: function(code) {
            if (code !== 0) {
                root.failApply("Could not create the wallpaper folder.")
                return
            }

            downloadProcess.command = root.curlArgs(root.pendingItem.imageUrl, root.pendingPath)
            downloadProcess.running = true
        }
    }

    Process {
        id: downloadProcess
        command: []

        stderr: StdioCollector {
            id: downloadErr
            waitForEnd: true
        }

        onExited: function(code) {
            if (code !== 0) {
                root.failApply(WW.friendlyError(downloadErr.text, "Wallpaper download failed."))
                return
            }

            setWallpaperProcess.command = ["dms", "ipc", "call", "wallpaper", "set", root.pendingPath]
            setWallpaperProcess.running = true
        }
    }

    Process {
        id: setWallpaperProcess
        command: []

        stderr: StdioCollector {
            id: setWallpaperErr
            waitForEnd: true
        }

        onExited: function(code) {
            if (code !== 0) {
                root.failApply(WW.friendlyError(setWallpaperErr.text, "DMS could not set the wallpaper."))
                return
            }

            if (pluginService && root.pendingItem) {
                pluginService.savePluginState(pluginId, "currentWallpaper", {
                    "id": root.pendingItem.wallpaperId,
                    "path": root.pendingPath,
                    "source": root.pendingItem.imageUrl
                })
            }

            ToastService.showInfo("Wallpaper applied")
            root.applying = false
            root.pendingItem = null
            root.pendingPath = ""
        }
    }

    // ---- bar ----
    horizontalBarPill: Component {
        DankIcon {
            name: root.applying ? "downloading" : "wallpaper"
            size: Theme.iconSize - 4
            color: root.applying ? Theme.primary : Theme.surfaceText
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    verticalBarPill: Component {
        DankIcon {
            name: root.applying ? "downloading" : "wallpaper"
            size: Theme.iconSize - 4
            color: root.applying ? Theme.primary : Theme.surfaceText
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }

    // ---- popout ----
    popoutWidth: 920
    popoutHeight: 700

    popoutContent: Component {
        PopoutComponent {
            id: popout

            headerText: "Wallwidgy"
            detailsText: root.applying ? "Downloading and applying wallpaper…" : ""
            showCloseButton: true

            // Load lazily the first time the popout opens, not at shell start.
            Component.onCompleted: {
                if (photoModel.count === 0 && !root.loading)
                    root.reload()
            }

            Column {
                width: parent.width
                spacing: Theme.spacingM

                // device type + actions
                Item {
                    width: parent.width
                    height: 34

                    Row {
                        spacing: Theme.spacingS

                        Repeater {
                            model: WW.TYPES

                            delegate: Rectangle {
                                required property string modelData

                                width: typeText.implicitWidth + Theme.spacingM * 2
                                height: 34
                                radius: 17
                                color: root.deviceType === modelData ? Theme.primary : (typeArea.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)

                                StyledText {
                                    id: typeText
                                    anchors.centerIn: parent
                                    text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                                    color: root.deviceType === modelData ? Theme.onPrimary : Theme.surfaceText
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: typeArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setType(modelData)
                                }
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: Theme.spacingS

                        Rectangle {
                            width: shuffleLabel.implicitWidth + Theme.spacingM * 2 + 22
                            height: 34
                            radius: Theme.cornerRadius
                            color: shuffleArea.containsMouse ? Theme.primary : Theme.surfaceContainerHighest
                            opacity: root.loading ? 0.55 : 1.0

                            Row {
                                anchors.centerIn: parent
                                spacing: Theme.spacingXS

                                DankIcon {
                                    name: "refresh"
                                    size: 17
                                    color: shuffleArea.containsMouse ? Theme.onPrimary : Theme.surfaceText
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                StyledText {
                                    id: shuffleLabel
                                    text: "Shuffle"
                                    color: shuffleArea.containsMouse ? Theme.onPrimary : Theme.surfaceText
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: shuffleArea
                                anchors.fill: parent
                                enabled: !root.loading
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.reload()
                            }
                        }

                        Rectangle {
                            width: surpriseLabel.implicitWidth + Theme.spacingM * 2 + 22
                            height: 34
                            radius: Theme.cornerRadius
                            color: root.applying ? Theme.surfaceContainerHigh : (surpriseArea.containsMouse ? Theme.primary : Theme.surfaceContainerHighest)
                            opacity: root.applying ? 0.55 : 1.0

                            Row {
                                anchors.centerIn: parent
                                spacing: Theme.spacingXS

                                DankIcon {
                                    name: "shuffle"
                                    size: 17
                                    color: surpriseArea.containsMouse && !root.applying ? Theme.onPrimary : Theme.surfaceText
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                StyledText {
                                    id: surpriseLabel
                                    text: "Surprise me"
                                    color: surpriseArea.containsMouse && !root.applying ? Theme.onPrimary : Theme.surfaceText
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: surpriseArea
                                anchors.fill: parent
                                enabled: !root.applying
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.surpriseMe()
                            }
                        }
                    }
                }

                // categories
                Flickable {
                    width: parent.width
                    height: 38
                    contentWidth: categoryRow.implicitWidth
                    clip: true
                    flickableDirection: Flickable.HorizontalFlick

                    Row {
                        id: categoryRow
                        spacing: Theme.spacingS

                        Rectangle {
                            width: allText.implicitWidth + Theme.spacingM * 2
                            height: 34
                            radius: 17
                            color: root.categoryFilter === "" ? Theme.primary : (allArea.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)

                            StyledText {
                                id: allText
                                anchors.centerIn: parent
                                text: "All"
                                color: root.categoryFilter === "" ? Theme.onPrimary : Theme.surfaceText
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            MouseArea {
                                id: allArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.categoryFilter !== "") root.setCategory(root.categoryFilter)
                            }
                        }

                        Repeater {
                            model: WW.CATEGORIES

                            delegate: Rectangle {
                                required property string modelData

                                width: catText.implicitWidth + Theme.spacingM * 2
                                height: 34
                                radius: 17
                                color: root.categoryFilter === modelData ? Theme.primary : (catArea.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)

                                StyledText {
                                    id: catText
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: root.categoryFilter === modelData ? Theme.onPrimary : Theme.surfaceText
                                    font.pixelSize: Theme.fontSizeSmall
                                }

                                MouseArea {
                                    id: catArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setCategory(modelData)
                                }
                            }
                        }
                    }
                }

                // colours
                Flickable {
                    width: parent.width
                    height: 38
                    contentWidth: colorRow.implicitWidth
                    clip: true
                    flickableDirection: Flickable.HorizontalFlick

                    Row {
                        id: colorRow
                        spacing: Theme.spacingS

                        Repeater {
                            model: WW.COLORS

                            delegate: Rectangle {
                                required property string modelData

                                width: 34
                                height: 34
                                radius: 17
                                color: root.colorSwatches[modelData]
                                border.width: root.colorFilter === modelData ? 3 : (colorArea.containsMouse ? 2 : 1)
                                border.color: root.colorFilter === modelData ? Theme.primary : Theme.outline

                                DankIcon {
                                    anchors.centerIn: parent
                                    visible: root.colorFilter === modelData
                                    name: "check"
                                    size: 18
                                    color: (modelData === "white" || modelData === "yellow") ? "#111111" : "#ffffff"
                                }

                                MouseArea {
                                    id: colorArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setColor(modelData)
                                }
                            }
                        }
                    }
                }

                // download folder
                Rectangle {
                    width: parent.width
                    height: 46
                    radius: Theme.cornerRadius
                    color: Theme.surfaceContainerHigh

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.spacingM
                        anchors.rightMargin: Theme.spacingS
                        spacing: Theme.spacingS

                        DankIcon {
                            name: "folder"
                            size: 18
                            color: Theme.surfaceVariantText
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            width: parent.width - chooseFolderButton.width - Theme.spacingS * 2 - 18
                            spacing: 1
                            anchors.verticalCenter: parent.verticalCenter

                            StyledText {
                                text: "Download folder"
                                color: Theme.surfaceText
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }

                            StyledText {
                                width: parent.width
                                text: root.downloadDir
                                color: Theme.surfaceVariantText
                                font.pixelSize: Theme.fontSizeSmall
                                elide: Text.ElideMiddle
                            }
                        }

                        Rectangle {
                            id: chooseFolderButton
                            width: 96
                            height: 34
                            anchors.verticalCenter: parent.verticalCenter
                            radius: Theme.cornerRadius
                            color: chooseFolderArea.containsMouse ? Theme.primary : Theme.surfaceContainerHighest

                            StyledText {
                                anchors.centerIn: parent
                                text: "Change"
                                color: chooseFolderArea.containsMouse ? Theme.onPrimary : Theme.surfaceText
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: chooseFolderArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: downloadFolderBrowser.open()
                            }
                        }
                    }
                }

                // grid
                Rectangle {
                    width: parent.width
                    height: 330
                    radius: Theme.cornerRadius
                    color: Theme.surfaceContainer
                    clip: true

                    GridView {
                        id: grid
                        anchors.fill: parent
                        anchors.margins: Theme.spacingXS
                        clip: true
                        model: photoModel

                        readonly property int columns: root.deviceType === "mobile" ? 6 : 4
                        cellWidth: Math.floor(width / columns)
                        cellHeight: Math.round(cellWidth * (root.deviceType === "mobile" ? 1.7 : 0.62))

                        delegate: Item {
                            id: card
                            required property int index
                            required property string wallpaperId
                            required property string imageUrl
                            required property string extension
                            required property string label

                            width: grid.cellWidth
                            height: grid.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 5
                                radius: Theme.cornerRadius
                                color: Theme.surfaceContainerHigh
                                clip: true
                                border.width: cardArea.containsMouse ? 2 : 0
                                border.color: Theme.primary

                                Image {
                                    anchors.fill: parent
                                    source: card.imageUrl
                                    asynchronous: true
                                    cache: true
                                    fillMode: Image.PreserveAspectCrop
                                    // Wallwidgy has no thumbnails: decode the full file at a reduced size.
                                    sourceSize.width: 420
                                    opacity: status === Image.Ready ? 1.0 : 0.0

                                    Behavior on opacity {
                                        NumberAnimation { duration: 140 }
                                    }
                                }

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: applyText.implicitWidth + Theme.spacingM * 2
                                    height: 34
                                    radius: 17
                                    color: Theme.primary
                                    visible: cardArea.containsMouse && !root.applying

                                    StyledText {
                                        id: applyText
                                        anchors.centerIn: parent
                                        text: "Apply"
                                        color: Theme.onPrimary
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.weight: Font.Medium
                                    }
                                }

                                MouseArea {
                                    id: cardArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !root.applying
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.applyByIndex(card.index)
                                }
                            }
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: Theme.spacingS
                        visible: root.loading && photoModel.count === 0

                        DankIcon {
                            name: "progress_activity"
                            size: 32
                            color: Theme.primary
                            anchors.horizontalCenter: parent.horizontalCenter

                            RotationAnimation on rotation {
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                                running: parent.visible
                            }
                        }

                        StyledText {
                            text: "Loading wallpapers…"
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeMedium
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - Theme.spacingXL * 2
                        visible: !root.loading && photoModel.count === 0 && root.errorText !== ""
                        spacing: Theme.spacingM

                        StyledText {
                            width: parent.width
                            text: root.errorText
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeMedium
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                        }

                        Rectangle {
                            width: 100
                            height: 36
                            anchors.horizontalCenter: parent.horizontalCenter
                            radius: Theme.cornerRadius
                            color: retryArea.containsMouse ? Theme.primary : Theme.surfaceContainerHighest

                            StyledText {
                                anchors.centerIn: parent
                                text: "Retry"
                                color: retryArea.containsMouse ? Theme.onPrimary : Theme.surfaceText
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: retryArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.reload()
                            }
                        }
                    }
                }

                // footer
                Row {
                    width: parent.width
                    spacing: Theme.spacingS

                    StyledText {
                        width: parent.width - loadMoreButton.width - Theme.spacingS
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.errorText !== "" && photoModel.count > 0
                            ? root.errorText
                            : (photoModel.count > 0 ? photoModel.count + " loaded" : "")
                        color: root.errorText !== "" ? Theme.error : Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        id: loadMoreButton
                        width: 110
                        height: 36
                        radius: Theme.cornerRadius
                        color: loadMoreArea.containsMouse && !root.loadingMore ? Theme.primary : Theme.surfaceContainerHigh
                        opacity: (photoModel.count > 0 && !root.loading) ? 1.0 : 0.45

                        StyledText {
                            anchors.centerIn: parent
                            text: root.loadingMore ? "Loading…" : "More"
                            color: loadMoreArea.containsMouse && !root.loadingMore ? Theme.onPrimary : Theme.surfaceText
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: loadMoreArea
                            anchors.fill: parent
                            enabled: photoModel.count > 0 && !root.loading && !root.loadingMore
                            hoverEnabled: enabled
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.loadMore()
                        }
                    }
                }
            }
        }
    }
}

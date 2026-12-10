import QtQuick
import qs.Common
import qs.Modules.Plugins
import qs.Widgets

PluginSettings {
    id: root
    pluginId: "wallwidgy"

    StringSetting {
        settingKey: "baseUrl"
        label: "Wallwidgy URL"
        description: "Deployment to query. Only change this if you self-host Wallwidgy."
        placeholder: "https://wallwidgy.app"
        defaultValue: "https://wallwidgy.app"
    }

    StringSetting {
        settingKey: "downloadDir"
        label: "Download folder"
        description: "Where applied wallpapers are saved. Empty uses your DMS wallpaper folder."
        placeholder: "~/Pictures"
        defaultValue: ""
    }

    SelectionSetting {
        settingKey: "type"
        label: "Device type on startup"
        description: "Desktop returns landscape wallpapers, mobile returns portrait ones."
        options: [
            {label: "Desktop", value: "desktop"},
            {label: "Mobile", value: "mobile"}
        ]
        defaultValue: "desktop"
    }

    SliderSetting {
        settingKey: "batchSize"
        label: "Wallpapers per fetch"
        description: "The Wallwidgy API returns at most 10 per request."
        defaultValue: 10
        minimum: 1
        maximum: 10
    }
}

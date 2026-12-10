pragma Singleton
import QtQuick

QtObject {
    readonly property int spacingXS: 4
    readonly property int spacingS: 8
    readonly property int spacingM: 12
    readonly property int spacingXL: 32
    readonly property int iconSize: 24
    readonly property int cornerRadius: 12
    readonly property int fontSizeSmall: 12
    readonly property int fontSizeMedium: 14
    readonly property color primary: "#6750a4"
    // Declared bare, as in real DMS: a property named "on<Upper>" cannot take an initialiser.
    property color onPrimary
    Component.onCompleted: onPrimary = "#ffffff"
    readonly property color surfaceText: "#e6e0e9"
    readonly property color surfaceVariantText: "#cac4d0"
    readonly property color surfaceContainer: "#211f26"
    readonly property color surfaceContainerHigh: "#2b2930"
    readonly property color surfaceContainerHighest: "#36343b"
    readonly property color outline: "#938f99"
    readonly property color error: "#f2b8b5"
}

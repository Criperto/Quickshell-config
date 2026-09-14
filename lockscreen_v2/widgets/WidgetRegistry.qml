pragma Singleton
import QtQuick

QtObject {
    id: registry

    // Mapeo extensible de tipos de widget a categorías de renderizado
    readonly property var typeCategories: ({
        "clock": "clock",
        "date": "clock",
        "custom_text": "clock",
        "shape": "shape",
        "battery": "battery",
        "media": "media",
        "wallpaper_mask": "wallpaper_mask"
    })

    function getCategory(type) {
        return typeCategories[type] || "clock"
    }

    function isShape(type) {
        return type === "shape"
    }

    function isTextBased(type) {
        return type === "clock" || type === "date" || type === "custom_text"
    }

    function isGroup(type) {
        return type === "group"
    }

    function isBattery(type) {
        return type === "battery"
    }

    function isMedia(type) {
        return type === "media"
    }

    function isWallpaperMask(type) {
        return type === "wallpaper_mask"
    }

    function getDefaultDimensions(type) {
        if (type === "date") return { width: 340, height: 60 }
        if (type === "custom_text") return { width: 280, height: 50 }
        if (type === "shape") return { width: 240, height: 160 }
        if (type === "battery") return { width: 190, height: 64 }
        if (type === "media") return { width: 380, height: 130 }
        if (type === "wallpaper_mask") return { width: 360, height: 200 }
        return { width: 320, height: 130 }
    }
}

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
        "wallpaper_mask": "wallpaper_mask",
        "password_input": "password_input",
        "password_submit": "password_submit",
        "auth_feedback": "clock",
        "power_shutdown": "power_button",
        "power_reboot": "power_button",
        "power_suspend": "power_button",
        "power_logout": "power_button",
        "power_button": "power_button"
    })

    function getCategory(type) {
        return typeCategories[type] || "clock"
    }

    function isShape(type) {
        return type === "shape"
    }

    function isTextBased(type) {
        return type === "clock" || type === "date" || type === "custom_text" || type === "password_input" || type === "auth_feedback"
    }

    function isPasswordInput(type) {
        return type === "password_input"
    }

    function isPasswordSubmit(type) {
        return type === "password_submit"
    }

    function isAuthFeedback(type) {
        return type === "auth_feedback"
    }

    function isPowerButton(type) {
        return type === "power_shutdown" || type === "power_reboot" || type === "power_suspend" || type === "power_logout" || type === "power_button"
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
        if (type === "auth_feedback") return { width: 320, height: 40 }
        if (type === "shape") return { width: 240, height: 160 }
        if (type === "battery") return { width: 190, height: 64 }
        if (type === "media") return { width: 380, height: 130 }
        if (type === "wallpaper_mask") return { width: 360, height: 200 }
        if (type === "password_input") return { width: 280, height: 44 }
        if (type === "password_submit" || isPowerButton(type)) return { width: 44, height: 44 }
        return { width: 320, height: 130 }
    }
}

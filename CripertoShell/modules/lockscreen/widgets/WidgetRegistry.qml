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
        "media_art": "shape",
        "media_title": "clock",
        "media_artist": "clock",
        "media_position": "clock",
        "media_duration": "clock",
        "media_prev": "media_button",
        "media_play_pause": "media_button",
        "media_next": "media_button",
        "media_shuffle": "media_button",
        "media_loop": "media_button",
        "media_button": "media_button",
        "power_shutdown": "power_button",
        "power_reboot": "power_button",
        "power_suspend": "power_button",
        "power_logout": "power_button",
        "power_button": "power_button",
        "weather_temp": "clock",
        "weather_icon": "weather_icon"
    })

    function getCategory(type) {
        return typeCategories[type] || "clock"
    }

    function isShape(type) {
        return type === "shape"
    }

    function isTextBased(type) {
        return type === "clock" || type === "date" || type === "custom_text" || type === "password_input" || type === "auth_feedback" || type === "media_title" || type === "media_artist" || type === "media_position" || type === "media_duration" || type === "weather_temp"
    }

    function isMediaArt(type) {
        return type === "media_art"
    }

    function isMediaButton(type) {
        return type === "media_prev" || type === "media_play_pause" || type === "media_next" || type === "media_shuffle" || type === "media_loop" || type === "media_button"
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

    function isWeatherIcon(type) {
        return type === "weather_icon"
    }

    function getDefaultDimensions(type) {
        if (type === "date") return { width: 280, height: 40 }
        if (type === "custom_text") return { width: 280, height: 50 }
        if (type === "weather_temp") return { width: 80, height: 40 }
        if (type === "weather_icon") return { width: 36, height: 36 }
        if (type === "auth_feedback") return { width: 320, height: 40 }
        if (type === "media_art") return { width: 160, height: 160 }
        if (type === "media_title") return { width: 260, height: 32 }
        if (type === "media_artist") return { width: 220, height: 26 }
        if (type === "media_position" || type === "media_duration") return { width: 60, height: 24 }
        if (isMediaButton(type)) return { width: 44, height: 44 }
        if (type === "shape") return { width: 240, height: 160 }
        if (type === "battery") return { width: 190, height: 64 }
        if (type === "media") return { width: 380, height: 130 }
        if (type === "wallpaper_mask") return { width: 360, height: 200 }
        if (type === "password_input") return { width: 280, height: 44 }
        if (type === "password_submit" || isPowerButton(type)) return { width: 44, height: 44 }
        return { width: 320, height: 130 }
    }

    function getVisualGraphicDimensions(obj) {
        if (!obj) return { width: 100, height: 100 }
        var bw = (obj.activeContentWidth > 0 ? obj.activeContentWidth : (obj.baseWidth || 200))
        var bh = (obj.activeContentHeight > 0 ? obj.activeContentHeight : (obj.baseHeight || 100))
        var sx = (obj.scaleX || 1.0) * (obj.uniformScale || 1.0)
        var sy = (obj.scaleY || 1.0) * (obj.uniformScale || 1.0)
        var w = Math.max(10, bw * sx)
        var h = Math.max(10, bh * sy)

        if (isMediaButton(obj.type)) {
            var side = Math.max(12, Math.round(Math.min(w, h) * 0.55))
            return { width: side, height: side }
        }
        if (isPowerButton(obj.type) || isPasswordSubmit(obj.type) || isWeatherIcon(obj.type)) {
            var side = Math.max(12, Math.round(Math.min(w, h)))
            return { width: side, height: side }
        }
        return { width: w, height: h }
    }
}

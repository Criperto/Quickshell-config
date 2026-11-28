// I18n.qml — Sistema de internacionalización.
//
// Carga catálogos JSON desde languages/<lang>/<categoría>.json en RAM.
// Cascada de fallback: idioma activo → en → key cruda (visible para detectar huecos).
// Hot-reload: editar cualquier .json o cambiar config/i18n.conf rebindea toda la UI.
//
// Cada proceso `qs -p` instancia su propio singleton (no IPC). La sincronización
// del cambio de idioma entre procesos es orgánica vía FileView.watchChanges
// sobre config/i18n.conf.

pragma Singleton
import Quickshell
import CripertoShell 1.0
import QtQuick
import Quickshell.Io

Singleton {
    id: root

    // Ruta absoluta — no usar Quickshell.shellDir (devuelve dir del entrypoint
    // en cada `qs -p`).
    readonly property string shellRoot: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell"
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell"
    readonly property string langDir: shellRoot + "/languages"

    property string currentLanguage: "es_ar"
    readonly property bool _needFallback: root.currentLanguage !== "en"

    onCurrentLanguageChanged: {
        if (currentLanguage === "en") {
            _fCommon = ({})
            _fBar = ({})
            _fApplets = ({})
            _fConfig = ({})
            _fLockscreen = ({})
            _fOsd = ({})
            _fOverview = ({})
            _fLauncher = ({})
            _fGameoverlay = ({})
            _fWallpaper = ({})
            _fEmoji = ({})
            _fDesigns = ({})
            _fWlogout = ({})
            _fWallpaperSearcher = ({})
            _fWelcome = ({})
            _fWeather = ({})
        }
    }

    // Properties pobladas por onLoaded de cada FileView (set explícito en lugar
    // de binding sobre text() porque QML no rastrea funciones).
    property var _aCommon:      ({})
    property var _aBar:         ({})
    property var _aApplets:     ({})
    property var _aConfig:      ({})
    property var _aLockscreen:  ({})
    property var _aOsd:         ({})
    property var _aOverview:    ({})
    property var _aLauncher:    ({})
    property var _aGameoverlay: ({})
    property var _aWallpaper:          ({})
    property var _aEmoji:              ({})
    property var _aDesigns:            ({})
    property var _aWlogout:            ({})
    property var _aWallpaperSearcher:   ({})
    property var _aWelcome:            ({})
    property var _aWeather:            ({})

    property var _fCommon:             ({})
    property var _fBar:                ({})
    property var _fApplets:            ({})
    property var _fConfig:             ({})
    property var _fLockscreen:         ({})
    property var _fOsd:                ({})
    property var _fOverview:           ({})
    property var _fLauncher:           ({})
    property var _fGameoverlay:        ({})
    property var _fWallpaper:          ({})
    property var _fEmoji:              ({})
    property var _fDesigns:            ({})
    property var _fWlogout:            ({})
    property var _fWallpaperSearcher:  ({})
    property var _fWelcome:            ({})
    property var _fWeather:            ({})

    property var availableLanguages: []
    property bool _emojiLoaded: false

    function ensureEmojiLoaded() {
        if (!root._emojiLoaded) {
            root._emojiLoaded = true
        }
    }

    function unloadEmojiData() {
        root._emojiLoaded = false
        root._aEmoji = ({})
        root._fEmoji = ({})
    }

    function _parse(raw) {
        if (!raw) return ({})
        try { return JSON.parse(raw) } catch (e) { return ({}) }
    }

    // Catálogos agregados (bindings sobre properties → reactivos)
    readonly property var strings: ({
        common:             _aCommon,
        bar:                _aBar,
        applets:            _aApplets,
        config:             _aConfig,
        lockscreen:         _aLockscreen,
        osd:                _aOsd,
        overview:           _aOverview,
        launcher:           _aLauncher,
        gameoverlay:        _aGameoverlay,
        wallpaper:          _aWallpaper,
        emoji:              _aEmoji,
        designs:            _aDesigns,
        wlogout:            _aWlogout,
        wallpaper_searcher: _aWallpaperSearcher,
        anime:              _aWallpaperSearcher,
        welcome:            _aWelcome,
        weather:            _aWeather
    })

    readonly property var stringsFallback: root._needFallback ? ({
        common:             _fCommon,
        bar:                _fBar,
        applets:            _fApplets,
        config:             _fConfig,
        lockscreen:         _fLockscreen,
        osd:                _fOsd,
        overview:           _fOverview,
        launcher:           _fLauncher,
        gameoverlay:        _fGameoverlay,
        wallpaper:          _fWallpaper,
        emoji:              _fEmoji,
        designs:            _fDesigns,
        wlogout:            _fWlogout,
        wallpaper_searcher: _fWallpaperSearcher,
        anime:              _fWallpaperSearcher,
        welcome:            _fWelcome,
        weather:            _fWeather
    }) : strings

    function _lookupAny(tree, parts) {
        let cur = tree
        for (let i = 0; i < parts.length; i++) {
            if (cur == null || typeof cur !== "object") return undefined
            cur = cur[parts[i]]
        }
        return cur
    }

    // Traducción con cascada lang → en → fallback → key. Devuelve siempre string.
    function t(path, fallback) {
        if (path && path.indexOf("emoji.") === 0 && !root._emojiLoaded) {
            Qt.callLater(root.ensureEmojiLoaded)
        }
        const parts = path.split(".")
        const v1 = _lookupAny(strings, parts)
        if (typeof v1 === "string") return v1
        if (root._needFallback) {
            const v2 = _lookupAny(stringsFallback, parts)
            if (typeof v2 === "string") return v2
        }
        return (fallback !== undefined) ? fallback : path
    }

    // Variante para arrays (días, meses, etc). Devuelve array o fallback.
    function tArr(path, fallback) {
        if (path && path.indexOf("emoji.") === 0 && !root._emojiLoaded) {
            Qt.callLater(root.ensureEmojiLoaded)
        }
        const parts = path.split(".")
        const v1 = _lookupAny(strings, parts)
        if (Array.isArray(v1)) return v1
        if (root._needFallback) {
            const v2 = _lookupAny(stringsFallback, parts)
            if (Array.isArray(v2)) return v2
        }
        return (fallback !== undefined) ? fallback : []
    }

    function setLanguage(lang) {
        if (!lang || lang === currentLanguage) return
        currentLanguage = lang
        cfgFile.setText("language=" + lang + "\n")
    }

    // FileViews

    FileView {
        id: cfgFile
        path: root.configDir + "/i18n.conf"
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = text().match(/language\s*=\s*(\w+)/)
            if (m && m[1] !== root.currentLanguage) root.currentLanguage = m[1]
        }
        onLoadFailed: {
            cfgFile.setText("language=" + root.currentLanguage + "\n")
        }
    }

    FileView {
        id: metaFile
        path: root.langDir + "/meta.json"
        watchChanges: false
        onLoaded: root.availableLanguages = (root._parse(text()).languages) || []
    }

    // Idioma activo
    FileView { path: root.langDir + "/" + root.currentLanguage + "/common.json";             watchChanges: false; onLoaded: root._aCommon             = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/bar.json";                watchChanges: false; onLoaded: root._aBar                = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/applets.json";            watchChanges: false; onLoaded: root._aApplets            = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/config.json";             watchChanges: false; onLoaded: root._aConfig             = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/lockscreen.json";         watchChanges: false; onLoaded: root._aLockscreen         = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/osd.json";                watchChanges: false; onLoaded: root._aOsd                = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/overview.json";           watchChanges: false; onLoaded: root._aOverview           = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/launcher.json";           watchChanges: false; onLoaded: root._aLauncher           = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/gameoverlay.json";        watchChanges: false; onLoaded: root._aGameoverlay        = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/wallpaper.json";          watchChanges: false; onLoaded: root._aWallpaper          = root._parse(text()) }
    FileView { path: root._emojiLoaded ? (root.langDir + "/" + root.currentLanguage + "/emoji.json") : ""; preload: root._emojiLoaded; watchChanges: false; printErrors: false; onLoaded: if (root._emojiLoaded) root._aEmoji = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/designs.json";            watchChanges: false; onLoaded: root._aDesigns            = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/wlogout.json";            watchChanges: false; onLoaded: root._aWlogout            = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/wallpaper_searcher.json"; watchChanges: false; onLoaded: root._aWallpaperSearcher  = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/welcome.json";            watchChanges: false; onLoaded: root._aWelcome            = root._parse(text()) }
    FileView { path: root.langDir + "/" + root.currentLanguage + "/weather.json";            watchChanges: false; onLoaded: root._aWeather            = root._parse(text()) }

    // Fallback fijo (en) — omitido cuando currentLanguage === "en"
    FileView { path: root._needFallback ? (root.langDir + "/en/common.json") : "";             preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fCommon             = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/bar.json") : "";                preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fBar                = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/applets.json") : "";            preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fApplets            = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/config.json") : "";             preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fConfig             = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/lockscreen.json") : "";         preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fLockscreen         = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/osd.json") : "";                preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fOsd                = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/overview.json") : "";           preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fOverview           = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/launcher.json") : "";           preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fLauncher           = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/gameoverlay.json") : "";        preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fGameoverlay        = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/wallpaper.json") : "";          preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fWallpaper          = root._parse(text()) }
    FileView { path: (root._emojiLoaded && root._needFallback) ? (root.langDir + "/en/emoji.json") : ""; preload: root._emojiLoaded && root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._emojiLoaded && root._needFallback) root._fEmoji = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/designs.json") : "";            preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fDesigns            = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/wlogout.json") : "";            preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fWlogout            = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/wallpaper_searcher.json") : ""; preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fWallpaperSearcher  = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/welcome.json") : "";            preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fWelcome            = root._parse(text()) }
    FileView { path: root._needFallback ? (root.langDir + "/en/weather.json") : "";            preload: root._needFallback; watchChanges: false; printErrors: false; onLoaded: if (root._needFallback) root._fWeather            = root._parse(text()) }
}

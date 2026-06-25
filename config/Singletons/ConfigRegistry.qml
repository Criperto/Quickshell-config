// ConfigRegistry.qml — agregador de módulos de configuración.
// Concentra refs a los singletons feature y expone la jerarquía
// categoría → módulo para alimentar el sidebar de la Config App.
// Cada módulo expone su propio `schema` (declarado en el singleton)
// y sus properties. set/getValue trabajan directo sobre las properties
// del singleton → onXChanged → saveConfig() → .conf escrito → hot-reload
// del resto de consumidores via FileView.watchChanges.

import "../.."
import "."
import QtQuick
import Quickshell
pragma Singleton

QtObject {
    // ── Búsqueda + acceso a properties del singleton ────────────────────

    id: root

    // ── Categorías → módulos ─────────────────────────────────────────────
    readonly property var categories: {
        var base = [{
            "id": "connectivity",
            "title": I18n.t("config.categories.connectivity"),
            "icon": "devices.svg",
            "modules": [{
                "id": "wifi",
                "title": I18n.t("config.modules.wifi"),
                "view": "WifiManager"
            }, {
                "id": "bluetooth",
                "title": I18n.t("config.modules.bluetooth"),
                "view": "BluetoothManager"
            }]
        }, {
            "id": "system",
            "title": I18n.t("config.categories.system"),
            "icon": "settings.svg",
            "modules": [{
                "id": "audio",
                "title": I18n.t("config.modules.audio"),
                "view": "AudioManager"
            }, {
                "id": "datetime",
                "title": I18n.t("config.modules.datetime"),
                "view": "DateTimeManager"
            }, {
                "id": "displays",
                "title": I18n.t("config.modules.displays"),
                "view": "DisplaysManager"
            }, {
                "id": "energy",
                "title": I18n.t("config.modules.energy"),
                "view": "EnergyManager"
            }, {
                "id": "language",
                "title": I18n.t("config.modules.language"),
                "view": "LanguageManager"
            }, {
                "id": "recording",
                "title": I18n.t("config.modules.recording"),
                "singleton": RecordingConfig,
                "view": "RecordingManager"
            }, {
                "id": "hyprland",
                "title": "Hyprland",
                "singleton": HyprlandConfig
            }]
        }, {
            "id": "interface",
            "title": I18n.t("config.categories.interface"),
            "icon": "wallpaper.svg",
            "modules": [{
                "id": "bar",
                "title": I18n.t("config.modules.bar"),
                "singleton": BarStyleConfig
            }, {
                "id": "dock",
                "title": I18n.t("config.modules.dock"),
                "singleton": DockConfig
            }, {
                "id": "icontheme",
                "title": I18n.t("config.modules.icontheme"),
                "view": "IconThemeManager"
            }, {
                "id": "notifosd",
                "title": I18n.t("config.modules.notifosd"),
                "singleton": NotifOsdConfig
            }, {
                "id": "overview",
                "title": I18n.t("config.modules.overview"),
                "singleton": OverviewState
            }, {
                "id": "theme",
                "title": I18n.t("config.modules.theme"),
                "singleton": ThemeConfig,
                "view": "ThemeManager"
            }, {
                "id": "wallpaper",
                "title": I18n.t("config.modules.wallpaper"),
                "singleton": WallpaperConfig,
                "view": "WallpaperManager"
            }]
        }, {
            "id": "launcher",
            "title": I18n.t("config.categories.launcher"),
            "icon": "apps.svg",
            "modules": [{
                "id": "anime",
                "title": I18n.t("config.modules.anime"),
                "singleton": AnimeConfig
            }, {
                "id": "applauncher",
                "title": I18n.t("config.modules.applauncher"),
                "singleton": AppService
            }]
        }, {
            "id": "about",
            "title": I18n.t("config.categories.about"),
            "icon": "lightbulb.svg",
            "modules": [{
                "id": "distro",
                "title": I18n.t("config.modules.distro"),
                "view": "AboutDistro"
            }, {
                "id": "dotfiles",
                "title": I18n.t("config.modules.dotfiles"),
                "view": "AboutDotfiles"
            }, {
                "id": "thispc",
                "title": I18n.t("config.modules.thispc"),
                "view": "AboutThisPC"
            }]
        }];
        // Solo mostrar el módulo Usuarios si el usuario actual es sudoer
        if (UsersState.currentUserIsSudoer)
            base[1].modules.push({
                "id": "users",
                "title": I18n.t("config.modules.users"),
                "view": "UsersManager"
            });

        if (TestConfig.devModeActive)
            base[4].modules.push({
                "id": "test",
                "title": "Test de SchemaForm",
                "singleton": TestConfig
            });

        return base;
    }

    function findModule(moduleId) {
        for (var i = 0; i < categories.length; i++) {
            var mods = categories[i].modules;
            for (var j = 0; j < mods.length; j++) if (mods[j].id === moduleId) {
                return mods[j];
            }
        }
        return null;
    }

    // Devuelve el schema declarado por el singleton del módulo.
    function schemaOf(moduleId) {
        var m = findModule(moduleId);
        if (!m || !m.singleton || !m.singleton.schema)
            return [];

        return m.singleton.schema;
    }

    function getValue(moduleId, key) {
        var m = findModule(moduleId);
        if (!m || !m.singleton)
            return undefined;

        return m.singleton[key];
    }

    function setValue(moduleId, key, value) {
        var m = findModule(moduleId);
        if (!m || !m.singleton)
            return ;

        if (m.singleton[key] === value)
            return ;
 // onXChanged → saveConfig() en el singleton
        m.singleton[key] = value;
    }

    function resetModule(moduleId) {
        var m = findModule(moduleId);
        if (!m || !m.singleton || !m.singleton.schema)
            return ;

        var schema = m.singleton.schema;
        for (var i = 0; i < schema.length; i++) {
            var s = schema[i];
            if (s.default !== undefined)
                m.singleton[s.key] = s.default;

        }
    }

}

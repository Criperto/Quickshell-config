// ConfigRegistry.qml — agregador de módulos de configuración.
// Concentra refs a los singletons feature y expone la jerarquía
// categoría → módulo para alimentar el sidebar de la Config App.
// Cada módulo expone su propio `schema` (declarado en el singleton)
// y sus properties. set/getValue trabajan directo sobre las properties
// del singleton → onXChanged → saveConfig() → .conf escrito → hot-reload
// del resto de consumidores via FileView.watchChanges.
import CripertoShell 1.0
import QtQuick
import Quickshell
pragma Singleton

QtObject {
    // Búsqueda + acceso a properties del singleton

    id: root

    // Categorías → módulos
    readonly property var categories: {
        var connectivityModules = [{
            "id": "wifi",
            "title": WifiState.wifiAvailable
                ? I18n.t("config.modules.wifi")
                : I18n.t("config.modules.ethernet", "Ethernet"),
            "view": "WifiManager",
            "icon": WifiState.wifiAvailable ? "wifi-3.svg" : "ethernet.svg"
        }];
        if (BluetoothState.available) {
            connectivityModules.push({
                "id": "bluetooth",
                "title": I18n.t("config.modules.bluetooth"),
                "view": "BluetoothManager",
                "icon": "bluetooth.svg"
            });
        }

        var base = [{
            "id": "connectivity",
            "title": I18n.t("config.categories.connectivity"),
            "icon": "devices.svg",
            "modules": connectivityModules
        }, {
            "id": "system",
            "title": I18n.t("config.categories.system"),
            "icon": "settings.svg",
            "modules": [{
                "id": "audio",
                "title": I18n.t("config.modules.audio"),
                "singleton": AudioConfig,
                "view": "AudioManager",
                "icon": "audio-volume-high.svg"
            }, {
                "id": "datetime",
                "title": I18n.t("config.modules.datetime"),
                "view": "DateTimeManager",
                "icon": "calendar.svg"
            }, {
                "id": "displays",
                "title": I18n.t("config.modules.displays"),
                "view": "DisplaysManager",
                "icon": "monitor.svg"
            }, {
                "id": "energy",
                "title": I18n.t("config.modules.energy"),
                "singleton": EnergyConfig,
                "view": "EnergyManager",
                "icon": "bolt.svg"
            }, {
                "id": "storage",
                "title": I18n.t("config.modules.storage"),
                "view": "StorageManager",
                "icon": "usage.svg"
            }, {
                "id": "language",
                "title": I18n.t("config.modules.language"),
                "view": "LanguageManager",
                "icon": "language.svg"
            }, {
                "id": "recording",
                "title": I18n.t("config.modules.recording"),
                "singleton": RecordingConfig,
                "view": "RecordingManager",
                "icon": "screen-record.svg"
            }, {
                "id": "shortcuts",
                "title": I18n.t("config.modules.shortcuts"),
                "view": "ShortcutsManager",
                "icon": "keyboard.svg"
            }]
        }, {
            "id": "hyprland",
            "title": I18n.t("config.categories.hyprland", "Hyprland"),
            "icon": "settings.svg",
            "modules": [{
                "id": "hyprland_general",
                "title": I18n.t("config.hyprland.header_general", "General y Bordes"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.general,
                "icon": "adjust.svg"
            }, {
                "id": "hyprland_decoration",
                "title": I18n.t("config.hyprland.header_decoration", "Decoración y Opacidad"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.decoration,
                "icon": "wallpaper.svg"
            }, {
                "id": "hyprland_shadows",
                "title": I18n.t("config.hyprland.header_shadows", "Sombras"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.shadows,
                "icon": "visibility.svg"
            }, {
                "id": "hyprland_blur",
                "title": I18n.t("config.hyprland.header_blur", "Desenfoque"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.blur,
                "icon": "high-quality.svg"
            }, {
                "id": "hyprland_effects",
                "title": I18n.t("config.hyprland.header_effects", "Efectos de Ventana"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.effects,
                "icon": "toy.svg"
            }, {
                "id": "hyprland_animations",
                "title": I18n.t("config.hyprland.header_animations", "Animaciones"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.animations,
                "icon": "play.svg"
            }, {
                "id": "hyprland_layout",
                "title": I18n.t("config.hyprland.header_layout", "Layouts de Mosaico"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.layout,
                "icon": "diagram.svg"
            }, {
                "id": "hyprland_input",
                "title": I18n.t("config.hyprland.header_input", "Teclado y Ratón"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.input,
                "icon": "keyboard.svg"
            }, {
                "id": "hyprland_touchpad",
                "title": I18n.t("config.hyprland.header_touchpad", "Touchpad, Tablet y Táctil"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.touchpad,
                "icon": "mouse.svg"
            }, {
                "id": "hyprland_gestures",
                "title": I18n.t("config.hyprland.header_gestures", "Gestos"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.gestures,
                "icon": "refresh.svg"
            }, {
                "id": "hyprland_cursor",
                "title": I18n.t("config.hyprland.header_cursor", "Cursor y Zoom"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.cursor,
                "icon": "center-focus.svg"
            }, {
                "id": "hyprland_layers",
                "title": I18n.t("config.hyprland.header_layers", "Capas"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.layers,
                "icon": "tab.svg"
            }, {
                "id": "hyprland_render",
                "title": I18n.t("config.hyprland.header_render", "Renderizado, GPU y Sistema"),
                "singleton": HyprlandConfig,
                "schema": HyprlandConfig.sectionSchemas.render,
                "icon": "devices.svg"
            }]
        }, {
            "id": "interface",
            "title": I18n.t("config.categories.interface"),
            "icon": "wallpaper.svg",
            "modules": [{
                "id": "general",
                "title": I18n.t("config.modules.general"),
                "singleton": GeneralConfig,
                "icon": "adjust.svg"
            }, {
                "id": "bar",
                "title": I18n.t("config.modules.bar"),
                "singleton": BarStyleConfig,
                "view": "BarManager",
                "icon": "tab.svg"
            }, {
                "id": "dock",
                "title": I18n.t("config.modules.dock"),
                "singleton": DockConfig,
                "view": "DockManager",
                "icon": "dock.svg"
            }, {
                "id": "icontheme",
                "title": I18n.t("config.modules.icontheme"),
                "singleton": IconThemeState,
                "view": "IconThemeManager",
                "icon": "image.svg"
            }, {
                "id": "fonts",
                "title": I18n.t("config.modules.fonts"),
                "singleton": FontConfig,
                "view": "FontManager",
                "icon": "docs.svg"
            }, {
                "id": "notifosd",
                "title": I18n.t("config.modules.notifosd"),
                "singleton": NotifOsdConfig,
                "icon": "notifications.svg"
            }, {
                "id": "overview",
                "title": I18n.t("config.modules.overview"),
                "singleton": OverviewState,
                "icon": "activity.svg"
            }, {
                "id": "sidepanel",
                "title": I18n.t("config.modules.sidepanel", "Side panel"),
                "singleton": SidePanelConfig,
                "view": "SidePanelManager",
                "icon": "tab.svg"
            }, {
                "id": "theme",
                "title": I18n.t("config.modules.theme"),
                "singleton": ThemeConfig,
                "view": "ThemeManager",
                "icon": "settings.svg"
            }, {
                "id": "wallpaper",
                "title": I18n.t("config.modules.wallpaper"),
                "singleton": WallpaperConfig,
                "view": "WallpaperManager",
                "icon": "wallpaper.svg"
            }, {
                "id": "lockscreen",
                "title": I18n.t("config.modules.lockscreen"),
                "singleton": LockscreenConfig,
                "view": "LockscreenManager",
                "icon": "lock.svg"
            }]
        }, {
            "id": "launcher",
            "title": I18n.t("config.categories.launcher"),
            "icon": "apps.svg",
            "modules": [{
                "id": "wallpaper_searcher",
                "title": I18n.t("config.modules.wallpaper_searcher"),
                "singleton": WallpaperSearcherConfig,
                "icon": "wallpaper.svg"
            }, {
                "id": "applauncher",
                "title": I18n.t("config.modules.applauncher"),
                "singleton": AppService,
                "view": "AppLauncherManager",
                "icon": "apps.svg"
            }, {
                "id": "weather",
                "title": I18n.t("config.modules.weather"),
                "singleton": WeatherConfig,
                "view": "WeatherManager",
                "icon": "weather/partly-cloudy-day.svg"
            }]
        }, {
            "id": "about",
            "title": I18n.t("config.categories.about"),
            "icon": "lightbulb.svg",
            "modules": [{
                "id": "updates",
                "title": I18n.t("config.modules.updates"),
                "view": "AboutUpdates",
                "icon": "refresh.svg"
            }, {
                "id": "distro",
                "title": I18n.t("config.modules.distro"),
                "view": "AboutDistro",
                "icon": "lightbulb.svg"
            }, {
                "id": "dotfiles",
                "title": I18n.t("config.modules.dotfiles"),
                "view": "AboutDotfiles",
                "icon": "folder.svg"
            }, {
                "id": "thispc",
                "title": I18n.t("config.modules.thispc"),
                "view": "AboutThisPC",
                "icon": "devices.svg"
            }]
        }];
        // Solo mostrar el módulo Usuarios si el usuario actual es sudoer
        if (UsersState.currentUserIsSudoer) {
            for (var si = 0; si < base.length; si++) {
                if (base[si].id === "system") {
                    base[si].modules.push({
                        "id": "users",
                        "title": I18n.t("config.modules.users"),
                        "view": "UsersManager",
                        "icon": "settings.svg"
                    });
                    break;
                }
            }
        }

        if (typeof TestConfig !== "undefined" && TestConfig && TestConfig.devModeActive) {
            for (var ai = 0; ai < base.length; ai++) {
                if (base[ai].id === "about") {
                    base[ai].modules.push({
                        "id": "test",
                        "title": I18n.t("config.modules.test", "Test de SchemaForm"),
                        "singleton": TestConfig,
                        "icon": "settings.svg"
                    });
                    break;
                }
            }
        }

        return base;
    }

    // Mapa indexado O(1) de módulos por ID, recomputado reactivamente al cambiar categories
    readonly property var modulesById: {
        var map = {};
        var cats = categories;
        for (var i = 0; i < cats.length; i++) {
            var mods = cats[i].modules;
            for (var j = 0; j < mods.length; j++) {
                map[mods[j].id] = mods[j];
            }
        }
        return map;
    }

    function findModule(moduleId) {
        if (!moduleId) return null;
        if (moduleId === "hyprland") return modulesById["hyprland_general"] || null;
        return modulesById[moduleId] || null;
    }

    // Devuelve el schema declarado por el módulo o su singleton.
    function schemaOf(moduleId) {
        var m = findModule(moduleId);
        if (!m) return [];
        if (m.schema) return m.schema;
        if (m.singleton && m.singleton.schema)
            return m.singleton.schema;

        return [];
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
        if (!m || !m.singleton)
            return ;

        if (typeof m.singleton.resetSection === "function") {
            m.singleton.resetSection(moduleId);
            return ;
        }

        var schema = m.schema || m.singleton.schema;
        if (!schema)
            return ;

        for (var i = 0; i < schema.length; i++) {
            var s = schema[i];
            if (s.key && s.default !== undefined)
                m.singleton[s.key] = s.default;

        }
    }

}

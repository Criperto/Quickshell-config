// HyprlandConfig.qml — Singleton de configuración para Hyprland.
//
// Se encarga de:
//   1. Exponer la configuración del compositor bajo el esquema declarativo.
//   2. Leer defaults desde los .lua base (~/.config/hypr/defaults/{theme,input,windows,keybinduser}.lua)
//      y superponer overrides locales desde ~/.config/hypr/local/*.local.lua.
//   3. Persistir cambios directamente sobre ~/.config/hypr/local/*.local.lua (Copy-on-Write)
//      dejando intactos los archivos originales.
//   4. Invocar 'hyprctl reload' con un timer de rebote (debounce).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import "LuaConfigParser.js" as LuaParser

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""
    readonly property string xdgConfigHome: Quickshell.env("XDG_CONFIG_HOME") || (homeDir + "/.config")
    readonly property string hyprDir: xdgConfigHome + "/hypr"
    readonly property string hyprLocalDir: hyprDir + "/local"
    property var _baseDefaults: ({})

    // Secciones modulares para la categoría Hyprland en ConfigRegistry/SchemaForm
    readonly property var _sectionHeaders: ({
        general: I18n.t("config.hyprland.header_general", "General y Bordes"),
        decoration: I18n.t("config.hyprland.header_decoration", "Decoración y Opacidad"),
        shadows: I18n.t("config.hyprland.header_shadows", "Sombras"),
        blur: I18n.t("config.hyprland.header_blur", "Desenfoque"),
        effects: I18n.t("config.hyprland.header_effects", "Efectos de Ventana"),
        animations: I18n.t("config.hyprland.header_animations", "Animaciones"),
        layout: I18n.t("config.hyprland.header_layout", "Layouts de Mosaico"),
        input: I18n.t("config.hyprland.header_input", "Teclado y Ratón"),
        touchpad: I18n.t("config.hyprland.header_touchpad", "Touchpad, Tablet y Táctil"),
        gestures: I18n.t("config.hyprland.header_gestures", "Gestos"),
        cursor: I18n.t("config.hyprland.header_cursor", "Cursor y Zoom"),
        layers: I18n.t("config.hyprland.header_layers", "Capas"),
        render: I18n.t("config.hyprland.header_render", "Renderizado, GPU y Sistema")
    })

    readonly property var sectionSchemas: ({
        // 1. General y Bordes
        general: [
        { key: "borderSize", type: "int", min: 0, max: 20, default: 0,
          label: I18n.t("config.hyprland.border_size"),
          comment: I18n.t("config.hyprland.border_size_comment") },
        { key: "gapsIn", type: "int", min: 0, max: 60, default: 3,
          label: I18n.t("config.hyprland.gaps_in"),
          comment: I18n.t("config.hyprland.gaps_in_comment") },
        { key: "gapsOut", type: "int", min: 0, max: 60, default: 10,
          label: I18n.t("config.hyprland.gaps_out"),
          comment: I18n.t("config.hyprland.gaps_out_comment") },
        { key: "gapsWorkspaces", type: "int", min: 0, max: 200, default: 50,
          label: I18n.t("config.hyprland.gaps_workspaces", "Espaciado entre workspaces (px)"),
          comment: I18n.t("config.hyprland.gaps_workspaces_comment", "Separación física entre espacios de trabajo al desplazarse") },
        { key: "resizeOnBorder", type: "bool", default: true,
          label: I18n.t("config.hyprland.resize_on_border"),
          comment: I18n.t("config.hyprland.resize_on_border_comment") },
        { key: "extendBorderGrabArea", type: "int", min: 0, max: 50, default: 15,
          showIf: "resizeOnBorder",
          label: I18n.t("config.hyprland.extend_border_grab_area"),
          comment: I18n.t("config.hyprland.extend_border_grab_area_comment") },
        { key: "hoverIconOnBorder", type: "bool", default: false,
          showIf: "resizeOnBorder",
          label: I18n.t("config.hyprland.hover_icon_on_border"),
          comment: I18n.t("config.hyprland.hover_icon_on_border_comment") },
        { key: "allowTearing", type: "bool", default: true,
          label: I18n.t("config.hyprland.allow_tearing"),
          comment: I18n.t("config.hyprland.allow_tearing_comment") },
        { key: "noFocusFallback", type: "bool", default: false,
          label: I18n.t("config.hyprland.no_focus_fallback", "Sin foco de reserva al cerrar ventana"),
          comment: I18n.t("config.hyprland.no_focus_fallback_comment", "No mover el foco a otra ventana si la ventana activa se cierra") },

        // Magnetismo (Snap)
        { subheader: I18n.t("config.hyprland.header_snap", "Snap Magnético"),
          key: "snapEnabled", type: "bool", default: false,
          label: I18n.t("config.hyprland.snap_enabled"),
          comment: I18n.t("config.hyprland.snap_enabled_comment") },
        { key: "snapWindowGap", type: "int", min: 0, max: 50, default: 10,
          showIf: "snapEnabled",
          label: I18n.t("config.hyprland.snap_window_gap"),
          comment: I18n.t("config.hyprland.snap_window_gap_comment") },
        { key: "snapMonitorGap", type: "int", min: 0, max: 50, default: 10,
          showIf: "snapEnabled",
          label: I18n.t("config.hyprland.snap_monitor_gap"),
          comment: I18n.t("config.hyprland.snap_monitor_gap_comment") },
        { key: "snapBorderOverlap", type: "bool", default: false,
          showIf: "snapEnabled",
          label: I18n.t("config.hyprland.snap_border_overlap"),
          comment: I18n.t("config.hyprland.snap_border_overlap_comment") },
        { key: "snapRespectGaps", type: "bool", default: false,
          showIf: "snapEnabled",
          label: I18n.t("config.hyprland.snap_respect_gaps"),
          comment: I18n.t("config.hyprland.snap_respect_gaps_comment") },

        ],

        // 3. Decoración y Opacidad
        decoration: [
        { key: "rounding", type: "int", min: 0, max: 30, default: 20,
          label: I18n.t("config.hyprland.rounding"),
          comment: I18n.t("config.hyprland.rounding_comment") },
        { key: "roundingPower", type: "real", min: 1.0, max: 10.0, default: 2.0,
          label: I18n.t("config.hyprland.rounding_power", "Potencia de curvatura (Squircle)"),
          comment: I18n.t("config.hyprland.rounding_power_comment", "Controla la curvatura superelíptica de las esquinas (2.0 = circular)") },
        { key: "activeOpacity", type: "real", min: 0.1, max: 1.0, default: 1.0,
          label: I18n.t("config.hyprland.active_opacity"),
          comment: I18n.t("config.hyprland.active_opacity_comment") },
        { key: "inactiveOpacity", type: "real", min: 0.1, max: 1.0, default: 1.0,
          label: I18n.t("config.hyprland.inactive_opacity"),
          comment: I18n.t("config.hyprland.inactive_opacity_comment") },
        { key: "fullscreenOpacity", type: "real", min: 0.1, max: 1.0, default: 1.0,
          label: I18n.t("config.hyprland.fullscreen_opacity", "Opacidad en pantalla completa"),
          comment: I18n.t("config.hyprland.fullscreen_opacity_comment", "Nivel de transparencia aplicado a ventanas maximizadas o fullscreen") },
        { key: "dimInactive", type: "bool", default: false,
          label: I18n.t("config.hyprland.dim_inactive", "Atenuar ventanas inactivas"),
          comment: I18n.t("config.hyprland.dim_inactive_comment", "Oscurece ligeramente las ventanas sin foco activo") },
        { key: "dimStrength", type: "real", min: 0.0, max: 1.0, default: 0.5,
          showIf: "dimInactive",
          label: I18n.t("config.hyprland.dim_strength", "Intensidad de atenuación inactiva"),
          comment: I18n.t("config.hyprland.dim_strength_comment", "Cantidad de oscurecimiento sobre ventanas inactivas (0.0 a 1.0)") },
        { key: "dimSpecial", type: "real", min: 0.0, max: 1.0, default: 0.2,
          label: I18n.t("config.hyprland.dim_special", "Atenuación de workspace especial"),
          comment: I18n.t("config.hyprland.dim_special_comment", "Oscurecimiento del fondo al abrir un workspace flotante/especial") },
        { key: "dimAround", type: "real", min: 0.0, max: 1.0, default: 0.4,
          label: I18n.t("config.hyprland.dim_around", "Atenuación alrededor (dimaround)"),
          comment: I18n.t("config.hyprland.dim_around_comment", "Intensidad de sombra perimetral de ventanas con regla dimaround") },
        { key: "dimModal", type: "bool", default: true,
          label: I18n.t("config.hyprland.dim_modal", "Atenuar fondo en diálogos modales"),
          comment: I18n.t("config.hyprland.dim_modal_comment", "Atenúa la ventana padre cuando se abre un diálogo modal emergente") },
        { key: "borderPartOfWindow", type: "bool", default: true,
          label: I18n.t("config.hyprland.border_part_of_window", "Borde como parte de la ventana"),
          comment: I18n.t("config.hyprland.border_part_of_window_comment", "El borde forma parte del área de ventana y recibe interacción de clic") },
        { key: "screenShader", type: "file", default: "", filter: "*.glsl;*.frag",
          label: I18n.t("config.hyprland.screen_shader", "Shader global de pantalla"),
          comment: I18n.t("config.hyprland.screen_shader_comment", "Archivo GLSL de post-procesado para la pantalla completa") },

        ],

        // 4. Sombras
        shadows: [
        { key: "shadowEnabled", type: "bool", default: false,
          label: I18n.t("config.hyprland.shadow_enabled"),
          comment: I18n.t("config.hyprland.shadow_enabled_comment") },
        { key: "shadowRange", type: "int", min: 0, max: 60, default: 4,
          showIf: "shadowEnabled",
          label: I18n.t("config.hyprland.shadow_range"),
          comment: I18n.t("config.hyprland.shadow_range_comment") },
        { key: "shadowRenderPower", type: "int", min: 1, max: 4, default: 3,
          showIf: "shadowEnabled",
          label: I18n.t("config.hyprland.shadow_render_power"),
          comment: I18n.t("config.hyprland.shadow_render_power_comment") },
        { key: "shadowScale", type: "real", min: 0.0, max: 2.0, default: 1.0,
          showIf: "shadowEnabled",
          label: I18n.t("config.hyprland.shadow_scale"),
          comment: I18n.t("config.hyprland.shadow_scale_comment") },
        { key: "shadowSharp", type: "bool", default: false,
          showIf: "shadowEnabled",
          label: I18n.t("config.hyprland.shadow_sharp", "Sombra nítida sin degradado"),
          comment: I18n.t("config.hyprland.shadow_sharp_comment", "Dibuja un contorno de sombra definido sin desvanecimiento gaussiano") },
        { key: "shadowColor", type: "color", alpha: true, default: "#ee1a1a1a",
          showIf: "shadowEnabled",
          label: I18n.t("config.hyprland.shadow_color", "Color de sombra"),
          comment: I18n.t("config.hyprland.shadow_color_comment", "Color y transparencia RGBA aplicados a la sombra de ventanas") },

        ],

        // 5. Desenfoque (Blur y Variantes 0.57)
        blur: [
        { key: "blurEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.blur_enabled"),
          comment: I18n.t("config.hyprland.blur_enabled_comment") },
        { key: "blurVariant", type: "enum", widget: "combobox", default: "kawase",
          showIf: "blurEnabled",
          values: ["kawase", "frost", "acrylic", "aurora", "haze", "prism", "drops", "heat_shimmer", "ripple", "water", "fluid_jar"],
          labels: [
              I18n.t("config.hyprland.blur_var_kawase", "Dual Kawase (Standard)"),
              I18n.t("config.hyprland.blur_var_frost", "Frost (Crystal Frost)"),
              I18n.t("config.hyprland.blur_var_acrylic", "Acrylic (Fluid Acrylic)"),
              I18n.t("config.hyprland.blur_var_aurora", "Aurora Borealis"),
              I18n.t("config.hyprland.blur_var_haze", "Haze (Iridescent Mist)"),
              I18n.t("config.hyprland.blur_var_prism", "Prism (Optical Prism)"),
              I18n.t("config.hyprland.blur_var_drops", "Drops (Raindrops)"),
              I18n.t("config.hyprland.blur_var_heat_shimmer", "Heat Shimmer (Thermal Waves)"),
              I18n.t("config.hyprland.blur_var_ripple", "Ripple (Impact Waves)"),
              I18n.t("config.hyprland.blur_var_water", "Water (Reactive Water)"),
              I18n.t("config.hyprland.blur_var_fluid_jar", "Fluid Jar (Liquid Jar)")
          ],
          label: I18n.t("config.hyprland.blur_variant", "Blur shader variant"),
          comment: I18n.t("config.hyprland.blur_variant_comment", "Blur and optical refraction shader") },
        // Sub-bloque Glass (Frost, Prism, Drops, Heat Shimmer, Aurora)
        { subheader: I18n.t("config.hyprland.sub_glass", "Parámetros de Cristal (Glass)"),
          key: "blurGlassSize", type: "int", min: 4, max: 512, default: 40,
          showIf: ["blurEnabled", "blurVariant:frost|prism|drops|heat_shimmer|aurora"],
          label: I18n.t("config.hyprland.blur_glass_size", "Tamaño de patrón de cristal (px)"),
          comment: I18n.t("config.hyprland.blur_glass_size_comment", "Escala de la textura interna de refracción y dispersión vítrea") },
        { key: "blurGlassRefraction", type: "real", min: 0.0, max: 20.0, default: 20.0,
          showIf: ["blurEnabled", "blurVariant:frost|prism|drops|heat_shimmer|aurora"],
          label: I18n.t("config.hyprland.blur_glass_refraction", "Refracción de cristal"),
          comment: I18n.t("config.hyprland.blur_glass_refraction_comment", "Fuerza de desviación de los rayos de luz a través del vidrio") },
        { key: "blurGlassRoughness", type: "real", min: 0.0, max: 1.0, default: 1.0,
          showIf: ["blurEnabled", "blurVariant:frost|prism|drops|heat_shimmer|aurora"],
          label: I18n.t("config.hyprland.blur_glass_roughness", "Rugosidad superficial"),
          comment: I18n.t("config.hyprland.blur_glass_roughness_comment", "Difusión del reflejo óptico sobre la superficie esmerilada") },

        // Drops extras
        { subheader: I18n.t("config.hyprland.sub_drops", "Gotas de Lluvia (Drops)"),
          key: "blurDropsSpeed", type: "real", min: 0.0, max: 10.0, default: 3.0,
          showIf: ["blurEnabled", "blurVariant:drops"],
          label: I18n.t("config.hyprland.blur_drops_speed", "Velocidad de lluvia"),
          comment: I18n.t("config.hyprland.blur_drops_speed_comment", "Frecuencia y velocidad de caída de las gotas animadas") },

        // Heat shimmer extras
        { subheader: I18n.t("config.hyprland.sub_heat_shimmer", "Ondas Térmicas (Heat Shimmer)"),
          key: "blurHeatShimmerSpeed", type: "real", min: 0.0, max: 10.0, default: 1.0,
          showIf: ["blurEnabled", "blurVariant:heat_shimmer"],
          label: I18n.t("config.hyprland.blur_heat_shimmer_speed", "Velocidad de distorsión térmica"),
          comment: I18n.t("config.hyprland.blur_heat_shimmer_speed_comment", "Ritmo de oscilación del aire caliente simulado") },

        // Acrylic
        { subheader: I18n.t("config.hyprland.sub_acrylic", "Acrílico Fluido (Acrylic)"),
          key: "blurAcrylicRefraction", type: "real", min: 0.0, max: 48.0, default: 24.0,
          showIf: ["blurEnabled", "blurVariant:acrylic"],
          label: I18n.t("config.hyprland.blur_acrylic_refraction", "Refracción de acrílico"),
          comment: I18n.t("config.hyprland.blur_acrylic_refraction_comment", "Distorsión óptica del material acrílico") },
        { key: "blurAcrylicBulb", type: "int", min: 4, max: 256, default: 48,
          showIf: ["blurEnabled", "blurVariant:acrylic"],
          label: I18n.t("config.hyprland.blur_acrylic_bulb", "Radio de bulbo acrílico (px)"),
          comment: I18n.t("config.hyprland.blur_acrylic_bulb_comment", "Extensión del gradiente de difusión lumínica") },
        { key: "blurAcrylicClarity", type: "real", min: 0.0, max: 1.0, default: 0.82,
          showIf: ["blurEnabled", "blurVariant:acrylic"],
          label: I18n.t("config.hyprland.blur_acrylic_clarity", "Claridad / Transparencia"),
          comment: I18n.t("config.hyprland.blur_acrylic_clarity_comment", "Nivel de nitidez del fondo visto a través del acrílico") },
        { key: "blurAcrylicAberration", type: "real", min: 0.0, max: 0.25, default: 0.025,
          showIf: ["blurEnabled", "blurVariant:acrylic"],
          label: I18n.t("config.hyprland.blur_acrylic_aberration", "Aberración cromática"),
          comment: I18n.t("config.hyprland.blur_acrylic_aberration_comment", "Separación de canales RGB en los bordes de refracción") },
        { key: "blurAcrylicTint", type: "color", alpha: true, default: "#14eef5ff",
          showIf: ["blurEnabled", "blurVariant:acrylic"],
          label: I18n.t("config.hyprland.blur_acrylic_tint", "Tinte cromático acrílico"),
          comment: I18n.t("config.hyprland.blur_acrylic_tint_comment", "Tonalidad y absorción de color aplicada al cuerpo del acrílico") },

        // Aurora
        { subheader: I18n.t("config.hyprland.sub_aurora", "Aurora Boreal"),
          key: "blurAuroraSpeed", type: "real", min: 0.0, max: 10.0, default: 1.0,
          showIf: ["blurEnabled", "blurVariant:aurora"],
          label: I18n.t("config.hyprland.blur_aurora_speed", "Velocidad de aurora"),
          comment: I18n.t("config.hyprland.blur_aurora_speed_comment", "Velocidad de desplazamiento del manto de luces boreales") },
        { key: "blurAuroraIntensity", type: "real", min: 0.0, max: 1.0, default: 0.35,
          showIf: ["blurEnabled", "blurVariant:aurora"],
          label: I18n.t("config.hyprland.blur_aurora_intensity", "Intensidad de luminiscencia"),
          comment: I18n.t("config.hyprland.blur_aurora_intensity_comment", "Brillo emitido por las ondas boreales") },
        { key: "blurAuroraColor1", type: "color", alpha: true, default: "#29f0a0ff",
          showIf: ["blurEnabled", "blurVariant:aurora"],
          label: I18n.t("config.hyprland.blur_aurora_color1", "Color primario de aurora"),
          comment: I18n.t("config.hyprland.blur_aurora_color1_comment", "Tonalidad de la cresta superior boreal") },
        { key: "blurAuroraColor2", type: "color", alpha: true, default: "#7a4dffff",
          showIf: ["blurEnabled", "blurVariant:aurora"],
          label: I18n.t("config.hyprland.blur_aurora_color2", "Color secundario de aurora"),
          comment: I18n.t("config.hyprland.blur_aurora_color2_comment", "Tonalidad de la base y valles boreales") },

        // Haze
        { subheader: I18n.t("config.hyprland.sub_haze", "Niebla Iridiscente (Haze)"),
          key: "blurHazeIntensity", type: "real", min: 0.0, max: 1.0, default: 0.35,
          showIf: ["blurEnabled", "blurVariant:haze"],
          label: I18n.t("config.hyprland.blur_haze_intensity", "Densidad de niebla"),
          comment: I18n.t("config.hyprland.blur_haze_intensity_comment", "Opacidad volumétrica de la bruma iridiscente") },
        { key: "blurHazeIridescence", type: "real", min: 0.0, max: 1.0, default: 0.70,
          showIf: ["blurEnabled", "blurVariant:haze"],
          label: I18n.t("config.hyprland.blur_haze_iridescence", "Reflexión iridiscente"),
          comment: I18n.t("config.hyprland.blur_haze_iridescence_comment", "Fuerza del arcoíris refractivo según el ángulo de incidencia") },

        // Ripple
        { subheader: I18n.t("config.hyprland.sub_ripple", "Ondas de Impacto (Ripple)"),
          key: "blurRippleStrength", type: "real", min: 0.0, max: 32.0, default: 30.0,
          showIf: ["blurEnabled", "blurVariant:ripple"],
          label: I18n.t("config.hyprland.blur_ripple_strength", "Fuerza de onda"),
          comment: I18n.t("config.hyprland.blur_ripple_strength_comment", "Amplitud de la onda expansiva al interactuar") },
        { key: "blurRippleRadius", type: "int", min: 1, max: 1000, default: 400,
          showIf: ["blurEnabled", "blurVariant:ripple"],
          label: I18n.t("config.hyprland.blur_ripple_radius", "Radio de propagación (px)"),
          comment: I18n.t("config.hyprland.blur_ripple_radius_comment", "Alcance máximo en píxeles del frente de onda") },
        { key: "blurRippleWidth", type: "int", min: 1, max: 200, default: 32,
          showIf: ["blurEnabled", "blurVariant:ripple"],
          label: I18n.t("config.hyprland.blur_ripple_width", "Grosor del anillo (px)"),
          comment: I18n.t("config.hyprland.blur_ripple_width_comment", "Anchura de cresta de la perturbación") },
        { key: "blurRippleDuration", type: "real", min: 0.05, max: 5.0, default: 0.45,
          showIf: ["blurEnabled", "blurVariant:ripple"],
          label: I18n.t("config.hyprland.blur_ripple_duration", "Duración de onda (s)"),
          comment: I18n.t("config.hyprland.blur_ripple_duration_comment", "Tiempo de persistencia de la onda antes de disiparse") },

        // Water
        { subheader: I18n.t("config.hyprland.sub_water", "Agua Reactiva (Water)"),
          key: "blurWaterStrength", type: "real", min: 0.0, max: 32.0, default: 32.0,
          showIf: ["blurEnabled", "blurVariant:water"],
          label: I18n.t("config.hyprland.blur_water_strength", "Tensión superficial"),
          comment: I18n.t("config.hyprland.blur_water_strength_comment", "Magnitud de la deformación líquida") },
        { key: "blurWaterRadius", type: "int", min: 1, max: 1000, default: 20,
          showIf: ["blurEnabled", "blurVariant:water"],
          label: I18n.t("config.hyprland.blur_water_radius", "Radio inicial (px)"),
          comment: I18n.t("config.hyprland.blur_water_radius_comment", "Tamaño del punto de perturbación acuática") },
        { key: "blurWaterSpeed", type: "real", min: 0.0, max: 10.0, default: 0.76,
          showIf: ["blurEnabled", "blurVariant:water"],
          label: I18n.t("config.hyprland.blur_water_speed", "Velocidad de propagación"),
          comment: I18n.t("config.hyprland.blur_water_speed_comment", "Rapidez con la que viaja la ondulación en el fluido") },
        { key: "blurWaterDamping", type: "real", min: 0.0, max: 1.0, default: 0.95,
          showIf: ["blurEnabled", "blurVariant:water"],
          label: I18n.t("config.hyprland.blur_water_damping", "Amortiguación viscosa"),
          comment: I18n.t("config.hyprland.blur_water_damping_comment", "Pérdida de energía cinética por ciclo (1.0 = sin amortiguación)") },
        { key: "blurWaterDuration", type: "real", min: 0.5, max: 60.0, default: 12.0,
          showIf: ["blurEnabled", "blurVariant:water"],
          label: I18n.t("config.hyprland.blur_water_duration", "Tiempo de oscilación (s)"),
          comment: I18n.t("config.hyprland.blur_water_duration_comment", "Ventana de simulación de ondas líquidas") },

        // Fluid Jar
        { subheader: I18n.t("config.hyprland.sub_fluid_jar", "Frasco de Líquido (Fluid Jar)"),
          key: "blurFluidJarColor", type: "color", alpha: true, default: "#cc3399ff",
          showIf: ["blurEnabled", "blurVariant:fluid_jar"],
          label: I18n.t("config.hyprland.blur_fluid_jar_color", "Color del líquido"),
          comment: I18n.t("config.hyprland.blur_fluid_jar_color_comment", "Pigmento y densidad del fluido simulado") },
        { key: "blurFluidJarSpeed", type: "real", min: 0.0, max: 10.0, default: 3.7,
          showIf: ["blurEnabled", "blurVariant:fluid_jar"],
          label: I18n.t("config.hyprland.blur_fluid_jar_speed", "Velocidad de flujo"),
          comment: I18n.t("config.hyprland.blur_fluid_jar_speed_comment", "Velocidad interna de la corriente fluida") },
        { key: "blurFluidJarFillAmount", type: "real", min: 0.0, max: 1.0, default: 0.5,
          showIf: ["blurEnabled", "blurVariant:fluid_jar"],
          label: I18n.t("config.hyprland.blur_fluid_jar_fill_amount", "Nivel de llenado"),
          comment: I18n.t("config.hyprland.blur_fluid_jar_fill_amount_comment", "Porcentaje de volumen de la ventana ocupado por el líquido") },
        { key: "blurFluidJarMass", type: "real", min: 0.1, max: 10.0, default: 1.4,
          showIf: ["blurEnabled", "blurVariant:fluid_jar"],
          label: I18n.t("config.hyprland.blur_fluid_jar_mass", "Masa del líquido"),
          comment: I18n.t("config.hyprland.blur_fluid_jar_mass_comment", "Inercia y peso de la masa acuática al mover la ventana") },
        { key: "blurFluidJarPrecision", type: "real", min: 0.5, max: 8.0, default: 2.0,
          showIf: ["blurEnabled", "blurVariant:fluid_jar"],
          label: I18n.t("config.hyprland.blur_fluid_jar_precision", "Precisión de simulación"),
          comment: I18n.t("config.hyprland.blur_fluid_jar_precision_comment", "Resolución de muestreo de la dinámica de fluidos") },
        { key: "blurFluidJarTurbulence", type: "real", min: 0.0, max: 5.0, default: 1.2,
          showIf: ["blurEnabled", "blurVariant:fluid_jar"],
          label: I18n.t("config.hyprland.blur_fluid_jar_turbulence", "Turbulencia interna"),
          comment: I18n.t("config.hyprland.blur_fluid_jar_turbulence_comment", "Caos y remolinos generados por el oleaje") },
        { key: "blurFluidJarDistortion", type: "real", min: 0.0, max: 10.0, default: 8.0,
          showIf: ["blurEnabled", "blurVariant:fluid_jar"],
          label: I18n.t("config.hyprland.blur_fluid_jar_distortion", "Distorsión de refracción"),
          comment: I18n.t("config.hyprland.blur_fluid_jar_distortion_comment", "Deformación visual del contenido bajo la superficie líquida") },

        // Parámetros Generales de Desenfoque
        { subheader: I18n.t("config.hyprland.sub_general_blur", "Parámetros Generales de Blur"),
          key: "blurProportional", type: "bool", default: false,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.blur_proportional", "Desenfoque proporcional a la opacidad"),
          comment: I18n.t("config.hyprland.blur_proportional_comment", "Escala la intensidad de blur según la transparencia. Sincroniza render:use_shader_blur_blend") },
        { key: "blurSize", type: "int", min: 1, max: 20, default: 3,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.blur_size"),
          comment: I18n.t("config.hyprland.blur_size_comment") },
        { key: "blurPasses", type: "int", min: 1, max: 10, default: 3,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.blur_passes"),
          comment: I18n.t("config.hyprland.blur_passes_comment") },
        { key: "blurNoise", type: "real", min: 0.0, max: 1.0, default: 0.01157,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.noise"),
          comment: I18n.t("config.hyprland.noise_comment") },
        { key: "blurContrast", type: "real", min: 0.0, max: 2.0, default: 0.947,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.contrast"),
          comment: I18n.t("config.hyprland.contrast_comment") },
        { key: "blurBrightness", type: "real", min: 0.0, max: 2.0, default: 0.899,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.brightness"),
          comment: I18n.t("config.hyprland.brightness_comment") },
        { key: "blurVibrancy", type: "real", min: 0.0, max: 1.0, default: 0.296,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.vibrancy"),
          comment: I18n.t("config.hyprland.vibrancy_comment") },
        { key: "blurVibrancyDarkness", type: "real", min: 0.0, max: 1.0, default: 0.1,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.vibrancy_darkness"),
          comment: I18n.t("config.hyprland.vibrancy_darkness_comment") },
        { key: "blurIgnoreOpacity", type: "bool", default: true,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.ignore_opacity"),
          comment: I18n.t("config.hyprland.ignore_opacity_comment") },
        { key: "blurNewOptimizations", type: "bool", default: true,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.new_optimizations"),
          comment: I18n.t("config.hyprland.new_optimizations_comment") },
        { key: "blurXray", type: "bool", default: false,
          showIf: ["blurEnabled", "blurNewOptimizations"],
          label: I18n.t("config.hyprland.xray"),
          comment: I18n.t("config.hyprland.xray_comment") },
        { key: "blurSpecial", type: "bool", default: true,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.special"),
          comment: I18n.t("config.hyprland.special_comment") },
        { key: "blurPopups", type: "bool", default: true,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.popups"),
          comment: I18n.t("config.hyprland.popups_comment") },
        { key: "blurPopupsIgnorealpha", type: "real", min: 0.0, max: 1.0, default: 0.2,
          showIf: ["blurEnabled", "blurPopups"],
          label: I18n.t("config.hyprland.popups_ignorealpha"),
          comment: I18n.t("config.hyprland.popups_ignorealpha_comment") },
        { key: "blurInputMethods", type: "bool", default: false,
          showIf: "blurEnabled",
          label: I18n.t("config.hyprland.input_methods"),
          comment: I18n.t("config.hyprland.input_methods_comment") },
        { key: "blurInputMethodsIgnorealpha", type: "real", min: 0.0, max: 1.0, default: 0.2,
          showIf: ["blurEnabled", "blurInputMethods"],
          label: I18n.t("config.hyprland.input_methods_ignorealpha"),
          comment: I18n.t("config.hyprland.input_methods_ignorealpha_comment") },

        ],

        // 6. Efectos de Ventana (0.57)
        effects: [
        { key: "wobbleEnabled", type: "bool", default: false,
          label: I18n.t("config.hyprland.wobble_enabled", "Ventanas gelatinosas (Wobble)"),
          comment: I18n.t("config.hyprland.wobble_enabled_comment", "Efecto elástico y deformable al arrastrar o redimensionar ventanas") },
        { key: "wobbleMesh", type: "int", min: 2, max: 32, default: 12,
          showIf: "wobbleEnabled",
          label: I18n.t("config.hyprland.wobble_mesh", "Densidad de malla de deformación"),
          comment: I18n.t("config.hyprland.wobble_mesh_comment", "Número de vértices de la cuadrícula elástica (mayor número = mayor suavidad)") },
        { key: "wobbleStiffness", type: "int", min: 1, max: 1000, default: 200,
          showIf: "wobbleEnabled",
          label: I18n.t("config.hyprland.wobble_stiffness", "Rigidez del resorte (Stiffness)"),
          comment: I18n.t("config.hyprland.wobble_stiffness_comment", "Fuerza de recuperación de la forma original") },
        { key: "wobbleDamping", type: "int", min: 0, max: 100, default: 12,
          showIf: "wobbleEnabled",
          label: I18n.t("config.hyprland.wobble_damping", "Amortiguación (Damping)"),
          comment: I18n.t("config.hyprland.wobble_damping_comment", "Freno que evita oscilaciones y rebotes infinitos") },
        { key: "wobbleMass", type: "real", min: 0.1, max: 10.0, default: 1.0,
          showIf: "wobbleEnabled",
          label: I18n.t("config.hyprland.wobble_mass", "Masa de la ventana"),
          comment: I18n.t("config.hyprland.wobble_mass_comment", "Inercia al acelerar o frenar el movimiento de la ventana") },
        { key: "wobbleIntensity", type: "real", min: 0.0, max: 2.0, default: 0.2,
          showIf: "wobbleEnabled",
          label: I18n.t("config.hyprland.wobble_intensity", "Intensidad de deformación"),
          comment: I18n.t("config.hyprland.wobble_intensity_comment", "Escala máxima de torsión permitida en la geometría") },

        // Glow
        { subheader: I18n.t("config.hyprland.sub_glow", "Resplandor Interno (Glow)"),
          key: "glowEnabled", type: "bool", default: false,
          label: I18n.t("config.hyprland.glow_enabled", "Resplandor interno (Glow)"),
          comment: I18n.t("config.hyprland.glow_enabled_comment", "Halo luminoso dibujado hacia el interior de las ventanas") },
        { key: "glowRange", type: "int", min: 0, max: 100, default: 10,
          showIf: "glowEnabled",
          label: I18n.t("config.hyprland.glow_range", "Radio de resplandor (px)"),
          comment: I18n.t("config.hyprland.glow_range_comment", "Profundidad hacia el interior del marco alcanzada por el brillo") },
        { key: "glowRenderPower", type: "int", min: 1, max: 4, default: 3,
          showIf: "glowEnabled",
          label: I18n.t("config.hyprland.glow_render_power", "Potencia de renderizado de glow"),
          comment: I18n.t("config.hyprland.glow_render_power_comment", "Exponente de caída del gradiente luminoso") },
        { key: "glowColor", type: "color", alpha: true, default: "#ee33ccff",
          showIf: "glowEnabled",
          label: I18n.t("config.hyprland.glow_color", "Color de resplandor activo"),
          comment: I18n.t("config.hyprland.glow_color_comment", "Color RGBA del brillo interno en la ventana activa") },
        { key: "glowColorInactive", type: "color", alpha: true, default: "#ffffffff",
          showIf: "glowEnabled",
          label: I18n.t("config.hyprland.glow_color_inactive", "Color de resplandor inactivo"),
          comment: I18n.t("config.hyprland.glow_color_inactive_comment", "Color RGBA del resplandor en ventanas sin foco") },

        // Motion blur
        { subheader: I18n.t("config.hyprland.sub_motion_blur", "Desenfoque de Movimiento"),
          key: "motionBlurEnabled", type: "bool", default: false,
          label: I18n.t("config.hyprland.motion_blur_enabled", "Desenfoque de movimiento (Motion Blur)"),
          comment: I18n.t("config.hyprland.motion_blur_enabled_comment", "Difumina ventanas a lo largo de su trayectoria durante animaciones rápidas") },
        { key: "motionBlurSamples", type: "int", min: 1, max: 64, default: 7,
          showIf: "motionBlurEnabled",
          label: I18n.t("config.hyprland.motion_blur_samples", "Muestras de desenfoque"),
          comment: I18n.t("config.hyprland.motion_blur_samples_comment", "Cantidad de pasos de integración temporal (más muestras = mayor suavidad y mayor uso de GPU)") },

        ],

        // 7. Animaciones
        animations: [
        { key: "animationsEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.animations_enabled"),
          comment: I18n.t("config.hyprland.animations_enabled_comment") },
        { key: "animationsWorkspaceWraparound", type: "bool", default: false,
          showIf: "animationsEnabled",
          label: I18n.t("config.hyprland.animations_workspace_wraparound", "Animación circular de workspaces"),
          comment: I18n.t("config.hyprland.animations_workspace_wraparound_comment", "Anima la transición circular envolvente al pasar del último workspace al primero") },

        ],

        // 8. Layouts de Mosaico
        layout: [
        { key: "layout", type: "enum", default: "dwindle",
          values: ["dwindle", "master", "scrolling", "monocle"],
          labels: [
              I18n.t("config.hyprland.layout_dwindle", "Dwindle (Spiral)"),
              I18n.t("config.hyprland.layout_master", "Master (Master Window)"),
              I18n.t("config.hyprland.layout_scrolling", "Scrolling (Moving Columns)"),
              I18n.t("config.hyprland.layout_monocle", "Monocle (Single Window)")
          ],
          label: I18n.t("config.hyprland.layout"),
          comment: I18n.t("config.hyprland.layout_comment") },

        // Dwindle
        { subheader: I18n.t("config.hyprland.sub_dwindle", "Opciones de Dwindle"),
          key: "preserveSplit", type: "bool", default: true,
          showIf: "layout:dwindle",
          label: I18n.t("config.hyprland.preserve_split"),
          comment: I18n.t("config.hyprland.preserve_split_comment") },
        { key: "smartSplit", type: "bool", default: false,
          showIf: "layout:dwindle",
          label: I18n.t("config.hyprland.smart_split"),
          comment: I18n.t("config.hyprland.smart_split_comment") },
        { key: "dwindleForceSplit", type: "int", min: 0, max: 2, default: 0,
          showIf: "layout:dwindle",
          label: I18n.t("config.hyprland.dwindle_force_split", "Forzar división"),
          comment: I18n.t("config.hyprland.dwindle_force_split_comment", "0 = según cursor, 1 = siempre a la derecha/abajo, 2 = arriba/izquierda") },
        { key: "dwindleDefaultSplitRatio", type: "real", min: 0.1, max: 1.9, default: 1.0,
          showIf: "layout:dwindle",
          label: I18n.t("config.hyprland.dwindle_default_split_ratio", "Proporción por defecto de división"),
          comment: I18n.t("config.hyprland.dwindle_default_split_ratio_comment", "Proporción de tamaño inicial al dividir una ventana (1.0 = 50/50)") },
        { key: "dwindleSmartResizing", type: "bool", default: true,
          showIf: "layout:dwindle",
          label: I18n.t("config.hyprland.dwindle_smart_resizing", "Redimensionado inteligente"),
          comment: I18n.t("config.hyprland.dwindle_smart_resizing_comment", "Redimensiona la línea de separación independientemente de la ventana enfocada") },
        { key: "dwindlePreciseMouseMove", type: "bool", default: false,
          showIf: "layout:dwindle",
          label: I18n.t("config.hyprland.dwindle_precise_mouse_move", "Movimiento preciso de ventanas con mouse"),
          comment: I18n.t("config.hyprland.dwindle_precise_mouse_move_comment", "Mueve ventanas dentro del árbol respetando la posición milimétrica del cursor") },

        // Master
        { subheader: I18n.t("config.hyprland.sub_master", "Opciones de Master"),
          key: "masterOrientation", type: "enum", default: "left",
          showIf: "layout:master",
          values: ["left", "right", "top", "bottom", "center"],
          labels: [
              I18n.t("config.hyprland.dir_left", "Left"),
              I18n.t("config.hyprland.dir_right", "Right"),
              I18n.t("config.hyprland.dir_up", "Top"),
              I18n.t("config.hyprland.dir_down", "Bottom"),
              I18n.t("config.hyprland.dir_center", "Center")
          ],
          label: I18n.t("config.hyprland.master_orientation", "Ubicación de ventana maestra"),
          comment: I18n.t("config.hyprland.master_orientation_comment", "Lado de la pantalla donde reside la ventana principal master") },
        { key: "masterMfact", type: "real", min: 0.1, max: 0.9, default: 0.55,
          showIf: "layout:master",
          label: I18n.t("config.hyprland.master_mfact", "Proporción de ventana maestra (mfact)"),
          comment: I18n.t("config.hyprland.master_mfact_comment", "Porcentaje de pantalla asignado al área maestra (0.55 = 55%)") },
        { key: "masterNewStatus", type: "enum", default: "master",
          showIf: "layout:master",
          values: ["master", "slave", "inherit"],
          labels: [
              I18n.t("config.hyprland.master_role_master", "Master Window"),
              I18n.t("config.hyprland.master_role_slave", "Slave"),
              I18n.t("config.hyprland.master_role_inherit", "Inherit")
          ],
          label: I18n.t("config.hyprland.master_new_status", "Rol de nuevas ventanas"),
          comment: I18n.t("config.hyprland.master_new_status_comment", "Si las nuevas ventanas se abren como maestras o en el área esclava") },
        { key: "masterNewOnTop", type: "bool", default: false,
          showIf: "layout:master",
          label: I18n.t("config.hyprland.master_new_on_top", "Nuevas ventanas al tope del stack"),
          comment: I18n.t("config.hyprland.master_new_on_top_comment", "Inserta nuevas ventanas en la primera posición de la lista") },
        { key: "masterSmartResizing", type: "bool", default: true,
          showIf: "layout:master",
          label: I18n.t("config.hyprland.master_smart_resizing", "Redimensionado inteligente master"),
          comment: I18n.t("config.hyprland.master_smart_resizing_comment", "Redimensionamiento simétrico de columnas esclavas") },
        { key: "masterDropAtCursor", type: "bool", default: true,
          showIf: "layout:master",
          label: I18n.t("config.hyprland.master_drop_at_cursor", "Soltar en la posición del cursor"),
          comment: I18n.t("config.hyprland.master_drop_at_cursor_comment", "Al arrastrar una ventana, soltarla exactamente donde apunta el ratón") },

        // Scrolling layout
        { subheader: I18n.t("config.hyprland.sub_scrolling", "Opciones de Scrolling"),
          key: "scrollingColumnWidth", type: "real", min: 0.1, max: 1.0, default: 0.5,
          showIf: "layout:scrolling",
          label: I18n.t("config.hyprland.scrolling_column_width", "Ancho de columna de scrolling"),
          comment: I18n.t("config.hyprland.scrolling_column_width_comment", "Porcentaje de pantalla asignado por columna (0.5 = 50%)") },
        { key: "scrollingDirection", type: "enum", default: "right",
          showIf: "layout:scrolling",
          values: ["right", "left", "down", "up"],
          labels: [
              I18n.t("config.hyprland.scroll_dir_right", "Rightward"),
              I18n.t("config.hyprland.scroll_dir_left", "Leftward"),
              I18n.t("config.hyprland.scroll_dir_down", "Downward"),
              I18n.t("config.hyprland.scroll_dir_up", "Upward")
          ],
          label: I18n.t("config.hyprland.scrolling_direction", "Dirección de desplazamiento"),
          comment: I18n.t("config.hyprland.scrolling_direction_comment", "Eje en el que se ordenan las columnas desplazables") },
        { key: "scrollingFocusFitMethod", type: "enum", default: "center",
          showIf: "layout:scrolling",
          values: ["center", "fit"],
          labels: [
              I18n.t("config.hyprland.fit_center", "Center on screen"),
              I18n.t("config.hyprland.fit_margin", "Fit to margin")
          ],
          label: I18n.t("config.hyprland.scrolling_focus_fit_method", "Método de enfoque de columna"),
          comment: I18n.t("config.hyprland.scrolling_focus_fit_method_comment", "Alineación de la columna activa al recibir el foco") },
        { key: "scrollingFollowFocus", type: "bool", default: true,
          showIf: "layout:scrolling",
          label: I18n.t("config.hyprland.scrolling_follow_focus", "Seguir foco de ventana"),
          comment: I18n.t("config.hyprland.scrolling_follow_focus_comment", "Desplaza automáticamente la tira de columnas al cambiar el foco") },
        { key: "scrollingWrapFocus", type: "bool", default: true,
          showIf: "layout:scrolling",
          label: I18n.t("config.hyprland.scrolling_wrap_focus", "Navegación envolvente en extremos"),
          comment: I18n.t("config.hyprland.scrolling_wrap_focus_comment", "Volver al primer elemento al avanzar más allá del último") },

        ],

        // 9. Teclado y Ratón
        input: [
        { key: "kbLayout", type: "string", default: "us,es",
          label: I18n.t("config.hyprland.kb_layout"),
          comment: I18n.t("config.hyprland.kb_layout_comment") },
        { key: "kbOptions", type: "string", default: "grp:win_space_toggle",
          label: I18n.t("config.hyprland.kb_options"),
          comment: I18n.t("config.hyprland.kb_options_comment") },
        { key: "repeatRate", type: "int", min: 10, max: 100, default: 25,
          label: I18n.t("config.hyprland.repeat_rate"),
          comment: I18n.t("config.hyprland.repeat_rate_comment") },
        { key: "repeatDelay", type: "int", min: 200, max: 1000, default: 600,
          label: I18n.t("config.hyprland.repeat_delay"),
          comment: I18n.t("config.hyprland.repeat_delay_comment") },
        { key: "numlockByDefault", type: "bool", default: false,
          label: I18n.t("config.hyprland.numlock_by_default"),
          comment: I18n.t("config.hyprland.numlock_by_default_comment") },
        { key: "sensitivity", type: "real", min: -1.0, max: 1.0, default: 0.0,
          label: I18n.t("config.hyprland.sensitivity"),
          comment: I18n.t("config.hyprland.sensitivity_comment") },
        { key: "accelProfile", type: "enum", default: "flat",
          values: ["flat", "adaptive"],
          labels: [
              I18n.t("config.hyprland.accel_flat", "Flat (No acceleration)"),
              I18n.t("config.hyprland.accel_adaptive", "Adaptive")
          ],
          label: I18n.t("config.hyprland.accel_profile"),
          comment: I18n.t("config.hyprland.accel_profile_comment") },
        { key: "forceNoAccel", type: "bool", default: true,
          label: I18n.t("config.hyprland.force_no_accel"),
          comment: I18n.t("config.hyprland.force_no_accel_comment") },
        { key: "leftHanded", type: "bool", default: false,
          label: I18n.t("config.hyprland.left_handed"),
          comment: I18n.t("config.hyprland.left_handed_comment") },
        { key: "followMouse", type: "int", min: 0, max: 3, default: 1,
          label: I18n.t("config.hyprland.follow_mouse"),
          comment: I18n.t("config.hyprland.follow_mouse_comment") },
        { key: "followMouseShrink", type: "int", min: 0, max: 300, default: 0,
          showIf: "followMouse:1",
          label: I18n.t("config.hyprland.follow_mouse_shrink", "Margen interno follow_mouse (px)"),
          comment: I18n.t("config.hyprland.follow_mouse_shrink_comment", "Distancia desde el borde requerida para transferir el foco a la ventana") },
        { key: "mouseRefocus", type: "bool", default: false,
          label: I18n.t("config.hyprland.mouse_refocus"),
          comment: I18n.t("config.hyprland.mouse_refocus_comment") },
        { key: "swallowFocusClick", type: "bool", default: false,
          label: I18n.t("config.hyprland.swallow_focus_click", "Consumir clic al enfocar"),
          comment: I18n.t("config.hyprland.swallow_focus_click_comment", "El primer clic para cambiar de foco no activa botones ni acciones dentro de la app") },
        { key: "focusOnClose", type: "int", min: 0, max: 2, default: 0,
          label: I18n.t("config.hyprland.focus_on_close", "Comportamiento de foco al cerrar ventana"),
          comment: I18n.t("config.hyprland.focus_on_close_comment", "0 = siguiente en árbol, 1 = ventana bajo el cursor, 2 = historial de uso reciente") },
        { key: "specialFallthrough", type: "bool", default: false,
          label: I18n.t("config.hyprland.special_fallthrough", "Paso de entrada en workspace especial"),
          comment: I18n.t("config.hyprland.special_fallthrough_comment", "Permite que eventos de clic sobre el fondo especial lleguen al workspace inferior") },

        ],

        // 10. Touchpad, Tablet y Táctil
        touchpad: [
        { key: "naturalScroll", type: "bool", default: false,
          label: I18n.t("config.hyprland.natural_scroll"),
          comment: I18n.t("config.hyprland.natural_scroll_comment") },
        { key: "tapToClick", type: "bool", default: true,
          label: I18n.t("config.hyprland.tap_to_click"),
          comment: I18n.t("config.hyprland.tap_to_click_comment") },
        { key: "disableWhileTyping", type: "bool", default: true,
          label: I18n.t("config.hyprland.disable_while_typing"),
          comment: I18n.t("config.hyprland.disable_while_typing_comment") },
        { key: "touchpadClickfinger", type: "bool", default: false,
          label: I18n.t("config.hyprland.touchpad_clickfinger"),
          comment: I18n.t("config.hyprland.touchpad_clickfinger_comment") },
        { key: "touchpadTapAndDrag", type: "bool", default: true,
          label: I18n.t("config.hyprland.touchpad_tap_and_drag", "Tocar y arrastrar (Tap-and-drag)"),
          comment: I18n.t("config.hyprland.touchpad_tap_and_drag_comment", "Permite arrastrar elementos tocando dos veces sin presionar físicamente") },
        { key: "touchpadMiddleButtonEmulation", type: "bool", default: false,
          label: I18n.t("config.hyprland.touchpad_middle_button_emulation", "Emulación de botón central"),
          comment: I18n.t("config.hyprland.touchpad_middle_button_emulation_comment", "Presionar botón izquierdo y derecho simultáneamente simula clic central") },
        { key: "touchpadDrag3fg", type: "int", min: 0, max: 2, default: 0,
          label: I18n.t("config.hyprland.touchpad_drag_3fg", "Arrastre con 3 o 4 dedos"),
          comment: I18n.t("config.hyprland.touchpad_drag_3fg_comment", "0 = desactivado, 1 = arrastrar con 3 dedos, 2 = arrastrar con 4 dedos") },
        { key: "touchpadScrollFactor", type: "real", min: 0.1, max: 3.0, default: 1.0,
          label: I18n.t("config.hyprland.touchpad_scroll_factor"),
          comment: I18n.t("config.hyprland.touchpad_scroll_factor_comment") },

        // Tablet & Touchdevice 0.57
        { subheader: I18n.t("config.hyprland.sub_tablets", "Tabletas Digitalizadoras y Pantallas Táctiles"),
          key: "tabletEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.tablet_enabled", "Habilitar tabletas gráficas"),
          comment: I18n.t("config.hyprland.tablet_enabled_comment", "Soporte nativo para tabletas digitalizadoras Wacom/Huion/XPPen") },
        { key: "tabletRelativeInput", type: "bool", default: false,
          showIf: "tabletEnabled",
          label: I18n.t("config.hyprland.tablet_relative_input", "Modo relativo (como ratón)"),
          comment: I18n.t("config.hyprland.tablet_relative_input_comment", "Usa coordenadas relativas en vez del mapeo absoluto sobre la pantalla") },
        { key: "tabletLeftHanded", type: "bool", default: false,
          showIf: "tabletEnabled",
          label: I18n.t("config.hyprland.tablet_left_handed", "Orientación para zurdos"),
          comment: I18n.t("config.hyprland.tablet_left_handed_comment", "Invierte la rotación de la superficie táctil de la tableta") },
        { key: "touchdeviceEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.touchdevice_enabled", "Habilitar pantallas táctiles"),
          comment: I18n.t("config.hyprland.touchdevice_enabled_comment", "Soporte táctil directo para monitores touch y convertibles 2 en 1") },

        ],

        // 11. Gestos
        gestures: [
        { key: "workspaceSwipe", type: "bool", default: true,
          label: I18n.t("config.hyprland.workspace_swipe"),
          comment: I18n.t("config.hyprland.workspace_swipe_comment") },
        { key: "workspaceSwipeDistance", type: "int", min: 100, max: 800, default: 300,
          showIf: "workspaceSwipe",
          label: I18n.t("config.hyprland.workspace_swipe_distance", "Distancia de deslizamiento (px)"),
          comment: I18n.t("config.hyprland.workspace_swipe_distance_comment", "Recorrido en el touchpad para completar el cambio de workspace") },
        { key: "workspaceSwipeInvert", type: "bool", default: true,
          showIf: "workspaceSwipe",
          label: I18n.t("config.hyprland.workspace_swipe_invert", "Invertir dirección de gesto"),
          comment: I18n.t("config.hyprland.workspace_swipe_invert_comment", "Invierte el eje horizontal del deslizamiento de workspaces") },
        { key: "workspaceSwipeCreateNew", type: "bool", default: true,
          showIf: "workspaceSwipe",
          label: I18n.t("config.hyprland.workspace_swipe_create_new", "Crear nuevo workspace al deslizar"),
          comment: I18n.t("config.hyprland.workspace_swipe_create_new_comment", "Crea un workspace nuevo al deslizar más allá del último existente") },
        { key: "workspaceSwipeForever", type: "bool", default: false,
          showIf: "workspaceSwipe",
          label: I18n.t("config.hyprland.workspace_swipe_forever"),
          comment: I18n.t("config.hyprland.workspace_swipe_forever_comment") },
        { key: "workspaceSwipeCancelRatio", type: "real", min: 0.0, max: 1.0, default: 0.5,
          showIf: "workspaceSwipe",
          label: I18n.t("config.hyprland.workspace_swipe_cancel_ratio"),
          comment: I18n.t("config.hyprland.workspace_swipe_cancel_ratio_comment") },
        { key: "workspaceSwipeMinSpeed", type: "int", min: 0, max: 100, default: 20,
          showIf: "workspaceSwipe",
          label: I18n.t("config.hyprland.workspace_swipe_min_speed"),
          comment: I18n.t("config.hyprland.workspace_swipe_min_speed_comment") },
        { key: "workspaceSwipeDirectionLock", type: "bool", default: true,
          showIf: "workspaceSwipe",
          label: I18n.t("config.hyprland.workspace_swipe_direction_lock"),
          comment: I18n.t("config.hyprland.workspace_swipe_direction_lock_comment") },
        { key: "workspaceSwipeUseR", type: "bool", default: false,
          showIf: "workspaceSwipe",
          label: I18n.t("config.hyprland.workspace_swipe_use_r"),
          comment: I18n.t("config.hyprland.workspace_swipe_use_r_comment") },

        ],

        // 12. Cursor y Zoom
        cursor: [
        { key: "cursorEnableHyprcursor", type: "bool", default: true,
          label: I18n.t("config.hyprland.cursor_enable_hyprcursor", "Habilitar Hyprcursor"),
          comment: I18n.t("config.hyprland.cursor_enable_hyprcursor_comment", "Motor vectorial de cursores de alta resolución sin pixelado") },
        { key: "cursorSyncGsettingsTheme", type: "bool", default: true,
          label: I18n.t("config.hyprland.cursor_sync_gsettings_theme", "Sincronizar tema con GSettings"),
          comment: I18n.t("config.hyprland.cursor_sync_gsettings_theme_comment", "Mantiene sincronizado el tema de cursor con aplicaciones GTK y GNOME") },
        { key: "cursorNoHardwareCursors", type: "int", min: 0, max: 2, default: 1,
          label: I18n.t("config.hyprland.cursor_no_hardware_cursors", "Cursores por software"),
          comment: I18n.t("config.hyprland.cursor_no_hardware_cursors_comment", "0 = cursor por hardware (GPU), 1 = siempre por software, 2 = automático") },
        { key: "cursorInactiveTimeout", type: "int", min: 0, max: 30, default: 0,
          label: I18n.t("config.hyprland.cursor_inactive_timeout", "Ocultar cursor tras inactividad (s)"),
          comment: I18n.t("config.hyprland.cursor_inactive_timeout_comment", "Tiempo en segundos antes de esconder el puntero si no se mueve (0 = nunca)") },
        { key: "cursorHideOnKeyPress", type: "bool", default: false,
          label: I18n.t("config.hyprland.cursor_hide_on_key_press", "Ocultar al escribir"),
          comment: I18n.t("config.hyprland.cursor_hide_on_key_press_comment", "Esconde el puntero al pulsar teclas en campos de texto") },
        { key: "cursorHideOnTouch", type: "bool", default: true,
          label: I18n.t("config.hyprland.cursor_hide_on_touch", "Ocultar al tocar pantalla"),
          comment: I18n.t("config.hyprland.cursor_hide_on_touch_comment", "Oculta el puntero mientras se usa la pantalla táctil") },
        { key: "cursorHideOnTablet", type: "bool", default: false,
          label: I18n.t("config.hyprland.cursor_hide_on_tablet", "Ocultar al acercar lápiz óptico"),
          comment: I18n.t("config.hyprland.cursor_hide_on_tablet_comment", "Oculta el puntero estándar cuando el lápiz está en proximidad") },
        { key: "cursorNoWarps", type: "bool", default: false,
          label: I18n.t("config.hyprland.cursor_no_warps", "Desactivar saltos de cursor (No Warps)"),
          comment: I18n.t("config.hyprland.cursor_no_warps_comment", "Evita que Hyprland teletransporte el cursor al cambiar de ventana o monitor") },
        { key: "cursorWarpOnMonitorChange", type: "enum", widget: "combobox", default: -1,
          showIf: "!cursorNoWarps",
          values: [-1, 0, 1, 2],
          labels: [
              I18n.t("config.hyprland.val_inherit", "Heredar de workspaces (-1)"),
              I18n.t("config.hyprland.val_disabled", "Desactivado (0)"),
              I18n.t("config.hyprland.val_prev_focus", "Al foco anterior (1)"),
              I18n.t("config.hyprland.val_forced", "Forzado (2)")
          ],
          label: I18n.t("config.hyprland.cursor_warp_on_monitor_change", "Salto al cambiar de monitor"),
          comment: I18n.t("config.hyprland.cursor_warp_on_monitor_change_comment", "-1 = heredar, 0 = desactivado, 1 = activado, 2 = forzar siempre") },
        { key: "cursorWarpOnChangeWorkspace", type: "int", min: 0, max: 2, default: 0,
          showIf: "!cursorNoWarps",
          label: I18n.t("config.hyprland.cursor_warp_on_change_workspace", "Salto al cambiar de workspace"),
          comment: I18n.t("config.hyprland.cursor_warp_on_change_workspace_comment", "0 = desactivado, 1 = centrar en ventana, 2 = mantener posición relativa") },
        { key: "cursorWarpOnToggleSpecial", type: "int", min: 0, max: 2, default: 0,
          showIf: "!cursorNoWarps",
          label: I18n.t("config.hyprland.cursor_warp_on_toggle_special", "Salto al abrir workspace especial"),
          comment: I18n.t("config.hyprland.cursor_warp_on_toggle_special_comment", "0 = desactivado, 1 = enfocar ventana especial, 2 = recordar posición") },
        { key: "cursorPersistentWarps", type: "bool", default: false,
          showIf: "!cursorNoWarps",
          label: I18n.t("config.hyprland.cursor_persistent_warps", "Recordar posición entre saltos"),
          comment: I18n.t("config.hyprland.cursor_persistent_warps_comment", "Recuerda dónde estaba el cursor en cada ventana antes de volver") },
        { key: "cursorWarpBackAfterNonMouse", type: "bool", default: false,
          showIf: "!cursorNoWarps",
          label: I18n.t("config.hyprland.cursor_warp_back_after_non_mouse", "Regresar cursor tras atajo de teclado"),
          comment: I18n.t("config.hyprland.cursor_warp_back_after_non_mouse_comment", "Devuelve el cursor a su lugar original si el foco se movió por teclado") },
        { key: "cursorZoomFactor", type: "real", min: 1.0, max: 10.0, default: 1.0,
          label: I18n.t("config.hyprland.cursor_zoom_factor", "Factor de aumento / Lupa"),
          comment: I18n.t("config.hyprland.cursor_zoom_factor_comment", "Aumento de lupa en pantalla centrada en la posición del cursor") },
        { key: "cursorZoomRigid", type: "bool", default: false,
          label: I18n.t("config.hyprland.cursor_zoom_rigid", "Zoom rígido sin amortiguación"),
          comment: I18n.t("config.hyprland.cursor_zoom_rigid_comment", "Desactiva la interpolación suave de cámara durante el aumento") },

        ],

        // 13. Capas (Layer-Shell 0.57)
        layers: [
        { key: "layersHogKeyboardFocus", type: "bool", default: true,
          label: I18n.t("config.hyprland.layers_hog_keyboard_focus", "Capas capturan foco exclusivo de teclado"),
          comment: I18n.t("config.hyprland.layers_hog_keyboard_focus_comment", "Evita fugas de eventos de teclado hacia ventanas detrás de menús o launchers") },
        { key: "allowNewTopLayersOverFullscreen", type: "bool", default: true,
          label: I18n.t("config.hyprland.allow_new_top_layers_over_fullscreen", "Permitir popups sobre juegos/fullscreen"),
          comment: I18n.t("config.hyprland.allow_new_top_layers_over_fullscreen_comment", "Muestra notificaciones, OSDs y launchers por encima de ventanas fullscreen") },

        ],

        // 14. Renderizado, XWayland y Sistema
        render: [
        { key: "renderUseFp16", type: "enum", widget: "segmented", default: 2,
          values: [0, 1, 2],
          labels: [
              I18n.t("config.hyprland.val_8bit", "8-bit"),
              I18n.t("config.hyprland.val_force_fp16", "Forzar FP16"),
              I18n.t("config.hyprland.val_auto", "Automático")
          ],
          label: I18n.t("config.hyprland.render_use_fp16", "Renderizado en precisión FP16"),
          comment: I18n.t("config.hyprland.render_use_fp16_comment", "0 = 8-bit, 1 = forzar FP16 (medio punto flotante), 2 = automático para HDR/CM") },
        { key: "renderUseShaderBlurBlend", type: "bool", default: false,
          label: I18n.t("config.hyprland.render_use_shader_blur_blend", "Mezcla de blur por shader"),
          comment: I18n.t("config.hyprland.render_use_shader_blur_blend_comment", "Requerido para el blur proporcional y transiciones visuales avanzadas") },
        { key: "renderDirectScanout", type: "enum", widget: "segmented", default: 0,
          values: [0, 1, 2],
          labels: [
              I18n.t("config.hyprland.val_disabled", "Desactivado"),
              I18n.t("config.hyprland.val_enabled", "Activado"),
              I18n.t("config.hyprland.val_auto", "Automático")
          ],
          label: I18n.t("config.hyprland.render_direct_scanout", "Direct Scanout (Bypass de GPU)"),
          comment: I18n.t("config.hyprland.render_direct_scanout_comment", "0 = desactivado, 1 = activado, 2 = automático (cero latencia en juegos fullscreen)") },
        { key: "renderNewRenderScheduling", type: "bool", default: false,
          label: I18n.t("config.hyprland.render_new_render_scheduling", "Nuevo planificador de frames"),
          comment: I18n.t("config.hyprland.render_new_render_scheduling_comment", "Planificación experimental de fotogramas para reducir jitter") },
        { key: "renderCmEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.render_cm_enabled", "Gestión de color activa (CM)"),
          comment: I18n.t("config.hyprland.render_cm_enabled_comment", "Habilita el pipeline de gestión de color con soporte para perfiles ICC") },
        { key: "renderCmAutoHdr", type: "enum", widget: "segmented", default: 0,
          showIf: "renderCmEnabled",
          values: [0, 1, 2],
          labels: [
              I18n.t("config.hyprland.val_disabled", "Desactivado"),
              I18n.t("config.hyprland.val_always", "Siempre"),
              I18n.t("config.hyprland.val_edid", "Según EDID")
          ],
          label: I18n.t("config.hyprland.render_cm_auto_hdr", "Auto HDR"),
          comment: I18n.t("config.hyprland.render_cm_auto_hdr_comment", "0 = desactivado, 1 = activar HDR automáticamente, 2 = según metadatos EDID") },
        { key: "debugVfr", type: "bool", default: true,
          label: I18n.t("config.hyprland.debug_vfr", "Tasa de refresco variable (VFR)"),
          comment: I18n.t("config.hyprland.debug_vfr_comment", "Reduce drásticamente el consumo de batería dibujando frames solo cuando hay cambios") },

        // Binds
        { subheader: I18n.t("config.hyprland.sub_binds", "Navegación de Atajos y Workspaces"),
          key: "bindsWorkspaceBackAndForth", type: "enum", widget: "segmented", default: 0,
          values: [0, 1, 2],
          labels: [
              I18n.t("config.hyprland.val_disabled", "Desactivado"),
              I18n.t("config.hyprland.val_global", "Global"),
              I18n.t("config.hyprland.val_per_monitor", "Por monitor")
          ],
          label: I18n.t("config.hyprland.binds_workspace_back_and_forth", "Alternancia ida y vuelta de workspaces"),
          comment: I18n.t("config.hyprland.binds_workspace_back_and_forth_comment", "Pulsar el atajo del workspace actual regresa al espacio anterior (0=no, 1=sí, 2=per-monitor)") },
        { key: "bindsAllowWorkspaceCycles", type: "bool", default: false,
          label: I18n.t("config.hyprland.binds_allow_workspace_cycles", "Ciclos de workspaces"),
          comment: I18n.t("config.hyprland.binds_allow_workspace_cycles_comment", "Permite que la navegación cicla continuamente entre el primer y último workspace") },
        { key: "bindsHideSpecialOnWorkspaceChange", type: "bool", default: false,
          label: I18n.t("config.hyprland.binds_hide_special_on_workspace_change", "Ocultar workspace especial al cambiar"),
          comment: I18n.t("config.hyprland.binds_hide_special_on_workspace_change_comment", "Cierra el workspace especial flotante al cambiar el workspace principal") },
        { key: "bindsMovefocusCyclesFullscreen", type: "bool", default: false,
          label: I18n.t("config.hyprland.binds_movefocus_cycles_fullscreen", "Movefocus cicla sobre fullscreen"),
          comment: I18n.t("config.hyprland.binds_movefocus_cycles_fullscreen_comment", "Permite rotar el foco entre ventanas aunque haya una en pantalla completa") },

        // XWayland
        { subheader: I18n.t("config.hyprland.sub_xwayland", "Compatibilidad XWayland"),
          key: "xwaylandEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.xwayland_enabled", "Habilitar servidor XWayland"),
          comment: I18n.t("config.hyprland.xwayland_enabled_comment", "Permite ejecutar aplicaciones heredadas creadas para el servidor X11") },
        { key: "xwaylandZeroScaling", type: "bool", default: true,
          showIf: "xwaylandEnabled",
          label: I18n.t("config.hyprland.xwayland_zero_scaling"),
          comment: I18n.t("config.hyprland.xwayland_zero_scaling_comment") },
        { key: "xwaylandUseNearestNeighbor", type: "bool", default: true,
          showIf: "xwaylandEnabled",
          label: I18n.t("config.hyprland.xwayland_use_nearest_neighbor", "Escalado Pixel-Art (Nearest Neighbor)"),
          comment: I18n.t("config.hyprland.xwayland_use_nearest_neighbor_comment", "Evita el desenfoque bilineal al escalar apps X11 en pantallas HiDPI") },

        // Misc & Ecosistema
        { subheader: I18n.t("config.hyprland.sub_misc", "Comportamiento del Sistema y Ecosistema"),
          key: "disableHyprlandLogo", type: "bool", default: true,
          label: I18n.t("config.hyprland.disable_hyprland_logo"),
          comment: I18n.t("config.hyprland.disable_hyprland_logo_comment") },
        { key: "disableSplash", type: "bool", default: true,
          label: I18n.t("config.hyprland.disable_splash", "Desactivar mensaje de bienvenida"),
          comment: I18n.t("config.hyprland.disable_splash_comment", "Oculta el texto aleatorio de arranque de Hyprland") },
        { key: "focusOnActivate", type: "bool", default: false,
          label: I18n.t("config.hyprland.focus_on_activate"),
          comment: I18n.t("config.hyprland.focus_on_activate_comment") },
        { key: "animateManualResizes", type: "bool", default: false,
          label: I18n.t("config.hyprland.animate_manual_resizes"),
          comment: I18n.t("config.hyprland.animate_manual_resizes_comment") },
        { key: "animateMouseWindowdragging", type: "bool", default: false,
          label: I18n.t("config.hyprland.animate_mouse_windowdragging"),
          comment: I18n.t("config.hyprland.animate_mouse_windowdragging_comment") },
        { key: "enableSwallow", type: "bool", default: true,
          label: I18n.t("config.hyprland.enable_swallow"),
          comment: I18n.t("config.hyprland.enable_swallow_comment") },
        { key: "middleClickPaste", type: "bool", default: true,
          label: I18n.t("config.hyprland.middle_click_paste", "Pegar con clic central"),
          comment: I18n.t("config.hyprland.middle_click_paste_comment", "Pega el contenido del portapapeles primario al hacer clic con la rueda") },
        { key: "closeSpecialOnEmpty", type: "bool", default: true,
          label: I18n.t("config.hyprland.close_special_on_empty", "Cerrar especial si queda vacío"),
          comment: I18n.t("config.hyprland.close_special_on_empty_comment", "Cierra el workspace flotante automáticamente cuando se cierra su última ventana") },
        { key: "mouseMoveFocusesMonitor", type: "bool", default: true,
          label: I18n.t("config.hyprland.mouse_move_focuses_monitor", "Mover ratón transfiere foco al monitor"),
          comment: I18n.t("config.hyprland.mouse_move_focuses_monitor_comment", "Mueve el foco activo a otra pantalla con solo cruzar el cursor") },
        { key: "sessionLockXray", type: "bool", default: false,
          label: I18n.t("config.hyprland.session_lock_xray", "Rayos X en bloqueo de sesión"),
          comment: I18n.t("config.hyprland.session_lock_xray_comment", "Aplica el modo xray de desenfoque a través de la pantalla de bloqueo") },
        { key: "enableAnrDialog", type: "bool", default: false,
          label: I18n.t("config.hyprland.enable_anr_dialog", "Diálogo de aplicación bloqueada (ANR)"),
          comment: I18n.t("config.hyprland.enable_anr_dialog_comment", "Muestra diálogo del sistema para forzar cierre si una app deja de responder") },
        { key: "anrMissedPings", type: "int", min: 1, max: 20, default: 3,
          showIf: "enableAnrDialog",
          label: I18n.t("config.hyprland.anr_missed_pings", "Pings perdidos para ANR"),
          comment: I18n.t("config.hyprland.anr_missed_pings_comment", "Cantidad de comprobaciones sin respuesta antes de declarar la app bloqueada") },
        { key: "noUpdateNews", type: "bool", default: true,
          label: I18n.t("config.hyprland.no_update_news"),
          comment: I18n.t("config.hyprland.no_update_news_comment") },
        { key: "noDonationNag", type: "bool", default: true,
          label: I18n.t("config.hyprland.no_donation_nag"),
          comment: I18n.t("config.hyprland.no_donation_nag_comment") },
        { key: "enforcePermissions", type: "bool", default: false,
          label: I18n.t("config.hyprland.enforce_permissions", "Forzar permisos de clientes Wayland"),
          comment: I18n.t("config.hyprland.enforce_permissions_comment", "Aplica restricciones estrictas sobre protocolos de captura y screencopy") },
        { key: "taskManager", type: "string", default: "kitty --title btm btm",
          label: I18n.t("config.hyprland.task_manager"),
          comment: I18n.t("config.hyprland.task_manager_comment") }
        ]
    })

    // Schema unificado para compatibilidad con lectores globales y reset completo
    readonly property var schema: {
        var order = ["general", "decoration", "shadows", "blur", "effects", "animations", "layout", "input", "touchpad", "gestures", "cursor", "layers", "render"]
        var combined = []
        for (var i = 0; i < order.length; i++) {
            var secKey = order[i]
            var items = root.sectionSchemas[secKey] || []
            for (var j = 0; j < items.length; j++) {
                if (j === 0) {
                    var copy = Object.assign({}, items[0])
                    copy.header = root._sectionHeaders[secKey]
                    combined.push(copy)
                } else {
                    combined.push(items[j])
                }
            }
        }
        return combined
    }

    // Propiedades reactivas: General y Bordes
    property int borderSize: 0
    property int gapsIn: 3
    property int gapsOut: 10
    property int gapsWorkspaces: 50
    property bool resizeOnBorder: true
    property int extendBorderGrabArea: 15
    property bool hoverIconOnBorder: false
    property bool allowTearing: true
    property bool noFocusFallback: false

    // Propiedades reactivas: Snap
    property bool snapEnabled: false
    property int snapWindowGap: 10
    property int snapMonitorGap: 10
    property bool snapBorderOverlap: false
    property bool snapRespectGaps: false

    // Propiedades reactivas: Decoración y Opacidad
    property int rounding: 20
    property real roundingPower: 2.0
    property real activeOpacity: 1.0
    property real inactiveOpacity: 1.0
    property real fullscreenOpacity: 1.0
    property bool dimInactive: false
    property real dimStrength: 0.5
    property real dimSpecial: 0.2
    property real dimAround: 0.4
    property bool dimModal: true
    property bool borderPartOfWindow: true
    property string screenShader: ""

    // Propiedades reactivas: Sombras
    property bool shadowEnabled: false
    property int shadowRange: 4
    property int shadowRenderPower: 3
    property real shadowScale: 1.0
    property bool shadowSharp: false
    property string shadowColor: "#ee1a1a1a"

    // Propiedades reactivas: Desenfoque (Blur y Variantes)
    property bool blurEnabled: true
    property real quickshellBlurMax: 48.0
    property string blurVariant: "kawase"
    property bool blurProportional: false
    property int blurSize: 3
    property int blurPasses: 3
    property real blurNoise: 0.01157
    property real blurContrast: 0.947
    property real blurBrightness: 0.899
    property real blurVibrancy: 0.296
    property real blurVibrancyDarkness: 0.1
    property bool blurIgnoreOpacity: true
    property bool blurNewOptimizations: true
    property bool blurXray: false
    property bool blurSpecial: true
    property bool blurPopups: true
    property real blurPopupsIgnorealpha: 0.2
    property bool blurInputMethods: false
    property real blurInputMethodsIgnorealpha: 0.2

    // Aliases para compatibilidad con código existente
    property alias ignore_opacity: root.blurIgnoreOpacity
    property alias new_optimizations: root.blurNewOptimizations
    property alias xray: root.blurXray
    property alias noise: root.blurNoise
    property alias contrast: root.blurContrast
    property alias brightness: root.blurBrightness
    property alias vibrancy: root.blurVibrancy
    property alias vibrancy_darkness: root.blurVibrancyDarkness
    property alias special: root.blurSpecial
    property alias popups: root.blurPopups
    property alias popups_ignorealpha: root.blurPopupsIgnorealpha
    property alias input_methods: root.blurInputMethods
    property alias input_methods_ignorealpha: root.blurInputMethodsIgnorealpha

    // Glass & Sub-variantes
    property int blurGlassSize: 40
    property real blurGlassRefraction: 20.0
    property real blurGlassRoughness: 1.0
    property real blurDropsSpeed: 3.0
    property real blurHeatShimmerSpeed: 1.0

    // Acrylic
    property real blurAcrylicRefraction: 24.0
    property int blurAcrylicBulb: 48
    property real blurAcrylicClarity: 0.82
    property real blurAcrylicAberration: 0.025
    property string blurAcrylicTint: "#14eef5ff"

    // Aurora
    property real blurAuroraSpeed: 1.0
    property real blurAuroraIntensity: 0.35
    property string blurAuroraColor1: "#29f0a0ff"
    property string blurAuroraColor2: "#7a4dffff"

    // Haze
    property real blurHazeIntensity: 0.35
    property real blurHazeIridescence: 0.70

    // Ripple
    property real blurRippleStrength: 30.0
    property int blurRippleRadius: 400
    property int blurRippleWidth: 32
    property real blurRippleDuration: 0.45

    // Water
    property real blurWaterStrength: 32.0
    property int blurWaterRadius: 20
    property real blurWaterSpeed: 0.76
    property real blurWaterDamping: 0.95
    property real blurWaterDuration: 12.0

    // Fluid Jar
    property string blurFluidJarColor: "#cc3399ff"
    property real blurFluidJarSpeed: 3.7
    property real blurFluidJarFillAmount: 0.5
    property real blurFluidJarMass: 1.4
    property real blurFluidJarPrecision: 2.0
    property real blurFluidJarTurbulence: 1.2
    property real blurFluidJarDistortion: 8.0

    // Propiedades reactivas: Efectos de Ventana 0.57
    property bool wobbleEnabled: false
    property int wobbleMesh: 12
    property int wobbleStiffness: 200
    property int wobbleDamping: 12
    property real wobbleMass: 1.0
    property real wobbleIntensity: 0.2

    property bool glowEnabled: false
    property int glowRange: 10
    property int glowRenderPower: 3
    property string glowColor: "#ee33ccff"
    property string glowColorInactive: "#ffffffff"

    property bool motionBlurEnabled: false
    property int motionBlurSamples: 7

    // Propiedades reactivas: Animaciones
    property bool animationsEnabled: true
    property bool animationsWorkspaceWraparound: false

    // Propiedades reactivas: Layouts
    property string layout: "dwindle"
    property bool preserveSplit: true
    property bool smartSplit: false
    property int dwindleForceSplit: 0
    property real dwindleDefaultSplitRatio: 1.0
    property bool dwindleSmartResizing: true
    property bool dwindlePreciseMouseMove: false

    property string masterOrientation: "left"
    property real masterMfact: 0.55
    property string masterNewStatus: "master"
    property bool masterNewOnTop: false
    property bool masterSmartResizing: true
    property bool masterDropAtCursor: true

    property real scrollingColumnWidth: 0.5
    property string scrollingDirection: "right"
    property string scrollingFocusFitMethod: "center"
    property bool scrollingFollowFocus: true
    property bool scrollingWrapFocus: true

    // Propiedades reactivas: Teclado y Ratón
    property string kbLayout: "us,es"
    property string kbOptions: "grp:win_space_toggle"
    property int repeatRate: 25
    property int repeatDelay: 600
    property bool numlockByDefault: false
    property real sensitivity: 0.0
    property string accelProfile: "flat"
    property bool forceNoAccel: true
    property real scrollFactor: 1.0
    property bool leftHanded: false
    property int followMouse: 1
    property int followMouseShrink: 0
    property bool mouseRefocus: false
    property bool swallowFocusClick: false
    property int focusOnClose: 0
    property bool specialFallthrough: false

    // Propiedades reactivas: Touchpad, Tablet y Táctil
    property bool naturalScroll: false
    property bool tapToClick: true
    property bool disableWhileTyping: true
    property bool touchpadClickfinger: false
    property bool touchpadTapAndDrag: true
    property bool touchpadMiddleButtonEmulation: false
    property int touchpadDrag3fg: 0
    property bool touchpadDragLock: false
    property real touchpadScrollFactor: 1.0

    property bool tabletEnabled: true
    property bool tabletRelativeInput: false
    property bool tabletLeftHanded: false
    property bool touchdeviceEnabled: true

    // Propiedades reactivas: Gestos
    property bool workspaceSwipe: true
    property int workspaceSwipeDistance: 300
    property bool workspaceSwipeInvert: true
    property bool workspaceSwipeCreateNew: true
    property bool workspaceSwipeForever: false
    property real workspaceSwipeCancelRatio: 0.5
    property int workspaceSwipeMinSpeed: 20
    property bool workspaceSwipeDirectionLock: true
    property bool workspaceSwipeUseR: false

    // Propiedades reactivas: Cursor y Zoom
    property bool cursorEnableHyprcursor: true
    property bool cursorSyncGsettingsTheme: true
    property int cursorNoHardwareCursors: 1
    property int cursorInactiveTimeout: 0
    property bool cursorHideOnKeyPress: false
    property bool cursorHideOnTouch: true
    property bool cursorHideOnTablet: false
    property bool cursorNoWarps: false
    property int cursorWarpOnMonitorChange: -1
    property int cursorWarpOnChangeWorkspace: 0
    property int cursorWarpOnToggleSpecial: 0
    property bool cursorPersistentWarps: false
    property bool cursorWarpBackAfterNonMouse: false
    property real cursorZoomFactor: 1.0
    property bool cursorZoomRigid: false

    // Propiedades reactivas: Capas 0.57
    property bool layersHogKeyboardFocus: true
    property bool allowNewTopLayersOverFullscreen: true

    // Propiedades reactivas: Renderizado y Sistema
    property int renderUseFp16: 2
    property bool renderUseShaderBlurBlend: false
    property int renderDirectScanout: 0
    property bool renderNewRenderScheduling: false
    property bool renderCmEnabled: true
    property int renderCmAutoHdr: 0
    property bool debugVfr: true

    property int bindsWorkspaceBackAndForth: 0
    property bool bindsAllowWorkspaceCycles: false
    property bool bindsHideSpecialOnWorkspaceChange: false
    property bool bindsMovefocusCyclesFullscreen: false

    property bool xwaylandEnabled: true
    property bool xwaylandZeroScaling: true
    property bool xwaylandUseNearestNeighbor: true

    property bool disableHyprlandLogo: true
    property bool disableSplash: true
    property bool focusOnActivate: false
    property bool animateManualResizes: false
    property bool animateMouseWindowdragging: false
    property bool enableSwallow: true
    property bool middleClickPaste: true
    property bool closeSpecialOnEmpty: true
    property bool mouseMoveFocusesMonitor: true
    property bool sessionLockXray: false
    property bool enableAnrDialog: false
    property int anrMissedPings: 3
    property bool noUpdateNews: true
    property bool noDonationNag: true
    property bool enforcePermissions: false
    property string miscVrr: "0"
    property bool mouseMoveEnablesDpms: false
    property bool keyPressEnablesDpms: false

    // Shortcuts
    property string browser: "xdg-open https://"
    property string mail: "thunderbird"
    property string terminal: "kitty"
    property string fileManager: "xdg-open ~"
    property string calculator: "gnome-calculator"
    property string tools: "sone"
    property string taskManager: "kitty --title btm btm"

    // Estado interno de carga
    property bool _loading: false

    // Helper de asignación defensiva para evitar bucles de binding
    function _assignIfChanged(propName, newVal) {
        if (root[propName] !== newVal) {
            root[propName] = newVal;
        }
    }

    function _hyprColorToQtHex(raw, def) { return LuaParser.hyprColorToQtHex(raw, def) }
    function _qtHexToHyprRgba(qtHex) { return LuaParser.qtHexToHyprRgba(qtHex) }
    function _readLuaField(src, path, key, defVal) { return LuaParser.readLuaField(src, path, key, defVal) }
    function _writeLuaField(src, path, key, valStr) { return LuaParser.writeLuaField(src, path, key, valStr) }
    function _writeLuaFieldIfModified(src, path, key, valStr, defValStr) { return LuaParser.writeLuaFieldIfModified(src, path, key, valStr, defValStr) }

    // Vistas de Archivo Base (solo lectura, fuente de defaults)
    FileView {
        id: themeFile
        path: root.hyprDir + "/defaults/theme.lua"
        watchChanges: true
        preload: true
        onLoaded: root._reparseAll()
        onFileChanged: reload()
    }

    FileView {
        id: inputFile
        path: root.hyprDir + "/defaults/input.lua"
        watchChanges: true
        preload: true
        onLoaded: root._reparseAll()
        onFileChanged: reload()
    }

    FileView {
        id: windowsFile
        path: root.hyprDir + "/defaults/windows.lua"
        watchChanges: true
        preload: true
        onLoaded: root._reparseAll()
        onFileChanged: reload()
    }

    // Vistas de Archivo Locales (~/.config/hypr/local/*.local.lua, lectura/escritura)
    FileView {
        id: themeLocalFile
        path: root.hyprLocalDir + "/theme.local.lua"
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: root._reparseAll()
        onLoadFailed: root._reparseAll()
        onFileChanged: reload()
    }

    FileView {
        id: inputLocalFile
        path: root.hyprLocalDir + "/input.local.lua"
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: root._reparseAll()
        onLoadFailed: root._reparseAll()
        onFileChanged: reload()
    }

    FileView {
        id: windowsLocalFile
        path: root.hyprLocalDir + "/windows.local.lua"
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: root._reparseAll()
        onLoadFailed: root._reparseAll()
        onFileChanged: reload()
    }

    function _reparseAll() {
        root._loading = true
        try {
            root._baseDefaults = ({})
            var t = themeFile.text()
            if (t) root.parseTheme(t, false)
            var i = inputFile.text()
            if (i) root.parseInput(i, false)
            var w = windowsFile.text()
            if (w) root.parseWindows(w, false)

            var tl = themeLocalFile.text()
            if (tl) root.parseTheme(tl, true)
            var il = inputLocalFile.text()
            if (il) root.parseInput(il, true)
            var wl = windowsLocalFile.text()
            if (wl) root.parseWindows(wl, true)
        } finally {
            root._loading = false
        }
    }

    function _assignLua(propName, content, path, key, defVal, isOverlay, transformFn) {
        var raw = _readLuaField(content, path, key, undefined)
        if (raw === undefined) {
            if (isOverlay) return
            raw = defVal
        }
        var finalVal = transformFn ? transformFn(raw) : raw
        if (!isOverlay) {
            _baseDefaults[propName] = finalVal
        }
        _assignIfChanged(propName, finalVal)
    }

    function _assignLuaColor(propName, content, path, key, defHex, isOverlay) {
        var raw = _readLuaField(content, path, key, undefined)
        if (raw === undefined) {
            if (isOverlay) return
            _baseDefaults[propName] = defHex
            _assignIfChanged(propName, defHex)
            return
        }
        var hexVal = _hyprColorToQtHex(raw, defHex)
        if (!isOverlay) {
            _baseDefaults[propName] = hexVal
        }
        _assignIfChanged(propName, hexVal)
    }

    function getBaseDefault(propName, fallbackVal) {
        if (propName in _baseDefaults && _baseDefaults[propName] !== undefined)
            return _baseDefaults[propName]
        return fallbackVal
    }

    function resetSection(moduleId) {
        var secKey = moduleId.indexOf("hyprland_") === 0 ? moduleId.slice(9) : moduleId
        var schema = sectionSchemas[secKey]
        if (!schema) return
        for (var i = 0; i < schema.length; i++) {
            var s = schema[i]
            if (!s.key) continue
            var defVal = getBaseDefault(s.key, s.default)
            if (defVal !== undefined && s.key in root) {
                root[s.key] = defVal
            }
        }
    }

    property string _keybindUserText: ""
    property string _keybindLocalText: ""

    FileView {
        id: keybindUserFile
        path: root.hyprDir + "/defaults/keybinduser.lua"
        watchChanges: true
        preload: true
        onLoaded: {
            root._keybindUserText = text()
            try {
                root.parseKeybindUsers()
            } catch (e) {
                console.error("Failed to parse keybinduser.lua:", e)
            }
        }
        onFileChanged: reload()
    }

    FileView {
        id: keybindLocalFile
        path: root.hyprLocalDir + "/keybinduser.local.lua"
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: {
            root._keybindLocalText = text()
            try {
                root.parseKeybindUsers()
            } catch (e) {
                console.error("Failed to parse local/keybinduser.local.lua:", e)
            }
        }
        onLoadFailed: {
            root._keybindLocalText = ""
            root.parseKeybindUsers()
        }
        onFileChanged: reload()
    }

    // Parseadores de Archivos Lua
    function parseTheme(content, isOverlay) {
        if (!content) return
        var ov = !!isOverlay
        var strFn = function(v) { return String(v) }

        // General
        _assignLua("borderSize", content, ["hl.config", "general"], "border_size", 0, ov)
        _assignLua("gapsIn", content, ["hl.config", "general"], "gaps_in", 3, ov)
        _assignLua("gapsOut", content, ["hl.config", "general"], "gaps_out", 10, ov)
        _assignLua("gapsWorkspaces", content, ["hl.config", "general"], "gaps_workspaces", 50, ov)
        _assignLua("resizeOnBorder", content, ["hl.config", "general"], "resize_on_border", true, ov)
        _assignLua("extendBorderGrabArea", content, ["hl.config", "general"], "extend_border_grab_area", 15, ov)
        _assignLua("hoverIconOnBorder", content, ["hl.config", "general"], "hover_icon_on_border", false, ov)
        _assignLua("allowTearing", content, ["hl.config", "general"], "allow_tearing", true, ov)
        _assignLua("noFocusFallback", content, ["hl.config", "general"], "no_focus_fallback", false, ov)
        _assignLua("layout", content, ["hl.config", "general"], "layout", "dwindle", ov, strFn)

        // Snap
        _assignLua("snapEnabled", content, ["hl.config", "general", "snap"], "enabled", false, ov)
        _assignLua("snapWindowGap", content, ["hl.config", "general", "snap"], "window_gap", 10, ov)
        _assignLua("snapMonitorGap", content, ["hl.config", "general", "snap"], "monitor_gap", 10, ov)
        _assignLua("snapBorderOverlap", content, ["hl.config", "general", "snap"], "border_overlap", false, ov)
        _assignLua("snapRespectGaps", content, ["hl.config", "general", "snap"], "respect_gaps", false, ov)

        // Decoration
        _assignLua("rounding", content, ["hl.config", "decoration"], "rounding", 20, ov)
        _assignLua("roundingPower", content, ["hl.config", "decoration"], "rounding_power", 2.0, ov)
        _assignLua("activeOpacity", content, ["hl.config", "decoration"], "active_opacity", 1.0, ov)
        _assignLua("inactiveOpacity", content, ["hl.config", "decoration"], "inactive_opacity", 1.0, ov)
        _assignLua("fullscreenOpacity", content, ["hl.config", "decoration"], "fullscreen_opacity", 1.0, ov)
        _assignLua("dimInactive", content, ["hl.config", "decoration"], "dim_inactive", false, ov)
        _assignLua("dimStrength", content, ["hl.config", "decoration"], "dim_strength", 0.5, ov)
        _assignLua("dimSpecial", content, ["hl.config", "decoration"], "dim_special", 0.2, ov)
        _assignLua("dimAround", content, ["hl.config", "decoration"], "dim_around", 0.4, ov)
        _assignLua("dimModal", content, ["hl.config", "decoration"], "dim_modal", true, ov)
        _assignLua("borderPartOfWindow", content, ["hl.config", "decoration"], "border_part_of_window", true, ov)
        _assignLua("screenShader", content, ["hl.config", "decoration"], "screen_shader", "", ov, strFn)

        // Shadows
        _assignLua("shadowEnabled", content, ["hl.config", "decoration", "shadow"], "enabled", false, ov)
        _assignLua("shadowRange", content, ["hl.config", "decoration", "shadow"], "range", 4, ov)
        _assignLua("shadowRenderPower", content, ["hl.config", "decoration", "shadow"], "render_power", 3, ov)
        _assignLua("shadowScale", content, ["hl.config", "decoration", "shadow"], "scale", 1.0, ov)
        _assignLua("shadowSharp", content, ["hl.config", "decoration", "shadow"], "sharp", false, ov)
        _assignLuaColor("shadowColor", content, ["hl.config", "decoration", "shadow"], "color", "#ee1a1a1a", ov)

        // Blur Base
        _assignLua("blurEnabled", content, ["hl.config", "decoration", "blur"], "enabled", true, ov)
        var variantRaw = _readLuaField(content, ["hl.config", "decoration", "blur"], "variant", undefined)
        if (variantRaw !== undefined || !ov) {
            if (variantRaw === undefined) variantRaw = "kawase"
            var variantMap = ["kawase", "frost", "ripple", "drops", "water", "fluid_jar", "prism", "heat_shimmer", "acrylic", "aurora", "haze"]
            if (typeof variantRaw === "number" && variantRaw >= 0 && variantRaw < variantMap.length) {
                variantRaw = variantMap[variantRaw]
            }
            _assignIfChanged("blurVariant", String(variantRaw))
        }
        _assignLua("blurProportional", content, ["hl.config", "decoration", "blur"], "proportional", false, ov)
        _assignLua("blurSize", content, ["hl.config", "decoration", "blur"], "size", 3, ov)
        _assignLua("blurPasses", content, ["hl.config", "decoration", "blur"], "passes", 3, ov)
        _assignLua("blurNoise", content, ["hl.config", "decoration", "blur"], "noise", 0.01157, ov)
        _assignLua("blurContrast", content, ["hl.config", "decoration", "blur"], "contrast", 0.947, ov)
        _assignLua("blurBrightness", content, ["hl.config", "decoration", "blur"], "brightness", 0.899, ov)
        _assignLua("blurVibrancy", content, ["hl.config", "decoration", "blur"], "vibrancy", 0.296, ov)
        _assignLua("blurVibrancyDarkness", content, ["hl.config", "decoration", "blur"], "vibrancy_darkness", 0.1, ov)
        _assignLua("blurIgnoreOpacity", content, ["hl.config", "decoration", "blur"], "ignore_opacity", true, ov)
        _assignLua("blurNewOptimizations", content, ["hl.config", "decoration", "blur"], "new_optimizations", true, ov)
        _assignLua("blurXray", content, ["hl.config", "decoration", "blur"], "xray", false, ov)
        _assignLua("blurSpecial", content, ["hl.config", "decoration", "blur"], "special", true, ov)
        _assignLua("blurPopups", content, ["hl.config", "decoration", "blur"], "popups", true, ov)
        _assignLua("blurPopupsIgnorealpha", content, ["hl.config", "decoration", "blur"], "popups_ignorealpha", 0.2, ov)
        _assignLua("blurInputMethods", content, ["hl.config", "decoration", "blur"], "input_methods", false, ov)
        _assignLua("blurInputMethodsIgnorealpha", content, ["hl.config", "decoration", "blur"], "input_methods_ignorealpha", 0.2, ov)

        // Blur Glass
        _assignLua("blurGlassSize", content, ["hl.config", "decoration", "blur", "glass"], "size", 40, ov)
        _assignLua("blurGlassRefraction", content, ["hl.config", "decoration", "blur", "glass"], "refraction", 20.0, ov)
        _assignLua("blurGlassRoughness", content, ["hl.config", "decoration", "blur", "glass"], "roughness", 1.0, ov)
        _assignLua("blurDropsSpeed", content, ["hl.config", "decoration", "blur", "drops"], "speed", 3.0, ov)
        _assignLua("blurHeatShimmerSpeed", content, ["hl.config", "decoration", "blur", "heat_shimmer"], "speed", 1.0, ov)

        // Blur Acrylic
        _assignLua("blurAcrylicRefraction", content, ["hl.config", "decoration", "blur", "acrylic"], "refraction", 24.0, ov)
        _assignLua("blurAcrylicBulb", content, ["hl.config", "decoration", "blur", "acrylic"], "bulb", 48, ov)
        _assignLua("blurAcrylicClarity", content, ["hl.config", "decoration", "blur", "acrylic"], "clarity", 0.82, ov)
        _assignLua("blurAcrylicAberration", content, ["hl.config", "decoration", "blur", "acrylic"], "aberration", 0.025, ov)
        _assignLuaColor("blurAcrylicTint", content, ["hl.config", "decoration", "blur", "acrylic"], "tint", "#14eef5ff", ov)

        // Blur Aurora
        _assignLua("blurAuroraSpeed", content, ["hl.config", "decoration", "blur", "aurora"], "speed", 1.0, ov)
        _assignLua("blurAuroraIntensity", content, ["hl.config", "decoration", "blur", "aurora"], "intensity", 0.35, ov)
        _assignLuaColor("blurAuroraColor1", content, ["hl.config", "decoration", "blur", "aurora"], "color1", "#29f0a0ff", ov)
        _assignLuaColor("blurAuroraColor2", content, ["hl.config", "decoration", "blur", "aurora"], "color2", "#7a4dffff", ov)

        // Blur Haze
        _assignLua("blurHazeIntensity", content, ["hl.config", "decoration", "blur", "haze"], "intensity", 0.35, ov)
        _assignLua("blurHazeIridescence", content, ["hl.config", "decoration", "blur", "haze"], "iridescence", 0.70, ov)

        // Blur Ripple
        _assignLua("blurRippleStrength", content, ["hl.config", "decoration", "blur", "ripple"], "strength", 30.0, ov)
        _assignLua("blurRippleRadius", content, ["hl.config", "decoration", "blur", "ripple"], "radius", 400, ov)
        _assignLua("blurRippleWidth", content, ["hl.config", "decoration", "blur", "ripple"], "width", 32, ov)
        _assignLua("blurRippleDuration", content, ["hl.config", "decoration", "blur", "ripple"], "duration", 0.45, ov)

        // Blur Water
        _assignLua("blurWaterStrength", content, ["hl.config", "decoration", "blur", "water"], "strength", 32.0, ov)
        _assignLua("blurWaterRadius", content, ["hl.config", "decoration", "blur", "water"], "radius", 20, ov)
        _assignLua("blurWaterSpeed", content, ["hl.config", "decoration", "blur", "water"], "speed", 0.76, ov)
        _assignLua("blurWaterDamping", content, ["hl.config", "decoration", "blur", "water"], "damping", 0.95, ov)
        _assignLua("blurWaterDuration", content, ["hl.config", "decoration", "blur", "water"], "duration", 12.0, ov)

        // Blur Fluid Jar
        _assignLuaColor("blurFluidJarColor", content, ["hl.config", "decoration", "blur", "fluid_jar"], "color", "#cc3399ff", ov)
        _assignLua("blurFluidJarSpeed", content, ["hl.config", "decoration", "blur", "fluid_jar"], "speed", 3.7, ov)
        _assignLua("blurFluidJarFillAmount", content, ["hl.config", "decoration", "blur", "fluid_jar"], "fill_amount", 0.5, ov)
        _assignLua("blurFluidJarMass", content, ["hl.config", "decoration", "blur", "fluid_jar"], "mass", 1.4, ov)
        _assignLua("blurFluidJarPrecision", content, ["hl.config", "decoration", "blur", "fluid_jar"], "precision", 2.0, ov)
        _assignLua("blurFluidJarTurbulence", content, ["hl.config", "decoration", "blur", "fluid_jar"], "turbulence", 1.2, ov)
        _assignLua("blurFluidJarDistortion", content, ["hl.config", "decoration", "blur", "fluid_jar"], "distortion", 8.0, ov)

        // Effects 0.57: Wobble
        _assignLua("wobbleEnabled", content, ["hl.config", "decoration", "wobble"], "enabled", false, ov)
        _assignLua("wobbleMesh", content, ["hl.config", "decoration", "wobble"], "mesh", 12, ov)
        _assignLua("wobbleStiffness", content, ["hl.config", "decoration", "wobble"], "stiffness", 200, ov)
        _assignLua("wobbleDamping", content, ["hl.config", "decoration", "wobble"], "damping", 12, ov)
        _assignLua("wobbleMass", content, ["hl.config", "decoration", "wobble"], "mass", 1.0, ov)
        _assignLua("wobbleIntensity", content, ["hl.config", "decoration", "wobble"], "intensity", 0.2, ov)

        // Effects 0.57: Glow
        _assignLua("glowEnabled", content, ["hl.config", "decoration", "glow"], "enabled", false, ov)
        _assignLua("glowRange", content, ["hl.config", "decoration", "glow"], "range", 10, ov)
        _assignLua("glowRenderPower", content, ["hl.config", "decoration", "glow"], "render_power", 3, ov)
        _assignLuaColor("glowColor", content, ["hl.config", "decoration", "glow"], "color", "#ee33ccff", ov)
        _assignLuaColor("glowColorInactive", content, ["hl.config", "decoration", "glow"], "color_inactive", "#ffffffff", ov)

        // Effects 0.57: Motion Blur
        _assignLua("motionBlurEnabled", content, ["hl.config", "decoration", "motion_blur"], "enabled", false, ov)
        _assignLua("motionBlurSamples", content, ["hl.config", "decoration", "motion_blur"], "samples", 7, ov)

        // Animations
        _assignLua("animationsEnabled", content, ["hl.config", "animations"], "enabled", true, ov)
        _assignLua("animationsWorkspaceWraparound", content, ["hl.config", "animations"], "workspace_wraparound", false, ov)

        // Dwindle
        _assignLua("preserveSplit", content, ["hl.config", "dwindle"], "preserve_split", true, ov)
        _assignLua("smartSplit", content, ["hl.config", "dwindle"], "smart_split", false, ov)
        _assignLua("dwindleForceSplit", content, ["hl.config", "dwindle"], "force_split", 0, ov)
        _assignLua("dwindleDefaultSplitRatio", content, ["hl.config", "dwindle"], "default_split_ratio", 1.0, ov)
        _assignLua("dwindleSmartResizing", content, ["hl.config", "dwindle"], "smart_resizing", true, ov)
        _assignLua("dwindlePreciseMouseMove", content, ["hl.config", "dwindle"], "precise_mouse_move", false, ov)

        // Master
        _assignLua("masterOrientation", content, ["hl.config", "master"], "orientation", "left", ov, strFn)
        _assignLua("masterMfact", content, ["hl.config", "master"], "mfact", 0.55, ov)
        _assignLua("masterNewStatus", content, ["hl.config", "master"], "new_status", "master", ov, strFn)
        _assignLua("masterNewOnTop", content, ["hl.config", "master"], "new_on_top", false, ov)
        _assignLua("masterSmartResizing", content, ["hl.config", "master"], "smart_resizing", true, ov)
        _assignLua("masterDropAtCursor", content, ["hl.config", "master"], "drop_at_cursor", true, ov)

        // Scrolling
        _assignLua("scrollingColumnWidth", content, ["hl.config", "scrolling"], "column_width", 0.5, ov)
        _assignLua("scrollingDirection", content, ["hl.config", "scrolling"], "direction", "right", ov, strFn)
        _assignLua("scrollingFocusFitMethod", content, ["hl.config", "scrolling"], "focus_fit_method", "center", ov, strFn)
        _assignLua("scrollingFollowFocus", content, ["hl.config", "scrolling"], "follow_focus", true, ov)
        _assignLua("scrollingWrapFocus", content, ["hl.config", "scrolling"], "wrap_focus", true, ov)

        // Misc in theme.lua
        _assignLua("disableHyprlandLogo", content, ["hl.config", "misc"], "disable_hyprland_logo", true, ov)
    }

    function parseInput(content, isOverlay) {
        if (!content) return
        var ov = !!isOverlay
        var strFn = function(v) { return String(v) }

        // Input
        _assignLua("kbLayout", content, ["hl.config", "input"], "kb_layout", "us,es", ov, strFn)
        _assignLua("kbOptions", content, ["hl.config", "input"], "kb_options", "grp:win_space_toggle", ov, strFn)
        _assignLua("followMouse", content, ["hl.config", "input"], "follow_mouse", 1, ov)
        _assignLua("followMouseShrink", content, ["hl.config", "input"], "follow_mouse_shrink", 0, ov)
        _assignLua("sensitivity", content, ["hl.config", "input"], "sensitivity", 0.0, ov)
        _assignLua("accelProfile", content, ["hl.config", "input"], "accel_profile", "flat", ov, strFn)
        _assignLua("forceNoAccel", content, ["hl.config", "input"], "force_no_accel", true, ov)
        _assignLua("scrollFactor", content, ["hl.config", "input"], "scroll_factor", 1.0, ov)
        _assignLua("leftHanded", content, ["hl.config", "input"], "left_handed", false, ov)
        _assignLua("mouseRefocus", content, ["hl.config", "input"], "mouse_refocus", false, ov)
        _assignLua("numlockByDefault", content, ["hl.config", "input"], "numlock_by_default", false, ov)
        _assignLua("repeatRate", content, ["hl.config", "input"], "repeat_rate", 25, ov)
        _assignLua("repeatDelay", content, ["hl.config", "input"], "repeat_delay", 600, ov)
        _assignLua("swallowFocusClick", content, ["hl.config", "input"], "swallow_focus_click", false, ov)
        _assignLua("focusOnClose", content, ["hl.config", "input"], "focus_on_close", 0, ov)
        _assignLua("specialFallthrough", content, ["hl.config", "input"], "special_fallthrough", false, ov)

        // Touchpad
        _assignLua("naturalScroll", content, ["hl.config", "input", "touchpad"], "natural_scroll", false, ov)
        _assignLua("tapToClick", content, ["hl.config", "input", "touchpad"], "tap_to_click", true, ov)
        _assignLua("disableWhileTyping", content, ["hl.config", "input", "touchpad"], "disable_while_typing", true, ov)
        _assignLua("touchpadClickfinger", content, ["hl.config", "input", "touchpad"], "clickfinger_behavior", false, ov)
        _assignLua("touchpadTapAndDrag", content, ["hl.config", "input", "touchpad"], "tap_and_drag", true, ov)
        _assignLua("touchpadMiddleButtonEmulation", content, ["hl.config", "input", "touchpad"], "middle_button_emulation", false, ov)
        _assignLua("touchpadDrag3fg", content, ["hl.config", "input", "touchpad"], "drag_3fg", 0, ov)
        _assignLua("touchpadDragLock", content, ["hl.config", "input", "touchpad"], "drag_lock", false, ov)
        _assignLua("touchpadScrollFactor", content, ["hl.config", "input", "touchpad"], "scroll_factor", 1.0, ov)

        // Tablet & Touchdevice
        _assignLua("tabletEnabled", content, ["hl.config", "input", "tablet"], "enabled", true, ov)
        _assignLua("tabletRelativeInput", content, ["hl.config", "input", "tablet"], "relative_input", false, ov)
        _assignLua("tabletLeftHanded", content, ["hl.config", "input", "tablet"], "left_handed", false, ov)
        _assignLua("touchdeviceEnabled", content, ["hl.config", "input", "touchdevice"], "enabled", true, ov)

        // Cursor
        var rawHw = _readLuaField(content, ["hl.config", "cursor"], "no_hardware_cursors", undefined)
        if (rawHw !== undefined || !ov) {
            if (rawHw === undefined) rawHw = 1
            if (typeof rawHw === "boolean") rawHw = rawHw ? 1 : 0
            _assignIfChanged("cursorNoHardwareCursors", rawHw)
        }
        _assignLua("cursorEnableHyprcursor", content, ["hl.config", "cursor"], "enable_hyprcursor", true, ov)
        _assignLua("cursorSyncGsettingsTheme", content, ["hl.config", "cursor"], "sync_gsettings_theme", true, ov)
        _assignLua("cursorInactiveTimeout", content, ["hl.config", "cursor"], "inactive_timeout", 0, ov)
        _assignLua("cursorHideOnKeyPress", content, ["hl.config", "cursor"], "hide_on_key_press", false, ov)
        _assignLua("cursorHideOnTouch", content, ["hl.config", "cursor"], "hide_on_touch", true, ov)
        _assignLua("cursorHideOnTablet", content, ["hl.config", "cursor"], "hide_on_tablet", false, ov)
        _assignLua("cursorNoWarps", content, ["hl.config", "cursor"], "no_warps", false, ov)
        _assignLua("cursorWarpOnMonitorChange", content, ["hl.config", "cursor"], "warp_on_monitor_change", -1, ov)
        _assignLua("cursorWarpOnChangeWorkspace", content, ["hl.config", "cursor"], "warp_on_change_workspace", 0, ov)
        _assignLua("cursorWarpOnToggleSpecial", content, ["hl.config", "cursor"], "warp_on_toggle_special", 0, ov)
        _assignLua("cursorPersistentWarps", content, ["hl.config", "cursor"], "persistent_warps", false, ov)
        _assignLua("cursorWarpBackAfterNonMouse", content, ["hl.config", "cursor"], "warp_back_after_non_mouse_input", false, ov)
        _assignLua("cursorZoomFactor", content, ["hl.config", "cursor"], "zoom_factor", 1.0, ov)
        _assignLua("cursorZoomRigid", content, ["hl.config", "cursor"], "zoom_rigid", false, ov)

        // Gestures
        _assignLua("workspaceSwipeForever", content, ["hl.config", "gestures"], "workspace_swipe_forever", false, ov)
        _assignLua("workspaceSwipeCancelRatio", content, ["hl.config", "gestures"], "workspace_swipe_cancel_ratio", 0.5, ov)
        _assignLua("workspaceSwipeMinSpeed", content, ["hl.config", "gestures"], "workspace_swipe_min_speed_to_force", 20, ov)
        _assignLua("workspaceSwipeDirectionLock", content, ["hl.config", "gestures"], "workspace_swipe_direction_lock", true, ov)
        _assignLua("workspaceSwipeUseR", content, ["hl.config", "gestures"], "workspace_swipe_use_r", false, ov)
        _assignLua("workspaceSwipeDistance", content, ["hl.config", "gestures"], "workspace_swipe_distance", 300, ov)
        _assignLua("workspaceSwipeInvert", content, ["hl.config", "gestures"], "workspace_swipe_invert", true, ov)
        _assignLua("workspaceSwipeCreateNew", content, ["hl.config", "gestures"], "workspace_swipe_create_new", true, ov)

        var mGestureCall = content.match(/^\s*(--)?\s*hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace"/m)
        if (mGestureCall) {
            var swipeVal = !mGestureCall[1]
            if (!ov) _baseDefaults["workspaceSwipe"] = swipeVal
            _assignIfChanged("workspaceSwipe", swipeVal)
        }
    }

    function parseWindows(content, isOverlay) {
        if (!content) return
        var ov = !!isOverlay

        // Ecosystem
        _assignLua("noUpdateNews", content, ["hl.config", "ecosystem"], "no_update_news", true, ov)
        _assignLua("noDonationNag", content, ["hl.config", "ecosystem"], "no_donation_nag", true, ov)
        _assignLua("enforcePermissions", content, ["hl.config", "ecosystem"], "enforce_permissions", false, ov)

        // XWayland
        _assignLua("xwaylandEnabled", content, ["hl.config", "xwayland"], "enabled", true, ov)
        _assignLua("xwaylandZeroScaling", content, ["hl.config", "xwayland"], "force_zero_scaling", true, ov)
        _assignLua("xwaylandUseNearestNeighbor", content, ["hl.config", "xwayland"], "use_nearest_neighbor", true, ov)

        // Layers 0.57
        _assignLua("layersHogKeyboardFocus", content, ["hl.config", "layers"], "layers_hog_keyboard_focus", true, ov)
        _assignLua("allowNewTopLayersOverFullscreen", content, ["hl.config", "layers"], "allow_new_top_layers_over_existing_fullscreen", true, ov)

        // Render 0.57
        _assignLua("renderUseFp16", content, ["hl.config", "render"], "use_fp16", 2, ov)
        _assignLua("renderUseShaderBlurBlend", content, ["hl.config", "render"], "use_shader_blur_blend", false, ov)
        _assignLua("renderDirectScanout", content, ["hl.config", "render"], "direct_scanout", 0, ov)
        _assignLua("renderNewRenderScheduling", content, ["hl.config", "render"], "new_render_scheduling", false, ov)
        _assignLua("renderCmEnabled", content, ["hl.config", "render"], "cm_enabled", true, ov)
        _assignLua("renderCmAutoHdr", content, ["hl.config", "render"], "cm_auto_hdr", 0, ov)

        // Debug VFR
        _assignLua("debugVfr", content, ["hl.config", "debug"], "vfr", true, ov)

        // Binds
        _assignLua("bindsWorkspaceBackAndForth", content, ["hl.config", "binds"], "workspace_back_and_forth", 0, ov)
        _assignLua("bindsAllowWorkspaceCycles", content, ["hl.config", "binds"], "allow_workspace_cycles", false, ov)
        _assignLua("bindsHideSpecialOnWorkspaceChange", content, ["hl.config", "binds"], "hide_special_on_workspace_change", false, ov)
        _assignLua("bindsMovefocusCyclesFullscreen", content, ["hl.config", "binds"], "movefocus_cycles_fullscreen", false, ov)

        // Misc
        _assignLua("enableAnrDialog", content, ["hl.config", "misc"], "enable_anr_dialog", false, ov)
        _assignLua("anrMissedPings", content, ["hl.config", "misc"], "anr_missed_pings", 3, ov)
        _assignLua("enableSwallow", content, ["hl.config", "misc"], "enable_swallow", true, ov)
        _assignLua("middleClickPaste", content, ["hl.config", "misc"], "middle_click_paste", true, ov)
        _assignLua("closeSpecialOnEmpty", content, ["hl.config", "misc"], "close_special_on_empty", true, ov)
        _assignLua("mouseMoveFocusesMonitor", content, ["hl.config", "misc"], "mouse_move_focuses_monitor", true, ov)
        _assignLua("sessionLockXray", content, ["hl.config", "misc"], "session_lock_xray", false, ov)
        _assignLua("focusOnActivate", content, ["hl.config", "misc"], "focus_on_activate", false, ov)
        _assignLua("animateManualResizes", content, ["hl.config", "misc"], "animate_manual_resizes", false, ov)
        _assignLua("animateMouseWindowdragging", content, ["hl.config", "misc"], "animate_mouse_windowdragging", false, ov)
        _assignLua("disableSplash", content, ["hl.config", "misc"], "disable_splash_rendering", true, ov)
    }

    function parseKeybindUsers() {
        if (root._keybindUserText) parseKeybindUser(root._keybindUserText)
        if (root._keybindLocalText) parseKeybindUser(root._keybindLocalText)
    }

    function parseKeybindUser(content) {
        if (!content) return
        var lines = content.split("\n")
        var lastName = ""
        for (var i = 0; i < lines.length; i++) {
            var l = lines[i].trim()
            if (l === "") continue
            if (l.startsWith("--Name:") || l.startsWith("-- Name:")) {
                var mName = l.match(/--\s*Name:\s*"([^"]*)"/)
                if (mName) lastName = mName[1]
                continue
            }
            if (lastName !== "" && l.indexOf("hl.bind(") !== -1 && !l.startsWith("--")) {
                var mCmd = l.match(/hl\.dsp\.exec_cmd\(\s*(?:"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)'|\[\[([\s\S]*?)\]\])\s*\)/)
                if (mCmd) {
                    var val = mCmd[1] !== undefined ? mCmd[1].replace(/\\"/g, '"').replace(/\\\\/g, '\\')
                            : (mCmd[2] !== undefined ? mCmd[2].replace(/\\'/g, "'").replace(/\\\\/g, '\\') : mCmd[3])
                    if (lastName === "config.shortcuts.browser") _assignIfChanged("browser", val)
                    else if (lastName === "config.shortcuts.mail") _assignIfChanged("mail", val)
                    else if (lastName === "config.shortcuts.terminal") _assignIfChanged("terminal", val)
                    else if (lastName === "config.shortcuts.filemanager") _assignIfChanged("fileManager", val)
                    else if (lastName === "config.shortcuts.calculator") _assignIfChanged("calculator", val)
                    else if (lastName === "config.shortcuts.tools") _assignIfChanged("tools", val)
                    else if (lastName === "config.shortcuts.taskmanager") _assignIfChanged("taskManager", val)
                }
                lastName = ""
            }
        }
    }

    // Flags de suciedad para Copy-on-Write selectivo hacia local/{theme,input,windows}.local.lua
    property bool _dirtyTheme: false
    property bool _dirtyInput: false
    property bool _dirtyWindows: false

    // Timer unificado de debounce para escritura atómica en ~/.config/hypr/local/*.local.lua
    property Timer writeLocalTimer: Timer {
        interval: 180
        repeat: false
        onTriggered: root._performWriteLocal()
    }

    property Timer reenableThemeLocalWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: themeLocalFile.watchChanges = true
    }

    property Timer reenableInputLocalWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: inputLocalFile.watchChanges = true
    }

    property Timer reenableWindowsLocalWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: windowsLocalFile.watchChanges = true
    }

    function flushAllWrites() {
        if (writeLocalTimer.running) {
            writeLocalTimer.stop()
            _performWriteLocal()
        }
    }

    // Métodos de Escritura (Copy-on-Write hacia local/*.local.lua)
    function writeTheme() {
        if (root._loading) return
        root._dirtyTheme = true
        writeLocalTimer.restart()
    }

    function writeInput() {
        if (root._loading) return
        root._dirtyInput = true
        writeLocalTimer.restart()
    }

    function writeWindows() {
        if (root._loading) return
        root._dirtyWindows = true
        writeLocalTimer.restart()
    }

    function _valsEqual(rawOrTyped, currentVal, kind, fallbackVal) {
        if (kind === "color") {
            return _hyprColorToQtHex(rawOrTyped, fallbackVal).toLowerCase() === String(currentVal).toLowerCase()
        } else if (kind === "number") {
            var numA = typeof rawOrTyped === "boolean" ? (rawOrTyped ? 1 : 0) : Number(rawOrTyped)
            return Math.abs(numA - Number(currentVal)) <= 1e-5
        } else if (kind === "bool") {
            return Boolean(rawOrTyped) === Boolean(currentVal)
        }
        return String(rawOrTyped) === String(currentVal)
    }

    function _writeLocalField(dstSrc, propName, path, key, valStr, currentVal, fallbackVal, kind) {
        var existing = _readLuaField(dstSrc, path, key, undefined)
        var baseDef = getBaseDefault(propName, fallbackVal)
        if (existing !== undefined) {
            if (_valsEqual(existing, currentVal, kind, baseDef)) return dstSrc
            return _writeLuaField(dstSrc, path, key, valStr)
        }
        if (!_valsEqual(baseDef, currentVal, kind, fallbackVal)) {
            return _writeLuaField(dstSrc, path, key, valStr)
        }
        return dstSrc
    }

    function _performWriteLocal() {
        if (root._loading) return

        var writeThemeNow = root._dirtyTheme
        var writeInputNow = root._dirtyInput
        var writeWindowsNow = root._dirtyWindows
        root._dirtyTheme = false
        root._dirtyInput = false
        root._dirtyWindows = false

        if (!writeThemeNow && !writeInputNow && !writeWindowsNow) return

        root._ensureLocalDir()
        var didWrite = false

        if (writeThemeNow) {
            var origThemeLocal = themeLocalFile.text() || ""
            var themeContent = origThemeLocal.trim() !== ""
                ? origThemeLocal
                : "-- Overrides locales (editado por CripertoShell)\nhl.config({\n})\n"

            // General
            themeContent = _writeLocalField(themeContent, "borderSize", ["hl.config", "general"], "border_size", borderSize, borderSize, 0, "number")
            themeContent = _writeLocalField(themeContent, "gapsIn", ["hl.config", "general"], "gaps_in", gapsIn, gapsIn, 3, "number")
            themeContent = _writeLocalField(themeContent, "gapsOut", ["hl.config", "general"], "gaps_out", gapsOut, gapsOut, 10, "number")
            themeContent = _writeLocalField(themeContent, "gapsWorkspaces", ["hl.config", "general"], "gaps_workspaces", gapsWorkspaces, gapsWorkspaces, 50, "number")
            themeContent = _writeLocalField(themeContent, "resizeOnBorder", ["hl.config", "general"], "resize_on_border", resizeOnBorder, resizeOnBorder, true, "bool")
            themeContent = _writeLocalField(themeContent, "extendBorderGrabArea", ["hl.config", "general"], "extend_border_grab_area", extendBorderGrabArea, extendBorderGrabArea, 15, "number")
            themeContent = _writeLocalField(themeContent, "hoverIconOnBorder", ["hl.config", "general"], "hover_icon_on_border", hoverIconOnBorder, hoverIconOnBorder, false, "bool")
            themeContent = _writeLocalField(themeContent, "allowTearing", ["hl.config", "general"], "allow_tearing", allowTearing, allowTearing, true, "bool")
            themeContent = _writeLocalField(themeContent, "noFocusFallback", ["hl.config", "general"], "no_focus_fallback", noFocusFallback, noFocusFallback, false, "bool")
            themeContent = _writeLocalField(themeContent, "layout", ["hl.config", "general"], "layout", "\"" + layout + "\"", layout, "dwindle", "string")

            // Snap
            themeContent = _writeLocalField(themeContent, "snapEnabled", ["hl.config", "general", "snap"], "enabled", snapEnabled, snapEnabled, false, "bool")
            themeContent = _writeLocalField(themeContent, "snapWindowGap", ["hl.config", "general", "snap"], "window_gap", snapWindowGap, snapWindowGap, 10, "number")
            themeContent = _writeLocalField(themeContent, "snapMonitorGap", ["hl.config", "general", "snap"], "monitor_gap", snapMonitorGap, snapMonitorGap, 10, "number")
            themeContent = _writeLocalField(themeContent, "snapBorderOverlap", ["hl.config", "general", "snap"], "border_overlap", snapBorderOverlap, snapBorderOverlap, false, "bool")
            themeContent = _writeLocalField(themeContent, "snapRespectGaps", ["hl.config", "general", "snap"], "respect_gaps", snapRespectGaps, snapRespectGaps, false, "bool")

            // Decoration
            themeContent = _writeLocalField(themeContent, "rounding", ["hl.config", "decoration"], "rounding", rounding, rounding, 20, "number")
            themeContent = _writeLocalField(themeContent, "roundingPower", ["hl.config", "decoration"], "rounding_power", roundingPower.toFixed(2), roundingPower, 2.0, "number")
            themeContent = _writeLocalField(themeContent, "activeOpacity", ["hl.config", "decoration"], "active_opacity", activeOpacity.toFixed(2), activeOpacity, 1.0, "number")
            themeContent = _writeLocalField(themeContent, "inactiveOpacity", ["hl.config", "decoration"], "inactive_opacity", inactiveOpacity.toFixed(2), inactiveOpacity, 1.0, "number")
            themeContent = _writeLocalField(themeContent, "fullscreenOpacity", ["hl.config", "decoration"], "fullscreen_opacity", fullscreenOpacity.toFixed(2), fullscreenOpacity, 1.0, "number")
            themeContent = _writeLocalField(themeContent, "dimInactive", ["hl.config", "decoration"], "dim_inactive", dimInactive, dimInactive, false, "bool")
            themeContent = _writeLocalField(themeContent, "dimStrength", ["hl.config", "decoration"], "dim_strength", dimStrength.toFixed(2), dimStrength, 0.5, "number")
            themeContent = _writeLocalField(themeContent, "dimSpecial", ["hl.config", "decoration"], "dim_special", dimSpecial.toFixed(2), dimSpecial, 0.2, "number")
            themeContent = _writeLocalField(themeContent, "dimAround", ["hl.config", "decoration"], "dim_around", dimAround.toFixed(2), dimAround, 0.4, "number")
            themeContent = _writeLocalField(themeContent, "dimModal", ["hl.config", "decoration"], "dim_modal", dimModal, dimModal, true, "bool")
            themeContent = _writeLocalField(themeContent, "borderPartOfWindow", ["hl.config", "decoration"], "border_part_of_window", borderPartOfWindow, borderPartOfWindow, true, "bool")
            themeContent = _writeLocalField(themeContent, "screenShader", ["hl.config", "decoration"], "screen_shader", "\"" + screenShader + "\"", screenShader, "", "string")

            // Shadows
            themeContent = _writeLocalField(themeContent, "shadowEnabled", ["hl.config", "decoration", "shadow"], "enabled", shadowEnabled, shadowEnabled, false, "bool")
            themeContent = _writeLocalField(themeContent, "shadowRange", ["hl.config", "decoration", "shadow"], "range", shadowRange, shadowRange, 4, "number")
            themeContent = _writeLocalField(themeContent, "shadowRenderPower", ["hl.config", "decoration", "shadow"], "render_power", shadowRenderPower, shadowRenderPower, 3, "number")
            themeContent = _writeLocalField(themeContent, "shadowScale", ["hl.config", "decoration", "shadow"], "scale", shadowScale.toFixed(2), shadowScale, 1.0, "number")
            themeContent = _writeLocalField(themeContent, "shadowSharp", ["hl.config", "decoration", "shadow"], "sharp", shadowSharp, shadowSharp, false, "bool")
            themeContent = _writeLocalField(themeContent, "shadowColor", ["hl.config", "decoration", "shadow"], "color", "\"" + _qtHexToHyprRgba(shadowColor) + "\"", shadowColor, "#ee1a1a1a", "color")

            // Blur Base
            themeContent = _writeLocalField(themeContent, "blurEnabled", ["hl.config", "decoration", "blur"], "enabled", blurEnabled, blurEnabled, true, "bool")
            themeContent = _writeLocalField(themeContent, "blurVariant", ["hl.config", "decoration", "blur"], "variant", "\"" + blurVariant + "\"", blurVariant, "kawase", "string")
            themeContent = _writeLocalField(themeContent, "blurProportional", ["hl.config", "decoration", "blur"], "proportional", blurProportional, blurProportional, false, "bool")
            themeContent = _writeLocalField(themeContent, "blurSize", ["hl.config", "decoration", "blur"], "size", blurSize, blurSize, 3, "number")
            themeContent = _writeLocalField(themeContent, "blurPasses", ["hl.config", "decoration", "blur"], "passes", blurPasses, blurPasses, 3, "number")
            themeContent = _writeLocalField(themeContent, "blurIgnoreOpacity", ["hl.config", "decoration", "blur"], "ignore_opacity", blurIgnoreOpacity, blurIgnoreOpacity, true, "bool")
            themeContent = _writeLocalField(themeContent, "blurNewOptimizations", ["hl.config", "decoration", "blur"], "new_optimizations", blurNewOptimizations, blurNewOptimizations, true, "bool")
            themeContent = _writeLocalField(themeContent, "blurXray", ["hl.config", "decoration", "blur"], "xray", blurXray, blurXray, false, "bool")
            themeContent = _writeLocalField(themeContent, "blurNoise", ["hl.config", "decoration", "blur"], "noise", blurNoise.toFixed(5), blurNoise, 0.01157, "number")
            themeContent = _writeLocalField(themeContent, "blurContrast", ["hl.config", "decoration", "blur"], "contrast", blurContrast.toFixed(3), blurContrast, 0.947, "number")
            themeContent = _writeLocalField(themeContent, "blurBrightness", ["hl.config", "decoration", "blur"], "brightness", blurBrightness.toFixed(3), blurBrightness, 0.899, "number")
            themeContent = _writeLocalField(themeContent, "blurVibrancy", ["hl.config", "decoration", "blur"], "vibrancy", blurVibrancy.toFixed(3), blurVibrancy, 0.296, "number")
            themeContent = _writeLocalField(themeContent, "blurVibrancyDarkness", ["hl.config", "decoration", "blur"], "vibrancy_darkness", blurVibrancyDarkness.toFixed(1), blurVibrancyDarkness, 0.1, "number")
            themeContent = _writeLocalField(themeContent, "blurSpecial", ["hl.config", "decoration", "blur"], "special", blurSpecial, blurSpecial, true, "bool")
            themeContent = _writeLocalField(themeContent, "blurPopups", ["hl.config", "decoration", "blur"], "popups", blurPopups, blurPopups, true, "bool")
            themeContent = _writeLocalField(themeContent, "blurPopupsIgnorealpha", ["hl.config", "decoration", "blur"], "popups_ignorealpha", blurPopupsIgnorealpha.toFixed(1), blurPopupsIgnorealpha, 0.2, "number")
            themeContent = _writeLocalField(themeContent, "blurInputMethods", ["hl.config", "decoration", "blur"], "input_methods", blurInputMethods, blurInputMethods, false, "bool")
            themeContent = _writeLocalField(themeContent, "blurInputMethodsIgnorealpha", ["hl.config", "decoration", "blur"], "input_methods_ignorealpha", blurInputMethodsIgnorealpha.toFixed(1), blurInputMethodsIgnorealpha, 0.2, "number")

            // Blur Glass (Frost, Prism, Drops, Heat Shimmer, Aurora)
            var usesGlass = ["frost", "prism", "drops", "heat_shimmer", "aurora"].indexOf(blurVariant) !== -1
            if (usesGlass || _readLuaField(themeContent, ["hl.config", "decoration", "blur", "glass"], "size", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "blurGlassSize", ["hl.config", "decoration", "blur", "glass"], "size", blurGlassSize, blurGlassSize, 40, "number")
                themeContent = _writeLocalField(themeContent, "blurGlassRefraction", ["hl.config", "decoration", "blur", "glass"], "refraction", blurGlassRefraction.toFixed(1), blurGlassRefraction, 20.0, "number")
                themeContent = _writeLocalField(themeContent, "blurGlassRoughness", ["hl.config", "decoration", "blur", "glass"], "roughness", blurGlassRoughness.toFixed(2), blurGlassRoughness, 1.0, "number")
            }
            if (blurVariant === "drops" || _readLuaField(themeContent, ["hl.config", "decoration", "blur", "drops"], "speed", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "blurDropsSpeed", ["hl.config", "decoration", "blur", "drops"], "speed", blurDropsSpeed.toFixed(1), blurDropsSpeed, 3.0, "number")
            }
            if (blurVariant === "heat_shimmer" || _readLuaField(themeContent, ["hl.config", "decoration", "blur", "heat_shimmer"], "speed", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "blurHeatShimmerSpeed", ["hl.config", "decoration", "blur", "heat_shimmer"], "speed", blurHeatShimmerSpeed.toFixed(1), blurHeatShimmerSpeed, 1.0, "number")
            }

            // Blur Acrylic
            if (blurVariant === "acrylic" || _readLuaField(themeContent, ["hl.config", "decoration", "blur", "acrylic"], "refraction", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "blurAcrylicRefraction", ["hl.config", "decoration", "blur", "acrylic"], "refraction", blurAcrylicRefraction.toFixed(1), blurAcrylicRefraction, 24.0, "number")
                themeContent = _writeLocalField(themeContent, "blurAcrylicBulb", ["hl.config", "decoration", "blur", "acrylic"], "bulb", blurAcrylicBulb, blurAcrylicBulb, 48, "number")
                themeContent = _writeLocalField(themeContent, "blurAcrylicClarity", ["hl.config", "decoration", "blur", "acrylic"], "clarity", blurAcrylicClarity.toFixed(2), blurAcrylicClarity, 0.82, "number")
                themeContent = _writeLocalField(themeContent, "blurAcrylicAberration", ["hl.config", "decoration", "blur", "acrylic"], "aberration", blurAcrylicAberration.toFixed(3), blurAcrylicAberration, 0.025, "number")
                themeContent = _writeLocalField(themeContent, "blurAcrylicTint", ["hl.config", "decoration", "blur", "acrylic"], "tint", "\"" + _qtHexToHyprRgba(blurAcrylicTint) + "\"", blurAcrylicTint, "#14eef5ff", "color")
            }

            // Blur Aurora
            if (blurVariant === "aurora" || _readLuaField(themeContent, ["hl.config", "decoration", "blur", "aurora"], "speed", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "blurAuroraSpeed", ["hl.config", "decoration", "blur", "aurora"], "speed", blurAuroraSpeed.toFixed(1), blurAuroraSpeed, 1.0, "number")
                themeContent = _writeLocalField(themeContent, "blurAuroraIntensity", ["hl.config", "decoration", "blur", "aurora"], "intensity", blurAuroraIntensity.toFixed(2), blurAuroraIntensity, 0.35, "number")
                themeContent = _writeLocalField(themeContent, "blurAuroraColor1", ["hl.config", "decoration", "blur", "aurora"], "color1", "\"" + _qtHexToHyprRgba(blurAuroraColor1) + "\"", blurAuroraColor1, "#29f0a0ff", "color")
                themeContent = _writeLocalField(themeContent, "blurAuroraColor2", ["hl.config", "decoration", "blur", "aurora"], "color2", "\"" + _qtHexToHyprRgba(blurAuroraColor2) + "\"", blurAuroraColor2, "#7a4dffff", "color")
            }

            // Blur Haze
            if (blurVariant === "haze" || _readLuaField(themeContent, ["hl.config", "decoration", "blur", "haze"], "intensity", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "blurHazeIntensity", ["hl.config", "decoration", "blur", "haze"], "intensity", blurHazeIntensity.toFixed(2), blurHazeIntensity, 0.35, "number")
                themeContent = _writeLocalField(themeContent, "blurHazeIridescence", ["hl.config", "decoration", "blur", "haze"], "iridescence", blurHazeIridescence.toFixed(2), blurHazeIridescence, 0.70, "number")
            }

            // Blur Ripple
            if (blurVariant === "ripple" || _readLuaField(themeContent, ["hl.config", "decoration", "blur", "ripple"], "strength", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "blurRippleStrength", ["hl.config", "decoration", "blur", "ripple"], "strength", blurRippleStrength.toFixed(1), blurRippleStrength, 30.0, "number")
                themeContent = _writeLocalField(themeContent, "blurRippleRadius", ["hl.config", "decoration", "blur", "ripple"], "radius", blurRippleRadius, blurRippleRadius, 400, "number")
                themeContent = _writeLocalField(themeContent, "blurRippleWidth", ["hl.config", "decoration", "blur", "ripple"], "width", blurRippleWidth, blurRippleWidth, 32, "number")
                themeContent = _writeLocalField(themeContent, "blurRippleDuration", ["hl.config", "decoration", "blur", "ripple"], "duration", blurRippleDuration.toFixed(2), blurRippleDuration, 0.45, "number")
            }

            // Blur Water
            if (blurVariant === "water" || _readLuaField(themeContent, ["hl.config", "decoration", "blur", "water"], "strength", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "blurWaterStrength", ["hl.config", "decoration", "blur", "water"], "strength", blurWaterStrength.toFixed(1), blurWaterStrength, 32.0, "number")
                themeContent = _writeLocalField(themeContent, "blurWaterRadius", ["hl.config", "decoration", "blur", "water"], "radius", blurWaterRadius, blurWaterRadius, 20, "number")
                themeContent = _writeLocalField(themeContent, "blurWaterSpeed", ["hl.config", "decoration", "blur", "water"], "speed", blurWaterSpeed.toFixed(2), blurWaterSpeed, 0.76, "number")
                themeContent = _writeLocalField(themeContent, "blurWaterDamping", ["hl.config", "decoration", "blur", "water"], "damping", blurWaterDamping.toFixed(2), blurWaterDamping, 0.95, "number")
                themeContent = _writeLocalField(themeContent, "blurWaterDuration", ["hl.config", "decoration", "blur", "water"], "duration", blurWaterDuration.toFixed(1), blurWaterDuration, 12.0, "number")
            }

            // Blur Fluid Jar
            if (blurVariant === "fluid_jar" || _readLuaField(themeContent, ["hl.config", "decoration", "blur", "fluid_jar"], "speed", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "blurFluidJarColor", ["hl.config", "decoration", "blur", "fluid_jar"], "color", "\"" + _qtHexToHyprRgba(blurFluidJarColor) + "\"", blurFluidJarColor, "#cc3399ff", "color")
                themeContent = _writeLocalField(themeContent, "blurFluidJarSpeed", ["hl.config", "decoration", "blur", "fluid_jar"], "speed", blurFluidJarSpeed.toFixed(1), blurFluidJarSpeed, 3.7, "number")
                themeContent = _writeLocalField(themeContent, "blurFluidJarFillAmount", ["hl.config", "decoration", "blur", "fluid_jar"], "fill_amount", blurFluidJarFillAmount.toFixed(2), blurFluidJarFillAmount, 0.5, "number")
                themeContent = _writeLocalField(themeContent, "blurFluidJarMass", ["hl.config", "decoration", "blur", "fluid_jar"], "mass", blurFluidJarMass.toFixed(1), blurFluidJarMass, 1.4, "number")
                themeContent = _writeLocalField(themeContent, "blurFluidJarPrecision", ["hl.config", "decoration", "blur", "fluid_jar"], "precision", blurFluidJarPrecision.toFixed(1), blurFluidJarPrecision, 2.0, "number")
                themeContent = _writeLocalField(themeContent, "blurFluidJarTurbulence", ["hl.config", "decoration", "blur", "fluid_jar"], "turbulence", blurFluidJarTurbulence.toFixed(1), blurFluidJarTurbulence, 1.2, "number")
                themeContent = _writeLocalField(themeContent, "blurFluidJarDistortion", ["hl.config", "decoration", "blur", "fluid_jar"], "distortion", blurFluidJarDistortion.toFixed(1), blurFluidJarDistortion, 8.0, "number")
            }

            // Effects 0.57: Wobble
            if (wobbleEnabled || _readLuaField(themeContent, ["hl.config", "decoration", "wobble"], "enabled", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "wobbleEnabled", ["hl.config", "decoration", "wobble"], "enabled", wobbleEnabled, wobbleEnabled, false, "bool")
                themeContent = _writeLocalField(themeContent, "wobbleMesh", ["hl.config", "decoration", "wobble"], "mesh", wobbleMesh, wobbleMesh, 12, "number")
                themeContent = _writeLocalField(themeContent, "wobbleStiffness", ["hl.config", "decoration", "wobble"], "stiffness", wobbleStiffness, wobbleStiffness, 200, "number")
                themeContent = _writeLocalField(themeContent, "wobbleDamping", ["hl.config", "decoration", "wobble"], "damping", wobbleDamping, wobbleDamping, 12, "number")
                themeContent = _writeLocalField(themeContent, "wobbleMass", ["hl.config", "decoration", "wobble"], "mass", wobbleMass.toFixed(1), wobbleMass, 1.0, "number")
                themeContent = _writeLocalField(themeContent, "wobbleIntensity", ["hl.config", "decoration", "wobble"], "intensity", wobbleIntensity.toFixed(2), wobbleIntensity, 0.2, "number")
            }

            // Effects 0.57: Glow
            if (glowEnabled || _readLuaField(themeContent, ["hl.config", "decoration", "glow"], "enabled", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "glowEnabled", ["hl.config", "decoration", "glow"], "enabled", glowEnabled, glowEnabled, false, "bool")
                themeContent = _writeLocalField(themeContent, "glowRange", ["hl.config", "decoration", "glow"], "range", glowRange, glowRange, 10, "number")
                themeContent = _writeLocalField(themeContent, "glowRenderPower", ["hl.config", "decoration", "glow"], "render_power", glowRenderPower, glowRenderPower, 3, "number")
                themeContent = _writeLocalField(themeContent, "glowColor", ["hl.config", "decoration", "glow"], "color", "\"" + _qtHexToHyprRgba(glowColor) + "\"", glowColor, "#ee33ccff", "color")
                themeContent = _writeLocalField(themeContent, "glowColorInactive", ["hl.config", "decoration", "glow"], "color_inactive", "\"" + _qtHexToHyprRgba(glowColorInactive) + "\"", glowColorInactive, "#ffffffff", "color")
            }

            // Effects 0.57: Motion Blur
            if (motionBlurEnabled || _readLuaField(themeContent, ["hl.config", "decoration", "motion_blur"], "enabled", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "motionBlurEnabled", ["hl.config", "decoration", "motion_blur"], "enabled", motionBlurEnabled, motionBlurEnabled, false, "bool")
                themeContent = _writeLocalField(themeContent, "motionBlurSamples", ["hl.config", "decoration", "motion_blur"], "samples", motionBlurSamples, motionBlurSamples, 7, "number")
            }

            // Animations
            themeContent = _writeLocalField(themeContent, "animationsEnabled", ["hl.config", "animations"], "enabled", animationsEnabled, animationsEnabled, true, "bool")
            themeContent = _writeLocalField(themeContent, "animationsWorkspaceWraparound", ["hl.config", "animations"], "workspace_wraparound", animationsWorkspaceWraparound, animationsWorkspaceWraparound, false, "bool")

            // Dwindle
            themeContent = _writeLocalField(themeContent, "preserveSplit", ["hl.config", "dwindle"], "preserve_split", preserveSplit, preserveSplit, true, "bool")
            themeContent = _writeLocalField(themeContent, "smartSplit", ["hl.config", "dwindle"], "smart_split", smartSplit, smartSplit, false, "bool")
            themeContent = _writeLocalField(themeContent, "dwindleForceSplit", ["hl.config", "dwindle"], "force_split", dwindleForceSplit, dwindleForceSplit, 0, "number")
            themeContent = _writeLocalField(themeContent, "dwindleDefaultSplitRatio", ["hl.config", "dwindle"], "default_split_ratio", dwindleDefaultSplitRatio.toFixed(2), dwindleDefaultSplitRatio, 1.0, "number")
            themeContent = _writeLocalField(themeContent, "dwindleSmartResizing", ["hl.config", "dwindle"], "smart_resizing", dwindleSmartResizing, dwindleSmartResizing, true, "bool")
            themeContent = _writeLocalField(themeContent, "dwindlePreciseMouseMove", ["hl.config", "dwindle"], "precise_mouse_move", dwindlePreciseMouseMove, dwindlePreciseMouseMove, false, "bool")

            // Master
            themeContent = _writeLocalField(themeContent, "masterOrientation", ["hl.config", "master"], "orientation", "\"" + masterOrientation + "\"", masterOrientation, "left", "string")
            themeContent = _writeLocalField(themeContent, "masterMfact", ["hl.config", "master"], "mfact", masterMfact.toFixed(2), masterMfact, 0.55, "number")
            themeContent = _writeLocalField(themeContent, "masterNewStatus", ["hl.config", "master"], "new_status", "\"" + masterNewStatus + "\"", masterNewStatus, "master", "string")
            themeContent = _writeLocalField(themeContent, "masterNewOnTop", ["hl.config", "master"], "new_on_top", masterNewOnTop, masterNewOnTop, false, "bool")
            themeContent = _writeLocalField(themeContent, "masterSmartResizing", ["hl.config", "master"], "smart_resizing", masterSmartResizing, masterSmartResizing, true, "bool")
            themeContent = _writeLocalField(themeContent, "masterDropAtCursor", ["hl.config", "master"], "drop_at_cursor", masterDropAtCursor, masterDropAtCursor, true, "bool")

            // Scrolling
            if (layout === "scrolling" || _readLuaField(themeContent, ["hl.config", "scrolling"], "column_width", undefined) !== undefined) {
                themeContent = _writeLocalField(themeContent, "scrollingColumnWidth", ["hl.config", "scrolling"], "column_width", scrollingColumnWidth.toFixed(2), scrollingColumnWidth, 0.5, "number")
                themeContent = _writeLocalField(themeContent, "scrollingDirection", ["hl.config", "scrolling"], "direction", "\"" + scrollingDirection + "\"", scrollingDirection, "right", "string")
                themeContent = _writeLocalField(themeContent, "scrollingFocusFitMethod", ["hl.config", "scrolling"], "focus_fit_method", "\"" + scrollingFocusFitMethod + "\"", scrollingFocusFitMethod, "center", "string")
                themeContent = _writeLocalField(themeContent, "scrollingFollowFocus", ["hl.config", "scrolling"], "follow_focus", scrollingFollowFocus, scrollingFollowFocus, true, "bool")
                themeContent = _writeLocalField(themeContent, "scrollingWrapFocus", ["hl.config", "scrolling"], "wrap_focus", scrollingWrapFocus, scrollingWrapFocus, true, "bool")
            }

            // Misc in theme.lua
            themeContent = _writeLocalField(themeContent, "disableHyprlandLogo", ["hl.config", "misc"], "disable_hyprland_logo", disableHyprlandLogo, disableHyprlandLogo, true, "bool")

            if (themeContent !== origThemeLocal) {
                themeLocalFile.watchChanges = false
                themeLocalFile.setText(themeContent)
                reenableThemeLocalWatcherTimer.restart()
                didWrite = true
            }
        }

        if (writeInputNow) {
            var origInputLocal = inputLocalFile.text() || ""
            var inputContent = origInputLocal.trim() !== ""
                ? origInputLocal
                : "-- Overrides locales (editado por CripertoShell)\nhl.config({\n    input = {\n    },\n})\n"

            // Input
            inputContent = _writeLocalField(inputContent, "kbLayout", ["hl.config", "input"], "kb_layout", "\"" + kbLayout + "\"", kbLayout, "us,es", "string")
            inputContent = _writeLocalField(inputContent, "kbOptions", ["hl.config", "input"], "kb_options", "\"" + kbOptions + "\"", kbOptions, "grp:win_space_toggle", "string")
            inputContent = _writeLocalField(inputContent, "followMouse", ["hl.config", "input"], "follow_mouse", followMouse, followMouse, 1, "number")
            inputContent = _writeLocalField(inputContent, "followMouseShrink", ["hl.config", "input"], "follow_mouse_shrink", followMouseShrink, followMouseShrink, 0, "number")
            inputContent = _writeLocalField(inputContent, "sensitivity", ["hl.config", "input"], "sensitivity", sensitivity.toFixed(2), sensitivity, 0.0, "number")
            inputContent = _writeLocalField(inputContent, "accelProfile", ["hl.config", "input"], "accel_profile", "\"" + accelProfile + "\"", accelProfile, "flat", "string")
            inputContent = _writeLocalField(inputContent, "forceNoAccel", ["hl.config", "input"], "force_no_accel", forceNoAccel, forceNoAccel, true, "bool")
            inputContent = _writeLocalField(inputContent, "scrollFactor", ["hl.config", "input"], "scroll_factor", scrollFactor.toFixed(2), scrollFactor, 1.0, "number")
            inputContent = _writeLocalField(inputContent, "leftHanded", ["hl.config", "input"], "left_handed", leftHanded, leftHanded, false, "bool")
            inputContent = _writeLocalField(inputContent, "mouseRefocus", ["hl.config", "input"], "mouse_refocus", mouseRefocus, mouseRefocus, false, "bool")
            inputContent = _writeLocalField(inputContent, "numlockByDefault", ["hl.config", "input"], "numlock_by_default", numlockByDefault, numlockByDefault, false, "bool")
            inputContent = _writeLocalField(inputContent, "repeatRate", ["hl.config", "input"], "repeat_rate", repeatRate, repeatRate, 25, "number")
            inputContent = _writeLocalField(inputContent, "repeatDelay", ["hl.config", "input"], "repeat_delay", repeatDelay, repeatDelay, 600, "number")
            inputContent = _writeLocalField(inputContent, "swallowFocusClick", ["hl.config", "input"], "swallow_focus_click", swallowFocusClick, swallowFocusClick, false, "bool")
            inputContent = _writeLocalField(inputContent, "focusOnClose", ["hl.config", "input"], "focus_on_close", focusOnClose, focusOnClose, 0, "number")
            inputContent = _writeLocalField(inputContent, "specialFallthrough", ["hl.config", "input"], "special_fallthrough", specialFallthrough, specialFallthrough, false, "bool")

            // Touchpad
            inputContent = _writeLocalField(inputContent, "naturalScroll", ["hl.config", "input", "touchpad"], "natural_scroll", naturalScroll, naturalScroll, false, "bool")
            inputContent = _writeLocalField(inputContent, "tapToClick", ["hl.config", "input", "touchpad"], "tap_to_click", tapToClick, tapToClick, true, "bool")
            inputContent = _writeLocalField(inputContent, "disableWhileTyping", ["hl.config", "input", "touchpad"], "disable_while_typing", disableWhileTyping, disableWhileTyping, true, "bool")
            inputContent = _writeLocalField(inputContent, "touchpadClickfinger", ["hl.config", "input", "touchpad"], "clickfinger_behavior", touchpadClickfinger, touchpadClickfinger, false, "bool")
            inputContent = _writeLocalField(inputContent, "touchpadTapAndDrag", ["hl.config", "input", "touchpad"], "tap_and_drag", touchpadTapAndDrag, touchpadTapAndDrag, true, "bool")
            inputContent = _writeLocalField(inputContent, "touchpadMiddleButtonEmulation", ["hl.config", "input", "touchpad"], "middle_button_emulation", touchpadMiddleButtonEmulation, touchpadMiddleButtonEmulation, false, "bool")
            inputContent = _writeLocalField(inputContent, "touchpadDrag3fg", ["hl.config", "input", "touchpad"], "drag_3fg", touchpadDrag3fg, touchpadDrag3fg, 0, "number")
            inputContent = _writeLocalField(inputContent, "touchpadDragLock", ["hl.config", "input", "touchpad"], "drag_lock", touchpadDragLock, touchpadDragLock, false, "bool")
            inputContent = _writeLocalField(inputContent, "touchpadScrollFactor", ["hl.config", "input", "touchpad"], "scroll_factor", touchpadScrollFactor.toFixed(2), touchpadScrollFactor, 1.0, "number")

            // Tablet & Touchdevice
            inputContent = _writeLocalField(inputContent, "tabletEnabled", ["hl.config", "input", "tablet"], "enabled", tabletEnabled, tabletEnabled, true, "bool")
            inputContent = _writeLocalField(inputContent, "tabletRelativeInput", ["hl.config", "input", "tablet"], "relative_input", tabletRelativeInput, tabletRelativeInput, false, "bool")
            inputContent = _writeLocalField(inputContent, "tabletLeftHanded", ["hl.config", "input", "tablet"], "left_handed", tabletLeftHanded, tabletLeftHanded, false, "bool")
            inputContent = _writeLocalField(inputContent, "touchdeviceEnabled", ["hl.config", "input", "touchdevice"], "enabled", touchdeviceEnabled, touchdeviceEnabled, true, "bool")

            // Cursor
            inputContent = _writeLocalField(inputContent, "cursorNoHardwareCursors", ["hl.config", "cursor"], "no_hardware_cursors", cursorNoHardwareCursors, cursorNoHardwareCursors, 1, "number")
            inputContent = _writeLocalField(inputContent, "cursorEnableHyprcursor", ["hl.config", "cursor"], "enable_hyprcursor", cursorEnableHyprcursor, cursorEnableHyprcursor, true, "bool")
            inputContent = _writeLocalField(inputContent, "cursorSyncGsettingsTheme", ["hl.config", "cursor"], "sync_gsettings_theme", cursorSyncGsettingsTheme, cursorSyncGsettingsTheme, true, "bool")
            inputContent = _writeLocalField(inputContent, "cursorInactiveTimeout", ["hl.config", "cursor"], "inactive_timeout", cursorInactiveTimeout, cursorInactiveTimeout, 0, "number")
            inputContent = _writeLocalField(inputContent, "cursorHideOnKeyPress", ["hl.config", "cursor"], "hide_on_key_press", cursorHideOnKeyPress, cursorHideOnKeyPress, false, "bool")
            inputContent = _writeLocalField(inputContent, "cursorHideOnTouch", ["hl.config", "cursor"], "hide_on_touch", cursorHideOnTouch, cursorHideOnTouch, true, "bool")
            inputContent = _writeLocalField(inputContent, "cursorHideOnTablet", ["hl.config", "cursor"], "hide_on_tablet", cursorHideOnTablet, cursorHideOnTablet, false, "bool")
            inputContent = _writeLocalField(inputContent, "cursorNoWarps", ["hl.config", "cursor"], "no_warps", cursorNoWarps, cursorNoWarps, false, "bool")
            inputContent = _writeLocalField(inputContent, "cursorWarpOnMonitorChange", ["hl.config", "cursor"], "warp_on_monitor_change", cursorWarpOnMonitorChange, cursorWarpOnMonitorChange, -1, "number")
            inputContent = _writeLocalField(inputContent, "cursorWarpOnChangeWorkspace", ["hl.config", "cursor"], "warp_on_change_workspace", cursorWarpOnChangeWorkspace, cursorWarpOnChangeWorkspace, 0, "number")
            inputContent = _writeLocalField(inputContent, "cursorWarpOnToggleSpecial", ["hl.config", "cursor"], "warp_on_toggle_special", cursorWarpOnToggleSpecial, cursorWarpOnToggleSpecial, 0, "number")
            inputContent = _writeLocalField(inputContent, "cursorPersistentWarps", ["hl.config", "cursor"], "persistent_warps", cursorPersistentWarps, cursorPersistentWarps, false, "bool")
            inputContent = _writeLocalField(inputContent, "cursorWarpBackAfterNonMouse", ["hl.config", "cursor"], "warp_back_after_non_mouse_input", cursorWarpBackAfterNonMouse, cursorWarpBackAfterNonMouse, false, "bool")
            inputContent = _writeLocalField(inputContent, "cursorZoomFactor", ["hl.config", "cursor"], "zoom_factor", cursorZoomFactor.toFixed(1), cursorZoomFactor, 1.0, "number")
            inputContent = _writeLocalField(inputContent, "cursorZoomRigid", ["hl.config", "cursor"], "zoom_rigid", cursorZoomRigid, cursorZoomRigid, false, "bool")

            // Gestures
            inputContent = _writeLocalField(inputContent, "workspaceSwipeForever", ["hl.config", "gestures"], "workspace_swipe_forever", workspaceSwipeForever, workspaceSwipeForever, false, "bool")
            inputContent = _writeLocalField(inputContent, "workspaceSwipeCancelRatio", ["hl.config", "gestures"], "workspace_swipe_cancel_ratio", workspaceSwipeCancelRatio.toFixed(2), workspaceSwipeCancelRatio, 0.5, "number")
            inputContent = _writeLocalField(inputContent, "workspaceSwipeMinSpeed", ["hl.config", "gestures"], "workspace_swipe_min_speed_to_force", workspaceSwipeMinSpeed, workspaceSwipeMinSpeed, 20, "number")
            inputContent = _writeLocalField(inputContent, "workspaceSwipeDirectionLock", ["hl.config", "gestures"], "workspace_swipe_direction_lock", workspaceSwipeDirectionLock, workspaceSwipeDirectionLock, true, "bool")
            inputContent = _writeLocalField(inputContent, "workspaceSwipeUseR", ["hl.config", "gestures"], "workspace_swipe_use_r", workspaceSwipeUseR, workspaceSwipeUseR, false, "bool")
            inputContent = _writeLocalField(inputContent, "workspaceSwipeDistance", ["hl.config", "gestures"], "workspace_swipe_distance", workspaceSwipeDistance, workspaceSwipeDistance, 300, "number")
            inputContent = _writeLocalField(inputContent, "workspaceSwipeInvert", ["hl.config", "gestures"], "workspace_swipe_invert", workspaceSwipeInvert, workspaceSwipeInvert, true, "bool")
            inputContent = _writeLocalField(inputContent, "workspaceSwipeCreateNew", ["hl.config", "gestures"], "workspace_swipe_create_new", workspaceSwipeCreateNew, workspaceSwipeCreateNew, true, "bool")

            var mGesture = inputContent.match(/^\s*(--)?\s*hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace"/m)
            var baseSwipeDef = getBaseDefault("workspaceSwipe", true)
            if (mGesture) {
                if ((!mGesture[1]) !== workspaceSwipe) {
                    inputContent = inputContent.replace(/^(\s*)-{0,2}\s*(hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace")/m,
                        workspaceSwipe ? "$1$2" : "$1--$2")
                }
            } else if (workspaceSwipe !== baseSwipeDef) {
                var sepG = (inputContent.length > 0 && !inputContent.endsWith("\n")) ? "\n" : ""
                inputContent = inputContent + sepG + "\n" +
                    (workspaceSwipe
                        ? "hl.gesture({ fingers = 3, direction = \"horizontal\", action = \"workspace\" })\n"
                        : "--hl.gesture({ fingers = 3, direction = \"horizontal\", action = \"workspace\" })\n")
            }

            if (inputContent !== origInputLocal) {
                inputLocalFile.watchChanges = false
                inputLocalFile.setText(inputContent)
                reenableInputLocalWatcherTimer.restart()
                didWrite = true
            }
        }

        if (writeWindowsNow) {
            var origWindowsLocal = windowsLocalFile.text() || ""
            var windowsContent = origWindowsLocal.trim() !== ""
                ? origWindowsLocal
                : "-- Overrides locales (editado por CripertoShell)\nhl.config({\n})\n"

            // Ecosystem
            windowsContent = _writeLocalField(windowsContent, "noUpdateNews", ["hl.config", "ecosystem"], "no_update_news", noUpdateNews, noUpdateNews, true, "bool")
            windowsContent = _writeLocalField(windowsContent, "noDonationNag", ["hl.config", "ecosystem"], "no_donation_nag", noDonationNag, noDonationNag, true, "bool")
            windowsContent = _writeLocalField(windowsContent, "enforcePermissions", ["hl.config", "ecosystem"], "enforce_permissions", enforcePermissions, enforcePermissions, false, "bool")

            // XWayland
            windowsContent = _writeLocalField(windowsContent, "xwaylandEnabled", ["hl.config", "xwayland"], "enabled", xwaylandEnabled, xwaylandEnabled, true, "bool")
            windowsContent = _writeLocalField(windowsContent, "xwaylandZeroScaling", ["hl.config", "xwayland"], "force_zero_scaling", xwaylandZeroScaling, xwaylandZeroScaling, true, "bool")
            windowsContent = _writeLocalField(windowsContent, "xwaylandUseNearestNeighbor", ["hl.config", "xwayland"], "use_nearest_neighbor", xwaylandUseNearestNeighbor, xwaylandUseNearestNeighbor, true, "bool")

            // Layers 0.57
            windowsContent = _writeLocalField(windowsContent, "layersHogKeyboardFocus", ["hl.config", "layers"], "layers_hog_keyboard_focus", layersHogKeyboardFocus, layersHogKeyboardFocus, true, "bool")
            windowsContent = _writeLocalField(windowsContent, "allowNewTopLayersOverFullscreen", ["hl.config", "layers"], "allow_new_top_layers_over_existing_fullscreen", allowNewTopLayersOverFullscreen, allowNewTopLayersOverFullscreen, true, "bool")

            // Render 0.57
            windowsContent = _writeLocalField(windowsContent, "renderUseFp16", ["hl.config", "render"], "use_fp16", renderUseFp16, renderUseFp16, 2, "number")
            windowsContent = _writeLocalField(windowsContent, "renderUseShaderBlurBlend", ["hl.config", "render"], "use_shader_blur_blend", renderUseShaderBlurBlend, renderUseShaderBlurBlend, false, "bool")
            windowsContent = _writeLocalField(windowsContent, "renderDirectScanout", ["hl.config", "render"], "direct_scanout", renderDirectScanout, renderDirectScanout, 0, "number")
            windowsContent = _writeLocalField(windowsContent, "renderNewRenderScheduling", ["hl.config", "render"], "new_render_scheduling", renderNewRenderScheduling, renderNewRenderScheduling, false, "bool")
            windowsContent = _writeLocalField(windowsContent, "renderCmEnabled", ["hl.config", "render"], "cm_enabled", renderCmEnabled, renderCmEnabled, true, "bool")
            windowsContent = _writeLocalField(windowsContent, "renderCmAutoHdr", ["hl.config", "render"], "cm_auto_hdr", renderCmAutoHdr, renderCmAutoHdr, 0, "number")

            // Debug VFR
            windowsContent = _writeLocalField(windowsContent, "debugVfr", ["hl.config", "debug"], "vfr", debugVfr, debugVfr, true, "bool")

            // Binds
            windowsContent = _writeLocalField(windowsContent, "bindsWorkspaceBackAndForth", ["hl.config", "binds"], "workspace_back_and_forth", bindsWorkspaceBackAndForth, bindsWorkspaceBackAndForth, 0, "number")
            windowsContent = _writeLocalField(windowsContent, "bindsAllowWorkspaceCycles", ["hl.config", "binds"], "allow_workspace_cycles", bindsAllowWorkspaceCycles, bindsAllowWorkspaceCycles, false, "bool")
            windowsContent = _writeLocalField(windowsContent, "bindsHideSpecialOnWorkspaceChange", ["hl.config", "binds"], "hide_special_on_workspace_change", bindsHideSpecialOnWorkspaceChange, bindsHideSpecialOnWorkspaceChange, false, "bool")
            windowsContent = _writeLocalField(windowsContent, "bindsMovefocusCyclesFullscreen", ["hl.config", "binds"], "movefocus_cycles_fullscreen", bindsMovefocusCyclesFullscreen, bindsMovefocusCyclesFullscreen, false, "bool")

            // Misc
            windowsContent = _writeLocalField(windowsContent, "enableAnrDialog", ["hl.config", "misc"], "enable_anr_dialog", enableAnrDialog, enableAnrDialog, false, "bool")
            windowsContent = _writeLocalField(windowsContent, "anrMissedPings", ["hl.config", "misc"], "anr_missed_pings", anrMissedPings, anrMissedPings, 3, "number")
            windowsContent = _writeLocalField(windowsContent, "enableSwallow", ["hl.config", "misc"], "enable_swallow", enableSwallow, enableSwallow, true, "bool")
            windowsContent = _writeLocalField(windowsContent, "middleClickPaste", ["hl.config", "misc"], "middle_click_paste", middleClickPaste, middleClickPaste, true, "bool")
            windowsContent = _writeLocalField(windowsContent, "closeSpecialOnEmpty", ["hl.config", "misc"], "close_special_on_empty", closeSpecialOnEmpty, closeSpecialOnEmpty, true, "bool")
            windowsContent = _writeLocalField(windowsContent, "mouseMoveFocusesMonitor", ["hl.config", "misc"], "mouse_move_focuses_monitor", mouseMoveFocusesMonitor, mouseMoveFocusesMonitor, true, "bool")
            windowsContent = _writeLocalField(windowsContent, "sessionLockXray", ["hl.config", "misc"], "session_lock_xray", sessionLockXray, sessionLockXray, false, "bool")
            windowsContent = _writeLocalField(windowsContent, "focusOnActivate", ["hl.config", "misc"], "focus_on_activate", focusOnActivate, focusOnActivate, false, "bool")
            windowsContent = _writeLocalField(windowsContent, "animateManualResizes", ["hl.config", "misc"], "animate_manual_resizes", animateManualResizes, animateManualResizes, false, "bool")
            windowsContent = _writeLocalField(windowsContent, "animateMouseWindowdragging", ["hl.config", "misc"], "animate_mouse_windowdragging", animateMouseWindowdragging, animateMouseWindowdragging, false, "bool")
            windowsContent = _writeLocalField(windowsContent, "disableSplash", ["hl.config", "misc"], "disable_splash_rendering", disableSplash, disableSplash, true, "bool")

            if (windowsContent !== origWindowsLocal) {
                windowsLocalFile.watchChanges = false
                windowsLocalFile.setText(windowsContent)
                reenableWindowsLocalWatcherTimer.restart()
                didWrite = true
            }
        }

        if (didWrite) {
            triggerReload()
        }
    }

    onBlurProportionalChanged: {
        if (blurProportional && !renderUseShaderBlurBlend) {
            renderUseShaderBlurBlend = true
        }
        writeTheme()
    }

    readonly property var _themeProps: [
        "borderSize", "gapsIn", "gapsOut", "gapsWorkspaces", "resizeOnBorder", "extendBorderGrabArea",
        "hoverIconOnBorder", "allowTearing", "noFocusFallback", "layout",
        "rounding", "roundingPower", "activeOpacity", "inactiveOpacity", "fullscreenOpacity",
        "dimInactive", "dimStrength", "dimSpecial", "dimAround", "dimModal", "borderPartOfWindow", "screenShader",
        "snapEnabled", "snapWindowGap", "snapMonitorGap", "snapBorderOverlap", "snapRespectGaps",
        "shadowEnabled", "shadowRange", "shadowRenderPower", "shadowScale", "shadowSharp", "shadowColor",
        "blurEnabled", "blurVariant", "blurSize", "blurPasses", "blurNoise", "blurContrast", "blurBrightness",
        "blurVibrancy", "blurVibrancyDarkness", "blurIgnoreOpacity", "blurNewOptimizations", "blurXray",
        "blurSpecial", "blurPopups", "blurPopupsIgnorealpha", "blurInputMethods", "blurInputMethodsIgnorealpha",
        "blurGlassSize", "blurGlassRefraction", "blurGlassRoughness", "blurDropsSpeed", "blurHeatShimmerSpeed",
        "blurAcrylicRefraction", "blurAcrylicBulb", "blurAcrylicClarity", "blurAcrylicAberration", "blurAcrylicTint",
        "blurAuroraSpeed", "blurAuroraIntensity", "blurAuroraColor1", "blurAuroraColor2",
        "blurHazeIntensity", "blurHazeIridescence",
        "blurRippleStrength", "blurRippleRadius", "blurRippleWidth", "blurRippleDuration",
        "blurWaterStrength", "blurWaterRadius", "blurWaterSpeed", "blurWaterDamping", "blurWaterDuration",
        "blurFluidJarColor", "blurFluidJarSpeed", "blurFluidJarFillAmount", "blurFluidJarMass",
        "blurFluidJarPrecision", "blurFluidJarTurbulence", "blurFluidJarDistortion",
        "wobbleEnabled", "wobbleMesh", "wobbleStiffness", "wobbleDamping", "wobbleMass", "wobbleIntensity",
        "glowEnabled", "glowRange", "glowRenderPower", "glowColor", "glowColorInactive",
        "motionBlurEnabled", "motionBlurSamples",
        "animationsEnabled", "animationsWorkspaceWraparound",
        "preserveSplit", "smartSplit", "dwindleForceSplit", "dwindleDefaultSplitRatio", "dwindleSmartResizing", "dwindlePreciseMouseMove",
        "masterOrientation", "masterMfact", "masterNewStatus", "masterNewOnTop", "masterSmartResizing", "masterDropAtCursor",
        "scrollingColumnWidth", "scrollingDirection", "scrollingFocusFitMethod", "scrollingFollowFocus", "scrollingWrapFocus",
        "disableHyprlandLogo"
    ]

    readonly property var _inputProps: [
        "kbLayout", "kbOptions", "repeatRate", "repeatDelay", "numlockByDefault", "sensitivity", "accelProfile",
        "forceNoAccel", "leftHanded", "followMouse", "followMouseShrink", "mouseRefocus", "swallowFocusClick",
        "focusOnClose", "specialFallthrough",
        "naturalScroll", "tapToClick", "disableWhileTyping", "touchpadClickfinger", "touchpadTapAndDrag",
        "touchpadMiddleButtonEmulation", "touchpadDrag3fg", "touchpadDragLock", "touchpadScrollFactor",
        "tabletEnabled", "tabletRelativeInput", "tabletLeftHanded", "touchdeviceEnabled",
        "workspaceSwipe", "workspaceSwipeDistance", "workspaceSwipeInvert", "workspaceSwipeCreateNew",
        "workspaceSwipeForever", "workspaceSwipeCancelRatio", "workspaceSwipeMinSpeed", "workspaceSwipeDirectionLock", "workspaceSwipeUseR",
        "cursorEnableHyprcursor", "cursorSyncGsettingsTheme", "cursorNoHardwareCursors", "cursorInactiveTimeout",
        "cursorHideOnKeyPress", "cursorHideOnTouch", "cursorHideOnTablet", "cursorNoWarps",
        "cursorWarpOnMonitorChange", "cursorWarpOnChangeWorkspace", "cursorWarpOnToggleSpecial",
        "cursorPersistentWarps", "cursorWarpBackAfterNonMouse", "cursorZoomFactor", "cursorZoomRigid"
    ]

    readonly property var _windowsProps: [
        "noUpdateNews", "noDonationNag", "enforcePermissions",
        "xwaylandEnabled", "xwaylandZeroScaling", "xwaylandUseNearestNeighbor",
        "layersHogKeyboardFocus", "allowNewTopLayersOverFullscreen",
        "renderUseFp16", "renderUseShaderBlurBlend", "renderDirectScanout", "renderNewRenderScheduling", "renderCmEnabled", "renderCmAutoHdr",
        "debugVfr",
        "bindsWorkspaceBackAndForth", "bindsAllowWorkspaceCycles", "bindsHideSpecialOnWorkspaceChange", "bindsMovefocusCyclesFullscreen",
        "enableAnrDialog", "anrMissedPings", "enableSwallow", "middleClickPaste", "closeSpecialOnEmpty",
        "mouseMoveFocusesMonitor", "sessionLockXray", "focusOnActivate", "animateManualResizes",
        "animateMouseWindowdragging", "disableSplash"
    ]

    function _connectPropList(props, fn) {
        for (var i = 0; i < props.length; i++) {
            var sig = props[i] + "Changed"
            if (sig in root) root[sig].connect(fn)
        }
    }

    function _ensureLocalDir() {
        Quickshell.execDetached(["mkdir", "-p", root.hyprLocalDir])
    }

    Component.onCompleted: {
        _ensureLocalDir()
        _connectPropList(_themeProps, writeTheme)
        _connectPropList(_inputProps, writeInput)
        _connectPropList(_windowsProps, writeWindows)
    }

    function writeThemeAndReload() {
        writeTheme()
    }

    // Debounce de recarga de Hyprland
    property Timer reloadTimer: Timer {
        interval: 350
        repeat: false
        onTriggered: {
            Quickshell.execDetached(["hyprctl", "reload"])
        }
    }

    function triggerReload() {
        reloadTimer.restart()
    }

    function execLua(luaCode) {
        if (!luaCode) return
        Quickshell.execDetached(["hyprctl", "eval", luaCode])
    }

    function snapWindowMove() {
        execLua("hl.animation({ leaf = 'windowsMove', enabled = false })")
        snapRestoreTimer.restart()
    }

    property Timer snapRestoreTimer: Timer {
        interval: 140
        repeat: false
        onTriggered: {
            HyprlandConfig.execLua("hl.animation({ leaf = 'windowsMove', enabled = true, speed = 3, bezier = 'easeInOutExpo', style = 'slide' })")
        }
    }

    // Extrae entradas de un sectionSchema conservando metadatos, traducciones y showIf.
    function pickSchemaEntries(sectionKey, keys, headerTitle, subheaderOverrides) {
        var sec = root.sectionSchemas[sectionKey] || []
        var keyMap = null
        if (keys && keys.length > 0) {
            keyMap = {}
            for (var k = 0; k < keys.length; k++) keyMap[keys[k]] = true
        }
        var picked = []
        for (var i = 0; i < sec.length; i++) {
            var entry = sec[i]
            if (keyMap && (!entry.key || !keyMap[entry.key])) continue
            var copy = Object.assign({}, entry)
            if (picked.length === 0 && headerTitle) {
                copy.header = headerTitle
                delete copy.subheader
            }
            if (subheaderOverrides && copy.key && subheaderOverrides[copy.key]) {
                copy.subheader = subheaderOverrides[copy.key]
            }
            picked.push(copy)
        }
        return picked
    }

    Component.onDestruction: {
        root.flushAllWrites()
    }
}

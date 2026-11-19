// HyprlandConfig.qml — Singleton de configuración para Hyprland.
//
// Se encarga de:
//   1. Exponer la configuración del compositor bajo el esquema declarativo.
//   2. Leer y parsear archivos .lua (~/.config/hypr/theme.lua, input.lua, windows.lua, keybinduser.lua).
//   3. Actualizar estos archivos en base a cambios reactivos desde la interfaz.
//   4. Invocar 'hyprctl reload' con un timer de rebote (debounce).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""

    // ── Schema declarativo para SchemaForm ───────────────────────────────
    readonly property var schema: [
        // ── 1. General y Bordes ──
        { header: I18n.t("config.hyprland.header_general", "General y Bordes"),
          key: "borderSize", type: "int", min: 0, max: 20, default: 0,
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

        // ── 2. Magnetismo (Snap) ──
        { header: I18n.t("config.hyprland.header_snap", "Snap Magnético"),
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

        // ── 3. Decoración y Opacidad ──
        { header: I18n.t("config.hyprland.header_decoration", "Decoración y Opacidad"),
          key: "rounding", type: "int", min: 0, max: 30, default: 20,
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

        // ── 4. Sombras ──
        { header: I18n.t("config.hyprland.header_shadows", "Sombras"),
          key: "shadowEnabled", type: "bool", default: true,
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

        // ── 5. Desenfoque (Blur y Variantes 0.57) ──
        { header: I18n.t("config.hyprland.header_blur", "Desenfoque (Blur)"),
          key: "blurEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.blur_enabled"),
          comment: I18n.t("config.hyprland.blur_enabled_comment") },
        { key: "blurVariant", type: "enum", widget: "combobox", default: "kawase",
          showIf: "blurEnabled",
          values: ["kawase", "frost", "acrylic", "aurora", "haze", "prism", "drops", "heat_shimmer", "ripple", "water", "fluid_jar"],
          labels: ["Dual Kawase (Estándar)", "Frost (Escarcha de Cristal)", "Acrylic (Acrílico Fluido)", "Aurora Boreal", "Haze (Niebla Iridiscente)", "Prism (Prisma Óptico)", "Drops (Gotas de Lluvia)", "Heat Shimmer (Ondas Térmicas)", "Ripple (Ondas de Impacto)", "Water (Agua Reactiva)", "Fluid Jar (Frasco de Líquido)"],
          label: I18n.t("config.hyprland.blur_variant", "Variante de shader de blur"),
          comment: I18n.t("config.hyprland.blur_variant_comment", "Shader de desenfoque y refracción óptica introducido en Hyprland 0.57.0") },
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

        // ── 6. Efectos de Ventana (0.57) ──
        { header: I18n.t("config.hyprland.header_effects", "Efectos de Ventana (0.57)"),
          key: "wobbleEnabled", type: "bool", default: false,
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

        // ── 7. Animaciones ──
        { header: I18n.t("config.hyprland.header_animations", "Animaciones"),
          key: "animationsEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.animations_enabled"),
          comment: I18n.t("config.hyprland.animations_enabled_comment") },
        { key: "animationsWorkspaceWraparound", type: "bool", default: false,
          showIf: "animationsEnabled",
          label: I18n.t("config.hyprland.animations_workspace_wraparound", "Animación circular de workspaces"),
          comment: I18n.t("config.hyprland.animations_workspace_wraparound_comment", "Anima la transición circular envolvente al pasar del último workspace al primero") },

        // ── 8. Layouts de Mosaico ──
        { header: I18n.t("config.hyprland.header_layout", "Layouts de Mosaico"),
          key: "layout", type: "enum", default: "dwindle",
          values: ["dwindle", "master", "scrolling", "monocle"],
          labels: ["Dwindle (Espiral)", "Master (Ventana Maestra)", "Scrolling (Columnas Móviles)", "Monocle (Ventana Única)"],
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
          labels: ["Izquierda", "Derecha", "Arriba", "Abajo", "Centro"],
          label: I18n.t("config.hyprland.master_orientation", "Ubicación de ventana maestra"),
          comment: I18n.t("config.hyprland.master_orientation_comment", "Lado de la pantalla donde reside la ventana principal master") },
        { key: "masterMfact", type: "real", min: 0.1, max: 0.9, default: 0.55,
          showIf: "layout:master",
          label: I18n.t("config.hyprland.master_mfact", "Proporción de ventana maestra (mfact)"),
          comment: I18n.t("config.hyprland.master_mfact_comment", "Porcentaje de pantalla asignado al área maestra (0.55 = 55%)") },
        { key: "masterNewStatus", type: "enum", default: "master",
          showIf: "layout:master",
          values: ["master", "slave", "inherit"],
          labels: ["Ventana Maestra (Master)", "Esclava (Slave)", "Heredar (Inherit)"],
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
          labels: ["Hacia la derecha", "Hacia la izquierda", "Hacia abajo", "Hacia arriba"],
          label: I18n.t("config.hyprland.scrolling_direction", "Dirección de desplazamiento"),
          comment: I18n.t("config.hyprland.scrolling_direction_comment", "Eje en el que se ordenan las columnas desplazables") },
        { key: "scrollingFocusFitMethod", type: "enum", default: "center",
          showIf: "layout:scrolling",
          values: ["center", "fit"],
          labels: ["Centrar en pantalla", "Ajustar al margen"],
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

        // ── 9. Teclado y Ratón ──
        { header: I18n.t("config.hyprland.header_input", "Teclado y Ratón"),
          key: "kbLayout", type: "string", default: "us,es",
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
          labels: ["Plano (Sin aceleración)", "Adaptativo"],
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
          label: I18n.t("config.hyprland.swallow_focus_click", "Consumir clic al enfocar (0.57)"),
          comment: I18n.t("config.hyprland.swallow_focus_click_comment", "El primer clic para cambiar de foco no activa botones ni acciones dentro de la app") },
        { key: "focusOnClose", type: "int", min: 0, max: 2, default: 0,
          label: I18n.t("config.hyprland.focus_on_close", "Comportamiento de foco al cerrar ventana"),
          comment: I18n.t("config.hyprland.focus_on_close_comment", "0 = siguiente en árbol, 1 = ventana bajo el cursor, 2 = historial de uso reciente") },
        { key: "specialFallthrough", type: "bool", default: false,
          label: I18n.t("config.hyprland.special_fallthrough", "Paso de entrada en workspace especial"),
          comment: I18n.t("config.hyprland.special_fallthrough_comment", "Permite que eventos de clic sobre el fondo especial lleguen al workspace inferior") },

        // ── 10. Touchpad, Tablet y Táctil ──
        { header: I18n.t("config.hyprland.header_touchpad", "Touchpad, Tablet y Táctil"),
          key: "naturalScroll", type: "bool", default: false,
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
          label: I18n.t("config.hyprland.tablet_enabled", "Habilitar tabletas gráficas (0.57)"),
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
          label: I18n.t("config.hyprland.touchdevice_enabled", "Habilitar pantallas táctiles (0.57)"),
          comment: I18n.t("config.hyprland.touchdevice_enabled_comment", "Soporte táctil directo para monitores touch y convertibles 2 en 1") },

        // ── 11. Gestos ──
        { header: I18n.t("config.hyprland.header_gestures", "Gestos"),
          key: "workspaceSwipe", type: "bool", default: true,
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

        // ── 12. Cursor y Zoom ──
        { header: I18n.t("config.hyprland.header_cursor", "Cursor y Zoom"),
          key: "cursorEnableHyprcursor", type: "bool", default: true,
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
          label: I18n.t("config.hyprland.cursor_warp_on_monitor_change", "Salto al cambiar de monitor (0.57)"),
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

        // ── 13. Capas (Layer-Shell 0.57) ──
        { header: I18n.t("config.hyprland.header_layers", "Capas (Layer-Shell 0.57)"),
          key: "layersHogKeyboardFocus", type: "bool", default: true,
          label: I18n.t("config.hyprland.layers_hog_keyboard_focus", "Capas capturan foco exclusivo de teclado"),
          comment: I18n.t("config.hyprland.layers_hog_keyboard_focus_comment", "Evita fugas de eventos de teclado hacia ventanas detrás de menús o launchers") },
        { key: "allowNewTopLayersOverFullscreen", type: "bool", default: true,
          label: I18n.t("config.hyprland.allow_new_top_layers_over_fullscreen", "Permitir popups sobre juegos/fullscreen"),
          comment: I18n.t("config.hyprland.allow_new_top_layers_over_fullscreen_comment", "Muestra notificaciones, OSDs y launchers por encima de ventanas fullscreen") },

        // ── 14. Renderizado, XWayland y Sistema ──
        { header: I18n.t("config.hyprland.header_render", "Renderizado, GPU y Sistema"),
          key: "renderUseFp16", type: "enum", widget: "segmented", default: 2,
          values: [0, 1, 2],
          labels: [
              I18n.t("config.hyprland.val_8bit", "8-bit"),
              I18n.t("config.hyprland.val_force_fp16", "Forzar FP16"),
              I18n.t("config.hyprland.val_auto", "Automático")
          ],
          label: I18n.t("config.hyprland.render_use_fp16", "Renderizado en precisión FP16 (0.57)"),
          comment: I18n.t("config.hyprland.render_use_fp16_comment", "0 = 8-bit, 1 = forzar FP16 (medio punto flotante), 2 = automático para HDR/CM") },
        { key: "renderUseShaderBlurBlend", type: "bool", default: false,
          label: I18n.t("config.hyprland.render_use_shader_blur_blend", "Mezcla de blur por shader (0.57)"),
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

    // ── Propiedades reactivas: General y Bordes ──
    property int borderSize: 0
    property int gapsIn: 3
    property int gapsOut: 10
    property int gapsWorkspaces: 50
    property bool resizeOnBorder: true
    property int extendBorderGrabArea: 15
    property bool hoverIconOnBorder: false
    property bool allowTearing: true
    property bool noFocusFallback: false

    // ── Propiedades reactivas: Snap ──
    property bool snapEnabled: false
    property int snapWindowGap: 10
    property int snapMonitorGap: 10
    property bool snapBorderOverlap: false
    property bool snapRespectGaps: false

    // ── Propiedades reactivas: Decoración y Opacidad ──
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

    // ── Propiedades reactivas: Sombras ──
    property bool shadowEnabled: true
    property int shadowRange: 4
    property int shadowRenderPower: 3
    property real shadowScale: 1.0
    property bool shadowSharp: false
    property string shadowColor: "#ee1a1a1a"

    // ── Propiedades reactivas: Desenfoque (Blur y Variantes) ──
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

    // ── Propiedades reactivas: Efectos de Ventana 0.57 ──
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

    // ── Propiedades reactivas: Animaciones ──
    property bool animationsEnabled: true
    property bool animationsWorkspaceWraparound: false

    // ── Propiedades reactivas: Layouts ──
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

    // ── Propiedades reactivas: Teclado y Ratón ──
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

    // ── Propiedades reactivas: Touchpad, Tablet y Táctil ──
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

    // ── Propiedades reactivas: Gestos ──
    property bool workspaceSwipe: true
    property int workspaceSwipeDistance: 300
    property bool workspaceSwipeInvert: true
    property bool workspaceSwipeCreateNew: true
    property bool workspaceSwipeForever: false
    property real workspaceSwipeCancelRatio: 0.5
    property int workspaceSwipeMinSpeed: 20
    property bool workspaceSwipeDirectionLock: true
    property bool workspaceSwipeUseR: false

    // ── Propiedades reactivas: Cursor y Zoom ──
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

    // ── Propiedades reactivas: Capas 0.57 ──
    property bool layersHogKeyboardFocus: true
    property bool allowNewTopLayersOverFullscreen: true

    // ── Propiedades reactivas: Renderizado y Sistema ──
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
    property string fileManager: "dolphin"
    property string calculator: "gnome-calculator"
    property string tools: "sone"
    property string taskManager: "kitty --title btm btm"

    // ── Estado interno de carga ──
    property bool _loading: false

    // ── Helper de asignación defensiva para evitar bucles de binding ──
    function _assignIfChanged(propName, newVal) {
        if (root[propName] !== newVal) {
            root[propName] = newVal;
        }
    }

    // ── Conversión de Colores Hyprland ↔ Qt ──
    function _hyprColorToQtHex(raw, def) {
        if (!raw) return def || "#ffffffff";
        var s = String(raw).trim();
        var mRgba = s.match(/^rgba\(\s*([0-9a-fA-F]{8})\s*\)$/);
        if (mRgba) {
            var h = mRgba[1];
            var rr = h.slice(0, 2), gg = h.slice(2, 4), bb = h.slice(4, 6), aa = h.slice(6, 8);
            return ("#" + aa + rr + gg + bb).toLowerCase();
        }
        var mRgb6 = s.match(/^rgba\(\s*([0-9a-fA-F]{6})\s*\)$/);
        if (mRgb6) {
            return ("#ff" + mRgb6[1]).toLowerCase();
        }
        var m0x = s.match(/^0x([0-9a-fA-F]{8})$/);
        if (m0x) {
            return ("#" + m0x[1]).toLowerCase();
        }
        if (s.startsWith("#")) return s.toLowerCase();
        return def || "#ffffffff";
    }

    function _qtHexToHyprRgba(qtHex) {
        if (!qtHex) return "rgba(ffffffff)";
        var clean = String(qtHex).trim().replace(/^#/, "");
        if (clean.length === 8) {
            var aa = clean.slice(0, 2), rr = clean.slice(2, 4), gg = clean.slice(4, 6), bb = clean.slice(6, 8);
            return "rgba(" + (rr + gg + bb + aa).toLowerCase() + ")";
        }
        if (clean.length === 6) {
            return "rgba(" + clean.toLowerCase() + "ff)";
        }
        return "rgba(" + clean + ")";
    }

    // ── Motor Lua Balanceado (Conteo de llaves, soporte de comentarios y strings) ──
    function _stripLuaComment(line) {
        var inStr = false;
        var quoteChar = "";
        for (var i = 0; i < line.length; i++) {
            var c = line[i];
            if (inStr) {
                if (c === "\\") { i++; continue; }
                if (c === quoteChar) inStr = false;
            } else {
                if (c === "\"" || c === "'") {
                    inStr = true;
                    quoteChar = c;
                } else if (c === "-" && line[i + 1] === "-") {
                    return line.slice(0, i);
                }
            }
        }
        return line;
    }

    function _findTableSpan(src, path) {
        if (!src || !path || path.length === 0) return null;

        var curStart = 0;
        var curEnd = src.length;
        var tableSpan = null;

        for (var step = 0; step < path.length; step++) {
            var name = path[step];
            var sub = src.slice(curStart, curEnd);

            var tableHeaderRegex;
            if (name === "hl.config") {
                tableHeaderRegex = /(?:hl\s*\.\s*config\s*\(\s*\{)/g;
            } else {
                tableHeaderRegex = new RegExp("(?:(?:^|[,;\\s])" + name + "\\s*=\\s*\\{)", "g");
            }

            var m = tableHeaderRegex.exec(sub);
            if (!m) return null;

            var openBraceIdx = curStart + m.index + m[0].lastIndexOf("{");
            var depth = 1;
            var inString = false;
            var quoteChar = "";
            var inComment = false;
            var inBlockComment = false;
            var closeBraceIdx = -1;

            for (var i = openBraceIdx + 1; i < curEnd; i++) {
                var ch = src[i];
                var next = i + 1 < curEnd ? src[i + 1] : "";

                if (inBlockComment) {
                    if (ch === "]" && next === "]") {
                        inBlockComment = false;
                        i++;
                    }
                    continue;
                }

                if (inComment) {
                    if (ch === "\n") inComment = false;
                    continue;
                }

                if (inString) {
                    if (ch === "\\") { i++; continue; }
                    if (ch === quoteChar) inString = false;
                    continue;
                }

                if (ch === "-" && next === "-") {
                    if (i + 3 < curEnd && src[i + 2] === "[" && src[i + 3] === "[") {
                        inBlockComment = true;
                        i += 3;
                    } else {
                        inComment = true;
                        i++;
                    }
                    continue;
                }

                if (ch === "\"" || ch === "'") {
                    inString = true;
                    quoteChar = ch;
                    continue;
                }

                if (ch === "{") {
                    depth++;
                } else if (ch === "}") {
                    depth--;
                    if (depth === 0) {
                        closeBraceIdx = i;
                        break;
                    }
                }
            }

            if (closeBraceIdx === -1) return null;

            var lineStart = src.lastIndexOf("\n", openBraceIdx);
            var indent = "\t";
            if (lineStart !== -1) {
                var spaceMatch = src.slice(lineStart + 1, openBraceIdx).match(/^([ \t]*)/);
                if (spaceMatch) indent = spaceMatch[1] + (spaceMatch[1].indexOf("\t") !== -1 ? "\t" : "    ");
            }

            tableSpan = {
                start: openBraceIdx + 1,
                end: closeBraceIdx,
                indent: indent
            };

            curStart = tableSpan.start;
            curEnd = tableSpan.end;
        }

        return tableSpan;
    }

    function _readLuaField(src, path, key, defVal) {
        var span = _findTableSpan(src, path);
        if (!span) return defVal;

        var block = src.slice(span.start, span.end);
        var depth = 0;
        var inString = false;
        var quoteChar = "";
        var currentLine = "";

        for (var i = 0; i <= block.length; i++) {
            var ch = i < block.length ? block[i] : "\n";
            if (ch === "\n") {
                if (depth === 0) {
                    var line = _stripLuaComment(currentLine);
                    var reg = new RegExp("^\\s*" + key + "\\s*=\\s*(.*?)[,\\s]*$");
                    var m = line.match(reg);
                    if (m) {
                        var val = m[1].trim();
                        if (val.endsWith(",")) val = val.slice(0, -1).trim();
                        if ((val.startsWith("\"") && val.endsWith("\"")) || (val.startsWith("'") && val.endsWith("'"))) {
                            return val.slice(1, -1);
                        }
                        if (val === "true") return true;
                        if (val === "false") return false;
                        var num = Number(val);
                        if (!isNaN(num)) return num;
                        return val;
                    }
                }
                currentLine = "";
                continue;
            }

            currentLine += ch;

            if (inString) {
                if (ch === "\\") { i++; if (i < block.length) currentLine += block[i]; continue; }
                if (ch === quoteChar) inString = false;
                continue;
            }
            if (ch === "\"" || ch === "'") {
                inString = true;
                quoteChar = ch;
                continue;
            }
            if (ch === "{") depth++;
            else if (ch === "}") depth--;
        }

        return defVal;
    }

    function _writeLuaField(src, path, key, valStr) {
        if (!path || path.length === 0) return src;

        var span = _findTableSpan(src, path);
        if (!span) {
            var parentPath = path.slice(0, -1);
            var subTableName = path[path.length - 1];
            var parentSpan = _findTableSpan(src, parentPath);
            if (!parentSpan) return src;

            var parentIndent = parentSpan.indent;
            var innerIndent = parentIndent + (parentIndent.indexOf("\t") !== -1 ? "\t" : "    ");
            var newTableBlock = "\n" + parentIndent + subTableName + " = {\n" + innerIndent + key + " = " + valStr + ",\n" + parentIndent + "},";

            return src.slice(0, parentSpan.start) + newTableBlock + src.slice(parentSpan.start);
        }

        var block = src.slice(span.start, span.end);
        var depth = 0;
        var inString = false;
        var quoteChar = "";
        var lineIdxStart = 0;

        for (var i = 0; i <= block.length; i++) {
            var ch = i < block.length ? block[i] : "\n";
            if (ch === "\n") {
                if (depth === 0) {
                    var line = block.slice(lineIdxStart, i);
                    var clean = _stripLuaComment(line);
                    var reg = new RegExp("^([ \\t]*)" + key + "(\\s*=\\s*)(.*?)([,\\s]*)$");
                    var m = clean.match(reg);
                    if (m) {
                        var globalMatchStart = span.start + lineIdxStart;
                        var globalMatchEnd = span.start + i;
                        var leadingSpace = m[1];
                        var newLine = leadingSpace + key + " = " + valStr + ",";
                        return src.slice(0, globalMatchStart) + newLine + src.slice(globalMatchEnd);
                    }
                }
                lineIdxStart = i + 1;
                continue;
            }

            if (inString) {
                if (ch === "\\") { i++; continue; }
                if (ch === quoteChar) inString = false;
                continue;
            }
            if (ch === "\"" || ch === "'") {
                inString = true;
                quoteChar = ch;
                continue;
            }
            if (ch === "{") depth++;
            else if (ch === "}") depth--;
        }

        var insertIndent = span.indent;
        var addition = "\n" + insertIndent + key + " = " + valStr + ",";
        return src.slice(0, span.start) + addition + src.slice(span.start);
    }

    function _writeLuaFieldIfModified(src, path, key, valStr, defValStr) {
        // If field exists in file OR value is different from default, write it
        var existing = _readLuaField(src, path, key, undefined);
        if (existing !== undefined || valStr !== defValStr) {
            return _writeLuaField(src, path, key, valStr);
        }
        return src;
    }

    // ── Vistas de Archivo de Configuración ──
    FileView {
        id: themeFile
        path: root.homeDir + "/.config/hypr/theme.lua"
        watchChanges: true
        preload: true
        onLoaded: {
            root._loading = true
            try {
                root.parseTheme(text())
            } finally {
                root._loading = false
            }
        }
        onFileChanged: reload()
    }

    FileView {
        id: inputFile
        path: root.homeDir + "/.config/hypr/input.lua"
        watchChanges: true
        preload: true
        onLoaded: {
            root._loading = true
            try {
                root.parseInput(text())
            } finally {
                root._loading = false
            }
        }
        onFileChanged: reload()
    }

    FileView {
        id: windowsFile
        path: root.homeDir + "/.config/hypr/windows.lua"
        watchChanges: true
        preload: true
        onLoaded: {
            root._loading = true
            try {
                root.parseWindows(text())
            } finally {
                root._loading = false
            }
        }
        onFileChanged: reload()
    }

    property string _keybindUserText: ""
    property string _keybindLocalText: ""

    FileView {
        id: keybindUserFile
        path: root.homeDir + "/.config/hypr/keybinduser.lua"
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
        path: root.homeDir + "/.config/hypr/keybinduser.local.lua"
        watchChanges: true
        preload: true
        onLoaded: {
            root._keybindLocalText = text()
            try {
                root.parseKeybindUsers()
            } catch (e) {
                console.error("Failed to parse keybinduser.local.lua:", e)
            }
        }
        onFileChanged: reload()
    }

    // ── Parseadores de Archivos Lua ──────────────────────────────────────────
    function parseTheme(content) {
        if (!content) return

        // General
        _assignIfChanged("borderSize", _readLuaField(content, ["general"], "border_size", 0))
        _assignIfChanged("gapsIn", _readLuaField(content, ["general"], "gaps_in", 3))
        _assignIfChanged("gapsOut", _readLuaField(content, ["general"], "gaps_out", 10))
        _assignIfChanged("gapsWorkspaces", _readLuaField(content, ["general"], "gaps_workspaces", 50))
        _assignIfChanged("resizeOnBorder", _readLuaField(content, ["general"], "resize_on_border", true))
        _assignIfChanged("extendBorderGrabArea", _readLuaField(content, ["general"], "extend_border_grab_area", 15))
        _assignIfChanged("hoverIconOnBorder", _readLuaField(content, ["general"], "hover_icon_on_border", false))
        _assignIfChanged("allowTearing", _readLuaField(content, ["general"], "allow_tearing", true))
        _assignIfChanged("noFocusFallback", _readLuaField(content, ["general"], "no_focus_fallback", false))
        _assignIfChanged("layout", String(_readLuaField(content, ["general"], "layout", "dwindle")))

        // Snap
        _assignIfChanged("snapEnabled", _readLuaField(content, ["general", "snap"], "enabled", false))
        _assignIfChanged("snapWindowGap", _readLuaField(content, ["general", "snap"], "window_gap", 10))
        _assignIfChanged("snapMonitorGap", _readLuaField(content, ["general", "snap"], "monitor_gap", 10))
        _assignIfChanged("snapBorderOverlap", _readLuaField(content, ["general", "snap"], "border_overlap", false))
        _assignIfChanged("snapRespectGaps", _readLuaField(content, ["general", "snap"], "respect_gaps", false))

        // Decoration
        _assignIfChanged("rounding", _readLuaField(content, ["decoration"], "rounding", 20))
        _assignIfChanged("roundingPower", _readLuaField(content, ["decoration"], "rounding_power", 2.0))
        _assignIfChanged("activeOpacity", _readLuaField(content, ["decoration"], "active_opacity", 1.0))
        _assignIfChanged("inactiveOpacity", _readLuaField(content, ["decoration"], "inactive_opacity", 1.0))
        _assignIfChanged("fullscreenOpacity", _readLuaField(content, ["decoration"], "fullscreen_opacity", 1.0))
        _assignIfChanged("dimInactive", _readLuaField(content, ["decoration"], "dim_inactive", false))
        _assignIfChanged("dimStrength", _readLuaField(content, ["decoration"], "dim_strength", 0.5))
        _assignIfChanged("dimSpecial", _readLuaField(content, ["decoration"], "dim_special", 0.2))
        _assignIfChanged("dimAround", _readLuaField(content, ["decoration"], "dim_around", 0.4))
        _assignIfChanged("dimModal", _readLuaField(content, ["decoration"], "dim_modal", true))
        _assignIfChanged("borderPartOfWindow", _readLuaField(content, ["decoration"], "border_part_of_window", true))
        _assignIfChanged("screenShader", _readLuaField(content, ["decoration"], "screen_shader", ""))

        // Shadows
        _assignIfChanged("shadowEnabled", _readLuaField(content, ["decoration", "shadow"], "enabled", true))
        _assignIfChanged("shadowRange", _readLuaField(content, ["decoration", "shadow"], "range", 4))
        _assignIfChanged("shadowRenderPower", _readLuaField(content, ["decoration", "shadow"], "render_power", 3))
        _assignIfChanged("shadowScale", _readLuaField(content, ["decoration", "shadow"], "scale", 1.0))
        _assignIfChanged("shadowSharp", _readLuaField(content, ["decoration", "shadow"], "sharp", false))
        _assignIfChanged("shadowColor", _hyprColorToQtHex(_readLuaField(content, ["decoration", "shadow"], "color", undefined), "#ee1a1a1a"))

        // Blur Base
        _assignIfChanged("blurEnabled", _readLuaField(content, ["decoration", "blur"], "enabled", true))
        var variantRaw = _readLuaField(content, ["decoration", "blur"], "variant", "kawase")
        var variantMap = ["kawase", "frost", "ripple", "drops", "water", "fluid_jar", "prism", "heat_shimmer", "acrylic", "aurora", "haze"]
        if (typeof variantRaw === "number" && variantRaw >= 0 && variantRaw < variantMap.length) {
            variantRaw = variantMap[variantRaw]
        }
        _assignIfChanged("blurVariant", String(variantRaw))
        _assignIfChanged("blurProportional", _readLuaField(content, ["decoration", "blur"], "proportional", false))
        _assignIfChanged("blurSize", _readLuaField(content, ["decoration", "blur"], "size", 3))
        _assignIfChanged("blurPasses", _readLuaField(content, ["decoration", "blur"], "passes", 3))
        _assignIfChanged("blurNoise", _readLuaField(content, ["decoration", "blur"], "noise", 0.01157))
        _assignIfChanged("blurContrast", _readLuaField(content, ["decoration", "blur"], "contrast", 0.947))
        _assignIfChanged("blurBrightness", _readLuaField(content, ["decoration", "blur"], "brightness", 0.899))
        _assignIfChanged("blurVibrancy", _readLuaField(content, ["decoration", "blur"], "vibrancy", 0.296))
        _assignIfChanged("blurVibrancyDarkness", _readLuaField(content, ["decoration", "blur"], "vibrancy_darkness", 0.1))
        _assignIfChanged("blurIgnoreOpacity", _readLuaField(content, ["decoration", "blur"], "ignore_opacity", true))
        _assignIfChanged("blurNewOptimizations", _readLuaField(content, ["decoration", "blur"], "new_optimizations", true))
        _assignIfChanged("blurXray", _readLuaField(content, ["decoration", "blur"], "xray", false))
        _assignIfChanged("blurSpecial", _readLuaField(content, ["decoration", "blur"], "special", true))
        _assignIfChanged("blurPopups", _readLuaField(content, ["decoration", "blur"], "popups", true))
        _assignIfChanged("blurPopupsIgnorealpha", _readLuaField(content, ["decoration", "blur"], "popups_ignorealpha", 0.2))
        _assignIfChanged("blurInputMethods", _readLuaField(content, ["decoration", "blur"], "input_methods", false))
        _assignIfChanged("blurInputMethodsIgnorealpha", _readLuaField(content, ["decoration", "blur"], "input_methods_ignorealpha", 0.2))

        // Blur Glass
        _assignIfChanged("blurGlassSize", _readLuaField(content, ["decoration", "blur", "glass"], "size", 40))
        _assignIfChanged("blurGlassRefraction", _readLuaField(content, ["decoration", "blur", "glass"], "refraction", 20.0))
        _assignIfChanged("blurGlassRoughness", _readLuaField(content, ["decoration", "blur", "glass"], "roughness", 1.0))
        _assignIfChanged("blurDropsSpeed", _readLuaField(content, ["decoration", "blur", "drops"], "speed", 3.0))
        _assignIfChanged("blurHeatShimmerSpeed", _readLuaField(content, ["decoration", "blur", "heat_shimmer"], "speed", 1.0))

        // Blur Acrylic
        _assignIfChanged("blurAcrylicRefraction", _readLuaField(content, ["decoration", "blur", "acrylic"], "refraction", 24.0))
        _assignIfChanged("blurAcrylicBulb", _readLuaField(content, ["decoration", "blur", "acrylic"], "bulb", 48))
        _assignIfChanged("blurAcrylicClarity", _readLuaField(content, ["decoration", "blur", "acrylic"], "clarity", 0.82))
        _assignIfChanged("blurAcrylicAberration", _readLuaField(content, ["decoration", "blur", "acrylic"], "aberration", 0.025))
        _assignIfChanged("blurAcrylicTint", _hyprColorToQtHex(_readLuaField(content, ["decoration", "blur", "acrylic"], "tint", undefined), "#14eef5ff"))

        // Blur Aurora
        _assignIfChanged("blurAuroraSpeed", _readLuaField(content, ["decoration", "blur", "aurora"], "speed", 1.0))
        _assignIfChanged("blurAuroraIntensity", _readLuaField(content, ["decoration", "blur", "aurora"], "intensity", 0.35))
        _assignIfChanged("blurAuroraColor1", _hyprColorToQtHex(_readLuaField(content, ["decoration", "blur", "aurora"], "color1", undefined), "#29f0a0ff"))
        _assignIfChanged("blurAuroraColor2", _hyprColorToQtHex(_readLuaField(content, ["decoration", "blur", "aurora"], "color2", undefined), "#7a4dffff"))

        // Blur Haze
        _assignIfChanged("blurHazeIntensity", _readLuaField(content, ["decoration", "blur", "haze"], "intensity", 0.35))
        _assignIfChanged("blurHazeIridescence", _readLuaField(content, ["decoration", "blur", "haze"], "iridescence", 0.70))

        // Blur Ripple
        _assignIfChanged("blurRippleStrength", _readLuaField(content, ["decoration", "blur", "ripple"], "strength", 30.0))
        _assignIfChanged("blurRippleRadius", _readLuaField(content, ["decoration", "blur", "ripple"], "radius", 400))
        _assignIfChanged("blurRippleWidth", _readLuaField(content, ["decoration", "blur", "ripple"], "width", 32))
        _assignIfChanged("blurRippleDuration", _readLuaField(content, ["decoration", "blur", "ripple"], "duration", 0.45))

        // Blur Water
        _assignIfChanged("blurWaterStrength", _readLuaField(content, ["decoration", "blur", "water"], "strength", 32.0))
        _assignIfChanged("blurWaterRadius", _readLuaField(content, ["decoration", "blur", "water"], "radius", 20))
        _assignIfChanged("blurWaterSpeed", _readLuaField(content, ["decoration", "blur", "water"], "speed", 0.76))
        _assignIfChanged("blurWaterDamping", _readLuaField(content, ["decoration", "blur", "water"], "damping", 0.95))
        _assignIfChanged("blurWaterDuration", _readLuaField(content, ["decoration", "blur", "water"], "duration", 12.0))

        // Blur Fluid Jar
        _assignIfChanged("blurFluidJarColor", _hyprColorToQtHex(_readLuaField(content, ["decoration", "blur", "fluid_jar"], "color", undefined), "#cc3399ff"))
        _assignIfChanged("blurFluidJarSpeed", _readLuaField(content, ["decoration", "blur", "fluid_jar"], "speed", 3.7))
        _assignIfChanged("blurFluidJarFillAmount", _readLuaField(content, ["decoration", "blur", "fluid_jar"], "fill_amount", 0.5))
        _assignIfChanged("blurFluidJarMass", _readLuaField(content, ["decoration", "blur", "fluid_jar"], "mass", 1.4))
        _assignIfChanged("blurFluidJarPrecision", _readLuaField(content, ["decoration", "blur", "fluid_jar"], "precision", 2.0))
        _assignIfChanged("blurFluidJarTurbulence", _readLuaField(content, ["decoration", "blur", "fluid_jar"], "turbulence", 1.2))
        _assignIfChanged("blurFluidJarDistortion", _readLuaField(content, ["decoration", "blur", "fluid_jar"], "distortion", 8.0))

        // Effects 0.57: Wobble
        _assignIfChanged("wobbleEnabled", _readLuaField(content, ["decoration", "wobble"], "enabled", false))
        _assignIfChanged("wobbleMesh", _readLuaField(content, ["decoration", "wobble"], "mesh", 12))
        _assignIfChanged("wobbleStiffness", _readLuaField(content, ["decoration", "wobble"], "stiffness", 200))
        _assignIfChanged("wobbleDamping", _readLuaField(content, ["decoration", "wobble"], "damping", 12))
        _assignIfChanged("wobbleMass", _readLuaField(content, ["decoration", "wobble"], "mass", 1.0))
        _assignIfChanged("wobbleIntensity", _readLuaField(content, ["decoration", "wobble"], "intensity", 0.2))

        // Effects 0.57: Glow
        _assignIfChanged("glowEnabled", _readLuaField(content, ["decoration", "glow"], "enabled", false))
        _assignIfChanged("glowRange", _readLuaField(content, ["decoration", "glow"], "range", 10))
        _assignIfChanged("glowRenderPower", _readLuaField(content, ["decoration", "glow"], "render_power", 3))
        _assignIfChanged("glowColor", _hyprColorToQtHex(_readLuaField(content, ["decoration", "glow"], "color", undefined), "#ee33ccff"))
        _assignIfChanged("glowColorInactive", _hyprColorToQtHex(_readLuaField(content, ["decoration", "glow"], "color_inactive", undefined), "#ffffffff"))

        // Effects 0.57: Motion Blur
        _assignIfChanged("motionBlurEnabled", _readLuaField(content, ["decoration", "motion_blur"], "enabled", false))
        _assignIfChanged("motionBlurSamples", _readLuaField(content, ["decoration", "motion_blur"], "samples", 7))

        // Animations
        _assignIfChanged("animationsEnabled", _readLuaField(content, ["animations"], "enabled", true))
        _assignIfChanged("animationsWorkspaceWraparound", _readLuaField(content, ["animations"], "workspace_wraparound", false))

        // Dwindle
        _assignIfChanged("preserveSplit", _readLuaField(content, ["dwindle"], "preserve_split", true))
        _assignIfChanged("smartSplit", _readLuaField(content, ["dwindle"], "smart_split", false))
        _assignIfChanged("dwindleForceSplit", _readLuaField(content, ["dwindle"], "force_split", 0))
        _assignIfChanged("dwindleDefaultSplitRatio", _readLuaField(content, ["dwindle"], "default_split_ratio", 1.0))
        _assignIfChanged("dwindleSmartResizing", _readLuaField(content, ["dwindle"], "smart_resizing", true))
        _assignIfChanged("dwindlePreciseMouseMove", _readLuaField(content, ["dwindle"], "precise_mouse_move", false))

        // Master
        _assignIfChanged("masterOrientation", String(_readLuaField(content, ["master"], "orientation", "left")))
        _assignIfChanged("masterMfact", _readLuaField(content, ["master"], "mfact", 0.55))
        _assignIfChanged("masterNewStatus", String(_readLuaField(content, ["master"], "new_status", "master")))
        _assignIfChanged("masterNewOnTop", _readLuaField(content, ["master"], "new_on_top", false))
        _assignIfChanged("masterSmartResizing", _readLuaField(content, ["master"], "smart_resizing", true))
        _assignIfChanged("masterDropAtCursor", _readLuaField(content, ["master"], "drop_at_cursor", true))

        // Scrolling
        _assignIfChanged("scrollingColumnWidth", _readLuaField(content, ["scrolling"], "column_width", 0.5))
        _assignIfChanged("scrollingDirection", String(_readLuaField(content, ["scrolling"], "direction", "right")))
        _assignIfChanged("scrollingFocusFitMethod", String(_readLuaField(content, ["scrolling"], "focus_fit_method", "center")))
        _assignIfChanged("scrollingFollowFocus", _readLuaField(content, ["scrolling"], "follow_focus", true))
        _assignIfChanged("scrollingWrapFocus", _readLuaField(content, ["scrolling"], "wrap_focus", true))

        // Misc in theme.lua
        _assignIfChanged("disableHyprlandLogo", _readLuaField(content, ["misc"], "disable_hyprland_logo", true))
    }

    function parseInput(content) {
        if (!content) return

        // Input
        _assignIfChanged("kbLayout", String(_readLuaField(content, ["input"], "kb_layout", "us,es")))
        _assignIfChanged("kbOptions", String(_readLuaField(content, ["input"], "kb_options", "grp:win_space_toggle")))
        _assignIfChanged("followMouse", _readLuaField(content, ["input"], "follow_mouse", 1))
        _assignIfChanged("followMouseShrink", _readLuaField(content, ["input"], "follow_mouse_shrink", 0))
        _assignIfChanged("sensitivity", _readLuaField(content, ["input"], "sensitivity", 0.0))
        _assignIfChanged("accelProfile", String(_readLuaField(content, ["input"], "accel_profile", "flat")))
        _assignIfChanged("forceNoAccel", _readLuaField(content, ["input"], "force_no_accel", true))
        _assignIfChanged("scrollFactor", _readLuaField(content, ["input"], "scroll_factor", 1.0))
        _assignIfChanged("leftHanded", _readLuaField(content, ["input"], "left_handed", false))
        _assignIfChanged("mouseRefocus", _readLuaField(content, ["input"], "mouse_refocus", false))
        _assignIfChanged("numlockByDefault", _readLuaField(content, ["input"], "numlock_by_default", false))
        _assignIfChanged("repeatRate", _readLuaField(content, ["input"], "repeat_rate", 25))
        _assignIfChanged("repeatDelay", _readLuaField(content, ["input"], "repeat_delay", 600))
        _assignIfChanged("swallowFocusClick", _readLuaField(content, ["input"], "swallow_focus_click", false))
        _assignIfChanged("focusOnClose", _readLuaField(content, ["input"], "focus_on_close", 0))
        _assignIfChanged("specialFallthrough", _readLuaField(content, ["input"], "special_fallthrough", false))

        // Touchpad
        _assignIfChanged("naturalScroll", _readLuaField(content, ["input", "touchpad"], "natural_scroll", false))
        _assignIfChanged("tapToClick", _readLuaField(content, ["input", "touchpad"], "tap_to_click", true))
        _assignIfChanged("disableWhileTyping", _readLuaField(content, ["input", "touchpad"], "disable_while_typing", true))
        _assignIfChanged("touchpadClickfinger", _readLuaField(content, ["input", "touchpad"], "clickfinger_behavior", false))
        _assignIfChanged("touchpadTapAndDrag", _readLuaField(content, ["input", "touchpad"], "tap_and_drag", true))
        _assignIfChanged("touchpadMiddleButtonEmulation", _readLuaField(content, ["input", "touchpad"], "middle_button_emulation", false))
        _assignIfChanged("touchpadDrag3fg", _readLuaField(content, ["input", "touchpad"], "drag_3fg", 0))
        _assignIfChanged("touchpadDragLock", _readLuaField(content, ["input", "touchpad"], "drag_lock", false))
        _assignIfChanged("touchpadScrollFactor", _readLuaField(content, ["input", "touchpad"], "scroll_factor", 1.0))

        // Tablet & Touchdevice
        _assignIfChanged("tabletEnabled", _readLuaField(content, ["input", "tablet"], "enabled", true))
        _assignIfChanged("tabletRelativeInput", _readLuaField(content, ["input", "tablet"], "relative_input", false))
        _assignIfChanged("tabletLeftHanded", _readLuaField(content, ["input", "tablet"], "left_handed", false))
        _assignIfChanged("touchdeviceEnabled", _readLuaField(content, ["input", "touchdevice"], "enabled", true))

        // Cursor
        var rawHw = _readLuaField(content, ["cursor"], "no_hardware_cursors", 1)
        if (typeof rawHw === "boolean") rawHw = rawHw ? 1 : 0
        _assignIfChanged("cursorNoHardwareCursors", rawHw)
        _assignIfChanged("cursorEnableHyprcursor", _readLuaField(content, ["cursor"], "enable_hyprcursor", true))
        _assignIfChanged("cursorSyncGsettingsTheme", _readLuaField(content, ["cursor"], "sync_gsettings_theme", true))
        _assignIfChanged("cursorInactiveTimeout", _readLuaField(content, ["cursor"], "inactive_timeout", 0))
        _assignIfChanged("cursorHideOnKeyPress", _readLuaField(content, ["cursor"], "hide_on_key_press", false))
        _assignIfChanged("cursorHideOnTouch", _readLuaField(content, ["cursor"], "hide_on_touch", true))
        _assignIfChanged("cursorHideOnTablet", _readLuaField(content, ["cursor"], "hide_on_tablet", false))
        _assignIfChanged("cursorNoWarps", _readLuaField(content, ["cursor"], "no_warps", false))
        _assignIfChanged("cursorWarpOnMonitorChange", _readLuaField(content, ["cursor"], "warp_on_monitor_change", -1))
        _assignIfChanged("cursorWarpOnChangeWorkspace", _readLuaField(content, ["cursor"], "warp_on_change_workspace", 0))
        _assignIfChanged("cursorWarpOnToggleSpecial", _readLuaField(content, ["cursor"], "warp_on_toggle_special", 0))
        _assignIfChanged("cursorPersistentWarps", _readLuaField(content, ["cursor"], "persistent_warps", false))
        _assignIfChanged("cursorWarpBackAfterNonMouse", _readLuaField(content, ["cursor"], "warp_back_after_non_mouse_input", false))
        _assignIfChanged("cursorZoomFactor", _readLuaField(content, ["cursor"], "zoom_factor", 1.0))
        _assignIfChanged("cursorZoomRigid", _readLuaField(content, ["cursor"], "zoom_rigid", false))

        // Gestures
        _assignIfChanged("workspaceSwipeForever", _readLuaField(content, ["gestures"], "workspace_swipe_forever", false))
        _assignIfChanged("workspaceSwipeCancelRatio", _readLuaField(content, ["gestures"], "workspace_swipe_cancel_ratio", 0.5))
        _assignIfChanged("workspaceSwipeMinSpeed", _readLuaField(content, ["gestures"], "workspace_swipe_min_speed_to_force", 20))
        _assignIfChanged("workspaceSwipeDirectionLock", _readLuaField(content, ["gestures"], "workspace_swipe_direction_lock", true))
        _assignIfChanged("workspaceSwipeUseR", _readLuaField(content, ["gestures"], "workspace_swipe_use_r", false))
        _assignIfChanged("workspaceSwipeDistance", _readLuaField(content, ["gestures"], "workspace_swipe_distance", 300))
        _assignIfChanged("workspaceSwipeInvert", _readLuaField(content, ["gestures"], "workspace_swipe_invert", true))
        _assignIfChanged("workspaceSwipeCreateNew", _readLuaField(content, ["gestures"], "workspace_swipe_create_new", true))

        var mGestureCall = content.match(/^\s*(--)?\s*hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace"/m)
        if (mGestureCall) {
            _assignIfChanged("workspaceSwipe", !mGestureCall[1])
        }
    }

    function parseWindows(content) {
        if (!content) return

        // Ecosystem
        _assignIfChanged("noUpdateNews", _readLuaField(content, ["ecosystem"], "no_update_news", true))
        _assignIfChanged("noDonationNag", _readLuaField(content, ["ecosystem"], "no_donation_nag", true))
        _assignIfChanged("enforcePermissions", _readLuaField(content, ["ecosystem"], "enforce_permissions", false))

        // XWayland
        _assignIfChanged("xwaylandEnabled", _readLuaField(content, ["xwayland"], "enabled", true))
        _assignIfChanged("xwaylandZeroScaling", _readLuaField(content, ["xwayland"], "force_zero_scaling", true))
        _assignIfChanged("xwaylandUseNearestNeighbor", _readLuaField(content, ["xwayland"], "use_nearest_neighbor", true))

        // Layers 0.57
        _assignIfChanged("layersHogKeyboardFocus", _readLuaField(content, ["layers"], "layers_hog_keyboard_focus", true))
        _assignIfChanged("allowNewTopLayersOverFullscreen", _readLuaField(content, ["layers"], "allow_new_top_layers_over_existing_fullscreen", true))

        // Render 0.57
        _assignIfChanged("renderUseFp16", _readLuaField(content, ["render"], "use_fp16", 2))
        _assignIfChanged("renderUseShaderBlurBlend", _readLuaField(content, ["render"], "use_shader_blur_blend", false))
        _assignIfChanged("renderDirectScanout", _readLuaField(content, ["render"], "direct_scanout", 0))
        _assignIfChanged("renderNewRenderScheduling", _readLuaField(content, ["render"], "new_render_scheduling", false))
        _assignIfChanged("renderCmEnabled", _readLuaField(content, ["render"], "cm_enabled", true))
        _assignIfChanged("renderCmAutoHdr", _readLuaField(content, ["render"], "cm_auto_hdr", 0))

        // Debug VFR
        _assignIfChanged("debugVfr", _readLuaField(content, ["debug"], "vfr", true))

        // Binds
        _assignIfChanged("bindsWorkspaceBackAndForth", _readLuaField(content, ["binds"], "workspace_back_and_forth", 0))
        _assignIfChanged("bindsAllowWorkspaceCycles", _readLuaField(content, ["binds"], "allow_workspace_cycles", false))
        _assignIfChanged("bindsHideSpecialOnWorkspaceChange", _readLuaField(content, ["binds"], "hide_special_on_workspace_change", false))
        _assignIfChanged("bindsMovefocusCyclesFullscreen", _readLuaField(content, ["binds"], "movefocus_cycles_fullscreen", false))

        // Misc
        _assignIfChanged("enableAnrDialog", _readLuaField(content, ["misc"], "enable_anr_dialog", false))
        _assignIfChanged("anrMissedPings", _readLuaField(content, ["misc"], "anr_missed_pings", 3))
        _assignIfChanged("enableSwallow", _readLuaField(content, ["misc"], "enable_swallow", true))
        _assignIfChanged("middleClickPaste", _readLuaField(content, ["misc"], "middle_click_paste", true))
        _assignIfChanged("closeSpecialOnEmpty", _readLuaField(content, ["misc"], "close_special_on_empty", true))
        _assignIfChanged("mouseMoveFocusesMonitor", _readLuaField(content, ["misc"], "mouse_move_focuses_monitor", true))
        _assignIfChanged("sessionLockXray", _readLuaField(content, ["misc"], "session_lock_xray", false))
        _assignIfChanged("focusOnActivate", _readLuaField(content, ["misc"], "focus_on_activate", false))
        _assignIfChanged("animateManualResizes", _readLuaField(content, ["misc"], "animate_manual_resizes", false))
        _assignIfChanged("animateMouseWindowdragging", _readLuaField(content, ["misc"], "animate_mouse_windowdragging", false))
        _assignIfChanged("disableSplash", _readLuaField(content, ["misc"], "disable_splash_rendering", true))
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

    // ── Timers de Debounce para Escritura ──
    property Timer writeThemeTimer: Timer {
        interval: 180
        repeat: false
        onTriggered: root._performWriteTheme()
    }

    property Timer writeInputTimer: Timer {
        interval: 180
        repeat: false
        onTriggered: root._performWriteInput()
    }

    property Timer writeWindowsTimer: Timer {
        interval: 180
        repeat: false
        onTriggered: root._performWriteWindows()
    }

    property Timer reenableThemeWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: themeFile.watchChanges = true
    }

    property Timer reenableInputWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: inputFile.watchChanges = true
    }

    property Timer reenableWindowsWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: windowsFile.watchChanges = true
    }

    function flushAllWrites() {
        if (writeThemeTimer.running) {
            writeThemeTimer.stop()
            _performWriteTheme()
        }
        if (writeInputTimer.running) {
            writeInputTimer.stop()
            _performWriteInput()
        }
        if (writeWindowsTimer.running) {
            writeWindowsTimer.stop()
            _performWriteWindows()
        }
    }

    // ── Métodos de Escritura ──
    function writeTheme() {
        if (root._loading) return
        writeThemeTimer.restart()
    }

    function _performWriteTheme() {
        if (root._loading) return
        var content = themeFile.text()
        if (!content) return

        themeFile.watchChanges = false

        // General
        content = _writeLuaField(content, ["general"], "border_size", borderSize)
        content = _writeLuaField(content, ["general"], "gaps_in", gapsIn)
        content = _writeLuaField(content, ["general"], "gaps_out", gapsOut)
        content = _writeLuaFieldIfModified(content, ["general"], "gaps_workspaces", gapsWorkspaces, "50")
        content = _writeLuaField(content, ["general"], "resize_on_border", resizeOnBorder)
        content = _writeLuaField(content, ["general"], "extend_border_grab_area", extendBorderGrabArea)
        content = _writeLuaField(content, ["general"], "hover_icon_on_border", hoverIconOnBorder)
        content = _writeLuaField(content, ["general"], "allow_tearing", allowTearing)
        content = _writeLuaFieldIfModified(content, ["general"], "no_focus_fallback", noFocusFallback, "false")
        content = _writeLuaField(content, ["general"], "layout", "\"" + layout + "\"")

        // Snap
        content = _writeLuaField(content, ["general", "snap"], "enabled", snapEnabled)
        content = _writeLuaField(content, ["general", "snap"], "window_gap", snapWindowGap)
        content = _writeLuaField(content, ["general", "snap"], "monitor_gap", snapMonitorGap)
        content = _writeLuaField(content, ["general", "snap"], "border_overlap", snapBorderOverlap)
        content = _writeLuaField(content, ["general", "snap"], "respect_gaps", snapRespectGaps)

        // Decoration
        content = _writeLuaField(content, ["decoration"], "rounding", rounding)
        content = _writeLuaField(content, ["decoration"], "rounding_power", roundingPower.toFixed(2))
        content = _writeLuaField(content, ["decoration"], "active_opacity", activeOpacity.toFixed(2))
        content = _writeLuaField(content, ["decoration"], "inactive_opacity", inactiveOpacity.toFixed(2))
        content = _writeLuaFieldIfModified(content, ["decoration"], "fullscreen_opacity", fullscreenOpacity.toFixed(2), "1.00")
        content = _writeLuaField(content, ["decoration"], "dim_inactive", dimInactive)
        content = _writeLuaField(content, ["decoration"], "dim_strength", dimStrength.toFixed(2))
        content = _writeLuaField(content, ["decoration"], "dim_special", dimSpecial.toFixed(2))
        content = _writeLuaFieldIfModified(content, ["decoration"], "dim_around", dimAround.toFixed(2), "0.40")
        content = _writeLuaFieldIfModified(content, ["decoration"], "dim_modal", dimModal, "true")
        content = _writeLuaFieldIfModified(content, ["decoration"], "border_part_of_window", borderPartOfWindow, "true")
        if (screenShader !== "") {
            content = _writeLuaField(content, ["decoration"], "screen_shader", "\"" + screenShader + "\"")
        }

        // Shadows
        content = _writeLuaField(content, ["decoration", "shadow"], "enabled", shadowEnabled)
        content = _writeLuaField(content, ["decoration", "shadow"], "range", shadowRange)
        content = _writeLuaField(content, ["decoration", "shadow"], "render_power", shadowRenderPower)
        content = _writeLuaField(content, ["decoration", "shadow"], "scale", shadowScale.toFixed(2))
        content = _writeLuaFieldIfModified(content, ["decoration", "shadow"], "sharp", shadowSharp, "false")
        content = _writeLuaFieldIfModified(content, ["decoration", "shadow"], "color", "\"" + _qtHexToHyprRgba(shadowColor) + "\"", "\"rgba(1a1a1aee)\"")

        // Blur Base
        content = _writeLuaField(content, ["decoration", "blur"], "enabled", blurEnabled)
        content = _writeLuaFieldIfModified(content, ["decoration", "blur"], "variant", "\"" + blurVariant + "\"", "\"kawase\"")
        content = _writeLuaFieldIfModified(content, ["decoration", "blur"], "proportional", blurProportional, "false")
        content = _writeLuaField(content, ["decoration", "blur"], "size", blurSize)
        content = _writeLuaField(content, ["decoration", "blur"], "passes", blurPasses)
        content = _writeLuaField(content, ["decoration", "blur"], "ignore_opacity", blurIgnoreOpacity)
        content = _writeLuaField(content, ["decoration", "blur"], "new_optimizations", blurNewOptimizations)
        content = _writeLuaField(content, ["decoration", "blur"], "xray", blurXray)
        content = _writeLuaField(content, ["decoration", "blur"], "noise", blurNoise.toFixed(5))
        content = _writeLuaField(content, ["decoration", "blur"], "contrast", blurContrast.toFixed(3))
        content = _writeLuaField(content, ["decoration", "blur"], "brightness", blurBrightness.toFixed(3))
        content = _writeLuaField(content, ["decoration", "blur"], "vibrancy", blurVibrancy.toFixed(3))
        content = _writeLuaField(content, ["decoration", "blur"], "vibrancy_darkness", blurVibrancyDarkness.toFixed(1))
        content = _writeLuaField(content, ["decoration", "blur"], "special", blurSpecial)
        content = _writeLuaField(content, ["decoration", "blur"], "popups", blurPopups)
        content = _writeLuaField(content, ["decoration", "blur"], "popups_ignorealpha", blurPopupsIgnorealpha.toFixed(1))
        content = _writeLuaField(content, ["decoration", "blur"], "input_methods", blurInputMethods)
        content = _writeLuaField(content, ["decoration", "blur"], "input_methods_ignorealpha", blurInputMethodsIgnorealpha.toFixed(1))

        // Blur Glass (Frost, Prism, Drops, Heat Shimmer, Aurora)
        var usesGlass = ["frost", "prism", "drops", "heat_shimmer", "aurora"].indexOf(blurVariant) !== -1
        if (usesGlass || _readLuaField(content, ["decoration", "blur", "glass"], "size", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "blur", "glass"], "size", blurGlassSize)
            content = _writeLuaField(content, ["decoration", "blur", "glass"], "refraction", blurGlassRefraction.toFixed(1))
            content = _writeLuaField(content, ["decoration", "blur", "glass"], "roughness", blurGlassRoughness.toFixed(2))
        }
        if (blurVariant === "drops" || _readLuaField(content, ["decoration", "blur", "drops"], "speed", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "blur", "drops"], "speed", blurDropsSpeed.toFixed(1))
        }
        if (blurVariant === "heat_shimmer" || _readLuaField(content, ["decoration", "blur", "heat_shimmer"], "speed", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "blur", "heat_shimmer"], "speed", blurHeatShimmerSpeed.toFixed(1))
        }

        // Blur Acrylic
        if (blurVariant === "acrylic" || _readLuaField(content, ["decoration", "blur", "acrylic"], "refraction", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "blur", "acrylic"], "refraction", blurAcrylicRefraction.toFixed(1))
            content = _writeLuaField(content, ["decoration", "blur", "acrylic"], "bulb", blurAcrylicBulb)
            content = _writeLuaField(content, ["decoration", "blur", "acrylic"], "clarity", blurAcrylicClarity.toFixed(2))
            content = _writeLuaField(content, ["decoration", "blur", "acrylic"], "aberration", blurAcrylicAberration.toFixed(3))
            content = _writeLuaField(content, ["decoration", "blur", "acrylic"], "tint", "\"" + _qtHexToHyprRgba(blurAcrylicTint) + "\"")
        }

        // Blur Aurora
        if (blurVariant === "aurora" || _readLuaField(content, ["decoration", "blur", "aurora"], "speed", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "blur", "aurora"], "speed", blurAuroraSpeed.toFixed(1))
            content = _writeLuaField(content, ["decoration", "blur", "aurora"], "intensity", blurAuroraIntensity.toFixed(2))
            content = _writeLuaField(content, ["decoration", "blur", "aurora"], "color1", "\"" + _qtHexToHyprRgba(blurAuroraColor1) + "\"")
            content = _writeLuaField(content, ["decoration", "blur", "aurora"], "color2", "\"" + _qtHexToHyprRgba(blurAuroraColor2) + "\"")
        }

        // Blur Haze
        if (blurVariant === "haze" || _readLuaField(content, ["decoration", "blur", "haze"], "intensity", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "blur", "haze"], "intensity", blurHazeIntensity.toFixed(2))
            content = _writeLuaField(content, ["decoration", "blur", "haze"], "iridescence", blurHazeIridescence.toFixed(2))
        }

        // Blur Ripple
        if (blurVariant === "ripple" || _readLuaField(content, ["decoration", "blur", "ripple"], "strength", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "blur", "ripple"], "strength", blurRippleStrength.toFixed(1))
            content = _writeLuaField(content, ["decoration", "blur", "ripple"], "radius", blurRippleRadius)
            content = _writeLuaField(content, ["decoration", "blur", "ripple"], "width", blurRippleWidth)
            content = _writeLuaField(content, ["decoration", "blur", "ripple"], "duration", blurRippleDuration.toFixed(2))
        }

        // Blur Water
        if (blurVariant === "water" || _readLuaField(content, ["decoration", "blur", "water"], "strength", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "blur", "water"], "strength", blurWaterStrength.toFixed(1))
            content = _writeLuaField(content, ["decoration", "blur", "water"], "radius", blurWaterRadius)
            content = _writeLuaField(content, ["decoration", "blur", "water"], "speed", blurWaterSpeed.toFixed(2))
            content = _writeLuaField(content, ["decoration", "blur", "water"], "damping", blurWaterDamping.toFixed(2))
            content = _writeLuaField(content, ["decoration", "blur", "water"], "duration", blurWaterDuration.toFixed(1))
        }

        // Blur Fluid Jar
        if (blurVariant === "fluid_jar" || _readLuaField(content, ["decoration", "blur", "fluid_jar"], "speed", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "blur", "fluid_jar"], "color", "\"" + _qtHexToHyprRgba(blurFluidJarColor) + "\"")
            content = _writeLuaField(content, ["decoration", "blur", "fluid_jar"], "speed", blurFluidJarSpeed.toFixed(1))
            content = _writeLuaField(content, ["decoration", "blur", "fluid_jar"], "fill_amount", blurFluidJarFillAmount.toFixed(2))
            content = _writeLuaField(content, ["decoration", "blur", "fluid_jar"], "mass", blurFluidJarMass.toFixed(1))
            content = _writeLuaField(content, ["decoration", "blur", "fluid_jar"], "precision", blurFluidJarPrecision.toFixed(1))
            content = _writeLuaField(content, ["decoration", "blur", "fluid_jar"], "turbulence", blurFluidJarTurbulence.toFixed(1))
            content = _writeLuaField(content, ["decoration", "blur", "fluid_jar"], "distortion", blurFluidJarDistortion.toFixed(1))
        }

        // Effects 0.57: Wobble
        if (wobbleEnabled || _readLuaField(content, ["decoration", "wobble"], "enabled", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "wobble"], "enabled", wobbleEnabled)
            content = _writeLuaField(content, ["decoration", "wobble"], "mesh", wobbleMesh)
            content = _writeLuaField(content, ["decoration", "wobble"], "stiffness", wobbleStiffness)
            content = _writeLuaField(content, ["decoration", "wobble"], "damping", wobbleDamping)
            content = _writeLuaField(content, ["decoration", "wobble"], "mass", wobbleMass.toFixed(1))
            content = _writeLuaField(content, ["decoration", "wobble"], "intensity", wobbleIntensity.toFixed(2))
        }

        // Effects 0.57: Glow
        if (glowEnabled || _readLuaField(content, ["decoration", "glow"], "enabled", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "glow"], "enabled", glowEnabled)
            content = _writeLuaField(content, ["decoration", "glow"], "range", glowRange)
            content = _writeLuaField(content, ["decoration", "glow"], "render_power", glowRenderPower)
            content = _writeLuaField(content, ["decoration", "glow"], "color", "\"" + _qtHexToHyprRgba(glowColor) + "\"")
            content = _writeLuaField(content, ["decoration", "glow"], "color_inactive", "\"" + _qtHexToHyprRgba(glowColorInactive) + "\"")
        }

        // Effects 0.57: Motion Blur
        if (motionBlurEnabled || _readLuaField(content, ["decoration", "motion_blur"], "enabled", undefined) !== undefined) {
            content = _writeLuaField(content, ["decoration", "motion_blur"], "enabled", motionBlurEnabled)
            content = _writeLuaField(content, ["decoration", "motion_blur"], "samples", motionBlurSamples)
        }

        // Animations
        content = _writeLuaField(content, ["animations"], "enabled", animationsEnabled)
        content = _writeLuaFieldIfModified(content, ["animations"], "workspace_wraparound", animationsWorkspaceWraparound, "false")

        // Dwindle
        content = _writeLuaField(content, ["dwindle"], "preserve_split", preserveSplit)
        content = _writeLuaField(content, ["dwindle"], "smart_split", smartSplit)
        content = _writeLuaField(content, ["dwindle"], "force_split", dwindleForceSplit)
        content = _writeLuaField(content, ["dwindle"], "default_split_ratio", dwindleDefaultSplitRatio.toFixed(2))
        content = _writeLuaFieldIfModified(content, ["dwindle"], "smart_resizing", dwindleSmartResizing, "true")
        content = _writeLuaFieldIfModified(content, ["dwindle"], "precise_mouse_move", dwindlePreciseMouseMove, "false")

        // Master
        content = _writeLuaField(content, ["master"], "orientation", "\"" + masterOrientation + "\"")
        content = _writeLuaField(content, ["master"], "mfact", masterMfact.toFixed(2))
        content = _writeLuaFieldIfModified(content, ["master"], "new_status", "\"" + masterNewStatus + "\"", "\"master\"")
        content = _writeLuaFieldIfModified(content, ["master"], "new_on_top", masterNewOnTop, "false")
        content = _writeLuaFieldIfModified(content, ["master"], "smart_resizing", masterSmartResizing, "true")
        content = _writeLuaFieldIfModified(content, ["master"], "drop_at_cursor", masterDropAtCursor, "true")

        // Scrolling
        if (layout === "scrolling" || _readLuaField(content, ["scrolling"], "column_width", undefined) !== undefined) {
            content = _writeLuaField(content, ["scrolling"], "column_width", scrollingColumnWidth.toFixed(2))
            content = _writeLuaField(content, ["scrolling"], "direction", "\"" + scrollingDirection + "\"")
            content = _writeLuaField(content, ["scrolling"], "focus_fit_method", "\"" + scrollingFocusFitMethod + "\"")
            content = _writeLuaField(content, ["scrolling"], "follow_focus", scrollingFollowFocus)
            content = _writeLuaField(content, ["scrolling"], "wrap_focus", scrollingWrapFocus)
        }

        // Misc in theme.lua
        content = _writeLuaField(content, ["misc"], "disable_hyprland_logo", disableHyprlandLogo)

        themeFile.setText(content)
        reenableThemeWatcherTimer.restart()
        triggerReload()
    }

    function writeInput() {
        if (root._loading) return
        writeInputTimer.restart()
    }

    function _performWriteInput() {
        if (root._loading) return
        var content = inputFile.text()
        if (!content) return

        inputFile.watchChanges = false

        // Input
        content = _writeLuaField(content, ["input"], "kb_layout", "\"" + kbLayout + "\"")
        content = _writeLuaField(content, ["input"], "kb_options", "\"" + kbOptions + "\"")
        content = _writeLuaField(content, ["input"], "follow_mouse", followMouse)
        content = _writeLuaFieldIfModified(content, ["input"], "follow_mouse_shrink", followMouseShrink, "0")
        content = _writeLuaField(content, ["input"], "sensitivity", sensitivity.toFixed(2))
        content = _writeLuaField(content, ["input"], "accel_profile", "\"" + accelProfile + "\"")
        content = _writeLuaField(content, ["input"], "force_no_accel", forceNoAccel)
        content = _writeLuaFieldIfModified(content, ["input"], "scroll_factor", scrollFactor.toFixed(2), "1.00")
        content = _writeLuaFieldIfModified(content, ["input"], "left_handed", leftHanded, "false")
        content = _writeLuaFieldIfModified(content, ["input"], "mouse_refocus", mouseRefocus, "false")
        content = _writeLuaFieldIfModified(content, ["input"], "numlock_by_default", numlockByDefault, "false")
        content = _writeLuaFieldIfModified(content, ["input"], "repeat_rate", repeatRate, "25")
        content = _writeLuaFieldIfModified(content, ["input"], "repeat_delay", repeatDelay, "600")
        content = _writeLuaFieldIfModified(content, ["input"], "swallow_focus_click", swallowFocusClick, "false")
        content = _writeLuaFieldIfModified(content, ["input"], "focus_on_close", focusOnClose, "0")
        content = _writeLuaFieldIfModified(content, ["input"], "special_fallthrough", specialFallthrough, "false")

        // Touchpad
        content = _writeLuaField(content, ["input", "touchpad"], "natural_scroll", naturalScroll)
        content = _writeLuaField(content, ["input", "touchpad"], "tap_to_click", tapToClick)
        content = _writeLuaField(content, ["input", "touchpad"], "disable_while_typing", disableWhileTyping)
        content = _writeLuaFieldIfModified(content, ["input", "touchpad"], "clickfinger_behavior", touchpadClickfinger, "false")
        content = _writeLuaFieldIfModified(content, ["input", "touchpad"], "tap_and_drag", touchpadTapAndDrag, "true")
        content = _writeLuaFieldIfModified(content, ["input", "touchpad"], "middle_button_emulation", touchpadMiddleButtonEmulation, "false")
        content = _writeLuaFieldIfModified(content, ["input", "touchpad"], "drag_3fg", touchpadDrag3fg, "0")
        content = _writeLuaFieldIfModified(content, ["input", "touchpad"], "drag_lock", touchpadDragLock, "false")
        content = _writeLuaFieldIfModified(content, ["input", "touchpad"], "scroll_factor", touchpadScrollFactor.toFixed(2), "1.00")

        // Tablet & Touchdevice
        content = _writeLuaFieldIfModified(content, ["input", "tablet"], "enabled", tabletEnabled, "true")
        content = _writeLuaFieldIfModified(content, ["input", "tablet"], "relative_input", tabletRelativeInput, "false")
        content = _writeLuaFieldIfModified(content, ["input", "tablet"], "left_handed", tabletLeftHanded, "false")
        content = _writeLuaFieldIfModified(content, ["input", "touchdevice"], "enabled", touchdeviceEnabled, "true")

        // Cursor
        content = _writeLuaField(content, ["cursor"], "no_hardware_cursors", cursorNoHardwareCursors)
        content = _writeLuaField(content, ["cursor"], "enable_hyprcursor", cursorEnableHyprcursor)
        content = _writeLuaField(content, ["cursor"], "sync_gsettings_theme", cursorSyncGsettingsTheme)
        content = _writeLuaFieldIfModified(content, ["cursor"], "inactive_timeout", cursorInactiveTimeout, "0")
        content = _writeLuaFieldIfModified(content, ["cursor"], "hide_on_key_press", cursorHideOnKeyPress, "false")
        content = _writeLuaFieldIfModified(content, ["cursor"], "hide_on_touch", cursorHideOnTouch, "true")
        content = _writeLuaFieldIfModified(content, ["cursor"], "hide_on_tablet", cursorHideOnTablet, "false")
        content = _writeLuaFieldIfModified(content, ["cursor"], "no_warps", cursorNoWarps, "false")
        content = _writeLuaFieldIfModified(content, ["cursor"], "warp_on_monitor_change", cursorWarpOnMonitorChange, "-1")
        content = _writeLuaFieldIfModified(content, ["cursor"], "warp_on_change_workspace", cursorWarpOnChangeWorkspace, "0")
        content = _writeLuaFieldIfModified(content, ["cursor"], "warp_on_toggle_special", cursorWarpOnToggleSpecial, "0")
        content = _writeLuaFieldIfModified(content, ["cursor"], "persistent_warps", cursorPersistentWarps, "false")
        content = _writeLuaFieldIfModified(content, ["cursor"], "warp_back_after_non_mouse_input", cursorWarpBackAfterNonMouse, "false")
        content = _writeLuaFieldIfModified(content, ["cursor"], "zoom_factor", cursorZoomFactor.toFixed(1), "1.0")
        content = _writeLuaFieldIfModified(content, ["cursor"], "zoom_rigid", cursorZoomRigid, "false")

        // Gestures in input.lua
        content = _writeLuaFieldIfModified(content, ["gestures"], "workspace_swipe_forever", workspaceSwipeForever, "false")
        content = _writeLuaFieldIfModified(content, ["gestures"], "workspace_swipe_cancel_ratio", workspaceSwipeCancelRatio.toFixed(2), "0.50")
        content = _writeLuaFieldIfModified(content, ["gestures"], "workspace_swipe_min_speed_to_force", workspaceSwipeMinSpeed, "20")
        content = _writeLuaFieldIfModified(content, ["gestures"], "workspace_swipe_direction_lock", workspaceSwipeDirectionLock, "true")
        content = _writeLuaFieldIfModified(content, ["gestures"], "workspace_swipe_use_r", workspaceSwipeUseR, "false")
        content = _writeLuaFieldIfModified(content, ["gestures"], "workspace_swipe_distance", workspaceSwipeDistance, "300")
        content = _writeLuaFieldIfModified(content, ["gestures"], "workspace_swipe_invert", workspaceSwipeInvert, "true")
        content = _writeLuaFieldIfModified(content, ["gestures"], "workspace_swipe_create_new", workspaceSwipeCreateNew, "true")

        // Gesture call: comment/uncomment toggle
        content = content.replace(/^(\s*)-{0,2}\s*(hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace")/m, "$1$2")
        if (!workspaceSwipe) {
            content = content.replace(/^(\s*)(hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace")/m, "$1--$2")
        }

        inputFile.setText(content)
        reenableInputWatcherTimer.restart()
        triggerReload()
    }

    function writeWindows() {
        if (root._loading) return
        writeWindowsTimer.restart()
    }

    function _performWriteWindows() {
        if (root._loading) return
        var content = windowsFile.text()
        if (!content) return

        windowsFile.watchChanges = false

        // Ecosystem
        content = _writeLuaField(content, ["ecosystem"], "no_update_news", noUpdateNews)
        content = _writeLuaFieldIfModified(content, ["ecosystem"], "no_donation_nag", noDonationNag, "true")
        content = _writeLuaFieldIfModified(content, ["ecosystem"], "enforce_permissions", enforcePermissions, "false")

        // XWayland
        content = _writeLuaFieldIfModified(content, ["xwayland"], "enabled", xwaylandEnabled, "true")
        content = _writeLuaField(content, ["xwayland"], "force_zero_scaling", xwaylandZeroScaling)
        content = _writeLuaFieldIfModified(content, ["xwayland"], "use_nearest_neighbor", xwaylandUseNearestNeighbor, "true")

        // Layers 0.57
        content = _writeLuaFieldIfModified(content, ["layers"], "layers_hog_keyboard_focus", layersHogKeyboardFocus, "true")
        content = _writeLuaFieldIfModified(content, ["layers"], "allow_new_top_layers_over_existing_fullscreen", allowNewTopLayersOverFullscreen, "true")

        // Render 0.57
        content = _writeLuaFieldIfModified(content, ["render"], "use_fp16", renderUseFp16, "2")
        content = _writeLuaFieldIfModified(content, ["render"], "use_shader_blur_blend", renderUseShaderBlurBlend, "false")
        content = _writeLuaFieldIfModified(content, ["render"], "direct_scanout", renderDirectScanout, "0")
        content = _writeLuaFieldIfModified(content, ["render"], "new_render_scheduling", renderNewRenderScheduling, "false")
        content = _writeLuaFieldIfModified(content, ["render"], "cm_enabled", renderCmEnabled, "true")
        content = _writeLuaFieldIfModified(content, ["render"], "cm_auto_hdr", renderCmAutoHdr, "0")

        // Debug VFR
        content = _writeLuaFieldIfModified(content, ["debug"], "vfr", debugVfr, "true")

        // Binds
        content = _writeLuaFieldIfModified(content, ["binds"], "workspace_back_and_forth", bindsWorkspaceBackAndForth, "0")
        content = _writeLuaFieldIfModified(content, ["binds"], "allow_workspace_cycles", bindsAllowWorkspaceCycles, "false")
        content = _writeLuaFieldIfModified(content, ["binds"], "hide_special_on_workspace_change", bindsHideSpecialOnWorkspaceChange, "false")
        content = _writeLuaFieldIfModified(content, ["binds"], "movefocus_cycles_fullscreen", bindsMovefocusCyclesFullscreen, "false")

        // Misc
        content = _writeLuaField(content, ["misc"], "enable_anr_dialog", enableAnrDialog)
        content = _writeLuaFieldIfModified(content, ["misc"], "anr_missed_pings", anrMissedPings, "3")
        content = _writeLuaField(content, ["misc"], "enable_swallow", enableSwallow)
        content = _writeLuaFieldIfModified(content, ["misc"], "middle_click_paste", middleClickPaste, "true")
        content = _writeLuaFieldIfModified(content, ["misc"], "close_special_on_empty", closeSpecialOnEmpty, "true")
        content = _writeLuaFieldIfModified(content, ["misc"], "mouse_move_focuses_monitor", mouseMoveFocusesMonitor, "true")
        content = _writeLuaFieldIfModified(content, ["misc"], "session_lock_xray", sessionLockXray, "false")
        content = _writeLuaFieldIfModified(content, ["misc"], "focus_on_activate", focusOnActivate, "false")
        content = _writeLuaFieldIfModified(content, ["misc"], "animate_manual_resizes", animateManualResizes, "false")
        content = _writeLuaFieldIfModified(content, ["misc"], "animate_mouse_windowdragging", animateMouseWindowdragging, "false")
        content = _writeLuaFieldIfModified(content, ["misc"], "disable_splash_rendering", disableSplash, "true")

        windowsFile.setText(content)
        reenableWindowsWatcherTimer.restart()
        triggerReload()
    }

    // ── Señales reactivas: General & Decoración ──
    onBorderSizeChanged: writeTheme()
    onGapsInChanged: writeTheme()
    onGapsOutChanged: writeTheme()
    onGapsWorkspacesChanged: writeTheme()
    onResizeOnBorderChanged: writeTheme()
    onExtendBorderGrabAreaChanged: writeTheme()
    onHoverIconOnBorderChanged: writeTheme()
    onAllowTearingChanged: writeTheme()
    onNoFocusFallbackChanged: writeTheme()
    onLayoutChanged: writeTheme()

    onRoundingChanged: writeTheme()
    onRoundingPowerChanged: writeTheme()
    onActiveOpacityChanged: writeTheme()
    onInactiveOpacityChanged: writeTheme()
    onFullscreenOpacityChanged: writeTheme()
    onDimInactiveChanged: writeTheme()
    onDimStrengthChanged: writeTheme()
    onDimSpecialChanged: writeTheme()
    onDimAroundChanged: writeTheme()
    onDimModalChanged: writeTheme()
    onBorderPartOfWindowChanged: writeTheme()
    onScreenShaderChanged: writeTheme()

    // Snap
    onSnapEnabledChanged: writeTheme()
    onSnapWindowGapChanged: writeTheme()
    onSnapMonitorGapChanged: writeTheme()
    onSnapBorderOverlapChanged: writeTheme()
    onSnapRespectGapsChanged: writeTheme()

    // Sombras
    onShadowEnabledChanged: writeTheme()
    onShadowRangeChanged: writeTheme()
    onShadowRenderPowerChanged: writeTheme()
    onShadowScaleChanged: writeTheme()
    onShadowSharpChanged: writeTheme()
    onShadowColorChanged: writeTheme()

    // Blur y Variantes
    onBlurEnabledChanged: writeTheme()
    onBlurVariantChanged: writeTheme()
    onBlurProportionalChanged: {
        if (blurProportional && !renderUseShaderBlurBlend) {
            renderUseShaderBlurBlend = true
        }
        writeTheme()
    }
    onBlurSizeChanged: writeTheme()
    onBlurPassesChanged: writeTheme()
    onBlurNoiseChanged: writeTheme()
    onBlurContrastChanged: writeTheme()
    onBlurBrightnessChanged: writeTheme()
    onBlurVibrancyChanged: writeTheme()
    onBlurVibrancyDarknessChanged: writeTheme()
    onBlurIgnoreOpacityChanged: writeTheme()
    onBlurNewOptimizationsChanged: writeTheme()
    onBlurXrayChanged: writeTheme()
    onBlurSpecialChanged: writeTheme()
    onBlurPopupsChanged: writeTheme()
    onBlurPopupsIgnorealphaChanged: writeTheme()
    onBlurInputMethodsChanged: writeTheme()
    onBlurInputMethodsIgnorealphaChanged: writeTheme()

    // Glass & Sub-variantes
    onBlurGlassSizeChanged: writeTheme()
    onBlurGlassRefractionChanged: writeTheme()
    onBlurGlassRoughnessChanged: writeTheme()
    onBlurDropsSpeedChanged: writeTheme()
    onBlurHeatShimmerSpeedChanged: writeTheme()

    // Acrylic
    onBlurAcrylicRefractionChanged: writeTheme()
    onBlurAcrylicBulbChanged: writeTheme()
    onBlurAcrylicClarityChanged: writeTheme()
    onBlurAcrylicAberrationChanged: writeTheme()
    onBlurAcrylicTintChanged: writeTheme()

    // Aurora
    onBlurAuroraSpeedChanged: writeTheme()
    onBlurAuroraIntensityChanged: writeTheme()
    onBlurAuroraColor1Changed: writeTheme()
    onBlurAuroraColor2Changed: writeTheme()

    // Haze
    onBlurHazeIntensityChanged: writeTheme()
    onBlurHazeIridescenceChanged: writeTheme()

    // Ripple
    onBlurRippleStrengthChanged: writeTheme()
    onBlurRippleRadiusChanged: writeTheme()
    onBlurRippleWidthChanged: writeTheme()
    onBlurRippleDurationChanged: writeTheme()

    // Water
    onBlurWaterStrengthChanged: writeTheme()
    onBlurWaterRadiusChanged: writeTheme()
    onBlurWaterSpeedChanged: writeTheme()
    onBlurWaterDampingChanged: writeTheme()
    onBlurWaterDurationChanged: writeTheme()

    // Fluid Jar
    onBlurFluidJarColorChanged: writeTheme()
    onBlurFluidJarSpeedChanged: writeTheme()
    onBlurFluidJarFillAmountChanged: writeTheme()
    onBlurFluidJarMassChanged: writeTheme()
    onBlurFluidJarPrecisionChanged: writeTheme()
    onBlurFluidJarTurbulenceChanged: writeTheme()
    onBlurFluidJarDistortionChanged: writeTheme()

    // Effects 0.57
    onWobbleEnabledChanged: writeTheme()
    onWobbleMeshChanged: writeTheme()
    onWobbleStiffnessChanged: writeTheme()
    onWobbleDampingChanged: writeTheme()
    onWobbleMassChanged: writeTheme()
    onWobbleIntensityChanged: writeTheme()

    onGlowEnabledChanged: writeTheme()
    onGlowRangeChanged: writeTheme()
    onGlowRenderPowerChanged: writeTheme()
    onGlowColorChanged: writeTheme()
    onGlowColorInactiveChanged: writeTheme()

    onMotionBlurEnabledChanged: writeTheme()
    onMotionBlurSamplesChanged: writeTheme()

    // Animaciones
    onAnimationsEnabledChanged: writeTheme()
    onAnimationsWorkspaceWraparoundChanged: writeTheme()

    // Layouts
    onPreserveSplitChanged: writeTheme()
    onSmartSplitChanged: writeTheme()
    onDwindleForceSplitChanged: writeTheme()
    onDwindleDefaultSplitRatioChanged: writeTheme()
    onDwindleSmartResizingChanged: writeTheme()
    onDwindlePreciseMouseMoveChanged: writeTheme()

    onMasterOrientationChanged: writeTheme()
    onMasterMfactChanged: writeTheme()
    onMasterNewStatusChanged: writeTheme()
    onMasterNewOnTopChanged: writeTheme()
    onMasterSmartResizingChanged: writeTheme()
    onMasterDropAtCursorChanged: writeTheme()

    onScrollingColumnWidthChanged: writeTheme()
    onScrollingDirectionChanged: writeTheme()
    onScrollingFocusFitMethodChanged: writeTheme()
    onScrollingFollowFocusChanged: writeTheme()
    onScrollingWrapFocusChanged: writeTheme()

    onDisableHyprlandLogoChanged: writeTheme()

    // Señales reactivas: Input & Cursor
    onKbLayoutChanged: writeInput()
    onKbOptionsChanged: writeInput()
    onRepeatRateChanged: writeInput()
    onRepeatDelayChanged: writeInput()
    onNumlockByDefaultChanged: writeInput()
    onSensitivityChanged: writeInput()
    onAccelProfileChanged: writeInput()
    onForceNoAccelChanged: writeInput()
    onLeftHandedChanged: writeInput()
    onFollowMouseChanged: writeInput()
    onFollowMouseShrinkChanged: writeInput()
    onMouseRefocusChanged: writeInput()
    onSwallowFocusClickChanged: writeInput()
    onFocusOnCloseChanged: writeInput()
    onSpecialFallthroughChanged: writeInput()

    onNaturalScrollChanged: writeInput()
    onTapToClickChanged: writeInput()
    onDisableWhileTypingChanged: writeInput()
    onTouchpadClickfingerChanged: writeInput()
    onTouchpadTapAndDragChanged: writeInput()
    onTouchpadMiddleButtonEmulationChanged: writeInput()
    onTouchpadDrag3fgChanged: writeInput()
    onTouchpadDragLockChanged: writeInput()
    onTouchpadScrollFactorChanged: writeInput()

    onTabletEnabledChanged: writeInput()
    onTabletRelativeInputChanged: writeInput()
    onTabletLeftHandedChanged: writeInput()
    onTouchdeviceEnabledChanged: writeInput()

    onWorkspaceSwipeChanged: writeInput()
    onWorkspaceSwipeDistanceChanged: writeInput()
    onWorkspaceSwipeInvertChanged: writeInput()
    onWorkspaceSwipeCreateNewChanged: writeInput()
    onWorkspaceSwipeForeverChanged: writeInput()
    onWorkspaceSwipeCancelRatioChanged: writeInput()
    onWorkspaceSwipeMinSpeedChanged: writeInput()
    onWorkspaceSwipeDirectionLockChanged: writeInput()
    onWorkspaceSwipeUseRChanged: writeInput()

    onCursorEnableHyprcursorChanged: writeInput()
    onCursorSyncGsettingsThemeChanged: writeInput()
    onCursorNoHardwareCursorsChanged: writeInput()
    onCursorInactiveTimeoutChanged: writeInput()
    onCursorHideOnKeyPressChanged: writeInput()
    onCursorHideOnTouchChanged: writeInput()
    onCursorHideOnTabletChanged: writeInput()
    onCursorNoWarpsChanged: writeInput()
    onCursorWarpOnMonitorChangeChanged: writeInput()
    onCursorWarpOnChangeWorkspaceChanged: writeInput()
    onCursorWarpOnToggleSpecialChanged: writeInput()
    onCursorPersistentWarpsChanged: writeInput()
    onCursorWarpBackAfterNonMouseChanged: writeInput()
    onCursorZoomFactorChanged: writeInput()
    onCursorZoomRigidChanged: writeInput()

    // Señales reactivas: Windows, Render, Layers, Misc
    onNoUpdateNewsChanged: writeWindows()
    onNoDonationNagChanged: writeWindows()
    onEnforcePermissionsChanged: writeWindows()
    onXwaylandEnabledChanged: writeWindows()
    onXwaylandZeroScalingChanged: writeWindows()
    onXwaylandUseNearestNeighborChanged: writeWindows()

    onLayersHogKeyboardFocusChanged: writeWindows()
    onAllowNewTopLayersOverFullscreenChanged: writeWindows()

    onRenderUseFp16Changed: writeWindows()
    onRenderUseShaderBlurBlendChanged: writeWindows()
    onRenderDirectScanoutChanged: writeWindows()
    onRenderNewRenderSchedulingChanged: writeWindows()
    onRenderCmEnabledChanged: writeWindows()
    onRenderCmAutoHdrChanged: writeWindows()
    onDebugVfrChanged: writeWindows()

    onBindsWorkspaceBackAndForthChanged: writeWindows()
    onBindsAllowWorkspaceCyclesChanged: writeWindows()
    onBindsHideSpecialOnWorkspaceChangeChanged: writeWindows()
    onBindsMovefocusCyclesFullscreenChanged: writeWindows()

    onEnableAnrDialogChanged: writeWindows()
    onAnrMissedPingsChanged: writeWindows()
    onEnableSwallowChanged: writeWindows()
    onMiddleClickPasteChanged: writeWindows()
    onCloseSpecialOnEmptyChanged: writeWindows()
    onMouseMoveFocusesMonitorChanged: writeWindows()
    onSessionLockXrayChanged: writeWindows()
    onFocusOnActivateChanged: writeWindows()
    onAnimateManualResizesChanged: writeWindows()
    onAnimateMouseWindowdraggingChanged: writeWindows()
    onDisableSplashChanged: writeWindows()

    function writeThemeAndReload() {
        writeTheme()
    }

    // ── Debounce de recarga de Hyprland ──────────────────────────────────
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

    Component.onDestruction: {
        root.flushAllWrites()
    }
}

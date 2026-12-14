// HyprlandSchema.js — Esquema declarativo único (SSOT) para HyprlandConfig
.pragma library

var SECTION_ORDER = [
    "general",
    "decoration",
    "shadows",
    "blur",
    "effects",
    "animations",
    "layout",
    "input",
    "touchpad",
    "gestures",
    "cursor",
    "layers",
    "render"
];

var SECTION_HEADERS = {
    "general": {
        "key": "config.hyprland.header_general",
        "fallback": "General y Bordes"
    },
    "decoration": {
        "key": "config.hyprland.header_decoration",
        "fallback": "Decoración y Opacidad"
    },
    "shadows": {
        "key": "config.hyprland.header_shadows",
        "fallback": "Sombras"
    },
    "blur": {
        "key": "config.hyprland.header_blur",
        "fallback": "Desenfoque"
    },
    "effects": {
        "key": "config.hyprland.header_effects",
        "fallback": "Efectos de Ventana"
    },
    "animations": {
        "key": "config.hyprland.header_animations",
        "fallback": "Animaciones"
    },
    "layout": {
        "key": "config.hyprland.header_layout",
        "fallback": "Layouts de Mosaico"
    },
    "input": {
        "key": "config.hyprland.header_input",
        "fallback": "Teclado y Ratón"
    },
    "touchpad": {
        "key": "config.hyprland.header_touchpad",
        "fallback": "Touchpad, Tablet y Táctil"
    },
    "gestures": {
        "key": "config.hyprland.header_gestures",
        "fallback": "Gestos"
    },
    "cursor": {
        "key": "config.hyprland.header_cursor",
        "fallback": "Cursor y Zoom"
    },
    "layers": {
        "key": "config.hyprland.header_layers",
        "fallback": "Capas"
    },
    "render": {
        "key": "config.hyprland.header_render",
        "fallback": "Renderizado, GPU y Sistema"
    }
};

var FIELDS = [
    {
        "key": "borderSize",
        "section": "general",
        "file": "theme",
        "path": [
            "general"
        ],
        "luaKey": "border_size",
        "type": "int",
        "min": 0,
        "max": 20,
        "default": 0,
        "labelKey": "config.hyprland.border_size",
        "commentKey": "config.hyprland.border_size_comment",
        "liveEval": true
    },
    {
        "key": "gapsIn",
        "section": "general",
        "file": "theme",
        "path": [
            "general"
        ],
        "luaKey": "gaps_in",
        "type": "int",
        "min": 0,
        "max": 60,
        "default": 3,
        "labelKey": "config.hyprland.gaps_in",
        "commentKey": "config.hyprland.gaps_in_comment",
        "liveEval": true
    },
    {
        "key": "gapsOut",
        "section": "general",
        "file": "theme",
        "path": [
            "general"
        ],
        "luaKey": "gaps_out",
        "type": "int",
        "min": 0,
        "max": 60,
        "default": 10,
        "labelKey": "config.hyprland.gaps_out",
        "commentKey": "config.hyprland.gaps_out_comment",
        "liveEval": true
    },
    {
        "key": "gapsWorkspaces",
        "section": "general",
        "file": "theme",
        "path": [
            "general"
        ],
        "luaKey": "gaps_workspaces",
        "type": "int",
        "min": 0,
        "max": 200,
        "default": 50,
        "labelKey": null,
        "commentKey": "config.hyprland.gaps_workspaces_comment",
        "commentFallback": "Separación física entre espacios de trabajo al desplazarse",
        "liveEval": true
    },
    {
        "key": "resizeOnBorder",
        "section": "general",
        "file": "theme",
        "path": [
            "general"
        ],
        "luaKey": "resize_on_border",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.resize_on_border",
        "commentKey": "config.hyprland.resize_on_border_comment",
        "liveEval": true
    },
    {
        "key": "extendBorderGrabArea",
        "section": "general",
        "file": "theme",
        "path": [
            "general"
        ],
        "luaKey": "extend_border_grab_area",
        "type": "int",
        "min": 0,
        "max": 50,
        "default": 15,
        "showIf": "resizeOnBorder",
        "labelKey": "config.hyprland.extend_border_grab_area",
        "commentKey": "config.hyprland.extend_border_grab_area_comment",
        "liveEval": true
    },
    {
        "key": "hoverIconOnBorder",
        "section": "general",
        "file": "theme",
        "path": [
            "general"
        ],
        "luaKey": "hover_icon_on_border",
        "type": "bool",
        "default": false,
        "showIf": "resizeOnBorder",
        "labelKey": "config.hyprland.hover_icon_on_border",
        "commentKey": "config.hyprland.hover_icon_on_border_comment",
        "liveEval": true
    },
    {
        "key": "allowTearing",
        "section": "general",
        "file": "theme",
        "path": [
            "general"
        ],
        "luaKey": "allow_tearing",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.allow_tearing",
        "commentKey": "config.hyprland.allow_tearing_comment",
        "liveEval": true
    },
    {
        "key": "noFocusFallback",
        "section": "general",
        "file": "theme",
        "path": [
            "general"
        ],
        "luaKey": "no_focus_fallback",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.no_focus_fallback",
        "labelFallback": "Sin foco de reserva al cerrar ventana",
        "commentKey": "config.hyprland.no_focus_fallback_comment",
        "commentFallback": "No mover el foco a otra ventana si la ventana activa se cierra",
        "liveEval": true
    },
    {
        "key": "snapEnabled",
        "section": "general",
        "file": "theme",
        "path": [
            "general",
            "snap"
        ],
        "luaKey": "enabled",
        "type": "bool",
        "default": false,
        "subheaderKey": "config.hyprland.header_snap",
        "subheaderFallback": "Snap Magnético",
        "labelKey": "config.hyprland.snap_enabled",
        "commentKey": "config.hyprland.snap_enabled_comment",
        "liveEval": true
    },
    {
        "key": "snapWindowGap",
        "section": "general",
        "file": "theme",
        "path": [
            "general",
            "snap"
        ],
        "luaKey": "window_gap",
        "type": "int",
        "min": 0,
        "max": 50,
        "default": 10,
        "showIf": "snapEnabled",
        "labelKey": "config.hyprland.snap_window_gap",
        "commentKey": "config.hyprland.snap_window_gap_comment",
        "liveEval": true
    },
    {
        "key": "snapMonitorGap",
        "section": "general",
        "file": "theme",
        "path": [
            "general",
            "snap"
        ],
        "luaKey": "monitor_gap",
        "type": "int",
        "min": 0,
        "max": 50,
        "default": 10,
        "showIf": "snapEnabled",
        "labelKey": "config.hyprland.snap_monitor_gap",
        "commentKey": "config.hyprland.snap_monitor_gap_comment",
        "liveEval": true
    },
    {
        "key": "snapBorderOverlap",
        "section": "general",
        "file": "theme",
        "path": [
            "general",
            "snap"
        ],
        "luaKey": "border_overlap",
        "type": "bool",
        "default": false,
        "showIf": "snapEnabled",
        "labelKey": "config.hyprland.snap_border_overlap",
        "commentKey": "config.hyprland.snap_border_overlap_comment",
        "liveEval": true
    },
    {
        "key": "snapRespectGaps",
        "section": "general",
        "file": "theme",
        "path": [
            "general",
            "snap"
        ],
        "luaKey": "respect_gaps",
        "type": "bool",
        "default": false,
        "showIf": "snapEnabled",
        "labelKey": "config.hyprland.snap_respect_gaps",
        "commentKey": "config.hyprland.snap_respect_gaps_comment",
        "liveEval": true
    },
    {
        "key": "rounding",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "rounding",
        "type": "int",
        "min": 0,
        "max": 30,
        "default": 20,
        "labelKey": "config.hyprland.rounding",
        "commentKey": "config.hyprland.rounding_comment",
        "liveEval": true
    },
    {
        "key": "roundingPower",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "rounding_power",
        "type": "real",
        "decimals": 2,
        "min": 1.0,
        "max": 10.0,
        "default": 2.0,
        "labelKey": null,
        "commentKey": null,
        "liveEval": true
    },
    {
        "key": "activeOpacity",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "active_opacity",
        "type": "real",
        "decimals": 2,
        "min": 0.1,
        "max": 1.0,
        "default": 1.0,
        "labelKey": "config.hyprland.active_opacity",
        "commentKey": "config.hyprland.active_opacity_comment",
        "liveEval": true
    },
    {
        "key": "inactiveOpacity",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "inactive_opacity",
        "type": "real",
        "decimals": 2,
        "min": 0.1,
        "max": 1.0,
        "default": 1.0,
        "labelKey": "config.hyprland.inactive_opacity",
        "commentKey": "config.hyprland.inactive_opacity_comment",
        "liveEval": true
    },
    {
        "key": "fullscreenOpacity",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "fullscreen_opacity",
        "type": "real",
        "decimals": 2,
        "min": 0.1,
        "max": 1.0,
        "default": 1.0,
        "labelKey": "config.hyprland.fullscreen_opacity",
        "labelFallback": "Opacidad en pantalla completa",
        "commentKey": "config.hyprland.fullscreen_opacity_comment",
        "commentFallback": "Nivel de transparencia aplicado a ventanas maximizadas o fullscreen",
        "liveEval": true
    },
    {
        "key": "dimInactive",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "dim_inactive",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.dim_inactive",
        "labelFallback": "Atenuar ventanas inactivas",
        "commentKey": "config.hyprland.dim_inactive_comment",
        "commentFallback": "Oscurece ligeramente las ventanas sin foco activo",
        "liveEval": true
    },
    {
        "key": "dimStrength",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "dim_strength",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.5,
        "showIf": "dimInactive",
        "labelKey": "config.hyprland.dim_strength",
        "labelFallback": "Intensidad de atenuación inactiva",
        "commentKey": null,
        "liveEval": true
    },
    {
        "key": "dimSpecial",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "dim_special",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.2,
        "labelKey": "config.hyprland.dim_special",
        "labelFallback": "Atenuación de workspace especial",
        "commentKey": "config.hyprland.dim_special_comment",
        "commentFallback": "Oscurecimiento del fondo al abrir un workspace flotante/especial",
        "liveEval": true
    },
    {
        "key": "dimAround",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "dim_around",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.4,
        "labelKey": null,
        "commentKey": "config.hyprland.dim_around_comment",
        "commentFallback": "Intensidad de sombra perimetral de ventanas con regla dimaround",
        "liveEval": true
    },
    {
        "key": "dimModal",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "dim_modal",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.dim_modal",
        "labelFallback": "Atenuar fondo en diálogos modales",
        "commentKey": "config.hyprland.dim_modal_comment",
        "commentFallback": "Atenúa la ventana padre cuando se abre un diálogo modal emergente",
        "liveEval": true
    },
    {
        "key": "borderPartOfWindow",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "border_part_of_window",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.border_part_of_window",
        "labelFallback": "Borde como parte de la ventana",
        "commentKey": "config.hyprland.border_part_of_window_comment",
        "commentFallback": "El borde forma parte del área de ventana y recibe interacción de clic",
        "liveEval": true
    },
    {
        "key": "screenShader",
        "section": "decoration",
        "file": "theme",
        "path": [
            "decoration"
        ],
        "luaKey": "screen_shader",
        "type": "file",
        "default": "",
        "filter": "*.glsl;*.frag",
        "labelKey": "config.hyprland.screen_shader",
        "labelFallback": "Shader global de pantalla",
        "commentKey": "config.hyprland.screen_shader_comment",
        "commentFallback": "Archivo GLSL de post-procesado para la pantalla completa",
        "liveEval": false
    },
    {
        "key": "shadowEnabled",
        "section": "shadows",
        "file": "theme",
        "path": [
            "decoration",
            "shadow"
        ],
        "luaKey": "enabled",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.shadow_enabled",
        "commentKey": "config.hyprland.shadow_enabled_comment",
        "liveEval": true
    },
    {
        "key": "shadowRange",
        "section": "shadows",
        "file": "theme",
        "path": [
            "decoration",
            "shadow"
        ],
        "luaKey": "range",
        "type": "int",
        "min": 0,
        "max": 60,
        "default": 2,
        "showIf": "shadowEnabled",
        "labelKey": "config.hyprland.shadow_range",
        "commentKey": "config.hyprland.shadow_range_comment",
        "liveEval": true
    },
    {
        "key": "shadowRenderPower",
        "section": "shadows",
        "file": "theme",
        "path": [
            "decoration",
            "shadow"
        ],
        "luaKey": "render_power",
        "type": "int",
        "min": 1,
        "max": 4,
        "default": 2,
        "showIf": "shadowEnabled",
        "labelKey": "config.hyprland.shadow_render_power",
        "commentKey": "config.hyprland.shadow_render_power_comment",
        "liveEval": true
    },
    {
        "key": "shadowScale",
        "section": "shadows",
        "file": "theme",
        "path": [
            "decoration",
            "shadow"
        ],
        "luaKey": "scale",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 2.0,
        "default": 1.0,
        "showIf": "shadowEnabled",
        "labelKey": "config.hyprland.shadow_scale",
        "commentKey": "config.hyprland.shadow_scale_comment",
        "liveEval": true
    },
    {
        "key": "shadowSharp",
        "section": "shadows",
        "file": "theme",
        "path": [
            "decoration",
            "shadow"
        ],
        "luaKey": "sharp",
        "type": "bool",
        "default": false,
        "showIf": "shadowEnabled",
        "labelKey": "config.hyprland.shadow_sharp",
        "labelFallback": "Sombra nítida sin degradado",
        "commentKey": "config.hyprland.shadow_sharp_comment",
        "commentFallback": "Dibuja un contorno de sombra definido sin desvanecimiento gaussiano",
        "liveEval": true
    },
    {
        "key": "shadowColor",
        "section": "shadows",
        "file": "theme",
        "path": [
            "decoration",
            "shadow"
        ],
        "luaKey": "color",
        "type": "color",
        "default": "#ee1a1a1a",
        "showIf": "shadowEnabled",
        "alpha": true,
        "labelKey": "config.hyprland.shadow_color",
        "labelFallback": "Color de sombra",
        "commentKey": "config.hyprland.shadow_color_comment",
        "commentFallback": "Color y transparencia RGBA aplicados a la sombra de ventanas",
        "liveEval": true
    },
    {
        "key": "blurEnabled",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "enabled",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.blur_enabled",
        "commentKey": "config.hyprland.blur_enabled_comment",
        "liveEval": true
    },
    {
        "key": "blurVariant",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "variant",
        "type": "enum",
        "default": "kawase",
        "showIf": "blurEnabled",
        "widget": "combobox",
        "values": [
            "kawase",
            "frost",
            "acrylic",
            "aurora",
            "haze",
            "prism",
            "drops",
            "heat_shimmer",
            "ripple",
            "water",
            "fluid_jar"
        ],
        "labelItems": [
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": "config.hyprland.blur_var_aurora",
                "fallback": "Aurora Borealis"
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            }
        ],
        "labelKey": "config.hyprland.blur_variant",
        "labelFallback": "Blur shader variant",
        "commentKey": "config.hyprland.blur_variant_comment",
        "commentFallback": "Blur and optical refraction shader",
        "liveEval": false
    },
    {
        "key": "blurGlassSize",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "glass"
        ],
        "luaKey": "size",
        "type": "int",
        "min": 4,
        "max": 512,
        "default": 44,
        "showIf": [
            "blurEnabled",
            "blurVariant:frost|prism|drops|heat_shimmer|aurora"
        ],
        "subheaderKey": null,
        "labelKey": null,
        "commentKey": "config.hyprland.blur_glass_size_comment",
        "commentFallback": "Escala de la textura interna de refracción y dispersión vítrea",
        "liveEval": true
    },
    {
        "key": "blurGlassRefraction",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "glass"
        ],
        "luaKey": "refraction",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 20.0,
        "default": 3.7,
        "showIf": [
            "blurEnabled",
            "blurVariant:frost|prism|drops|heat_shimmer|aurora"
        ],
        "labelKey": "config.hyprland.blur_glass_refraction",
        "labelFallback": "Refracción de cristal",
        "commentKey": "config.hyprland.blur_glass_refraction_comment",
        "commentFallback": "Fuerza de desviación de los rayos de luz a través del vidrio",
        "liveEval": true
    },
    {
        "key": "blurGlassRoughness",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "glass"
        ],
        "luaKey": "roughness",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.23,
        "showIf": [
            "blurEnabled",
            "blurVariant:frost|prism|drops|heat_shimmer|aurora"
        ],
        "labelKey": "config.hyprland.blur_glass_roughness",
        "labelFallback": "Rugosidad superficial",
        "commentKey": "config.hyprland.blur_glass_roughness_comment",
        "commentFallback": "Difusión del reflejo óptico sobre la superficie esmerilada",
        "liveEval": true
    },
    {
        "key": "blurDropsSpeed",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "drops"
        ],
        "luaKey": "speed",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 10.0,
        "default": 3.0,
        "showIf": [
            "blurEnabled",
            "blurVariant:drops"
        ],
        "subheaderKey": null,
        "labelKey": "config.hyprland.blur_drops_speed",
        "labelFallback": "Velocidad de lluvia",
        "commentKey": "config.hyprland.blur_drops_speed_comment",
        "commentFallback": "Frecuencia y velocidad de caída de las gotas animadas",
        "liveEval": true
    },
    {
        "key": "blurHeatShimmerSpeed",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "heat_shimmer"
        ],
        "luaKey": "speed",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 10.0,
        "default": 1.0,
        "showIf": [
            "blurEnabled",
            "blurVariant:heat_shimmer"
        ],
        "subheaderKey": null,
        "labelKey": "config.hyprland.blur_heat_shimmer_speed",
        "labelFallback": "Velocidad de distorsión térmica",
        "commentKey": "config.hyprland.blur_heat_shimmer_speed_comment",
        "commentFallback": "Ritmo de oscilación del aire caliente simulado",
        "liveEval": true
    },
    {
        "key": "blurAcrylicRefraction",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "acrylic"
        ],
        "luaKey": "refraction",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 48.0,
        "default": 22.0,
        "showIf": [
            "blurEnabled",
            "blurVariant:acrylic"
        ],
        "subheaderKey": null,
        "labelKey": "config.hyprland.blur_acrylic_refraction",
        "labelFallback": "Refracción de acrílico",
        "commentKey": "config.hyprland.blur_acrylic_refraction_comment",
        "commentFallback": "Distorsión óptica del material acrílico",
        "liveEval": true
    },
    {
        "key": "blurAcrylicBulb",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "acrylic"
        ],
        "luaKey": "bulb",
        "type": "int",
        "min": 4,
        "max": 256,
        "default": 52,
        "showIf": [
            "blurEnabled",
            "blurVariant:acrylic"
        ],
        "labelKey": null,
        "commentKey": "config.hyprland.blur_acrylic_bulb_comment",
        "commentFallback": "Extensión del gradiente de difusión lumínica",
        "liveEval": true
    },
    {
        "key": "blurAcrylicClarity",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "acrylic"
        ],
        "luaKey": "clarity",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.82,
        "showIf": [
            "blurEnabled",
            "blurVariant:acrylic"
        ],
        "labelKey": "config.hyprland.blur_acrylic_clarity",
        "labelFallback": "Claridad / Transparencia",
        "commentKey": "config.hyprland.blur_acrylic_clarity_comment",
        "commentFallback": "Nivel de nitidez del fondo visto a través del acrílico",
        "liveEval": true
    },
    {
        "key": "blurAcrylicAberration",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "acrylic"
        ],
        "luaKey": "aberration",
        "type": "real",
        "decimals": 3,
        "min": 0.0,
        "max": 0.25,
        "default": 0.045,
        "showIf": [
            "blurEnabled",
            "blurVariant:acrylic"
        ],
        "labelKey": "config.hyprland.blur_acrylic_aberration",
        "labelFallback": "Aberración cromática",
        "commentKey": "config.hyprland.blur_acrylic_aberration_comment",
        "commentFallback": "Separación de canales RGB en los bordes de refracción",
        "liveEval": true
    },
    {
        "key": "blurAcrylicTint",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "acrylic"
        ],
        "luaKey": "tint",
        "type": "color",
        "default": "#1f000000",
        "showIf": [
            "blurEnabled",
            "blurVariant:acrylic"
        ],
        "alpha": true,
        "labelKey": "config.hyprland.blur_acrylic_tint",
        "labelFallback": "Tinte cromático acrílico",
        "commentKey": "config.hyprland.blur_acrylic_tint_comment",
        "commentFallback": "Tonalidad y absorción de color aplicada al cuerpo del acrílico",
        "liveEval": true
    },
    {
        "key": "blurAuroraSpeed",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "aurora"
        ],
        "luaKey": "speed",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 10.0,
        "default": 1.0,
        "showIf": [
            "blurEnabled",
            "blurVariant:aurora"
        ],
        "subheaderKey": "config.hyprland.sub_aurora",
        "subheaderFallback": "Aurora Boreal",
        "labelKey": "config.hyprland.blur_aurora_speed",
        "labelFallback": "Velocidad de aurora",
        "commentKey": "config.hyprland.blur_aurora_speed_comment",
        "commentFallback": "Velocidad de desplazamiento del manto de luces boreales",
        "liveEval": true
    },
    {
        "key": "blurAuroraIntensity",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "aurora"
        ],
        "luaKey": "intensity",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.35,
        "showIf": [
            "blurEnabled",
            "blurVariant:aurora"
        ],
        "labelKey": "config.hyprland.blur_aurora_intensity",
        "labelFallback": "Intensidad de luminiscencia",
        "commentKey": "config.hyprland.blur_aurora_intensity_comment",
        "commentFallback": "Brillo emitido por las ondas boreales",
        "liveEval": true
    },
    {
        "key": "blurAuroraColor1",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "aurora"
        ],
        "luaKey": "color1",
        "type": "color",
        "default": "#29f0a0ff",
        "showIf": [
            "blurEnabled",
            "blurVariant:aurora"
        ],
        "alpha": true,
        "labelKey": "config.hyprland.blur_aurora_color1",
        "labelFallback": "Color primario de aurora",
        "commentKey": "config.hyprland.blur_aurora_color1_comment",
        "commentFallback": "Tonalidad de la cresta superior boreal",
        "liveEval": true
    },
    {
        "key": "blurAuroraColor2",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "aurora"
        ],
        "luaKey": "color2",
        "type": "color",
        "default": "#7a4dffff",
        "showIf": [
            "blurEnabled",
            "blurVariant:aurora"
        ],
        "alpha": true,
        "labelKey": "config.hyprland.blur_aurora_color2",
        "labelFallback": "Color secundario de aurora",
        "commentKey": "config.hyprland.blur_aurora_color2_comment",
        "commentFallback": "Tonalidad de la base y valles boreales",
        "liveEval": true
    },
    {
        "key": "blurHazeIntensity",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "haze"
        ],
        "luaKey": "intensity",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.12,
        "showIf": [
            "blurEnabled",
            "blurVariant:haze"
        ],
        "subheaderKey": null,
        "labelKey": "config.hyprland.blur_haze_intensity",
        "labelFallback": "Densidad de niebla",
        "commentKey": "config.hyprland.blur_haze_intensity_comment",
        "commentFallback": "Opacidad volumétrica de la bruma iridiscente",
        "liveEval": true
    },
    {
        "key": "blurHazeIridescence",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "haze"
        ],
        "luaKey": "iridescence",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.14,
        "showIf": [
            "blurEnabled",
            "blurVariant:haze"
        ],
        "labelKey": "config.hyprland.blur_haze_iridescence",
        "labelFallback": "Reflexión iridiscente",
        "commentKey": "config.hyprland.blur_haze_iridescence_comment",
        "commentFallback": "Fuerza del arcoíris refractivo según el ángulo de incidencia",
        "liveEval": true
    },
    {
        "key": "blurRippleStrength",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "ripple"
        ],
        "luaKey": "strength",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 32.0,
        "default": 30.0,
        "showIf": [
            "blurEnabled",
            "blurVariant:ripple"
        ],
        "subheaderKey": null,
        "labelKey": "config.hyprland.blur_ripple_strength",
        "labelFallback": "Fuerza de onda",
        "commentKey": "config.hyprland.blur_ripple_strength_comment",
        "commentFallback": "Amplitud de la onda expansiva al interactuar",
        "liveEval": true
    },
    {
        "key": "blurRippleRadius",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "ripple"
        ],
        "luaKey": "radius",
        "type": "int",
        "min": 1,
        "max": 1000,
        "default": 400,
        "showIf": [
            "blurEnabled",
            "blurVariant:ripple"
        ],
        "labelKey": null,
        "commentKey": "config.hyprland.blur_ripple_radius_comment",
        "commentFallback": "Alcance máximo en píxeles del frente de onda",
        "liveEval": true
    },
    {
        "key": "blurRippleWidth",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "ripple"
        ],
        "luaKey": "width",
        "type": "int",
        "min": 1,
        "max": 200,
        "default": 32,
        "showIf": [
            "blurEnabled",
            "blurVariant:ripple"
        ],
        "labelKey": null,
        "commentKey": "config.hyprland.blur_ripple_width_comment",
        "commentFallback": "Anchura de cresta de la perturbación",
        "liveEval": true
    },
    {
        "key": "blurRippleDuration",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "ripple"
        ],
        "luaKey": "duration",
        "type": "real",
        "decimals": 2,
        "min": 0.05,
        "max": 5.0,
        "default": 0.45,
        "showIf": [
            "blurEnabled",
            "blurVariant:ripple"
        ],
        "labelKey": null,
        "commentKey": "config.hyprland.blur_ripple_duration_comment",
        "commentFallback": "Tiempo de persistencia de la onda antes de disiparse",
        "liveEval": true
    },
    {
        "key": "blurWaterStrength",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "water"
        ],
        "luaKey": "strength",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 32.0,
        "default": 32.0,
        "showIf": [
            "blurEnabled",
            "blurVariant:water"
        ],
        "subheaderKey": null,
        "labelKey": "config.hyprland.blur_water_strength",
        "labelFallback": "Tensión superficial",
        "commentKey": "config.hyprland.blur_water_strength_comment",
        "commentFallback": "Magnitud de la deformación líquida",
        "liveEval": true
    },
    {
        "key": "blurWaterRadius",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "water"
        ],
        "luaKey": "radius",
        "type": "int",
        "min": 1,
        "max": 1000,
        "default": 20,
        "showIf": [
            "blurEnabled",
            "blurVariant:water"
        ],
        "labelKey": null,
        "commentKey": "config.hyprland.blur_water_radius_comment",
        "commentFallback": "Tamaño del punto de perturbación acuática",
        "liveEval": true
    },
    {
        "key": "blurWaterSpeed",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "water"
        ],
        "luaKey": "speed",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 10.0,
        "default": 0.76,
        "showIf": [
            "blurEnabled",
            "blurVariant:water"
        ],
        "labelKey": "config.hyprland.blur_water_speed",
        "labelFallback": "Velocidad de propagación",
        "commentKey": "config.hyprland.blur_water_speed_comment",
        "commentFallback": "Rapidez con la que viaja la ondulación en el fluido",
        "liveEval": true
    },
    {
        "key": "blurWaterDamping",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "water"
        ],
        "luaKey": "damping",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.95,
        "showIf": [
            "blurEnabled",
            "blurVariant:water"
        ],
        "labelKey": "config.hyprland.blur_water_damping",
        "labelFallback": "Amortiguación viscosa",
        "commentKey": null,
        "liveEval": true
    },
    {
        "key": "blurWaterDuration",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "water"
        ],
        "luaKey": "duration",
        "type": "real",
        "decimals": 1,
        "min": 0.5,
        "max": 60.0,
        "default": 12.0,
        "showIf": [
            "blurEnabled",
            "blurVariant:water"
        ],
        "labelKey": null,
        "commentKey": "config.hyprland.blur_water_duration_comment",
        "commentFallback": "Ventana de simulación de ondas líquidas",
        "liveEval": true
    },
    {
        "key": "blurFluidJarColor",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "fluid_jar"
        ],
        "luaKey": "color",
        "type": "color",
        "default": "#cc3399ff",
        "showIf": [
            "blurEnabled",
            "blurVariant:fluid_jar"
        ],
        "alpha": true,
        "subheaderKey": null,
        "labelKey": "config.hyprland.blur_fluid_jar_color",
        "labelFallback": "Color del líquido",
        "commentKey": "config.hyprland.blur_fluid_jar_color_comment",
        "commentFallback": "Pigmento y densidad del fluido simulado",
        "liveEval": true
    },
    {
        "key": "blurFluidJarSpeed",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "fluid_jar"
        ],
        "luaKey": "speed",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 10.0,
        "default": 3.7,
        "showIf": [
            "blurEnabled",
            "blurVariant:fluid_jar"
        ],
        "labelKey": "config.hyprland.blur_fluid_jar_speed",
        "labelFallback": "Velocidad de flujo",
        "commentKey": "config.hyprland.blur_fluid_jar_speed_comment",
        "commentFallback": "Velocidad interna de la corriente fluida",
        "liveEval": true
    },
    {
        "key": "blurFluidJarFillAmount",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "fluid_jar"
        ],
        "luaKey": "fill_amount",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.5,
        "showIf": [
            "blurEnabled",
            "blurVariant:fluid_jar"
        ],
        "labelKey": "config.hyprland.blur_fluid_jar_fill_amount",
        "labelFallback": "Nivel de llenado",
        "commentKey": "config.hyprland.blur_fluid_jar_fill_amount_comment",
        "commentFallback": "Porcentaje de volumen de la ventana ocupado por el líquido",
        "liveEval": true
    },
    {
        "key": "blurFluidJarMass",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "fluid_jar"
        ],
        "luaKey": "mass",
        "type": "real",
        "decimals": 1,
        "min": 0.1,
        "max": 10.0,
        "default": 1.4,
        "showIf": [
            "blurEnabled",
            "blurVariant:fluid_jar"
        ],
        "labelKey": "config.hyprland.blur_fluid_jar_mass",
        "labelFallback": "Masa del líquido",
        "commentKey": "config.hyprland.blur_fluid_jar_mass_comment",
        "commentFallback": "Inercia y peso de la masa acuática al mover la ventana",
        "liveEval": true
    },
    {
        "key": "blurFluidJarPrecision",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "fluid_jar"
        ],
        "luaKey": "precision",
        "type": "real",
        "decimals": 1,
        "min": 0.5,
        "max": 8.0,
        "default": 2.0,
        "showIf": [
            "blurEnabled",
            "blurVariant:fluid_jar"
        ],
        "labelKey": "config.hyprland.blur_fluid_jar_precision",
        "labelFallback": "Precisión de simulación",
        "commentKey": "config.hyprland.blur_fluid_jar_precision_comment",
        "commentFallback": "Resolución de muestreo de la dinámica de fluidos",
        "liveEval": true
    },
    {
        "key": "blurFluidJarTurbulence",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "fluid_jar"
        ],
        "luaKey": "turbulence",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 5.0,
        "default": 1.2,
        "showIf": [
            "blurEnabled",
            "blurVariant:fluid_jar"
        ],
        "labelKey": "config.hyprland.blur_fluid_jar_turbulence",
        "labelFallback": "Turbulencia interna",
        "commentKey": "config.hyprland.blur_fluid_jar_turbulence_comment",
        "commentFallback": "Caos y remolinos generados por el oleaje",
        "liveEval": true
    },
    {
        "key": "blurFluidJarDistortion",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur",
            "fluid_jar"
        ],
        "luaKey": "distortion",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 10.0,
        "default": 8.0,
        "showIf": [
            "blurEnabled",
            "blurVariant:fluid_jar"
        ],
        "labelKey": "config.hyprland.blur_fluid_jar_distortion",
        "labelFallback": "Distorsión de refracción",
        "commentKey": "config.hyprland.blur_fluid_jar_distortion_comment",
        "commentFallback": "Deformación visual del contenido bajo la superficie líquida",
        "liveEval": true
    },
    {
        "key": "blurProportional",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "proportional",
        "type": "bool",
        "default": false,
        "showIf": "blurEnabled",
        "subheaderKey": "config.hyprland.sub_general_blur",
        "subheaderFallback": "Parámetros Generales de Blur",
        "labelKey": "config.hyprland.blur_proportional",
        "labelFallback": "Desenfoque proporcional a la opacidad",
        "commentKey": "config.hyprland.blur_proportional_comment",
        "commentFallback": "Escala la intensidad de blur según la transparencia. Sincroniza render:use_shader_blur_blend",
        "liveEval": true
    },
    {
        "key": "blurSize",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "size",
        "type": "int",
        "min": 1,
        "max": 20,
        "default": 3,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.blur_size",
        "commentKey": "config.hyprland.blur_size_comment",
        "liveEval": true
    },
    {
        "key": "blurPasses",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "passes",
        "type": "int",
        "min": 1,
        "max": 10,
        "default": 3,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.blur_passes",
        "commentKey": "config.hyprland.blur_passes_comment",
        "liveEval": true
    },
    {
        "key": "blurNoise",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "noise",
        "type": "real",
        "decimals": 5,
        "min": 0.0,
        "max": 1.0,
        "default": 0.012,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.noise",
        "commentKey": "config.hyprland.noise_comment",
        "liveEval": true
    },
    {
        "key": "blurContrast",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "contrast",
        "type": "real",
        "decimals": 3,
        "min": 0.0,
        "max": 2.0,
        "default": 1.096,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.contrast",
        "commentKey": "config.hyprland.contrast_comment",
        "liveEval": true
    },
    {
        "key": "blurBrightness",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "brightness",
        "type": "real",
        "decimals": 3,
        "min": 0.0,
        "max": 2.0,
        "default": 1.0,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.brightness",
        "commentKey": "config.hyprland.brightness_comment",
        "liveEval": true
    },
    {
        "key": "blurVibrancy",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "vibrancy",
        "type": "real",
        "decimals": 3,
        "min": 0.0,
        "max": 1.0,
        "default": 0.2,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.vibrancy",
        "commentKey": "config.hyprland.vibrancy_comment",
        "liveEval": true
    },
    {
        "key": "blurVibrancyDarkness",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "vibrancy_darkness",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 1.0,
        "default": 0.2,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.vibrancy_darkness",
        "commentKey": "config.hyprland.vibrancy_darkness_comment",
        "liveEval": true
    },
    {
        "key": "blurIgnoreOpacity",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "ignore_opacity",
        "type": "bool",
        "default": true,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.ignore_opacity",
        "commentKey": "config.hyprland.ignore_opacity_comment",
        "liveEval": true
    },
    {
        "key": "blurNewOptimizations",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "new_optimizations",
        "type": "bool",
        "default": true,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.new_optimizations",
        "commentKey": "config.hyprland.new_optimizations_comment",
        "liveEval": true
    },
    {
        "key": "blurXray",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "xray",
        "type": "bool",
        "default": false,
        "showIf": [
            "blurEnabled",
            "blurNewOptimizations"
        ],
        "labelKey": "config.hyprland.xray",
        "commentKey": "config.hyprland.xray_comment",
        "liveEval": true
    },
    {
        "key": "blurSpecial",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "special",
        "type": "bool",
        "default": true,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.special",
        "commentKey": "config.hyprland.special_comment",
        "liveEval": true
    },
    {
        "key": "blurPopups",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "popups",
        "type": "bool",
        "default": true,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.popups",
        "commentKey": "config.hyprland.popups_comment",
        "liveEval": true
    },
    {
        "key": "blurPopupsIgnorealpha",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "popups_ignorealpha",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 1.0,
        "default": 0.2,
        "showIf": [
            "blurEnabled",
            "blurPopups"
        ],
        "labelKey": "config.hyprland.popups_ignorealpha",
        "commentKey": "config.hyprland.popups_ignorealpha_comment",
        "liveEval": true
    },
    {
        "key": "blurInputMethods",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "input_methods",
        "type": "bool",
        "default": false,
        "showIf": "blurEnabled",
        "labelKey": "config.hyprland.input_methods",
        "commentKey": "config.hyprland.input_methods_comment",
        "liveEval": true
    },
    {
        "key": "blurInputMethodsIgnorealpha",
        "section": "blur",
        "file": "theme",
        "path": [
            "decoration",
            "blur"
        ],
        "luaKey": "input_methods_ignorealpha",
        "type": "real",
        "decimals": 1,
        "min": 0.0,
        "max": 1.0,
        "default": 0.2,
        "showIf": [
            "blurEnabled",
            "blurInputMethods"
        ],
        "labelKey": "config.hyprland.input_methods_ignorealpha",
        "commentKey": "config.hyprland.input_methods_ignorealpha_comment",
        "liveEval": true
    },
    {
        "key": "wobbleEnabled",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "wobble"
        ],
        "luaKey": "enabled",
        "type": "bool",
        "default": false,
        "labelKey": null,
        "commentKey": "config.hyprland.wobble_enabled_comment",
        "commentFallback": "Efecto elástico y deformable al arrastrar o redimensionar ventanas",
        "liveEval": true
    },
    {
        "key": "wobbleMesh",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "wobble"
        ],
        "luaKey": "mesh",
        "type": "int",
        "min": 2,
        "max": 32,
        "default": 20,
        "showIf": "wobbleEnabled",
        "labelKey": "config.hyprland.wobble_mesh",
        "labelFallback": "Densidad de malla de deformación",
        "commentKey": null,
        "liveEval": true
    },
    {
        "key": "wobbleStiffness",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "wobble"
        ],
        "luaKey": "stiffness",
        "type": "int",
        "min": 1,
        "max": 1000,
        "default": 400,
        "showIf": "wobbleEnabled",
        "labelKey": null,
        "commentKey": "config.hyprland.wobble_stiffness_comment",
        "commentFallback": "Fuerza de recuperación de la forma original",
        "liveEval": true
    },
    {
        "key": "wobbleDamping",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "wobble"
        ],
        "luaKey": "damping",
        "type": "int",
        "min": 0,
        "max": 100,
        "default": 12,
        "showIf": "wobbleEnabled",
        "labelKey": null,
        "commentKey": "config.hyprland.wobble_damping_comment",
        "commentFallback": "Freno que evita oscilaciones y rebotes infinitos",
        "liveEval": true
    },
    {
        "key": "wobbleMass",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "wobble"
        ],
        "luaKey": "mass",
        "type": "real",
        "decimals": 1,
        "min": 0.1,
        "max": 10.0,
        "default": 1.0,
        "showIf": "wobbleEnabled",
        "labelKey": "config.hyprland.wobble_mass",
        "labelFallback": "Masa de la ventana",
        "commentKey": "config.hyprland.wobble_mass_comment",
        "commentFallback": "Inercia al acelerar o frenar el movimiento de la ventana",
        "liveEval": true
    },
    {
        "key": "wobbleIntensity",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "wobble"
        ],
        "luaKey": "intensity",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 2.0,
        "default": 0.5,
        "showIf": "wobbleEnabled",
        "labelKey": "config.hyprland.wobble_intensity",
        "labelFallback": "Intensidad de deformación",
        "commentKey": "config.hyprland.wobble_intensity_comment",
        "commentFallback": "Escala máxima de torsión permitida en la geometría",
        "liveEval": true
    },
    {
        "key": "glowEnabled",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "glow"
        ],
        "luaKey": "enabled",
        "type": "bool",
        "default": false,
        "subheaderKey": null,
        "labelKey": null,
        "commentKey": "config.hyprland.glow_enabled_comment",
        "commentFallback": "Halo luminoso dibujado hacia el interior de las ventanas",
        "liveEval": true
    },
    {
        "key": "glowRange",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "glow"
        ],
        "luaKey": "range",
        "type": "int",
        "min": 0,
        "max": 100,
        "default": 100,
        "showIf": "glowEnabled",
        "labelKey": null,
        "commentKey": "config.hyprland.glow_range_comment",
        "commentFallback": "Profundidad hacia el interior del marco alcanzada por el brillo",
        "liveEval": true
    },
    {
        "key": "glowRenderPower",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "glow"
        ],
        "luaKey": "render_power",
        "type": "int",
        "min": 1,
        "max": 4,
        "default": 4,
        "showIf": "glowEnabled",
        "labelKey": "config.hyprland.glow_render_power",
        "labelFallback": "Potencia de renderizado de glow",
        "commentKey": "config.hyprland.glow_render_power_comment",
        "commentFallback": "Exponente de caída del gradiente luminoso",
        "liveEval": true
    },
    {
        "key": "glowColor",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "glow"
        ],
        "luaKey": "color",
        "type": "color",
        "default": "#40ff0000",
        "showIf": "glowEnabled",
        "alpha": true,
        "labelKey": "config.hyprland.glow_color",
        "labelFallback": "Color de resplandor activo",
        "commentKey": "config.hyprland.glow_color_comment",
        "commentFallback": "Color RGBA del brillo interno en la ventana activa",
        "liveEval": true
    },
    {
        "key": "glowColorInactive",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "glow"
        ],
        "luaKey": "color_inactive",
        "type": "color",
        "default": "#18ffffff",
        "showIf": "glowEnabled",
        "alpha": true,
        "labelKey": "config.hyprland.glow_color_inactive",
        "labelFallback": "Color de resplandor inactivo",
        "commentKey": "config.hyprland.glow_color_inactive_comment",
        "commentFallback": "Color RGBA del resplandor en ventanas sin foco",
        "liveEval": true
    },
    {
        "key": "motionBlurEnabled",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "motion_blur"
        ],
        "luaKey": "enabled",
        "type": "bool",
        "default": false,
        "subheaderKey": "config.hyprland.sub_motion_blur",
        "subheaderFallback": "Desenfoque de Movimiento",
        "labelKey": null,
        "commentKey": "config.hyprland.motion_blur_enabled_comment",
        "commentFallback": "Difumina ventanas a lo largo de su trayectoria durante animaciones rápidas",
        "liveEval": true
    },
    {
        "key": "motionBlurSamples",
        "section": "effects",
        "file": "theme",
        "path": [
            "decoration",
            "motion_blur"
        ],
        "luaKey": "samples",
        "type": "int",
        "min": 1,
        "max": 64,
        "default": 7,
        "showIf": "motionBlurEnabled",
        "labelKey": "config.hyprland.motion_blur_samples",
        "labelFallback": "Muestras de desenfoque",
        "commentKey": null,
        "liveEval": true
    },
    {
        "key": "animationsEnabled",
        "section": "animations",
        "file": "theme",
        "path": [
            "animations"
        ],
        "luaKey": "enabled",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.animations_enabled",
        "commentKey": "config.hyprland.animations_enabled_comment",
        "liveEval": true
    },
    {
        "key": "animationsWorkspaceWraparound",
        "section": "animations",
        "file": "theme",
        "path": [
            "animations"
        ],
        "luaKey": "workspace_wraparound",
        "type": "bool",
        "default": false,
        "showIf": "animationsEnabled",
        "labelKey": "config.hyprland.animations_workspace_wraparound",
        "labelFallback": "Animación circular de workspaces",
        "commentKey": "config.hyprland.animations_workspace_wraparound_comment",
        "commentFallback": "Anima la transición circular envolvente al pasar del último workspace al primero",
        "liveEval": true
    },
    {
        "key": "layout",
        "section": "layout",
        "file": "theme",
        "path": [
            "general"
        ],
        "luaKey": "layout",
        "type": "enum",
        "default": "dwindle",
        "values": [
            "dwindle",
            "master",
            "scrolling",
            "monocle"
        ],
        "labelItems": [
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            }
        ],
        "labelKey": "config.hyprland.layout",
        "commentKey": "config.hyprland.layout_comment",
        "liveEval": false
    },
    {
        "key": "preserveSplit",
        "section": "layout",
        "file": "theme",
        "path": [
            "dwindle"
        ],
        "luaKey": "preserve_split",
        "type": "bool",
        "default": true,
        "showIf": "layout:dwindle",
        "subheaderKey": "config.hyprland.sub_dwindle",
        "subheaderFallback": "Opciones de Dwindle",
        "labelKey": "config.hyprland.preserve_split",
        "commentKey": "config.hyprland.preserve_split_comment",
        "liveEval": true
    },
    {
        "key": "smartSplit",
        "section": "layout",
        "file": "theme",
        "path": [
            "dwindle"
        ],
        "luaKey": "smart_split",
        "type": "bool",
        "default": false,
        "showIf": "layout:dwindle",
        "labelKey": "config.hyprland.smart_split",
        "commentKey": "config.hyprland.smart_split_comment",
        "liveEval": true
    },
    {
        "key": "dwindleForceSplit",
        "section": "layout",
        "file": "theme",
        "path": [
            "dwindle"
        ],
        "luaKey": "force_split",
        "type": "int",
        "min": 0,
        "max": 2,
        "default": 0,
        "showIf": "layout:dwindle",
        "labelKey": "config.hyprland.dwindle_force_split",
        "labelFallback": "Forzar división",
        "commentKey": "config.hyprland.dwindle_force_split_comment",
        "commentFallback": "0 = según cursor, 1 = siempre a la derecha/abajo, 2 = arriba/izquierda",
        "liveEval": true
    },
    {
        "key": "dwindleDefaultSplitRatio",
        "section": "layout",
        "file": "theme",
        "path": [
            "dwindle"
        ],
        "luaKey": "default_split_ratio",
        "type": "real",
        "decimals": 2,
        "min": 0.1,
        "max": 1.9,
        "default": 1.0,
        "showIf": "layout:dwindle",
        "labelKey": "config.hyprland.dwindle_default_split_ratio",
        "labelFallback": "Proporción por defecto de división",
        "commentKey": null,
        "liveEval": true
    },
    {
        "key": "dwindleSmartResizing",
        "section": "layout",
        "file": "theme",
        "path": [
            "dwindle"
        ],
        "luaKey": "smart_resizing",
        "type": "bool",
        "default": true,
        "showIf": "layout:dwindle",
        "labelKey": "config.hyprland.dwindle_smart_resizing",
        "labelFallback": "Redimensionado inteligente",
        "commentKey": "config.hyprland.dwindle_smart_resizing_comment",
        "commentFallback": "Redimensiona la línea de separación independientemente de la ventana enfocada",
        "liveEval": true
    },
    {
        "key": "dwindlePreciseMouseMove",
        "section": "layout",
        "file": "theme",
        "path": [
            "dwindle"
        ],
        "luaKey": "precise_mouse_move",
        "type": "bool",
        "default": false,
        "showIf": "layout:dwindle",
        "labelKey": "config.hyprland.dwindle_precise_mouse_move",
        "labelFallback": "Movimiento preciso de ventanas con mouse",
        "commentKey": "config.hyprland.dwindle_precise_mouse_move_comment",
        "commentFallback": "Mueve ventanas dentro del árbol respetando la posición milimétrica del cursor",
        "liveEval": true
    },
    {
        "key": "masterOrientation",
        "section": "layout",
        "file": "theme",
        "path": [
            "master"
        ],
        "luaKey": "orientation",
        "type": "enum",
        "default": "left",
        "showIf": "layout:master",
        "values": [
            "left",
            "right",
            "top",
            "bottom",
            "center"
        ],
        "labelItems": [
            {
                "key": "config.hyprland.dir_left",
                "fallback": "Left"
            },
            {
                "key": "config.hyprland.dir_right",
                "fallback": "Right"
            },
            {
                "key": "config.hyprland.dir_up",
                "fallback": "Top"
            },
            {
                "key": "config.hyprland.dir_down",
                "fallback": "Bottom"
            },
            {
                "key": "config.hyprland.dir_center",
                "fallback": "Center"
            }
        ],
        "subheaderKey": "config.hyprland.sub_master",
        "subheaderFallback": "Opciones de Master",
        "labelKey": "config.hyprland.master_orientation",
        "labelFallback": "Ubicación de ventana maestra",
        "commentKey": "config.hyprland.master_orientation_comment",
        "commentFallback": "Lado de la pantalla donde reside la ventana principal master",
        "liveEval": false
    },
    {
        "key": "masterMfact",
        "section": "layout",
        "file": "theme",
        "path": [
            "master"
        ],
        "luaKey": "mfact",
        "type": "real",
        "decimals": 2,
        "min": 0.1,
        "max": 0.9,
        "default": 0.55,
        "showIf": "layout:master",
        "labelKey": null,
        "commentKey": null,
        "liveEval": true
    },
    {
        "key": "masterNewStatus",
        "section": "layout",
        "file": "theme",
        "path": [
            "master"
        ],
        "luaKey": "new_status",
        "type": "enum",
        "default": "master",
        "showIf": "layout:master",
        "values": [
            "master",
            "slave",
            "inherit"
        ],
        "labelItems": [
            {
                "key": "config.hyprland.master_role_master",
                "fallback": "Master Window"
            },
            {
                "key": "config.hyprland.master_role_slave",
                "fallback": "Slave"
            },
            {
                "key": "config.hyprland.master_role_inherit",
                "fallback": "Inherit"
            }
        ],
        "labelKey": "config.hyprland.master_new_status",
        "labelFallback": "Rol de nuevas ventanas",
        "commentKey": "config.hyprland.master_new_status_comment",
        "commentFallback": "Si las nuevas ventanas se abren como maestras o en el área esclava",
        "liveEval": false
    },
    {
        "key": "masterNewOnTop",
        "section": "layout",
        "file": "theme",
        "path": [
            "master"
        ],
        "luaKey": "new_on_top",
        "type": "bool",
        "default": false,
        "showIf": "layout:master",
        "labelKey": "config.hyprland.master_new_on_top",
        "labelFallback": "Nuevas ventanas al tope del stack",
        "commentKey": "config.hyprland.master_new_on_top_comment",
        "commentFallback": "Inserta nuevas ventanas en la primera posición de la lista",
        "liveEval": true
    },
    {
        "key": "masterSmartResizing",
        "section": "layout",
        "file": "theme",
        "path": [
            "master"
        ],
        "luaKey": "smart_resizing",
        "type": "bool",
        "default": true,
        "showIf": "layout:master",
        "labelKey": "config.hyprland.master_smart_resizing",
        "labelFallback": "Redimensionado inteligente master",
        "commentKey": "config.hyprland.master_smart_resizing_comment",
        "commentFallback": "Redimensionamiento simétrico de columnas esclavas",
        "liveEval": true
    },
    {
        "key": "masterDropAtCursor",
        "section": "layout",
        "file": "theme",
        "path": [
            "master"
        ],
        "luaKey": "drop_at_cursor",
        "type": "bool",
        "default": true,
        "showIf": "layout:master",
        "labelKey": "config.hyprland.master_drop_at_cursor",
        "labelFallback": "Soltar en la posición del cursor",
        "commentKey": "config.hyprland.master_drop_at_cursor_comment",
        "commentFallback": "Al arrastrar una ventana, soltarla exactamente donde apunta el ratón",
        "liveEval": true
    },
    {
        "key": "scrollingColumnWidth",
        "section": "layout",
        "file": "theme",
        "path": [
            "scrolling"
        ],
        "luaKey": "column_width",
        "type": "real",
        "decimals": 2,
        "min": 0.1,
        "max": 1.0,
        "default": 0.5,
        "showIf": "layout:scrolling",
        "subheaderKey": "config.hyprland.sub_scrolling",
        "subheaderFallback": "Opciones de Scrolling",
        "labelKey": "config.hyprland.scrolling_column_width",
        "labelFallback": "Ancho de columna de scrolling",
        "commentKey": null,
        "liveEval": true
    },
    {
        "key": "scrollingDirection",
        "section": "layout",
        "file": "theme",
        "path": [
            "scrolling"
        ],
        "luaKey": "direction",
        "type": "enum",
        "default": "right",
        "showIf": "layout:scrolling",
        "values": [
            "right",
            "left",
            "down",
            "up"
        ],
        "labelItems": [
            {
                "key": "config.hyprland.scroll_dir_right",
                "fallback": "Rightward"
            },
            {
                "key": "config.hyprland.scroll_dir_left",
                "fallback": "Leftward"
            },
            {
                "key": "config.hyprland.scroll_dir_down",
                "fallback": "Downward"
            },
            {
                "key": "config.hyprland.scroll_dir_up",
                "fallback": "Upward"
            }
        ],
        "labelKey": "config.hyprland.scrolling_direction",
        "labelFallback": "Dirección de desplazamiento",
        "commentKey": "config.hyprland.scrolling_direction_comment",
        "commentFallback": "Eje en el que se ordenan las columnas desplazables",
        "liveEval": false
    },
    {
        "key": "scrollingFocusFitMethod",
        "section": "layout",
        "file": "theme",
        "path": [
            "scrolling"
        ],
        "luaKey": "focus_fit_method",
        "type": "enum",
        "default": "center",
        "showIf": "layout:scrolling",
        "values": [
            "center",
            "fit"
        ],
        "labelItems": [
            {
                "key": "config.hyprland.fit_center",
                "fallback": "Center on screen"
            },
            {
                "key": "config.hyprland.fit_margin",
                "fallback": "Fit to margin"
            }
        ],
        "labelKey": "config.hyprland.scrolling_focus_fit_method",
        "labelFallback": "Método de enfoque de columna",
        "commentKey": "config.hyprland.scrolling_focus_fit_method_comment",
        "commentFallback": "Alineación de la columna activa al recibir el foco",
        "liveEval": false
    },
    {
        "key": "scrollingFollowFocus",
        "section": "layout",
        "file": "theme",
        "path": [
            "scrolling"
        ],
        "luaKey": "follow_focus",
        "type": "bool",
        "default": true,
        "showIf": "layout:scrolling",
        "labelKey": "config.hyprland.scrolling_follow_focus",
        "labelFallback": "Seguir foco de ventana",
        "commentKey": "config.hyprland.scrolling_follow_focus_comment",
        "commentFallback": "Desplaza automáticamente la tira de columnas al cambiar el foco",
        "liveEval": true
    },
    {
        "key": "scrollingWrapFocus",
        "section": "layout",
        "file": "theme",
        "path": [
            "scrolling"
        ],
        "luaKey": "wrap_focus",
        "type": "bool",
        "default": true,
        "showIf": "layout:scrolling",
        "labelKey": "config.hyprland.scrolling_wrap_focus",
        "labelFallback": "Navegación envolvente en extremos",
        "commentKey": "config.hyprland.scrolling_wrap_focus_comment",
        "commentFallback": "Volver al primer elemento al avanzar más allá del último",
        "liveEval": true
    },
    {
        "key": "kbLayout",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "kb_layout",
        "type": "string",
        "default": "us,es",
        "labelKey": "config.hyprland.kb_layout",
        "commentKey": "config.hyprland.kb_layout_comment",
        "liveEval": false
    },
    {
        "key": "kbOptions",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "kb_options",
        "type": "string",
        "default": "grp:win_space_toggle",
        "labelKey": "config.hyprland.kb_options",
        "commentKey": "config.hyprland.kb_options_comment",
        "liveEval": false
    },
    {
        "key": "repeatRate",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "repeat_rate",
        "type": "int",
        "min": 10,
        "max": 100,
        "default": 25,
        "labelKey": "config.hyprland.repeat_rate",
        "commentKey": "config.hyprland.repeat_rate_comment",
        "liveEval": true
    },
    {
        "key": "repeatDelay",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "repeat_delay",
        "type": "int",
        "min": 200,
        "max": 1000,
        "default": 600,
        "labelKey": "config.hyprland.repeat_delay",
        "commentKey": "config.hyprland.repeat_delay_comment",
        "liveEval": true
    },
    {
        "key": "numlockByDefault",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "numlock_by_default",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.numlock_by_default",
        "commentKey": "config.hyprland.numlock_by_default_comment",
        "liveEval": true
    },
    {
        "key": "sensitivity",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "sensitivity",
        "type": "real",
        "decimals": 2,
        "min": -1.0,
        "max": 1.0,
        "default": 0.0,
        "labelKey": "config.hyprland.sensitivity",
        "commentKey": "config.hyprland.sensitivity_comment",
        "liveEval": true
    },
    {
        "key": "accelProfile",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "accel_profile",
        "type": "enum",
        "default": "flat",
        "values": [
            "flat",
            "adaptive"
        ],
        "labelItems": [
            {
                "key": null,
                "fallback": null
            },
            {
                "key": "config.hyprland.accel_adaptive",
                "fallback": "Adaptive"
            }
        ],
        "labelKey": "config.hyprland.accel_profile",
        "commentKey": "config.hyprland.accel_profile_comment",
        "liveEval": false
    },
    {
        "key": "forceNoAccel",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "force_no_accel",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.force_no_accel",
        "commentKey": "config.hyprland.force_no_accel_comment",
        "liveEval": true
    },
    {
        "key": "scrollFactor",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "scroll_factor",
        "type": "real",
        "decimals": 2,
        "min": 0.1,
        "max": 5.0,
        "default": 1.0,
        "labelKey": "config.hyprland.scroll_factor",
        "labelFallback": "Factor de desplazamiento del ratón",
        "commentKey": "config.hyprland.scroll_factor_comment",
        "commentFallback": "Multiplicador de velocidad para la rueda del ratón",
        "liveEval": true
    },
    {
        "key": "leftHanded",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "left_handed",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.left_handed",
        "commentKey": "config.hyprland.left_handed_comment",
        "liveEval": true
    },
    {
        "key": "followMouse",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "follow_mouse",
        "type": "int",
        "min": 0,
        "max": 3,
        "default": 1,
        "labelKey": "config.hyprland.follow_mouse",
        "commentKey": "config.hyprland.follow_mouse_comment",
        "liveEval": true
    },
    {
        "key": "followMouseShrink",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "follow_mouse_shrink",
        "type": "int",
        "min": 0,
        "max": 300,
        "default": 0,
        "showIf": "followMouse:1",
        "labelKey": null,
        "commentKey": "config.hyprland.follow_mouse_shrink_comment",
        "commentFallback": "Distancia desde el borde requerida para transferir el foco a la ventana",
        "liveEval": true
    },
    {
        "key": "mouseRefocus",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "mouse_refocus",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.mouse_refocus",
        "commentKey": "config.hyprland.mouse_refocus_comment",
        "liveEval": true
    },
    {
        "key": "swallowFocusClick",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "swallow_focus_click",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.swallow_focus_click",
        "labelFallback": "Consumir clic al enfocar",
        "commentKey": "config.hyprland.swallow_focus_click_comment",
        "commentFallback": "El primer clic para cambiar de foco no activa botones ni acciones dentro de la app",
        "liveEval": true
    },
    {
        "key": "focusOnClose",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "focus_on_close",
        "type": "int",
        "min": 0,
        "max": 2,
        "default": 0,
        "labelKey": "config.hyprland.focus_on_close",
        "labelFallback": "Comportamiento de foco al cerrar ventana",
        "commentKey": "config.hyprland.focus_on_close_comment",
        "commentFallback": "0 = siguiente en árbol, 1 = ventana bajo el cursor, 2 = historial de uso reciente",
        "liveEval": true
    },
    {
        "key": "specialFallthrough",
        "section": "input",
        "file": "input",
        "path": [
            "input"
        ],
        "luaKey": "special_fallthrough",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.special_fallthrough",
        "labelFallback": "Paso de entrada en workspace especial",
        "commentKey": "config.hyprland.special_fallthrough_comment",
        "commentFallback": "Permite que eventos de clic sobre el fondo especial lleguen al workspace inferior",
        "liveEval": true
    },
    {
        "key": "naturalScroll",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "touchpad"
        ],
        "luaKey": "natural_scroll",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.natural_scroll",
        "commentKey": "config.hyprland.natural_scroll_comment",
        "liveEval": true
    },
    {
        "key": "tapToClick",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "touchpad"
        ],
        "luaKey": "tap_to_click",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.tap_to_click",
        "commentKey": "config.hyprland.tap_to_click_comment",
        "liveEval": true
    },
    {
        "key": "disableWhileTyping",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "touchpad"
        ],
        "luaKey": "disable_while_typing",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.disable_while_typing",
        "commentKey": "config.hyprland.disable_while_typing_comment",
        "liveEval": true
    },
    {
        "key": "touchpadClickfinger",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "touchpad"
        ],
        "luaKey": "clickfinger_behavior",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.touchpad_clickfinger",
        "commentKey": "config.hyprland.touchpad_clickfinger_comment",
        "liveEval": true
    },
    {
        "key": "touchpadTapAndDrag",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "touchpad"
        ],
        "luaKey": "tap_and_drag",
        "type": "bool",
        "default": true,
        "labelKey": null,
        "commentKey": "config.hyprland.touchpad_tap_and_drag_comment",
        "commentFallback": "Permite arrastrar elementos tocando dos veces sin presionar físicamente",
        "liveEval": true
    },
    {
        "key": "touchpadMiddleButtonEmulation",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "touchpad"
        ],
        "luaKey": "middle_button_emulation",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.touchpad_middle_button_emulation",
        "labelFallback": "Emulación de botón central",
        "commentKey": "config.hyprland.touchpad_middle_button_emulation_comment",
        "commentFallback": "Presionar botón izquierdo y derecho simultáneamente simula clic central",
        "liveEval": true
    },
    {
        "key": "touchpadDrag3fg",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "touchpad"
        ],
        "luaKey": "drag_3fg",
        "type": "int",
        "min": 0,
        "max": 2,
        "default": 0,
        "labelKey": "config.hyprland.touchpad_drag_3fg",
        "labelFallback": "Arrastre con 3 o 4 dedos",
        "commentKey": "config.hyprland.touchpad_drag_3fg_comment",
        "commentFallback": "0 = desactivado, 1 = arrastrar con 3 dedos, 2 = arrastrar con 4 dedos",
        "liveEval": true
    },
    {
        "key": "touchpadScrollFactor",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "touchpad"
        ],
        "luaKey": "scroll_factor",
        "type": "real",
        "decimals": 2,
        "min": 0.1,
        "max": 3.0,
        "default": 1.0,
        "labelKey": "config.hyprland.touchpad_scroll_factor",
        "commentKey": "config.hyprland.touchpad_scroll_factor_comment",
        "liveEval": true
    },
    {
        "key": "tabletEnabled",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "tablet"
        ],
        "luaKey": "enabled",
        "type": "bool",
        "default": false,
        "subheaderKey": "config.hyprland.sub_tablets",
        "subheaderFallback": "Tabletas Digitalizadoras y Pantallas Táctiles",
        "labelKey": "config.hyprland.tablet_enabled",
        "labelFallback": "Habilitar tabletas gráficas",
        "commentKey": "config.hyprland.tablet_enabled_comment",
        "commentFallback": "Soporte nativo para tabletas digitalizadoras Wacom/Huion/XPPen",
        "liveEval": true
    },
    {
        "key": "tabletRelativeInput",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "tablet"
        ],
        "luaKey": "relative_input",
        "type": "bool",
        "default": false,
        "showIf": "tabletEnabled",
        "labelKey": null,
        "commentKey": "config.hyprland.tablet_relative_input_comment",
        "commentFallback": "Usa coordenadas relativas en vez del mapeo absoluto sobre la pantalla",
        "liveEval": true
    },
    {
        "key": "tabletLeftHanded",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "tablet"
        ],
        "luaKey": "left_handed",
        "type": "bool",
        "default": false,
        "showIf": "tabletEnabled",
        "labelKey": "config.hyprland.tablet_left_handed",
        "labelFallback": "Orientación para zurdos",
        "commentKey": "config.hyprland.tablet_left_handed_comment",
        "commentFallback": "Invierte la rotación de la superficie táctil de la tableta",
        "liveEval": true
    },
    {
        "key": "touchdeviceEnabled",
        "section": "touchpad",
        "file": "input",
        "path": [
            "input",
            "touchdevice"
        ],
        "luaKey": "enabled",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.touchdevice_enabled",
        "labelFallback": "Habilitar pantallas táctiles",
        "commentKey": "config.hyprland.touchdevice_enabled_comment",
        "commentFallback": "Soporte táctil directo para monitores touch y convertibles 2 en 1",
        "liveEval": true
    },
    {
        "key": "workspaceSwipe",
        "section": "gestures",
        "file": "input",
        "path": [],
        "luaKey": "workspaceSwipe",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.workspace_swipe",
        "commentKey": "config.hyprland.workspace_swipe_comment",
        "liveEval": false
    },
    {
        "key": "workspaceSwipeDistance",
        "section": "gestures",
        "file": "input",
        "path": [
            "gestures"
        ],
        "luaKey": "workspace_swipe_distance",
        "type": "int",
        "min": 100,
        "max": 800,
        "default": 300,
        "showIf": "workspaceSwipe",
        "labelKey": null,
        "commentKey": "config.hyprland.workspace_swipe_distance_comment",
        "commentFallback": "Recorrido en el touchpad para completar el cambio de workspace",
        "liveEval": true
    },
    {
        "key": "workspaceSwipeInvert",
        "section": "gestures",
        "file": "input",
        "path": [
            "gestures"
        ],
        "luaKey": "workspace_swipe_invert",
        "type": "bool",
        "default": true,
        "showIf": "workspaceSwipe",
        "labelKey": "config.hyprland.workspace_swipe_invert",
        "labelFallback": "Invertir dirección de gesto",
        "commentKey": "config.hyprland.workspace_swipe_invert_comment",
        "commentFallback": "Invierte el eje horizontal del deslizamiento de workspaces",
        "liveEval": true
    },
    {
        "key": "workspaceSwipeCreateNew",
        "section": "gestures",
        "file": "input",
        "path": [
            "gestures"
        ],
        "luaKey": "workspace_swipe_create_new",
        "type": "bool",
        "default": true,
        "showIf": "workspaceSwipe",
        "labelKey": "config.hyprland.workspace_swipe_create_new",
        "labelFallback": "Crear nuevo workspace al deslizar",
        "commentKey": "config.hyprland.workspace_swipe_create_new_comment",
        "commentFallback": "Crea un workspace nuevo al deslizar más allá del último existente",
        "liveEval": true
    },
    {
        "key": "workspaceSwipeForever",
        "section": "gestures",
        "file": "input",
        "path": [
            "gestures"
        ],
        "luaKey": "workspace_swipe_forever",
        "type": "bool",
        "default": false,
        "showIf": "workspaceSwipe",
        "labelKey": "config.hyprland.workspace_swipe_forever",
        "commentKey": "config.hyprland.workspace_swipe_forever_comment",
        "liveEval": true
    },
    {
        "key": "workspaceSwipeCancelRatio",
        "section": "gestures",
        "file": "input",
        "path": [
            "gestures"
        ],
        "luaKey": "workspace_swipe_cancel_ratio",
        "type": "real",
        "decimals": 2,
        "min": 0.0,
        "max": 1.0,
        "default": 0.5,
        "showIf": "workspaceSwipe",
        "labelKey": "config.hyprland.workspace_swipe_cancel_ratio",
        "commentKey": "config.hyprland.workspace_swipe_cancel_ratio_comment",
        "liveEval": true
    },
    {
        "key": "workspaceSwipeMinSpeed",
        "section": "gestures",
        "file": "input",
        "path": [
            "gestures"
        ],
        "luaKey": "workspace_swipe_min_speed_to_force",
        "type": "int",
        "min": 0,
        "max": 100,
        "default": 20,
        "showIf": "workspaceSwipe",
        "labelKey": "config.hyprland.workspace_swipe_min_speed",
        "commentKey": "config.hyprland.workspace_swipe_min_speed_comment",
        "liveEval": true
    },
    {
        "key": "workspaceSwipeDirectionLock",
        "section": "gestures",
        "file": "input",
        "path": [
            "gestures"
        ],
        "luaKey": "workspace_swipe_direction_lock",
        "type": "bool",
        "default": true,
        "showIf": "workspaceSwipe",
        "labelKey": "config.hyprland.workspace_swipe_direction_lock",
        "commentKey": "config.hyprland.workspace_swipe_direction_lock_comment",
        "liveEval": true
    },
    {
        "key": "workspaceSwipeUseR",
        "section": "gestures",
        "file": "input",
        "path": [
            "gestures"
        ],
        "luaKey": "workspace_swipe_use_r",
        "type": "bool",
        "default": false,
        "showIf": "workspaceSwipe",
        "labelKey": "config.hyprland.workspace_swipe_use_r",
        "commentKey": "config.hyprland.workspace_swipe_use_r_comment",
        "liveEval": true
    },
    {
        "key": "cursorEnableHyprcursor",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "enable_hyprcursor",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.cursor_enable_hyprcursor",
        "labelFallback": "Habilitar Hyprcursor",
        "commentKey": "config.hyprland.cursor_enable_hyprcursor_comment",
        "commentFallback": "Motor vectorial de cursores de alta resolución sin pixelado",
        "liveEval": false
    },
    {
        "key": "cursorSyncGsettingsTheme",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "sync_gsettings_theme",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.cursor_sync_gsettings_theme",
        "labelFallback": "Sincronizar tema con GSettings",
        "commentKey": "config.hyprland.cursor_sync_gsettings_theme_comment",
        "commentFallback": "Mantiene sincronizado el tema de cursor con aplicaciones GTK y GNOME",
        "liveEval": false
    },
    {
        "key": "cursorNoHardwareCursors",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "no_hardware_cursors",
        "type": "int",
        "min": 0,
        "max": 2,
        "default": 1,
        "labelKey": "config.hyprland.cursor_no_hardware_cursors",
        "labelFallback": "Cursores por software",
        "commentKey": null,
        "liveEval": false
    },
    {
        "key": "cursorInactiveTimeout",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "inactive_timeout",
        "type": "int",
        "min": 0,
        "max": 30,
        "default": 0,
        "labelKey": null,
        "commentKey": null,
        "liveEval": true
    },
    {
        "key": "cursorHideOnKeyPress",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "hide_on_key_press",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.cursor_hide_on_key_press",
        "labelFallback": "Ocultar al escribir",
        "commentKey": "config.hyprland.cursor_hide_on_key_press_comment",
        "commentFallback": "Esconde el puntero al pulsar teclas en campos de texto",
        "liveEval": true
    },
    {
        "key": "cursorHideOnTouch",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "hide_on_touch",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.cursor_hide_on_touch",
        "labelFallback": "Ocultar al tocar pantalla",
        "commentKey": "config.hyprland.cursor_hide_on_touch_comment",
        "commentFallback": "Oculta el puntero mientras se usa la pantalla táctil",
        "liveEval": true
    },
    {
        "key": "cursorHideOnTablet",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "hide_on_tablet",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.cursor_hide_on_tablet",
        "labelFallback": "Ocultar al acercar lápiz óptico",
        "commentKey": "config.hyprland.cursor_hide_on_tablet_comment",
        "commentFallback": "Oculta el puntero estándar cuando el lápiz está en proximidad",
        "liveEval": true
    },
    {
        "key": "cursorNoWarps",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "no_warps",
        "type": "bool",
        "default": false,
        "labelKey": null,
        "commentKey": "config.hyprland.cursor_no_warps_comment",
        "commentFallback": "Evita que Hyprland teletransporte el cursor al cambiar de ventana o monitor",
        "liveEval": true
    },
    {
        "key": "cursorWarpOnMonitorChange",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "warp_on_monitor_change",
        "type": "enum",
        "default": -1,
        "showIf": "!cursorNoWarps",
        "widget": "combobox",
        "values": [
            -1,
            0,
            1,
            2
        ],
        "labelItems": [
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            },
            {
                "key": null,
                "fallback": null
            }
        ],
        "labelKey": "config.hyprland.cursor_warp_on_monitor_change",
        "labelFallback": "Salto al cambiar de monitor",
        "commentKey": "config.hyprland.cursor_warp_on_monitor_change_comment",
        "commentFallback": "-1 = heredar, 0 = desactivado, 1 = activado, 2 = forzar siempre",
        "liveEval": false
    },
    {
        "key": "cursorWarpOnChangeWorkspace",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "warp_on_change_workspace",
        "type": "int",
        "min": 0,
        "max": 2,
        "default": 0,
        "showIf": "!cursorNoWarps",
        "labelKey": "config.hyprland.cursor_warp_on_change_workspace",
        "labelFallback": "Salto al cambiar de workspace",
        "commentKey": "config.hyprland.cursor_warp_on_change_workspace_comment",
        "commentFallback": "0 = desactivado, 1 = centrar en ventana, 2 = mantener posición relativa",
        "liveEval": true
    },
    {
        "key": "cursorWarpOnToggleSpecial",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "warp_on_toggle_special",
        "type": "int",
        "min": 0,
        "max": 2,
        "default": 0,
        "showIf": "!cursorNoWarps",
        "labelKey": "config.hyprland.cursor_warp_on_toggle_special",
        "labelFallback": "Salto al abrir workspace especial",
        "commentKey": "config.hyprland.cursor_warp_on_toggle_special_comment",
        "commentFallback": "0 = desactivado, 1 = enfocar ventana especial, 2 = recordar posición",
        "liveEval": true
    },
    {
        "key": "cursorPersistentWarps",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "persistent_warps",
        "type": "bool",
        "default": false,
        "showIf": "!cursorNoWarps",
        "labelKey": "config.hyprland.cursor_persistent_warps",
        "labelFallback": "Recordar posición entre saltos",
        "commentKey": "config.hyprland.cursor_persistent_warps_comment",
        "commentFallback": "Recuerda dónde estaba el cursor en cada ventana antes de volver",
        "liveEval": true
    },
    {
        "key": "cursorWarpBackAfterNonMouse",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "warp_back_after_non_mouse_input",
        "type": "bool",
        "default": false,
        "showIf": "!cursorNoWarps",
        "labelKey": "config.hyprland.cursor_warp_back_after_non_mouse",
        "labelFallback": "Regresar cursor tras atajo de teclado",
        "commentKey": "config.hyprland.cursor_warp_back_after_non_mouse_comment",
        "commentFallback": "Devuelve el cursor a su lugar original si el foco se movió por teclado",
        "liveEval": true
    },
    {
        "key": "cursorZoomFactor",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "zoom_factor",
        "type": "real",
        "decimals": 1,
        "min": 1.0,
        "max": 10.0,
        "default": 1.0,
        "labelKey": "config.hyprland.cursor_zoom_factor",
        "labelFallback": "Factor de aumento / Lupa",
        "commentKey": "config.hyprland.cursor_zoom_factor_comment",
        "commentFallback": "Aumento de lupa en pantalla centrada en la posición del cursor",
        "liveEval": true
    },
    {
        "key": "cursorZoomRigid",
        "section": "cursor",
        "file": "input",
        "path": [
            "cursor"
        ],
        "luaKey": "zoom_rigid",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.cursor_zoom_rigid",
        "labelFallback": "Zoom rígido sin amortiguación",
        "commentKey": "config.hyprland.cursor_zoom_rigid_comment",
        "commentFallback": "Desactiva la interpolación suave de cámara durante el aumento",
        "liveEval": true
    },
    {
        "key": "layersHogKeyboardFocus",
        "section": "layers",
        "file": "windows",
        "path": [
            "layers"
        ],
        "luaKey": "layers_hog_keyboard_focus",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.layers_hog_keyboard_focus",
        "labelFallback": "Capas capturan foco exclusivo de teclado",
        "commentKey": "config.hyprland.layers_hog_keyboard_focus_comment",
        "commentFallback": "Evita fugas de eventos de teclado hacia ventanas detrás de menús o launchers",
        "liveEval": false
    },
    {
        "key": "allowNewTopLayersOverFullscreen",
        "section": "layers",
        "file": "windows",
        "path": [
            "layers"
        ],
        "luaKey": "allow_new_top_layers_over_existing_fullscreen",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.allow_new_top_layers_over_fullscreen",
        "labelFallback": "Permitir popups sobre juegos/fullscreen",
        "commentKey": "config.hyprland.allow_new_top_layers_over_fullscreen_comment",
        "commentFallback": "Muestra notificaciones, OSDs y launchers por encima de ventanas fullscreen",
        "liveEval": false
    },
    {
        "key": "renderUseFp16",
        "section": "render",
        "file": "windows",
        "path": [
            "render"
        ],
        "luaKey": "use_fp16",
        "type": "enum",
        "default": 2,
        "widget": "segmented",
        "values": [
            0,
            1,
            2
        ],
        "labelItems": [
            {
                "key": "config.hyprland.val_8bit",
                "fallback": "8-bit"
            },
            {
                "key": "config.hyprland.val_force_fp16",
                "fallback": "Forzar FP16"
            },
            {
                "key": "config.hyprland.val_auto",
                "fallback": "Automático"
            }
        ],
        "labelKey": "config.hyprland.render_use_fp16",
        "labelFallback": "Renderizado en precisión FP16",
        "commentKey": null,
        "liveEval": false
    },
    {
        "key": "renderUseShaderBlurBlend",
        "section": "render",
        "file": "windows",
        "path": [
            "render"
        ],
        "luaKey": "use_shader_blur_blend",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.render_use_shader_blur_blend",
        "labelFallback": "Mezcla de blur por shader",
        "commentKey": "config.hyprland.render_use_shader_blur_blend_comment",
        "commentFallback": "Requerido para el blur proporcional y transiciones visuales avanzadas",
        "liveEval": false
    },
    {
        "key": "renderDirectScanout",
        "section": "render",
        "file": "windows",
        "path": [
            "render"
        ],
        "luaKey": "direct_scanout",
        "type": "enum",
        "default": 0,
        "widget": "segmented",
        "values": [
            0,
            1,
            2
        ],
        "labelItems": [
            {
                "key": "config.hyprland.val_disabled",
                "fallback": "Desactivado"
            },
            {
                "key": "config.hyprland.val_enabled",
                "fallback": "Activado"
            },
            {
                "key": "config.hyprland.val_auto",
                "fallback": "Automático"
            }
        ],
        "labelKey": null,
        "commentKey": null,
        "liveEval": false
    },
    {
        "key": "renderNewRenderScheduling",
        "section": "render",
        "file": "windows",
        "path": [
            "render"
        ],
        "luaKey": "new_render_scheduling",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.render_new_render_scheduling",
        "labelFallback": "Nuevo planificador de frames",
        "commentKey": "config.hyprland.render_new_render_scheduling_comment",
        "commentFallback": "Planificación experimental de fotogramas para reducir jitter",
        "liveEval": false
    },
    {
        "key": "renderCmEnabled",
        "section": "render",
        "file": "windows",
        "path": [
            "render"
        ],
        "luaKey": "cm_enabled",
        "type": "bool",
        "default": true,
        "labelKey": null,
        "commentKey": "config.hyprland.render_cm_enabled_comment",
        "commentFallback": "Habilita el pipeline de gestión de color con soporte para perfiles ICC",
        "liveEval": false
    },
    {
        "key": "renderCmAutoHdr",
        "section": "render",
        "file": "windows",
        "path": [
            "render"
        ],
        "luaKey": "cm_auto_hdr",
        "type": "enum",
        "default": 0,
        "showIf": "renderCmEnabled",
        "widget": "segmented",
        "values": [
            0,
            1,
            2
        ],
        "labelItems": [
            {
                "key": "config.hyprland.val_disabled",
                "fallback": "Desactivado"
            },
            {
                "key": "config.hyprland.val_always",
                "fallback": "Siempre"
            },
            {
                "key": "config.hyprland.val_edid",
                "fallback": "Según EDID"
            }
        ],
        "labelKey": "config.hyprland.render_cm_auto_hdr",
        "labelFallback": "Auto HDR",
        "commentKey": "config.hyprland.render_cm_auto_hdr_comment",
        "commentFallback": "0 = desactivado, 1 = activar HDR automáticamente, 2 = según metadatos EDID",
        "liveEval": false
    },
    {
        "key": "debugVfr",
        "section": "render",
        "file": "windows",
        "path": [
            "debug"
        ],
        "luaKey": "vfr",
        "type": "bool",
        "default": true,
        "labelKey": null,
        "commentKey": "config.hyprland.debug_vfr_comment",
        "commentFallback": "Reduce drásticamente el consumo de batería dibujando frames solo cuando hay cambios",
        "liveEval": false
    },
    {
        "key": "bindsWorkspaceBackAndForth",
        "section": "render",
        "file": "windows",
        "path": [
            "binds"
        ],
        "luaKey": "workspace_back_and_forth",
        "type": "enum",
        "default": 0,
        "widget": "segmented",
        "values": [
            0,
            1,
            2
        ],
        "labelItems": [
            {
                "key": "config.hyprland.val_disabled",
                "fallback": "Desactivado"
            },
            {
                "key": "config.hyprland.val_global",
                "fallback": "Global"
            },
            {
                "key": "config.hyprland.val_per_monitor",
                "fallback": "Por monitor"
            }
        ],
        "subheaderKey": "config.hyprland.sub_binds",
        "subheaderFallback": "Navegación de Atajos y Workspaces",
        "labelKey": "config.hyprland.binds_workspace_back_and_forth",
        "labelFallback": "Alternancia ida y vuelta de workspaces",
        "commentKey": null,
        "liveEval": false
    },
    {
        "key": "bindsAllowWorkspaceCycles",
        "section": "render",
        "file": "windows",
        "path": [
            "binds"
        ],
        "luaKey": "allow_workspace_cycles",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.binds_allow_workspace_cycles",
        "labelFallback": "Ciclos de workspaces",
        "commentKey": "config.hyprland.binds_allow_workspace_cycles_comment",
        "commentFallback": "Permite que la navegación cicla continuamente entre el primer y último workspace",
        "liveEval": false
    },
    {
        "key": "bindsHideSpecialOnWorkspaceChange",
        "section": "render",
        "file": "windows",
        "path": [
            "binds"
        ],
        "luaKey": "hide_special_on_workspace_change",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.binds_hide_special_on_workspace_change",
        "labelFallback": "Ocultar workspace especial al cambiar",
        "commentKey": "config.hyprland.binds_hide_special_on_workspace_change_comment",
        "commentFallback": "Cierra el workspace especial flotante al cambiar el workspace principal",
        "liveEval": false
    },
    {
        "key": "bindsMovefocusCyclesFullscreen",
        "section": "render",
        "file": "windows",
        "path": [
            "binds"
        ],
        "luaKey": "movefocus_cycles_fullscreen",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.binds_movefocus_cycles_fullscreen",
        "labelFallback": "Movefocus cicla sobre fullscreen",
        "commentKey": "config.hyprland.binds_movefocus_cycles_fullscreen_comment",
        "commentFallback": "Permite rotar el foco entre ventanas aunque haya una en pantalla completa",
        "liveEval": false
    },
    {
        "key": "xwaylandEnabled",
        "section": "render",
        "file": "windows",
        "path": [
            "xwayland"
        ],
        "luaKey": "enabled",
        "type": "bool",
        "default": true,
        "subheaderKey": "config.hyprland.sub_xwayland",
        "subheaderFallback": "Compatibilidad XWayland",
        "labelKey": "config.hyprland.xwayland_enabled",
        "labelFallback": "Habilitar servidor XWayland",
        "commentKey": "config.hyprland.xwayland_enabled_comment",
        "commentFallback": "Permite ejecutar aplicaciones heredadas creadas para el servidor X11",
        "liveEval": false
    },
    {
        "key": "xwaylandZeroScaling",
        "section": "render",
        "file": "windows",
        "path": [
            "xwayland"
        ],
        "luaKey": "force_zero_scaling",
        "type": "bool",
        "default": true,
        "showIf": "xwaylandEnabled",
        "labelKey": "config.hyprland.xwayland_zero_scaling",
        "commentKey": "config.hyprland.xwayland_zero_scaling_comment",
        "liveEval": false
    },
    {
        "key": "xwaylandUseNearestNeighbor",
        "section": "render",
        "file": "windows",
        "path": [
            "xwayland"
        ],
        "luaKey": "use_nearest_neighbor",
        "type": "bool",
        "default": true,
        "showIf": "xwaylandEnabled",
        "labelKey": null,
        "commentKey": "config.hyprland.xwayland_use_nearest_neighbor_comment",
        "commentFallback": "Evita el desenfoque bilineal al escalar apps X11 en pantallas HiDPI",
        "liveEval": false
    },
    {
        "key": "disableHyprlandLogo",
        "section": "render",
        "file": "theme",
        "path": [
            "misc"
        ],
        "luaKey": "disable_hyprland_logo",
        "type": "bool",
        "default": true,
        "subheaderKey": "config.hyprland.sub_misc",
        "subheaderFallback": "Comportamiento del Sistema y Ecosistema",
        "labelKey": "config.hyprland.disable_hyprland_logo",
        "commentKey": "config.hyprland.disable_hyprland_logo_comment",
        "liveEval": false
    },
    {
        "key": "disableSplash",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "disable_splash_rendering",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.disable_splash",
        "labelFallback": "Desactivar mensaje de bienvenida",
        "commentKey": "config.hyprland.disable_splash_comment",
        "commentFallback": "Oculta el texto aleatorio de arranque de Hyprland",
        "liveEval": false
    },
    {
        "key": "focusOnActivate",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "focus_on_activate",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.focus_on_activate",
        "commentKey": "config.hyprland.focus_on_activate_comment",
        "liveEval": false
    },
    {
        "key": "animateManualResizes",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "animate_manual_resizes",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.animate_manual_resizes",
        "commentKey": "config.hyprland.animate_manual_resizes_comment",
        "liveEval": false
    },
    {
        "key": "animateMouseWindowdragging",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "animate_mouse_windowdragging",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.animate_mouse_windowdragging",
        "commentKey": "config.hyprland.animate_mouse_windowdragging_comment",
        "liveEval": false
    },
    {
        "key": "enableSwallow",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "enable_swallow",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.enable_swallow",
        "commentKey": "config.hyprland.enable_swallow_comment",
        "liveEval": false
    },
    {
        "key": "middleClickPaste",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "middle_click_paste",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.middle_click_paste",
        "labelFallback": "Pegar con clic central",
        "commentKey": "config.hyprland.middle_click_paste_comment",
        "commentFallback": "Pega el contenido del portapapeles primario al hacer clic con la rueda",
        "liveEval": false
    },
    {
        "key": "closeSpecialOnEmpty",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "close_special_on_empty",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.close_special_on_empty",
        "labelFallback": "Cerrar especial si queda vacío",
        "commentKey": "config.hyprland.close_special_on_empty_comment",
        "commentFallback": "Cierra el workspace flotante automáticamente cuando se cierra su última ventana",
        "liveEval": false
    },
    {
        "key": "mouseMoveFocusesMonitor",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "mouse_move_focuses_monitor",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.mouse_move_focuses_monitor",
        "labelFallback": "Mover ratón transfiere foco al monitor",
        "commentKey": "config.hyprland.mouse_move_focuses_monitor_comment",
        "commentFallback": "Mueve el foco activo a otra pantalla con solo cruzar el cursor",
        "liveEval": false
    },
    {
        "key": "sessionLockXray",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "session_lock_xray",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.session_lock_xray",
        "labelFallback": "Rayos X en bloqueo de sesión",
        "commentKey": "config.hyprland.session_lock_xray_comment",
        "commentFallback": "Aplica el modo xray de desenfoque a través de la pantalla de bloqueo",
        "liveEval": false
    },
    {
        "key": "enableAnrDialog",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "enable_anr_dialog",
        "type": "bool",
        "default": false,
        "labelKey": null,
        "commentKey": "config.hyprland.enable_anr_dialog_comment",
        "commentFallback": "Muestra diálogo del sistema para forzar cierre si una app deja de responder",
        "liveEval": false
    },
    {
        "key": "anrMissedPings",
        "section": "render",
        "file": "windows",
        "path": [
            "misc"
        ],
        "luaKey": "anr_missed_pings",
        "type": "int",
        "min": 1,
        "max": 20,
        "default": 3,
        "showIf": "enableAnrDialog",
        "labelKey": "config.hyprland.anr_missed_pings",
        "labelFallback": "Pings perdidos para ANR",
        "commentKey": "config.hyprland.anr_missed_pings_comment",
        "commentFallback": "Cantidad de comprobaciones sin respuesta antes de declarar la app bloqueada",
        "liveEval": false
    },
    {
        "key": "noUpdateNews",
        "section": "render",
        "file": "windows",
        "path": [
            "ecosystem"
        ],
        "luaKey": "no_update_news",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.no_update_news",
        "commentKey": "config.hyprland.no_update_news_comment",
        "liveEval": false
    },
    {
        "key": "noDonationNag",
        "section": "render",
        "file": "windows",
        "path": [
            "ecosystem"
        ],
        "luaKey": "no_donation_nag",
        "type": "bool",
        "default": true,
        "labelKey": "config.hyprland.no_donation_nag",
        "commentKey": "config.hyprland.no_donation_nag_comment",
        "liveEval": false
    },
    {
        "key": "enforcePermissions",
        "section": "render",
        "file": "windows",
        "path": [
            "ecosystem"
        ],
        "luaKey": "enforce_permissions",
        "type": "bool",
        "default": false,
        "labelKey": "config.hyprland.enforce_permissions",
        "labelFallback": "Forzar permisos de clientes Wayland",
        "commentKey": "config.hyprland.enforce_permissions_comment",
        "commentFallback": "Aplica restricciones estrictas sobre protocolos de captura y screencopy",
        "liveEval": false
    }
];

# Quickshell-config — CripertoShell

[🇦🇷 Español (Argentina)](#español-argentina) | [🇺🇸 English](#english)

---

## Español (Argentina)

Este repositorio guarda la configuración del shell de escritorio **CripertoShell** construido sobre **Quickshell (QML + Wayland)**.

> [!IMPORTANT]
> Este repo **no está pensado para instalarse por separado**. Si querés instalar todo el entorno completo (paquetes de Arch Linux, Hyprland, CripertoShell, temas GTK/Qt, Matugen y configuraciones de sistema), andá al repositorio principal del instalador:
>
> **https://github.com/Criperto/CripertoShell**

### Qué incluye este repositorio

- **`CripertoShell/`**: El shell completo y modular en QML (`shell.qml`, `MainPanel.qml`, `Theme.qml`, `Singletons/`, `Services/`).
  - **Módulos:** `bar` (barra + dock), `launcher`, `overview`, `sidepanel`, `settings` (Centro de Control), `lockscreen`, `osd`, `polkit` (`asksudo` + diálogo Polkit), `game_overlay`, `wlogout`, `welcome`, `background`, `slurp` y `shortcuts_viewer`.
  - **`tools/qs-helper/`**: Suite CLI nativa compilada en **Rust** para parseo rápido de `.desktop`, portal XDG, iconos, cursores, atajos de Hyprland, ortografía Hunspell, Bluetooth y generación de paletas con Matugen.
  - **`languages/`**: Traducciones en 10 variantes/idiomas (`es_ar`, `es_es`, `en`, `pt`, `fr`, `de`, `ja`, `zh`, `ru`, `hi`).
  - **`scripts/` & `presets/`**: Scripts de integración (wallpaper, fuentes, cursores, opacidad de ventanas, tema GTK `CripertoGTK`, `qs-reload`, `qs-slurp`) y presets visuales.

### Licencia

Distribuido bajo licencia [`LICENSE`](LICENSE) (GNU GPL v3.0).

---

## English

This repository hosts the **CripertoShell** desktop shell built on **Quickshell (QML + Wayland)**.

> [!IMPORTANT]
> This repo is **not meant to be installed standalone**. To install the full desktop environment (Arch Linux dependencies, Hyprland, CripertoShell, GTK/Qt themes, Matugen templates, and system dotfiles), please head to the main installer repository:
>
> **https://github.com/Criperto/CripertoShell**

### What's inside

- **`CripertoShell/`**: Modular QML desktop shell (`shell.qml`, `MainPanel.qml`, `Theme.qml`, `Singletons/`, `Services/`).
  - **Modules:** `bar` (top bar + dock), `launcher`, `overview`, `sidepanel`, `settings` (Settings Control Center), `lockscreen`, `osd`, `polkit` (`asksudo` + Polkit prompt), `game_overlay`, `wlogout`, `welcome`, `background`, `slurp`, and `shortcuts_viewer`.
  - **`tools/qs-helper/`**: Native **Rust** CLI helper for `.desktop` scanning, XDG portal file picker, icons, cursors, Hyprland shortcuts, Hunspell spellcheck, Bluetooth, and Matugen color theming.
  - **`languages/`**: Localization across 10 locales (`es_ar`, `es_es`, `en`, `pt`, `fr`, `de`, `ja`, `zh`, `ru`, `hi`).
  - **`scripts/` & `presets/`**: Integration scripts (wallpaper pipeline, fonts, cursors, window opacity, `CripertoGTK`, `qs-reload`, `qs-slurp`) and default presets.

### License

Licensed under [`LICENSE`](LICENSE) (GNU GPL v3.0).

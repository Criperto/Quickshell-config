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
  - **`languages/`**: Traducciones en 14 variantes/idiomas (`es_ar`, `es_es`, `en`, `en_ca`, `pt`, `fr`, `de`, `ja`, `ko`, `zh`, `ru`, `hi`, `vi`, `th`).
  - **`scripts/` & `presets/`**: Scripts organizados por rol (`cli/`, `runtime/`, `settings/`, `theme/`, `rembg/`, `setup/`, `lib/`, `dev/`) y presets visuales.

### Roadmap / To-Do

Funcionalidades y mejoras planificadas para próximas versiones de **CripertoShell**:

- [ ] **Actualizaciones automáticas desde GitHub:** sistema para descargar y aplicar actualizaciones de los archivos de configuración directamente desde el repositorio remoto.
- [ ] **Widgets e iconos de escritorio:** soporte para iconos y widgets interactivos en el escritorio, con un editor visual para organizarlos en pantalla y un creador de widgets desde cero basado en la arquitectura del editor del lockscreen.
- [ ] **Gestor de sesión o tema SDDM:** implementación de una pantalla de inicio de sesión nativa en Quickshell o de un tema dedicado para SDDM, eligiendo la opción más adecuada según la evaluación de sus capacidades técnicas.
- [ ] **Personalización modular de barra y dock:** mini editores dedicados para ajustar la barra superior y el dock al detalle, además de un modo unificado que fusione ambos componentes en una sola barra de tareas.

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
  - **`languages/`**: Localization across 14 locales (`es_ar`, `es_es`, `en`, `en_ca`, `pt`, `fr`, `de`, `ja`, `ko`, `zh`, `ru`, `hi`, `vi`, `th`).
  - **`scripts/` & `presets/`**: Integration scripts organized by role (`cli/`, `runtime/`, `settings/`, `theme/`, `rembg/`, `setup/`, `lib/`, `dev/`) and default presets.

### Roadmap / To-Do

Planned features and improvements for upcoming **CripertoShell** releases:

- [ ] **Automated GitHub updater:** system to fetch and apply configuration file updates directly from the remote repository.
- [ ] **Desktop widgets and icons:** support for interactive desktop icons and widgets, featuring a visual layout editor to arrange them on screen and a widget creator from scratch built on the lockscreen editor architecture.
- [ ] **Session manager or SDDM theme:** native Quickshell login manager or a dedicated SDDM theme, choosing the best fit after evaluating technical capabilities and compatibility.
- [ ] **Modular bar and dock customization:** dedicated mini-editors to fine-tune the top bar and dock, along with a unified mode that merges both components into a single taskbar.

### License

Licensed under [`LICENSE`](LICENSE) (GNU GPL v3.0).

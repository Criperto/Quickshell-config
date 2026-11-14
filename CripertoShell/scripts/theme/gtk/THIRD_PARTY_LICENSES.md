# Third-Party Licenses (`CripertoGTK` / GTK 3 & GTK 4 Theme)

## 1. Google Material Symbols & Material Icons (Material You)

- **Component:** SVG UI icon glyphs used in GTK 3 / GTK 4 assets and synced into the active icon theme (`WhiteSur-red-dark`) by `gtk-pywal.sh`:
  - `CripertoGTK/gtk-{3.0,4.0}/assets/scalable/chevron-down-symbolic.svg` (copied from `CripertoShell/icons/chevron-down.svg`)
  - `CripertoGTK/gtk-{3.0,4.0}/assets/scalable/{check-symbolic,check-symbolic@2,small-check-symbolic,small-check-symbolic@2}.svg` (copied from `CripertoShell/icons/check.svg`)
  - `../icons/edit-find-symbolic.svg`, `open-menu-symbolic.svg`, `object-select-symbolic.svg`, `go-previous-symbolic.svg`, `go-next-symbolic.svg`, `go-down-symbolic.svg`, `go-up-symbolic.svg` (sync targets for `edit-find`, `open-menu`, `view-more`, `object-select`, `adw-entry-apply`, `check-plain`, `checkmark`, `go-*`, `pan-*`, `dialog-ok-apply`, etc.)
- **Copyright:** Copyright Google LLC
- **Source:** https://github.com/google/material-design-icons · https://fonts.google.com/icons
- **License:** Apache License, Version 2.0 (`Apache-2.0`) — see full text in `CripertoShell/icons/THIRD_PARTY_LICENSES.md` (and reproduced below).
- **Modifications:** Recolored with `.ColorScheme-Text { color:#dedede; }` / `fill:currentColor`, scaled (`16`/`22`/`24`/`32`), and vertically flipped (`go-up-symbolic.svg`) from Material Symbols `viewBox="0 -960 960 960"` / `24x24` sources.

## 2. Base GTK / Icon Theme Components

- **License:** GNU General Public License v3.0 (`GPL-3.0`, see repository root `LICENSE`)
- **Upstream References:** Derived/customized GTK 3 & GTK 4 stylesheets (`CripertoGTK`) and synced icon overrides for `WhiteSur-red-dark` (`https://github.com/vinceliuice/WhiteSur-gtk-theme`, `https://github.com/vinceliuice/WhiteSur-icon-theme`, Copyright Vince Liuice).

---

## Apache License, Version 2.0 (Summary & Reference)

Licensed under the Apache License, Version 2.0 (the "License"); you may not use the Material Symbols / Material Icons assets except in compliance with the License. You may obtain a copy of the License at:

http://www.apache.org/licenses/LICENSE-2.0

The full text of the Apache License, Version 2.0 is included in [`CripertoShell/icons/THIRD_PARTY_LICENSES.md`](../../../icons/THIRD_PARTY_LICENSES.md). Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.

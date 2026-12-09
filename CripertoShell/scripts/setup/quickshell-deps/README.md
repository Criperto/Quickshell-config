# quickshell-deps

Meta-paquete que agrupa todas las dependencias del proyecto quickshell.

## Agregar una dependencia

1. Abrí `PKGBUILD`
2. Agregá el nombre del paquete en la lista `depends=()` (orden alfabético)
3. Reinstalá:

```bash
cd ~/.config/quickshell/CripertoShell/scripts/setup/quickshell-deps
paru -Bi --needed .
```

## Quitar una dependencia

1. Borrá el nombre del paquete de `depends=()` en `PKGBUILD`
2. Reinstalá el meta-paquete (el paquete removido NO se desinstala solo)
3. Si querés desinstalarlo: `sudo pacman -Rs <paquete>`
4. Opcional: limpialo con `pacman -Rns $(pacman -Qtdq)` cuando no sea necesario

## Reinstalar después de cambiar

```bash
cd ~/.config/quickshell/CripertoShell/scripts/setup/quickshell-deps
paru -Bi --needed .
```

## Notas

- Los paquetes núcleo en `depends=` se instalan y protegen como dependencias de `quickshell-deps`
- Mientras `quickshell-deps` esté instalado, ninguna dependencia núcleo se marca como huérfana ni se elimina con `pacman -Qtdq`
- Las apps elegibles / reemplazables vía XDG o **Welcome** (`nautilus`, `kitty`, `xdg-desktop-portal-gtk`) viven en `optdepends=` para que puedas cambiar de explorador, terminal o portal sin bloquear `pacman -R`
- Si eliminás `quickshell-deps`, sus dependencias se evaluarán como huérfanos normalmente

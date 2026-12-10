# Mi NixOS: Hyprland + Quickshell + rofi

Sistema completo, declarativo, con el tema que tenías en Omarchy
(**Wallhaven E86y2k**: negro `#010101`, grises, JetBrainsMono, el mismo fondo).

- **Hyprland** (config en Lua, como en Omarchy) con tus mismos atajos
- **Quickshell**: barra superior simple (escritorios · fecha/hora · red, volumen, batería, apagado)
- **rofi**: lanzador de apps, menú de apagado y portapapeles
- **foot**, **mako** (notificaciones), **hyprlock** + **hypridle**, **tuigreet** (login)
- Kernel reciente para tu Ryzen AI 350 / Radeon 860M / wifi MT7925

Una sola configuración para varias máquinas: todo es común salvo lo que cada una
define en `hosts/<máquina>/` (**`laptop`** y **`pc`**). Detalles de la estructura:
`AGENTS.md`.

## Instalación en una máquina nueva

1. Instala NixOS con la ISO gráfica de <https://nixos.org/download>: usuario
   **`alvarognnzz`**, escritorio **"No desktop"**, marca "Allow unfree software",
   cifrado si quieres. Reinicia e inicia sesión en la consola de texto.
2. Un comando (con `laptop` o `pc`):

```bash
nmtui                                                    # conectar a la red
nix-shell -p git --run 'git clone <url-del-repo> ~/nixos'
cd ~/nixos && ./install.sh pc
```

`install.sh` genera la configuración de hardware de esa máquina en `hosts/<máquina>/`,
conserva el cifrado de disco y la versión del instalador, construye todo, te ofrece
restaurar el backup de Omarchy (si está junto a la carpeta) y reinicia.

3. Ya en Hyprland: mira tus pantallas con `hyprctl monitors`, ponlas en `monitors` de
   `hosts/<máquina>/host.nix`, `rebuild`, y haz `git commit` de los archivos generados.

## Uso diario

| Comando | Qué hace |
|---|---|
| `rebuild` | Aplica los cambios que hagas en `~/nixos` |
| `update` | Actualiza todos los paquetes y aplica |

Si algo se rompe: en el menú de arranque elige una generación anterior.

## Atajos

| Atajo | Acción |
|---|---|
| `SUPER + SPACE` / `SUPER + D` | Lanzador de apps (rofi) |
| `SUPER + RETURN` | Terminal (foot) |
| `SUPER + SHIFT + B` / `SUPER + SHIFT + RETURN` | Chromium |
| `SUPER + SHIFT + F` | Archivos (Nautilus) |
| `SUPER + SHIFT + N` | Neovim |
| `SUPER + SHIFT + O` | Obsidian |
| `SUPER + SHIFT + T` | btop |
| `SUPER + Q` / `SUPER + W` | Cerrar ventana |
| `SUPER + T` | Flotante / mosaico |
| `SUPER + F` / `SUPER + ALT + F` | Pantalla completa / maximizar |
| `SUPER + J` | Cambiar división |
| `SUPER + flechas` / `+ SHIFT` | Mover foco / mover ventana |
| `SUPER + 1…0` / `+ SHIFT` | Ir a escritorio / mover ventana allí |
| `SUPER + TAB` | Siguiente escritorio |
| `SUPER + S` | Scratchpad |
| `SUPER + - / =` | Redimensionar |
| `SUPER + SHIFT + S` / `Impr Pant` | Captura de zona (portapapeles + ~/Pictures/Screenshots) |
| `SHIFT + Impr Pant` | Captura de pantalla completa |
| `SUPER + Impr Pant` | Cuentagotas de color |
| `SUPER + CTRL + V` | Historial del portapapeles |
| `SUPER + ,` | Cerrar notificación |
| `SUPER + CTRL + L` | Bloquear |
| `SUPER + ESCAPE` | Menú de apagado |

Barra: clic en el logo abre rofi, clic en un número cambia de escritorio, rueda sobre el
volumen lo sube/baja (clic derecho silencia, clic abre un menú con volumen de salida, micrófono, dispositivos y apps), clic en la red abre `nmtui`.

## Dónde cambiar cada cosa

| Archivo | Contenido |
|---|---|
| `flake.nix` | Usuario, zona horaria, idioma, teclado; lista de máquinas |
| `hosts/<máquina>/host.nix` | **Por máquina**: pantallas, fondo de pantalla, hostname |
| `hosts/<máquina>/configuration.nix` | **Por máquina**: energía, GPU, tapa del portátil… |
| `modules/common.nix` | Sistema común: arranque, red, sonido, login, fuentes |
| `theme/colors.nix` | **Colores del tema** (todo lo demás los lee de aquí) |
| `home/default.nix` | Apps, terminal, GTK, notificaciones, bloqueo |
| `home/hyprland.nix` | Hyprland: aspecto, atajos |
| `home/quickshell.nix` | La barra |
| `home/rofi.nix` | El lanzador |
| `assets/` | Fondos de pantalla |

## Notas

- La configuración no incluye las herramientas de pentesting que tenías en Omarchy
  (burpsuite, metasploit, sqlmap, hashcat…). Están casi todas en nixpkgs: añádelas a
  `home.packages` en `home/default.nix` si las quieres.
- Steam está desactivado: pon `programs.steam.enable = true;` en `hosts/<máquina>/configuration.nix`.
- `~/nixos` es un repositorio git: haz `git add` de los archivos nuevos
  antes de `rebuild`: los flakes ignoran los archivos que git no conoce.

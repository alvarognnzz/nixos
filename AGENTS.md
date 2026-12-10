# Guía para agentes

Configuración NixOS (flake + home-manager) de **alvarognnzz**, compartida por varias
máquinas. Escritorio: Hyprland (config en Lua) + Quickshell (barra) + rofi, tema Wallhaven
E86y2k. Documentación para humanos: `README.md`.

## Máquinas

| Host (`hosts/<nombre>`) | Equipo | Notas |
|---|---|---|
| `laptop` | Lenovo Yoga, Ryzen AI 350 / Radeon 860M, wifi MT7925 | auto-cpufreq, tapa = apagar, arreglo de resume del wifi |
| `pc` | Sobremesa MSI, CPU Intel + GPU AMD, arranque BIOS/legacy con **GRUB** (sin UEFI ni LUKS) | `hardware-configuration.nix` generado para esta máquina |

El nombre del host = carpeta en `hosts/` = entrada en `nixosConfigurations` = hostname.

## Estructura

```
flake.nix               vars comunes (usuario, idioma…), hostDefaults y mkHost
modules/common.nix      sistema común a todas las máquinas
hosts/<host>/
  host.nix              VALORES por máquina: hostname, isLaptop, stateVersion, wallpaper, monitors
  configuration.nix     OPCIONES NixOS solo de esa máquina (energía, GPU, tapa…)
  hardware-configuration.nix   generado por nixos-generate-config (no editar)
  luks.nix              cifrado de disco, generado por install.sh
home/                   home-manager común (default.nix, hyprland.nix, quickshell.nix, rofi.nix)
theme/colors.nix        colores del tema; todo lo lee de aquí
assets/                 fondo de pantalla, tema de btop
install.sh              instalación en una máquina recién instalada con NixOS
```

Todos los módulos (sistema y home) reciben los argumentos `vars`, `theme` y `host`.

## Dónde va cada cambio

1. **Igual en todas las máquinas** → `modules/common.nix` (sistema) o `home/` (usuario).
2. **Opción que solo tiene sentido en un equipo** (batería, tapa, GPU, discos, drivers) →
   `hosts/<host>/configuration.nix`.
3. **Mismo ajuste con distinto valor por equipo** (pantallas, fondo, escala…) → añade un campo
   a `hosts/*/host.nix`, dale valor por defecto en `hostDefaults` (`flake.nix`) y léelo como
   `host.<campo>` en el módulo común. No metas `if host.hostname == "pc"` en los módulos:
   usa un campo con significado (`host.isLaptop`, `host.monitors`…).

No cambies `stateVersion` de ningún host. No edites `hardware-configuration.nix` a mano.

## Comprobar y aplicar

```bash
# Evaluar ambas máquinas (hazlo siempre tras un cambio; no necesita root)
nix eval --raw .#nixosConfigurations.laptop.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.pc.config.system.build.toplevel.drvPath

# Aplicar en la máquina actual (pide contraseña de sudo: pídeselo al usuario)
sudo nixos-rebuild switch --flake ~/nixos#<host>     # o el alias: rebuild
```

- Los flakes solo ven archivos que git conoce: **`git add`** los archivos nuevos antes de
  evaluar o reconstruir.
- `sudo` pide contraseña; un agente no puede ejecutarlo. Evalúa con `nix eval` y dile al
  usuario el comando exacto (`! sudo nixos-rebuild switch --flake ~/nixos#<host>`).
- systemd-logind no se reinicia en un switch: los cambios de `services.logind` se aplican al
  reiniciar (o con `sudo systemctl kill -s HUP systemd-logind`).
- Tras cambiar la barra hay que reiniciar quickshell (`pkill qs; qs & disown` dentro de Hyprland).

## Instalar en una máquina nueva

1. Instalar NixOS con el instalador gráfico: usuario `alvarognnzz`, "No desktop", unfree
   permitido. Arrancar en la consola.
2. `nmtui` para la red, luego:
   ```bash
   nix-shell -p git --run 'git clone <url-del-repo> ~/nixos'
   cd ~/nixos && ./install.sh <host>
   ```
   `install.sh` genera `hosts/<host>/hardware-configuration.nix`, copia el LUKS y el
   `stateVersion` del instalador a `hosts/<host>/`, hace `git add` y `nixos-rebuild boot`.
3. Tras reiniciar: `hyprctl monitors` y rellenar `monitors` en `hosts/<host>/host.nix`;
   hacer commit de los archivos generados.

**Añadir otra máquina**: copia `hosts/pc/` a `hosts/<nuevo>/`, ajusta `host.nix` y
`configuration.nix`, añade `<nuevo> = mkHost "<nuevo>";` en `flake.nix` e instala con
`./install.sh <nuevo>`.

## Barra (Quickshell, `home/quickshell.nix`)

- Todo campo de texto usa el componente `Field`; no se crean `TextInput` sueltos.
- **Tab / Shift+Tab deben cambiar al siguiente / anterior input** en cualquier widget con
  varios campos. `Field` ya lo hace (`activeFocusOnTab` + `Keys.onTabPressed`/`onBacktabPressed`);
  si se añade otro tipo de input, debe comportarse igual. Los campos ocultos se saltan.
- Un popup con inputs debe recibir teclado: la barra pone `WlrLayershell.keyboardFocus` a
  `Exclusive` mientras ese popup está abierto (añadir el popup a esa condición).
- No recrear las filas que contienen inputs mientras el usuario escribe (p. ej. refrescos
  periódicos de un `Repeater`): se pierde el foco y el texto.
- La batería se oculta sola si no hay batería de portátil (`UPower.displayDevice.isLaptopBattery`).

#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Instala este sistema en un NixOS recién instalado. Un solo comando:
#
#   ./install.sh <host>      (host = carpeta en hosts/: laptop, pc…)
#
# Qué hace:
#   1. Copia esta carpeta a ~/nixos (desde ahí la gestionarás siempre)
#   2. Genera hosts/<host>/hardware-configuration.nix para ESTA máquina
#   3. Copia el cifrado de disco (LUKS) y el stateVersion del instalador a hosts/<host>/
#   4. Construye el sistema (Hyprland + Quickshell + rofi + tema)
#   5. Opcional: restaura tu backup de Omarchy
#   6. Te pide reiniciar
# ---------------------------------------------------------------------------
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="$HOME/nixos"
HOST="${1:-}"
if [[ -z "$HOST" || ! -f "$SRC/hosts/$HOST/host.nix" ]]; then
  echo "Uso: $0 <host>   (hosts disponibles: $(ls "$SRC/hosts" | tr "\n" " "))" >&2
  exit 1
fi
HW="$DEST/hosts/$HOST/hardware-configuration.nix"
LUKS="$DEST/hosts/$HOST/luks.nix"
ETC_CONF="/etc/nixos/configuration.nix"
NIXFLAGS=(--option experimental-features "nix-command flakes")

log()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mAVISO:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }
ask()  { local r; read -r -p "$1 [s/N] " r; [[ "$r" =~ ^[sS]$ ]]; }

# ---------------------------------------------------------------- Comprobaciones
[[ -e /etc/NIXOS ]] || die "Esto no es NixOS. Instala NixOS primero (mira README.md)."
[[ $EUID -ne 0 ]] || die "Ejecútalo como tu usuario normal, no como root (pedirá sudo cuando haga falta)."

FLAKE_USER="$(sed -n 's/^ *username = "\(.*\)";/\1/p' "$SRC/flake.nix" | head -n1)"

if [[ "$USER" != "$FLAKE_USER" ]]; then
  warn "Tu usuario es '$USER' pero flake.nix espera '$FLAKE_USER'."
  if ask "¿Cambio flake.nix para usar '$USER'?"; then
    sed -i "s/username = \"$FLAKE_USER\";/username = \"$USER\";/" "$SRC/flake.nix"
    FLAKE_USER="$USER"
  else
    die "Edita 'username' en flake.nix y vuelve a ejecutar."
  fi
fi

ping -c1 -W3 cache.nixos.org >/dev/null 2>&1 \
  || die "Sin internet. Conéctate con 'nmtui' y vuelve a ejecutar."

# ---------------------------------------------------------------- 1. Copiar a ~/nixos
if [[ "$SRC" != "$DEST" ]]; then
  if [[ -e "$DEST" ]]; then
    warn "$DEST ya existe."
    ask "¿Sobrescribir $DEST con esta configuración? (se guarda copia en $DEST.bak)" \
      || die "Cancelado."
    rm -rf "$DEST.bak"
    mv "$DEST" "$DEST.bak"
  fi
  log "Copiando configuración a $DEST"
  cp -r "$SRC" "$DEST"
fi

# ---------------------------------------------------------------- 2. Hardware
log "Generando hardware-configuration.nix de esta máquina"
sudo nixos-generate-config --show-hardware-config > "$HW.tmp"
mv "$HW.tmp" "$HW"

# ---------------------------------------------------------------- 3. LUKS + stateVersion
if [[ -f "$ETC_CONF" ]]; then
  # Dispositivos LUKS que el instalador puso en configuration.nix y que no estén ya en hardware-configuration.nix
  luks_lines=""
  while IFS= read -r line; do
    name="$(sed -n 's/.*luks\.devices\."\([^"]*\)".*/\1/p' <<<"$line")"
    if [[ -n "$name" ]] && ! grep -q "\"$name\"" "$HW"; then
      luks_lines+="  $line"$'\n'
    fi
  done < <(grep -E '^\s*boot\.initrd\.luks\.devices\.' "$ETC_CONF" | sed 's/^\s*//')

  # Bloque de keyfile (instalador gráfico)
  secrets="$(awk '/boot\.initrd\.secrets *= *\{/{p=1} p{print "  " $0} p&&/\};/{exit}' "$ETC_CONF" | sed 's/^  \s*/  /')"

  {
    echo "# Generado por install.sh a partir de $ETC_CONF"
    echo "{ ... }:"
    echo "{"
    printf '%s' "$luks_lines"
    [[ -n "$secrets" ]] && printf '%s\n' "$secrets"
    echo "}"
  } > "$LUKS"
  if [[ -n "$luks_lines$secrets" ]]; then
    log "Cifrado de disco detectado y copiado a hosts/$HOST/luks.nix"
  fi

  sv="$(sed -n 's/^\s*system\.stateVersion\s*=\s*"\([0-9.]*\)".*/\1/p' "$ETC_CONF" | head -n1)"
  if [[ -n "$sv" ]]; then
    log "stateVersion del instalador: $sv"
    sed -i "s/^\(\s*\)stateVersion = \"[0-9.]*\";/\1stateVersion = \"$sv\";/" "$DEST/hosts/$HOST/host.nix"
  fi
else
  warn "No encuentro $ETC_CONF; si cifraste el disco revisa hosts/$HOST/luks.nix a mano."
fi

# Si ~/nixos es un repo git, los archivos nuevos tienen que estar añadidos para que el flake los vea
if [[ -d "$DEST/.git" ]]; then
  git -C "$DEST" add -A
fi

# ---------------------------------------------------------------- 4. Construir
log "Construyendo el sistema (la primera vez tarda bastante: descarga varios GB)"
sudo nixos-rebuild boot "${NIXFLAGS[@]}" --flake "$DEST#$HOST"
log "Sistema instalado. Se activará al reiniciar."

# ---------------------------------------------------------------- 5. Backup (opcional)
backup="$(ls -1t "$SRC"/../backups/omarchy-backup-*.tar.zst 2>/dev/null | head -n1 || true)"
if [[ -n "$backup" ]] && ask "He encontrado $(basename "$backup"). ¿Restaurar tus datos ahora?"; then
  if [[ -f "$backup.sha256" ]]; then
    log "Verificando el backup"
    (cd "$(dirname "$backup")" && sha256sum -c "$(basename "$backup").sha256") || die "El backup está corrupto."
  fi
  mkdir -p "$HOME/restore-omarchy"
  log "Extrayendo en ~/restore-omarchy"
  nix-shell -p zstd rsync --run "tar -I zstd -xpf '$backup' -C '$HOME/restore-omarchy' && cd '$HOME/restore-omarchy' && ./restore.sh"
fi

# ---------------------------------------------------------------- 6. Reiniciar
echo
log "Listo. A partir de ahora, para aplicar cambios: edita ~/nixos y ejecuta 'rebuild'."
if ask "¿Reiniciar ahora?"; then
  sudo systemctl reboot
fi

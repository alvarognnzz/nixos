#!/usr/bin/env bash
# Instala AppImages en ~/Applications y crea su entrada .desktop (rofi, menús…).
set -euo pipefail

APPS_DIR="${HOME}/Applications"
DATA_DIR="${XDG_DATA_HOME:-${HOME}/.local/share}"
DESKTOP_DIR="${DATA_DIR}/applications"
ICONS_DIR="${DATA_DIR}/icons/hicolor"

copy_mode=false
terminal=false
name_override=""
action="install"
arg=""
tmpdir=""

cleanup() {
  if [[ -n "${tmpdir:-}" ]]; then
    rm -rf -- "$tmpdir"
  fi
}
trap cleanup EXIT

usage() {
  cat <<'EOF'
appimage-install — instala AppImages en ~/Applications con entrada de menú

Uso:
  appimage-install [opciones] <archivo.AppImage>

Opciones:
  -n, --name <nombre>   Nombre visible (por defecto: el del .desktop interno)
  -c, --copy            Copia el AppImage en vez de moverlo
  -t, --terminal        Marca la entrada para abrirse en una terminal
  -r, --remove <app>    Desinstala (nombre, .desktop o ruta del AppImage)
  -l, --list            Lista las AppImages instaladas
  -h, --help            Muestra esta ayuda

Tras instalar, la app aparece en rofi (`rofi -show drun`) sin reiniciar nada.
EOF
}

die() {
  printf 'appimage-install: %s\n' "$*" >&2
  exit 1
}

slugify() {
  tr '[:upper:]' '[:lower:]' \
    | sed -e 's/[^a-z0-9._-]\+/-/g' -e 's/^[._-]\+//' -e 's/[._-]\+$//'
}

# Lee una clave de un .desktop (sin tener en cuenta las variantes Name[xx]).
desktop_key() {
  local file="$1" key="$2"
  [[ -n "$file" && -f "$file" ]] || return 0
  gawk -v key="$key" 'index($0, key "=") == 1 { sub(/^[^=]*=/, ""); print; exit }' "$file"
}

refresh_caches() {
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q "$DESKTOP_DIR" || true
  fi
  if command -v gtk-update-icon-cache >/dev/null 2>&1 && [[ -d "$ICONS_DIR" ]]; then
    gtk-update-icon-cache -q -t -f "$ICONS_DIR" >/dev/null 2>&1 || true
  fi
}

list_apps() {
  local f
  shopt -s nullglob
  for f in "$APPS_DIR"/*.AppImage; do
    printf '%s\n' "$(basename -- "$f" .AppImage)"
  done
  shopt -u nullglob
}

remove_app() {
  local input="$1" slug f removed=false
  slug=$(basename -- "$input")
  slug=${slug%.desktop}
  slug=${slug%.AppImage}
  slug=$(printf '%s' "$slug" | slugify)

  for f in "$APPS_DIR/${slug}.AppImage" "$DESKTOP_DIR/${slug}.desktop"; do
    if [[ -e "$f" ]]; then
      rm -f -- "$f"
      printf 'Eliminado %s\n' "$f"
      removed=true
    fi
  done

  shopt -s nullglob
  for f in "$ICONS_DIR"/*/apps/"${slug}".*; do
    rm -f -- "$f"
    printf 'Eliminado %s\n' "$f"
    removed=true
  done
  shopt -u nullglob

  [[ "$removed" == true ]] || die "no encuentro «$slug» instalado"
  refresh_caches
}

install_app() {
  local src="$1" tmp desktop_file display_name comment categories wmclass mime
  local slug target icon_src="" ext="" icon_dest="" icon_mime=""

  src=$(realpath -- "$src")
  [[ -f "$src" ]] || die "no existe el archivo: $1"

  tmpdir=$(mktemp -d)
  tmp="$tmpdir"

  if ! appimage-run -x "$tmp" "$src" >/dev/null 2>&1; then
    die "no se pudo extraer $src (¿es un AppImage válido?)"
  fi

  desktop_file=$(find "$tmp" -maxdepth 1 -type f -name '*.desktop' -print -quit)
  display_name=${name_override:-$(desktop_key "$desktop_file" Name)}
  [[ -n "$display_name" ]] || display_name=$(basename -- "$src" .AppImage)
  comment=$(desktop_key "$desktop_file" Comment)
  categories=$(desktop_key "$desktop_file" Categories)
  wmclass=$(desktop_key "$desktop_file" StartupWMClass)
  mime=$(desktop_key "$desktop_file" MimeType)
  [[ -n "$categories" ]] || categories="Utility;"
  [[ "$categories" == *';' ]] || categories+=";"

  slug=$(printf '%s' "$display_name" | slugify)
  [[ -n "$slug" ]] || slug=$(printf '%s' "$(basename -- "$src" .AppImage)" | slugify)
  [[ -n "$slug" ]] || die "no se pudo derivar un nombre; usa --name"

  target="$APPS_DIR/${slug}.AppImage"
  mkdir -p "$APPS_DIR" "$DESKTOP_DIR"

  if [[ "$src" != "$target" ]]; then
    if $copy_mode; then
      install -m 0755 -- "$src" "$target"
    else
      mv -f -- "$src" "$target"
    fi
  else
    chmod 0755 -- "$target"
  fi

  # Icono: .DirIcon, luego uno en la raíz del AppDir, luego el más grande de usr/share/icons
  if [[ -e "$tmp/.DirIcon" ]]; then
    icon_src=$(readlink -f -- "$tmp/.DirIcon" 2>/dev/null || true)
  fi
  if [[ -z "$icon_src" || ! -f "$icon_src" ]]; then
    icon_src=$(find "$tmp" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.svg' \) -print -quit)
  fi
  if [[ -z "$icon_src" || ! -f "$icon_src" ]]; then
    icon_src=$(find "$tmp/usr/share/icons" -type f \( -iname '*.png' -o -iname '*.svg' \) \
      -printf '%s %p\n' 2>/dev/null | sort -nr | head -n 1 | cut -d' ' -f2-)
  fi
  if [[ -n "$icon_src" && -f "$icon_src" ]]; then
    icon_mime=$(file -b --mime-type -- "$icon_src" 2>/dev/null || true)
    case "$icon_mime" in
      image/svg+xml) ext="svg" ;;
      image/png) ext="png" ;;
    esac
    case "$ext" in
      svg) icon_dest="$ICONS_DIR/scalable/apps/${slug}.svg" ;;
      png) icon_dest="$ICONS_DIR/256x256/apps/${slug}.png" ;;
    esac
    if [[ -n "$icon_dest" ]]; then
      mkdir -p "$(dirname -- "$icon_dest")"
      install -m 0644 -- "$icon_src" "$icon_dest"
    fi
  fi

  {
    echo '[Desktop Entry]'
    echo 'Type=Application'
    echo "Name=$display_name"
    if [[ -n "$comment" ]]; then echo "Comment=$comment"; fi
    echo "Exec=appimage-run \"$target\" %U"
    if [[ -n "$icon_dest" ]]; then echo "Icon=$icon_dest"; fi
    echo "Terminal=$terminal"
    if [[ -n "$wmclass" ]]; then echo "StartupWMClass=$wmclass"; fi
    if [[ -n "$mime" ]]; then echo "MimeType=$mime"; fi
    echo "Categories=$categories"
  } >"$DESKTOP_DIR/${slug}.desktop"

  refresh_caches
  printf 'Instalado:  %s\n' "$target"
  printf 'Lanzador:   %s\n' "$DESKTOP_DIR/${slug}.desktop"
  printf 'En rofi:    %s\n' "$display_name"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    -l | --list)
      action="list"
      shift
      ;;
    -r | --remove)
      action="remove"
      shift
      [[ $# -gt 0 ]] || die "--remove necesita el nombre de la app"
      arg="$1"
      shift
      ;;
    -n | --name)
      [[ $# -ge 2 ]] || die "--name necesita un valor"
      name_override="$2"
      shift 2
      ;;
    -c | --copy)
      copy_mode=true
      shift
      ;;
    -t | --terminal)
      terminal=true
      shift
      ;;
    --)
      shift
      break
      ;;
    -*)
      die "opción desconocida: $1"
      ;;
    *)
      arg="$1"
      shift
      ;;
  esac
done

if [[ -z "$arg" && $# -gt 0 ]]; then arg="$1"; fi

case "$action" in
  list)
    list_apps
    ;;
  remove)
    [[ -n "$arg" ]] || { usage >&2; exit 1; }
    remove_app "$arg"
    ;;
  install)
    [[ -n "$arg" ]] || { usage >&2; exit 1; }
    install_app "$arg"
    ;;
esac

# Guidelines

## Barra (Quickshell, `home/quickshell.nix`)

- Todo campo de texto usa el componente `Field`; no se crean `TextInput` sueltos.
- **Tab / Shift+Tab deben cambiar al siguiente / anterior input** en cualquier widget con
  varios campos. `Field` ya lo hace (`activeFocusOnTab` + `Keys.onTabPressed`/`onBacktabPressed`);
  si se añade otro tipo de input, debe comportarse igual. Los campos ocultos se saltan.
- Un popup con inputs debe recibir teclado: la barra pone `WlrLayershell.keyboardFocus` a
  `Exclusive` mientras ese popup está abierto (añadir el popup a esa condición).
- No recrear las filas que contienen inputs mientras el usuario escribe (p. ej. refrescos
  periódicos de un `Repeater`): se pierde el foco y el texto.
- Tras cambiar la barra: `sudo nixos-rebuild switch --flake ~/nixos` (elige `laptop`/`pc` por hostname) y reiniciar quickshell.

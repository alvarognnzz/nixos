# Barra superior con Quickshell: simple, con los colores del tema.
#   izquierda: lanzador + escritorios | centro: fecha y hora | derecha: pantallas, red, bluetooth, volumen, batería, apagado
# Se genera en ~/.config/quickshell/shell.qml y se arranca desde Hyprland con `qs`.
{ pkgs, lib, theme, ... }:

let
  h = theme.hex;

  # Ayudante del menú Wi-Fi. Las contraseñas llegan por el entorno y se pasan a
  # nmcli en un fichero temporal privado: nunca aparecen en la lista de procesos.
  wifi = pkgs.writeShellScript "qs-wifi" ''
    export PATH=${lib.makeBinPath [ pkgs.networkmanager pkgs.coreutils pkgs.gnugrep pkgs.gnused ]}

    iface() { nmcli -t -f DEVICE,TYPE device | grep ':wifi$' | head -n1 | cut -d: -f1; }

    wifi_uuids() { nmcli -t -f UUID,TYPE connection show | grep ':802-11-wireless$' | cut -d: -f1; }
    ssid_of() { nmcli -e no -g 802-11-wireless.ssid connection show "$1"; }

    # Borra las conexiones guardadas con el SSID $1
    forget_ssid() {
      for u in $(wifi_uuids); do
        [ "$(ssid_of "$u")" = "$1" ] && nmcli connection delete uuid "$u" >/dev/null
      done
      return 0
    }

    # add_and_up SSID CLAVE_SECRETO ARGS...: crea la conexión y la activa con $QS_WIFI_PASS
    add_and_up() {
      ssid=$1 key=$2
      shift 2
      forget_ssid "$ssid"
      out=$(nmcli connection add type wifi con-name "$ssid" ssid "$ssid" "$@") || { echo "$out"; return 1; }
      uuid=$(printf '%s\n' "$out" | sed -n 's/.*(\([0-9a-f-]*\)) successfully added.*/\1/p')
      dir=$XDG_RUNTIME_DIR
      [ -n "$dir" ] || dir=/tmp
      f=$(mktemp -p "$dir" qs-wifi.XXXXXX)
      trap 'rm -f "$f"' EXIT
      printf '%s:%s\n' "$key" "$QS_WIFI_PASS" > "$f"
      nmcli --wait 45 connection up uuid "$uuid" passwd-file "$f"
      rc=$?
      rm -f "$f"
      # Si falla no se queda guardada una red con la contraseña mal
      [ $rc -eq 0 ] || nmcli connection delete uuid "$uuid" >/dev/null
      return $rc
    }

    act() {
      case "$1" in
        radio)
          state=$2
          if [ "$state" = toggle ]; then
            if [ "$(nmcli radio wifi)" = enabled ]; then state=off; else state=on; fi
          fi
          nmcli radio wifi "$state" ;;
        up) nmcli --wait 45 connection up uuid "$2" ;;
        down) nmcli device disconnect "$(iface)" ;;
        forget) nmcli connection delete uuid "$2" ;;
        open)
          forget_ssid "$2"
          nmcli --wait 45 device wifi connect "$2" ;;
        psk)
          # WPA3 puro usa SAE; WPA2 y mixtas, PSK
          case "$3" in
            *WPA2*|*WPA1*) km=wpa-psk ;;
            *WPA3*) km=sae ;;
            *) km=wpa-psk ;;
          esac
          add_and_up "$2" 802-11-wireless-security.psk wifi-sec.key-mgmt "$km" ;;
        eap)
          ssid=$2
          set -- "$ssid" 802-1x.password wifi-sec.key-mgmt wpa-eap \
            802-1x.eap "$QS_WIFI_EAP" 802-1x.phase2-auth "$QS_WIFI_PHASE2" 802-1x.identity "$QS_WIFI_ID"
          [ -n "$QS_WIFI_ANON" ] && set -- "$@" 802-1x.anonymous-identity "$QS_WIFI_ANON"
          # Con dominio se verifica el certificado del servidor contra las CA del sistema
          [ -n "$QS_WIFI_DOMAIN" ] && set -- "$@" 802-1x.domain-suffix-match "$QS_WIFI_DOMAIN" \
            802-1x.ca-cert /etc/ssl/certs/ca-certificates.crt
          add_and_up "$@" ;;
        *) echo "unknown action: $1"; return 1 ;;
      esac
    }

    if [ "$1" = list ]; then
      printf 'radio\t%s\n' "$(nmcli -t -f WIFI radio)"
      for u in $(wifi_uuids); do printf 'saved\t%s\t%s\n' "$u" "$(ssid_of "$u")"; done
      nmcli -t -e no -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan "$2" 2>/dev/null |
        while IFS=: read -r inuse sig sec ssid; do
          printf 'net\t%s\t%s\t%s\t%s\n' "$inuse" "$sig" "$sec" "$ssid"
        done
      exit 0
    fi

    # Resultado en una línea: "ok" o "err<TAB>mensaje"
    out=$(act "$@" 2>&1)
    if [ $? -eq 0 ]; then
      echo ok
    else
      printf 'err\t%s\n' "$(printf '%s\n' "$out" | grep -v '^[[:space:]]*$' | tail -n1 | sed 's/^Error: //')"
    fi
  '';
in
{
  home.packages = [ pkgs.quickshell ];

  xdg.configFile."quickshell/shell.qml".text = ''
    // Generado por home-manager (~/nixos/home/quickshell.nix)
    import QtQuick
    import QtQuick.Layouts
    import Quickshell
    import Quickshell.Io
    import Quickshell.Hyprland
    import Quickshell.Wayland
    import Quickshell.Services.Pipewire
    import Quickshell.Services.UPower
    import Quickshell.Bluetooth

    ShellRoot {
      id: root

      // ---- Tema (Wallhaven E86y2k) ----
      readonly property color bg:     "${h.background}"
      readonly property color bgAlt:  "${h.lighter_background}"
      readonly property color fg:     "${h.foreground}"
      readonly property color fgDim:  "${h.dark_foreground}"
      readonly property color muted:  "${h.muted}"
      readonly property color accent: "${h.accent}"
      readonly property string font:  "${theme.font.mono}"
      readonly property int fontSize: 11
      readonly property int barHeight: 28

      // ---- Red (nmcli cada 10 s) ----
      property string netType: ""
      property string netName: ""

      Process {
        id: netProc
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE,CONNECTION device | grep ':connected:' | head -n1"]
        stdout: StdioCollector {
          onStreamFinished: {
            var parts = this.text.trim().split(":")
            root.netType = parts.length >= 3 ? parts[0] : ""
            root.netName = parts.length >= 3 ? parts.slice(2).join(":") : ""
          }
        }
      }
      Timer {
        interval: 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: netProc.running = true
      }

      // ---- Audio ----
      readonly property var sink: Pipewire.defaultAudioSink
      PwObjectTracker { objects: root.sink ? [root.sink] : [] }

      // ---- Reloj ----
      SystemClock { id: clock; precision: SystemClock.Minutes }

      // ---- Pantallas (menú de la barra) ----
      // Lee `hyprctl monitors -j`, aplica con `hyprctl eval` (hl.monitor) y, si se confirma
      // antes de la cuenta atrás, lo guarda en ~/.config/hypr/monitors.lua, que hyprland.lua
      // carga al arrancar. Si no se confirma, vuelve a lo que había.
      Scope {
        id: disp
        property var mons: []          // ajustes elegidos en el menú
        property var loaded: []        // lo que está puesto ahora (última lectura)
        property string primary: ""
        property string loadedPrimary: ""
        property int sel: 0
        property bool dirty: false
        property string err: ""
        property var backup: null      // { mons, primary } de antes de aplicar
        property int countdown: 0      // > 0: esperando a que se confirme
        property string screenName: "" // pantalla en la que se abrió el menú
        readonly property var scaleOptions: [1, 1.25, 1.5, 1.6, 2, 2.5, 3]
        readonly property var relNames: ({ left: "Left", right: "Right", above: "Above", below: "Below" })
        readonly property var pos: layout(mons, primary)

        function copy(v) { return JSON.parse(JSON.stringify(v)) }

        function byName(list, name) {
          for (var i = 0; i < list.length; i++) if (list[i].name === name) return list[i]
          return null
        }

        // Tamaño lógico (el que usan las posiciones de Hyprland)
        function logical(m) {
          var p = m.res.split("x"), w = +p[0], h = +p[1]
          if (m.transform % 2 === 1) { var t = w; w = h; h = t }
          return { w: Math.round(w / m.scale), h: Math.round(h / m.scale) }
        }

        function hzLabel(hz) {
          var f = parseFloat(hz)
          return (Math.abs(f - Math.round(f)) < 0.005 ? String(Math.round(f)) : f.toFixed(2)) + " Hz"
        }
        function scaleLabel(s) { return String(Math.round(s * 100) / 100) }

        // Posición de cada pantalla: la principal en el origen y el resto pegadas a su
        // lado; si hay varias en el mismo lado, se van encadenando. Luego todo se
        // desplaza para que no quede ninguna coordenada negativa.
        function layout(list, prim) {
          var out = {}
          var P = byName(list, prim) || list[0]
          if (!P) return out
          var pl = logical(P)
          out[P.name] = { x: 0, y: 0, w: pl.w, h: pl.h }
          var g = { left: [], right: [], above: [], below: [] }
          for (var i = 0; i < list.length; i++) if (list[i] !== P) g[list[i].rel].push(list[i])
          g.right.sort(function (a, b) { return a.x - b.x })
          g.left.sort(function (a, b) { return b.x - a.x })
          g.below.sort(function (a, b) { return a.y - b.y })
          g.above.sort(function (a, b) { return b.y - a.y })
          var c = pl.w
          g.right.forEach(function (m) { var l = logical(m); out[m.name] = { x: c, y: 0, w: l.w, h: l.h }; c += l.w })
          c = 0
          g.left.forEach(function (m) { var l = logical(m); c -= l.w; out[m.name] = { x: c, y: 0, w: l.w, h: l.h } })
          c = pl.h
          g.below.forEach(function (m) { var l = logical(m); out[m.name] = { x: Math.round((pl.w - l.w) / 2), y: c, w: l.w, h: l.h }; c += l.h })
          c = 0
          g.above.forEach(function (m) { var l = logical(m); c -= l.h; out[m.name] = { x: Math.round((pl.w - l.w) / 2), y: c, w: l.w, h: l.h } })
          var minX = 0, minY = 0
          for (var k in out) { minX = Math.min(minX, out[k].x); minY = Math.min(minY, out[k].y) }
          for (var n in out) { out[n].x -= minX; out[n].y -= minY }
          return out
        }

        function monLine(m, x, y) {
          return "hl.monitor({ output = \"" + m.name + "\", mode = \"" + m.res + "@" + m.hz
               + "\", position = \"" + x + "x" + y + "\", scale = " + m.scale
               + (m.transform ? ", transform = " + m.transform : "") + " })\n"
        }

        // Lua con la distribución elegida (o, con raw, con las posiciones tal cual)
        function luaFor(list, prim, raw) {
          var p = raw ? null : layout(list, prim), s = ""
          for (var i = 0; i < list.length; i++) {
            var m = list[i]
            s += raw ? monLine(m, m.x, m.y) : monLine(m, p[m.name].x, p[m.name].y)
          }
          return s
        }
        function focusLua(prim) {
          return prim ? "hl.dispatch(hl.dsp.focus({ monitor = \"" + prim + "\" }))\n" : ""
        }

        function load() { if (!loadProc.running) loadProc.running = true }

        function parse(json, saved) {
          var raw = JSON.parse(json), list = []
          for (var i = 0; i < raw.length; i++) {
            var r = raw[i]
            if (r.disabled) continue
            var hzMap = {}, resList = []
            for (var j = 0; j < r.availableModes.length; j++) {
              var mm = /^(\d+x\d+)@([\d.]+)Hz$/.exec(r.availableModes[j])
              if (!mm) continue
              if (!hzMap[mm[1]]) { hzMap[mm[1]] = []; resList.push(mm[1]) }
              if (hzMap[mm[1]].indexOf(mm[2]) === -1) hzMap[mm[1]].push(mm[2])
            }
            var res = r.width + "x" + r.height
            if (!hzMap[res]) { hzMap[res] = [r.refreshRate.toFixed(2)]; resList.push(res) }
            resList.sort(function (a, b) {
              var pa = a.split("x"), pb = b.split("x")
              return pb[0] * pb[1] - pa[0] * pa[1] || pb[0] - pa[0]
            })
            for (var k in hzMap) hzMap[k].sort(function (a, b) { return parseFloat(b) - parseFloat(a) })
            var hz = hzMap[res][0]
            hzMap[res].forEach(function (h) {
              if (Math.abs(parseFloat(h) - r.refreshRate) < Math.abs(parseFloat(hz) - r.refreshRate)) hz = h
            })
            list.push({ name: r.name, desc: r.description || r.name, resList: resList, hzMap: hzMap,
                        res: res, hz: hz, scale: r.scale, transform: r.transform,
                        x: r.x, y: r.y, rel: "right" })
          }
          // Principal: la guardada, si sigue conectada; si no, la de arriba a la izquierda
          var prim = byName(list, saved) ? saved : ""
          if (!prim && list.length) {
            var best = list[0]
            list.forEach(function (m) { if (m.x + m.y < best.x + best.y) best = m })
            prim = best.name
          }
          // Lado de cada pantalla respecto a la principal, según dónde está ahora
          var P = byName(list, prim)
          list.forEach(function (m) {
            if (m === P) return
            var a = logical(m), b = logical(P)
            var dx = (m.x + a.w / 2) - (P.x + b.w / 2), dy = (m.y + a.h / 2) - (P.y + b.h / 2)
            m.rel = Math.abs(dx) / (a.w + b.w) >= Math.abs(dy) / (a.h + b.h)
                  ? (dx >= 0 ? "right" : "left") : (dy >= 0 ? "below" : "above")
          })
          loaded = copy(list)
          loadedPrimary = prim
          if (!dirty || countdown > 0) {
            var cur = mons.length && sel < mons.length ? mons[sel].name : ""
            mons = list
            primary = prim
            var idx = 0
            list.forEach(function (m, i) { if (m.name === cur) idx = i })
            sel = idx
            dirty = false
          }
        }

        // Cambia un ajuste de la pantalla i
        // (se crean objetos nuevos para que las vistas noten el cambio)
        function set(i, key, val) {
          var list = mons.slice(), m = Object.assign({}, list[i])
          m[key] = val
          if (key === "res" && m.hzMap[val].indexOf(m.hz) === -1) m.hz = m.hzMap[val][0]
          list[i] = m
          mons = list
          dirty = true
          err = ""
        }
        function setPrimary(name) {
          if (name === primary) return
          // La antigua principal pasa al lado contrario de donde estaba la nueva
          var opp = { left: "right", right: "left", above: "below", below: "above" }
          var list = mons.slice(), nw = byName(list, name)
          for (var i = 0; i < list.length; i++) {
            if (list[i].name === primary && nw) {
              list[i] = Object.assign({}, list[i])
              list[i].rel = opp[nw.rel]
            }
          }
          primary = name
          mons = list
          dirty = true
          err = ""
        }
        function reset() { dirty = false; err = ""; mons = copy(loaded); primary = loadedPrimary }

        function run(lua, kind) {
          evalProc.kind = kind
          evalProc.command = ["hyprctl", "eval", lua]
          evalProc.running = true
        }
        function apply() {
          if (evalProc.running) return
          backup = { mons: copy(loaded), primary: loadedPrimary }
          run(luaFor(mons, primary, false) + focusLua(primary), "apply")
        }
        function revert() {
          countdown = 0
          if (!backup) return
          dirty = false
          run(luaFor(backup.mons, backup.primary, true) + focusLua(backup.primary), "revert")
          backup = null
        }
        function keep() {
          countdown = 0
          backup = null
          dirty = false
          saveProc.environment = ({ QS_DISPLAYS: "-- Generado por el menú de pantallas de la barra (Quickshell).\n"
              + "-- Lo carga ~/.config/hypr/hyprland.lua; bórralo para volver a host.nix.\n"
              + luaFor(mons, primary, false) + "return \"" + primary + "\"\n" })
          saveProc.running = true
        }

        Process {
          id: loadProc
          command: ["sh", "-c", "hyprctl monitors -j; echo '@@'; sed -n 's/^return \"\\(.*\\)\"$/\\1/p' \"$HOME/.config/hypr/monitors.lua\" 2>/dev/null"]
          stdout: StdioCollector {
            onStreamFinished: {
              var parts = this.text.split("@@")
              try { disp.parse(parts[0], (parts[1] || "").trim()) }
              catch (e) { disp.err = "Could not read the displays" }
            }
          }
        }

        Process {
          id: evalProc
          property string kind: ""
          stdout: StdioCollector {
            onStreamFinished: {
              var out = this.text.trim()
              if (out === "ok") {
                disp.err = ""
                if (evalProc.kind === "apply") { disp.dirty = false; disp.countdown = 15 }
              } else {
                disp.err = out.replace(/^.*?:\d+: /, "") || "Hyprland rejected the settings"
                // Puede haberse aplicado a medias: volver a lo de antes
                if (evalProc.kind === "apply" && disp.backup) {
                  var b = disp.backup
                  disp.backup = null
                  Quickshell.execDetached(["hyprctl", "eval", disp.luaFor(b.mons, b.primary, true)])
                }
              }
              reloadTimer.restart()
            }
          }
        }

        Process {
          id: saveProc
          command: ["sh", "-c", "mkdir -p \"$HOME/.config/hypr\" && f=\"$HOME/.config/hypr/monitors.lua\" && printf '%s' \"$QS_DISPLAYS\" > \"$f.tmp\" && mv \"$f.tmp\" \"$f\""]
          onExited: (code) => { if (code !== 0) disp.err = "Could not save the settings" }
        }

        // Releer tras aplicar: Hyprland puede ajustar la escala o el modo
        Timer { id: reloadTimer; interval: 600; onTriggered: disp.load() }

        Timer {
          interval: 1000
          repeat: true
          running: disp.countdown > 0
          onTriggered: { disp.countdown--; if (disp.countdown === 0) disp.revert() }
        }

        // Se conecta o desconecta una pantalla: releer
        Connections {
          target: Hyprland.monitors
          function onValuesChanged() { disp.load() }
        }
      }

      // ---- Menú de apagado ----
      // Pantalla en la que está abierto ("" = cerrado). El atajo SUPER+ESC y el botón
      // de encendido lo abren con `qs ipc call powermenu toggle` en el monitor con foco.
      property string powerScreen: ""
      property string uptime: ""

      function togglePower(screenName) {
        root.powerScreen = root.powerScreen !== "" ? "" : screenName
      }

      IpcHandler {
        target: "powermenu"
        function toggle(): void {
          root.togglePower(Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")
        }
      }

      Process {
        id: uptimeProc
        command: ["cat", "/proc/uptime"]
        stdout: StdioCollector {
          onStreamFinished: {
            var s = Math.floor(parseFloat(this.text.split(" ")[0]))
            var d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
            root.uptime = "up " + (d > 0 ? d + " d " : "") + (d > 0 || h > 0 ? h + " h " : "") + m + " min"
          }
        }
      }
      onPowerScreenChanged: if (powerScreen !== "") uptimeProc.running = true

      component BarText: Text {
        color: root.fg
        font.family: root.font
        font.pixelSize: root.fontSize
        verticalAlignment: Text.AlignVCenter
      }

      component Clickable: MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
      }

      // Campo de texto de los menús
      component Field: Rectangle {
        id: field
        property alias text: fieldInput.text
        property alias input: fieldInput
        property string placeholder: ""
        property bool secret: false
        signal accepted()

        Layout.fillWidth: true
        implicitHeight: 24
        radius: 4
        color: root.bg
        border.width: 1
        border.color: fieldInput.activeFocus ? root.fgDim : root.muted

        TextInput {
          id: fieldInput
          anchors.fill: parent
          anchors.leftMargin: 8
          anchors.rightMargin: 8
          verticalAlignment: TextInput.AlignVCenter
          color: root.fg
          selectionColor: root.muted
          selectedTextColor: root.fg
          font.family: root.font
          font.pixelSize: root.fontSize
          echoMode: field.secret ? TextInput.Password : TextInput.Normal
          clip: true
          selectByMouse: true
          // Tab / Shift+Tab saltan al siguiente / anterior campo visible
          activeFocusOnTab: true
          Keys.onTabPressed: (e) => { var n = fieldInput.nextItemInFocusChain(true); if (n) n.forceActiveFocus(Qt.TabFocusReason) }
          Keys.onBacktabPressed: (e) => { var n = fieldInput.nextItemInFocusChain(false); if (n) n.forceActiveFocus(Qt.BacktabFocusReason) }
          onAccepted: field.accepted()
        }

        BarText {
          anchors.left: parent.left
          anchors.leftMargin: 8
          anchors.verticalCenter: parent.verticalCenter
          visible: fieldInput.text === ""
          text: field.placeholder
          color: root.muted
        }
      }

      // Barra de volumen de un nodo de PipeWire: clic/arrastre para fijar, rueda para ajustar
      component VolSlider: Item {
        id: vs
        property var node: null
        readonly property var a: node && node.audio ? node.audio : null
        readonly property real vol: a ? Math.min(1, a.volume) : 0
        readonly property bool mute: a ? a.muted : false

        Layout.fillWidth: true
        implicitHeight: 16
        opacity: a ? 1 : 0.5

        function setFrom(x) {
          if (vs.a) vs.a.volume = Math.max(0, Math.min(1, (x - 6) / (vs.width - 12)))
        }

        Rectangle {
          id: track
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          height: 4
          radius: 2
          color: root.bgAlt
          Rectangle {
            width: 6 + vs.vol * (track.width - 12)
            height: parent.height
            radius: 2
            color: vs.mute ? root.muted : root.fg
          }
        }
        Rectangle {
          width: 12
          height: 12
          radius: 6
          anchors.verticalCenter: parent.verticalCenter
          x: vs.vol * (vs.width - 12)
          color: vs.mute ? root.muted : root.fg
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          preventStealing: true
          onPressed: (mouse) => vs.setFrom(mouse.x)
          onPositionChanged: (mouse) => { if (pressed) vs.setFrom(mouse.x) }
          onWheel: (wheel) => {
            if (vs.a) vs.a.volume = Math.max(0, Math.min(1, vs.a.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)))
          }
        }
      }

      // Fila: icono (clic = silenciar) + barra + porcentaje
      component VolRow: RowLayout {
        id: vr
        property var node: null
        property bool input: false
        readonly property var a: node && node.audio ? node.audio : null
        readonly property real vol: a ? a.volume : 0
        readonly property bool mute: a ? a.muted : false

        Layout.fillWidth: true
        spacing: 8

        Item {
          implicitWidth: 16
          implicitHeight: 20
          BarText {
            anchors.centerIn: parent
            color: vr.mute ? root.muted : root.fg
            text: vr.input ? (vr.mute ? "󰍭" : "󰍬")
                : String.fromCodePoint(vr.mute || vr.vol === 0 ? 0xF026 : vr.vol < 0.5 ? 0xF027 : 0xF028)
          }
          Clickable { onClicked: if (vr.a) vr.a.muted = !vr.a.muted }
        }
        VolSlider { node: vr.node }
        BarText {
          Layout.preferredWidth: 34
          horizontalAlignment: Text.AlignRight
          color: vr.mute ? root.muted : root.fgDim
          text: Math.round(vr.vol * 100) + "%"
        }
      }

      // Fila seleccionable de dispositivo (salida o entrada)
      component DeviceRow: Rectangle {
        id: dr
        property var node: null
        property bool current: false
        signal picked()

        Layout.fillWidth: true
        implicitHeight: 24
        radius: 4
        color: drMouse.containsMouse ? root.bgAlt : "transparent"

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: 6
          anchors.rightMargin: 6
          spacing: 8
          BarText {
            text: dr.current ? "󰄬" : " "
            Layout.preferredWidth: 14
          }
          BarText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: dr.node ? (dr.node.description || dr.node.nickname || dr.node.name) : ""
            color: dr.current ? root.fg : root.fgDim
          }
        }
        MouseArea {
          id: drMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: dr.picked()
        }
      }

      component SmallButton: Rectangle {
        id: btn
        property string label: ""
        signal clicked()

        implicitWidth: btnText.implicitWidth + 16
        implicitHeight: 24
        radius: 4
        opacity: enabled ? 1 : 0.5
        color: btnMouse.containsMouse && btn.enabled ? root.fg : root.fgDim

        BarText {
          id: btnText
          anchors.centerIn: parent
          text: btn.label
          color: root.bg
          font.bold: true
        }
        MouseArea {
          id: btnMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: if (btn.enabled) btn.clicked()
        }
      }

      // Fila "etiqueta  ‹ valor ›": flechas, clic en el valor o rueda para cambiar de opción
      component Stepper: RowLayout {
        id: st
        property string label: ""
        property var labels: []        // texto de cada opción
        property int index: 0
        signal picked(int i)

        function step(d) {
          var n = st.index + d
          if (n >= 0 && n < st.labels.length) st.picked(n)
        }

        Layout.fillWidth: true
        spacing: 4
        BarText { text: st.label; color: root.fgDim; Layout.fillWidth: true }
        Item {
          implicitWidth: 18
          implicitHeight: 22
          BarText {
            anchors.centerIn: parent
            text: "‹"
            font.pixelSize: root.fontSize + 4
            color: st.index > 0 ? root.fg : root.muted
          }
          Clickable { onClicked: st.step(-1) }
        }
        Item {
          Layout.preferredWidth: 110
          implicitHeight: 22
          BarText {
            anchors.centerIn: parent
            text: st.labels[st.index] || ""
          }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (mouse) => st.step(mouse.button === Qt.RightButton ? -1 : 1)
            onWheel: (wheel) => st.step(wheel.angleDelta.y > 0 ? -1 : 1)
          }
        }
        Item {
          implicitWidth: 18
          implicitHeight: 22
          BarText {
            anchors.centerIn: parent
            text: "›"
            font.pixelSize: root.fontSize + 4
            color: st.index < st.labels.length - 1 ? root.fg : root.muted
          }
          Clickable { onClicked: st.step(1) }
        }
      }

      // Botón de opción (activo = relleno)
      component Chip: Rectangle {
        id: chip
        property string label: ""
        property bool active: false
        signal clicked()

        implicitWidth: chipText.implicitWidth + 14
        implicitHeight: 22
        radius: 4
        color: chip.active ? root.fg : chipMouse.containsMouse ? root.muted : root.bgAlt
        BarText {
          id: chipText
          anchors.centerIn: parent
          text: chip.label
          color: chip.active ? root.bg : root.fg
          font.bold: chip.active
        }
        MouseArea {
          id: chipMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: chip.clicked()
        }
      }

      Variants {
        model: Quickshell.screens

        PanelWindow {
          id: bar
          required property var modelData
          screen: modelData

          anchors { top: true; left: true; right: true }
          implicitHeight: root.barHeight
          color: root.bg
          // Los popups heredan el foco de teclado de la barra: sin esto no se puede escribir en ellos
          WlrLayershell.keyboardFocus: wifiPopup.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

          readonly property bool powerOpen: root.powerScreen === bar.screen.name

          readonly property var hyprMonitor: Hyprland.monitorFor(bar.screen)
          readonly property int activeWs: hyprMonitor && hyprMonitor.activeWorkspace ? hyprMonitor.activeWorkspace.id : -1

          // Escritorios 1-5 siempre visibles + cualquier otro que esté en uso
          readonly property var wsIds: {
            var ids = [1, 2, 3, 4, 5]
            var values = Hyprland.workspaces.values
            for (var i = 0; i < values.length; i++) {
              var id = values[i].id
              if (id > 0 && ids.indexOf(id) === -1) ids.push(id)
            }
            ids.sort(function (a, b) { return a - b })
            return ids
          }

          function wsExists(id) {
            var values = Hyprland.workspaces.values
            for (var i = 0; i < values.length; i++) if (values[i].id === id) return true
            return false
          }

          // ------------------------------------------------ Izquierda
          RowLayout {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Repeater {
              model: bar.wsIds

              Item {
                required property var modelData
                readonly property bool active: modelData === bar.activeWs
                readonly property bool used: bar.wsExists(modelData)

                implicitWidth: 18
                implicitHeight: root.barHeight

                // Escritorio activo: cuadradito sin número
                Rectangle {
                  anchors.centerIn: parent
                  width: 10
                  height: 10
                  radius: 2
                  color: root.fgDim
                  visible: parent.active
                }

                // Resto de escritorios: número
                BarText {
                  anchors.centerIn: parent
                  visible: !parent.active
                  text: modelData === 10 ? "0" : String(modelData)
                  color: parent.used ? root.fg : root.muted
                  font.bold: true
                }

                Clickable {
                  onClicked: Hyprland.dispatch("hl.dsp.focus({ workspace = " + modelData + " })")
                }
              }
            }
          }

          // ------------------------------------------------ Centro
          BarText {
            anchors.centerIn: parent
            text: Qt.locale("en_GB").toString(clock.date, "ddd d MMM  HH:mm")
          }

          // ------------------------------------------------ Derecha
          RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 16

            // Pantallas (clic = menú de resolución, frecuencia, escala y posición)
            Item {
              id: monItem
              implicitWidth: monText.implicitWidth
              implicitHeight: root.barHeight
              BarText {
                id: monText
                anchors.verticalCenter: parent.verticalCenter
                text: "󰍹"
              }
              Clickable {
                onClicked: {
                  if (!monPopup.visible) { disp.screenName = bar.screen.name; disp.load() }
                  monPopup.visible = !monPopup.visible
                }
              }

              // Al cambiar de modo la pantalla puede cerrar el menú: mientras se espera la
              // confirmación, se vuelve a abrir para que se vea la cuenta atrás.
              Connections {
                target: disp
                function onCountdownChanged() {
                  if (disp.countdown > 0 && disp.screenName === bar.screen.name) monPopup.visible = true
                }
              }

              PopupWindow {
                id: monPopup
                visible: false
                color: "transparent"
                anchor.item: monItem
                anchor.rect.x: monItem.width
                anchor.rect.y: monItem.height + 4
                anchor.gravity: Edges.Bottom | Edges.Left
                implicitWidth: 340
                implicitHeight: monCol.implicitHeight + 20

                readonly property int ci: Math.max(0, Math.min(disp.sel, disp.mons.length - 1))
                readonly property var cur: disp.mons.length ? disp.mons[ci] : null
                readonly property bool isPrimary: cur !== null && cur.name === disp.primary

                HyprlandFocusGrab {
                  windows: [monPopup]
                  active: monPopup.visible
                  onCleared: if (disp.countdown === 0) monPopup.visible = false
                }

                Rectangle {
                  anchors.fill: parent
                  color: root.bg
                  border.color: root.bgAlt
                  border.width: 1
                  radius: 6

                  ColumnLayout {
                    id: monCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 6

                    BarText { text: "Displays"; font.bold: true }
                    BarText {
                      visible: disp.mons.length === 0
                      text: "No displays found"
                      color: root.muted
                    }

                    // Vista de la distribución (clic en una pantalla para elegirla)
                    Item {
                      id: preview
                      visible: disp.mons.length > 0
                      Layout.fillWidth: true
                      implicitHeight: 110
                      readonly property var box: {
                        var w = 0, h = 0
                        for (var k in disp.pos) {
                          w = Math.max(w, disp.pos[k].x + disp.pos[k].w)
                          h = Math.max(h, disp.pos[k].y + disp.pos[k].h)
                        }
                        return { w: w, h: h }
                      }
                      readonly property real f: box.w > 0 && box.h > 0 ? Math.min((width - 4) / box.w, (height - 4) / box.h) : 0
                      readonly property real ox: (width - box.w * f) / 2
                      readonly property real oy: (height - box.h * f) / 2

                      Repeater {
                        model: disp.mons
                        Rectangle {
                          id: monRect
                          required property var modelData
                          required property int index
                          readonly property var p: disp.pos[modelData.name]
                          readonly property bool chosen: index === monPopup.ci
                          visible: p !== undefined
                          x: p ? preview.ox + p.x * preview.f + 1 : 0
                          y: p ? preview.oy + p.y * preview.f + 1 : 0
                          width: p ? Math.max(0, p.w * preview.f - 2) : 0
                          height: p ? Math.max(0, p.h * preview.f - 2) : 0
                          radius: 3
                          color: monRect.chosen ? root.bgAlt : root.bg
                          border.width: monRect.chosen ? 2 : 1
                          border.color: monRect.chosen ? root.fg : root.muted
                          clip: true

                          Column {
                            anchors.centerIn: parent
                            BarText {
                              anchors.horizontalCenter: parent.horizontalCenter
                              text: monRect.modelData.name
                              color: monRect.chosen ? root.fg : root.fgDim
                              font.bold: monRect.chosen
                            }
                            BarText {
                              anchors.horizontalCenter: parent.horizontalCenter
                              visible: disp.mons.length > 1 && monRect.modelData.name === disp.primary
                              text: "primary"
                              color: root.muted
                            }
                          }
                          Clickable { onClicked: disp.sel = monRect.index }
                        }
                      }
                    }

                    BarText {
                      visible: monPopup.cur !== null
                      Layout.fillWidth: true
                      elide: Text.ElideRight
                      text: monPopup.cur ? monPopup.cur.name + "  ·  " + monPopup.cur.desc : ""
                      color: root.fgDim
                    }

                    Stepper {
                      visible: monPopup.cur !== null
                      label: "Resolution"
                      labels: monPopup.cur ? monPopup.cur.resList : []
                      index: monPopup.cur ? monPopup.cur.resList.indexOf(monPopup.cur.res) : 0
                      onPicked: (i) => disp.set(monPopup.ci, "res", monPopup.cur.resList[i])
                    }
                    Stepper {
                      visible: monPopup.cur !== null
                      readonly property var opts: monPopup.cur ? monPopup.cur.hzMap[monPopup.cur.res] : []
                      label: "Refresh rate"
                      labels: opts.map(function (h) { return disp.hzLabel(h) })
                      index: monPopup.cur ? opts.indexOf(monPopup.cur.hz) : 0
                      onPicked: (i) => disp.set(monPopup.ci, "hz", opts[i])
                    }
                    Stepper {
                      visible: monPopup.cur !== null
                      readonly property var opts: {
                        var o = disp.scaleOptions.slice()
                        if (monPopup.cur && o.indexOf(monPopup.cur.scale) === -1) {
                          o.push(monPopup.cur.scale)
                          o.sort(function (a, b) { return a - b })
                        }
                        return o
                      }
                      label: "Scale"
                      labels: opts.map(function (s) { return disp.scaleLabel(s) })
                      index: monPopup.cur ? opts.indexOf(monPopup.cur.scale) : 0
                      onPicked: (i) => disp.set(monPopup.ci, "scale", opts[i])
                    }

                    // Lado respecto a la principal (solo con varias pantallas)
                    RowLayout {
                      visible: disp.mons.length > 1 && monPopup.cur !== null && !monPopup.isPrimary
                      Layout.fillWidth: true
                      spacing: 4
                      BarText { text: "Position"; color: root.fgDim; Layout.fillWidth: true }
                      Repeater {
                        model: ["left", "above", "below", "right"]
                        Chip {
                          required property string modelData
                          label: disp.relNames[modelData]
                          active: monPopup.cur !== null && monPopup.cur.rel === modelData
                          onClicked: disp.set(monPopup.ci, "rel", modelData)
                        }
                      }
                    }
                    BarText {
                      visible: disp.mons.length > 1 && monPopup.cur !== null && !monPopup.isPrimary
                      Layout.alignment: Qt.AlignRight
                      text: "of " + disp.primary
                      color: root.muted
                    }
                    RowLayout {
                      visible: disp.mons.length > 1 && monPopup.cur !== null
                      Layout.fillWidth: true
                      BarText { text: "Primary display"; color: root.fgDim; Layout.fillWidth: true }
                      Chip {
                        label: monPopup.isPrimary ? "Primary" : "Make primary"
                        active: monPopup.isPrimary
                        onClicked: if (monPopup.cur) disp.setPrimary(monPopup.cur.name)
                      }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.bgAlt }

                    BarText {
                      visible: disp.err !== ""
                      Layout.fillWidth: true
                      wrapMode: Text.Wrap
                      text: disp.err
                      color: "${h.bright_foreground}"
                    }
                    BarText {
                      visible: disp.countdown > 0
                      Layout.fillWidth: true
                      wrapMode: Text.Wrap
                      text: "Keep these settings? Reverting in " + disp.countdown + " s"
                    }
                    RowLayout {
                      Layout.fillWidth: true
                      spacing: 6
                      Item { Layout.fillWidth: true }
                      SmallButton { visible: disp.countdown > 0; label: "Revert"; onClicked: disp.revert() }
                      SmallButton { visible: disp.countdown > 0; label: "Keep"; onClicked: disp.keep() }
                      SmallButton {
                        visible: disp.countdown === 0
                        enabled: disp.dirty
                        label: "Reset"
                        onClicked: disp.reset()
                      }
                      SmallButton {
                        visible: disp.countdown === 0
                        enabled: disp.dirty
                        label: "Apply"
                        onClicked: disp.apply()
                      }
                    }
                  }
                }
              }
            }

            // Red (clic = menú Wi-Fi, clic derecho = activar/desactivar Wi-Fi)
            Item {
              id: netItem
              implicitWidth: netText.implicitWidth
              implicitHeight: root.barHeight
              BarText {
                id: netText
                anchors.verticalCenter: parent.verticalCenter
                color: root.netType === "" ? root.muted : root.fg
                text: root.netType === "" ? "  off"
                    : root.netType === "wifi" ? ""
                    : ""
              }
              Clickable {
                onClicked: function (mouse) {
                  if (mouse.button === Qt.RightButton) wifiPopup.run(["radio", "toggle"], "", false)
                  else wifiPopup.visible = !wifiPopup.visible
                }
              }

              PopupWindow {
                id: wifiPopup
                visible: false
                color: "transparent"
                anchor.item: netItem
                anchor.rect.x: netItem.width
                anchor.rect.y: netItem.height + 4
                anchor.gravity: Edges.Bottom | Edges.Left
                implicitWidth: 300
                implicitHeight: wifiCol.implicitHeight + 20

                property bool radioOn: true
                property var nets: []
                property bool scanning: false
                property string expanded: ""     // red con el formulario de contraseña abierto
                property string busySsid: ""     // red con una acción en curso
                property string busyKind: ""
                property string errSsid: ""
                property string errText: ""
                property string armedForget: ""  // red pendiente de confirmar "olvidar"

                onVisibleChanged: {
                  expanded = ""; errSsid = ""; errText = ""; armedForget = ""
                  if (visible) refresh("yes")
                }

                onExpandedChanged: if (expanded === "" && visible) refresh("no")

                function isEap(sec) { return sec.indexOf("802.1X") !== -1 }
                function isSecured(sec) { return sec !== "" && sec !== "--" }
                function sigIcon(s) {
                  return String.fromCodePoint(s > 75 ? 0xF0928 : s > 50 ? 0xF0925 : s > 25 ? 0xF0922 : 0xF091F)
                }

                function refresh(rescan) {
                  if (listProc.running) return
                  scanning = rescan === "yes"
                  listProc.command = ["${wifi}", "list", rescan]
                  listProc.running = true
                }

                // Ejecuta una acción del ayudante; los secretos van en el entorno, no en la línea de órdenes
                function run(args, ssid, secured, env) {
                  if (actProc.running) return
                  busySsid = ssid; busyKind = args[0]
                  errSsid = ""; errText = ""; armedForget = ""
                  actProc.ssid = ssid
                  actProc.secured = secured
                  actProc.environment = env || ({})
                  actProc.command = ["${wifi}"].concat(args)
                  actProc.running = true
                }

                function clickNet(n) {
                  if (actProc.running) return
                  var secured = isSecured(n.security)
                  if (n.inUse) run(["down"], n.ssid, false)
                  else if (n.uuid !== "") run(["up", n.uuid], n.ssid, secured)
                  else if (!secured) run(["open", n.ssid], n.ssid, false)
                  else { expanded = expanded === n.ssid ? "" : n.ssid; errSsid = ""; armedForget = "" }
                }

                Process {
                  id: listProc
                  stdout: StdioCollector {
                    onStreamFinished: {
                      var saved = {}, by = {}, radio = true
                      var lines = this.text.split("\n")
                      for (var i = 0; i < lines.length; i++) {
                        var f = lines[i].split("\t")
                        if (f[0] === "radio") radio = f[1] === "enabled"
                        else if (f[0] === "saved" && f.length >= 3) saved[f.slice(2).join("\t")] = f[1]
                        else if (f[0] === "net" && f.length >= 5) {
                          var ssid = f.slice(4).join("\t")
                          if (ssid === "") continue
                          var sig = parseInt(f[2]) || 0
                          var n = by[ssid]
                          if (!n) n = by[ssid] = { ssid: ssid, signal: sig, security: f[3], inUse: false, uuid: "" }
                          if (sig > n.signal) n.signal = sig
                          if (f[1] === "*") n.inUse = true
                        }
                      }
                      var out = []
                      for (var s in by) { by[s].uuid = saved[s] || ""; out.push(by[s]) }
                      out.sort(function (a, b) {
                        if (a.inUse !== b.inUse) return a.inUse ? -1 : 1
                        if ((a.uuid !== "") !== (b.uuid !== "")) return a.uuid !== "" ? -1 : 1
                        return b.signal - a.signal
                      })
                      wifiPopup.scanning = false
                      // Con un formulario abierto no tocar la lista: recrearía las filas y borraría lo escrito
                      if (wifiPopup.expanded !== "") return
                      wifiPopup.radioOn = radio
                      wifiPopup.nets = out.slice(0, 14)
                    }
                  }
                }

                Process {
                  id: actProc
                  property string ssid: ""
                  property bool secured: false
                  stdout: StdioCollector {
                    onStreamFinished: {
                      var res = this.text.trim()
                      var s = actProc.ssid
                      wifiPopup.busySsid = ""; wifiPopup.busyKind = ""
                      actProc.environment = ({})
                      if (res.indexOf("err") === 0) {
                        wifiPopup.errSsid = s
                        wifiPopup.errText = res.split("\t").slice(1).join(" ") || "Could not connect"
                        // Contraseña incorrecta o sin guardar: abrir el formulario
                        if (actProc.secured && s !== "") wifiPopup.expanded = s
                      } else if (wifiPopup.expanded === s) {
                        wifiPopup.expanded = ""
                      }
                      wifiPopup.refresh("no")
                      netProc.running = true
                    }
                  }
                }

                Timer {
                  interval: 8000
                  running: wifiPopup.visible
                  repeat: true
                  onTriggered: if (wifiPopup.expanded === "") wifiPopup.refresh("auto")
                }

                HyprlandFocusGrab {
                  windows: [wifiPopup]
                  active: wifiPopup.visible
                  onCleared: wifiPopup.visible = false
                }

                Rectangle {
                  anchors.fill: parent
                  color: root.bg
                  border.color: root.bgAlt
                  border.width: 1
                  radius: 6
                  focus: true
                  Keys.onEscapePressed: wifiPopup.visible = false

                  ColumnLayout {
                    id: wifiCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 6

                    // Cabecera: título, estado, interruptor
                    RowLayout {
                      Layout.fillWidth: true
                      spacing: 10

                      BarText {
                        text: "Wi-Fi"
                        font.bold: true
                        Layout.fillWidth: true
                      }

                      BarText {
                        visible: wifiPopup.scanning && wifiPopup.radioOn
                        text: "scanning…"
                        color: root.muted
                      }

                      Rectangle {
                        implicitWidth: 30
                        implicitHeight: 16
                        radius: 8
                        color: wifiPopup.radioOn ? root.fg : root.bgAlt
                        Rectangle {
                          width: 12
                          height: 12
                          radius: 6
                          anchors.verticalCenter: parent.verticalCenter
                          x: wifiPopup.radioOn ? parent.width - width - 2 : 2
                          color: wifiPopup.radioOn ? root.bg : root.muted
                          Behavior on x { NumberAnimation { duration: 120 } }
                        }
                        Clickable {
                          onClicked: wifiPopup.run(["radio", wifiPopup.radioOn ? "off" : "on"], "", false)
                        }
                      }
                    }

                    Rectangle {
                      Layout.fillWidth: true
                      implicitHeight: 1
                      color: root.bgAlt
                    }

                    // Errores que no son de una red concreta (p. ej. el interruptor)
                    BarText {
                      visible: wifiPopup.errText !== "" && wifiPopup.errSsid === ""
                      Layout.fillWidth: true
                      wrapMode: Text.Wrap
                      color: "${h.bright_foreground}"
                      text: wifiPopup.errText
                    }

                    BarText {
                      visible: !wifiPopup.radioOn || wifiPopup.nets.length === 0
                      color: root.muted
                      text: !wifiPopup.radioOn ? "Off" : wifiPopup.scanning ? "Scanning for networks…" : "No networks"
                      Layout.topMargin: 2
                      Layout.bottomMargin: 2
                    }

                    // Redes: clic = conectar / desconectar; clic derecho en una guardada = olvidar
                    Repeater {
                      model: wifiPopup.radioOn ? wifiPopup.nets : []

                      Rectangle {
                        id: netRow
                        required property var modelData
                        readonly property bool open: wifiPopup.expanded === modelData.ssid
                        readonly property bool busy: wifiPopup.busySsid === modelData.ssid
                        readonly property bool eap: wifiPopup.isEap(modelData.security)
                        readonly property bool secured: wifiPopup.isSecured(modelData.security)
                        readonly property bool saved: modelData.uuid !== ""
                        readonly property bool armed: wifiPopup.armedForget === modelData.ssid
                        // Método EAP: 0 = PEAP/MSCHAPv2, 1 = TTLS/PAP, 2 = TTLS/MSCHAPv2
                        property int method: 0
                        readonly property var methods: [
                          { eap: "peap", phase2: "mschapv2", label: "PEAP · MSCHAPv2" },
                          { eap: "ttls", phase2: "pap",      label: "TTLS · PAP" },
                          { eap: "ttls", phase2: "mschapv2", label: "TTLS · MSCHAPv2" }
                        ]

                        function submit() {
                          if (wifiPopup.busySsid !== "") return
                          if (passField.text === "" || (eap && idField.text === "")) return
                          if (eap) {
                            var m = methods[method]
                            wifiPopup.run(["eap", modelData.ssid], modelData.ssid, true, {
                              QS_WIFI_PASS: passField.text,
                              QS_WIFI_ID: idField.text.trim(),
                              QS_WIFI_ANON: anonField.text.trim(),
                              QS_WIFI_DOMAIN: domainField.text.trim(),
                              QS_WIFI_EAP: m.eap,
                              QS_WIFI_PHASE2: m.phase2
                            })
                          } else {
                            wifiPopup.run(["psk", modelData.ssid, modelData.security], modelData.ssid, true,
                                          { QS_WIFI_PASS: passField.text })
                          }
                        }

                        Layout.fillWidth: true
                        implicitHeight: rowCol.implicitHeight
                        radius: 4
                        color: netMouse.containsMouse || open ? root.bgAlt : "transparent"

                        ColumnLayout {
                          id: rowCol
                          anchors.left: parent.left
                          anchors.right: parent.right
                          spacing: 0

                          Item {
                            Layout.fillWidth: true
                            implicitHeight: 26

                            RowLayout {
                              anchors.fill: parent
                              anchors.leftMargin: 6
                              anchors.rightMargin: 6
                              spacing: 8

                              BarText {
                                text: wifiPopup.sigIcon(netRow.modelData.signal)
                                color: netRow.modelData.inUse ? root.fg : root.muted
                              }
                              BarText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: netRow.modelData.ssid
                                color: netRow.modelData.inUse ? root.fg : root.fgDim
                                font.bold: netRow.modelData.inUse
                              }
                              BarText {
                                color: netRow.armed ? root.fg : root.muted
                                text: netRow.busy ? (wifiPopup.busyKind === "down" ? "disconnecting…"
                                                   : wifiPopup.busyKind === "forget" ? "forgetting…" : "connecting…")
                                    : netRow.armed ? "forget?"
                                    : netRow.modelData.inUse ? "connected"
                                    : netRow.saved ? "saved"
                                    : netRow.eap ? "802.1X"
                                    : ""
                              }
                              BarText {
                                visible: netRow.secured
                                text: String.fromCodePoint(0xF033E)
                                color: root.muted
                              }
                            }

                            MouseArea {
                              id: netMouse
                              anchors.fill: parent
                              hoverEnabled: true
                              cursorShape: Qt.PointingHandCursor
                              acceptedButtons: Qt.LeftButton | Qt.RightButton
                              onClicked: function (mouse) {
                                if (mouse.button === Qt.RightButton) {
                                  if (!netRow.saved || wifiPopup.busySsid !== "") return
                                  if (netRow.armed) wifiPopup.run(["forget", netRow.modelData.uuid], netRow.modelData.ssid, false)
                                  else wifiPopup.armedForget = netRow.modelData.ssid
                                } else {
                                  wifiPopup.armedForget = ""
                                  wifiPopup.clickNet(netRow.modelData)
                                }
                              }
                            }
                          }

                          BarText {
                            visible: wifiPopup.errSsid === netRow.modelData.ssid && wifiPopup.errText !== ""
                            Layout.fillWidth: true
                            Layout.leftMargin: 6
                            Layout.rightMargin: 6
                            Layout.bottomMargin: 4
                            wrapMode: Text.Wrap
                            color: "${h.bright_foreground}"
                            text: wifiPopup.errText
                          }

                          // Formulario: contraseña (WPA) o usuario + contraseña (802.1X, p. ej. eduroam)
                          ColumnLayout {
                            visible: netRow.open
                            Layout.fillWidth: true
                            Layout.leftMargin: 6
                            Layout.rightMargin: 6
                            Layout.bottomMargin: 6
                            spacing: 6

                            onVisibleChanged: {
                              if (visible) (netRow.eap ? idField : passField).input.forceActiveFocus()
                              else passField.text = ""
                            }

                            Field {
                              id: idField
                              visible: netRow.eap
                              placeholder: "Username (e.g. name@uni.edu)"
                              onAccepted: passField.input.forceActiveFocus()
                            }
                            Field {
                              id: passField
                              secret: true
                              placeholder: "Password"
                              onAccepted: netRow.submit()
                            }
                            Field {
                              id: anonField
                              visible: netRow.eap
                              placeholder: "Anonymous identity (optional)"
                              onAccepted: netRow.submit()
                            }
                            Field {
                              id: domainField
                              visible: netRow.eap
                              placeholder: "Server domain (optional)"
                              onAccepted: netRow.submit()
                            }

                            RowLayout {
                              Layout.fillWidth: true
                              spacing: 8

                              // Método EAP (clic para cambiar)
                              Item {
                                visible: netRow.eap
                                implicitWidth: methodText.implicitWidth
                                implicitHeight: 24
                                BarText {
                                  id: methodText
                                  anchors.verticalCenter: parent.verticalCenter
                                  text: netRow.methods[netRow.method].label + "  󰁅"
                                  color: root.fgDim
                                }
                                Clickable { onClicked: netRow.method = (netRow.method + 1) % netRow.methods.length }
                              }

                              Item { Layout.fillWidth: true }

                              SmallButton {
                                label: netRow.busy ? "connecting…" : "Connect"
                                enabled: !netRow.busy && passField.text !== "" && (!netRow.eap || idField.text !== "")
                                onClicked: netRow.submit()
                              }
                            }
                          }
                        }
                      }
                    }

                    Rectangle {
                      Layout.fillWidth: true
                      implicitHeight: 1
                      color: root.bgAlt
                    }

                    Item {
                      Layout.fillWidth: true
                      implicitHeight: 20
                      BarText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "More settings…"
                        color: root.fgDim
                      }
                      Clickable {
                        onClicked: {
                          wifiPopup.visible = false
                          Quickshell.execDetached(["nm-connection-editor"])
                        }
                      }
                    }
                  }
                }
              }
            }

            // Bluetooth (clic = menú de dispositivos, clic derecho = encender/apagar)
            Item {
              id: btItem
              readonly property var adapter: Bluetooth.defaultAdapter
              readonly property bool on: adapter !== null && adapter.enabled
              readonly property bool anyConnected: {
                var values = Bluetooth.devices.values
                for (var i = 0; i < values.length; i++) if (values[i].connected) return true
                return false
              }

              visible: adapter !== null
              implicitWidth: btText.implicitWidth
              implicitHeight: root.barHeight

              BarText {
                id: btText
                anchors.verticalCenter: parent.verticalCenter
                color: btItem.on ? root.fg : root.muted
                // Solo el icono: el dispositivo conectado se ve en el menú
                text: !btItem.on ? "󰂲  off" : btItem.anyConnected ? "󰂱" : "󰂯"
              }

              Clickable {
                onClicked: function (mouse) {
                  if (mouse.button === Qt.RightButton) {
                    if (btItem.adapter) btItem.adapter.enabled = !btItem.adapter.enabled
                  } else {
                    btPopup.visible = !btPopup.visible
                  }
                }
              }

              PopupWindow {
                id: btPopup
                visible: false
                color: "transparent"
                anchor.item: btItem
                anchor.rect.x: btItem.width
                anchor.rect.y: btItem.height + 4
                anchor.gravity: Edges.Bottom | Edges.Left
                implicitWidth: 280
                implicitHeight: popupCol.implicitHeight + 20

                // Buscar automáticamente mientras el menú está abierto y el Bluetooth encendido
                readonly property bool wantScan: visible && btItem.on
                onWantScanChanged: {
                  if (btItem.adapter && btItem.adapter.discovering !== wantScan)
                    btItem.adapter.discovering = wantScan
                }

                HyprlandFocusGrab {
                  windows: [btPopup]
                  active: btPopup.visible
                  onCleared: btPopup.visible = false
                }

                // Dispositivos: conectados primero, luego emparejados; los nuevos solo al buscar
                readonly property var devList: {
                  var values = Bluetooth.devices.values
                  var out = []
                  for (var i = 0; i < values.length; i++) {
                    var d = values[i]
                    if (d.paired || d.connected || (btItem.adapter && btItem.adapter.discovering && d.deviceName !== "")) out.push(d)
                  }
                  out.sort(function (a, b) {
                    if (a.connected !== b.connected) return a.connected ? -1 : 1
                    if (a.paired !== b.paired) return a.paired ? -1 : 1
                    return a.name.localeCompare(b.name)
                  })
                  return out
                }

                Rectangle {
                  anchors.fill: parent
                  color: root.bg
                  border.color: root.bgAlt
                  border.width: 1
                  radius: 6

                  ColumnLayout {
                    id: popupCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 6

                    // Cabecera: título, buscar, interruptor
                    RowLayout {
                      Layout.fillWidth: true
                      spacing: 10

                      BarText {
                        text: "Bluetooth"
                        font.bold: true
                        Layout.fillWidth: true
                      }

                      BarText {
                        visible: btItem.adapter !== null && btItem.adapter.discovering
                        text: "scanning…"
                        color: root.muted
                      }

                      // Interruptor
                      Rectangle {
                        implicitWidth: 30
                        implicitHeight: 16
                        radius: 8
                        color: btItem.on ? root.fg : root.bgAlt
                        Rectangle {
                          width: 12
                          height: 12
                          radius: 6
                          anchors.verticalCenter: parent.verticalCenter
                          x: btItem.on ? parent.width - width - 2 : 2
                          color: btItem.on ? root.bg : root.muted
                          Behavior on x { NumberAnimation { duration: 120 } }
                        }
                        Clickable {
                          onClicked: if (btItem.adapter) btItem.adapter.enabled = !btItem.adapter.enabled
                        }
                      }
                    }

                    Rectangle {
                      Layout.fillWidth: true
                      implicitHeight: 1
                      color: root.bgAlt
                    }

                    BarText {
                      visible: !btItem.on || btPopup.devList.length === 0
                      color: root.muted
                      text: !btItem.on ? "Off" : "No devices"
                      Layout.topMargin: 2
                      Layout.bottomMargin: 2
                    }

                    // Lista de dispositivos (clic = conectar / desconectar / emparejar)
                    Repeater {
                      model: btItem.on ? btPopup.devList : []

                      Rectangle {
                        id: devRow
                        required property var modelData
                        readonly property bool busy: modelData.pairing
                          || modelData.state === BluetoothDeviceState.Connecting
                          || modelData.state === BluetoothDeviceState.Disconnecting

                        Layout.fillWidth: true
                        implicitHeight: 26
                        radius: 4
                        color: devMouse.containsMouse ? root.bgAlt : "transparent"

                        RowLayout {
                          anchors.fill: parent
                          anchors.leftMargin: 6
                          anchors.rightMargin: 6
                          spacing: 8

                          BarText {
                            text: devRow.modelData.connected ? "󰂱" : "󰂯"
                            color: devRow.modelData.connected ? root.fg : root.muted
                          }
                          BarText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: devRow.modelData.name
                            color: devRow.modelData.connected ? root.fg : root.fgDim
                          }
                          BarText {
                            color: root.muted
                            text: devRow.modelData.pairing ? "pairing…"
                                : devRow.modelData.state === BluetoothDeviceState.Connecting ? "connecting…"
                                : devRow.modelData.state === BluetoothDeviceState.Disconnecting ? "disconnecting…"
                                : !devRow.modelData.paired ? "new"
                                : devRow.modelData.connected && devRow.modelData.batteryAvailable
                                  ? Math.round(devRow.modelData.battery * 100) + "%"
                                : ""
                          }
                        }

                        MouseArea {
                          id: devMouse
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onClicked: {
                            var d = devRow.modelData
                            if (devRow.busy) return
                            if (d.connected) d.disconnect()
                            else if (d.paired) d.connect()
                            else { d.trusted = true; d.pair() }
                          }
                        }
                      }
                    }

                    Rectangle {
                      Layout.fillWidth: true
                      implicitHeight: 1
                      color: root.bgAlt
                    }

                    Item {
                      Layout.fillWidth: true
                      implicitHeight: 20
                      BarText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "More settings…"
                        color: root.fgDim
                      }
                      Clickable {
                        onClicked: {
                          btPopup.visible = false
                          Quickshell.execDetached(["blueman-manager"])
                        }
                      }
                    }
                  }
                }
              }
            }

            // Volumen (rueda para subir/bajar, clic = menú, clic derecho = silencio)
            Item {
              id: volItem
              implicitWidth: volText.implicitWidth
              implicitHeight: root.barHeight
              visible: root.sink !== null && root.sink.audio !== null

              readonly property real vol: root.sink && root.sink.audio ? root.sink.audio.volume : 0
              readonly property bool mute: root.sink && root.sink.audio ? root.sink.audio.muted : false

              BarText {
                id: volText
                anchors.verticalCenter: parent.verticalCenter
                color: parent.mute ? root.muted : root.fg
                text: (parent.mute || parent.vol === 0 ? "" : parent.vol < 0.5 ? "" : "")
                      + "  " + Math.round(parent.vol * 100) + "%"
              }
              Clickable {
                onClicked: function (mouse) {
                  if (mouse.button === Qt.RightButton) root.sink.audio.muted = !root.sink.audio.muted
                  else volPopup.visible = !volPopup.visible
                }
                onWheel: function (wheel) {
                  var a = root.sink.audio
                  var step = wheel.angleDelta.y > 0 ? 0.05 : -0.05
                  a.volume = Math.max(0, Math.min(1, a.volume + step))
                }
              }

              PopupWindow {
                id: volPopup
                visible: false
                color: "transparent"
                anchor.item: volItem
                anchor.rect.x: volItem.width
                anchor.rect.y: volItem.height + 4
                anchor.gravity: Edges.Bottom | Edges.Left
                implicitWidth: 300
                implicitHeight: volCol.implicitHeight + 20

                function byType(t) {
                  var v = Pipewire.nodes.values, out = []
                  for (var i = 0; i < v.length; i++) if (v[i].type === t) out.push(v[i])
                  return out
                }
                readonly property var sinks: byType(PwNodeType.AudioSink)
                readonly property var sources: byType(PwNodeType.AudioSource)
                readonly property var streams: byType(PwNodeType.AudioOutStream)
                readonly property var source: Pipewire.defaultAudioSource

                function streamName(n) {
                  var p = n.properties
                  return (p && p["application.name"]) || n.description || n.nickname || n.name
                }

                // Solo se siguen (y se pueden cambiar) los nodos mientras el menú está abierto
                PwObjectTracker {
                  objects: volPopup.visible ? volPopup.sinks.concat(volPopup.sources, volPopup.streams) : []
                }

                HyprlandFocusGrab {
                  windows: [volPopup]
                  active: volPopup.visible
                  onCleared: volPopup.visible = false
                }

                Rectangle {
                  anchors.fill: parent
                  color: root.bg
                  border.color: root.bgAlt
                  border.width: 1
                  radius: 6

                  ColumnLayout {
                    id: volCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 6

                    // ---- Salida (altavoces / auriculares)
                    BarText { text: "Output"; font.bold: true }
                    VolRow { node: root.sink }
                    Repeater {
                      model: volPopup.sinks.length > 1 ? volPopup.sinks : []
                      DeviceRow {
                        required property var modelData
                        node: modelData
                        current: root.sink === modelData
                        onPicked: Pipewire.preferredDefaultAudioSink = modelData
                      }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.bgAlt }

                    // ---- Entrada (micrófono)
                    BarText { text: "Input"; font.bold: true }
                    BarText {
                      visible: volPopup.source === null
                      text: "No microphone"
                      color: root.muted
                    }
                    VolRow {
                      visible: volPopup.source !== null
                      node: volPopup.source
                      input: true
                    }
                    Repeater {
                      model: volPopup.sources.length > 1 ? volPopup.sources : []
                      DeviceRow {
                        required property var modelData
                        node: modelData
                        current: volPopup.source === modelData
                        onPicked: Pipewire.preferredDefaultAudioSource = modelData
                      }
                    }

                    // ---- Aplicaciones que están sonando
                    Rectangle {
                      visible: volPopup.streams.length > 0
                      Layout.fillWidth: true
                      implicitHeight: 1
                      color: root.bgAlt
                    }
                    BarText {
                      visible: volPopup.streams.length > 0
                      text: "Apps"
                      font.bold: true
                    }
                    Repeater {
                      model: volPopup.streams
                      ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 0
                        BarText {
                          Layout.fillWidth: true
                          elide: Text.ElideRight
                          text: volPopup.streamName(modelData)
                          color: root.fgDim
                        }
                        VolRow { node: modelData }
                      }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.bgAlt }

                    Item {
                      Layout.fillWidth: true
                      implicitHeight: 20
                      BarText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "More settings…"
                        color: root.fgDim
                      }
                      Clickable {
                        onClicked: {
                          volPopup.visible = false
                          Quickshell.execDetached(["pavucontrol"])
                        }
                      }
                    }
                  }
                }
              }
            }

            // Batería
            BarText {
              readonly property var dev: UPower.displayDevice
              readonly property int pct: Math.round(dev.percentage * 100)
              readonly property bool charging: dev.state === UPowerDeviceState.Charging
                                               || dev.state === UPowerDeviceState.FullyCharged
                                               || dev.state === UPowerDeviceState.PendingCharge
              visible: dev.isLaptopBattery
              color: !charging && pct <= 15 ? "${h.bright_foreground}" : root.fg
              font.bold: !charging && pct <= 15
              text: (charging ? ""
                     : pct > 85 ? ""
                     : pct > 60 ? ""
                     : pct > 35 ? ""
                     : pct > 10 ? "" : "")
                    + "  " + pct + "%"
            }

            // Apagado (clic = menú de sistema; también SUPER+ESC)
            Item {
              id: powerItem
              implicitWidth: 16
              implicitHeight: root.barHeight
              BarText {
                anchors.centerIn: parent
                text: ""
              }
              Clickable { onClicked: root.togglePower(bar.screen.name) }

              PopupWindow {
                id: powerPopup
                visible: bar.powerOpen
                color: "transparent"
                anchor.item: powerItem
                anchor.rect.x: powerItem.width
                anchor.rect.y: powerItem.height + 4
                anchor.gravity: Edges.Bottom | Edges.Left
                implicitWidth: 220
                implicitHeight: powerCol.implicitHeight + 20

                // Fila seleccionada (ratón o flechas) y fila pendiente de confirmar
                property int selected: 0
                property int armed: -1

                readonly property var actions: [
                  { icon: "\uf023", label: "Lock",          confirm: false, cmd: ["loginctl", "lock-session"] },
                  { icon: "\uf01e", label: "Reboot",        confirm: true,  cmd: ["systemctl", "reboot"] },
                  { icon: "\uf011", label: "Shut down",     confirm: true,  cmd: ["systemctl", "poweroff"] },
                  { icon: "󰍃", label: "Log out", confirm: true,  cmd: ["uwsm", "stop"] }
                ]

                onVisibleChanged: { selected = 0; armed = -1 }

                // Las acciones con riesgo piden una segunda pulsación
                function activate(i) {
                  var a = actions[i]
                  if (a.confirm && armed !== i) { armed = i; selected = i; return }
                  root.powerScreen = ""
                  Quickshell.execDetached(a.cmd)
                }

                function handleKey(event) {
                  if (event.key === Qt.Key_Escape) root.powerScreen = ""
                  else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || event.key === Qt.Key_J)
                    { selected = (selected + 1) % actions.length; armed = -1 }
                  else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || event.key === Qt.Key_K)
                    { selected = (selected + actions.length - 1) % actions.length; armed = -1 }
                  else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
                    activate(selected)
                  else return
                  event.accepted = true
                }

                HyprlandFocusGrab {
                  windows: [powerPopup]
                  active: powerPopup.visible
                  onCleared: root.powerScreen = ""
                }

                Rectangle {
                  anchors.fill: parent
                  color: root.bg
                  border.color: root.bgAlt
                  border.width: 1
                  radius: 6
                  focus: true
                  Keys.onPressed: function (event) { powerPopup.handleKey(event) }

                  ColumnLayout {
                    id: powerCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 6

                    // Cabecera: título y tiempo encendido
                    RowLayout {
                      Layout.fillWidth: true
                      BarText {
                        text: "System"
                        font.bold: true
                        Layout.fillWidth: true
                      }
                      BarText {
                        text: root.uptime
                        color: root.muted
                      }
                    }

                    Rectangle {
                      Layout.fillWidth: true
                      implicitHeight: 1
                      color: root.bgAlt
                    }

                    Repeater {
                      model: powerPopup.actions

                      Rectangle {
                        id: powerRow
                        required property var modelData
                        required property int index
                        readonly property bool isArmed: powerPopup.armed === index

                        Layout.fillWidth: true
                        implicitHeight: 26
                        radius: 4
                        color: powerPopup.selected === index ? root.bgAlt : "transparent"

                        RowLayout {
                          anchors.fill: parent
                          anchors.leftMargin: 6
                          anchors.rightMargin: 6
                          spacing: 8

                          BarText {
                            Layout.preferredWidth: 14
                            horizontalAlignment: Text.AlignHCenter
                            text: powerRow.modelData.icon
                          }
                          BarText {
                            Layout.fillWidth: true
                            text: powerRow.modelData.label
                            font.bold: powerRow.isArmed
                          }
                          BarText {
                            visible: powerRow.isArmed
                            text: "sure?"
                            color: root.fgDim
                          }
                        }

                        MouseArea {
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onEntered: if (powerPopup.selected !== powerRow.index) { powerPopup.selected = powerRow.index; powerPopup.armed = -1 }
                          onClicked: powerPopup.activate(powerRow.index)
                        }
                      }
                    }
                  }
                }
              }
            }
          }

          // Capa transparente a pantalla completa mientras hay un menú abierto:
          // cualquier clic fuera del menú lo cierra (los menús quedan por encima).
          function closePopups() {
            btPopup.visible = false
            volPopup.visible = false
            wifiPopup.visible = false
            if (bar.powerOpen) root.powerScreen = ""
          }

          PanelWindow {
            screen: bar.screen
            visible: btPopup.visible || wifiPopup.visible || volPopup.visible || bar.powerOpen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "quickshell-dismiss"

            MouseArea {
              anchors.fill: parent
              acceptedButtons: Qt.AllButtons
              onPressed: bar.closePopups()
            }
          }

          // Línea fina de separación bajo la barra
          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: root.bgAlt
          }
        }
      }
    }
  '';
}

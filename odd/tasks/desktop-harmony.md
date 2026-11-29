# desktop-harmony — rendimiento y paleta armoniosa del entorno

Objetivo: aligerar picom/bspwm en la VM, hacer visible el blur de kitty sin sacrificar
rendimiento y unificar los estados seleccionado/hover con un fondo claramente más claro
y texto oscuro en toda la interfaz, sin colores chillones ni opacos.

## Specs

S1 — rendimiento: el usuario reporta "le siento algo lento" de bspwm, picom y el resto.
- `picom.conf`: `no-fading-openclose = true` (sin animación al abrir/cerrar ventanas).
- Sombras más livianas: `shadow-radius = 6`, `shadow-opacity = 0.4`, offsets `-4`.
- Blur más barato: `blur-method = "dual_kawase"` intacto, `blur-size = 4`, `blur-strength = 2`.
- Invariantes del contrato S4 de `tests/kvm-port-verify.sh`: sigue habiendo UNA sola línea
  `backend = "glx";`, UNA `blur-background = true;`, UNA `blur-method = "dual_kawase";`,
  `blur-background-frame = false;` y `blur-background-fixed = false;` (formato exacto para
  el sed de `configurarPicom`).

S2 — blur en kitty: "el blur ponlo blur sin sacrificar rendimiento en la kitty"
- `kitty/kitty.conf`: `background_opacity 0.85` (antes `0.95`) para que el blur de picom
  sea visible detrás de la terminal.
- El blur solo corre tras ventanas translúcidas: `inactive-opacity = 1.0`,
  `active-opacity = 1.0` y el `blur-exclude` de Polybar se mantienen, así el costo queda
  acotado al área de kitty.
- El contrato 3D/sin 3D de `configurarPicom` no cambia: sin aceleración el blur sigue off.

S3 — paleta sin extremos: "no busquemos ni colores muy claros y chillones ni muy opacos"
- ANSI en `kitty/color.ini` y `polybar/colors.ini`: `color4 #4fbfff` → `#39bae6` (mismo
  azul de rofi/polybar/p10k, azul unificado) y `color15 #ffffff` → `#fcf8ec` (blanco
  cálido, sin blanco puro).
- p10k: `POWERLEVEL9K_DIR_FOREGROUND=254` → `0` (texto oscuro sobre el chip `#39bae6`,
  antes blanco sobre cian con poco contraste).

S4 — pestañas de kitty: "los dos son oscuros ... sus letras tambien son oscuras ...
utiliemos un color muchos mas claro que indique que estamos en ella"
- `kitty/kitty.conf`: `active_tab_background #3388ff` + `active_tab_foreground #0d1017`
  (mucho más claro que el fondo, texto oscuro legible); `inactive_tab_background #161a24`
  + `inactive_tab_foreground #c7c7c7` (letras ya no oscuras sobre fondo oscuro).

S5 — selección/hover en rofi: fondo claramente más claro + texto oscuro en todos los temas.
- `config/colors.rasi`: nuevo color `SELB: #3388ffff;` (estado seleccionado/hover).
- `config/launcher.rasi` y `config/powermenu.rasi`: `element selected` y el hover
  (`element normal.active` / `element.active`) usan `@SELB` con texto oscuro `@SEL`
  (antes: cian `@BGA` con texto blanco `@FG`, bajo contraste). Mismo tratamiento en
  `config/runner.rasi` y `config/screenshot.rasi`.
- `themes/ayu-dark.rasi`: `selected-col: #3388ff`, `element selected` con texto oscuro
  `@bg-col` (antes `#1b1f29` + texto rojo `@fg-col2`) y se agrega estado hover
  `element normal.active` con `@selected-col`.

S6 — polybar: tres niveles visibles en el módulo bspwm y reloj legible.
- `label-focused`: `label-focused-background = #3388ff`, `label-focused-foreground = #0d1017`.
- `label-occupied-foreground = #c7c7c7` (antes `#5a6673`); `label-empty` sigue `#5a6673`.
- Módulo `time`: color por defecto `#c7c7c7` (antes `#5a6673`).

S7 — verificación: `bash tests/kvm-port-verify.sh` en verde. El pin
`background_opacity` del bloque `extras` pasa de `0.95` a `0.85` (contrato actualizado
por S2). S5 paleta: ningún color fuera de `AYU_PALETTE`.

S8 — administrador de red con GUI: "integra en la instalación de las dependencias algun
administrador de red que me permita conectar un dispositivo interno y controlar o manejar
como conectarme a lred sin necesidad de la consola"
- `postInstall.sh`: `networkmanager network-manager-applet` en la transacción pacman
  oficial (repositorios, `--noconfirm --needed`), con comentario explicativo.
- `postInstall.sh`: habilitar `NetworkManager.service` solo si NO hay otro gestor de red
  activo (dhcpcd / systemd-networkd / connman) para no romper la red actual de la VM.
- `configs/bspwm/bspwmrc`: autostart de `nm-applet` con guard `pgrep` (bandeja de polybar),
  para gestionar redes desde la GUI sin consola.
- `README.md`: documentar el paquete y el servicio nuevo.
- `tests/kvm-port-verify.sh`: bloque nuevo que verifica los tres anclajes (pacman, guard de
  servicio, autostart) + presencia en README.

S9 — aplicativo de gestión de red: "ya para la red tambien algum aplicativo que me
permita gestios agreguemos porque network-manager-applet no me permite detectar redes
ingresar contraseñas y mas."
- Se agrega `networkmanager-dmenu` (repo oficial `extra`, AUR no hace falta): menú en
  rofi para escanear redes WiFi, ingresar contraseñas, activar/desactivar WiFi,
  reescanear, ver contraseña/QR y lanzar `nm-connection-editor`.
- `postInstall.sh`: `networkmanager-dmenu` en la transacción pacman oficial.
- `configs/networkmanager-dmenu/config.ini`: `dmenu_command = rofi -dmenu` (mismo tema
  ayu-dark del entorno), `terminal = kitty`, editor `nm-connection-editor`; solo colores
  de la paleta (el test S5 escanea `*.ini`). Copia a `~/.config` en `configuracionEntorno`.
- `configs/sxhkd/sxhkdrc`: atajo `super + w` → `networkmanager_dmenu` (sin consola).
- `README.md`: documentar el programa, el atajo y la nota de hardware (sin adaptador
  inalámbrico en la VM no hay redes WiFi que detectar; virtio-net es cable).
- `tests/kvm-port-verify.sh`: bloque T10 (pacman, atajo, config, copia, README).

## Tasks

- T1 · S1 · inline · configs/picom/picom.conf
- T2 · S2-S4 · inline · configs/kitty/kitty.conf, configs/kitty/color.ini
- T3 · S3, S6 · inline · configs/polybar/colors.ini, configs/polybar/modules.ini
- T4 · S5 · inline · configs/rofi/config/colors.rasi, launcher.rasi, powermenu.rasi,
  configs/rofi/themes/ayu-dark.rasi
- T5 · S3 · inline · configs/files/.p10k.zsh, configs/files_root/.p10k.zsh
- T6 · S7 · inline · tests/kvm-port-verify.sh + suite completa
- T7 · S8 · inline · postInstall.sh (pacman + enable NetworkManager),
  configs/bspwm/bspwmrc (nm-applet), README.md
- T8 · S8 · inline · tests/kvm-port-verify.sh (bloque red GUI)
- T9 · commits por unidad en rama feature/desktop-harmony
- T10 · S9 · inline · postInstall.sh, configs/networkmanager-dmenu/config.ini,
  configs/sxhkd/sxhkdrc, README.md, tests/kvm-port-verify.sh

## Log

L1 — petición original (color de selección):
"el color #3388ff40 es invalido y el color para seleccionar no puede ser igual que se
utiliza para las letras porque se pierda o si seleccionamos vamos con un color que no
desaparezca las letras."
(aplicado: `selection_background #3388ff`, `selection_foreground #0d1017`)

L2 — "vamos ahora con la configuración de bspwm y de picom y todo lo demas porque le
siento algo lento ademas los colores en la terminal no estan combinando correctamente o
d eforma armonica en lo que es la terminal no busquemos ni colores muy claros y chillones
ni muy opacos como vemos en la image vamos a corregir eso y lo mismo en todo el sistema
me gusta la paleta de colores pero no los colores completamente neo y chillones y en caso
de las combinaciones en la imagen enla parte baja los dos son oscuros o bueno uno algo
menos oscuro pero sus letras tambien son oscuras si no estamos porque son pestañas en una
pestaña esta bien pero si nos ponemos sobre esa pues utiliemos un color muchos mas claro
que indique que estamos en ella vamos con estos cambios."

L3 — "algo que tambien me falto el blur ponlo blur sin sacrificar rendimiento en la kitty"

L4 — "tambien integra en la instalación de las dependencias algun administrador de red
que me permita conectar un dispositivo interno y controlar o manejar como conectarme a
lred sin necesidad de la consola."

Evidencia: `bash tests/kvm-port-verify.sh` → ALL CHECKS PASSED (incluye T8 red GUI y
T9 contraste de pestañas).

Commits (rama `arch`): `8044257` docs(odd) · `b8b5f45` feat(red) ·
`0844ed9` feat(escritorio) + tests. Los tres árboles verificados GREEN con la suite.
Frontera de slice: `8044257..0844ed9`; `arch` acumula ~27 commits / ~3088 líneas desde
`origin/main` (slice pasado de las ~400 líneas): la forma de publicación (push/PR) queda
decisión del usuario.

L5 — "ya para la red tambien algum aplicativo que me permita gestios agreguemos porque
network-manager-applet no me permite detectar redes ingresar contraseñas y mas."

Evidencia T10: implementado por gentle-ai-worker (super + w verificado libre), suite
`bash tests/kvm-port-verify.sh` → `ALL CHECKS PASSED` (21 ok, incluye T10), verificado
también por el padre. Commit `82a9fb2`. Frontera de slice actualizada: `8044257..82a9fb2`.

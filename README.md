# Entorno — Arch Linux como guest en VMware

Configuración completa del entorno de trabajo (bspwm + polybar + picom + kitty + rofi + zsh)
para una máquina virtual **Arch Linux** bajo **VMware** (Workstation/Player, típicamente con
host Windows), optimizada para rendimiento gráfico y de escritorio.

## Requisitos

- VM Arch Linux con acceso a red y usuario con sudo.
- VMware con **3D acceleration** habilitado (*Edit virtual machine settings > Hardware >
  Display > Accelerate 3D graphics*) y `open-vm-tools` instalado en el guest.
- VMware Tools de guest: `open-vm-tools` (paquete de Arch), que este instalador configura.

## Uso

```bash
./postInstall.sh
```

El script es interactivo y consta de dos pasos:

1. **Instalar dependencias** — pacman (repos oficiales), BlackArch (opcional), yay y AUR.
2. **Configurar el entorno** — copia `configs/` a `~/.config`, fuentes, temas, shells y servicios.

El script es **idempotente**: cada paso detecta lo ya instalado o copiado y lo omite.
La instalación de paquetes corre **paquete por paquete**: si alguno falla se avisa y
se continúa, y SDDM solo se habilita si `bspwm` quedó instalado (nunca se deja una
pantalla de login sin sesión gráfica).

## Integración VMware (`open-vm-tools`)

- `open-vm-tools`: integración con el host (hora, apagado, estado) vía `vmtoolsd.service`;
  `vmware-vmblock-fuse` aporta arrastre y soltar archivos (drag & drop).
- Servicios habilitados por el instalador: `vmtoolsd.service`,
  `vmware-vmblock-fuse.service` y `NetworkManager.service` (este último solo si no hay otro
  gestor de red activo, para no cortar la red de la VM). Las unidades de open-vm-tools
  **sí traen `[Install]`**: no hace falta ningún drop-in.
- Portapapeles y resolución adaptativa: `vmware-user` se lanza desde la sesión X mediante
  `/etc/xdg/autostart/vmware-user.desktop`. Si el paquete no dejó ese archivo, el instalador
  lo copia desde `/etc/vmware-tools/vmware-user.desktop`; además, `configs/bspwm/bspwmrc`
  asegura `vmware-user` en cada arranque de bspwm (sin duplicarlo si ya corre).
- `gtkmm3` (en el lote de yay) es requisito conocido de portapapeles/arrastre: sin él
  fallan en silencio (FS#43159).
- Sincronización de hora con el host: `vmware-toolbox-cmd timesync enable` (el instalador la
  activa después de levantar `vmtoolsd`).
- Carpetas compartidas (opcional, fuera del instalador): habilitarlas en
  *VM Settings > Options > Shared Folders* y montar con
  `vmhgfs-fuse .host:/ /mnt/hgfs -o allow_other` (requiere `user_allow_other` en
  `/etc/fuse.conf`).
- `network-manager-applet` aporta `nm-applet`, que arranca con bspwm y aparece en la bandeja
  de polybar para conectar y gestionar la red sin consola. Si la VM solo tiene adaptador
  cableado (`vmxnet3`/`e1000`) no habrá redes WiFi que detectar.
- `networkmanager-dmenu` (repo oficial `extra`): abre un menú rofi para escanear redes WiFi,
  ingresar contraseñas, activar/desactivar WiFi, reescanear, ver la contraseña/QR actual y
  lanzar `nm-connection-editor`; atajo `super + w`.

### Módulos de kernel para 3D / autofit

El driver `vmwgfx` (3D y modos del guest) lo carga udev automáticamente en arranque. Si el
autofit de resolución o la 3D no funcionan, verificar con `lsmod | grep vmwgfx` y, si falta,
agregarlo a `MODULES` en `/etc/mkinitcpio.conf`:

```bash
MODULES=(... vmwgfx)
sudo mkinitcpio -P
```

## Picom: auto-detección del backend

`configurarPicom()` (en `postInstall.sh`) detecta la capacidad 3D del guest con `glxinfo`:

| Capacidad del guest                            | backend   | blur          |
| ---------------------------------------------- | --------- | ------------- |
| 3D acelerada (vmwgfx / SVGA3D, "3D graphics")  | `glx`     | `dual_kawase` |
| Sin 3D (llvmpipe, renderizado por software)    | `xrender` | off           |

La detección necesita `glxinfo` y `DISPLAY`: desde una **TTY** (sin `DISPLAY`)
`glxinfo` no puede responder, se conserva el fallback `xrender` (el script lo avisa)
y para obtener blur hay que correr la configuración bajo X.

> **Nota de rendimiento:** la ArchWiki advierte que con *3D acceleration* habilitada
> Xorg puede ir **más lento** que con renderizado por software en algunos casos. Si el
> escritorio se siente lento con `glx`, probar a desmarcar *Accelerate 3D graphics* en
> la VM: la auto-detección de picom elegirá `xrender` sola.

## Adiciones del entorno (audio, docker, tema Qt)

- **Audio (PipeWire)**: el guest no tiene servidor de audio propio; la transacción
  pacman incluye `pipewire pipewire-pulse wireplumber`, y el powermenu ya no llama a
  `mpc -q pause` ni `amixer set Master mute` (no hay mpd ni tarjeta de sonido).
- **Grupo docker**: el instalador ejecuta `sudo usermod -aG docker "$USER"` solo si
  el usuario aún no está en el grupo, para que `docker ps` no dé `permission denied`.
- **Tema Qt**: `/etc/environment` fija `QT_STYLE_OVERRIDE=kvantum` y
  `QT_QPA_PLATFORMTHEME=gtk3`; para cubrirlos el instalador instala `kvantum` y el
  plugin `qt5gtk3-git` por el bucle tolerantefallos de yay (nombres verificados
  contra las APIs de Arch; confirmar el resultado en la VM).

## Paleta de colores — ayu dark

Todo el entorno usa **una sola paleta**, [ayu dark](https://github.com/ayu-theme/vscode-ayu),
aplicada en el mismo orden de gris y los mismos acentos en cada componente:

| Componente | Archivo(s) |
| --- | --- |
| Barra (polybar) | `configs/polybar/colors.ini`, `configs/polybar/modules.ini` |
| Terminal (kitty) | `configs/kitty/color.ini`, `configs/kitty/kitty.conf` |
| Menús (rofi) | `configs/rofi/config/colors.rasi`, `configs/rofi/themes/ayu-dark.rasi` |
| Prompt (powerlevel10k) | `configs/files/.p10k.zsh`, `configs/files_root/.p10k.zsh` |
| Scripts de polybar | `configs/bspwm/scripts/*.sh` |

Cada herramienta define sus colores en su propio formato, así que la paleta se replica
por archivo; el test `S5` de `tests/vmware-port-verify.sh` falla si aparece en `configs/`
cualquier literal de color fuera de esa paleta.

## Verificación

```bash
./tests/vmware-port-verify.sh
```

Cheques estructurales: sintaxis de los scripts, stack guest VMware (open-vm-tools +
autostart de `vmware-user`), ausencia de restos de otros hipervisores, contrato de
auto-detección de picom (round-trip del `sed`), encoding UTF-8, paleta ayu dark única en
gate de SDDM, pasos de red protegidos, servicios `vmtoolsd`/`vmware-vmblock-fuse`, grupo
docker, PipeWire,
dunst en bspwmrc, migración de polybar a 3.7 y documentación.

## Dependencias externas

- **Burp Suite Professional**: el atajo `super + shift + b` de `configs/sxhkd/sxhkdrc`
  lanza `/opt/Burpsuite-Professional/burpsuitepro`, binario **que este repo no
  instala** (el instalador solo instala la versión Community vía BlackArch). El
  atajo se mantiene asumiendo la instalación manual de la versión Pro en `/opt`.

## Estructura

- `postInstall.sh` — instalador idempotente.
- `configs/` — configuraciones del entorno (bspwm, picom, polybar, kitty, rofi, zsh).
- `tests/vmware-port-verify.sh` — suite de regresión estructural.

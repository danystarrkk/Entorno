# Entorno — Arch Linux como guest en KVM-QEMU

Configuración completa del entorno de trabajo (bspwm + polybar + picom + kitty + rofi + zsh)
para una máquina virtual **Arch Linux** bajo **KVM-QEMU**, optimizada para rendimiento
gráfico y de escritorio.

## Requisitos

- VM Arch Linux con acceso a red y usuario con sudo.
- Hipervisor KVM-QEMU con canal SPICE recomendado (virtio / virgl para 3D).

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

## Integración KVM-QEMU

- `qemu-guest-agent`: integración con el host (hora, apagado, estado).
- `spice-vdagent`: portapapeles compartido y resolución adaptativa (SPICE).
- Servicios habilitados por el instalador: `qemu-guest-agent.service`, `spice-vdagentd.service` y `NetworkManager.service` (este último solo si no hay otro gestor de red activo, para no cortar la red de la VM). El paquete `network-manager-applet` aporta `nm-applet`, que arranca con bspwm y aparece en la bandeja de polybar para conectar y gestionar la red sin consola.
- `networkmanager-dmenu` (repo oficial `extra`): abre un menú rofi para escanear redes WiFi, ingresar contraseñas, activar/desactivar WiFi, reescanear, ver la contraseña/QR actual y lanzar `nm-connection-editor`; atajo `super + w`. Nota: si la VM no tiene adaptador inalámbrico (virtio-net es cableado) no habrá redes WiFi que detectar.

### Realidad del drop-in de `spice-vdagentd`

La unidad `spice-vdagentd.service` que trae Arch **no incluye sección `[Install]`**,
así que `systemctl enable spice-vdagentd.service` falla siempre (el instalador
antiguamente silenciaba ese error con `|| echo`): sin el servicio habilitado **no hay
portapapeles compartido ni resolución adaptativa**. Por eso el instalador crea primero
un drop-in systemd y recién entonces habilita e inicia el servicio:

```bash
sudo mkdir -p /etc/systemd/system/spice-vdagentd.service.d
printf '[Install]\nWantedBy=multi-user.target\n' | sudo tee /etc/systemd/system/spice-vdagentd.service.d/install.conf
sudo systemctl daemon-reload
sudo systemctl enable --now spice-vdagentd.service
```

Sin ese drop-in, el servicio queda deshabilitado en cada arranque del guest.

- `configs/bspwm/bspwmrc` reinicia `spice-vdagent` en cada arranque de bspwm.

## Picom: auto-detección del backend

`configurarPicom()` (en `postInstall.sh`) detecta la capacidad 3D del guest con `glxinfo`:

| Capacidad del guest              | backend   | blur          |
| -------------------------------- | --------- | ------------- |
| 3D acelerada (virtio-gl / virgl) | `glx`     | `dual_kawase` |
| Sin 3D (renderizado por software)| `xrender` | off           |

La detección necesita `glxinfo` y `DISPLAY`: desde una **TTY** (sin `DISPLAY`)
`glxinfo` no puede responder, se conserva el fallback `xrender` (el script lo avisa)
y para obtener blur con virtio-gl hay que correr la configuración bajo X.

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
por archivo; el test `S5` de `tests/kvm-port-verify.sh` falla si aparece en `configs/`
cualquier literal de color fuera de esa paleta.

## Verificación

```bash
./tests/kvm-port-verify.sh
```

Cheques estructurales: sintaxis de los scripts, stack guest KVM-QEMU, ausencia de restos
de otros hipervisores, contrato de auto-detección de picom (round-trip del `sed`),
encoding UTF-8, paleta ayu dark única en todo `configs/`, lote yay paquete-paquete con
gate de SDDM, pasos de red protegidos, drop-in `spice-vdagentd`, grupo docker, PipeWire,
dunst en bspwmrc, migración de polybar a 3.7 y documentación.

## Dependencias externas

- **Burp Suite Professional**: el atajo `super + shift + b` de `configs/sxhkd/sxhkdrc`
  lanza `/opt/Burpsuite-Professional/burpsuitepro`, binario **que este repo no
  instala** (el instalador solo instala la versión Community vía BlackArch). El
  atajo se mantiene asumiendo la instalación manual de la versión Pro en `/opt`.

## Estructura

- `postInstall.sh` — instalador idempotente.
- `configs/` — configuraciones del entorno (bspwm, picom, polybar, kitty, rofi, zsh).
- `tests/kvm-port-verify.sh` — suite de regresión estructural.

# Entorno — Arch Linux como guest en KVM-QEMU

Configuración completa del entorno de trabajo (bspwm + polybar + picom + kitty + rofi + zsh)
para una máquina virtual **Arch Linux** bajo **KVM-QEMU**, optimizada para rendimiento
gráfico y de escritorio.

## Requisitos

- VM Arch Linux con acceso a red y usuario con sudo.
- Hipervisor KVM-QEMU con dispositivos **VirtIO** (video `virtio-vga` / `virtio-vga-gl` con virgl para 3D, entrada VirtIO) y canal **SPICE**.

## Uso

```bash
./postInstall.sh
```

El script es interactivo y consta de dos pasos:

1. **Instalar dependencias** — pacman (repos oficiales + `[multilib]` + base hacking HTB/THM: `openvpn`, `nmap`, `rlwrap`, `socat`, `sqlmap`, `nikto`, `john`, `hydra`, `hashcat`, `metasploit`, `impacket`, `exploitdb`, etc.), repositorio **BlackArch** (descarga y verificación SHA-256 de `strap.sh`, `whatweb`, `ffuf`, `burpsuite`, `seclists`, `netexec`, `evil-winrm`), yay y AUR (`arc-gtk-theme`, `i3lock-fancy-git`, `chisel-bin`).
2. **Configurar el entorno** — copia `configs/` a `~/.config`, fuentes, temas, shells y servicios.

El script es **idempotente**: cada paso detecta lo ya instalado o copiado y lo omite.

## Integración KVM-QEMU (SPICE + VirtIO)

- `qemu-guest-agent`: integración con el host (hora, apagado, estado).
- `spice-vdagent`: portapapeles compartido y resolución adaptativa (SPICE).
- `mesa` + `mesa-utils` + `xorg-server` + `xf86-input-libinput`: soporte VirtIO-GPU (`virtio-gl` / `virgl` + modesetting) y entrada VirtIO.
- Drop-in systemd `/etc/systemd/system/spice-vdagentd.service.d/install.conf` (necesario en Arch porque la unidad del paquete no incluye `[Install]`), seguido de `daemon-reload` y `enable --now` para `qemu-guest-agent.service` y `spice-vdagentd.service`.
- `configs/bspwm/bspwmrc` reinicia `spice-vdagent` en cada arranque de bspwm.

## Picom: auto-detección del backend

`configurarPicom()` (en `postInstall.sh`) detecta la capacidad 3D del guest con `glxinfo`:

| Capacidad del guest              | backend   | blur          |
| -------------------------------- | --------- | ------------- |
| 3D acelerada (virtio-gl / virgl) | `glx`     | `dual_kawase` |
| Sin 3D (renderizado por software)| `xrender` | off           |

## Optimización recomendada en el host (QEMU / libvirt)

Para máxima fluidez del guest Arch con `bspwm` + `picom`:

- **Video**: modelo `virtio` con `accel3d='yes'` (`virtio-vga-gl`).
- **Display SPICE**: `<gl enable='yes'/>` y `<image compression='off'/>` (evita compresión CPU innecesaria en local).
- **Entrada**: dispositivos VirtIO (`virtio-tablet-pci` / `virtio-keyboard-pci`) + canal SPICE activo para `spice-vdagent`.

## Verificación

```bash
./tests/kvm-port-verify.sh
```

Cheques estructurales: sintaxis de los scripts, stack guest KVM-QEMU, ausencia de restos
de otros hipervisores, contrato de auto-detección de picom (round-trip del `sed`) y
encoding UTF-8.

## Estructura

- `postInstall.sh` — instalador idempotente.
- `configs/` — configuraciones del entorno (bspwm, picom, polybar, kitty, rofi, zsh).
- `tests/kvm-port-verify.sh` — suite de regresión estructural.

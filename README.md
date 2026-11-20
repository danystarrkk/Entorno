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

## Integración KVM-QEMU

- `qemu-guest-agent`: integración con el host (hora, apagado, estado).
- `spice-vdagent`: portapapeles compartido y resolución adaptativa (SPICE).
- Servicios habilitados por el instalador: `qemu-guest-agent.service` y `spice-vdagentd.service`.
- `configs/bspwm/bspwmrc` reinicia `spice-vdagent` en cada arranque de bspwm.

## Picom: auto-detección del backend

`configurarPicom()` (en `postInstall.sh`) detecta la capacidad 3D del guest con `glxinfo`:

| Capacidad del guest              | backend   | blur          |
| -------------------------------- | --------- | ------------- |
| 3D acelerada (virtio-gl / virgl) | `glx`     | `dual_kawase` |
| Sin 3D (renderizado por software)| `xrender` | off           |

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

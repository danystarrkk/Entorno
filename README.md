# RigForce

Instalador modular e idempotente para entornos de pentesting y escritorio (`bspwm` + `polybar` + `picom` + `kitty` + `rofi` + `zsh`) sobre **Arch Linux**, **Kali Linux** y contenedores **KaliGhost**, con soporte para **KVM/QEMU**, **VMware**, **VirtualBox** y **bare-metal** desde una única rama principal.

## Inicio rápido

```bash
# Modo interactivo (detecta distro e hipervisor automáticamente)
./rigforce.sh

# Simulación sin modificar el sistema
./rigforce.sh --distro arch --hypervisor kvm --dry-run

# Ejecución no interactiva
./rigforce.sh --distro kali --hypervisor vmware --yes
```

## Arquitectura modular

| Ruta | Responsabilidad |
| :--- | :--- |
| `rigforce.sh` | Entrypoint principal: parseo CLI, detección automática, selector interactivo y orquestación (`distro` → `hypervisor` → `shell`). |
| `lib/common.sh` | Helpers con `set -euo pipefail`: logging, `--dry-run`, `require_non_root`, `make_tmpdir` con limpieza `EXIT`, `install_dir_clean`, `ensure_root_config`, fuentes Nerd Fonts y `zsh-sudo` atómico. |
| `lib/ui.sh` | Banner ASCII de RigForce y selector interactivo `ui_select` con cursores (fallback numerado fuera de TTY). |
| `lib/detect.sh` | Autodetección de distro/entorno (`arch`, `kali`, `kalighost`) e hipervisor (`kvm`, `vmware`, `virtualbox`, `bare`). |
| `distros/` | Módulos por perfil (`arch.sh`, `kali.sh`, `kalighost.sh`), cada uno con `distro_install_base` y `distro_configure_shell`. |
| `hypervisors/` | Módulos de guest additions y ajustes gráficos (`kvm.sh`, `vmware.sh`, `virtualbox.sh`, `bare.sh`) vía `hypervisor_setup`. |
| `configs/` | Configuraciones de escritorio (`bspwm`, `sxhkd`, `polybar`, `picom`, `kitty`, `rofi`, `wallpapers`), shell unificada (`configs/shell/{.zshrc,.p10k.zsh}`) y perfiles visuales de Kitty (`configs/profiles/{kali,kalighost}/kitty/`). |
| `tests/verify.sh` | Suite de validación: `bash -n`, `sh -n`, `zsh -n`, `shellcheck`, chequeos estructurales y matriz `--dry-run`. |

## Opciones CLI

| Flag | Descripción |
| :--- | :--- |
| `--distro <arch\|kali\|kalighost>` | Selecciona el perfil de distribución/entorno. |
| `--hypervisor <kvm\|vmware\|virtualbox\|bare>` | Selecciona el módulo de hipervisor o host físico. |
| `--dry-run` | Simula e imprime las operaciones sin alterar el sistema. |
| `-y`, `--yes` | Omite las confirmaciones interactivas. |
| `--allow-root` | Permite ejecución como `root` dentro de contenedores `kalighost` (equivale a `RIGFORCE_ALLOW_ROOT=1`). |
| `-h`, `--help` | Muestra la ayuda completa y variables de entorno soportadas. |

## Matriz de soporte

| Distro / Entorno | Stack instalado | Hipervisores soportados | Perfil visual preservado |
| :--- | :--- | :--- | :--- |
| `arch` | `pacman` + `[multilib]` + BlackArch (SHA-256) + `yay` (en temp dir) + escritorio `bspwm` | `kvm`, `vmware`, `virtualbox`, `bare` | Diseño exacto de `backup/arch` |
| `kali` | `apt-get` + escritorio `bspwm` + detección dinámica `batcat`/`bat` | `kvm`, `vmware`, `virtualbox`, `bare` | Diseño exacto de `backup/main` |
| `kalighost` | Perfil headless para contenedores (CLI + `zsh` unificado + `kitty` opcional, sin WM) | `bare` (y no-op seguro en otros) | Diseño exacto de `backup/docker` |

## Atajos principales actualizados

- `super + d`: lanzador `rofi -show drun`
- `super + shift + p`: menú de energía (`rofi/bin/powermenu`, separado de `super + p` que enfoca `@parent` en `bspwm`)
- `super + shift + b`: `burpsuite` (vía `$PATH`)
- `super + shift + s`: `flameshot gui`

## Verificación

```bash
./tests/verify.sh
```

Valida sintaxis (`bash -n`, `sh -n`, `zsh -n`), `shellcheck` en 0 errores/warnings sobre todos los scripts del repositorio, invariantes de configuración, pruebas unitarias de `lib/` y la matriz `--dry-run`.

## Respaldos heredados (`backup/*`)

Las puntas históricas previas a la consolidación en RigForce se conservan mediante tags anotados en Git:

- `backup/main`: versión anterior de Kali + VMware
- `backup/arch`: versión anterior de Arch + KVM-QEMU
- `backup/config-kvm`: port anterior de Kali + KVM-QEMU
- `backup/docker`: versión anterior headless para Docker

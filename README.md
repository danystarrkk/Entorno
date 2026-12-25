![RigForce Banner](assets/banner.jpeg)

# RigForce

![Bash](https://img.shields.io/badge/Shell-Bash-4EAA25?logo=gnubash&logoColor=white)
![ShellCheck](https://img.shields.io/badge/Lint-ShellCheck%200%20warnings-39BAE6?logo=gnu&logoColor=white)
![Idempotent](https://img.shields.io/badge/Design-Strict%20Idempotent-AAD94C)
![Distros](https://img.shields.io/badge/Distros-Arch%20%7C%20Kali%20%7C%20KaliGhost-FFB454)

**Framework modular e idempotente para provisionar entornos de pentesting y escritorio desde una única rama `main`.**

**RigForce** unifica la instalación y configuración de tu entorno de trabajo (`bspwm` + `polybar` + `picom` + `kitty` + `rofi` + `zsh` + herramientas ofensivas) para **Arch Linux**, **Kali Linux** y contenedores **KaliGhost**, adaptándose automáticamente al hipervisor o host físico (**KVM/QEMU**, **VMware**, **VirtualBox** o **bare-metal**) sin duplicar ramas ni sobrescribir configuraciones ya aplicadas.

## Características clave

- **Autodetección de entorno (`lib/detect.sh`)**: identifica automáticamente la distro/entorno (`arch`, `kali`, `kalighost`) y el hipervisor (`kvm`, `vmware`, `virtualbox`, `bare`) usando `systemd-detect-virt`, DMI sysfs y marcadores de contenedor.
- **Interfaz TUI + CLI no interactiva (`lib/ui.sh`)**: banner ASCII de la corona de **RigForce** fijado en la parte superior mediante región de scroll VT100 (con auto-limpieza de la zona inferior antes de hacer scroll), menú `ui_select` navegable con cursores (`↑`/`↓`, `j`/`k`) y degradación limpia fuera de TTY.
- **Idempotencia estricta (`lib/common.sh`)**: cada recurso pasa por helpers centralizados (`ensure_packages`, `ensure_service_enabled`, `ensure_user_in_group`, `ensure_file_synced`, `ensure_dir_synced`, `ensure_line_in_file`, `ensure_default_shell`). Si ya está aplicado, registra `[SKIP]` sin reescribir nada y entrega un resumen final (`applied` / `skipped`).
- **Modo `--dry-run` seguro**: ejecuta las verificaciones de solo lectura para mostrar exactamente qué se omitiría (`[SKIP]`) y qué se aplicaría (`[DRY-RUN]`), sin modificar el sistema ni pedir `sudo`.
- **Preservación visual exacta por perfil**: mantiene intactas las paletas, fuentes, opacidades y estilos originales de `arch` (`origin/arch`), `kali` (`origin/main`) y `kalighost` (`origin/docker`).

## Matriz de soporte

| Distro / Entorno | `kvm` | `vmware` | `virtualbox` | `bare` | Alcance |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **`arch`** | ✅ SPICE + VirtIO + drop-in systemd | ✅ `open-vm-tools` | ✅ `virtualbox-guest-utils` | ✅ No-op | `pacman` + `[multilib]` + BlackArch (SHA-256) + `yay` en temp dir + escritorio `bspwm` + shell unificada |
| **`kali`** | ✅ SPICE + VirtIO | ✅ `open-vm-tools-desktop` | ✅ `virtualbox-guest-x11` | ✅ No-op | `apt-get` + escritorio `bspwm` + detección dinámica `batcat`/`bat` + perfil visual Kali |
| **`kalighost`** | ➖ Auto `bare` (Docker) | ➖ Auto `bare` (Docker) | ➖ Auto `bare` (Docker) | ✅ Nativo | Contenedor Docker: `zsh` + `p10k` + `fzf` + `nvim` (`danystarrkk/nvim`) + `kitty` + `Orchis-Dark-Compact` / `Papirus-Dark` + stack GPU `/dev/dri` (omite únicamente capa WM y wallpapers) |

## Arquitectura del repositorio

```text
.
├── assets/
│   └── banner.jpeg            # Banner principal del proyecto
├── rigforce.sh                # Entrypoint ejecutable (TUI + CLI + orquestación)
├── lib/
│   ├── common.sh              # Logging, dry-run, make_tmpdir y helpers ensure_*
│   ├── detect.sh              # Detección de distro/contenedor e hipervisor
│   └── ui.sh                  # Banner fijo VT100 y selector ui_select con cursores
├── distros/
│   ├── arch.sh                # Módulo Arch Linux ([multilib], BlackArch, yay)
│   ├── kali.sh                # Módulo Kali Linux (apt-get, desktop)
│   └── kalighost.sh           # Módulo KaliGhost / Docker (headless)
├── hypervisors/
│   ├── kvm.sh                 # Guest additions SPICE/VirtIO + picom/polybar/bspwmrc
│   ├── vmware.sh              # open-vm-tools + integración gráfica
│   ├── virtualbox.sh          # Guest additions VirtualBox + integración gráfica
│   └── bare.sh                # No-op limpio para metal físico
├── configs/
│   ├── bspwm/                 # bspwmrc y scripts de estado (ethernet, vpn, target)
│   ├── kitty/                 # Perfil Kitty base (Arch)
│   ├── picom/                 # Compositor (auto-detección glx/xrender)
│   ├── polybar/               # Barra de estado, módulos y launch.sh con timeout
│   ├── profiles/              # Perfiles visuales exactos de Kitty (kali, kalighost)
│   ├── rofi/                  # Menús (powermenu, runner, launcher, screenshot) y tema
│   ├── shell/                 # .zshrc y .p10k.zsh unificados (usuario y root)
│   ├── sxhkd/                 # Atajos de teclado
│   └── wallpapers/            # Fondos de pantalla
└── tests/
    └── verify.sh              # Suite de verificación integral
```

## Uso y flags CLI

### Ejecución interactiva

```bash
./rigforce.sh
```

Detecta automáticamente la distro y el hipervisor, muestra el banner fijo y permite confirmar o elegir ambos perfiles con cursores.

### Opciones disponibles

| Flag | Descripción |
| :--- | :--- |
| `--distro <arch\|kali\|kalighost>` | Define el perfil de distro/entorno objetivo. |
| `--hypervisor <kvm\|vmware\|virtualbox\|bare>` | Define el módulo de hipervisor o host físico (se omite y fuerza `bare` en `kalighost`). |
| `--dry-run` | Simula la ejecución (corre checks de solo lectura y muestra `[SKIP]` / `[DRY-RUN]`). |
| `-y`, `--yes` | Omite la confirmación interactiva antes de aplicar cambios. |
| `--allow-root` | Permite correr como `root` dentro de contenedores `kalighost` (equivale a `RIGFORCE_ALLOW_ROOT=1`). |
| `-h`, `--help` | Muestra la ayuda completa y variables de entorno soportadas. |

### Ejemplos concretos

```bash
# Simulación segura antes de aplicar cambios (Arch + KVM)
./rigforce.sh --distro arch --hypervisor kvm --dry-run

# Instalación completa en Arch Linux sobre KVM/QEMU
./rigforce.sh --distro arch --hypervisor kvm --yes

# Instalación completa en Kali Linux sobre VMware
./rigforce.sh --distro kali --hypervisor vmware --yes

# Provisionamiento headless en contenedor KaliGhost (Docker como root; hypervisor=bare automático)
./rigforce.sh --distro kalighost --allow-root --yes
```

## Atajos clave y cambios funcionales importantes

| Atajo / Ajuste | Comportamiento actual | Motivo del cambio |
| :--- | :--- | :--- |
| `super + shift + p` | Abre `rofi/bin/powermenu` | Resuelve la colisión previa con `super + p` (`bspc node -f @parent`). |
| `super + p` | Enfoca el nodo padre (`bspc node -f @parent`) | Mantiene la navegación nativa de `bspwm` sin conflicto. |
| `super + shift + b` | Ejecuta `burpsuite` vía `$PATH` | Elimina la ruta hardcodeada a `/opt/Burpsuite-Professional/burpsuitepro`. |
| `powermenu` (Suspender) | Lanza `i3lock-fancy &` en segundo plano antes de `systemctl suspend` | Evita que el bloqueo impida suspender; se retiró la llamada a `mpc` no instalado. |
| `polybar` | `screenchange-reload = true`, 6 workspaces y reloj 24h (`%H:%M`) | Compatible con redimensionado dinámico SPICE y alineado con `bspwmrc`. |
| `vpn_status.sh` / `ethernet_status.sh` | Detección dinámica `tun*`/`wg*` y fallback sin ruta a `8.8.8.8` | Funciona con OpenVPN, WireGuard y redes de laboratorio aisladas. |

## Pruebas y verificación

```bash
./tests/verify.sh
```

La suite ejecuta automáticamente:
1. Validación de sintaxis (`bash -n`, `sh -n`, `zsh -n`) sobre todos los scripts de **RigForce** y `configs/`.
2. Análisis estático con `shellcheck` en **0 errores y 0 warnings**.
3. Chequeos estructurales y de preservación visual de perfiles.
4. Matriz CLI `--help` y `--dry-run` (`arch+kvm`, `kali+vmware`, `kalighost+bare`, `arch+virtualbox`).
5. Pruebas unitarias de `lib/common.sh`, `lib/detect.sh`, `lib/ui.sh` (banner fijo) e idempotencia estricta (mocks de `pacman`/`dpkg-query` y segunda pasada con `[SKIP]` y `0` reescrituras).

## Ramas históricas de referencia (`origin/*`)

Las puntas históricas previas a la consolidación modular de **RigForce** se conservan en las ramas remotas del repositorio:

| Rama remota | Referencia original |
| :--- | :--- |
| `origin/main` | Rama principal consolidada (previa a RigForce: Kali + VMware) |
| `origin/arch` | Punta histórica de Arch + KVM-QEMU |
| `origin/config-kvm` | Punta histórica de Kali + KVM-QEMU |
| `origin/docker` | Punta histórica para contenedor Docker / KaliGhost |

# VMware guest port — Arch en VMware (host Windows)

Port del repo de entorno de KVM-QEMU/SPICE a VMware como hipervisor del guest,
manteniendo el stack gráfico (bspwm + polybar + picom + kitty + rofi + zsh) y
buscando el mejor rendimiento posible dentro de la VM. Todo el alcance es guest
(el repo); el host Windows queda fuera de alcance.

## Specs

- **S1** — Stack de integración guest: `postInstall.sh` instala `open-vm-tools` y
  `xf86-input-libinput` en la transacción pacman (sin `qemu-guest-agent` ni
  `spice-vdagent`), habilita `vmtoolsd.service` y `vmware-vmblock-fuse.service`,
  asegura el autostart de sesión `/etc/xdg/autostart/vmware-user.desktop`
  (copiándolo de `/etc/vmware-tools/vmware-user.desktop` si falta) y activa la
  sincronización de hora con `vmware-toolbox-cmd timesync enable`.
- **S2** — `configs/bspwm/bspwmrc` ya no lanza `spice-vdagent`: lanza la
  integración X de VMware (`vmware-user`, con `vmware-user-suid-wrapper` como
  alternativa si existe) solo si no hay una instancia corriendo.
- **S3** — Sin restos KVM/QEMU/SPICE en `postInstall.sh`, `configs/` ni
  `README.md`: el test falla si aparece cualquiera de esos literales
  (inversión del chequeo viejo que exigía *ausencia* de VMware).
- **S4** — Contrato de auto-detección de picom conservado (round-trip del `sed`,
  matriz funcional con `glxinfo` falso, idempotencia): con 3D real del guest
  VMware (`SVGA3D`/`llvmpipe` como discriminador) → `glx` + blur; sin 3D →
  `xrender` sin blur. Los comentarios del configurador y de `picom.conf` hablan
  de VMware, no de virgl/virtio.
- **S5** — README reescrito para VMware: requisitos de la VM en el host (3D
  acceleration, autofit), integración `open-vm-tools` (portapapeles, arrastre,
  resolución adaptativa, hora), nota honesta de que la wiki de Arch advierte que
  con 3D acelerada Xorg a veces va más lento que con llvmpipe, y verificación con
  el nombre nuevo del test. Sin drop-in `spice-vdagentd`.
- **S6** — Suite renombrada a `tests/vmware-port-verify.sh` con assertions
  VMware (S1/S2/S5 del test actual reescritos) y `ALL CHECKS PASSED` en verde;
  el resto de bloques (S3 hardening, S4 picom, S5 paleta, S8-S11, T3, T8-T10)
  sigue pasando sin debilitarse.
- **S7** — Rendimiento guest: entrada por `xf86-input-libinput` (sin
  `xf86-input-vmmouse`), picom `glx` + blur cuando hay 3D, `timesync` activo y
  módulo `vmwgfx` documentado en README para autofit/3D. Nada de cambios de host.

## Tasks

| ID | Specs | Ruta | Commit |
| --- | --- | --- | --- |
| T1 | S1 | inline: `postInstall.sh` | 7ba15f0 |
| T2 | S2 | inline: `configs/bspwm/bspwmrc` | 7ba15f0 |
| T3 | S4, S7 | inline: `configs/picom/picom.conf` | 7ba15f0 |
| T4 | S5 | inline: `README.md` | 7ba15f0 |
| T5 | S3, S6 | inline: `tests/kvm-port-verify.sh` → `tests/vmware-port-verify.sh` | 7ba15f0 |
| T6 | S1-S7 | inline: `bash tests/vmware-port-verify.sh` en verde | 7ba15f0 |

## Log

- **L1** — "vamos adapta todo y configura para que este repo de entorno funcione ahora en una máquina virutal en windows dentro de vmware a un rendimiento brutal."
- **L2** — Decisión del usuario (ask): escenario = "Arch guest en VMware" (no
  Windows guest, no dual-hipervisor); alcance = "Solo guest (repo)" (sin guía de
  host). Evidencia: ArchWiki *VMware/Install Arch Linux as a guest* —
  `open-vm-tools` + `gtkmm3`, unidades `vmtoolsd.service` y
  `vmware-vmblock-fuse.service`, autostart `/etc/xdg/autostart/vmware-user.desktop`,
  `xf86-input-libinput` en vez de `vmmouse`, `xf86-video-vmware` retirado a AUR
  (modesetting + vmwgfx es el camino moderno), 3D habilitada en *VM Settings >
  Display* con la advertencia de que a veces llvmpipe es más rápido.
- **L3** — Evidencia T1-T6: `bash -n postInstall.sh`, `sh -n configs/bspwm/bspwmrc` OK;
  `bash tests/vmware-port-verify.sh` → `ALL CHECKS PASSED` (20 ok, incluye el nuevo
  bloque S2 vmware guest stack, S5 servicios open-vm-tools y el caso `SVGA3D` de S4b);
  prueba negativa: reintroducir un literal prohibido en README hace fallar la suite con
  `FAIL: restos de otros hipervisores presentes`; sin referencias al nombre viejo del test
  fuera de `odd/`. Commit 7ba15f0. Frontera de slice: 3269 líneas cambiadas en 32 commits
  sobre `origin/main` (incluye features previos); publicación queda para el usuario.
- **L4** — Verificación independiente (`gentle-ai-verify`) NO disponible: el arranque fue
  rechazado por el contrato del tool (requiere declaración `Risk: item N` en el handoff y
  prohíbe relanzar); verificación hecha inline en su lugar. `Risk: item 5 (instalador
  postInstall.sh)`.

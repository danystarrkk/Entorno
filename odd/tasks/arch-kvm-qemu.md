# arch-kvm-qemu — Rama `arch` (Arch Linux guest) optimizada para KVM-QEMU

Port del trabajo KVM-QEMU ya validado en `config-kvm` (Kali) a la rama `arch`, orientado a
Arch Linux (pacman/AUR), reemplazando por completo el stack VMware. Repositorio:
/home/stark/Documents/Entorno, rama `arch`.

## Specs

- **S1** — "estamos en la rama arch pero quiero que configures correctamente todo para que funcione de forma optima y correcta en kvme-qemu." → Todo el entorno de la rama `arch` (postInstall.sh + configs/) configurado para funcionar de forma óptima y correcta como guest Arch Linux bajo KVM-QEMU.
- **S2** — Pregunta: "¿El objetivo para la rama `arch` es reemplazar por completo el stack VMware por el stack KVM-QEMU (qemu-guest-agent + spice-vdagent, picom auto-detect), o querés conservar compatibilidad con ambos hipervisores?" → Respuesta del usuario: "Solo KVM-QEMU (recomendado)". Se elimina por completo el stack VMware (open-vm-tools, drivers xorg VMware, servicios) y se instala/activa el stack guest KVM-QEMU (qemu-guest-agent, spice-vdagent) con nombres de paquete Arch (pacman/AUR).
- **S3** — "de forma optima" → Rendimiento gráfico correcto según la capacidad 3D del guest: picom auto-detectado en el script (glx + dual_kawase con 3D acelerada; xrender + blur off sin 3D), precedente `config-kvm` fe55bea; integración SPICE (spice-vdagent) operativa.

## Tasks

- **T1** — postInstall.sh: stack guest KVM-QEMU en Arch + eliminación total de VMware + robustez heredada del port config-kvm (S1, S2, S3). Ruta: inline. Commit: f85c22a. [ALTO RIESGO: item 5 instalador]
- **T2** — configs/: port de los ajustes KVM-QEMU desde config-kvm (picom, bspwmrc SPICE, encoding UTF-8) (S1, S3). Ruta: inline. Commit: 06ba36a.
- **T3** — tests/ + docs: suite de regresión portable + README (S1-S3). Ruta: inline. Commits: 7ad0fd4 (README), 15b4f79 (tests).
- **T4** — Verificación independiente (gentle-ai-verify) por riesgo item 5 (S1-S3). Ruta: verifier. Resultado: **PASS S1-S5, 0 bloqueos**; gap menor cerrado en 275ef93. Residual: validez de paquetes/unidades sin `pacman` real — pendiente en la VM Arch.

## Log

- **L1** (usuario, verbatim): "estamos en la rama arch pero quiero que configures correctamente todo para que funcione de forma optima y correcta en kvme-qemu."
- **L2** (decisión de alcance, ask_user_question): usuario eligió "Solo KVM-QEMU (recomendado)" — reemplazo completo del stack VMware por el stack KVM-QEMU; sin compatibilidad dual.
- **L3** (implementación): test-first — RED observado (psmisc ausente, primer gate) → T1/T2 → GREEN (ALL CHECKS PASSED). Commits de la feature: f85c22a, 06ba36a, 7ad0fd4, 15b4f79 (~280 líneas de diff). psmisc agregado a pacman: killall lo usan bspwmrc y polybar/launch.sh y no viene en base (cerraba el riesgo residual de config-kvm). Slice boundary (harness): 1303 líneas autoreadas / 21 commits en `arch` desde origin/main — grueso histórico de la rama, no de esta feature.
- **L4** (verificación independiente, gentle-ai-verify): PASS S1-S5 sin bloqueos — suite en verde exit 0; `configurarPicom()` byte-idéntica a config-kvm y probada funcionalmente con 5 escenarios de glxinfo simulado + idempotencia; cero referencias al hipervisor anterior en postInstall.sh/configs/README.md; 14/14 guardas idempotentes intactas. Único gap (`sh -n` de bspwmrc + matriz funcional durable) cerrado en 275ef93. Residual pendiente (verificador sin pacman/red): validez en Arch de qemu-guest-agent, spice-vdagent, psmisc y las unidades qemu-guest-agent.service / spice-vdagentd.service — cerrable en la VM Arch con `pacman -Si qemu-guest-agent spice-vdagent psmisc` y `pacman -Fl qemu-guest-agent spice-vdagent`, o al correr postInstall.sh. Incidente: se borró el TMPDIR de la sesión (/tmp/gpEg1DEL) al limpiar el scratch del verificador — mktemp falló transitoriamente; directorio restaurado, sin efectos sobre el repo. Slice boundary final (harness): 1334 líneas / 22 commits desde origin/main.

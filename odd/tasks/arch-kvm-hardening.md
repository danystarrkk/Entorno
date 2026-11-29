# arch-kvm-hardening — endurecer instalador y configs para que el guest Arch KVM-QEMU quede funcional

Rama `arch` de `/home/stark/Documents/Entorno`. Target: guest **Arch Linux** bajo KVM-QEMU,
ejecutado a posteriori con `./postInstall.sh` dentro de la VM. El host real es Fedora y no
tiene relación con esta config: nada se valida contra el host.

## Specs

- **S1** — "listo una cosa mas analiza las configuraciones optimiza y deja todo para que quede correctamente funcional para que el entorno se configure en kvm-qemu" → Analizar, optimizar y dejar correctamente funcional el entorno para que se configure en KVM-QEMU. Alcance elegido por el usuario en `ask_user_question`: **"Arreglar + limpiar + endurecer"**.
- **S2** — "espera y te detengo para una aclaracion este script y su config es en un arch linux es algo que se ejecutar a posterior yo estoy en mi host en mi fedora así que no te confundas eso se ejecutara y sus configuraciones llegaran a una maquina virtual con arch nada tiene que ver con mi pc host esa config para que no lo confundas." → El repo es un instalador + configs de Arch Linux que se ejecuta después, dentro de una VM; el host es Fedora y no tiene relación. No validar nada contra el host: sin `pacman`, `polybar`, `systemctl` de Arch ni unidades disponibles acá. Lo funcional queda con residual a confirmar en la VM.
- **S3** — P0 (auditoría): el lote grande de `yay -S` en `postInstall.sh` es todo-o-nada pero su falla solo hace `echo`, mientras `systemctl enable sddm.service` y el `bspwm.desktop` se escriben igual → sesión gráfica imposible si falla. Debe pasar a instalación paquete-por-paquete como el bucle AUR, y SDDM solo se habilita si `bspwm` quedó instalado.
- **S4** — P0 (auditoría): `postInstall.sh` tiene `set -Eeuo pipefail` y pasos de red sin proteger (clonación de yay, `makepkg -si`, wget/unzip de fuentes, `~/.fzf/install`, y `xdg-user-dirs-update` si se rechaza el paso 1). Cualquier fallo aborta `configuracionEntorno` a mitad. Deben protegerse con el patrón `|| echo ... se continúa` ya usado en el resto del script.
- **S5** — P1 (auditoría): `spice-vdagentd.service` de Arch no tiene `[Install]` (verificado contra el PKGBUILD en tag `spice-vdagent-0.23.0` y foro oficial bbs.archlinux.org/viewtopic.php?id=249015), por lo que `systemctl enable spice-vdagentd.service` siempre falla y el error está silenciado con `|| echo` → sin portapapeles compartido ni resolución adaptativa SPICE. Requiere un drop-in systemd que agregue `[Install] WantedBy=` y luego habilitar e iniciar el servicio.
- **S6** — P1 (auditoría): `dunst` se instala pero nunca se inicia → `dunstify` de `configs/rofi/bin/screenshot` y `flameshot gui` degradan o cuelgan. Debe agregarse su arranque en `configs/bspwm/bspwmrc`.
- **S7** — P1 (auditoría): `configurarPicom()` llama a `glxinfo`, que necesita `DISPLAY`; si el instalador corre desde TTY la condición siempre es falsa y siempre cae en `xrender` sin blur aunque haya virtio-gl. La detección solo debe correr cuando hay `DISPLAY`.
- **S8** — Audio, respuesta del usuario a "El guest Arch no tiene servidor de audio (solo `alsa-utils`), y el powermenu llama a `mpc -q pause` (mpd no está instalado) y `amixer set Master mute` (sin tarjeta de sonido). ¿Cómo lo resuelvo?" → **"Instalar stack PipeWire"** → agregar `pipewire pipewire-pulse wireplumber` a la transacción pacman y quitar del powermenu las referencias a `mpc` y `amixer`.
- **S9** — Docker, respuesta a "Docker está instalado y el servicio habilitado, pero el instalador no te agrega al grupo `docker`, así que `docker ps` te da permission denied." → **"Agregarme al grupo docker"** → el instalador debe agregar el usuario al grupo `docker`.
- **S10** — Polybar, respuesta a la deprecación 3.7 → **"Migrar ahora, verificar en la VM"** → aplicar la guía oficial de polybar: `tray-position`/`tray-padding` del bar section pasan a un módulo `internal/tray`, y `content` pasa a `label` en los módulos `custom/text`. Queda marcado para confirmar en la VM.
- **S11** — Tema Qt, respuesta a "`QT_STYLE_OVERRIDE=kvantum` está en /etc/environment pero kvantum no está instalado, y `QT_QPA_PLATFORMTHEME=gtk3` necesita un plugin Qt que tampoco está" → **"Instalar kvantum + plugin"** → agregar kvantum y el plugin de estilo Qt para GTK3 a las transacciones pacman/AUR.
- **S12** — Burp Pro, respuesta a "`sxhkdrc:125` lanza `/opt/Burpsuite-Professional/burpsuitepro`, pero el instalador solo instala la versión Community. ¿Vos tenés la Professional instalada aparte?" → **"Mantenerlo (tengo Pro)"** → no cambiar el binario del atajo; solo documentar la dependencia.
- **S13** — Paleta, verbatim: "vamos a normlaizar todo en una sola paleta de colres correctamente en todo ayuda dark [Image#1] como en la imagen" → **ya implementado** en esta sesión (ayu dark unificado en todo `configs/`), protegido por el test `S5` de `tests/kvm-port-verify.sh`. No debe romperse.

## Tasks

- **T1** — `postInstall.sh`: P0 (lote yay paquete-paquete + guard de sddm; pasos de red protegidos) y P1 (drop-in `spice-vdagentd`, grupo docker, PipeWire, kvantum + plugin Qt) con sus assertions en `tests/kvm-port-verify.sh` (S3, S4, S5, S8, S9, S11). Ruta: worker. Commit: pendiente. [ALTO RIESGO: item 5 instalador]
- **T2** — `configs/`: `bspwmrc` (dunst, detección picom con `DISPLAY`), `rofi/bin/powermenu` (quitar `mpc`/`amixer`), polybar 3.7 (`internal/tray` + `content`→`label`) con sus assertions (S6, S7, S10). Ruta: worker. Commit: pendiente.
- **T3** — Documentación: `README.md` y `configs/rofi/README.md` reflejen el estado real (S5, S12). Ruta: worker. Commit: pendiente.
- **T4** — Verificación independiente (`gentle-ai-verify`) por riesgo item 5 — el instalador es un artefacto de delivery (S1-S13). Ruta: verifier. Resultado: pendiente.

Nota de ruteo: T1 y T2 comparten `tests/kvm-port-verify.sh`, así que no pueden correr como writers paralelos (superficie de edición no disjunta). Se ejecutan en un solo worker.

## Log

- **L1** (usuario, verbatim): "vamos a comenzar mira primero el proyecto en la rama actual reviza absolutamente todo y cuando termines me avisas."
- **L2** (usuario, verbatim): "vamos a normlaizar todo en una sola paleta de colres correctamente en todo ayuda dark [Image#1] como en la imagen"
- **L3** (usuario, verbatim): "listo una cosa mas analiza las configuraciones optimiza y deja todo para que quede correctamente funcional para que el entorno se configure en kvm-qemu"
- **L4** (usuario, verbatim): "espera y te detengo para una aclaracion este script y su config es en un arch linux es algo que se ejecutar a posterior yo estoy en mi host en mi fedora así que no te confundas eso se ejecutara y sus configuraciones llegaran a una maquina virtual con arch nada tiene que ver con mi pc host esa config para que no lo confundas."
- **L5** (decisiones `ask_user_question`): Alcance "Arreglar + limpiar + endurecer"; Burp "Mantenerlo (tengo Pro)"; Audio "Instalar stack PipeWire"; Docker "Agregarme al grupo docker"; Polybar "Migrar ahora, verificar en la VM"; Tema Qt "Instalar kvantum + plugin".
- **L6** (auditoría gentle-ai-explore, `mx1328u1-3-xvt5`): informe P0/P1/P2 sobre la rama. Confirmado no-P0: todos los paquetes de la transacción grande existen en Arch; modos git `100755` en bspwmrc/launch.sh/scripts/rofi bins; `chsh -s /bin/zsh` válido. Residual: versiones de rofi/polybar asumidas ≥1.7.6/≥3.6; confirmar `systemctl is-enabled spice-vdagentd.service` y disponibilidad del plugin Qt en la VM.
- **L7** (implementación): paleta ayu dark unificada + limpieza de configs en verde (`ALL CHECKS PASSED`, 7 cheques). Borrados `rofi/config/{bluetooth,mpd,network,networkmenu}.rasi`, `rofi/userconfig/`, los 4 `themes/catppuccin-*.rasi`; añadido `themes/ayu-dark.rasi`; cableados los 4 bins rofi a sus atajos; fuera `ws-icon-6`, log de polybar de `/tmp`, PATHs muertos.

# Gruv-Lidia

Shell minimalista para **Hyprland** construido con **Quickshell**, basado en los colores Gruvbox.

<a href="https://youtu.be/HgKT4vvsEJs">
  <img src="screenshots/ThemeDark-a.jpg" alt="Tema oscuro - Click para ver demo">
</a>
<a href="https://youtu.be/HgKT4vvsEJs">
  <img src="screenshots/ThemeWhite-b.jpg" alt="Tema claro - Click para ver demo">
</a>

## Widgets incluidos

| Widget | Descripción |
|---|---|
| **Power Panel** | Apagar, reiniciar, suspender o cerrar sesión (con guardado automático de ventanas) |
| **Update Panel** | Actualizar sistema completo, actualizar mirrors y limpiar basura del PC con un clic |
| **Menu** | Programas recientes, barra de búsqueda por rutas específicas (Documentos, Descargas, Imágenes, etc.) y buscador de programas. Se queda abierto hasta tocar su icono |
| **File Manager** | Explorador de archivos propio del theme, creado desde scripts Python + QML con ayuda de Quickshell |
| **Color Editor** | Personalización de colores para ambos themes (oscuro y claro) |
| **Internet** | Gestión de Wi-Fi/Ethernet con contador de datos en vivo |
| **Bluetooth** | Conexión con cualquier dispositivo Bluetooth |
| **Wallpaper** | Cambiador de wallpapers según la ruta establecida; los wallpapers en esa ruta pueden cambiarse rápidamente desde el widget |
| **Volume** | Control de volumen general, selección de entradas y salidas de audio |
| **Clock & Calendar** | Widget de hora y fecha que cambia automáticamente cada ciertos segundos, con calendario incluido |
| **Task Manager** | Ocultar/minimizar aplicaciones y traerlas al frente de nuevo |
| **Media Player** | Reproducción multimedia: subir/bajar volumen del programa específico, pausar, siguiente/anterior |
| **Notifications** | Centro de notificaciones |
| **Weather** | Clima actual, ícono clickeable para ver pronóstico extendido |
| **Theme Switcher** | Cambia entre tema oscuro y claro con animación circular (ícono fuego/agua en esquina inferior derecha) |
| **Screen Recorder** | Grabación de pantalla con selector de área. Inicia/para con `SUPER+R` o click en el indicador rojo |
| **On-Screen Keyboard** | Teclado nativo que sigue el layout activo de Hyprland (incluye `Ñ`), con capas ABC/123/Fn, 6 páginas de símbolos (360 signos) con pestañas, tildes locales y `wtype` como backend. Se puede mover y redimensionar libremente. Se abre y se cierra solo con su icono, salvo que aparezca una ventana en pantalla completa |

## Scripts

| Script | Función |
|---|---|
| `save-session.sh` | Guarda todas las ventanas abiertas con su workspace, posición, tamaño y sesiones tmux |
| `restore-session.sh` | Restaura todas las ventanas al iniciar sesión |
| `clipboard-persist.sh` | Portapapeles persistente: mantiene lo copiado incluso después de cerrar la app (Wayland + X11) |
| `clean-system.sh` | Limpieza segura del sistema (pacman, paru, flatpak, thumbnails viejos) sin borrar archivos de estado |
| `update-system.sh` | Actualización completa del sistema |
| `update-mirrors.sh` | Actualización de mirrors |
| `file-browse.py` | Backend del explorador de archivos |
| `set-wallpaper.sh` | Cambia el wallpaper de Hyprpaper |
| `swap-kitty-theme.sh` | Cambia entre tema oscuro y claro en Kitty |
| `fetch-weather.sh` | Obtiene datos del clima |
| `art-bridge.sh` | Bridge para arte de MPRIS |
| `screen-record.sh` | Grabación de pantalla con `slurp` + `wf-recorder` (selector de área) |
| `notif-monitor.py` | Monitor de notificaciones |
| `tray-procs.py` / `tray-procs.sh` | Backend de la bandeja del sistema |
| `keyboard-layout.py` | Extrae el layout activo de Hyprland con `libxkbcommon` y entrega las leyendas del teclado en pantalla |

## Requisitos

- **Arch Linux** (o derivado con `pacman` + `paru`/`yay`)
- **Hyprland**
- **Wayland**
- **wtype** (backend del teclado en pantalla; el instalador lo agrega)

### Teclado en pantalla

El icono del teclado está entre el toggle de transmisión y la bandeja del
sistema. Abre un teclado de 5 filas que **no roba el foco**: se puede usar en
cualquier campo de texto (navegador, terminal, Flatpak, apps independientes y
los propios widgets de Quickshell), incluso desde Moonlight con solo mouse.

- Sigue el layout activo de Hyprland. En español aparece `Ñ` en su tecla.
- `Shift`, `Ctrl`, `Alt`, `Super` y `AltGr` son de un solo uso; `Caps` y la capa
  `123` quedan activos hasta volver a tocarlos.
- Las tildes se componen localmente: `´` + `a` → `á`, `¨` + `u` → `ü`.
- `Fn` cambia la fila de números por `F1`–`F12`, `Ins` y `Delete`.
- La tecla `123` abre el modo símbolos y se convierte en `ABC` para volver a las
  letras en un solo clic.
- En modo símbolos hay **6 páginas de 60 signos** cada una (360 en total):
  números y operadores, puntuación, monedas/fracciones, flechas/formas,
  bloques/líneas y letras acentuadas. Las pestañas de la franja superior
  (`123`, `#@`, `½€`, `→★`, `●■`, `áé`) saltan directo a la página elegida.
- Los símbolos se inyectan como texto con `wtype`, así que funcionan sin
  importar el layout activo. `Shift`/`Caps` ponen en mayúscula las letras
  acentuadas y las tildes se siguen componiendo.
- El panel es un rectángulo con las cuatro esquinas redondeadas y un borde que
  marca su límite. Al abrir aparece desde el fondo (escala + fundido) y al
  cerrar se hunde; no se desliza desde un borde.
- **Mover**: arrastrá el círculo con los seis puntos de la esquina superior
  izquierda. El panel sigue al mouse y se puede soltar en cualquier parte de la
  pantalla; no queda anclado a la barra.
- **Redimensionar**: arrastrá el círculo con la flecha diagonal de la esquina
  inferior derecha. El teclado crece o se achica completo (70 %–180 %), con el
  texto nítido y la esquina superior izquierda fija.
- La posición y el tamaño se recuerdan durante la sesión. Al reiniciar el shell
  el teclado vuelve a su lugar y tamaño originales junto al icono.
- Solo se cierra con su icono. La única excepción automática es que aparezca
  una ventana en pantalla completa, para que no quede atrapado detrás.

## Instalación

```bash
git clone https://github.com/aaronfailer/gruv-lidia.git
cd gruv-lidia
./install.sh
```

El instalador:
1. Instala todos los paquetes necesarios (incluyendo Quickshell y dependencias desde AUR)
2. Despliega configuraciones de Hyprland, Kitty, Fuzzel, Swaync, Starship y Tmux
3. Configura guardado y restauración de sesión
4. Habilita persistencia de portapapeles para Wayland y X11
5. Agrega atajos y configuración al `~/.bashrc`
6. Crea un enlace simbólico del repositorio a `~/.config/quickshell/`
7. Habilita el servicio systemd de guardado de sesión
8. Configura soporte para Plasma KDE (autostart y shutdown hook)

> **Importante:** Cerrá sesión y volvé a entrar después de instalar (o ejecutá `hyprctl reload`).

## Personalización

### Temas
El theme cambia entre oscuro y claro haciendo clic en el ícono de la esquina inferior derecha (fuego-agua). Los colores pueden personalizarse desde el **Color Editor** widget.

### Wallpapers
Los wallpapers incluidos son:
- `darktheme.jpg` (tema oscuro)
- `whitetheme.jpg` (tema claro)
- `claro.jpg` (tema claro alternativo)

Para usar tus propios wallpapers, colocá imágenes `.jpg`, `.jpeg`, `.png` o `.webp` en el directorio configurado durante la instalación (por defecto `~/Wallpapers/Wallpaper-imagen/`) y seleccionalos desde el widget de wallpapers.

### Atajos de teclado
Los atajos se configuran en `~/.config/hypr/hyprland.conf`. Los principales:

| Tecla | Acción |
|---|---|
| `SUPER + Enter` | Terminal (Kitty) |
| `SUPER + X` | Cerrar ventana |
| `SUPER + 1-3` | Workspace 1-3 |
| `ALT + Tab` | Minimizar/restaurar ventana |
| `SUPER + R` | Iniciar/detener grabación de pantalla (con selector de área) |
| `Print` | Captura de pantalla (región) |

## Estructura del repositorio

```
gruv-lidia/
├── install.sh                    # Instalador
├── Theme.qml                     # Tema (colores, fuentes, opacidades)
├── shell.qml                     # Entry point de Quickshell
├── qmldir                        # Registro de módulos QML
├── .gitignore
├── LICENSE
├── README.md
│
├── scripts/                      # Scripts del sistema
│   ├── save-session.sh
│   ├── restore-session.sh
│   ├── clipboard-persist.sh
│   ├── clean-system.sh
│   ├── update-system.sh
│   ├── update-mirrors.sh
│   ├── file-browse.py
│   ├── open-with.py
│   ├── set-wallpaper.sh
│   ├── swap-kitty-theme.sh
│   ├── fetch-weather.sh
│   ├── search-location.sh
│   ├── art-bridge.sh
│   ├── screen-record.sh
│   ├── notif-monitor.py
│   ├── tray-procs.py
│   └── tray-procs.sh
│
├── dotfiles/                     # Configuraciones para apps externas
│   ├── hypr/                     # Hyprland
│   │   ├── hyprland.conf
│   │   ├── hyprpaper.conf
│   │   ├── minimize-rescue.py
│   │   └── scripts/
│   ├── kitty/                    # Terminal
│   ├── fuzzel/                   # Lanzador de apps
│   ├── swaync/                   # Centro de notificaciones
│   ├── starship/                 # Prompt del terminal
│   ├── tmux/                     # Terminal multiplexer
│   ├── systemd/                  # Servicio de guardado de sesión
│   ├── autostart/                # Autostart para Plasma
│   ├── plasma-shutdown/          # Shutdown hook para Plasma
│   ├── local-bin/                # Scripts auxiliares
│   └── wallpapers/               # Wallpapers incluidos
│
├── screenshots/                  # Capturas de pantalla
│
├── RecordIndicator.qml            # Indicador de grabación (punto rojo parpadeante)
├── *.qml                         # Widgets QML (40+ archivos)
└── fuzzel-track.sh
```

## Sesión (save/restore)

Al cerrar sesión desde el **Power Panel** (o al apagar/reiniciar el sistema), `save-session.sh` guarda:

- Todas las ventanas abiertas (nativas, flatpaks, wine, AppImages, Steam)
- Workspace, posición y tamaño de cada ventana
- Sesiones de tmux activas

Al iniciar sesión, `restore-session.sh` restaura automáticamente todo.

Para terminales con **tmux**: los plugins `tmux-resurrect` + `tmux-continuum` preservan ventanas, paneles, directorios y procesos en ejecución, guardando automáticamente cada 15 minutos.

## Portapapeles persistente

El script `clipboard-persist.sh` mantiene el portapapeles vivo incluso después de cerrar la aplicación que copió el contenido:

- **Apps Wayland**: `wl-clip-persist` mantiene los datos automáticamente
- **Historial**: `cliphist list \| cliphist decode` para recuperar copiados anteriores

### Session restore no funciona
Revisar los logs:
```bash
cat ~/.cache/session-save.log
cat ~/.cache/session-restore.log
```

### Portapapeles no persiste
Verificar que `wl-clip-persist` esté instalado:
```bash
paru -S wl-clip-persist-git
```

## Notas de mantenimiento

- `ShellUp.qml` es un reproductor MPRIS antiguo y **no se instancia**: `TopBar.qml` ya dibuja el mismo panel con `PlayerWidget`/`PlayerPopup`. Instanciarlo agregaría un segundo panel y un timer de 300 ms sin aportar funcionalidad.
- `fuzzel-track.sh` quedó en desuso: `MenuPanel.qml` ya registra el historial de aplicaciones con su propio `trackProcess`.
- `Subraya.qml` es un componente de subrayado auxiliar; ningún widget lo referencia. No se instancia, así que no consume memoria.

## Panel de servicios

- RAM/CPU/disco se muestrean cada 1 s desde cgroups y `/proc/<pid>/io`; red cada 5 s (IPAccounting) y GPU cada 3 s (`nvidia-smi`). Los timers corren solo con el panel abierto.
- Las tasas de disco/red se convierten de bytes por microsegundo a bytes por segundo antes de mostrarse.
- Las barras de las filas y la minitendencia del detalle se actualizan con cada muestra; el detalle indica la antigüedad de cada fuente.
- Los servicios de usuario se detienen con `systemctl --user`. Los de sistema usan `pkexec systemctl` (diálogo de polkit, timeout de 90 s). Las unidades críticas siguen sin botón.

## Borde de la barra e iconos en segundo plano

- `PopupStore.qml` es la fuente única del hueco del borde izquierdo: cada `PopupShell` publica su geometría real (posición de la ventana + animación del `loader` + flare de la hoja), y `LeftBar.qml` solo consume `PopupStore.gaps`. Ya no se calculan huecos desde anclas ni se conserva una captura al cerrar.
- Las hojas con contenido dinámico (volumen, bluetooth, impresora, wallpaper, bandeja, latencia) miden menos en el primer frame. `PopupShell` recuerda la última altura estable por hoja y mantiene un envelope del hueco durante el despliegue, para que el borde no se quede corto ni salte cuando el panel termina de acomodarse.
- `tray-procs.py` sigue siendo el fallback para apps sin SNI, pero los iconos de la barra salen de `SystemTray.items`: click izquierdo llama a `activate()`, click derecho abre el menú DBus real, click medio a `secondaryActivate()`. Aparecen arriba del reloj; se muestran solo los que caben y el listado completo sigue en `TraySheet.qml`.
- El menú contextual ya no es el `QMenu` nativo de `QsMenuAnchor` (salía blanco y sin fuente del tema). `TrayMenu.qml` es un `PopupWindow` dibujado en QML que lee el mismo handle con `QsMenuOpener`, así que colores, fuente y bordes son bindings a `Theme.*` y siguen el switch dark/light en vivo. Mantiene los mismos ítems y acciones DBus (`sendTriggered()`), usa la misma hoja y animación que los widgets (`SheetCanvas`, 380 ms `OutCubic`), se cierra al clickear afuera (`HyprlandFocusGrab`, para que la animación de salida no se corte) y soporta teclado (↑/↓, Home/End, Enter/Espacio, → para submenús, ←/Esc para volver) y submenús de un nivel.
- `shell.qml` conserva `//@ pragma UseQApplication` como primera línea. Ya no es estrictamente necesario para el menú QML, pero se deja para no tocar el archivo: antes hacía falta porque `QsMenuAnchor.open()` fallaba con `Cannot call QsMenuAnchor.open() as quickshell was not started in QApplication mode`.
- Steam expone un item SNI sin método `Activate` (solo `SecondaryActivate`, que no levanta la ventana), por eso su click izquierdo no hacía nada mientras que ChatGPT sí. `TrayIcons.qml` tiene un mapa `desktopFallbacks` (por id de item → id de `.desktop`) y usa `gtk-launch` para esos casos; reenfoca la instancia abierta. `DesktopEntries` de Quickshell no lista aplicaciones en este entorno, por eso se usa `gtk-launch`.
- `snixembed` quedó desactivado en el autostart de Hyprland: tomaba `org.kde.StatusNotifierWatcher` antes que Quickshell y crasheaba, dejando la bandeja sin items. Quickshell registra el watcher directamente, así los items SNI (p. ej. Steam) se ven apenas se registra la app.
- `PrinterWidget.qml` ya no mide `lpstat -p | grep -c ' enabled '` (eso solo dice que la cola está habilitada). `scripts/printer-status.sh` compara la URI de `lpstat -v` con los dispositivos que `lpinfo -v` descubre: con la HP desenchufada el icono queda opaco aunque CUPS siga mostrando la cola como `idle/enabled`.

## Proyecto «nueva-era» (switch con esta config)

Esta config es la **predeterminada** (`default`). Existe un proyecto nuevo de
Quickshell llamado **nueva-era**, en `/home/aaronfailer/.config/quickshell-nueva-era`.
El ícono `⇄` que agregamos en `LeftBar.qml` (justo arriba del ícono de apagar) es
el enlace hacia él: llama a `~/.local/bin/qs-switch nueva-era`, que mata este
shell y levanta ese proyecto. El botón «Volver a mi config» de `nueva-era` llama
al mismo script con `default` para volver acá.

**No borrar ni modificar sin permiso** `ShellSwitchWidget.qml`, su línea en
`qmldir`, el bloque `shellSwitchWidget` de `LeftBar.qml` ni el script
`~/.local/bin/qs-switch`: se rompería el ida y vuelta. Tampoco sacar
`shell.qml` de la raíz de esta carpeta, porque Quickshell dejaría de reconocer
el config `default`.

Los detalles (botones, fail-safe, log y precauciones) están en
`/home/aaronfailer/.config/quickshell-nueva-era/README.md`.

## Licencia

[MIT](LICENSE)

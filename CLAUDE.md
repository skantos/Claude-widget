# Claude-widget

Plugins de DankMaterialShell (Quickshell/QML) que muestran el uso del plan de Claude y las sesiones de Claude Code. UI en español. Repo público: `skantos/Claude-widget`, rama única `main`.

## Mapa

| Archivo | Qué |
|---|---|
| `claudeUso/ClaudeUso.qml` | widget de escritorio (`DesktopPluginComponent`): fondo + `FuenteUso` + `PanelUso` |
| `claudeUsoBar/ClaudeUsoBar.qml` | widget de barra; el mismo `PanelUso` como popout (`conTexto: true`, `opaco: true`) |
| `claudeLanzador/ClaudeLanzador.qml` | lanzador `c <proyecto> <instrucción>`; lee `~/.cache/claude-uso/lanzador.json` |
| `claudeUso/FuenteUso.qml` | datos: corre los scripts Python con `Process` y expone propiedades; timers de sondeo; notificaciones |
| `claudeUso/PanelUso.qml` | toda la UI: pestañas Uso · Sesiones · Historial · Skills · Modelo (índices 0–4) |
| `claudeUso/claude-uso.py` | límites (endpoint OAuth no documentado, caché 2 min y backoff ante 429), tokens, sesiones, historial |
| `claudeUso/skills.py` | listar / instalar desde link de GitHub / quitar skills en `~/.claude/skills` |
| `claudeUso/modelo.py` | lee/escribe `model`, `effortLevel`, `fastMode` en `~/.claude/settings.json`; catálogo de versiones |
| `claudeUso/accion.sh` | abrir terminal con `claude`, retomar, enfocar ventana (niri / Hyprland) |
| `claudeUso/hook-estado.sh` | hook de Claude Code que marca sesiones esperando permiso |
| `install.sh` | enlaza plugins en `~/.config/DankMaterialShell/plugins/` y registra el hook |

Patrón para una función nueva: script Python que imprime JSON → `Process` en `FuenteUso` → propiedad/señal en `PanelUso` → cablear en **ambos** `ClaudeUso.qml` y `ClaudeUsoBar.qml`.

## Reglas

- Scripts Python con `python3 -I`, solo stdlib. Respetar `CLAUDE_CONFIG_DIR`.
- Escribir `settings.json` de forma atómica (temp + `os.replace`, sobre `realpath`): Claude Code lo relee en caliente.
- El widget de escritorio **no recibe teclado** (DMS solo se lo da al moverlo). Campos de texto: `PopupWindow` con `grabFocus` o portapapeles; en el popout de barra sí hay teclado (`conTexto`).
- Un `Process` en curso no se mata para lanzar otro que escribe: encolar (ver `_pendiente` en `FuenteUso`).
- `modelo.py` → `FAMILIAS`: la primera versión de cada lista es a la que apunta el alias. Modelo nuevo = agregarlo al principio.
- Ancho por defecto 340 px: con 5 pestañas solo la activa muestra su nombre; revisar que la vista quepa en 430 px de alto.

## Probar

```bash
dms restart                                  # los plugins están enlazados: recarga el repo
qs log --id "$(qs list --all | awk '/Instance/{print $2; exit}' | tr -d :)" | grep -iE 'claudeUso|PanelUso|FuenteUso'
python3 -I claudeUso/modelo.py leer          # scripts se prueban sueltos; usar CLAUDE_CONFIG_DIR=<tmp> para escribir
niri msg action screenshot-screen            # captura en ~/Imágenes/Capturas/
```

Para ver una pestaña sin hacer clic: cambiar temporalmente `property int pestana: 0` en `PanelUso.qml`, reiniciar, capturar y revertir.

## Commits

Español, imperativo corto (≤50 c). Push directo a `main`.

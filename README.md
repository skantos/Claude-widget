# Claude-widget

Widget de escritorio y de barra para [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell) que muestra el uso de tu plan de Claude y las sesiones de Claude Code abiertas.

> **No oficial.** Proyecto comunitario, sin afiliación con Anthropic. "Claude" es una marca de Anthropic.

[English below](#english)

## Qué hace

- **Uso:** porcentaje consumido de los límites de 5 horas y semanal del plan (Pro / Max), tokens de hoy y de los últimos 7 días, modelos y proyectos más usados.
- **Sesiones:** cada sesión de Claude Code abierta, con su estado (trabajando, esperándote o pidiendo permiso). Un clic enfoca su ventana.
- **Notificaciones** cuando una sesión termina o pide permiso, con un botón para ir a ella.
- **Historial:** retoma sesiones recientes (`claude --resume`).
- **Skills:** instala skills de Claude Code pegando el link de GitHub del repo o de su carpeta (`github.com/usuario/repo/tree/main/skills/x`). Si el repo trae varias, eliges cuál. También lista y quita las instaladas.
- **Modelo:** elige el modelo por defecto de Claude Code (Opus, Sonnet, Haiku, Fable u Opus Plan), su versión (la última o una fija: 5.5, 5, 4.8…), contexto de 1M, esfuerzo y modo rápido. Muestra el modelo de la última respuesta.
- **Nuevo chat:** abre Claude Code en uno de tus proyectos recientes, desde el widget o desde el lanzador de DMS (`c <proyecto> <instrucción>`).

Incluye tres plugins:

| Plugin | Tipo | Para qué |
|---|---|---|
| `claudeUso` | widget de escritorio | panel completo |
| `claudeUsoBar` | widget de barra | % en la barra y el panel como popout |
| `claudeLanzador` | lanzador | `c <proyecto> <instrucción>` en el buscador |

## Requisitos

- Linux con **DankMaterialShell ≥ 1.2** sobre **niri** o **Hyprland**
- **Claude Code** instalado y con sesión iniciada (`claude` → `/login`) con un plan Pro o Max
- `python3`, `jq` y `notify-send` (libnotify)

## Instalación

```bash
git clone https://github.com/skantos/Claude-widget.git
cd Claude-widget
./install.sh
dms restart
```

Luego activa los plugins en **Ajustes de DMS → Plugins** y agrega el widget al escritorio o a la barra.

`install.sh` hace dos cosas:
1. Enlaza los plugins en `~/.config/DankMaterialShell/plugins/` (con `--copy` los copia). Con enlaces, `git pull` basta para actualizar.
2. Registra `hook-estado.sh` en `~/.claude/settings.json` para detectar cuándo una sesión pide permiso. Antes guarda una copia en `settings.json.bak`.

Desinstalar: `./install.sh --uninstall`

## Cómo obtiene los datos

- **Límites del plan:** usa el token que Claude Code guarda en `~/.claude/.credentials.json` y consulta `api.anthropic.com/api/oauth/usage`, como mucho una vez cada 2 minutos. El widget no pide login propio ni guarda el token.
- **Todo lo demás** (sesiones, tokens, historial) se lee de los archivos locales de Claude Code en `~/.claude/`. No sale nada de tu PC.

Respeta `CLAUDE_CONFIG_DIR` si lo usas.

**Limitaciones**
- El endpoint de uso **no está documentado** y puede cambiar sin aviso.
- El widget no renueva el token. Si llevas horas sin usar Claude Code verás "Abre Claude Code para renovar la sesión"; se arregla solo al abrirlo.
- No funciona si solo usas Claude Desktop o claude.ai (sin Claude Code), ni con API key.

## Configuración

**Terminal** para abrir sesiones: se usa `$CLAUDE_USO_TERMINAL`, si no `$TERMINAL`, si no la primera que encuentre entre ptyxis, kitty, ghostty, alacritty, foot, wezterm, gnome-terminal, konsole y xterm. Para fijarla, en la config de tu compositor:

```kdl
// niri: ~/.config/niri/config.kdl
environment { CLAUDE_USO_TERMINAL "kitty"; }
```
```ini
# Hyprland
env = CLAUDE_USO_TERMINAL,kitty
```

## Waybar

Sin DankMaterialShell también puedes ver el uso en Waybar (incluye las alertas al 80/95 %):

```jsonc
"custom/claude": {
    "exec": "python3 -I ~/Claude-widget/claudeUso/claude-uso.py --waybar",
    "return-type": "json",
    "interval": 120
}
```

Clases CSS: `ok`, `alto` (≥70 %), `critico` (≥90 %).

## Idioma

La interfaz sigue el locale (`LANG`): español si empieza con `es`, inglés en otro caso.

## Hoja de ruta

- [ ] Versión para Windows
- [x] Waybar
- [ ] KDE, GNOME
- [x] Interfaz en inglés

¿Probaste en otro compositor o terminal? Abre un issue o un PR.

---

## English

Desktop and bar widget for [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell) showing your Claude plan usage and your open Claude Code sessions. **Unofficial**, not affiliated with Anthropic. The UI is in Spanish for now.

**Features:** install Claude Code skills by pasting a GitHub link (repo or folder), 5-hour and weekly plan limits, daily/weekly token stats, live Claude Code sessions with status (working / waiting / needs permission), notifications, resume recent sessions, and start a new chat in a recent project (also from the DMS launcher: `c <project> <prompt>`).

**Requirements:** DankMaterialShell ≥ 1.2 on niri or Hyprland, Claude Code logged in with a Pro/Max plan, `python3`, `jq`, `notify-send`.

**Install**
```bash
git clone https://github.com/skantos/Claude-widget.git
cd Claude-widget && ./install.sh && dms restart
```
Then enable the plugins in DMS Settings → Plugins. The installer symlinks the plugins and registers a status hook in `~/.claude/settings.json` (backup saved as `settings.json.bak`). Uninstall with `./install.sh --uninstall`.

**Data:** plan limits come from the undocumented `api.anthropic.com/api/oauth/usage` endpoint, using the token Claude Code already stores locally (at most once every 2 minutes). Everything else is read from local Claude Code files. Nothing else leaves your machine.

**Terminal:** set `CLAUDE_USO_TERMINAL` to choose one; otherwise the first found among ptyxis, kitty, ghostty, alacritty, foot, wezterm, gnome-terminal, konsole and xterm is used.

## Licencia / License

MIT

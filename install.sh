#!/usr/bin/env bash
# Instala los plugins en DankMaterialShell y registra el hook de estado en Claude Code.
#   ./install.sh            enlaza los plugins (git pull los actualiza)
#   ./install.sh --copy     copia en vez de enlazar
#   ./install.sh --uninstall
set -euo pipefail

REPO=$(cd "$(dirname "$0")" && pwd)
DMS="${XDG_CONFIG_HOME:-$HOME/.config}/DankMaterialShell/plugins"
CLAUDE="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
SETTINGS="$CLAUDE/settings.json"
HOOK="$DMS/claudeUso/hook-estado.sh"
PLUGINS=(claudeUso claudeUsoBar claudeLanzador)
EVENTOS=(PermissionRequest PermissionDenied PostToolUse PostToolUseFailure UserPromptSubmit Stop SessionEnd)

for dep in python3 jq; do
    command -v "$dep" >/dev/null || { echo "Falta $dep: instálalo y vuelve a correr el script." >&2; exit 1; }
done

quitar_hook() {
    [ -f "$SETTINGS" ] || return 0
    jq --arg h "$HOOK" '
        if .hooks then .hooks |= (map_values(map(.hooks |= map(select(.command != $h))) | map(select(.hooks | length > 0)))
                                  | with_entries(select(.value | length > 0)))
        else . end' "$SETTINGS" > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
}

if [ "${1:-}" = "--uninstall" ]; then
    quitar_hook
    for p in "${PLUGINS[@]}"; do rm -rf "${DMS:?}/$p"; done
    echo "Desinstalado. Reinicia DMS: dms restart"
    exit 0
fi

mkdir -p "$DMS" "$CLAUDE"
for p in "${PLUGINS[@]}"; do
    if [ -e "$DMS/$p" ] && [ ! -L "$DMS/$p" ]; then
        # Fuera de plugins/: DMS cargaría el respaldo como un plugin duplicado.
        mkdir -p "$DMS/../plugins-respaldo"
        mv "$DMS/$p" "$DMS/../plugins-respaldo/$p.$(date +%s)"
    fi
    rm -f "$DMS/$p"
    if [ "${1:-}" = "--copy" ]; then cp -r "$REPO/$p" "$DMS/$p"; else ln -s "$REPO/$p" "$DMS/$p"; fi
done
chmod +x "$REPO/claudeUso/"*.sh

[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
cp "$SETTINGS" "$SETTINGS.bak"
quitar_hook
eventos=$(printf '%s\n' "${EVENTOS[@]}" | jq -R . | jq -s .)
jq --arg h "$HOOK" --argjson ev "$eventos" '
    reduce $ev[] as $e (.; .hooks[$e] += [{matcher: "", hooks: [{type: "command", command: $h, timeout: 5, async: true}]}])
' "$SETTINGS" > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"

cat <<EOF
Listo.
  Plugins: $DMS
  Hook registrado en $SETTINGS (copia previa en settings.json.bak)

Siguiente paso: dms restart, y activa los plugins en Ajustes → Plugins.
EOF

#!/usr/bin/env bash
# Hook de Claude Code: marca la sesión mientras espera un permiso; cualquier evento posterior la limpia.
dir="$HOME/.cache/claude-uso/permisos"
mkdir -p "$dir"
entrada=$(cat)
sid=$(jq -r '.session_id // empty' <<<"$entrada")
[ -n "$sid" ] || exit 0
case "$(jq -r '.hook_event_name // empty' <<<"$entrada")" in
    PermissionRequest) jq -c '{ts: now, herramienta: .tool_name}' <<<"$entrada" > "$dir/$sid" ;;
    *) rm -f "$dir/$sid" ;;
esac

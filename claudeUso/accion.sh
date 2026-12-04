#!/usr/bin/env bash
# Acciones que dependen del escritorio: abrir Claude Code en una terminal y enfocar ventanas.
#   accion.sh abrir   <dir> [prompt]
#   accion.sh retomar <dir> <session-id>
#   accion.sh enfocar <id-ventana>
# Terminal: $CLAUDE_USO_TERMINAL, si no $TERMINAL, si no la primera instalada de la lista.

enfocar() {
    [ -n "$1" ] || return 0
    if [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
        hyprctl dispatch focuswindow "address:$1" >/dev/null
    elif command -v niri >/dev/null; then
        niri msg action focus-window --id "$1"
    fi
}

terminal() {
    local t
    for t in "$CLAUDE_USO_TERMINAL" "$TERMINAL" ptyxis kitty ghostty alacritty foot wezterm gnome-terminal konsole xterm; do
        [ -n "$t" ] && command -v "$t" >/dev/null && { basename "$t"; return; }
    done
}

lanzar() {
    local dir=$1; shift
    # bash -i carga el PATH del usuario (nvm, ~/.local/bin): DMS no lo hereda.
    local cmd=(bash -ic 'exec claude "$@"' claude "$@")
    cd "$dir" 2>/dev/null || cd ~
    case "$(terminal)" in
        ptyxis)         exec ptyxis --new-window -d "$PWD" -- "${cmd[@]}" ;;
        kitty)          exec kitty --directory "$PWD" "${cmd[@]}" ;;
        ghostty)        exec ghostty --working-directory="$PWD" -e "${cmd[@]}" ;;
        alacritty)      exec alacritty --working-directory "$PWD" -e "${cmd[@]}" ;;
        foot)           exec foot -D "$PWD" "${cmd[@]}" ;;
        wezterm)        exec wezterm start --cwd "$PWD" -- "${cmd[@]}" ;;
        gnome-terminal) exec gnome-terminal --working-directory="$PWD" -- "${cmd[@]}" ;;
        konsole)        exec konsole --workdir "$PWD" -e "${cmd[@]}" ;;
        xterm)          exec xterm -e "${cmd[@]}" ;;
        *)  case "${LC_ALL:-${LC_MESSAGES:-$LANG}}" in
                es*) notify-send -a Claude "No encontré una terminal" "Define CLAUDE_USO_TERMINAL" ;;
                *)   notify-send -a Claude "No terminal found" "Set CLAUDE_USO_TERMINAL" ;;
            esac ;;
    esac
}

accion=$1; shift
case "$accion" in
    abrir)   dir=$1; shift; [ -n "$1" ] && lanzar "$dir" "$1" || lanzar "$dir" ;;
    retomar) lanzar "$1" --resume "$2" ;;
    enfocar) enfocar "$1" ;;
esac

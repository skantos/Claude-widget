#!/usr/bin/env python3
"""Modelo y esfuerzo por defecto de Claude Code (claves model y effortLevel de settings.json).

  modelo.py leer
  modelo.py fijar <modelo|""> <esfuerzo|"">    vacío = quitar la clave (lo que Claude Code decida)
"""
import json, os, sys, tempfile

CLAUDE = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
# realpath: si settings.json es un enlace (dotfiles), se escribe en el destino y el enlace sigue vivo.
SETTINGS = os.path.realpath(f"{CLAUDE}/settings.json")
ESFUERZOS = {"low", "medium", "high", "xhigh", "max"}


def cargar():
    try:
        with open(SETTINGS) as f:
            return json.load(f)
    except FileNotFoundError:
        return {}


def estado(s):
    return {"model": s.get("model"), "effort": s.get("effortLevel")}


def fijar(modelo, esfuerzo):
    if esfuerzo and esfuerzo not in ESFUERZOS:
        return {"error": f"esfuerzo desconocido: {esfuerzo}"}
    s = cargar()
    for clave, valor in (("model", modelo), ("effortLevel", esfuerzo)):
        if valor:
            s[clave] = valor
        else:
            s.pop(clave, None)
    os.makedirs(os.path.dirname(SETTINGS), exist_ok=True)
    # Escritura atómica: Claude Code relee settings.json en caliente y no debe ver un archivo a medias.
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(SETTINGS), prefix=".settings-")
    with os.fdopen(fd, "w") as f:
        json.dump(s, f, indent=2, ensure_ascii=False)
        f.write("\n")
    if os.path.exists(SETTINGS):
        os.chmod(tmp, os.stat(SETTINGS).st_mode & 0o777)
    os.replace(tmp, SETTINGS)
    return estado(s)


def main():
    accion = sys.argv[1] if len(sys.argv) > 1 else "leer"
    try:
        if accion == "fijar":
            r = fijar(*(sys.argv[2:4] + ["", ""])[:2])
        else:
            r = estado(cargar())
    except (OSError, json.JSONDecodeError) as e:
        r = {"error": str(e)}
    print(json.dumps(r))


main()

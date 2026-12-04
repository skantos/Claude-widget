#!/usr/bin/env python3
"""Modelo, esfuerzo y modo rápido por defecto de Claude Code (model, effortLevel y fastMode de settings.json).

  modelo.py leer
  modelo.py fijar <modelo|""> <esfuerzo|""> <0|1>    vacío = quitar la clave (lo que Claude Code decida)
"""
import glob, json, os, re, sys, tempfile

CLAUDE = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
# realpath: si settings.json es un enlace (dotfiles), se escribe en el destino y el enlace sigue vivo.
SETTINGS = os.path.realpath(f"{CLAUDE}/settings.json")
ESFUERZOS = {"low", "medium", "high", "xhigh", "max"}

# La primera versión de cada familia es a la que apunta el alias (opus, sonnet…) en esta versión de Claude Code.
# Al salir un modelo nuevo basta con agregarlo al principio de su lista.
FAMILIAS = [
    {"m": "opus", "t": "Opus", "ctx": True, "d": "El más capaz, para tareas largas y difíciles",
     "versiones": ["5-5", "5", "4-8", "4-7"]},
    {"m": "sonnet", "t": "Sonnet", "ctx": True, "d": "Equilibrio entre capacidad y velocidad",
     "versiones": ["5-5", "5", "4-6"]},
    {"m": "haiku", "t": "Haiku", "ctx": False, "d": "El más rápido y barato",
     "versiones": ["5-5", "4-5"]},
    {"m": "fable", "t": "Fable", "ctx": True, "d": "La familia más nueva",
     "versiones": ["5-2", "5-1", "5"]},
]


def nombre(model_id):
    """claude-opus-5-5 → Opus 5.5; deja intacto lo que no reconoce."""
    m = re.match(r"claude-([a-z]+)-(\d+(?:-\d)?)(?:-\d{8})?(\[1m\])?$", model_id or "")
    if not m:
        return model_id
    return f"{m.group(1).capitalize()} {m.group(2).replace('-', '.')}" + (" · 1M" if m.group(3) else "")


def analizar(model):
    """Separa el valor de settings en familia, versión fija (None = alias, sigue a la última) y 1M."""
    es1m = model.endswith("[1m]")
    base = model.removesuffix("[1m]")
    for f in FAMILIAS:
        if base == f["m"]:
            return {"familia": f["m"], "version": None, "es1m": es1m}
        m = re.match(rf"claude-{f['m']}-(\d+(?:-\d)?)(?:-\d{{8}})?$", base)
        if m:
            return {"familia": f["m"], "version": m.group(1), "es1m": es1m}
    return {"familia": base, "version": None, "es1m": es1m}


def en_uso():
    """Modelo de la última respuesta de Claude Code en este PC, leído del transcript más reciente."""
    archivos = glob.glob(f"{CLAUDE}/projects/*/*.jsonl")
    if not archivos:
        return None
    ultimo = max(archivos, key=os.path.getmtime)
    try:
        with open(ultimo, "rb") as f:
            f.seek(max(0, os.path.getsize(ultimo) - 512 * 1024))
            lineas = f.read().decode(errors="ignore").splitlines()
    except OSError:
        return None
    for linea in reversed(lineas):
        if '"model"' not in linea:
            continue
        try:
            msg = json.loads(linea).get("message") or {}
        except json.JSONDecodeError:
            continue
        # <synthetic> son mensajes que Claude Code genera sin llamar a la API.
        if msg.get("model") and not msg["model"].startswith("<"):
            return {"id": msg["model"], "nombre": nombre(msg["model"])}
    return None


def cargar():
    try:
        with open(SETTINGS) as f:
            return json.load(f)
    except FileNotFoundError:
        return {}


def estado(s):
    model = s.get("model") or ""
    return {
        "model": model or None,
        "effort": s.get("effortLevel"),
        "fast": s.get("fastMode") is True,
        **analizar(model),
        "enUso": en_uso(),
        "familias": [{**f, "versiones": [{"v": v, "t": v.replace("-", ".")} for v in f["versiones"]]}
                     for f in FAMILIAS],
    }


def fijar(modelo, esfuerzo, rapido):
    if esfuerzo and esfuerzo not in ESFUERZOS:
        return {"error": f"esfuerzo desconocido: {esfuerzo}"}
    s = cargar()
    for clave, valor in (("model", modelo), ("effortLevel", esfuerzo), ("fastMode", rapido == "1")):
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
            r = fijar(*(sys.argv[2:5] + ["", "", ""])[:3])
        else:
            r = estado(cargar())
    except (OSError, json.JSONDecodeError) as e:
        r = {"error": str(e)}
    print(json.dumps(r, ensure_ascii=False))


main()

#!/usr/bin/env python3
"""Configuración por defecto de Claude Code: modelo, esfuerzo, modo rápido y modo de permisos; perfiles.

  modelo.py leer
  modelo.py fijar clave=valor ...       claves: model effortLevel fastMode defaultMode; valor vacío = quitar
  modelo.py perfil-guardar               guarda la configuración actual como perfil
  modelo.py perfil-quitar <nombre>
"""
import glob, json, os, re, shutil, sys, tempfile
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from idioma import t  # noqa: E402  (python -I no agrega la carpeta del script al path)

HOME = os.path.expanduser("~")
CLAUDE = os.environ.get("CLAUDE_CONFIG_DIR") or f"{HOME}/.claude"
# realpath: si settings.json es un enlace (dotfiles), se escribe en el destino y el enlace sigue vivo.
SETTINGS = os.path.realpath(f"{CLAUDE}/settings.json")
CACHE = f"{HOME}/.cache/claude-uso"
PERFILES = f"{os.environ.get('XDG_CONFIG_HOME') or HOME + '/.config'}/claude-uso/perfiles.json"

ESFUERZOS = {"low", "medium", "high", "xhigh", "max"}
# bypassPermissions y dontAsk quedan fuera a propósito: no deberían activarse con un clic desde el escritorio.
PERMISOS = {"default", "acceptEdits", "plan", "auto"}

INFO = {
    "opus": ("Opus", True, "El más capaz, para tareas largas y difíciles"),
    "sonnet": ("Sonnet", True, "Equilibrio entre capacidad y velocidad"),
    "haiku": ("Haiku", False, "El más rápido y barato"),
    "fable": ("Fable", True, "La familia más capaz"),
}
# Respaldo si no se encuentra el binario de Claude Code.
RESPALDO = {"opus": ["5-5", "5", "4-8", "4-7"], "sonnet": ["5-5", "5", "4-6"],
            "haiku": ["5-5", "4-5"], "fable": ["5-2", "5-1", "5"]}

PERFILES_BASE = [
    {"nombre": "Rápido y barato", "model": "haiku", "effortLevel": "low", "fastMode": False},
    {"nombre": "Equilibrado", "model": "sonnet", "effortLevel": "medium", "fastMode": False},
    {"nombre": "Pesado", "model": "opus[1m]", "effortLevel": "max", "fastMode": False},
]


def binario_claude():
    rutas = os.environ.get("PATH", "").split(":") + [f"{HOME}/.local/bin", f"{HOME}/.claude/local"] \
        + glob.glob(f"{HOME}/.nvm/versions/node/*/bin") + ["/usr/local/bin", "/usr/bin"]
    exe = shutil.which("claude", path=":".join(rutas))
    if not exe:
        return None
    real = os.path.realpath(exe)
    # El paquete npm instala un lanzador JS; el ejecutable con los modelos va al lado.
    if os.path.getsize(real) < 5 << 20:
        cand = glob.glob(os.path.join(os.path.dirname(real), "..", "bin", "claude*")) \
            + glob.glob(os.path.join(os.path.dirname(real), "claude.exe"))
        cand = [c for c in cand if os.path.getsize(c) >= 5 << 20]
        real = cand[0] if cand else real
    return real


def versiones_del_binario(ruta):
    """Versiones de cada familia que conoce el Claude Code instalado, de la más nueva a la más vieja."""
    rx = re.compile(rb"claude-(opus|sonnet|haiku|fable)-(\d)(?:-(\d))?(?![\d-]\d)")
    vistas = Counter()
    with open(ruta, "rb") as f:
        resto = b""
        while bloque := f.read(16 << 20):
            buf = resto + bloque
            for m in rx.finditer(buf):
                vistas[(m.group(1).decode(), int(m.group(2)), int(m.group(3) or 0))] += 1
            resto = buf[-40:]
    out = {}
    for fam in INFO:
        # Umbral: ids que aparecen una o dos veces suelen ser texto de ejemplo, no modelos servidos.
        vs = sorted({(ma, mi) for (f, ma, mi), n in vistas.items() if f == fam and ma >= 4 and n >= 15}, reverse=True)
        if vs:
            out[fam] = [f"{ma}-{mi}" if mi else str(ma) for ma, mi in vs[:4]]
    return out


def catalogo():
    versiones = RESPALDO
    ruta = binario_claude()
    if ruta:
        clave = f"{ruta}:{os.path.getmtime(ruta)}"
        cache = f"{CACHE}/catalogo.json"
        try:
            with open(cache) as f:
                guardado = json.load(f)
            if guardado.get("clave") != clave:
                raise ValueError
            versiones = guardado["versiones"]
        except (OSError, ValueError, KeyError):
            try:
                versiones = {**RESPALDO, **versiones_del_binario(ruta)}
                os.makedirs(CACHE, exist_ok=True)
                with open(cache, "w") as f:
                    json.dump({"clave": clave, "versiones": versiones}, f)
            except OSError:
                pass
    return [{"m": fam, "t": titulo, "ctx": ctx, "d": t(d),
             "versiones": [{"v": v, "t": v.replace("-", ".")} for v in versiones.get(fam, [])]}
            for fam, (titulo, ctx, d) in INFO.items() if versiones.get(fam)]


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
    for fam in INFO:
        if base == fam:
            return {"familia": fam, "version": None, "es1m": es1m}
        m = re.match(rf"claude-{fam}-(\d+(?:-\d)?)(?:-\d{{8}})?$", base)
        if m:
            return {"familia": fam, "version": m.group(1), "es1m": es1m}
    return {"familia": base, "version": None, "es1m": es1m}


def ultima_respuesta(path):
    """Modelo, esfuerzo y modo de la última respuesta de un transcript."""
    try:
        with open(path, "rb") as f:
            f.seek(max(0, os.path.getsize(path) - 512 * 1024))
            lineas = f.read().decode(errors="ignore").splitlines()
    except OSError:
        return None
    for linea in reversed(lineas):
        if '"model"' not in linea:
            continue
        try:
            d = json.loads(linea)
        except json.JSONDecodeError:
            continue
        model = (d.get("message") or {}).get("model") or ""
        # <synthetic> son mensajes que Claude Code genera sin llamar a la API.
        if model and not model.startswith("<"):
            usage = d["message"].get("usage") or {}
            return {"id": model, "nombre": nombre(model), "effort": d.get("effort"),
                    "rapido": usage.get("speed") == "fast"}
    return None


def en_uso():
    archivos = glob.glob(f"{CLAUDE}/projects/*/*.jsonl")
    return ultima_respuesta(max(archivos, key=os.path.getmtime)) if archivos else None


def cargar_json(ruta, defecto):
    try:
        with open(ruta) as f:
            return json.load(f)
    except FileNotFoundError:
        return defecto


def guardar_json(ruta, datos):
    os.makedirs(os.path.dirname(ruta), exist_ok=True)
    # Escritura atómica: Claude Code relee settings.json en caliente y no debe ver un archivo a medias.
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(ruta), prefix=".tmp-")
    with os.fdopen(fd, "w") as f:
        json.dump(datos, f, indent=2, ensure_ascii=False)
        f.write("\n")
    if os.path.exists(ruta):
        os.chmod(tmp, os.stat(ruta).st_mode & 0o777)
    os.replace(tmp, ruta)


def perfiles():
    return [{**p, "nombre": t(p["nombre"]), "propio": False} for p in PERFILES_BASE] \
        + [{**p, "propio": True} for p in cargar_json(PERFILES, [])]


def estado(s):
    model = s.get("model") or ""
    return {
        "model": model or None,
        "effort": s.get("effortLevel"),
        "fast": s.get("fastMode") is True,
        "permisos": (s.get("permissions") or {}).get("defaultMode"),
        **analizar(model),
        "enUso": en_uso(),
        "familias": catalogo(),
        "perfiles": perfiles(),
    }


def fijar(pares):
    s = cargar_json(SETTINGS, {})
    for par in pares:
        clave, _, valor = par.partition("=")
        if clave == "effortLevel" and valor and valor not in ESFUERZOS:
            return {"error": f"esfuerzo desconocido: {valor}"}
        if clave == "defaultMode":
            if valor and valor not in PERMISOS:
                return {"error": f"modo de permisos no permitido: {valor}"}
            perm = s.setdefault("permissions", {})
            if valor:
                perm["defaultMode"] = valor
            else:
                perm.pop("defaultMode", None)
                if not perm:
                    s.pop("permissions")
            continue
        if clave == "fastMode":
            valor = valor in ("1", "true")
        if clave not in ("model", "effortLevel", "fastMode"):
            return {"error": f"clave desconocida: {clave}"}
        if valor:
            s[clave] = valor
        else:
            s.pop(clave, None)
    guardar_json(SETTINGS, s)
    return estado(s)


def perfil_guardar():
    s = cargar_json(SETTINGS, {})
    a = analizar(s.get("model") or "")
    fam = INFO.get(a["familia"], (a["familia"] or t("Por defecto"),))[0]
    ver = a["version"].replace("-", ".") if a["version"] else ""
    nombre_p = " ".join(x for x in (fam, ver, "1M" if a["es1m"] else "", s.get("effortLevel") or "") if x)
    propios = [p for p in cargar_json(PERFILES, []) if p["nombre"] != nombre_p]
    propios.append({"nombre": nombre_p, "model": s.get("model") or "", "effortLevel": s.get("effortLevel") or "",
                    "fastMode": s.get("fastMode") is True,
                    "defaultMode": (s.get("permissions") or {}).get("defaultMode") or ""})
    guardar_json(PERFILES, propios)
    return estado(s)


def perfil_quitar(nombre_p):
    guardar_json(PERFILES, [p for p in cargar_json(PERFILES, []) if p["nombre"] != nombre_p])
    return estado(cargar_json(SETTINGS, {}))


def main():
    accion, args = (sys.argv[1] if len(sys.argv) > 1 else "leer"), sys.argv[2:]
    try:
        if accion == "fijar":
            r = fijar(args)
        elif accion == "perfil-guardar":
            r = perfil_guardar()
        elif accion == "perfil-quitar":
            r = perfil_quitar(args[0])
        else:
            r = estado(cargar_json(SETTINGS, {}))
    except (OSError, json.JSONDecodeError) as e:
        r = {"error": str(e)}
    print(json.dumps(r, ensure_ascii=False))


if __name__ == "__main__":
    main()

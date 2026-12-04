#!/usr/bin/env python3
import json, os, sys, time, glob, subprocess, urllib.request, urllib.error
from datetime import datetime, timedelta, timezone
from collections import defaultdict

HOME = os.path.expanduser("~")
CLAUDE = os.environ.get("CLAUDE_CONFIG_DIR") or f"{HOME}/.claude"
CRED = f"{CLAUDE}/.credentials.json"
CACHE = f"{HOME}/.cache/claude-uso"
DIAS = 7
os.makedirs(CACHE, exist_ok=True)


def limites():
    ruta = f"{CACHE}/limites.json"
    previo = {}
    if os.path.exists(ruta):
        with open(ruta) as f:
            previo = json.load(f)
        # Endpoint no documentado y con rate limit: tras un error, esperar más antes de reintentar.
        if time.time() - os.path.getmtime(ruta) < previo.get("espera", 120):
            return previo
    try:
        with open(CRED) as f:
            oauth = json.load(f)["claudeAiOauth"]
        req = urllib.request.Request(
            "https://api.anthropic.com/api/oauth/usage",
            headers={"Authorization": "Bearer " + oauth["accessToken"],
                     "anthropic-beta": "oauth-2025-04-20", "User-Agent": "claude-uso-widget"})
        d = json.loads(urllib.request.urlopen(req, timeout=8).read())
        out = {"plan": oauth.get("subscriptionType", "?"), "ok": True, "hora": int(time.time())}
        for k in ("five_hour", "seven_day", "seven_day_opus", "seven_day_sonnet"):
            v = d.get(k)
            if v:
                out[k] = {"pct": v.get("utilization_precise", v.get("utilization", 0)), "reset": v.get("resets_at")}
    except Exception as e:
        espera = min(previo.get("espera", 120) * 2, 1800) if previo.get("error") else 300
        if isinstance(e, FileNotFoundError):
            error = "Inicia sesión en Claude Code (claude → /login)"
        elif isinstance(e, urllib.error.HTTPError) and e.code == 401:
            # Claude Code renueva el token al usarse; renovarlo aquí rotaría el refresh token y lo desloguearía.
            error = "Abre Claude Code para renovar la sesión"
        elif isinstance(e, urllib.error.HTTPError) and e.code == 429:
            error = "Demasiadas consultas, reintento en unos minutos"
            try:
                espera = max(espera, int(e.headers.get("Retry-After", 0)))
            except ValueError:
                pass
        elif isinstance(e, urllib.error.HTTPError):
            error = f"HTTP {e.code}"
        else:
            error = str(e)[:80]
        # Mostrar los últimos valores buenos (marcados como viejos) antes que nada.
        out = {**previo, "error": error, "espera": espera} if previo.get("five_hour") else {"ok": False, "error": error, "espera": espera}
        if previo.get("five_hour"):
            out["ok"] = True
            out["viejo"] = True
            out["hora"] = previo.get("hora") or int(os.path.getmtime(ruta))
    with open(ruta, "w") as f:
        json.dump(out, f)
    return out


def local():
    hoy = datetime.now().date()
    desde = hoy - timedelta(days=DIAS - 1)
    limite_mtime = time.time() - DIAS * 86400 - 86400
    vistos = set()
    dias = defaultdict(lambda: {"tok": 0, "out": 0, "cache": 0, "msgs": 0})
    sesiones, modelos, proyectos = set(), defaultdict(int), defaultdict(int)
    for path in glob.glob(f"{CLAUDE}/projects/*/**/*.jsonl", recursive=True):
        if os.path.getmtime(path) < limite_mtime:
            continue
        with open(path, errors="ignore") as f:
            for linea in f:
                if '"usage"' not in linea:
                    continue
                try:
                    d = json.loads(linea)
                    m = d["message"]
                    u = m["usage"]
                except (ValueError, KeyError, TypeError):
                    continue
                # Cada bloque de contenido repite el mismo usage; sesiones reanudadas copian historial.
                clave = (m.get("id"), d.get("requestId"))
                if clave in vistos:
                    continue
                vistos.add(clave)
                ts = datetime.fromisoformat(d["timestamp"].replace("Z", "+00:00")).astimezone().date()
                if ts < desde:
                    continue
                tok = u.get("input_tokens", 0) + u.get("cache_creation_input_tokens", 0) + u.get("output_tokens", 0)
                dd = dias[ts.isoformat()]
                dd["tok"] += tok
                dd["out"] += u.get("output_tokens", 0)
                dd["cache"] += u.get("cache_read_input_tokens", 0)
                dd["msgs"] += 1
                if ts == hoy:
                    sesiones.add(d.get("sessionId"))
                    modelos[(m.get("model") or "?").replace("claude-", "")] += 1
                    proyectos[os.path.basename(d.get("cwd") or "?") or "/"] += tok
    serie = [{"fecha": (desde + timedelta(days=i)).isoformat(),
              **dias[(desde + timedelta(days=i)).isoformat()]} for i in range(DIAS)]
    return {
        "hoy": {**dias[hoy.isoformat()], "sesiones": len(sesiones)},
        "semana": {"tok": sum(x["tok"] for x in serie), "msgs": sum(x["msgs"] for x in serie)},
        "dias": serie,
        "modelos": sorted(modelos.items(), key=lambda x: -x[1])[:3],
        "proyectos": sorted(proyectos.items(), key=lambda x: -x[1])[:3],
    }


def ancestros(pid):
    vistos = []
    while pid > 1 and len(vistos) < 40:
        vistos.append(pid)
        try:
            with open(f"/proc/{pid}/stat") as f:
                pid = int(f.read().rsplit(")", 1)[1].split()[1])
        except OSError:
            break
    return vistos


def titulo(sid):
    for path in glob.glob(f"{CLAUDE}/projects/*/{sid}.jsonl"):
        with open(path, "rb") as f:
            f.seek(max(0, os.path.getsize(path) - 400_000))
            cola = f.read().decode(errors="ignore")
        for linea in reversed(cola.splitlines()):
            if '"ai-title"' in linea:
                try:
                    return json.loads(linea)["aiTitle"]
                except (ValueError, KeyError):
                    pass
    return None


def ventanas_wm():
    try:
        if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
            r = subprocess.run(["hyprctl", "-j", "clients"], capture_output=True, timeout=2)
            return [{"id": w["address"], "pid": w.get("pid"), "title": w.get("title"),
                     "is_focused": w.get("focusHistoryID") == 0} for w in json.loads(r.stdout)]
        return json.loads(subprocess.run(["niri", "msg", "-j", "windows"], capture_output=True, timeout=2).stdout)
    except Exception:
        return []


def sesiones():
    ventanas = ventanas_wm()
    out = []
    for path in glob.glob(f"{CLAUDE}/sessions/*.json"):
        try:
            with open(path) as f:
                s = json.load(f)
            with open(f"/proc/{s['pid']}/comm") as f:
                if "claude" not in f.read():
                    continue
        except (OSError, ValueError, KeyError):
            continue
        t = titulo(s["sessionId"]) or s.get("name") or "sesión"
        cadena = ancestros(s["pid"])
        candidatas = [w for w in ventanas if w.get("pid") in cadena]
        # Terminales tipo Ptyxis usan un solo proceso para todas sus ventanas: desempatar por título.
        elegida = next((w for w in candidatas if t in (w.get("title") or "")), None) \
            or next((w for w in candidatas if "claude" in (w.get("title") or "").lower()), None) \
            or (candidatas[0] if len(candidatas) == 1 else None)
        estado, herramienta = s.get("status", "?"), None
        try:
            with open(f"{CACHE}/permisos/{s['sessionId']}") as f:
                estado, herramienta = "permiso", json.load(f).get("herramienta")
        except (OSError, ValueError):
            pass
        out.append({
            "pid": s["pid"], "titulo": t, "estado": estado, "herramienta": herramienta, "sid": s["sessionId"],
            "proyecto": os.path.basename(s.get("cwd", "")) or "/",
            "cwd": s.get("cwd", HOME),
            "desde": s.get("statusUpdatedAt") or s.get("startedAt"),
            "ventana": elegida["id"] if elegida else None,
            "enfocada": bool(elegida and elegida.get("is_focused")),
            "app": s.get("entrypoint", "cli"),
        })
    orden = {"permiso": 0, "busy": 1}
    return sorted(out, key=lambda x: (orden.get(x["estado"], 1), -(x["desde"] or 0)))


def proyectos(activas):
    rutas = {}
    for path in glob.glob(f"{CLAUDE}/projects/*/*.jsonl"):
        mt = os.path.getmtime(path)
        if time.time() - mt > 30 * 86400:
            continue
        with open(path, errors="ignore") as f:
            for _, linea in zip(range(30), f):
                if '"cwd"' in linea:
                    try:
                        cwd = json.loads(linea)["cwd"]
                    except (ValueError, KeyError):
                        continue
                    rutas[cwd] = max(rutas.get(cwd, 0), mt)
                    break
    for s in activas:
        rutas[s["cwd"]] = time.time()
    vivos = {s["cwd"] for s in activas}
    out = [{"nombre": os.path.basename(r) or r, "ruta": r, "activo": r in vivos, "cambios": cambios_git(r)}
           for r, _ in sorted(rutas.items(), key=lambda x: -x[1])[:6] if os.path.isdir(r)]
    return out


def cambios_git(ruta):
    try:
        r = subprocess.run(["git", "-C", ruta, "status", "--porcelain"], capture_output=True, text=True, timeout=3)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return len(r.stdout.splitlines()) if r.returncode == 0 else None


def primera_peticion(path):
    with open(path, errors="ignore") as f:
        for _, linea in zip(range(400), f):
            if '"type":"user"' not in linea:
                continue
            try:
                c = json.loads(linea)["message"]["content"]
            except (ValueError, KeyError, TypeError):
                continue
            if isinstance(c, list):
                c = next((b.get("text", "") for b in c if isinstance(b, dict) and b.get("type") == "text"), "")
            c = " ".join(str(c).split())
            # Los envoltorios de comandos y recordatorios del sistema empiezan con etiquetas.
            if c and not c.startswith("<"):
                return c[:70]
    return None


def historial(activas, n=8):
    vivas = {s["sid"] for s in activas}
    archivos = sorted(glob.glob(f"{CLAUDE}/projects/*/*.jsonl"), key=os.path.getmtime, reverse=True)
    out = []
    for path in archivos:
        sid = os.path.basename(path)[:-6]
        if sid in vivas:
            continue
        cwd = None
        with open(path, errors="ignore") as f:
            for _, linea in zip(range(30), f):
                if '"cwd"' in linea:
                    try:
                        cwd = json.loads(linea)["cwd"]
                        break
                    except (ValueError, KeyError):
                        pass
        t = titulo(sid) or primera_peticion(path)
        # Sesiones sin título suelen ser aperturas vacías: no vale la pena retomarlas.
        if not t or not cwd or not os.path.isdir(cwd):
            continue
        out.append({"sid": sid, "titulo": t, "ruta": cwd, "proyecto": os.path.basename(cwd) or "/",
                    "fecha": int(os.path.getmtime(path) * 1000)})
        if len(out) >= n:
            break
    return out


if "--sesiones" in sys.argv:
    print(json.dumps(sesiones()))
    sys.exit()


_activas = sesiones()
_proyectos, _historial = proyectos(_activas), historial(_activas)
# El buscador de DMS crea y destruye su plugin en cada consulta: lee esta copia en vez de lanzar procesos.
with open(f"{CACHE}/lanzador.json", "w") as f:
    json.dump({"proyectos": _proyectos, "historial": _historial}, f)
print(json.dumps({"limites": limites(), "proyectos_recientes": _proyectos, "historial": _historial, **local(), "actualizado": datetime.now().strftime("%H:%M")}))

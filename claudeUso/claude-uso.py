#!/usr/bin/env python3
import json, locale, os, re, sys, time, glob, subprocess, urllib.request, urllib.error
from datetime import datetime, timedelta, timezone
from collections import defaultdict

HOME = os.path.expanduser("~")
CLAUDE = os.environ.get("CLAUDE_CONFIG_DIR") or f"{HOME}/.claude"
CRED = f"{CLAUDE}/.credentials.json"
CACHE = f"{HOME}/.cache/claude-uso"
DIAS = 7
try:
    locale.setlocale(locale.LC_TIME, "")  # "mar 18:00" en vez de "Tue 18:00"
except locale.Error:
    pass
os.makedirs(CACHE, exist_ok=True)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from modelo import ultima_respuesta  # noqa: E402  (python -I no agrega la carpeta del script al path)
from idioma import t  # noqa: E402

# US$ por millón de tokens: entrada, salida, lectura de caché. Precios de la API (2026-11); con plan Pro/Max
# no se cobran, sirven para comparar. Escritura de caché: 1,25× la entrada (5 min) o 2× (1 h).
PRECIOS = {
    "fable-5-2": (8, 40, 0.20), "fable-5-1": (10, 50, 1.0), "fable-5": (10, 50, 1.0),
    "opus-5-5": (4, 20, 0.20), "opus-5": (5, 25, 0.5), "opus-4-8": (5, 25, 0.5), "opus-4-7": (5, 25, 0.5),
    "opus-4-6": (5, 25, 0.5), "opus-4-5": (5, 25, 0.5), "opus-4-1": (15, 75, 1.5), "opus-4": (15, 75, 1.5),
    "sonnet-5-5": (2, 10, 0.10), "sonnet-5": (2, 10, 0.2), "sonnet-4-6": (3, 15, 0.3), "sonnet-4-5": (3, 15, 0.3),
    "sonnet-4": (3, 15, 0.3), "haiku-5-5": (0.10, 0.50, 0.01), "haiku-4-5": (1, 5, 0.1),
}
VENTANAS = {"five_hour": 5 * 3600, "seven_day": 7 * 86400, "seven_day_opus": 7 * 86400, "seven_day_sonnet": 7 * 86400}
UMBRALES = (80, 95)
ICONO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "clawd.png")


def costo(model, u):
    clave = re.sub(r"^claude-|-\d{8}$", "", model or "")
    precio = PRECIOS.get(clave)
    if not precio:
        return 0.0
    ent, sal, lect = precio
    escritura = u.get("cache_creation") or {}
    e5 = escritura.get("ephemeral_5m_input_tokens", 0)
    e1h = escritura.get("ephemeral_1h_input_tokens", 0)
    if not escritura:
        e5 = u.get("cache_creation_input_tokens", 0)
    prompt = u.get("input_tokens", 0) + u.get("cache_read_input_tokens", 0) + e5 + e1h
    mult = 2 if u.get("speed") == "fast" else 1
    # Haiku 5.5 cobra 5× los prompts de más de 100K tokens.
    if clave == "haiku-5-5" and prompt > 100_000:
        mult *= 5
    return mult * (u.get("input_tokens", 0) * ent + u.get("output_tokens", 0) * sal
                   + u.get("cache_read_input_tokens", 0) * lect + e5 * ent * 1.25 + e1h * ent * 2) / 1e6


def proyeccion(lim, ventana):
    """Hora en que se agota el límite si se sigue al ritmo medio de la ventana; None si alcanza hasta el reinicio."""
    try:
        reset = datetime.fromisoformat(lim["reset"].replace("Z", "+00:00")).timestamp()
    except (KeyError, TypeError, ValueError, AttributeError):
        return None
    transcurrido = time.time() - (reset - ventana)
    pct = lim.get("pct") or 0
    if pct < 5 or transcurrido < 600 or pct >= 100:
        return None
    agota = reset - ventana + transcurrido * 100 / pct
    return datetime.fromtimestamp(agota, timezone.utc).isoformat() if agota < reset else None


def alertas(lims):
    """Notifica al cruzar 80 % y 95 % y cuando el ritmo actual agota el límite antes del reinicio; una vez por ventana."""
    if not lims.get("ok") or lims.get("viejo"):
        return
    ruta = f"{CACHE}/alertas.json"
    try:
        with open(ruta) as f:
            enviadas = json.load(f)
    except (OSError, ValueError):
        enviadas = {}
    ahora = time.time()
    enviadas = {k: t for k, t in enviadas.items() if ahora - t < 8 * 86400}
    nombres = {k: t(v) for k, v in {"five_hour": "sesión de 5 h", "seven_day": "semana",
                                    "seven_day_opus": "semana de Opus", "seven_day_sonnet": "semana de Sonnet"}.items()}
    nuevas = []
    for k, lim in lims.items():
        if k not in VENTANAS or not isinstance(lim, dict):
            continue
        pct = lim.get("pct") or 0
        cruzado = max((u for u in UMBRALES if pct >= u), default=None)
        if cruzado:
            nuevas.append((f"{k}:{lim.get('reset')}:{cruzado}",
                           t("Claude: {pct} % de la {lim}", pct=round(pct), lim=nombres[k]),
                           t("Reinicia {hora}", hora=hora_local(lim.get("reset")))))
        if lim.get("agota") and pct >= 50:
            nuevas.append((f"{k}:{lim.get('reset')}:agota",
                           t("Claude: la {lim} se agota a las {hora}", lim=nombres[k], hora=hora_local(lim["agota"])),
                           t("Al ritmo actual ({pct} %) no alcanza hasta el reinicio ({hora}).",
                             pct=round(pct), hora=hora_local(lim.get("reset")))))
    for clave, titulo, cuerpo in nuevas:
        # Un umbral más alto en la misma ventana reemplaza al aviso del más bajo: no se manda el de 80 si ya pasó 95.
        if clave in enviadas:
            continue
        enviadas[clave] = ahora
        subprocess.Popen(["notify-send", "-a", "Claude", "-i", ICONO, titulo, cuerpo],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with open(ruta, "w") as f:
        json.dump(enviadas, f)


def hora_local(iso):
    try:
        d = datetime.fromisoformat(iso.replace("Z", "+00:00")).astimezone()
    except (AttributeError, ValueError):
        return "?"
    return d.strftime("%H:%M") if d.date() == datetime.now().date() else d.strftime("%a %H:%M")


def con_proyeccion(lims):
    out = dict(lims)
    for k, ventana in VENTANAS.items():
        if isinstance(out.get(k), dict):
            out[k] = {**out[k], "agota": proyeccion(out[k], ventana)}
    return out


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
            error = t("Inicia sesión en Claude Code (claude → /login)")
        elif isinstance(e, urllib.error.HTTPError) and e.code == 401:
            # Claude Code renueva el token al usarse; renovarlo aquí rotaría el refresh token y lo desloguearía.
            error = t("Abre Claude Code para renovar la sesión")
        elif isinstance(e, urllib.error.HTTPError) and e.code == 429:
            error = t("Demasiadas consultas, reintento en unos minutos")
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
    dias = defaultdict(lambda: {"tok": 0, "out": 0, "cache": 0, "msgs": 0, "usd": 0.0})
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
                dd["usd"] += costo(m.get("model"), u)
                if ts == hoy:
                    sesiones.add(d.get("sessionId"))
                    modelos[(m.get("model") or "?").replace("claude-", "")] += 1
                    proyectos[os.path.basename(d.get("cwd") or "?") or "/"] += tok
    serie = [{"fecha": (desde + timedelta(days=i)).isoformat(),
              **dias[(desde + timedelta(days=i)).isoformat()]} for i in range(DIAS)]
    return {
        "hoy": {**dias[hoy.isoformat()], "sesiones": len(sesiones)},
        "semana": {"tok": sum(x["tok"] for x in serie), "msgs": sum(x["msgs"] for x in serie),
                   "usd": sum(x["usd"] for x in serie)},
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
        titulo_s = titulo(s["sessionId"]) or s.get("name") or t("sesión")
        cadena = ancestros(s["pid"])
        candidatas = [w for w in ventanas if w.get("pid") in cadena]
        # Terminales tipo Ptyxis usan un solo proceso para todas sus ventanas: desempatar por título.
        elegida = next((w for w in candidatas if titulo_s in (w.get("title") or "")), None) \
            or next((w for w in candidatas if "claude" in (w.get("title") or "").lower()), None) \
            or (candidatas[0] if len(candidatas) == 1 else None)
        estado, herramienta = s.get("status", "?"), None
        try:
            with open(f"{CACHE}/permisos/{s['sessionId']}") as f:
                estado, herramienta = "permiso", json.load(f).get("herramienta")
        except (OSError, ValueError):
            pass
        trans = glob.glob(f"{CLAUDE}/projects/*/{s['sessionId']}.jsonl")
        ult = ultima_respuesta(trans[0]) if trans else None
        out.append({
            "modelo": ult["nombre"] if ult else None,
            "effort": ult["effort"] if ult else None,
            "rapido": bool(ult and ult["rapido"]),
            "pid": s["pid"], "titulo": titulo_s, "estado": estado, "herramienta": herramienta, "sid": s["sessionId"],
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
        tit = titulo(sid) or primera_peticion(path)
        # Sesiones sin título suelen ser aperturas vacías: no vale la pena retomarlas.
        if not tit or not cwd or not os.path.isdir(cwd):
            continue
        out.append({"sid": sid, "titulo": tit, "ruta": cwd, "proyecto": os.path.basename(cwd) or "/",
                    "fecha": int(os.path.getmtime(path) * 1000)})
        if len(out) >= n:
            break
    return out


if "--sesiones" in sys.argv:
    print(json.dumps(sesiones()))
    sys.exit()

if "--waybar" in sys.argv:
    # Módulo custom de Waybar: "return-type": "json". Mismo caché de límites que el widget.
    lims = con_proyeccion(limites())
    alertas(lims)
    cinco, semana = lims.get("five_hour") or {}, lims.get("seven_day") or {}
    pct = round(cinco.get("pct") or 0)
    lineas = [t("Sesión (5 h): {pct} % · reinicia {hora}", pct=pct, hora=hora_local(cinco.get("reset")))] if cinco else []
    if semana:
        lineas.append(t("Semana: {pct} % · reinicia {hora}", pct=round(semana.get("pct") or 0),
                        hora=hora_local(semana.get("reset"))))
    for nombre_lim, lim in (("sesión", cinco), ("semana", semana)):
        if lim.get("agota"):
            lineas.append(t("Al ritmo actual la {lim} se agota a las {hora}", lim=t(nombre_lim), hora=hora_local(lim["agota"])))
    if lims.get("error"):
        lineas.append(lims["error"])
    print(json.dumps({"text": f"Claude {pct}%" if cinco else "Claude ?", "tooltip": "\n".join(lineas),
                      "percentage": pct, "class": "critico" if pct >= 90 else "alto" if pct >= 70 else "ok"}))
    sys.exit()


_activas = sesiones()
_proyectos, _historial = proyectos(_activas), historial(_activas)
# El buscador de DMS crea y destruye su plugin en cada consulta: lee esta copia en vez de lanzar procesos.
with open(f"{CACHE}/lanzador.json", "w") as f:
    json.dump({"proyectos": _proyectos, "historial": _historial}, f)
_limites = con_proyeccion(limites())
alertas(_limites)
print(json.dumps({"limites": _limites, "proyectos_recientes": _proyectos, "historial": _historial, **local(), "actualizado": datetime.now().strftime("%H:%M")}))

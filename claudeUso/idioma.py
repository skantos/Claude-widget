"""Textos que generan los scripts: en español, o en inglés si el locale no es español (mismo criterio que I18n.js)."""
import os

EN = {
    "Inicia sesión en Claude Code (claude → /login)": "Sign in to Claude Code (claude → /login)",
    "Abre Claude Code para renovar la sesión": "Open Claude Code to renew the session",
    "Demasiadas consultas, reintento en unos minutos": "Too many requests, retrying in a few minutes",
    "sesión": "session",
    "sesión de 5 h": "5-hour session", "semana": "week", "semana de Opus": "Opus week", "semana de Sonnet": "Sonnet week",
    "Claude: {pct} % de la {lim}": "Claude: {pct}% of the {lim}", "Reinicia {hora}": "Resets {hora}",
    "Claude: la {lim} se agota a las {hora}": "Claude: the {lim} runs out at {hora}",
    "Al ritmo actual ({pct} %) no alcanza hasta el reinicio ({hora}).":
        "At this pace ({pct}%) it won't last until the reset ({hora}).",
    "Sesión (5 h): {pct} % · reinicia {hora}": "Session (5 h): {pct}% · resets {hora}",
    "Semana: {pct} % · reinicia {hora}": "Week: {pct}% · resets {hora}",
    "Al ritmo actual la {lim} se agota a las {hora}": "At this pace the {lim} runs out at {hora}",
    "El más capaz, para tareas largas y difíciles": "Most capable, for long and hard tasks",
    "Equilibrio entre capacidad y velocidad": "Balance of capability and speed",
    "El más rápido y barato": "Fastest and cheapest", "La familia más capaz": "The most capable family",
    "Rápido y barato": "Fast and cheap", "Equilibrado": "Balanced", "Pesado": "Heavy", "Por defecto": "Default",
    "No parece un link de GitHub": "That doesn't look like a GitHub link",
    "El portapapeles está vacío": "The clipboard is empty",
    "Repo o rama no encontrados (¿es privado?)": "Repo or branch not found (is it private?)",
    "GitHub respondió {code}": "GitHub responded {code}", "El repo pesa más de 50 MB": "The repo is larger than 50 MB",
    "El repo trae rutas no seguras": "The repo contains unsafe paths",
    "La skill no tiene un nombre válido": "The skill doesn't have a valid name",
    "No existe la carpeta {ruta} en el repo": "Folder {ruta} doesn't exist in the repo",
    "No encontré ningún SKILL.md en ese link": "No SKILL.md found at that link",
    "Nombre inválido": "Invalid name", "Esa skill no está instalada": "That skill isn't installed",
    "Acción desconocida": "Unknown action",
}

_locale = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "es"
_dic = {} if _locale.startswith("es") else EN


def t(s, **kw):
    s = _dic.get(s, s)
    return s.format(**kw) if kw else s

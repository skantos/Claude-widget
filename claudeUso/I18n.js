.pragma library

// Textos de la interfaz: se escriben en español y se traducen si el locale no es español (LANG / LC_ALL).
// Para agregar un idioma: otro diccionario como EN y elegirlo en `dic`.

const EN = {
    "Uso": "Usage", "Sesiones": "Sessions", "Historial": "History", "Modelo": "Model",
    "Sesión (5 h)": "Session (5 h)", "Semana": "Week", "Semana · Opus": "Week · Opus",
    "reinicia %1 · en %2": "resets %1 · in %2", "Al ritmo actual se agota a las %1": "At this pace it runs out at %1",
    "Datos de las %1 · %2": "Data from %1 · %2", "Límites no disponibles: %1": "Limits unavailable: %1",
    "Claude Code · hoy en este PC": "Claude Code · today on this PC",
    "tokens": "tokens", "caché": "cache", "respuestas": "responses", "sesiones": "sessions",
    "ahora": "now",
    "Sin sesiones abiertas": "No open sessions",
    "%1 pide permiso · ": "%1 needs permission · ", "%1 trabajando · %2 esperándote": "%1 working · %2 waiting for you",
    "Trabajando": "Working", "Necesita permiso": "Needs permission", "Esperándote": "Waiting for you",
    "Necesita tu atención": "Needs your attention", "esfuerzo %1": "effort %1", "rápido": "fast", "normal": "normal",
    "Nuevo chat": "New chat", "¿Qué hacemos? (opcional) → elige proyecto": "What should we do? (optional) → pick a project",
    "Chats anteriores · clic para continuar": "Previous chats · click to continue",
    "Sin chats anteriores": "No previous chats", "hace %1": "%1 ago",
    "Instala skills de Claude Code con el link de GitHub del repo o de su carpeta.":
        "Install Claude Code skills from the GitHub link of a repo or one of its folders.",
    "Pega aquí el link de GitHub  ↵": "Paste the GitHub link here  ↵",
    "Ctrl+V y Enter · Esc para cerrar": "Ctrl+V and Enter · Esc to close",
    "Instalando…": "Installing…", "Instalar": "Install", "Pegar link e instalar": "Paste link and install",
    "%1 actualizada": "%1 updated", "%1 instalada": "%1 installed",
    " · disponible en sesiones nuevas": " · available in new sessions", "Quitada: %1": "Removed: %1",
    "Este repo trae %1 skills · elige una": "This repo has %1 skills · pick one",
    "Instaladas (%1)": "Installed (%1)", "Aún no tienes skills instaladas": "No skills installed yet",
    "Cancelar": "Cancel", "Clic de nuevo en el ícono para quitarla": "Click the icon again to remove it",
    "Por defecto": "Default", "Aceptar ediciones": "Accept edits", "Plan": "Plan", "Auto": "Auto",
    "Última respuesta: %1": "Last response: %1", "aplica a sesiones nuevas": "applies to new sessions",
    "Perfiles": "Profiles", "¿Quitar? ✕": "Remove? ✕", "+ Guardar actual": "+ Save current",
    "Versión": "Version", "Última": "Latest", "Contexto": "Context", "Estándar": "Standard",
    "Esfuerzo": "Effort", "Bajo": "Low", "Medio": "Medium", "Alto": "High", "Muy alto": "Very high", "Máx": "Max",
    "Velocidad": "Speed", "Normal": "Normal", "Rápido": "Fast", "Permisos": "Permissions",
    "auto": "auto", "bajo": "low", "medio": "medium", "alto": "high", "muy alto": "very high", "máx": "max",
    "Claude necesita tu permiso": "Claude needs your permission", "Claude terminó": "Claude finished",
    "Ir a la sesión": "Go to session", "Claude en %1: %2": "Claude in %1: %2", "Nuevo chat en %1": "New chat in %1",
    "Continuar: %1": "Continue: %1", "%1 sin commitear": "%1 uncommitted",
};

const dic = Qt.locale().name.startsWith("es") ? null : EN;

function t(s, ...args) {
    let r = (dic && dic[s]) || s;
    args.forEach((a, i) => r = r.replace("%" + (i + 1), a));
    return r;
}

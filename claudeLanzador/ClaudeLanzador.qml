import QtQuick
import Quickshell
import "../claudeUso/I18n.js" as I18n
import Quickshell.Io

Item {
    id: root

    property var pluginService: null
    property string trigger: "c "

    signal itemsChanged

    FileView {
        id: cache
        path: Quickshell.env("HOME") + "/.cache/claude-uso/lanzador.json"
        blockLoading: true
    }

    function datos() {
        try {
            return JSON.parse(cache.text());
        } catch (e) {
            return { proyectos: [], historial: [] };
        }
    }

    function getItems(query) {
        const d = datos();
        const q = (query || "").trim();
        const palabras = q.split(/\s+/);
        const primera = (palabras[0] || "").toLowerCase();
        // Si la primera palabra nombra un proyecto, el resto es la instrucción.
        const elegido = primera ? d.proyectos.find(p => p.nombre.toLowerCase().includes(primera)) : null;
        const prompt = elegido ? palabras.slice(1).join(" ") : q;
        const items = [];

        const orden = elegido ? [elegido, ...d.proyectos.filter(p => p !== elegido)] : d.proyectos;
        for (const p of orden) {
            items.push({
                name: prompt ? I18n.t("Claude en %1: %2", p.nombre, prompt) : I18n.t("Nuevo chat en %1", p.nombre),
                icon: "material:add_comment",
                comment: p.ruta + (p.cambios ? "  ·  ±" + I18n.t("%1 sin commitear", p.cambios) : ""),
                action: "nuevo",
                ruta: p.ruta,
                prompt: prompt,
                categories: ["Claude"]
            });
        }

        const filtro = q.toLowerCase();
        for (const h of d.historial) {
            if (filtro && !h.titulo.toLowerCase().includes(filtro) && !h.proyecto.toLowerCase().includes(primera))
                continue;
            items.push({
                name: I18n.t("Continuar: %1", h.titulo),
                icon: "material:history",
                comment: h.proyecto,
                action: "retomar",
                ruta: h.ruta,
                sid: h.sid,
                categories: ["Claude"]
            });
        }
        // El buscador re-puntúa por texto y descartaría estos ítems; _preScored fija el orden que elegimos.
        items.forEach((it, i) => it._preScored = 1000 - i);
        return items;
    }

    readonly property string accion: Qt.resolvedUrl("../claudeUso/accion.sh").toString().replace("file://", "")

    function executeItem(item) {
        if (item.action === "retomar")
            Quickshell.execDetached([accion, "retomar", item.ruta, item.sid]);
        else
            Quickshell.execDetached([accion, "abrir", item.ruta, item.prompt || ""]);
    }
}

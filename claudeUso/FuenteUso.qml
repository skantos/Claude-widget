import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    property var datos: null
    property bool cargando: false
    property var sesiones: []
    // Sólo una instancia debe avisar, si no llegan notificaciones duplicadas.
    property bool notificar: false
    property var _previos: ({})
    readonly property string icono: Qt.resolvedUrl("clawd.png").toString().replace("file://", "")

    function avisar(nuevas) {
        const previos = _previos;
        const ahora = {};
        for (const s of nuevas) {
            ahora[s.pid] = s.estado;
            if (s.enfocada || previos[s.pid] === undefined || previos[s.pid] === s.estado)
                continue;
            let titulo;
            if (s.estado === "permiso")
                titulo = "Claude necesita tu permiso" + (s.herramienta ? " · " + s.herramienta : "");
            else if (previos[s.pid] === "busy" && s.estado === "idle")
                titulo = "Claude terminó";
            else
                continue;
            Quickshell.execDetached(["bash", "-c",
                'a=$(notify-send -a Claude -i "$1" -A default="Ir a la sesión" "$2" "$3"); '
                + '[ "$a" = default ] && exec "$5" enfocar "$4"',
                "_", root.icono, titulo, s.titulo + " · " + s.proyecto, s.ventana == null ? "" : String(s.ventana), root.accion]);
        }
        _previos = ahora;
    }
    readonly property int trabajando: sesiones.filter(s => s.estado === "busy").length
    readonly property int permisos: sesiones.filter(s => s.estado === "permiso").length
    readonly property string script: Qt.resolvedUrl("claude-uso.py").toString().replace("file://", "")
    readonly property string accion: Qt.resolvedUrl("accion.sh").toString().replace("file://", "")

    function refrescar() {
        if (!proc.running) {
            cargando = true;
            proc.running = true;
        }
        cargarSkills();
    }

    function enfocar(sesion) {
        if (sesion?.ventana == null)
            return;
        Quickshell.execDetached([root.accion, "enfocar", String(sesion.ventana)]);
    }

    function nuevoChat(ruta, prompt) {
        Quickshell.execDetached([root.accion, "abrir", ruta, (prompt || "").trim()]);
    }

    function retomar(h) {
        Quickshell.execDetached([root.accion, "retomar", h.ruta, h.sid]);
    }

    Process {
        id: procSes
        command: ["python3", "-I", root.script, "--sesiones"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const nuevas = JSON.parse(text);
                    if (root.notificar)
                        root.avisar(nuevas);
                    root.sesiones = nuevas;
                } catch (e) {
                    console.warn("claudeUso sesiones:", e, text);
                }
            }
        }
    }

    // Estado busy/idle cambia en segundos: sondeo aparte, liviano.
    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!procSes.running) procSes.running = true
    }

    Process {
        id: proc
        command: ["python3", "-I", root.script]
        stdout: StdioCollector {
            onStreamFinished: {
                root.cargando = false;
                try {
                    root.datos = JSON.parse(text);
                } catch (e) {
                    console.warn("claudeUso:", e, text);
                }
            }
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refrescar()
    }

    property var skills: []
    property var skillsRes: null
    property bool skillsOcupado: false
    readonly property string scriptSkills: Qt.resolvedUrl("skills.py").toString().replace("file://", "")

    function skillsCorrer(args) {
        if (procSk.running)
            return;
        skillsOcupado = args[0] !== "listar";
        procSk.command = ["python3", "-I", root.scriptSkills].concat(args);
        procSk.running = true;
    }
    function cargarSkills() { skillsCorrer(["listar"]); }
    // Sin link se usa el portapapeles: el widget de escritorio no recibe teclado.
    function instalarSkill(link, ruta) { skillsCorrer(["instalar", link || "--portapapeles", ruta || ""]); }
    function quitarSkill(nombre) { skillsCorrer(["quitar", nombre]); }
    function olvidarSkillsRes() { skillsRes = null; }

    Process {
        id: procSk
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.skills)
                        root.skills = r.skills;
                    if (procSk.command[3] !== "listar")
                        root.skillsRes = r;
                } catch (e) {
                    console.warn("claudeUso skills:", e, text);
                }
                root.skillsOcupado = false;
            }
        }
        onExited: root.skillsOcupado = false
    }

    property var modelo: ({})
    readonly property string scriptModelo: Qt.resolvedUrl("modelo.py").toString().replace("file://", "")

    function cargarModelo() {
        if (!procMod.running) {
            procMod.command = ["python3", "-I", root.scriptModelo, "leer"];
            procMod.running = true;
        }
    }
    function fijarModelo(modelo, esfuerzo) {
        // Se ve al instante; si falla, la próxima lectura lo corrige.
        root.modelo = { model: modelo || null, effort: esfuerzo || null };
        _pendiente = ["python3", "-I", root.scriptModelo, "fijar", modelo || "", esfuerzo || ""];
        if (!procMod.running)
            _correrPendiente();
    }
    // Matar una escritura a medias dejaría temporales: los clics rápidos se encolan y gana el último.
    property var _pendiente: null
    function _correrPendiente() {
        procMod.command = _pendiente;
        _pendiente = null;
        procMod.running = true;
    }

    Process {
        id: procMod
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.error)
                        console.warn("claudeUso modelo:", r.error);
                    else
                        root.modelo = r;
                } catch (e) {
                    console.warn("claudeUso modelo:", e, text);
                }
            }
        }
        onExited: if (root._pendiente) root._correrPendiente()
    }

    // Cambios hechos desde /model en Claude Code también se reflejan.
    Timer {
        interval: 15000
        running: true
        repeat: true
        onTriggered: root.cargarModelo()
    }

    Component.onCompleted: {
        cargarSkills();
        cargarModelo();
    }
}

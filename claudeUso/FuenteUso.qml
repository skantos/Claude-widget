import QtQuick
import Quickshell
import "I18n.js" as I18n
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
                titulo = I18n.t("Claude necesita tu permiso") + (s.herramienta ? " · " + s.herramienta : "");
            else if (previos[s.pid] === "busy" && s.estado === "idle")
                titulo = I18n.t("Claude terminó");
            else
                continue;
            Quickshell.execDetached(["bash", "-c",
                'a=$(notify-send -a Claude -i "$1" -A default="$6" "$2" "$3"); '
                + '[ "$a" = default ] && exec "$5" enfocar "$4"',
                "_", root.icono, titulo, s.titulo + " · " + s.proyecto, s.ventana == null ? "" : String(s.ventana), root.accion, I18n.t("Ir a la sesión")]);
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
    // pares: ["model=opus", "effortLevel=high", ...]; cada clic cambia solo sus claves.
    function fijarModelo(pares) { _encolar(["fijar"].concat(pares)); }
    function guardarPerfil() { _encolar(["perfil-guardar"]); }
    function quitarPerfil(nombre) { _encolar(["perfil-quitar", nombre]); }
    // Matar una escritura a medias dejaría temporales: los clics rápidos se encolan en orden.
    property var _cola: []
    function _encolar(args) {
        _cola = _cola.concat([["python3", "-I", root.scriptModelo].concat(args)]);
        if (!procMod.running)
            _siguiente();
    }
    function _siguiente() {
        procMod.command = _cola[0];
        _cola = _cola.slice(1);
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
        onExited: if (root._cola.length) root._siguiente()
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

import QtQuick
import qs.Common
import qs.Widgets
import qs.Modules.Plugins
import "../claudeUso"

PluginComponent {
    id: root

    layerNamespacePlugin: "claude-uso"
    popoutWidth: 360
    popoutHeight: 0

    readonly property var lim: fuente.datos?.limites
    readonly property real pctSesion: lim?.five_hour?.pct ?? 0
    readonly property real pctSemana: lim?.seven_day?.pct ?? 0
    readonly property real pctMax: Math.max(pctSesion, pctSemana)
    readonly property color colorAviso: pctMax >= 90 ? Theme.error : pctMax >= 70 ? "#E8B04A" : "#D97757"

    FuenteUso {
        id: fuente
    }

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS
            Clawd {
                alto: 18
                activo: fuente.trabajando > 0
                alerta: fuente.permisos > 0
                color: fuente.trabajando > 0 ? "#D97757" : root.colorAviso
                anchors.verticalCenter: parent.verticalCenter
            }
            StyledText {
                visible: fuente.trabajando > 1
                text: "×" + fuente.trabajando
                font.pixelSize: Theme.fontSizeSmall - 1
                color: "#D97757"
                anchors.verticalCenter: parent.verticalCenter
            }
            StyledText {
                text: root.lim?.ok ? Math.round(root.pctSesion) + "% · " + Math.round(root.pctSemana) + "%" : "—"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceText
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: 2
            Clawd {
                alto: 18
                activo: fuente.trabajando > 0
                color: fuente.trabajando > 0 ? "#D97757" : root.colorAviso
                anchors.horizontalCenter: parent.horizontalCenter
            }
            StyledText {
                text: Math.round(root.pctSesion) + "%"
                font.pixelSize: Theme.fontSizeSmall - 1
                color: Theme.surfaceText
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    popoutContent: Component {
        PanelUso {
            width: root.popoutWidth
            conTexto: true
            opaco: true
            datos: fuente.datos
            cargando: fuente.cargando
            sesiones: fuente.sesiones
            skills: fuente.skills
            skillsRes: fuente.skillsRes
            skillsOcupado: fuente.skillsOcupado
            onInstalarSkill: (link, ruta) => fuente.instalarSkill(link, ruta)
            onQuitarSkill: nombre => fuente.quitarSkill(nombre)
            onOlvidarSkillsRes: fuente.olvidarSkillsRes()
            modelo: fuente.modelo
            onFijarModelo: pares => fuente.fijarModelo(pares)
            onGuardarPerfil: fuente.guardarPerfil()
            onQuitarPerfil: nombre => fuente.quitarPerfil(nombre)
            onRefrescar: fuente.refrescar()
            onAbrir: s => {
                root.closePopout();
                fuente.enfocar(s);
            }
            onRetomar: h => {
                root.closePopout();
                fuente.retomar(h);
            }
            onNuevo: (ruta, prompt) => {
                root.closePopout();
                fuente.nuevoChat(ruta, prompt);
            }
        }
    }
}

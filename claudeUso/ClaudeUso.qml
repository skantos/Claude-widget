import QtQuick
import qs.Common
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    minWidth: 300
    minHeight: 360
    widgetWidth: 340
    widgetHeight: 430

    FuenteUso {
        id: fuente
        notificar: true
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.cornerRadius
        color: Qt.rgba(0.08, 0.07, 0.07, 0.62)
        border.width: 1
        border.color: Qt.rgba(0.85, 0.47, 0.34, 0.45)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(0.85, 0.47, 0.34, 0.16) }
            GradientStop { position: 0.35; color: Qt.rgba(0.08, 0.07, 0.07, 0.55) }
            GradientStop { position: 1; color: Qt.rgba(0.06, 0.05, 0.05, 0.68) }
        }
    }

    PanelUso {
        anchors.fill: parent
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
        onAbrir: s => fuente.enfocar(s)
        onRetomar: h => fuente.retomar(h)
        onNuevo: (ruta, prompt) => fuente.nuevoChat(ruta, prompt)
    }
}

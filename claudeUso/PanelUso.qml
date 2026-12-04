import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets
import Quickshell
import "I18n.js" as I18n

Item {
    id: root

    // En el popout de la barra el fondo de DMS es casi transparente y sobre ventanas no se lee.
    property bool opaco: false
    Rectangle {
        visible: root.opaco
        anchors.fill: parent
        anchors.margins: -Theme.spacingS
        radius: Theme.cornerRadius
        color: Qt.rgba(0.08, 0.07, 0.07, 0.94)
        border.width: 1
        border.color: Qt.rgba(0.85, 0.47, 0.34, 0.35)
    }

    property var datos: null
    property bool cargando: false
    property var sesiones: []
    signal refrescar
    signal abrir(var sesion)
    signal nuevo(string ruta, string prompt)
    signal retomar(var sesion)
    property var skills: []
    property var skillsRes: null
    property bool skillsOcupado: false
    signal instalarSkill(string link, string ruta)
    signal quitarSkill(string nombre)
    signal olvidarSkillsRes
    property string skillPorQuitar: ""
    property var modelo: ({})
    signal fijarModelo(var pares)
    signal guardarPerfil
    signal quitarPerfil(string nombre)
    property string perfilPorQuitar: ""

    // Sólo los popouts reciben teclado; en el escritorio el campo de texto no serviría.
    property bool conTexto: false
    property int pestana: 0
    readonly property int trabajando: sesiones.filter(s => s.estado === "busy").length
    readonly property int permisos: sesiones.filter(s => s.estado === "permiso").length
    readonly property int pendientes: sesiones.length - trabajando - permisos
    implicitHeight: contenido.implicitHeight + (Theme.spacingM + 4) * 2

    readonly property color naranja: "#D97757"
    readonly property color naranjaClaro: "#EBA287"
    readonly property color vidrio: Qt.rgba(0.85, 0.47, 0.34, 0.10)

    function hace(ms) {
        const min = Math.max(0, Math.floor((Date.now() - ms) / 60000));
        if (min >= 1440) return Math.floor(min / 1440) + " d";
        return min < 1 ? I18n.t("ahora") : min < 60 ? min + " min" : Math.floor(min / 60) + " h " + (min % 60) + " min";
    }

    // Refresca los "hace X min" sin depender del sondeo.
    property real ahora: Date.now()
    Timer {
        interval: 15000
        running: true
        repeat: true
        onTriggered: root.ahora = Date.now()
    }

    function fmt(n) {
        // Un decimal sólo bajo 10: "51M" cabe en la columna, "51.0M" no.
        if (n >= 1e9) return (n / 1e9).toFixed(n < 1e10 ? 1 : 0) + "B";
        if (n >= 1e6) return (n / 1e6).toFixed(n < 1e7 ? 1 : 0) + "M";
        if (n >= 1e3) return Math.round(n / 1e3) + "k";
        return String(n ?? 0);
    }

    function usd(n) {
        n = n ?? 0;
        return n >= 100 ? Math.round(n).toString() : n.toFixed(2);
    }

    function esfuerzoTxt(e) {
        const txt = ({ "": "auto", low: "bajo", medium: "medio", high: "alto", xhigh: "muy alto", max: "máx" })[e ?? ""];
        return txt ? I18n.t(txt) : e;
    }

    function colorPct(p) {
        if (p >= 90) return Theme.error;
        if (p >= 70) return "#E8B04A";
        return root.naranja;
    }

    function reinicio(iso) {
        if (!iso) return "";
        const d = new Date(iso);
        const min = Math.max(0, Math.round((d - new Date()) / 60000));
        const falta = min >= 1440 ? Math.floor(min / 1440) + " d " + Math.floor(min % 1440 / 60) + " h"
                    : min >= 60 ? Math.floor(min / 60) + " h " + (min % 60) + " min" : min + " min";
        const cuando = min >= 1440 ? d.toLocaleString(Qt.locale(), "ddd HH:mm") : d.toLocaleTimeString(Qt.locale(), "HH:mm");
        return I18n.t("reinicia %1 · en %2", cuando, falta);
    }

    component Barra: ColumnLayout {
        property string titulo
        property var lim
        spacing: 4
        Layout.fillWidth: true
        visible: !!lim

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: titulo
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                Layout.fillWidth: true
            }
            Text {
                text: lim ? Math.round(lim.pct) + "%" : ""
                color: root.colorPct(lim?.pct ?? 0)
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Font.Bold
            }
        }
        Rectangle {
            Layout.fillWidth: true
            height: 8
            radius: 4
            color: Qt.rgba(1, 1, 1, 0.08)
            Rectangle {
                width: parent.width * Math.min(1, (lim?.pct ?? 0) / 100)
                height: parent.height
                radius: 4
                color: root.colorPct(lim?.pct ?? 0)
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }
        Text {
            text: root.reinicio(lim?.reset)
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall - 1
        }
        Text {
            visible: !!lim?.agota
            text: I18n.t("Al ritmo actual se agota a las %1", lim?.agota ? new Date(lim.agota).toLocaleTimeString(Qt.locale(), "HH:mm") : "")
            color: root.colorPct(Math.max(70, lim?.pct ?? 0))
            font.pixelSize: Theme.fontSizeSmall - 1
        }
    }

    component Chip: Rectangle {
        property string texto
        property bool sel: false
        property bool activo: true
        signal clic
        implicitWidth: chipTxt.implicitWidth + 18
        implicitHeight: 26
        radius: 13
        opacity: activo ? 1 : 0.35
        color: sel ? root.naranja : chipZona.containsMouse && activo ? Qt.rgba(0.85, 0.47, 0.34, 0.2) : root.vidrio
        border.width: 1
        border.color: Qt.rgba(0.85, 0.47, 0.34, sel ? 1 : 0.35)
        Behavior on color { ColorAnimation { duration: 120 } }
        Text {
            id: chipTxt
            anchors.centerIn: parent
            text: parent.texto
            color: parent.sel ? "white" : root.naranjaClaro
            font.pixelSize: Theme.fontSizeSmall - 1
            font.weight: Font.Medium
        }
        MouseArea {
            id: chipZona
            anchors.fill: parent
            hoverEnabled: true
            enabled: parent.activo
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clic()
        }
    }

    component Seccion: Text {
        color: Theme.surfaceVariantText
        font.pixelSize: Theme.fontSizeSmall - 1
        font.weight: Font.Medium
    }

    component Dato: ColumnLayout {
        property string valor
        property string etiqueta
        spacing: 0
        // Ancho base igual para todas: si no, RowLayout reparte según el largo de cada número.
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        Text {
            text: valor
            color: Theme.surfaceText
            font.pixelSize: Theme.fontSizeXLarge
            font.weight: Font.Bold
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Theme.fontSizeMedium
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
        }
        Text {
            text: etiqueta
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall - 1
            Layout.alignment: Qt.AlignHCenter
        }
    }

    ColumnLayout {
        id: contenido
        anchors.fill: parent
        anchors.margins: Theme.spacingM + 4
        spacing: Theme.spacingM

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Clawd {
                alto: 22
                // El GIF ya está en las filas de sesión: en la cabecera basta el pixel art.
                gif: false
                activo: root.sesiones.some(s => s.estado === "busy")
                color: root.naranja
            }
            Text {
                text: "Claude"
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Font.Bold
            }
            Rectangle {
                visible: !!root.datos?.limites?.plan
                radius: 6
                color: root.naranja
                implicitWidth: planTxt.implicitWidth + 12
                implicitHeight: planTxt.implicitHeight + 4
                Text {
                    id: planTxt
                    anchors.centerIn: parent
                    text: (root.datos?.limites?.plan ?? "").toUpperCase()
                    color: Theme.surfaceContainer
                    font.pixelSize: Theme.fontSizeSmall - 2
                    font.weight: Font.Bold
                }
            }
            Item { Layout.fillWidth: true }
            Text {
                text: root.cargando ? "…" : (root.datos?.actualizado ?? "")
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall - 1
            }
            DankIcon {
                name: "refresh"
                size: 18
                color: refrescoArea.containsMouse ? root.naranja : Theme.surfaceVariantText
                MouseArea {
                    id: refrescoArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.refrescar()
                }
            }
        }

        Row {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: [{ t: I18n.t("Uso"), i: "monitoring" }, { t: I18n.t("Sesiones"), i: "forum" }, { t: I18n.t("Historial"), i: "history" }, { t: "Skills", i: "extension" }, { t: I18n.t("Modelo"), i: "psychology" }]

                Rectangle {
                    id: tab
                    required property var modelData
                    required property int index
                    readonly property bool sel: root.pestana === index
                    readonly property bool esSes: index === 1
                    width: tabFila.implicitWidth + 20
                    height: 30
                    radius: 15
                    color: sel ? root.naranja : tabZona.containsMouse ? Qt.rgba(0.85, 0.47, 0.34, 0.2) : root.vidrio
                    border.width: 1
                    border.color: Qt.rgba(0.85, 0.47, 0.34, sel ? 1 : 0.35)
                    Behavior on color { ColorAnimation { duration: 150 } }

                    Row {
                        id: tabFila
                        anchors.centerIn: parent
                        spacing: 6
                        Clawd {
                            visible: tab.esSes && (root.trabajando > 0 || root.permisos > 0)
                            alerta: root.permisos > 0
                            alto: 18
                            gif: false
                            activo: true
                            color: tab.sel ? "white" : root.naranja
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        DankIcon {
                            visible: !(tab.esSes && (root.trabajando > 0 || root.permisos > 0))
                            name: tab.modelData.i
                            size: 14
                            color: tab.sel ? "white" : root.naranjaClaro
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            // Con cinco pestañas no caben todos los nombres en el ancho del widget.
                            visible: tab.sel || root.width > 520
                            text: tab.modelData.t
                            color: tab.sel ? "white" : root.naranjaClaro
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Rectangle {
                            visible: tab.esSes && root.sesiones.length > 0
                            width: Math.max(16, cuenta.implicitWidth + 8)
                            height: 16
                            radius: 8
                            color: tab.sel ? "white" : root.naranja
                            anchors.verticalCenter: parent.verticalCenter
                            Text {
                                id: cuenta
                                anchors.centerIn: parent
                                text: root.sesiones.length
                                color: tab.sel ? root.naranja : "white"
                                font.pixelSize: Theme.fontSizeSmall - 2
                                font.weight: Font.Bold
                            }
                        }
                    }

                    MouseArea {
                        id: tabZona
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pestana = tab.index
                    }
                }
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.pestana

            ColumnLayout {
                spacing: Theme.spacingM
                Barra { titulo: I18n.t("Sesión (5 h)"); lim: root.datos?.limites?.five_hour }
                Barra { titulo: I18n.t("Semana"); lim: root.datos?.limites?.seven_day }
                Barra { titulo: I18n.t("Semana · Opus"); lim: root.datos?.limites?.seven_day_opus }

                Text {
                    visible: !!root.datos?.limites?.error
                    text: root.datos?.limites?.viejo
                        ? I18n.t("Datos de las %1 · %2", Qt.formatTime(new Date(root.datos.limites.hora * 1000), "HH:mm"), root.datos.limites.error)
                        : I18n.t("Límites no disponibles: %1", root.datos?.limites?.error ?? "")
                    color: root.datos?.limites?.viejo ? Theme.surfaceVariantText : Theme.error
                    font.pixelSize: Theme.fontSizeSmall - 1
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outlineVariant }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: I18n.t("Claude Code · hoy en este PC")
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall - 1
                        Layout.fillWidth: true
                    }
                    Text {
                        // Precio de API: con plan Pro/Max no se cobra, sirve para comparar proyectos y modelos.
                        visible: (root.datos?.semana?.usd ?? 0) > 0
                        text: "API ≈ US$ " + root.usd(root.datos?.hoy?.usd) + " · 7 d " + root.usd(root.datos?.semana?.usd)
                        color: root.naranjaClaro
                        font.pixelSize: Theme.fontSizeSmall - 1
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingS
                    Dato { valor: root.fmt(root.datos?.hoy?.tok ?? 0); etiqueta: "tokens" }
                    Dato { valor: root.fmt(root.datos?.hoy?.cache ?? 0); etiqueta: I18n.t("caché") }
                    Dato { valor: String(root.datos?.hoy?.msgs ?? 0); etiqueta: I18n.t("respuestas") }
                    Dato { valor: String(root.datos?.hoy?.sesiones ?? 0); etiqueta: I18n.t("sesiones") }
                }

                Item {
                    id: grafico
                    Layout.fillWidth: true
                    Layout.preferredHeight: 70
                    readonly property var serie: root.datos?.dias ?? []
                    readonly property real maximo: Math.max(1, ...serie.map(d => d.tok))

                    Row {
                        anchors.fill: parent
                        anchors.bottomMargin: 16
                        spacing: 6
                        Repeater {
                            model: grafico.serie
                            Item {
                                required property var modelData
                                required property int index
                                width: (grafico.width - 6 * (grafico.serie.length - 1)) / Math.max(1, grafico.serie.length)
                                height: parent.height
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: Math.max(2, parent.height * modelData.tok / grafico.maximo)
                                    radius: 3
                                    color: index === grafico.serie.length - 1 ? root.naranja : Qt.rgba(0.85, 0.47, 0.34, 0.35)
                                }
                                Text {
                                    anchors.top: parent.bottom
                                    anchors.topMargin: 2
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: new Date(modelData.fecha + "T12:00").toLocaleDateString(Qt.locale(), "ddd").slice(0, 2)
                                    color: Theme.surfaceVariantText
                                    font.pixelSize: Theme.fontSizeSmall - 2
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: (root.datos?.proyectos ?? []).length > 0
                    text: (root.datos?.proyectos ?? []).map(p => p[0] + " " + root.fmt(p[1])).join("  ·  ")
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall - 1
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            ColumnLayout {
                spacing: Theme.spacingS

                Text {
                    text: root.sesiones.length === 0 ? I18n.t("Sin sesiones abiertas")
                        : (root.permisos ? I18n.t("%1 pide permiso · ", root.permisos) : "") + I18n.t("%1 trabajando · %2 esperándote", root.trabajando, root.pendientes)
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall - 1
                }

                Repeater {
                    model: root.sesiones

                    Rectangle {
                        id: fila
                        required property var modelData
                        readonly property bool ocupada: modelData.estado === "busy"
                        readonly property bool espera: modelData.estado === "idle"
                        readonly property bool permiso: modelData.estado === "permiso"
                        readonly property bool puedeAbrir: modelData.ventana !== null && modelData.ventana !== undefined

                        Layout.fillWidth: true
                        implicitHeight: modelData.modelo ? 60 : 48
                        radius: Theme.cornerRadius - 4
                        color: zona.containsMouse && puedeAbrir ? Qt.rgba(0.85, 0.47, 0.34, 0.22) : root.vidrio
                        border.width: ocupada || permiso ? 1 : 0
                        border.color: permiso ? "#E8B04A" : Qt.rgba(0.85, 0.47, 0.34, 0.6)
                        Behavior on color { ColorAnimation { duration: 150 } }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            Clawd {
                            alto: 27
                                anchors.verticalCenter: parent.verticalCenter
                                activo: fila.ocupada
                                alerta: fila.permiso
                                color: fila.ocupada || !fila.espera ? "#D97757" : Theme.surfaceVariantText
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 70 - 46
                                spacing: 2
                                Text {
                                    width: parent.width
                                    text: fila.modelData.titulo
                                    color: Theme.surfaceText
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    property int puntos: 0
                                    text: (fila.ocupada ? I18n.t("Trabajando") + ".".repeat(puntos + 1) : fila.permiso ? I18n.t("Necesita permiso") + (fila.modelData.herramienta ? " · " + fila.modelData.herramienta : "") : fila.espera ? I18n.t("Esperándote") : I18n.t("Necesita tu atención"))
                                          + " · " + fila.modelData.proyecto + " · " + root.hace(fila.modelData.desde + 0 * root.ahora)
                                    color: fila.ocupada ? "#D97757" : fila.espera ? Theme.surfaceVariantText : "#E8B04A"
                                    font.pixelSize: Theme.fontSizeSmall - 2
                                    elide: Text.ElideRight
                                    Timer {
                                        interval: 450
                                        running: fila.ocupada
                                        repeat: true
                                        onTriggered: parent.puntos = (parent.puntos + 1) % 3
                                    }
                                }
                                Text {
                                    // Modelo y esfuerzo de su última respuesta: el de la pestaña Modelo solo rige para sesiones nuevas.
                                    visible: !!fila.modelData.modelo
                                    width: parent.width
                                    text: (fila.modelData.modelo ?? "") + (fila.modelData.effort ? " · " + I18n.t("esfuerzo %1", root.esfuerzoTxt(fila.modelData.effort)) : "")
                                          + (fila.modelData.rapido ? " · " + I18n.t("rápido") : "")
                                    color: root.naranjaClaro
                                    font.pixelSize: Theme.fontSizeSmall - 3
                                    elide: Text.ElideRight
                                }
                            }

                            DankIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: fila.puedeAbrir ? "open_in_new" : "terminal"
                                size: 16
                                color: zona.containsMouse && fila.puedeAbrir ? root.naranja : Theme.surfaceVariantText
                            }
                        }

                        MouseArea {
                            id: zona
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: fila.puedeAbrir ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: if (fila.puedeAbrir) root.abrir(fila.modelData)
                        }
                    }
                }


                Item { Layout.preferredHeight: 4 }

                RowLayout {
                    Layout.fillWidth: true
                    DankIcon { name: "add_comment"; size: 16; color: root.naranja }
                    Text {
                        text: I18n.t("Nuevo chat")
                        color: Theme.surfaceText
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                }

                Rectangle {
                    visible: root.conTexto
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: 10
                    color: root.vidrio
                    border.width: 1
                    border.color: campo.activeFocus ? root.naranja : Qt.rgba(0.85, 0.47, 0.34, 0.3)
                    TextInput {
                        id: campo
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.surfaceText
                        selectionColor: root.naranja
                        font.pixelSize: Theme.fontSizeSmall
                        clip: true
                        onAccepted: {
                            const p = root.datos?.proyectos_recientes?.[0];
                            if (p) { root.nuevo(p.ruta, text); text = ""; }
                        }
                        Text {
                            visible: !campo.text && !campo.activeFocus
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("¿Qué hacemos? (opcional) → elige proyecto")
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall - 1
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: root.datos?.proyectos_recientes ?? []
                        Rectangle {
                            id: chip
                            required property var modelData
                            width: chipFila.implicitWidth + 16
                            height: 28
                            radius: 14
                            color: chipZona.containsMouse ? root.naranja : root.vidrio
                            border.width: 1
                            border.color: Qt.rgba(0.85, 0.47, 0.34, chipZona.containsMouse ? 1 : 0.35)
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Row {
                                id: chipFila
                                anchors.centerIn: parent
                                spacing: 4
                                Rectangle {
                                    visible: chip.modelData.activo
                                    width: 6; height: 6; radius: 3
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: chipZona.containsMouse ? "white" : root.naranja
                                }
                                Text {
                                    visible: (chip.modelData.cambios ?? 0) > 0
                                    text: "±" + chip.modelData.cambios
                                    color: chipZona.containsMouse ? "white" : "#E8B04A"
                                    font.pixelSize: Theme.fontSizeSmall - 2
                                    font.weight: Font.Bold
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: chip.modelData.nombre
                                    color: chipZona.containsMouse ? "white" : root.naranjaClaro
                                    font.pixelSize: Theme.fontSizeSmall - 1
                                    font.weight: Font.Medium
                                }
                                DankIcon {
                                    name: "add"
                                    size: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: chipZona.containsMouse ? "white" : root.naranjaClaro
                                }
                            }
                            MouseArea {
                                id: chipZona
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.nuevo(chip.modelData.ruta, root.conTexto ? campo.text : "");
                                    campo.text = "";
                                }
                            }
                        }
                    }
                }


                Item { Layout.fillHeight: true }
            }

            ColumnLayout {
                spacing: 4

                Text {
                    text: (root.datos?.historial ?? []).length ? I18n.t("Chats anteriores · clic para continuar") : I18n.t("Sin chats anteriores")
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall - 1
                }

                Repeater {
                    model: (root.datos?.historial ?? []).slice(0, root.conTexto ? 8 : 6)

                    Rectangle {
                        id: hfila
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 40
                        radius: 10
                        color: hzona.containsMouse ? Qt.rgba(0.85, 0.47, 0.34, 0.22) : root.vidrio
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Column {
                            anchors.left: parent.left
                            anchors.right: hicono.left
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Text {
                                width: parent.width
                                text: hfila.modelData.titulo
                                color: Theme.surfaceText
                                font.pixelSize: Theme.fontSizeSmall - 1
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: hfila.modelData.proyecto + " · " + I18n.t("hace %1", root.hace(hfila.modelData.fecha + 0 * root.ahora))
                                color: root.naranjaClaro
                                font.pixelSize: Theme.fontSizeSmall - 3
                                elide: Text.ElideRight
                            }
                        }
                        DankIcon {
                            id: hicono
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            name: "play_arrow"
                            size: 18
                            color: hzona.containsMouse ? root.naranja : Theme.surfaceVariantText
                        }
                        MouseArea {
                            id: hzona
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.retomar(hfila.modelData)
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }

            ColumnLayout {
                id: pSkills
                spacing: 6
                readonly property var candidatos: root.skillsRes?.candidatos ?? null

                Text {
                    text: I18n.t("Instala skills de Claude Code con el link de GitHub del repo o de su carpeta.")
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall - 1
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                Rectangle {
                    id: cajaSkill
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: 10
                    color: root.vidrio
                    border.width: 1
                    border.color: campoSkill.activeFocus || popupSkill.visible ? root.naranja : Qt.rgba(0.85, 0.47, 0.34, 0.3)
                    TextInput {
                        id: campoSkill
                        readOnly: !root.conTexto
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.surfaceText
                        selectionColor: root.naranja
                        font.pixelSize: Theme.fontSizeSmall
                        clip: true
                        onAccepted: if (text.trim()) { root.instalarSkill(text.trim(), ""); text = ""; }
                        Text {
                            visible: !campoSkill.text && !campoSkill.activeFocus && !popupSkill.visible
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("Pega aquí el link de GitHub  ↵")
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall - 1
                        }
                    }

                    // El widget de escritorio no recibe teclado (DMS solo se lo da al moverlo):
                    // un popup con foco propio hace de campo de texto encima de la caja.
                    MouseArea {
                        anchors.fill: parent
                        enabled: !root.conTexto
                        cursorShape: Qt.IBeamCursor
                        onClicked: popupSkill.visible = true
                    }

                    PopupWindow {
                        id: popupSkill
                        anchor.item: cajaSkill
                        anchor.rect.x: 0
                        anchor.rect.y: 0
                        implicitWidth: cajaSkill.width
                        implicitHeight: cajaSkill.height
                        grabFocus: true
                        color: "transparent"
                        visible: false
                        onVisibleChanged: if (visible) { campoPopup.text = campoSkill.text; campoPopup.forceActiveFocus(); }

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: Qt.rgba(0.12, 0.10, 0.09, 1)
                            border.width: 1
                            border.color: root.naranja
                            TextInput {
                                id: campoPopup
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.surfaceText
                                selectionColor: root.naranja
                                font.pixelSize: Theme.fontSizeSmall
                                clip: true
                                focus: true
                                onTextChanged: campoSkill.text = text
                                onAccepted: {
                                    if (text.trim())
                                        root.instalarSkill(text.trim(), "");
                                    campoSkill.text = "";
                                    popupSkill.visible = false;
                                }
                                Keys.onEscapePressed: popupSkill.visible = false
                                Text {
                                    visible: !campoPopup.text
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: I18n.t("Ctrl+V y Enter · Esc para cerrar")
                                    color: Theme.surfaceVariantText
                                    font.pixelSize: Theme.fontSizeSmall - 1
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: 10
                    opacity: root.skillsOcupado ? 0.6 : 1
                    color: botonSkill.containsMouse && !root.skillsOcupado ? root.naranja : Qt.rgba(0.85, 0.47, 0.34, 0.25)
                    border.width: 1
                    border.color: root.naranja
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        DankIcon {
                            name: root.skillsOcupado ? "hourglass_top" : campoSkill.text.trim() ? "download" : "content_paste"
                            size: 16
                            color: "white"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.skillsOcupado ? I18n.t("Instalando…") : campoSkill.text.trim() ? I18n.t("Instalar") : I18n.t("Pegar link e instalar")
                            color: "white"
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    MouseArea {
                        id: botonSkill
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        enabled: !root.skillsOcupado
                        onClicked: {
                            root.instalarSkill(campoSkill.text.trim(), "");
                            campoSkill.text = "";
                        }
                    }
                }

                Text {
                    visible: !!root.skillsRes && !pSkills.candidatos && !root.skillsOcupado
                    text: !root.skillsRes ? "" : root.skillsRes.ok === false ? root.skillsRes.error
                        : root.skillsRes.instalada ? "✓ " + I18n.t(root.skillsRes.actualizada ? "%1 actualizada" : "%1 instalada", root.skillsRes.instalada) + I18n.t(" · disponible en sesiones nuevas")
                        : root.skillsRes.quitada ? I18n.t("Quitada: %1", root.skillsRes.quitada) : ""
                    color: root.skillsRes?.ok === false ? Theme.error : root.naranjaClaro
                    font.pixelSize: Theme.fontSizeSmall - 1
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    Text {
                        text: pSkills.candidatos ? I18n.t("Este repo trae %1 skills · elige una", pSkills.candidatos.length)
                            : root.skills.length ? I18n.t("Instaladas (%1)", root.skills.length) : I18n.t("Aún no tienes skills instaladas")
                        color: Theme.surfaceText
                        font.pixelSize: Theme.fontSizeSmall - 1
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: !!pSkills.candidatos
                        text: I18n.t("Cancelar")
                        color: root.naranjaClaro
                        font.pixelSize: Theme.fontSizeSmall - 1
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.olvidarSkillsRes()
                        }
                    }
                }

                DankListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    // En el popout de la barra el alto sale del contenido: sin esto la lista mediría 0.
                    Layout.preferredHeight: Math.min(contentHeight, 280)
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    model: pSkills.candidatos ?? root.skills

                    delegate: Rectangle {
                        id: sfila
                        required property var modelData
                        readonly property bool esCandidato: !!pSkills.candidatos
                        readonly property bool confirmando: !esCandidato && root.skillPorQuitar === modelData.nombre
                        width: ListView.view.width
                        height: 40
                        radius: 10
                        color: confirmando ? Qt.rgba(0.9, 0.3, 0.3, 0.2) : szona.containsMouse && esCandidato ? Qt.rgba(0.85, 0.47, 0.34, 0.22) : root.vidrio
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Column {
                            anchors.left: parent.left
                            anchors.right: sicono.left
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Text {
                                width: parent.width
                                text: sfila.modelData.nombre
                                color: Theme.surfaceText
                                font.pixelSize: Theme.fontSizeSmall - 1
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: sfila.confirmando ? I18n.t("Clic de nuevo en el ícono para quitarla") : (sfila.modelData.descripcion || sfila.modelData.ruta || "")
                                color: sfila.confirmando ? Theme.error : root.naranjaClaro
                                font.pixelSize: Theme.fontSizeSmall - 3
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            id: szona
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: sfila.esCandidato && !root.skillsOcupado
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.instalarSkill(root.skillsRes.link, sfila.modelData.ruta)
                        }
                        DankIcon {
                            id: sicono
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            name: sfila.esCandidato ? "download" : "delete"
                            size: 18
                            color: sfila.confirmando ? Theme.error : borrar.containsMouse || szona.containsMouse ? root.naranja : Theme.surfaceVariantText
                            MouseArea {
                                id: borrar
                                anchors.fill: parent
                                anchors.margins: -6
                                hoverEnabled: true
                                visible: !sfila.esCandidato
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (sfila.confirmando) {
                                        root.skillPorQuitar = "";
                                        root.quitarSkill(sfila.modelData.nombre);
                                    } else {
                                        root.skillPorQuitar = sfila.modelData.nombre;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Con perfiles y permisos la vista pasa del alto del widget: se desplaza con la rueda.
            Flickable {
                id: flickModelo
                clip: true
                contentWidth: width
                contentHeight: pModelo.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: pModelo
                width: flickModelo.width
                spacing: 6
                readonly property var m: root.modelo ?? ({})
                readonly property var familias: m.familias ?? []
                readonly property var familia: familias.find(f => f.m === m.familia) ?? null
                readonly property string esfuerzo: m.effort ?? ""
                readonly property bool rapido: m.fast ?? false
                readonly property string permisos: m.permisos ?? ""
                readonly property bool admite1m: familia?.ctx ?? false

                // version vacía = alias (sigue a la última); si no, ID fijo como claude-opus-5.
                function id(fam, version, con1m) {
                    if (!fam) return "";
                    const f = familias.find(x => x.m === fam);
                    const base = version ? "claude-" + fam + "-" + version : fam;
                    return con1m && f?.ctx ? base + "[1m]" : base;
                }
                function modelo(valor) { root.fijarModelo(["model=" + valor]); }
                function versionTxt(f, v) {
                    return (f.versiones.find(x => x.v === (v || f.versiones[0]?.v))?.t) ?? "";
                }
                function esfuerzoTxt(e) { return root.esfuerzoTxt(e); }
                readonly property var modosPermiso: [{ v: "", t: I18n.t("Por defecto") }, { v: "acceptEdits", t: I18n.t("Aceptar ediciones") },
                                                     { v: "plan", t: I18n.t("Plan") }, { v: "auto", t: I18n.t("Auto") }]
                function perfilActivo(p) {
                    return (p.model || "") === (m.model || "") && (p.effortLevel || "") === esfuerzo
                        && !!p.fastMode === rapido && (p.defaultMode === undefined || (p.defaultMode || "") === permisos);
                }
                function aplicar(p) {
                    const pares = ["model=" + (p.model || ""), "effortLevel=" + (p.effortLevel || ""), "fastMode=" + (p.fastMode ? 1 : 0)];
                    if (p.defaultMode !== undefined)
                        pares.push("defaultMode=" + (p.defaultMode || ""));
                    root.fijarModelo(pares);
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: resumen.implicitHeight + 14
                    radius: 10
                    color: root.vidrio
                    border.width: 1
                    border.color: Qt.rgba(0.85, 0.47, 0.34, 0.35)
                    Column {
                        id: resumen
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 1
                        Text {
                            width: parent.width
                            text: (pModelo.familia ? pModelo.familia.t + " " + pModelo.versionTxt(pModelo.familia, pModelo.m.version)
                                   : pModelo.m.familia === "opusplan" ? "Opus Plan"
                                   : pModelo.m.model || I18n.t("Por defecto"))
                                + (pModelo.m.es1m ? " · 1M" : "")
                                + " · " + I18n.t("esfuerzo %1", pModelo.esfuerzoTxt(pModelo.esfuerzo))
                                + " · " + I18n.t(pModelo.rapido ? "rápido" : "normal")
                            color: Theme.surfaceText
                            font.pixelSize: Theme.fontSizeSmall - 1
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                        Text {
                            readonly property var u: pModelo.m.enUso
                            width: parent.width
                            text: I18n.t("Última respuesta: %1", u ? u.nombre + " · " + pModelo.esfuerzoTxt(u.effort) + (u.rapido ? " · " + I18n.t("rápido") : "") : "—")
                                + "  ·  " + I18n.t("aplica a sesiones nuevas")
                            color: root.naranjaClaro
                            font.pixelSize: Theme.fontSizeSmall - 3
                            elide: Text.ElideRight
                        }
                    }
                }

                Seccion { text: I18n.t("Perfiles") }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: pModelo.m.perfiles ?? []
                        Chip {
                            required property var modelData
                            readonly property bool borrando: root.perfilPorQuitar === modelData.nombre
                            texto: borrando ? I18n.t("¿Quitar? ✕") : modelData.nombre
                            sel: borrando || pModelo.perfilActivo(modelData)
                            onClic: {
                                if (borrando) {
                                    root.perfilPorQuitar = "";
                                    root.quitarPerfil(modelData.nombre);
                                } else {
                                    root.perfilPorQuitar = "";
                                    pModelo.aplicar(modelData);
                                }
                            }
                            // Clic derecho en un perfil propio pide confirmación para quitarlo.
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                enabled: modelData.propio
                                onClicked: root.perfilPorQuitar = modelData.nombre
                            }
                        }
                    }
                    Chip {
                        texto: I18n.t("+ Guardar actual")
                        onClic: root.guardarPerfil()
                    }
                }

                Seccion { text: I18n.t("Modelo") }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Chip {
                        texto: I18n.t("Por defecto")
                        sel: !pModelo.m.model
                        onClic: pModelo.modelo("")
                    }
                    Repeater {
                        model: pModelo.familias
                        Chip {
                            required property var modelData
                            texto: modelData.t + " " + modelData.versiones[0].t
                            sel: pModelo.m.familia === modelData.m
                            onClic: pModelo.modelo(pModelo.id(modelData.m, "", pModelo.m.es1m))
                        }
                    }
                    Chip {
                        texto: "Opus Plan"
                        sel: pModelo.m.familia === "opusplan"
                        onClic: pModelo.modelo("opusplan")
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: !!pModelo.familia
                    spacing: 6
                    Seccion { text: I18n.t("Versión") }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Chip {
                            texto: I18n.t("Última")
                            sel: !pModelo.m.version
                            onClic: pModelo.modelo(pModelo.id(pModelo.familia.m, "", pModelo.m.es1m))
                        }
                        Repeater {
                            model: pModelo.familia?.versiones ?? []
                            Chip {
                                required property var modelData
                                texto: modelData.t
                                sel: pModelo.m.version === modelData.v
                                onClic: pModelo.modelo(pModelo.id(pModelo.familia.m, modelData.v, pModelo.m.es1m))
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Seccion { text: I18n.t("Contexto") }
                    Chip {
                        texto: I18n.t("Estándar")
                        activo: pModelo.admite1m
                        sel: pModelo.admite1m && !pModelo.m.es1m
                        onClic: pModelo.modelo(pModelo.id(pModelo.familia.m, pModelo.m.version, false))
                    }
                    Chip {
                        texto: "1M"
                        activo: pModelo.admite1m
                        sel: pModelo.admite1m && pModelo.m.es1m
                        onClic: pModelo.modelo(pModelo.id(pModelo.familia.m, pModelo.m.version, true))
                    }
                    Item { Layout.fillWidth: true }
                }

                Seccion { text: I18n.t("Esfuerzo") }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: [{ e: "", t: I18n.t("Auto") }, { e: "low", t: I18n.t("Bajo") }, { e: "medium", t: I18n.t("Medio") },
                                { e: "high", t: I18n.t("Alto") }, { e: "xhigh", t: I18n.t("Muy alto") }, { e: "max", t: I18n.t("Máx") }]
                        Chip {
                            required property var modelData
                            texto: modelData.t
                            sel: pModelo.esfuerzo === modelData.e
                            onClic: root.fijarModelo(["effortLevel=" + modelData.e])
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Seccion { text: I18n.t("Velocidad") }
                    Chip {
                        texto: I18n.t("Normal")
                        sel: !pModelo.rapido
                        onClic: root.fijarModelo(["fastMode=0"])
                    }
                    Chip {
                        texto: I18n.t("Rápido")
                        sel: pModelo.rapido
                        onClic: root.fijarModelo(["fastMode=1"])
                    }
                    Item { Layout.fillWidth: true }
                }

                Seccion { text: I18n.t("Permisos") }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: pModelo.modosPermiso
                        Chip {
                            required property var modelData
                            texto: modelData.t
                            sel: pModelo.permisos === modelData.v
                            onClic: root.fijarModelo(["defaultMode=" + modelData.v])
                        }
                    }
                }
            }
            }
        }
    }
}

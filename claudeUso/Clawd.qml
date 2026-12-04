import QtQuick

// Clawd: trabajando muestra el GIF con laptop; en espera, pixel art (12×8) quieto que parpadea.
// El GIF no se puede teñir, así que donde Clawd va recoloreado (p. ej. pestaña activa) se usa gif: false.
Item {
    id: root

    property bool activo: false
    property color color: "#D97757"
    property color ojos: "#141414"
    property real alto: 20
    property bool gif: true
    // Variante: Clawd leyendo en un sofá (misma proporción que el GIF de la laptop).
    // Esperando un permiso: ámbar, saltando y con "!" — no hay GIF para este estado.
    property bool alerta: false
    readonly property color tinte: alerta ? "#E8B04A" : color
    readonly property bool animado: activo && gif && !alerta
    // El GIF incluye la laptop a su lado: es casi el doble de ancho.
    implicitWidth: animado ? Math.round(alto * 114 / 74) : Math.round(alto * 1.33)
    implicitHeight: alto
    Behavior on implicitWidth { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    AnimatedImage {
        anchors.fill: parent
        visible: root.animado
        // En pestañas ocultas el GIF seguiría decodificando y forzando repintados.
        playing: root.animado && root.visible
        source: Qt.resolvedUrl("clawd-trabajando.gif")
        fillMode: Image.PreserveAspectFit
        smooth: false
    }

    property int cuadro: 0
    property bool parpadeo: false

    readonly property var cuerpo: [
        "..########..",
        "..#O####O#..",
        "BB########BB",
        "BB########BB",
        "..########..",
        "..########..",
        "..#.#..#.#..",
        "..#.#..#.#.."
    ]

    Timer {
        running: ((root.activo && !root.gif) || root.alerta) && root.visible
        repeat: true
        onTriggered: root.cuadro = (root.cuadro + 1) % 4
        interval: root.alerta ? 120 : 160
    }

    Timer {
        interval: 3200
        running: !root.activo && root.visible
        repeat: true
        onTriggered: {
            root.parpadeo = true;
            cierre.restart();
        }
    }
    Timer {
        id: cierre
        interval: 140
        onTriggered: root.parpadeo = false
    }

    onActivoChanged: cuadro = 0
    onCuadroChanged: lienzo.requestPaint()
    onParpadeoChanged: lienzo.requestPaint()
    onTinteChanged: lienzo.requestPaint()
    onAlertaChanged: lienzo.requestPaint()

    Canvas {
        id: lienzo
        anchors.fill: parent
        visible: !root.animado
        opacity: root.activo || root.alerta ? 1 : 0.8
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            // Fila extra de margen para el salto.
            const u = Math.max(1, Math.floor(Math.min(width / 12, height / 9)));
            const ox = Math.floor((width - 12 * u) / 2);
            const moviendo = root.activo || root.alerta;
            const salto = moviendo && (root.cuadro % 2 === 1) ? 0 : u;
            const oy = Math.floor((height - 9 * u) / 2) + salto;
            const brazosArriba = root.alerta || (moviendo && root.cuadro >= 2);
            const patasAlt = moviendo && (root.cuadro === 1 || root.cuadro === 2);
            for (let f = 0; f < 8; f++) {
                for (let c = 0; c < 12; c++) {
                    let ch = root.cuerpo[f][c];
                    if (ch === "B") {
                        if (brazosArriba) continue;
                    } else if (brazosArriba && (c < 2 || c > 9) && (f === 1 || f === 2)) {
                        ch = "B";
                    }
                    if (patasAlt && f >= 6)
                        ch = "..#.#..#.#..".charAt(c) === "#" ? (f === 7 && (c === 4 || c === 9) ? "." : "#") : ".";
                    if (ch === ".") continue;
                    if (ch === "O") {
                        ctx.fillStyle = root.parpadeo ? root.color : root.ojos;
                    } else {
                        ctx.fillStyle = root.tinte;
                    }
                    ctx.fillRect(ox + c * u, oy + f * u, u, u);
                }
            }
        }
    }

    Text {
        visible: root.alerta
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: -root.alto * 0.25
        text: "!"
        color: "#E8B04A"
        font.pixelSize: Math.max(9, root.alto * 0.6)
        font.weight: Font.Black
        SequentialAnimation on opacity {
            running: root.alerta
            loops: Animation.Infinite
            NumberAnimation { to: 0.25; duration: 350 }
            NumberAnimation { to: 1; duration: 350 }
        }
    }
}

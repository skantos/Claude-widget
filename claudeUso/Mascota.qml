import QtQuick

// Mascota pixel art (12×8): un monitor con patas. Trabajando salta y mueve los brazos;
// en espera queda quieto y parpadea. Esperando permiso: ámbar, saltando y con "!".
Item {
    id: root

    property bool activo: false
    property color color: "#D97757"
    property color ojos: "#141414"
    property real alto: 20
    property bool alerta: false
    readonly property color tinte: alerta ? "#E8B04A" : color
    implicitWidth: Math.round(alto * 1.33)
    implicitHeight: alto

    property int cuadro: 0
    property bool parpadeo: false

    // # cuerpo · S pantalla · O ojos · M boca · B brazos
    readonly property var cuerpo: [
        ".....##.....",
        "..########..",
        ".#SSSSSSSS#.",
        "B#SOSSSSOS#B",
        "B#SSSMMSSS#B",
        ".##########.",
        "...#....#...",
        "..##....##.."
    ]
    readonly property var patasAlt: [
        "....#..#....",
        "...##..##..."
    ]

    Timer {
        running: root.activo || root.alerta
        repeat: true
        onTriggered: root.cuadro = (root.cuadro + 1) % 4
        interval: root.alerta ? 120 : 160
    }

    Timer {
        interval: 3200
        running: !root.activo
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
            const filas = moviendo && (root.cuadro === 1 || root.cuadro === 2)
                ? root.cuerpo.slice(0, 6).concat(root.patasAlt) : root.cuerpo;
            for (let f = 0; f < 8; f++) {
                for (let c = 0; c < 12; c++) {
                    let ch = filas[f][c];
                    if (ch === "B" && brazosArriba)
                        continue;
                    if (brazosArriba && (c === 0 || c === 11) && (f === 1 || f === 2))
                        ch = "B";
                    if (ch === ".")
                        continue;
                    if (ch === "S")
                        ctx.fillStyle = root.ojos;
                    else if (ch === "O")
                        ctx.fillStyle = root.parpadeo ? root.ojos : root.tinte;
                    else
                        ctx.fillStyle = root.tinte;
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

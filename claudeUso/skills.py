#!/usr/bin/env python3
"""Skills de Claude Code: listar, instalar desde un link de GitHub y quitar.

  skills.py listar
  skills.py instalar <link|--portapapeles> [ruta-dentro-del-repo]
  skills.py quitar <nombre>
"""
import io, json, os, re, shutil, subprocess, sys, tarfile, tempfile, time, urllib.request, urllib.error

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from idioma import t  # noqa: E402  (python -I no agrega la carpeta del script al path)

CLAUDE = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
SKILLS = f"{CLAUDE}/skills"
MAX_BYTES = 50 * 1024 * 1024


def frontmatter(ruta):
    try:
        with open(ruta, errors="ignore") as f:
            texto = f.read(8000)
    except OSError:
        return {}
    m = re.match(r"---\s*\n(.*?)\n---", texto, re.S)
    if not m:
        return {}
    datos = {}
    for linea in m.group(1).splitlines():
        if ":" in linea and not linea.startswith((" ", "\t")):
            k, v = linea.split(":", 1)
            datos[k.strip()] = v.strip().strip("\"'")
    return datos


def listar():
    out = []
    if os.path.isdir(SKILLS):
        for nombre in sorted(os.listdir(SKILLS), key=str.lower):
            md = f"{SKILLS}/{nombre}/SKILL.md"
            if not os.path.isfile(md):
                continue
            fm = frontmatter(md)
            origen = None
            try:
                with open(f"{SKILLS}/{nombre}/.origen") as f:
                    origen = json.load(f).get("url")
            except (OSError, ValueError):
                pass
            out.append({"nombre": nombre, "descripcion": fm.get("description", "")[:160], "origen": origen})
    return out


def leer_link(texto):
    texto = texto.strip()
    m = re.match(r"^(?:https?://)?(?:www\.)?github\.com/([\w.-]+)/([\w.-]+?)(?:\.git)?(?:/(tree|blob)/([^/]+)(?:/(.*))?)?/?$", texto)
    if m:
        dueno, repo, tipo, ref, ruta = m.groups()
        ruta = (ruta or "").strip("/")
        if tipo == "blob":
            ruta = os.path.dirname(ruta)
        return dueno, repo, ref or "HEAD", ruta
    m = re.match(r"^([\w.-]+)/([\w.-]+)$", texto)
    if m:
        return m.group(1), m.group(2), "HEAD", ""
    raise ValueError(t("No parece un link de GitHub"))


def portapapeles():
    for cmd in (["wl-paste", "-n"], ["xclip", "-o", "-selection", "clipboard"], ["xsel", "-ob"]):
        try:
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=2)
        except (OSError, subprocess.TimeoutExpired):
            continue
        if r.returncode == 0 and r.stdout.strip():
            return r.stdout.strip().splitlines()[0]
    raise ValueError(t("El portapapeles está vacío"))


def descargar(dueno, repo, ref, destino):
    url = f"https://codeload.github.com/{dueno}/{repo}/tar.gz/{ref}"
    req = urllib.request.Request(url, headers={"User-Agent": "claude-uso-widget"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            datos = r.read(MAX_BYTES + 1)
    except urllib.error.HTTPError as e:
        raise ValueError(t("Repo o rama no encontrados (¿es privado?)") if e.code == 404 else t("GitHub respondió {code}", code=e.code))
    if len(datos) > MAX_BYTES:
        raise ValueError(t("El repo pesa más de 50 MB"))
    with tarfile.open(fileobj=io.BytesIO(datos), mode="r:gz") as tar:
        try:
            tar.extractall(destino, filter="data")
        except TypeError:
            # Python sin filtros de tarfile: rechazar rutas que escapen y enlaces.
            for m in tar.getmembers():
                if m.issym() or m.islnk() or m.name.startswith("/") or ".." in m.name.split("/"):
                    raise ValueError(t("El repo trae rutas no seguras"))
            tar.extractall(destino)
    # codeload envuelve todo en una carpeta <repo>-<ref>/.
    raiz = [d for d in os.listdir(destino) if os.path.isdir(os.path.join(destino, d))]
    return os.path.join(destino, raiz[0])


def buscar_skills(base):
    encontradas = []
    for actual, dirs, archivos in os.walk(base):
        dirs[:] = [d for d in dirs if not d.startswith(".") and d != "node_modules"]
        if "SKILL.md" in archivos:
            encontradas.append(actual)
            dirs[:] = []
    return encontradas


def nombre_de(carpeta):
    nombre = frontmatter(f"{carpeta}/SKILL.md").get("name") or os.path.basename(carpeta.rstrip("/"))
    nombre = re.sub(r"[^\w.-]", "-", nombre).strip(".-")
    if not nombre:
        raise ValueError(t("La skill no tiene un nombre válido"))
    return nombre


def instalar(link, elegida=None):
    if link == "--portapapeles":
        link = portapapeles()
    dueno, repo, ref, ruta = leer_link(link)
    with tempfile.TemporaryDirectory() as tmp:
        raiz = descargar(dueno, repo, ref, tmp)
        base = os.path.realpath(os.path.join(raiz, elegida or ruta))
        if not base.startswith(os.path.realpath(raiz)) or not os.path.isdir(base):
            raise ValueError(t("No existe la carpeta {ruta} en el repo", ruta=elegida or ruta))
        encontradas = buscar_skills(base)
        if not encontradas:
            raise ValueError(t("No encontré ningún SKILL.md en ese link"))
        if len(encontradas) > 1:
            # Repos tipo colección: que el usuario elija en vez de instalar decenas de golpe.
            return {"ok": True, "link": link, "candidatos": [
                {"ruta": os.path.relpath(c, raiz), "nombre": nombre_de(c),
                 "descripcion": frontmatter(f"{c}/SKILL.md").get("description", "")[:120]} for c in encontradas]}
        carpeta = encontradas[0]
        nombre = nombre_de(carpeta)
        destino = f"{SKILLS}/{nombre}"
        existia = os.path.exists(destino)
        os.makedirs(SKILLS, exist_ok=True)
        if existia:
            borrar(destino)
        shutil.copytree(carpeta, destino, ignore=shutil.ignore_patterns(".git"))
        with open(f"{destino}/.origen", "w") as f:
            json.dump({"url": link, "ruta": os.path.relpath(carpeta, raiz), "fecha": int(time.time())}, f)
        return {"ok": True, "instalada": nombre, "actualizada": existia}


def borrar(ruta):
    # Skills enlazadas desde otra carpeta: quitar el enlace, nunca el original.
    if os.path.islink(ruta):
        os.unlink(ruta)
    else:
        shutil.rmtree(ruta)


def quitar(nombre):
    if not re.fullmatch(r"[\w.-]+", nombre) or nombre in (".", ".."):
        raise ValueError(t("Nombre inválido"))
    destino = f"{SKILLS}/{nombre}"
    if not os.path.isfile(f"{destino}/SKILL.md"):
        raise ValueError(t("Esa skill no está instalada"))
    borrar(destino)
    return {"ok": True, "quitada": nombre}


if __name__ == "__main__":
    accion = sys.argv[1] if len(sys.argv) > 1 else "listar"
    try:
        if accion == "listar":
            r = {"ok": True, "skills": listar()}
        elif accion == "instalar":
            r = instalar(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] else None)
        elif accion == "quitar":
            r = quitar(sys.argv[2])
        else:
            r = {"ok": False, "error": t("Acción desconocida")}
    except (ValueError, OSError, tarfile.TarError) as e:
        r = {"ok": False, "error": str(e)[:120]}
    if accion != "listar" and r.get("ok"):
        r["skills"] = listar()
    print(json.dumps(r))

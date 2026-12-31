#!/usr/bin/env python3
"""Packt das Serverpaket (Aufruf aus tools/server_paket.sh): server_paket_packen.py BAUORDNER AUSGABEORDNER VERSION

FILES nennt jede Datei, sonst kommt nichts hinein. Vor dem Schreiben wird jede Datei auf Server-Schlüssel geprüft, Textdateien auch auf private Schlüssel und Passwörter."""
import hashlib, pathlib, re, stat, sys, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
KIT = ROOT / "server_paket"
# Name im Paket -> Quelle; „build:“ = aus dem Bauordner
COMMON = {
    "server-settings.template.cfg": KIT / "server-settings.template.cfg",
    "override.cfg": KIT / "override.cfg",  # schreibt jede Logzeile sofort
    "ANLEITUNG.txt": ROOT / "docs/server-hosten.md",
    "GUIDE.txt": ROOT / "docs/server-hosting.en.md",
    "CREDITS-UND-LIZENZEN.txt": "build:CREDITS-UND-LIZENZEN.txt",
}
FILES = {
    "linux": {"MongoParty-Server.x86_64": "build:linux/MongoParty-Server.x86_64", "start-server.sh": KIT / "start-server.sh", **COMMON},
    "windows": {"MongoParty-Server.exe": "build:windows/MongoParty-Server.exe",
                "MongoParty-Server.console.exe": "build:windows/MongoParty-Server.console.exe",
                "MongoParty-Server.pck": "build:windows/MongoParty-Server.pck",
                "start-server.bat": KIT / "start-server.bat", "stop-server.bat": KIT / "stop-server.bat", **COMMON},
}
PROGRAM = (".x86_64", ".sh")               # nach dem Entpacken gleich ausführbar
BINARY = (".x86_64", ".exe", ".pck")
KEY = re.compile(rb"mongo-server-[A-Za-z0-9_-]{20,}")  # in jeder Datei; „PRIVATE KEY“ nur in Textdateien, denn Godots TLS-Bibliothek bringt den Text in jede Programmdatei
SECRET = re.compile(rb"PRIVATE KEY|^(?:\xef\xbb\xbf)?[ \t]*(?:password|key_file)[ \t]*=[ \t]*[^\s]", re.M | re.I)  # wie ServerConfig liest


def content(source, name, platform, build):
    path = build / source.removeprefix("build:") if isinstance(source, str) else source
    data = path.read_bytes()
    if not data:
        raise SystemExit(f"FEHLER: {path} ist leer")
    if KEY.search(data) or (not name.endswith(BINARY) and SECRET.search(data)):
        raise SystemExit(f"FEHLER: In {path} steht ein Schlüssel oder ein Passwort")
    if name.endswith(BINARY):
        return data
    data = data.replace(b"\r\n", b"\n")
    return data.replace(b"\n", b"\r\n") if platform == "windows" else data


def pack(build, out, version, platform):
    folder = f"MongoParty-Server-{version}"  # alles in einem Ordner, damit nichts verstreut im Download-Ordner liegt
    path = out / f"{folder}-{platform}.zip"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name, source in FILES[platform].items():
            info = zipfile.ZipInfo(f"{folder}/{name}", (2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (stat.S_IFREG | (0o755 if name.endswith(PROGRAM) else 0o644)) << 16
            z.writestr(info, content(source, name, platform, build), compresslevel=9)
    return path


def main(build, out, version):
    out.mkdir(parents=True, exist_ok=True)
    paths = [pack(build, out, version, platform) for platform in FILES]
    (out / "SHA256SUMS.txt").write_text("".join(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in paths))


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3])

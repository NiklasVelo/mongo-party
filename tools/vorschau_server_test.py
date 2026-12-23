#!/usr/bin/env python3
"""Test der Vorschauvideos auf der Serverseite (docs/release.md, „Vorschauvideos vom Server“):

- der HTTP-Dienst aus tools/server_update.sh gibt nur das Manifest und die darin genannten Videos
  heraus (keine Verzeichnisliste, keine Pfade, nur GET/HEAD),
- tools/vorschau_veroeffentlichen.sh --probe baut ein richtig signiertes Manifest und lehnt falsche
  Dateinamen ab,
- tools/vorschau_im_release.sh schaltet die Clips im Export aus und wieder an, ohne sonst etwas zu ändern.

Aufruf: python3 tools/vorschau_server_test.py   (Ergebnis 0 = alles gut)
"""
import base64
import http.client
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UPDATE = os.path.join(ROOT, "tools", "server_update.sh")
PUBLISH = os.path.join(ROOT, "tools", "vorschau_veroeffentlichen.sh")
CLIP = os.path.join(ROOT, "assets", "ladeclips", "sumo_ring.ogv")

failed = 0
checks = 0


def check(ok, what):
    global failed, checks
    checks += 1
    if not ok:
        failed += 1
        print("FEHLER:", what)


def server_code():
    text = open(UPDATE, encoding="utf-8").read()
    match = re.search(r"<<'VORSCHAU_SERVER'\n(.*?)\nVORSCHAU_SERVER\n", text, re.S)
    assert match, "Dienst nicht in server_update.sh gefunden"
    return match.group(1)


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def start_server(script, folder):
    """Startet den Dienst und wartet auf seine eigene Meldung (auf dem Port könnte sonst ein fremder
    antworten). Nur wenn der Port inzwischen belegt ist, geht es mit einem neuen weiter."""
    for _ in range(5):
        port = free_port()
        proc = subprocess.Popen([sys.executable, "-I", script, "--dir", folder, "--port", str(port)],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        line = proc.stdout.readline()
        if "auf TCP-Port %d" % port in line:
            return proc, port
        output = line + proc.communicate()[0]
        if "Address already in use" not in output:
            sys.exit("FEHLER: Dienst startet nicht:\n" + output)
        print("PORTFEHLER: %d war doch belegt, neuer Versuch" % port)
    sys.exit("FEHLER: kein freier Port für den Dienst")


def manifest(files):
    data = json.dumps({"format": 1, "game": "mongo-party", "kind": "vorschauvideos",
                       "videos": [{"name": f[:-4], "file": f, "size": 1, "sha256": "0" * 64} for f in files]})
    return json.dumps({"format": 1, "data": data, "signature": ""})


def request(port, method, path):
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
    conn.request(method, path)
    response = conn.getresponse()
    body = response.read()
    conn.close()
    return response.status, body, response


def test_server(tmp):
    folder = os.path.join(tmp, "vorschau")
    os.makedirs(folder)
    with open(os.path.join(folder, "vorschau.json"), "w") as f:
        f.write(manifest(["sumo_ring.ogv"]))
    shutil.copy(CLIP, os.path.join(folder, "sumo_ring.ogv"))
    shutil.copy(CLIP, os.path.join(folder, "geheim.ogv"))  # liegt da, steht aber nicht im Manifest
    with open(os.path.join(tmp, "passwort.txt"), "w") as f:
        f.write("geheim")
    script = os.path.join(tmp, "vorschau_server.py")
    with open(script, "w") as f:
        f.write(server_code())
    proc, port = start_server(script, folder)
    try:
        status, body, _ = request(port, "GET", "/vorschau/vorschau.json")
        check(status == 200 and json.loads(body)["format"] == 1, "Manifest kommt nicht (%d)" % status)
        status, body, response = request(port, "GET", "/vorschau/sumo_ring.ogv")
        check(status == 200 and body == open(CLIP, "rb").read(), "Video kommt nicht vollständig (%d)" % status)
        check(response.getheader("Content-Type") == "video/ogg", "falscher Content-Type")
        status, body, response = request(port, "HEAD", "/vorschau/sumo_ring.ogv")
        check(status == 200 and body == b"" and int(response.getheader("Content-Length")) == os.path.getsize(CLIP),
              "HEAD falsch")
        status, _, _ = request(port, "GET", "/vorschau/sumo_ring.ogv?x=1")
        check(status == 200, "Video mit Query kommt nicht")
        for path in ["/vorschau/geheim.ogv", "/vorschau/", "/", "/vorschau", "/vorschau/../passwort.txt",
                     "/passwort.txt", "/vorschau/%2e%2e/passwort.txt", "/vorschau/..%2fpasswort.txt",
                     "/vorschau//sumo_ring.ogv", "/vorschau/SUMO_RING.ogv",
                     "/vorschau/vorschau.json/../geheim.ogv", "/vorschau/sumo_ring.ogv/"]:
            status, body, _ = request(port, "GET", path)
            check(status == 404 and b"OggS" not in body and b"geheim" not in body, "%s liefert %d" % (path, status))
        for method in ["POST", "PUT", "DELETE", "OPTIONS"]:
            status, _, _ = request(port, method, "/vorschau/sumo_ring.ogv")
            check(status in (405, 501), "%s ist erlaubt (%d)" % (method, status))
        # Neues Manifest: gilt sofort, ohne Neustart
        time.sleep(0.05)
        with open(os.path.join(folder, "vorschau.json"), "w") as f:
            f.write(manifest(["geheim.ogv"]))
        os.utime(os.path.join(folder, "vorschau.json"), (time.time() + 5, time.time() + 5))
        check(request(port, "GET", "/vorschau/geheim.ogv")[0] == 200, "neues Manifest gilt nicht")
        check(request(port, "GET", "/vorschau/sumo_ring.ogv")[0] == 404, "altes Video noch erlaubt")
        # Kaputtes Manifest: nichts mehr erlaubt, Dienst läuft weiter
        with open(os.path.join(folder, "vorschau.json"), "w") as f:
            f.write("{kaputt")
        os.utime(os.path.join(folder, "vorschau.json"), (time.time() + 10, time.time() + 10))
        check(request(port, "GET", "/vorschau/geheim.ogv")[0] == 404, "Video trotz kaputtem Manifest")
        check(proc.poll() is None, "Dienst ist abgestürzt")
    finally:
        proc.kill()
        proc.wait()


def test_publish(tmp):
    key = os.path.join(tmp, "key.pem")
    subprocess.run(["openssl", "genpkey", "-quiet", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048",
                    "-out", key], check=True)
    folder = os.path.join(tmp, "videos")
    os.makedirs(folder)
    shutil.copy(CLIP, os.path.join(folder, "sumo_ring.ogv"))
    shutil.copy(CLIP, os.path.join(folder, "flieger-flak.ogv"))
    env = dict(os.environ, MONGO_PARTY_KEY=key)
    result = subprocess.run(["bash", PUBLISH, "--probe", folder], env=env, capture_output=True, text=True)
    check(result.returncode == 0, "Probe scheitert: " + result.stderr + result.stdout)
    with open(os.path.join(folder, "vorschau.json"), encoding="ascii") as f:
        outer = json.load(f)
    data = json.loads(outer["data"])
    check(data["game"] == "mongo-party" and data["kind"] == "vorschauvideos" and data["format"] == 1,
          "Kopf des Manifests falsch")
    names = [v["name"] for v in data["videos"]]
    check(names == ["flieger-flak", "sumo_ring"], "Videos im Manifest: %s" % names)
    video = data["videos"][1]
    check(video["file"] == "sumo_ring.ogv" and video["size"] == os.path.getsize(CLIP), "Eintrag falsch")
    import hashlib
    check(video["sha256"] == hashlib.sha256(open(CLIP, "rb").read()).hexdigest(), "Hash falsch")
    with open(os.path.join(tmp, "data"), "wb") as f:
        f.write(outer["data"].encode("ascii"))
    with open(os.path.join(tmp, "sig"), "wb") as f:
        f.write(base64.b64decode(outer["signature"]))
    pub = subprocess.run(["openssl", "pkey", "-in", key, "-pubout"], capture_output=True, check=True).stdout
    with open(os.path.join(tmp, "pub.pem"), "wb") as f:
        f.write(pub)
    verify = subprocess.run(["openssl", "dgst", "-sha256", "-verify", os.path.join(tmp, "pub.pem"), "-signature",
                             os.path.join(tmp, "sig"), os.path.join(tmp, "data")], capture_output=True)
    check(verify.returncode == 0, "Signatur stimmt nicht")
    # Falsche Dateien werden abgelehnt
    for bad, content in [("Sumo.ogv", None), ("gibtsnicht.ogv", None), ("sumo_ring-x.ogv", b"kein Film")]:
        other = os.path.join(tmp, "falsch_" + bad)
        os.makedirs(other)
        if content is None:
            shutil.copy(CLIP, os.path.join(other, bad))
        else:
            with open(os.path.join(other, bad), "wb") as f:
                f.write(content)
        result = subprocess.run(["bash", PUBLISH, "--probe", other], env=env, capture_output=True, text=True)
        check(result.returncode != 0 and not os.path.exists(os.path.join(other, "vorschau.json")),
              "%s wird angenommen" % bad)


def test_toggle(tmp):
    presets = os.path.join(tmp, "export_presets.cfg")
    shutil.copy(os.path.join(ROOT, "export_presets.cfg"), presets)
    original = open(presets, encoding="utf-8").read()
    toggle = os.path.join(ROOT, "tools", "vorschau_im_release.sh")
    env = dict(os.environ, PRESETS=presets)

    def run(arg):
        return subprocess.run(["bash", toggle, arg], env=env, capture_output=True, text=True).stdout.strip()
    before = run("status").rsplit(" ", 1)[-1]
    check(before in ("an", "aus"), "Stand im Repo uneinheitlich: " + before)
    run("aus")
    run("aus")
    text = open(presets, encoding="utf-8").read()
    filters = re.findall(r'^exclude_filter="([^"]*)"', text, re.M)
    check(filters and all(f.split(", ").count("assets/ladeclips/*.ogv") == 1 for f in filters), "aus wirkt nicht: %s" % filters)
    check(run("status").endswith(": aus"), "Status nach aus falsch")
    run("an")
    check("ladeclips" not in open(presets, encoding="utf-8").read() and run("status").endswith(": an"), "an wirkt nicht")
    run(before)
    check(open(presets, encoding="utf-8").read() == original, "Umschalten ändert mehr als den Filter")


def test_keys():
    """Der Schlüssel im Spiel (core/preview_videos.gd) ist der aus server_update.sh."""
    pem = re.search(r"-----BEGIN PUBLIC KEY-----.*?-----END PUBLIC KEY-----",
                    open(UPDATE, encoding="utf-8").read(), re.S).group(0)
    game = open(os.path.join(ROOT, "core", "preview_videos.gd"), encoding="utf-8").read()
    check(pem in game, "Schlüssel in core/preview_videos.gd passt nicht zu tools/server_update.sh")


def main():
    tmp = tempfile.mkdtemp(prefix="vorschau_test_", dir=os.environ.get("TMPDIR"))
    try:
        test_keys()
        test_server(tmp)
        test_publish(tmp)
        test_toggle(tmp)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print("%d Prüfungen, %d Fehler" % (checks, failed))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()

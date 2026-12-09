#!/usr/bin/env python3
"""Hilfsbefehle für tools/release.sh: zippen, Manifest schreiben, unterschreiben, prüfen.

Braucht nur die Python-Standardbibliothek und openssl. Das Manifest liest der Launcher
(github.com/NiklasVelo/mongo-party-launcher); dessen README beschreibt das Format.
"""
import argparse
import base64
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import zipfile
from datetime import datetime, timezone

MANIFEST_FORMAT = 2


def make_zip(args):
    """Packt Dateien flach in ein Zip. Programme behalten das Ausführbar-Recht."""
    with zipfile.ZipFile(args.out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for path in args.files:
            info = zipfile.ZipInfo.from_file(path, os.path.basename(path))
            info.compress_type = zipfile.ZIP_DEFLATED
            mode = 0o755 if path.endswith((".x86_64", ".exe")) else 0o644
            info.external_attr = (0o100000 | mode) << 16
            with open(path, "rb") as f:
                z.writestr(info, f.read(), compresslevel=9)


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def sign(data, key_file):
    """RSA-Unterschrift (PKCS#1 v1.5, SHA-256), Base64."""
    result = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_file, "-binary"],
                            input=data, capture_output=True, check=False)
    if result.returncode != 0:
        sys.exit("FEHLER: Unterschreiben fehlgeschlagen:\n" + result.stderr.decode(errors="replace"))
    return base64.b64encode(result.stdout).decode("ascii")


def write_manifest(args):
    if len(args.notes) > 10000:
        sys.exit("FEHLER: Die Änderungsnotizen sind zu lang (höchstens 10000 Zeichen).")
    platforms = {}
    for spec in args.platform:  # name=zipdatei=startdatei
        name, zip_path, exe = spec.split("=", 2)
        platforms[name] = {
            "file": os.path.basename(zip_path),
            "size": os.path.getsize(zip_path),
            "sha256": sha256_of(zip_path),
            "executable": exe,
        }
    manifest = {
        "format": MANIFEST_FORMAT,
        "game": "mongo-party",
        "version": args.version,
        "released": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "notes": args.notes,
        "min_launcher_version": args.min_launcher,
        "game_port": args.game_port,
        "platforms": platforms,
    }
    # Reines ASCII, damit die unterschriebenen Bytes im Launcher garantiert gleich ankommen.
    data = json.dumps(manifest, ensure_ascii=True, indent=1, sort_keys=True)
    envelope = {"format": MANIFEST_FORMAT, "data": data, "signature": sign(data.encode("ascii"), args.key)}
    with open(args.out, "w", encoding="ascii", newline="\n") as f:
        f.write(json.dumps(envelope, indent=1) + "\n")
    for name, p in platforms.items():
        print("  %-8s %s  %d Bytes" % (name, p["sha256"], p["size"]))


def verify(args):
    """Passt die Unterschrift des Manifests zum Schlüssel?"""
    with open(args.manifest, encoding="utf-8") as f:
        envelope = json.load(f)
    with tempfile.TemporaryDirectory() as tmp:
        pub, sig = os.path.join(tmp, "pub.pem"), os.path.join(tmp, "sig")
        subprocess.run(["openssl", "pkey", "-in", args.key, "-pubout", "-out", pub], check=True, capture_output=True)
        with open(sig, "wb") as f:
            f.write(base64.b64decode(envelope["signature"]))
        ok = subprocess.run(["openssl", "dgst", "-sha256", "-verify", pub, "-signature", sig],
                            input=envelope["data"].encode("utf-8"), capture_output=True, check=False).returncode == 0
    sys.exit(0 if ok else 1)


def newer(args):
    """Exit-Code 0, wenn Version a größer als b ist (oder b keine Versionsnummer ist)."""
    def numbers(v):
        return [int(x) for x in v.split(".")]
    try:
        sys.exit(0 if numbers(args.a) > numbers(args.b) else 1)
    except ValueError:
        sys.exit(0)


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(required=True)
    p = sub.add_parser("zip")
    p.add_argument("out")
    p.add_argument("files", nargs="+")
    p.set_defaults(run=make_zip)
    p = sub.add_parser("manifest")
    p.add_argument("--version", required=True)
    p.add_argument("--notes", default="")
    p.add_argument("--min-launcher", required=True)
    p.add_argument("--game-port", type=int, required=True)
    p.add_argument("--key", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--platform", action="append", required=True)
    p.set_defaults(run=write_manifest)
    p = sub.add_parser("verify")
    p.add_argument("--key", required=True)
    p.add_argument("manifest")
    p.set_defaults(run=verify)
    p = sub.add_parser("newer")
    p.add_argument("a")
    p.add_argument("b")
    p.set_defaults(run=newer)
    args = parser.parse_args()
    args.run(args)


if __name__ == "__main__":
    main()

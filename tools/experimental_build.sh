#!/usr/bin/env bash
# Baut den experimentellen Build (Stand von dev, mit Entwicklerwerkzeugen) für Linux und Windows.
#
#   tools/experimental_build.sh [AUSGABEORDNER]     Standard: build/experimental/out
#
# Normalerweise ruft das der GitHub-Workflow bei jedem Push auf dev auf
# (.github/workflows/experimental.yml). Unterschiede zum Release (tools/release.sh):
# - Debug-Export (--export-debug) der Presets "Linux Experimental"/"Windows Experimental" mit
#   Feature-Tag "experimental": OS.is_debug_build() ist an, also auch --unlock-all, Godots
#   Debug-Ausgaben und Konsole (Windows: MongoParty.console.exe).
# - Version "<X.Y.Z>-experimental.<Commit>": Spielt nur mit genau demselben Build zusammen,
#   nie mit dem veröffentlichten Server.
# - Eigener Datenordner ("Mongo Party Experimental"), das installierte Spiel bleibt unberührt.
# - KEIN Manifest, KEINE Signatur, kein Schlüssel nötig: Der Launcher kann ihn nie installieren.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
GODOT_VERSION_NEEDED="4.7.2"
OUT="${1:-$ROOT/build/experimental/out}"

die() { echo "FEHLER: $*" >&2; exit 1; }

for tool in python3 git "$GODOT"; do
	command -v "$tool" >/dev/null || die "$tool wird gebraucht."
done
FOUND="$("$GODOT" --version 2>/dev/null | tail -n 1)"
[[ "$FOUND" == "$GODOT_VERSION_NEEDED".* ]] || die "Godot $GODOT_VERSION_NEEDED nötig, gefunden: $FOUND"
cd "$ROOT"

COMMIT="$(git rev-parse --short=7 HEAD)"
BASE="$(sed -n 's|^config/version="\([0-9]*\.[0-9]*\.[0-9]*\)\(-dev\)\{0,1\}"$|\1|p' project.godot)"
[ -n "$BASE" ] || die "config/version in project.godot muss die Form 1.2.3-dev haben."
# Höchstens 32 Zeichen: So viel vergleicht die Versionsprüfung beim Verbinden.
VERSION="$BASE-experimental.$COMMIT"

# Version nur für den Build eintragen, danach zurücknehmen.
trap 'git checkout -q -- project.godot' EXIT
sed -i "s|^config/version=.*|config/version=\"$VERSION\"|" project.godot

BUILD="$ROOT/build/experimental"
LOG="$BUILD/export.log"
rm -rf "${BUILD:?}/linux" "${BUILD:?}/windows" "${OUT:?}"
mkdir -p "$BUILD/linux" "$BUILD/windows" "$OUT"
touch "$ROOT/build/.gdignore"
echo "==> Baue experimentellen Build $VERSION"
"$GODOT" --headless --path "$ROOT" --import >"$LOG" 2>&1 || true
export_preset() {
	"$GODOT" --headless --path "$ROOT" --export-debug "$1" "$2" >"$LOG" 2>&1 && [ -s "$2" ] \
		|| { tail -n 30 "$LOG" >&2; die "Export \"$1\" fehlgeschlagen (Log: $LOG)."; }
}
export_preset "Linux Experimental" "$BUILD/linux/MongoParty.x86_64"
export_preset "Windows Experimental" "$BUILD/windows/MongoParty.exe"
[ -s "$BUILD/windows/MongoParty.pck" ] || die "MongoParty.pck fehlt im Windows-Export."
for platform in linux windows; do
	"$GODOT" --headless --path "$ROOT" --script res://tools/credits_schreiben.gd -- "$BUILD/$platform" >"$LOG" 2>&1 \
		&& [ -s "$BUILD/$platform/CREDITS-UND-LIZENZEN.txt" ] || { tail -n 30 "$LOG" >&2; die "Credits und Lizenzen fehlen (Log: $LOG)."; }
done

# Packen: Name immer mit "experimental", damit ihn niemand mit einem Release verwechselt.
python3 - "$BUILD" "$OUT" "$VERSION" "$(git rev-parse HEAD)" <<'PY'
import os, stat, sys, zipfile

build, out, version, commit = sys.argv[1:]
readme = f"""Mongo Party - EXPERIMENTELLER BUILD {version}
Commit {commit} (Branch dev), Debug-Export mit Entwicklerwerkzeugen.

Nicht für normale Partien: Spielt nur mit genau diesem Build zusammen (Version
{version}), nicht mit dem veröffentlichten Spiel oder Server. Daten (Einstellungen,
Anmeldung, Rekorde beim Hosten) liegen in einem eigenen Ordner "Mongo Party Experimental".
Der Launcher kennt diesen Build nicht und installiert ihn nie.

Entwickler-Argumente (Tabelle in docs/entwicklung.md, Abschnitt "Lokal mit mehreren Instanzen testen"),
z. B.:  --host --minigame ID --mutation ID --mode team --quick --unlock-all --bot
Windows: MongoParty.console.exe startet mit Konsolenfenster (Fehler und Log sichtbar).
"""
for name in ("linux", "windows"):
    folder = os.path.join(build, name)
    path = os.path.join(out, f"MongoParty-experimental-{version.rsplit('.', 1)[1]}-{name}.zip")
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for f in sorted(os.listdir(folder)):
            src = os.path.join(folder, f)
            info = zipfile.ZipInfo.from_file(src, f)
            info.compress_type = zipfile.ZIP_DEFLATED
            if f.endswith((".x86_64", ".sh")):  # ausführbar auch nach dem Entpacken
                info.external_attr = (stat.S_IFREG | 0o755) << 16
            with open(src, "rb") as data:
                z.writestr(info, data.read(), compresslevel=9)
        info = zipfile.ZipInfo("EXPERIMENTELL-LIESMICH.txt", info.date_time)
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = (stat.S_IFREG | 0o644) << 16
        z.writestr(info, readme)
    print(path)
PY
echo "$VERSION" > "$OUT/version.txt"
ls -lh "$OUT"

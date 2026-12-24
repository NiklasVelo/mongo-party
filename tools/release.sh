#!/usr/bin/env bash
# Veröffentlicht eine neue Spielversion als GitHub-Release, das der Launcher installiert.
#
# Normalerweise ruft das der GitHub-Workflow bei jedem Push auf main auf
# (.github/workflows/release.yml). Die Versionsnummer zählt automatisch hoch.
#
#   tools/release.sh                              bauen, signieren, veröffentlichen (nur von main)
#   tools/release.sh --dry-run                    nur bauen und signieren, nichts hochladen
#   tools/release.sh --next-version               nächste Versionsnummer ausgeben
#   tools/release.sh --init-key                   einmalig: Signierschlüssel anlegen
#   tools/release.sh --public-key                 öffentlichen Schlüssel ausgeben (für den Launcher)
#
# Der private Schlüssel liegt in ~/.config/mongo-party/release_key.pem (anderer Ort:
# Umgebungsvariable MONGO_PARTY_KEY) und als Secret RELEASE_KEY bei GitHub. UNBEDINGT
# SICHERN: Ohne ihn bekommen verteilte Launcher keine Updates mehr. Nie ins Repo legen.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="devjosh8/mongo-party"
KEY="${MONGO_PARTY_KEY:-$HOME/.config/mongo-party/release_key.pem}"
GODOT="${GODOT:-godot}"
GODOT_VERSION_NEEDED="4.7.2"
MIN_LAUNCHER_VERSION="1.1.0"
GAME_PORT=7777

die() { echo "FEHLER: $*" >&2; exit 1; }
usage() { sed -n '2,11p' "${BASH_SOURCE[0]}"; }

# Nächste Version: project.godot (ohne "-dev"), wenn höher als das letzte Release-Tag,
# sonst letztes Release + 0.0.1. Für 1.1.0 also auf dev config/version="1.1.0-dev" eintragen.
latest_version() {
	git -C "$ROOT" ls-remote --tags --refs origin 'v*' | sed 's|.*refs/tags/v||' \
		| { grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' || true; } | sort -V | tail -n 1
}
next_version() { # $1 = letztes Release (leer = keins)
	local base
	base="$(sed -n 's|^config/version="\([0-9]*\.[0-9]*\.[0-9]*\)\(-dev\)\{0,1\}"$|\1|p' "$ROOT/project.godot")"
	[ -n "$base" ] || die "config/version in project.godot muss die Form 1.2.3-dev haben."
	if [ -z "$1" ] || { [ "$base" != "$1" ] && [ "$(printf '%s\n' "$base" "$1" | sort -V | tail -n 1)" = "$base" ]; }; then
		echo "$base"
	else
		echo "${1%.*}.$((${1##*.} + 1))"
	fi
}

DRY_RUN=false
case "${1:-}" in
	--init-key)
		[ ! -e "$KEY" ] || die "Es gibt schon einen Schlüssel: $KEY (wird nie überschrieben)"
		mkdir -p "$(dirname "$KEY")"
		( umask 077; openssl genpkey -quiet -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out "$KEY" )
		echo "Schlüssel angelegt: $KEY"
		echo "Jetzt sichern (z. B. Passwortmanager oder USB-Stick)!"
		exit 0 ;;
	--public-key)
		[ -f "$KEY" ] || die "Kein Schlüssel ($KEY). Anlegen: tools/release.sh --init-key"
		openssl pkey -in "$KEY" -pubout
		exit 0 ;;
	--next-version) LATEST="$(latest_version)"; next_version "$LATEST"; exit 0 ;;
	-h|--help) usage; exit 0 ;;
	--dry-run) DRY_RUN=true; shift ;;
esac
[ $# -eq 0 ] || { usage >&2; exit 1; }

# --- Prüfungen -------------------------------------------------------------------
[ -f "$KEY" ] || die "Kein Schlüssel ($KEY). Anlegen: tools/release.sh --init-key"
for tool in python3 openssl git "$GODOT"; do
	command -v "$tool" >/dev/null || die "$tool wird gebraucht."
done
FOUND="$("$GODOT" --version 2>/dev/null | tail -n 1)"
[[ "$FOUND" == "$GODOT_VERSION_NEEDED".* ]] || die "Godot $GODOT_VERSION_NEEDED nötig, gefunden: $FOUND"
cd "$ROOT"
[ -z "$(git status --porcelain)" ] || die "Es gibt uncommittete Änderungen. Erst committen."
if ! $DRY_RUN; then
	command -v gh >/dev/null || die "gh (GitHub-CLI) wird gebraucht."
	gh auth status >/dev/null 2>&1 || die "Nicht bei GitHub angemeldet. Erst: gh auth login"
	[ "$(git branch --show-current)" = main ] || die "Releases gibt es nur vom Branch main."
	[ -n "${GITHUB_ACTIONS:-}" ] || git fetch -q origin main
	[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || die "main und origin/main sind verschieden. Erst git pull / git push."
fi
LATEST="$(latest_version)"
VERSION="$(next_version "$LATEST")"
# Änderungsnotizen: docs/patchnotes/<Version>.md, sonst ein allgemeiner Satz. Nie Commit-Titel:
# Die nennen Minispiele beim Namen und verraten so Überraschungen.
if [ -n "$LATEST" ]; then
	git fetch -q origin tag "v$LATEST"
	[ -n "$(git log --no-merges --max-count=1 --format=%h "v$LATEST..HEAD")" ] || { echo "Keine neuen Commits seit $LATEST, nichts zu tun."; exit 0; }
	NOTES="Neue Version mit Neuerungen und Verbesserungen"
else
	NOTES="Erste Version im Launcher"
fi
# Von Hand geschriebene Notizen haben Vorrang (reiner Text, der Launcher zeigt kein Markdown).
NOTES_FILE="$ROOT/docs/patchnotes/$VERSION.md"
[ ! -s "$NOTES_FILE" ] || NOTES="$(cat "$NOTES_FILE")"

# --- Version eintragen (nur für den Build, wird danach zurückgenommen) ---------------
trap 'git checkout -q -- project.godot' EXIT
sed -i "s|^config/version=.*|config/version=\"$VERSION\"|" project.godot

# --- Bauen -------------------------------------------------------------------------
OUT="$ROOT/build/release/$VERSION"
LOG="$ROOT/build/release/export.log"
rm -rf "${OUT:?}"
mkdir -p "$OUT/linux" "$OUT/windows"
touch "$ROOT/build/.gdignore"
echo "==> Baue Mongo Party $VERSION"
"$GODOT" --headless --path "$ROOT" --import >"$LOG" 2>&1 || true
export_preset() {
	"$GODOT" --headless --path "$ROOT" --export-release "$1" "$2" >"$LOG" 2>&1 && [ -s "$2" ] \
		|| { tail -n 30 "$LOG" >&2; die "Export \"$1\" fehlgeschlagen (Log: $LOG)."; }
}
export_preset Linux "$OUT/linux/MongoParty.x86_64"
export_preset Windows "$OUT/windows/MongoParty.exe"
[ -s "$OUT/windows/MongoParty.pck" ] || die "MongoParty.pck fehlt im Windows-Export."
python3 tools/icon_pruefen.py "$OUT/windows/MongoParty.exe" icon.ico || die "MongoParty.exe trägt nicht das Spiel-Icon."

"$GODOT" --headless --path "$ROOT" --script res://tools/credits_schreiben.gd -- "$OUT" >"$LOG" 2>&1 \
	&& [ -s "$OUT/CREDITS-UND-LIZENZEN.txt" ] || { tail -n 30 "$LOG" >&2; die "Credits und Lizenzen fehlen (Log: $LOG)."; }

# --- Packen und signieren ------------------------------------------------------------
# Format: README des Launchers, Abschnitt „Spiel-Release: Dateien und Manifest“.
python3 - "$OUT" "$VERSION" "$NOTES" "$MIN_LAUNCHER_VERSION" "$GAME_PORT" "$KEY" <<'PY'
import base64, datetime, hashlib, json, os, subprocess, sys, zipfile

out, version, notes, min_launcher, port, key = sys.argv[1:]
platforms = {}
# Dateien liegen flach im Zip; die Startdatei steht immer an erster Stelle.
for name, files in (("linux", ["MongoParty.x86_64"]), ("windows", ["MongoParty.exe", "MongoParty.pck"])):
    file = "MongoParty-%s-%s.zip" % (version, name)
    path = os.path.join(out, file)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for f in files:
            z.write(os.path.join(out, name, f), f)
        z.write(os.path.join(out, "CREDITS-UND-LIZENZEN.txt"), "CREDITS-UND-LIZENZEN.txt")
    with open(path, "rb") as f:
        sha = hashlib.file_digest(f, "sha256").hexdigest()
    platforms[name] = {"file": file, "size": os.path.getsize(path), "sha256": sha, "executable": files[0]}

data = json.dumps({
    "format": 2, "game": "mongo-party", "version": version,
    "released": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "notes": notes, "min_launcher_version": min_launcher, "game_port": int(port), "platforms": platforms,
})  # ensure_ascii: signiert werden genau diese Bytes
sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key, "-binary"],
                     input=data.encode("ascii"), capture_output=True, check=True).stdout
with open(os.path.join(out, "manifest.json"), "w", encoding="ascii") as f:
    json.dump({"format": 2, "data": data, "signature": base64.b64encode(sig).decode()}, f)
PY
FILES=("$OUT/manifest.json" "$OUT/MongoParty-$VERSION-linux.zip" "$OUT/MongoParty-$VERSION-windows.zip")
ls -lh "${FILES[@]}"
if $DRY_RUN; then
	echo "==> Probelauf fertig, nichts hochgeladen: $OUT"
	exit 0
fi

# --- Veröffentlichen -----------------------------------------------------------------
# gh lädt erst alle Dateien in einen Entwurf hoch und veröffentlicht dann: Launcher sehen
# nie ein halbes Release.
gh release create "v$VERSION" "${FILES[@]}" --repo "$REPO" --target "$(git rev-parse HEAD)" \
	--title "Mongo Party $VERSION" --notes "$NOTES" --latest
echo "==> Veröffentlicht. Läuft ein Server, braucht er dieselbe Version: $OUT/linux/MongoParty.x86_64"

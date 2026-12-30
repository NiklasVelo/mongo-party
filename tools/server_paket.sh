#!/usr/bin/env bash
# Baut das Serverpaket zum Selbst-Hosten für Linux und Windows (docs/server-hosten.md). Lädt nichts hoch.
#
#   tools/server_paket.sh [--version X.Y.Z] [AUSGABEORDNER]     Standard: build/server/out
#   tools/server_paket.sh --pack DATEI.pck                      nur die Spieldaten, ohne Exportvorlagen (zum Testen)
#
# Server und Spieler brauchen genau dieselbe Version. Ohne --version gilt das Release-Tag des ausgecheckten Commits
# (v3.7.0), sonst config/version aus project.godot (3.7.0-dev). Für ein Release also dessen Tag auschecken.
#
# Export mit den Presets „Linux Server“ und „Windows Server“: dasselbe Spiel, startet von selbst ohne Fenster, ohne die
# Clips des Ladescreens. In die Pakete kommt nur, was unten bei FILES steht: kein Schlüssel, keine ausgefüllte
# Einstellungsdatei, nichts vom Konto-Dienst.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
GODOT_VERSION_NEEDED="4.7.2"
OUT="$ROOT/build/server/out"
VERSION=""
PACK=""

die() { echo "FEHLER: $*" >&2; exit 1; }
while [ $# -gt 0 ]; do
	case "$1" in
		--version) VERSION="${2:-}"; [ -n "$VERSION" ] || die "--version braucht eine Nummer."; shift 2 ;;
		--pack) PACK="$(realpath -m "${2:?}")"; shift 2 ;;
		-h|--help) sed -n '2,13p' "${BASH_SOURCE[0]}"; exit 0 ;;
		-*) die "Unbekannt: $1" ;;
		*) OUT="$(realpath -m "$1")"; shift ;;
	esac
done
for tool in python3 git "$GODOT"; do
	command -v "$tool" >/dev/null || die "$tool wird gebraucht."
done
FOUND="$("$GODOT" --version 2>/dev/null | tail -n 1)"
[[ "$FOUND" == "$GODOT_VERSION_NEEDED".* ]] || die "Godot $GODOT_VERSION_NEEDED nötig, gefunden: $FOUND"
cd "$ROOT"

if [ -z "$VERSION" ]; then
	VERSION="$(git tag --points-at HEAD 'v[0-9]*.[0-9]*.[0-9]*' | sort -V | tail -n 1)"
	VERSION="${VERSION#v}"
	[ -n "$VERSION" ] || VERSION="$(sed -n 's|^config/version="\(.*\)"$|\1|p' project.godot)"
fi
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || die "Seltsame Version: $VERSION"

BUILD="$ROOT/build/server"
LOG="$BUILD/export.log"
mkdir -p "$BUILD"
touch "$ROOT/build/.gdignore"
# Version nur für den Build eintragen, danach genau die vorherige Datei zurück.
KEEP="$(mktemp)"
cp project.godot "$KEEP"
trap 'cp "$KEEP" "$ROOT/project.godot"; rm -f "$KEEP"' EXIT
sed -i "s|^config/version=.*|config/version=\"$VERSION\"|" project.godot
echo "==> Baue Serverpaket $VERSION"
"$GODOT" --headless --path "$ROOT" --import >"$LOG" 2>&1 || true

export_preset() { # ART PRESET DATEI
	"$GODOT" --headless --path "$ROOT" "$1" "$2" "$3" >"$LOG" 2>&1 && [ -s "$3" ] || {
		tail -n 30 "$LOG" >&2
		! grep -q "export template" "$LOG" || echo "Es fehlen die Exportvorlagen von Godot $GODOT_VERSION_NEEDED (Editor: Editor > Exportvorlagen verwalten)." >&2
		die "Export „$2“ fehlgeschlagen (Log: $LOG)."
	}
}
if [ -n "$PACK" ]; then
	mkdir -p "$(dirname "$PACK")"
	export_preset --export-pack "Linux Server" "$PACK"
	ls -lh "$PACK"
	exit 0
fi

rm -rf "${BUILD:?}/linux" "${BUILD:?}/windows"
mkdir -p "$BUILD/linux" "$BUILD/windows" "$OUT"
export_preset --export-release "Linux Server" "$BUILD/linux/MongoParty-Server.x86_64"
export_preset --export-release "Windows Server" "$BUILD/windows/MongoParty-Server.exe"
"$GODOT" --headless --path "$ROOT" --script res://tools/credits_schreiben.gd -- "$BUILD" >"$LOG" 2>&1 \
	&& [ -s "$BUILD/CREDITS-UND-LIZENZEN.txt" ] || { tail -n 30 "$LOG" >&2; die "Credits und Lizenzen fehlen (Log: $LOG)."; }

python3 tools/server_paket_packen.py "$BUILD" "$OUT" "$VERSION"
ls -lh "$OUT"

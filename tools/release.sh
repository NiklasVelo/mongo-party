#!/usr/bin/env bash
# Veröffentlicht eine neue Spielversion als GitHub-Release. Anleitung: docs/RELEASE.md
#
#   tools/release.sh 1.2.0 --notes "Was neu ist"   bauen, unterschreiben, veröffentlichen
#   tools/release.sh 1.2.0 --dry-run               nur bauen und unterschreiben, nichts hochladen
#   tools/release.sh --setup                       einmalig: Schlüssel zum Unterschreiben erzeugen
#   tools/release.sh --public-key                  öffentlichen Schlüssel anzeigen
#
# --notes-file DATEI liest die Änderungsnotizen aus einer Datei. Umgebungsvariablen:
# GODOT (Standard: godot), MONGO_RELEASE_KEY (Standard: ~/.config/mongo-party/release_key.pem).
set -euo pipefail

REPO="devjosh8/mongo-party"
LAUNCHER_URL="https://github.com/NiklasVelo/mongo-party-launcher/releases/latest"
GODOT_VERSION_NEEDED="4.7.2"
# Ältester Launcher, der dieses Release installieren darf.
MIN_LAUNCHER_VERSION="1.1.0"
GAME_PORT=7777

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
KEY="${MONGO_RELEASE_KEY:-$HOME/.config/mongo-party/release_key.pem}"

die() { echo "FEHLER: $*" >&2; exit 1; }
step() { echo; echo "==> $*"; }
usage() { sed -n '2,10p' "${BASH_SOURCE[0]}"; }
helper() { python3 "$ROOT/tools/release_helper.py" "$@"; }

MODE=""; VERSION=""; NOTES=""; DRY_RUN=0
while [ $# -gt 0 ]; do
	case "$1" in
		--setup) MODE=setup ;;
		--public-key) MODE=public-key ;;
		--dry-run) DRY_RUN=1 ;;
		--notes) NOTES="${2:?--notes braucht einen Text}"; shift ;;
		--notes-file) NOTES="$(cat -- "${2:?--notes-file braucht eine Datei}")"; shift ;;
		-h|--help) usage; exit 0 ;;
		-*) die "Unbekannter Schalter: $1 (Hilfe: tools/release.sh --help)" ;;
		*) [ -z "$VERSION" ] || die "Nur eine Versionsnummer angeben."; VERSION="$1" ;;
	esac
	shift
done
cd "$ROOT"
command -v openssl >/dev/null || die "openssl fehlt (sudo apt install openssl)."
case "$(realpath -m "$KEY")" in
	"$ROOT"/*) die "Der private Schlüssel darf nicht im Repo liegen ($KEY)." ;;
esac

# --- Schlüssel -----------------------------------------------------------------
if [ "$MODE" = setup ]; then
	if [ -e "$KEY" ]; then
		echo "Der Schlüssel ist schon da und bleibt unverändert: $KEY"
	else
		mkdir -p "$(dirname "$KEY")"
		(umask 077 && openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out "$KEY" 2>/dev/null) \
			|| die "Der Schlüssel konnte nicht erzeugt werden."
		echo "Schlüssel erzeugt: $KEY"
		echo
		echo "  WICHTIG: Sichere diese Datei jetzt (Passwortmanager oder USB-Stick) und gib sie"
		echo "  niemandem. Geht sie verloren, bekommen die Spieler keine Updates mehr, bis"
		echo "  alle einen neuen Launcher haben."
	fi
	echo
	echo "Diesen ÖFFENTLICHEN Schlüssel an Niklas schicken (kommt in den Launcher):"
	echo
	MODE=public-key
fi
if [ "$MODE" = public-key ]; then
	[ -f "$KEY" ] || die "Noch kein Schlüssel ($KEY). Einmalig: tools/release.sh --setup"
	openssl pkey -in "$KEY" -pubout
	exit 0
fi

# --- Prüfen --------------------------------------------------------------------
[ -n "$VERSION" ] || { usage; exit 1; }
[[ "$VERSION" =~ ^(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})$ ]] || die "Version bitte als Zahl.Zahl.Zahl angeben, z. B. 1.2.0"
TAG="v$VERSION"
[ -f "$KEY" ] || die "Noch kein Schlüssel ($KEY). Einmalig: tools/release.sh --setup
  Hattest du schon einen, dann spiel die Sicherung zurück. Ein neuer Schlüssel passt nicht zu den verteilten Launchern."
command -v python3 >/dev/null || die "python3 fehlt (sudo apt install python3)."
command -v "$GODOT" >/dev/null 2>&1 || die "Godot nicht gefunden ($GODOT). Umgebungsvariable GODOT setzen."
FOUND="$("$GODOT" --version 2>/dev/null | tail -n 1)"
[[ "$FOUND" == "$GODOT_VERSION_NEEDED".* ]] || die "Godot $GODOT_VERSION_NEEDED nötig, gefunden: $FOUND"

TMP="$(mktemp -d)"
DRAFT=0
cleanup() {
	# Bei Abbruch den eigenen Entwurf wieder entfernen, nie ein veröffentlichtes Release.
	if [ "$DRAFT" = 1 ] && [ "$(gh release view "$TAG" --repo "$REPO" --json isDraft --jq .isDraft 2>/dev/null)" = true ]; then
		echo "Entferne den unfertigen Entwurf $TAG ..." >&2
		gh release delete "$TAG" --repo "$REPO" --yes >&2 || echo "Bitte von Hand löschen: gh release delete $TAG --repo $REPO" >&2
	fi
	rm -rf "${TMP:?}"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

if [ "$DRY_RUN" = 0 ]; then
	step "Prüfe Git und GitHub"
	command -v gh >/dev/null || die "gh fehlt (GitHub-Kommandozeile): https://cli.github.com"
	gh auth status >/dev/null 2>&1 || die "Nicht bei GitHub angemeldet. Einmalig: gh auth login"
	[ -z "$(git status --porcelain)" ] || die "Es gibt nicht committete Änderungen oder neue Dateien. Erst committen und pushen."
	COMMIT="$(git rev-parse HEAD)"
	[ "$(gh api "repos/$REPO/commits/main" --jq .sha)" = "$COMMIT" ] \
		|| die "Dein Stand ist nicht der Stand von main auf GitHub. Erst: git push (bzw. git pull)"
	# Über gh api, das sieht auch Entwürfe und geht mit älteren gh-Versionen.
	gh api "repos/$REPO/releases?per_page=100" --paginate --jq '.[] | "\(.tag_name) \(.draft)"' > "$TMP/releases"
	gh api "repos/$REPO/git/matching-refs/tags/$TAG" --jq '.[].ref' > "$TMP/tags"
	if grep -qE "^${TAG//./\\.} " "$TMP/releases" || grep -qxF "refs/tags/$TAG" "$TMP/tags"; then
		die "$TAG gibt es auf GitHub schon (vielleicht als Entwurf). Neue Versionsnummer wählen.
  Liste: gh release list --repo $REPO"
	fi
	LATEST=""
	if grep -q ' false$' "$TMP/releases"; then
		LATEST="$(gh api "repos/$REPO/releases/latest" --jq .tag_name)"
	fi
	if [ -n "$LATEST" ]; then
		helper newer "$VERSION" "${LATEST#v}" || die "Die Version muss größer sein als die letzte ($LATEST)."
		# Anderer Schlüssel als beim letzten Mal? Dann würde jeder Launcher das Update ablehnen.
		if gh release view "$LATEST" --repo "$REPO" --json assets --jq '.assets[].name' | grep -qxF manifest.json; then
			gh release download "$LATEST" --repo "$REPO" --pattern manifest.json --dir "$TMP"
			helper verify --key "$KEY" "$TMP/manifest.json" \
				|| die "$KEY ist nicht der Schlüssel, mit dem $LATEST unterschrieben wurde.
  Die Launcher würden das Update ablehnen. Spiel die Sicherung des richtigen Schlüssels zurück."
		fi
	fi
fi

# --- Bauen und unterschreiben ----------------------------------------------------
OUT="$ROOT/build/release/$VERSION"
rm -rf "${OUT:?}"
mkdir -p "$OUT/linux" "$OUT/windows"

export_preset() {
	if ! "$GODOT" --headless --path "$ROOT" --export-release "$1" "$2" >"$OUT/export.log" 2>&1 || [ ! -s "$2" ]; then
		tail -n 30 "$OUT/export.log" >&2
		die "Export \"$1\" fehlgeschlagen (Log: $OUT/export.log). Sind die Export-Vorlagen für $GODOT_VERSION_NEEDED installiert?"
	fi
	echo "  $1 fertig"
}
step "Baue Version $VERSION"
"$GODOT" --headless --path "$ROOT" --import >"$OUT/import.log" 2>&1 || true
export_preset Linux "$OUT/linux/MongoParty.x86_64"
export_preset Windows "$OUT/windows/MongoParty.exe"

step "Packe und unterschreibe"
LINUX_ZIP="$OUT/MongoParty-$VERSION-linux.zip"
WINDOWS_ZIP="$OUT/MongoParty-$VERSION-windows.zip"
helper zip "$LINUX_ZIP" "$OUT/linux/MongoParty.x86_64"
helper zip "$WINDOWS_ZIP" "$OUT/windows/MongoParty.exe" "$OUT/windows/MongoParty.pck"
helper manifest --version "$VERSION" --notes "$NOTES" --min-launcher "$MIN_LAUNCHER_VERSION" \
	--game-port "$GAME_PORT" --key "$KEY" --out "$OUT/manifest.json" \
	--platform "linux=$LINUX_ZIP=MongoParty.x86_64" \
	--platform "windows=$WINDOWS_ZIP=MongoParty.exe"
helper verify --key "$KEY" "$OUT/manifest.json" || die "Die Unterschrift ist ungültig."

if [ "$DRY_RUN" = 1 ]; then
	step "Probelauf fertig, nichts hochgeladen. Ergebnis: build/release/$VERSION/"
	exit 0
fi

# --- Veröffentlichen -------------------------------------------------------------
# Erst als unsichtbarer Entwurf mit allen Dateien, dann auf einen Schlag veröffentlichen:
# "latest" zeigt nie auf ein halb fertiges Release.
[ "$(git rev-parse HEAD)" = "$COMMIT" ] && git diff --quiet HEAD || die "Der Stand hat sich während des Bauens geändert. Nichts hochgeladen, bitte neu starten."
step "Lade Entwurf $TAG hoch"
printf '%s\n\nSpielen: [Mongo Party Launcher](%s) herunterladen. Er installiert und aktualisiert das Spiel.\n' \
	"${NOTES:-Version $VERSION}" "$LAUNCHER_URL" > "$TMP/notes.md"
FILES=("$LINUX_ZIP" "$WINDOWS_ZIP" "$OUT/manifest.json")
DRAFT=1
gh release create "$TAG" --repo "$REPO" --target "$COMMIT" --title "Mongo Party $VERSION" \
	--notes-file "$TMP/notes.md" --draft "${FILES[@]}"

for f in "${FILES[@]}"; do echo "$(basename "$f") $(wc -c < "$f" | tr -d ' ')"; done | sort > "$TMP/soll"
gh release view "$TAG" --repo "$REPO" --json assets --jq '.assets[] | "\(.name) \(.size)"' | sort > "$TMP/ist"
diff "$TMP/soll" "$TMP/ist" >&2 || die "Im Entwurf fehlt etwas (siehe oben). Nichts veröffentlicht, bitte noch einmal starten."

step "Veröffentliche $TAG"
gh release edit "$TAG" --repo "$REPO" --draft=false --latest
DRAFT=0

step "Fertig: https://github.com/$REPO/releases/tag/$TAG"
echo "  Die Launcher finden Version $VERSION ab jetzt."
echo "  Denk an den Spielserver (docs/SPIELSERVER.md): Er muss denselben Stand haben."

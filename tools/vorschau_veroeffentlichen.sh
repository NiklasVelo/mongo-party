#!/usr/bin/env bash
# Veröffentlicht Vorschauvideos für die Spielserver (docs/release.md, „Vorschauvideos vom Server“).
#
#   tools/vorschau_veroeffentlichen.sh ORDNER          neue/geänderte ORDNER/*.ogv hochladen, Manifest signieren
#   tools/vorschau_veroeffentlichen.sh --entfernen NAME …   Videos (z. B. sumo_ring, flieger-flak) herausnehmen
#   tools/vorschau_veroeffentlichen.sh --probe ORDNER  nur ORDNER/vorschau.json bauen und signieren, nichts hochladen
#
# Die Videos liegen nicht im Spiel-Release, sondern im Pre-Release "vorschauvideos" desselben Repos (der
# Launcher sieht nur releases/latest, nie ein Pre-Release). tools/server_update.sh holt sie alle 5 Minuten
# auf den Server, der Dienst mongo-party-vorschau gibt sie an die Spieler weiter, und die prüfen wie der
# Server Signatur und SHA-256. Dateinamen: <Minispiel-ID>.ogv oder <Minispiel-ID>-<Mutation>.ogv
# (erzeugen: tools/render_preview.sh). Was schon veröffentlicht ist und nicht in ORDNER liegt, bleibt.
#
# Braucht: gh (angemeldet, Schreibrecht auf das Repo), python3, openssl und den Signierschlüssel des
# Releases (wie tools/release.sh: MONGO_PARTY_KEY oder ~/.config/mongo-party/release_key.pem).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="${MONGO_PARTY_REPO:-devjosh8/mongo-party}"
TAG="vorschauvideos"
KEY="${MONGO_PARTY_KEY:-$HOME/.config/mongo-party/release_key.pem}"

die() { echo "FEHLER: $*" >&2; exit 1; }
usage() { sed -n '2,15p' "${BASH_SOURCE[0]}"; }

MODE=upload
case "${1:-}" in
	--entfernen) MODE=remove; shift ;;
	--probe) MODE=probe; shift ;;
	""|-h|--help) usage; exit 0 ;;
esac
[ $# -gt 0 ] || { usage >&2; exit 1; }
[ -f "$KEY" ] || die "Kein Signierschlüssel ($KEY). Er ist derselbe wie für tools/release.sh."
for tool in python3 openssl; do command -v "$tool" >/dev/null || die "$tool wird gebraucht."; done
if [ "$MODE" != probe ]; then
	command -v gh >/dev/null || die "gh (GitHub CLI) wird gebraucht."
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
OLD="$TMP/alt.json"
echo '{}' > "$OLD"
if [ "$MODE" != probe ]; then
	if ! gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
		[ "$MODE" = upload ] || die "Es gibt noch keine Vorschauvideos."
		echo "==> Lege das Pre-Release $TAG an"
		gh release create "$TAG" --repo "$REPO" --prerelease --latest=false --title "Vorschauvideos" \
			--notes "Vorschauvideos für den Ladescreen. Die Spielserver holen sie von hier (tools/server_update.sh); bitte nicht von Hand ändern, sondern mit tools/vorschau_veroeffentlichen.sh."
	fi
	gh release download "$TAG" --repo "$REPO" --pattern vorschau.json --output "$OLD" --clobber 2>/dev/null || echo '{}' > "$OLD"
fi

# Neues Manifest: Bisheriges, ersetzt durch ORDNER/*.ogv bzw. ohne die entfernten Namen.
# Ausgabe: $TMP/vorschau.json (signiert) und $TMP/hochladen (Dateien, die neu oder geändert sind).
python3 - "$MODE" "$OLD" "$TMP" "$KEY" "$ROOT" "$@" <<'PY'
import base64, datetime, hashlib, json, os, re, subprocess, sys

mode, old_path, tmp, key, root = sys.argv[1:6]
args = sys.argv[6:]
NAME = re.compile(r"[a-z0-9_]{1,48}(-[a-z0-9_]{1,48})?")
MAX = 64 * 1024 * 1024

def fail(text):
    sys.exit("FEHLER: " + text)

videos = {}
try:
    with open(old_path, encoding="utf-8") as f:
        outer = json.load(f)
    if outer:
        for v in json.loads(outer["data"])["videos"]:
            videos[v["name"]] = v
except (ValueError, KeyError) as e:
    fail("Das veröffentlichte Manifest ist unlesbar (%s)." % e)

upload = []
if mode == "remove":
    for name in args:
        if videos.pop(name, None) is None:
            fail("%s ist nicht veröffentlicht." % name)
else:
    folder = args[0]
    files = sorted(f for f in os.listdir(folder) if f.endswith(".ogv"))
    if not files:
        fail("Keine .ogv-Dateien in %s." % folder)
    for file in files:
        name = file[:-4]
        if not NAME.fullmatch(name):
            fail("Dateiname %s passt nicht (<Minispiel-ID>.ogv oder <ID>-<Mutation>.ogv, klein)." % file)
        if not os.path.isdir(os.path.join(root, "minigames", name.split("-")[0])):
            fail("Kein Minispiel %s (Ordner minigames/%s fehlt)." % (name.split("-")[0], name.split("-")[0]))
        path = os.path.join(folder, file)
        size = os.path.getsize(path)
        if not 0 < size <= MAX:
            fail("%s ist %d Bytes groß (höchstens %d)." % (file, size, MAX))
        with open(path, "rb") as f:
            if f.read(4) != b"OggS":
                fail("%s ist kein Ogg-Film (Theora)." % file)
            f.seek(0)
            sha = hashlib.file_digest(f, "sha256").hexdigest()
        if videos.get(name, {}).get("sha256") != sha:
            upload.append(path)
        videos[name] = {"name": name, "file": file, "size": size, "sha256": sha}

data = json.dumps({
    "format": 1, "game": "mongo-party", "kind": "vorschauvideos",
    "created": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "videos": [videos[n] for n in sorted(videos)],
})  # ensure_ascii: signiert werden genau diese Bytes
sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key, "-binary"],
                     input=data.encode("ascii"), capture_output=True, check=True).stdout
with open(os.path.join(tmp, "vorschau.json"), "w", encoding="ascii") as f:
    json.dump({"format": 1, "data": data, "signature": base64.b64encode(sig).decode()}, f)
with open(os.path.join(tmp, "hochladen"), "w", encoding="utf-8") as f:
    f.write("".join(p + "\n" for p in upload))
total = sum(v["size"] for v in videos.values())
print("==> %d Videos, zusammen %.1f MB, davon %d neu oder geändert" % (len(videos), total / 1024 ** 2, len(upload)))
PY

if [ "$MODE" = probe ]; then
	cp "$TMP/vorschau.json" "$1/vorschau.json"
	echo "==> Probe: $1/vorschau.json geschrieben, nichts hochgeladen."
	exit 0
fi
# Erst die Videos, dann das Manifest: Ein Server sieht nie ein Manifest, dessen Dateien fehlen.
mapfile -t FILES < "$TMP/hochladen"
if [ ${#FILES[@]} -gt 0 ]; then
	gh release upload "$TAG" "${FILES[@]}" --repo "$REPO" --clobber
fi
gh release upload "$TAG" "$TMP/vorschau.json" --repo "$REPO" --clobber
if [ "$MODE" = remove ]; then
	for name in "$@"; do
		gh release delete-asset "$TAG" "$name.ogv" --repo "$REPO" --yes || true
	done
fi
echo "==> Veröffentlicht. Die Server holen die Videos innerhalb von 5 Minuten (sofort: sudo mongo-party-update)."

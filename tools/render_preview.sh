#!/bin/bash
# Rendert Vorschauvideos für den Server: 1280×720, 30 Bilder/s, Ogg Theora (docs/release.md,
# „Vorschauvideos vom Server“). Ablauf wie die Lade-Clips (tools/lade_clips.sh): Bots spielen eine echte
# Runde, ab einer festen Startzeit wird eine feste Länge aufgenommen; die Liste mit Bots und Startzeit je
# Minispiel steht in tools/lade_clips.sh.
#
# Aufruf (im Projektordner, Godot 4.7.2 als „godot“ im PATH):
#   tools/render_preview.sh sumo_ring flieger/flak     einzelne Minispiele (MINISPIEL[/MUTATION])
#   tools/render_preview.sh                            alle aus der Liste (mit Software-Grafik ~2 min je Video)
# Ergebnis: build/vorschau/<id>.ogv bzw. <id>-<Mutation>.ogv, veröffentlichen mit
#   tools/vorschau_veroeffentlichen.sh build/vorschau
#
# Ohne Grafikkarte (Server): vorher tools/software_grafik.sh ORDNER, dann GL=ORDNER/gl.sh setzen.
# Software-Grafik zeichnet nur rund 7 Bilder/s. Damit der Film trotzdem 30 echte Bilder je Sekunde hat,
# läuft das Spiel in Zeitlupe: libfaketime lässt die Uhr aller Spiel-Prozesse ZEITLUPE-mal langsamer
# laufen (das Netz merkt davon nichts, alle laufen gleich langsam). libfaketime holt das Skript ohne root
# aus Debian, wenn FAKETIME_LIB nicht gesetzt ist.
#
# Umgebung: ZIEL (Standard build/vorschau), DAUER (Sekunden, Standard 6), QUALITAET (Theora 0–1, Standard
#           0.3), ZEITLUPE (Standard 6 mit GL, sonst 1 = Echtzeit mit Grafikkarte), PORT, FAKETIME_LIB,
#           AUFLOESUNG und FPS (Standard 1280x720 und 30; Niklas: 30 reicht im kleinen
#           Feld, Videos ~35 % kleiner und auf schwachen PCs halb so teuer abzuspielen).

cd "$(dirname "$0")/.." || exit 1

export ZIEL=${ZIEL:-build/vorschau}
export DAUER=${DAUER:-6}
export QUALITAET=${QUALITAET:-0.3}
export AUFLOESUNG=${AUFLOESUNG:-1280x720}
export FPS=${FPS:-30}
export PORT=${PORT:-47500}
if [ -n "$GL" ]; then
	export ZEITLUPE=${ZEITLUPE:-6}
else
	export ZEITLUPE=${ZEITLUPE:-1}
fi

# libfaketime suchen oder ohne root aus Debian holen (nur ausgepackt, wie tools/software_grafik.sh)
if [ "$ZEITLUPE" != 1 ] && [ -z "$FAKETIME_LIB" ]; then
	for candidate in /usr/lib/x86_64-linux-gnu/faketime/libfaketimeMT.so.1 \
		"${TMPDIR:-/tmp}/mongo_party_faketime/root/usr/lib/x86_64-linux-gnu/faketime/libfaketimeMT.so.1"; do
		[ -f "$candidate" ] && FAKETIME_LIB=$candidate && break
	done
	if [ -z "$FAKETIME_LIB" ]; then
		D="${TMPDIR:-/tmp}/mongo_party_faketime"
		mkdir -p "$D"/{deb,apt/lists/partial,apt/cache/archives/partial}
		K="[signed-by=/usr/share/keyrings/debian-archive-keyring.gpg] http://deb.debian.org/debian"
		printf 'deb %s bookworm main\n' "$K" > "$D/apt/sources.list"
		apt="-o Dir::Etc::sourcelist=$D/apt/sources.list -o Dir::Etc::sourceparts=- -o Dir::State::lists=$D/apt/lists -o Dir::Cache=$D/apt/cache"
		# shellcheck disable=SC2086
		apt-get $apt -qq update && (cd "$D/deb" && apt-get $apt -qq download libfaketime) \
			|| { echo "libfaketime nicht bekommen (apt install libfaketime oder FAKETIME_LIB setzen)"; exit 1; }
		dpkg-deb -x "$D"/deb/libfaketime_*.deb "$D/root"
		FAKETIME_LIB="$D/root/usr/lib/x86_64-linux-gnu/faketime/libfaketimeMT.so.1"
	fi
fi
export FAKETIME_LIB

mkdir -p "$ZIEL"
tools/lade_clips.sh "$@"
status=$?
echo "Fertig in $ZIEL (${AUFLOESUNG}, ${FPS} Bilder/s, ${DAUER} s):"
ls -l "$ZIEL"/*.ogv 2> /dev/null | awk '{ printf "  %-40s %6d KB\n", $NF, $5 / 1024 }'
echo "Veröffentlichen: tools/vorschau_veroeffentlichen.sh $ZIEL"
exit $status

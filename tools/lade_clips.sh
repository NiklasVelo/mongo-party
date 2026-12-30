#!/bin/bash
# Nimmt die Lade-Clips auf: kurze, kleine Filme aus echten Bot-Runden, die der Ladescreen neben dem
# Kurztext zeigt (docs/framework.md, „Lade-Clips“). Ergebnis: assets/ladeclips/<id>.ogv, mit Mutation
# assets/ladeclips/<id>-<Kennung>.ogv (Theora, 960×540, 12 Bilder/s, etwa 4 s, rund 300 KB).
#
# Aufruf (im Projektordner, Godot im PATH):
#   GL=ORDNER/gl.sh tools/lade_clips.sh [MINISPIEL[/MUTATION] …]     ohne Angabe: alle aus der Liste unten
# Ohne Grafikkarte (Server) vorher Software-Grafik einrichten: tools/software_grafik.sh ORDNER
#
# Ablauf je Clip:
#  1. tools/lade_clip.tscn als Host mit Bot und Fenster (Renderer „mobile“, in Software-Grafik deutlich
#     schneller als Forward+) plus BOTS Mitspieler ohne Fenster. Sobald die Runde START Sekunden läuft,
#     speichert der Host jedes Bild samt Zeitpunkt (Echtzeit, das Netz bleibt unberührt).
#  2. tools/lade_clip_film.tscn in einem Wegwerf-Projekt im Movie-Maker-Modus: macht aus den Rohbildern
#     einen Film mit gleichmäßiger Zeit. Die Einstellungen des Films stehen in dessen project.godot.
# Klappt eine Aufnahme nicht (Bot kommt nicht herein, Runde startet nicht), wird sie einmal wiederholt.
#
# Umgebung: PORT (Standard 47400), QUALITAET (0–1, Standard 0.3), DAUER (Sekunden, Standard 4),
#           AUFLOESUNG (Standard 960x540; ein Bild im Ladescreen ist bei 1080p etwa 600×340 groß),
#           FPS (Bilder je Sekunde im Film, Standard 12; Software-Grafik nimmt bei 960×540 rund 8 auf),
#           ROH (Ordner für Rohbilder, Standard: Temp-Ordner), NUR_ROH=1 (keinen Film machen),
#           ZIEL (Ordner für die Filme, Standard assets/ladeclips),
#           SPRACHE (z. B. en): Anzeigen und Inhalte in dieser Sprache, Filme nach assets/ladeclips/en (docs/sprachen.md),
#           OHNE_TEXT=1: ohne Anzeigen und Schilder, damit ein Clip für alle Sprachen reicht,
#           ZEITLUPE (Standard 1): Alle Spiele-Prozesse laufen so viel langsamer (Uhr per libfaketime,
#           Pfad in FAKETIME_LIB). Software-Grafik schafft echt nur ~8 Bilder/s; mit ZEITLUPE=10 sind es
#           in Spielzeit ~70, genug für Filme mit 60 Bildern/s (tools/render_preview.sh nutzt das).

cd "$(dirname "$0")/.." || exit 1
. tools/lauf_lib.sh

# MINISPIEL[/MUTATION]  BOTS  START  [weitere Argumente für den Host]
# START: Sekunden nach „Los!“, ab denen aufgenommen wird (Bauphasen, Startmeldung abwarten).
LISTE=$(cat << 'X'
plattform_fallen 3 6
wissensabfrage 3 4
lampenfieber 3 3
lampenfieber/kleines_feld 3 3
scharfschuetzen 3 8
jump_and_run 3 5
flieger 3 8
flieger/flak 3 8
sumo_ring 3 3
sumo_ring/schneebaelle 3 3
verstecken 3 30
malerei 3 8
kartrennen 3 6
bodenlava 3 24
hot_potato 5 6
kritzel_raten 3 12
spelling_bee 3 4
spelling_bee/zeichensalat 3 4
klavier_hero 3 6
fast_typers 3 6
showdown 3 9
showdown/zu_pferd 3 9
seifenkiste 3 6
lasertag 3 10
runner_sniper 3 6
tasten_duell 3 4
tasten_duell/zufallstasten 3 4
mongo_date 3 4
battle_royale 3 35
woolblock 3 8
pferderennen 3 10
tung_sahur 3 6
kaiju_alarm 3 10
mongo_panzer 3 6
ritterturnier 3 6
liga_der_mongos 3 20
mongo_fighters 3 6
kissenschlacht 3 6
rocket_mongos 3 8
# flugabwehr 3 25   Nacht mit Scheinwerfern: in Software-Grafik nur 2 Bilder/s, der Clip stammt deshalb aus dem Vorschauvideo
mongo_mechs 3 8
piratenschiffe 3 32
stichfest 3 10
uboot_flut 3 6
mongo_boerse 3 15
brueckenbauer 3 20
pointen_battle 3 6
mongo_imbiss 3 15
mongo_kueche 3 12
mongo_taktik 3 15
schleuder_mongos 3 8
schleuder_mongos/mondschwerkraft 3 8
chaos_minigolf 3 6
uboot_sonar 3 8
schwerkraft_billard 3 8
sand_run 3 6
dateinamen_raten 3 4
X
)

PORT=${PORT:-47400}
QUALITAET=${QUALITAET:-0.3}
DAUER=${DAUER:-4}
AUFLOESUNG=${AUFLOESUNG:-960x540}
FPS=${FPS:-12}
TMPBASE=${TMPDIR:-/tmp}
ROH=$(realpath -m "${ROH:-$(mktemp -d "$TMPBASE/ladeclips.XXXXXX")}")
SPRACHE=${SPRACHE:-de}
[ "$SPRACHE" = de ] || ZIEL=${ZIEL:-assets/ladeclips/$SPRACHE}
ZIEL=$(realpath -m "${ZIEL:-assets/ladeclips}")
ZEITLUPE=${ZEITLUPE:-1}
# Zeitlupe: Godot und ENet lesen die Uhr über libc, libfaketime lässt sie langsamer laufen. Alle
# Prozesse laufen gleich schnell, die Abstände zwischen ihnen stimmen also weiter.
LANGSAM=()
if [ "$ZEITLUPE" != 1 ]; then
	[ -f "$FAKETIME_LIB" ] || { echo "ZEITLUPE braucht FAKETIME_LIB (libfaketimeMT.so.1)"; exit 1; }
	LANGSAM=(env LD_PRELOAD="$FAKETIME_LIB" FAKETIME="+0 x$(awk "BEGIN { print 1 / $ZEITLUPE }")")
fi
# Echte Sekunden für S Sekunden Spielzeit
echt() { awk "BEGIN { print $1 * $ZEITLUPE }"; }
mkdir -p "$ROH" "$ZIEL"

# Wegwerf-Projekt für den Film: der Movie-Maker liest Qualität und Ton aus dessen project.godot
FILM="$ROH/_film"
mkdir -p "$FILM/tools"
cp tools/lade_clip_film.gd tools/lade_clip_film.tscn "$FILM/tools/"
cat > "$FILM/project.godot" << X
config_version=5

[application]
run/main_scene="res://tools/lade_clip_film.tscn"

[display]
window/size/viewport_width=${AUFLOESUNG%x*}
window/size/viewport_height=${AUFLOESUNG#*x}

[editor]
movie_writer/video_quality=$QUALITAET
movie_writer/ogv/keyframe_interval=64
movie_writer/ogv/audio_quality=-0.1
movie_writer/mix_rate=24000

[rendering]
renderer/rendering_method="mobile"
X

[ -n "$GL" ] && . "$GL"
NAMES=(Niklas Mika Lena Tim Nora Finn Paula Olli Emma Ben Ida Max)

# aufnehmen AUSGABEORDNER MINISPIEL MUTATION BOTS START [weitere]
aufnehmen() {
	local out=$1 game=$2 mutation=$3 bots=$4 start=$5 host bot pids=""
	shift 5
	rm -rf "$out"
	mkdir -p "$out"
	timeout -k 5 "$(echt 240)" "${LANGSAM[@]}" godot --path . --audio-driver Dummy --rendering-method mobile --resolution "$AUFLOESUNG" \
		res://tools/lade_clip.tscn -- --no-intro --host --port "$PORT" --name Alex --bot --auto-ready \
		--auto-start $((bots + 1)) --rounds 1 --quick --minigame "$game" ${mutation:+--mutation "$mutation"} \
		--clip "$out" --clip-start "$start" --clip-dauer "$DAUER" --lang "$SPRACHE" --server-lang "$SPRACHE" ${OHNE_TEXT:+--ohne-text} "$@" \
		> "$out/host.log" 2>&1 &
	host=$!
	# Erst wenn der Host seine Lobby hat, sonst laufen die Bots in die Zeitüberschreitung
	until grep -q "Stand vom Server\|ERROR" "$out/host.log" 2> /dev/null || ! kill -0 $host 2> /dev/null; do
		sleep 0.5
	done
	sleep "$(echt 3)"
	for i in $(seq 1 "$bots"); do
		XDG_DATA_HOME="$out/bot$i" timeout -k 5 "$(echt 240)" "${LANGSAM[@]}" godot --headless --path . --max-fps 30 res://tools/lade_clip.tscn \
			-- --no-intro --join 127.0.0.1 --port "$PORT" --name "${NAMES[i - 1]}" --bot --auto-ready \
			> "$out/bot$i.log" 2>&1 &
		pids="$pids $!"
		sleep "$(echt 0.3)"
	done
	wait $host
	# shellcheck disable=SC2086
	kill $pids 2> /dev/null
	wait $pids 2> /dev/null
	rm -rf "$out"/bot[0-9]*/
	[ -s "$out/zeiten.txt" ] && [ "$(wc -l < "$out/zeiten.txt")" -ge 10 ]
}

# film ROHORDNER ZIELDATEI
film() {
	# Schutz: Ein Clip ist klein; was größer wird, ist ein Fehler (Grenze 200 MB, auch für den Shader-Cache).
	# 720p mit 60 Bildern/s rechnet die Software-Grafik einige Minuten.
	(ulimit -f 204800
		timeout -k 5 900 godot --path "$FILM" --audio-driver Dummy --write-movie "$2" --fixed-fps "$FPS" \
			-- --rohbilder "$1" --dauer "$DAUER" > "$1/film.log" 2>&1)
}

FEHLT=()
AUSWAHL=("$@")
while read -r spec bots start extra; do
	[ -z "$spec" ] || [[ $spec == \#* ]] && continue
	if [ ${#AUSWAHL[@]} -gt 0 ] && [[ ! " ${AUSWAHL[*]} " == *" $spec "* ]]; then
		continue
	fi
	game=${spec%%/*}
	mutation=""
	[[ $spec == */* ]] && mutation=${spec#*/}
	name=$game${mutation:+-$mutation}
	out="$ROH/$name"
	echo "== $name"
	# shellcheck disable=SC2086
	if ! aufnehmen "$out" "$game" "$mutation" "$bots" "$start" $extra; then
		echo "   Aufnahme fehlgeschlagen, zweiter Versuch"
		# shellcheck disable=SC2086
		aufnehmen "$out" "$game" "$mutation" "$bots" "$start" $extra || { FEHLT+=("$spec"); continue; }
	fi
	grep "Clip:" "$out/host.log"
	[ -n "$NUR_ROH" ] && continue
	if film "$out" "$ZIEL/$name$ENDUNG.ogv"; then
		echo "   $ZIEL/$name$ENDUNG.ogv: $(($(stat -c %s "$ZIEL/$name$ENDUNG.ogv") / 1024)) KB"
	else
		FEHLT+=("$spec")
	fi
done <<< "$LISTE"

[ ${#FEHLT[@]} -eq 0 ] && exit 0
echo "Ohne Clip: ${FEHLT[*]}"
exit 1

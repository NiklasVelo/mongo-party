#!/bin/bash
# Probephase (minigames/shared/practice.gd) über das echte Netz: Server und 5 Bots, die mit --probe alle als Neulinge
# gelten, spielen jeden Modus mit Probe an. Mitten in der Probe bricht die Verbindung eines Bots ab. Prüft: Die Probe
# beginnt und endet bei allen, niemand scheidet darin aus, danach beginnt die echte Runde, und nichts stürzt ab.
# Danach einmal ohne --probe: keine Probe.
# Aufruf (im Projektordner): tools/probe_lauf.sh AUSGABEORDNER [PORT [MINISPIEL…]]
# Testlauf-Zeit: 1200
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; shift $(($# < 2 ? $# : 2)); fails=0
lauf_port
GAMES=("$@"); [ $# = 0 ] && GAMES=(showdown mongo_fighters woolblock uboot_flut spelling_bee hot_potato stichfest mongo_kueche piratenschiffe)
# Woran man im Log des Servers erkennt, dass die echte Runde gezählt hat
declare -A REAL=([showdown]="Showdown: .* besiegt" [mongo_fighters]="Mongo Fighters: .* besiegt" [woolblock]="Woolblock: Runde 1 "
	[uboot_flut]="U-Boot: Runde 1," [spelling_bee]="Spelling Bee: Runde 1,"
	[hot_potato]="Heiße Kartoffel: .* ist raus" [stichfest]="Stichfest: Durchgang 1 " [mongo_kueche]="Mongo-Küche: Die Uhr"
	[piratenschiffe]="Piratenschiffe: Der Kampf")
MAX=110
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
check() { if eval "$2"; then echo "ok      $GAME: $1"; else echo "FEHLER  $GAME: $1"; fails=$((fails + 1)); fi; }
wait_for() { # wait_for MUSTER DATEI SEKUNDEN
	for _ in $(seq 1 $(($3 * 5))); do grep -qE "$1" "$2" 2> /dev/null && return 0; sleep 0.2; done
	return 1
}
play() { # play ORDNER ARGUMENT…: Server und 5 Bots starten
	D=$1; shift; mkdir -p "$D"; rm -f "$D"/*.log; pids=()
	"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame "$GAME" --autoquit "$MAX" \
		> "$D/server.log" 2>&1 & pids+=($!)
	lauf_server_bereit "$D/server.log" $!
	for i in 1 2 3 4 5; do
		"${LAUF_GODOT[@]}" --headless --max-fps 30 --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready \
			--auto-start 5 --autoquit "$MAX" "$@" > "$D/bot$i.log" 2>&1 & pids+=($!)
		sleep 0.4
	done
}
stop() {
	for p in "${pids[@]}"; do lauf_baum "$p"; done | xargs -r kill 2> /dev/null
	wait "${pids[@]}" 2> /dev/null
}
for GAME in "${GAMES[@]}"; do
	play "$O/$GAME" --probe
	S="$O/$GAME/server.log"
	check "Probe beginnt" 'wait_for "Probe in $GAME: .*neu dabei" "$S" 50'
	sleep 1
	# shellcheck disable=SC2046
	kill -9 $(lauf_baum "${pids[5]}") 2> /dev/null # Bot5 verschwindet ohne Abschied
	check "Probe endet" 'wait_for "Probe in $GAME vorbei$" "$S" 40'
	check "danach zählt es" 'wait_for "${REAL[$GAME]}" "$S" 60'
	check "in der Probe scheidet niemand aus" '! sed "/Probe in $GAME vorbei/,\$d" "$S" | grep -v Bot5 | grep -qE "besiegt| raus"'
	check "Bot1 bis Bot4 sehen Anfang und Ende" '[ "$(cat "$O/$GAME"/bot[1-4].log | grep -cE "Probe in $GAME (beginnt|vorbei)")" = 8 ]'
	check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O/$GAME"/*.log'
	stop
done
GAME=woolblock
play "$O/ohne"
check "ohne Neulinge beginnt sofort die Runde" 'wait_for "${REAL[$GAME]}" "$O/ohne/server.log" 60 && ! grep -q "Probe in" "$O"/ohne/*.log'
stop
[ $fails = 0 ]

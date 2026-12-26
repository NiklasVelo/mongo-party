#!/bin/bash
# Oink über das echte Netz: 1 Server und 2 Bots in der Lobby, alle ohne Fenster und ohne --unlock-all, also Gäste wie
# ein neuer Spieler. Bot1 grunzt (zweimal zu schnell), beide sehen genau ein Oink. Dauert rund 10 s.
# Testlauf: standard
# Aufruf (im Projektordner): tools/emote_oink_lauf.sh AUSGABEORDNER [PORT]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; MAX=60; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
warte() { for _ in $(seq 1 60); do grep -q "$1" "$2" 2>/dev/null && return; sleep 0.5; done; }
pids=()
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
SZENE=(--headless --max-fps 60 --path . res://tools/emote_oink_netz_test.tscn --)
"${LAUF_GODOT[@]}" "${SZENE[@]}" --server --port "$PORT" --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" "$!"
for i in 1 2; do
	"${LAUF_GODOT[@]}" "${SZENE[@]}" --no-intro --join --port "$PORT" --name "Bot$i" --bot --autoquit $MAX \
		> "$O/bot$i.log" 2>&1 & pids+=($!)
done
warte "^OINK Bot1" "$O/bot2.log"
sleep 2 # ein zweites käme jetzt noch an
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "Bot1 hat ausgelöst" 'grep -q "^GESENDET" "$O/bot1.log"'
for i in 1 2; do
	check "Bot$i sieht genau ein Oink von Bot1" '[ "$(grep "^OINK" "$O/bot$i.log")" = "OINK Bot1" ]'
done
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
[ $fails = 0 ] && echo "ALLES OK" || echo "$fails Fehler"
[ $fails = 0 ]

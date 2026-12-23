#!/bin/bash
# Jonglieren über das echte Netz: 1 Server und 3 Bots in der Lobby, alle ohne Fenster. Bot1 jongliert, bis er
# abbricht. Bot2 sieht es von Anfang an, Bot3 kommt erst danach dazu und muss es auch sehen; nach dem Abbruch
# sind bei allen die Bälle weg. Dauert rund 25 s.
# Testlauf: standard
# Aufruf (im Projektordner): tools/emote_jonglieren_lauf.sh AUSGABEORDNER [PORT]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; MAX=90; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
warte() { for _ in $(seq 1 60); do grep -q "$1" "$2" 2>/dev/null && return; sleep 0.5; done; }
pids=()
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
SZENE=(--headless --max-fps 60 --path . res://tools/emote_jonglieren_netz_test.tscn --)
"${LAUF_GODOT[@]}" "${SZENE[@]}" --server --port "$PORT" --unlock-all --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" "$!"
bot() {
	"${LAUF_GODOT[@]}" "${SZENE[@]}" --no-intro --join --port "$PORT" --name "Bot$1" --bot --unlock-all --autoquit $MAX \
		> "$O/bot$1.log" 2>&1 & pids+=($!)
}
bot 1; bot 2
warte "STAND Bot1 3" "$O/bot2.log"
sleep 5 # länger als ein Durchgang: Es muss von selbst weiterlaufen
check "Bot1 jongliert bei Bot2 noch nach 5 s" '[ "$(grep -c "^STAND" "$O/bot2.log")" = 1 ]'
bot 3
warte "STAND Bot1 0" "$O/bot3.log"
sleep 1
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
for i in 1 2 3; do
	check "Bot$i sieht drei Bälle, nach dem Abbruch keinen" \
		'[ "$(grep "^STAND" "$O/bot$i.log" | cut -d" " -f2,3 | tr "\n" ,)" = "Bot1 3,Bot1 0," ]'
done
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
[ $fails = 0 ] && echo "ALLES OK" || echo "$fails Fehler"
[ $fails = 0 ]

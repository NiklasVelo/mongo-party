#!/bin/bash
# Scharfschützen über das echte Netz mit einer schlechten Leitung: 1 Server und BOTS Bots, Bot1 spielt über tools/lag_proxy.py
# (Laufzeit, Schwankung, Verlust, Aussetzer). Die Partie läuft durch, Schüsse zählen nach der Sicht des Schützen, das Symbol
# kommt nur für Bot1, und wer eine gute Leitung hat, wird nie zurückgesetzt. Bis zu sechs Minuten.
# Aufruf (im Projektordner): tools/lag_fair_lauf.sh AUSGABEORDNER [PORT [BOTS [LEITUNG]]]
#   LEITUNG: Verzögerung ms, Schwankung ms, Verlust %, Aussetzer alle s, für s (Standard "80 30 3 9 1.5")
# Testlauf-Zeit: 480
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; LINE=${4:-80 30 3 9 1.5}; MAX=400; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --server --port "$PORT" \
	--rounds 1 --quick --minigame scharfschuetzen --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
# UDP auf PORT + 1000: Dieser Port gehört auch zu diesem Lauf (sonst für den Konto-Dienst)
LAG=$((PORT + 1000))
# shellcheck disable=SC2086
timeout $((MAX + 30)) python3 -I tools/lag_proxy.py $LAG "$PORT" $LINE > "$O/leitung.log" 2>&1 & pids+=($!)
lauf_warten "Die schlechte Leitung" "$O/leitung.log" $! "bereit" "Address already in use"
for i in $(seq 1 "$BOTS"); do
	p=$PORT; [ "$i" = 1 ] && p=$LAG
	"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --no-intro --join \
		--port "$p" --name "Bot$i" --bot --auto-ready --auto-start "$BOTS" --autoquit $MAX \
		> "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.4
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "$BOTS Spieler im Ergebnis" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
hits=$(grep -cE "Scharfschützen: Bot[0-9]+ erwischt" "$O/server.log")
check "es wird getroffen ($hits Treffer, davon an Bot1: $(grep -c "erwischt Bot1" "$O/server.log"))" '[ "$hits" -gt 0 ]'
grep -ho "Schüsse nach Sicht.*" "$O/server.log" | sed 's/^/        /'
check "Schüsse kommen mit der Sicht des Schützen an" 'grep "Schüsse nach Sicht" "$O/server.log" | grep -qE "\"claims\": [1-9]"'
check "ehrliche Angaben werden nicht verworfen" 'grep "Schüsse nach Sicht" "$O/server.log" | grep -q "\"rejected\": 0,"'
check "Symbol für Bot1 ($(grep -c "Schlechte Verbindung: Bot1" "$O/server.log") Mal)" 'grep -q "Schlechte Verbindung: Bot1" "$O/server.log"'
echo "        zurückgesetzt: $(grep -c "wird zurückgesetzt" "$O/server.log") Mal"
check "gute Leitungen werden nie zurückgesetzt" '! grep "wird zurückgesetzt" "$O/server.log" | grep -qv "Bot1 "'
[ $fails = 0 ]

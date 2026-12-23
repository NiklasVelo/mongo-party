#!/bin/bash
# Scharfschützen über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Partie mit drei
# Durchgängen. Alle bauen dieselbe Karte, es fallen Treffer, die Bots laufen und keiner bleibt hängen. Bis zu sechs Minuten.
# Aufruf (im Projektordner): tools/scharfschuetzen_lauf.sh AUSGABEORDNER [PORT [KARTE [BOTS [WEITERE ARGUMENTE]]]]
#   KARTE: bauernhof, bergdorf, hafen oder "-" (Zufall, Standard); weitere Argumente z. B. "--mode team --team-size 2"
# Testlauf-Zeit: 480
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; MAP=${3:--}; BOTS=${4:-4}; EXTRA=${5:-}; MAX=400; fails=0
lauf_port
rm -f "${O:?}"/*.log
[ "$MAP" = - ] || EXTRA="$EXTRA --map $MAP"
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --server --port "$PORT" \
	--rounds 1 --quick --minigame scharfschuetzen $EXTRA --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --no-intro --join \
		--port "$PORT" --name "Bot$i" --bot --auto-ready --auto-start "$BOTS" $EXTRA --autoquit $MAX \
		> "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.4
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "$BOTS Spieler im Ergebnis" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
check "überall dieselbe Karte ($(grep -ho "Karte [a-z]*" "$O"/*.log | sort | uniq -c | xargs))" \
	'[ "$(grep -ho "Karte [a-z]*" "$O"/*.log | sort -u | wc -l)" = 1 ] && [ "$(grep -l "Scharfschützen: Karte" "$O"/*.log | wc -l)" = $((BOTS + 1)) ]'
hits=$(grep -cE "Scharfschützen: Bot[0-9]+ erwischt" "$O/server.log")
zone=$(grep -c "Scharfschützen: - erwischt" "$O/server.log")
check "es wird getroffen ($hits Treffer, $zone in der Zone)" '[ "$hits" -gt 0 ]'
grep -ho "Scharfschützen: Bot {.*" "$O"/bot*.log | sed 's/^/        /'
check "Bots laufen von Deckung zu Deckung" '[ "$(grep -ho "\"covers\": [0-9]*" "$O"/bot*.log | awk "{s+=\$2} END {print s+0}")" -ge "$BOTS" ]'
[ $fails = 0 ]

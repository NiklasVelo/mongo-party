#!/bin/bash
# „Chaos-Minigolf“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Partie
# (drei Bahnen). Die Bots schlagen über den Server, ihre Bälle stoßen sich gegenseitig. Alle Rechner
# müssen am Ende dieselben Schläge je Bahn sehen, im Ergebnis stehen alle Bots. Dauert gut zwei Minuten.
# Aufruf (im Projektordner): tools/chaos_minigolf_lauf.sh AUSGABEORDNER [PORT [BOTS [KARTE]]]
#   KARTE: wiese, reichstag oder schloss (Standard: per Saat gewählt)
#   GODOT: Pfad zum Programm (Standard: godot)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; MAX=260; fails=0
MAP=(); [ -n "${4:-}" ] && MAP=(--map "$4")
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --server --port "$PORT" --rounds 1 --quick \
	--minigame chaos_minigolf "${MAP[@]}" --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --no-intro --join --port "$PORT" --name "Bot$i" \
		--bot --auto-ready --auto-start "$BOTS" "${MAP[@]}" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.3
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "$BOTS Spieler im Ergebnis" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
check "alle drei Bahnen gespielt" 'grep -q "Minigolf Bahn 3:" "$O/server.log"'
holed=$(grep -c "locht auf Bahn" "$O/server.log")
check "es wurde eingelocht ($holed mal)" '[ "$holed" -ge "$BOTS" ]'
want=$(grep -o "Minigolf-Ende.*" "$O/server.log")
check "Server wertet die Partie" '[ -n "$want" ]'
same=0
for i in $(seq 1 "$BOTS"); do [ "$(grep -o "Minigolf-Ende.*" "$O/bot$i.log")" = "$want" ] && same=$((same + 1)); done
check "alle Bots sehen dieselben Schläge ($same von $BOTS)" '[ $same = "$BOTS" ]'
echo "        $want"
[ $fails = 0 ]

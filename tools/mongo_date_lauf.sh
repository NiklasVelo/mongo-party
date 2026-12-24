#!/bin/bash
# Mongo Date über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine ganze
# Runde (gut zwei Minuten). Jeder Bot muss jede Frage beantworten können und das Ergebnis sehen.
# Bots mit gerader Nummer spielen englisch, die anderen deutsch: Jeder liest sein Date in seiner Sprache.
# Aufruf (im Projektordner): tools/mongo_date_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-3}; MAX=200; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame mongo_date \
	--autoquit $MAX > "$O/server.log" 2>&1 &
server=$!
lauf_server_bereit "$O/server.log" $!
pids=()
for i in $(seq 1 "$BOTS"); do
	# Wer zuerst da ist, leitet die Partie; jeder Bot darf sie also starten.
	[ $((i % 2)) = 0 ] && lang=en || lang=de
	"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --lang $lang --join --port "$PORT" --name "Bot$i" --bot --auto-ready --auto-start "$BOTS" \
		--autoquit $((MAX - 5)) > "$O/bot$i.log" 2>&1 &
	pids+=($!)
done
begin=$(date +%s)
until grep -q "Rundenergebnis" "$O/server.log" 2>/dev/null || [ $(($(date +%s) - begin)) -ge $MAX ]; do sleep 1; done
took=$(($(date +%s) - begin))
sleep 2
kill "$server" "${pids[@]}" 2>/dev/null
wait 2>/dev/null
echo "Runde nach $took s"
check "Runde startet" 'grep -q "Mongo Date" "$O/server.log"'
check "Runde endet regulär" 'grep -q "Rundenergebnis" "$O/server.log" && ! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
check "Runde dauert 1 bis 3 Minuten" '[ $took -ge 60 ] && [ $took -le 180 ]'
for i in $(seq 1 "$BOTS"); do
	check "Bot$i hat alle Fragen beantwortet" '[ "$(grep -c "Mongo Date: Antwort" "$O/bot$i.log")" = 6 ]'
done
# Steht die Begrüßung aus dem Log in den Texten der richtigen Sprache?
greeting() {
	python3 -I - "$1" "$O/bot$2.log" <<- 'EOF'
	import json, re, sys
	texts = json.load(open("locale/en/content/mongo_date.json", encoding="utf-8"))["texts"]
	found = re.search("Mongo Date: Begrüßung „(.*)“", open(sys.argv[2], encoding="utf-8").read())
	sys.exit(0 if found and found[1] in (texts.values() if sys.argv[1] == "en" else texts) else 1)
	EOF
}
for i in $(seq 1 "$BOTS"); do
	[ $((i % 2)) = 0 ] && lang=en || lang=de
	check "Bot$i liest sein Date in seiner Sprache ($lang)" 'greeting $lang $i'
done
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]

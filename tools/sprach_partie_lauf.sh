#!/bin/bash
# Eine ganze Partie mit allen sechs Sprachspielen über das echte Netz: Server mit englischer Serversprache, vier Bots,
# abwechselnd mit deutschen und englischen Menüs. Von der Lobby bis zur Siegerehrung schreibt jeder mit, was er liest;
# tools/sprach_partie.py vergleicht: gemeinsamer Inhalt überall in der Serversprache, Wissensabfrage und Mongo Date in
# der eigenen Sprache, beim englischen Client kein Deutsch. Dauert gut zehn Minuten.
# Aufruf (im Projektordner): tools/sprach_partie_lauf.sh AUSGABEORDNER [PORT [SERVERSPRACHE [MINISPIELE [MUTATION [ABSTIMMUNG]]]]]
# Testlauf: lang
# Testlauf-Zeit: 2700
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; SPRACHE=${3:-en}
MODES=${4:-kritzel_raten,fast_typers,spelling_bee,pointen_battle,wissensabfrage,mongo_date}; MUTATION=${5:-aus}; VOTE=${6:-aus}
MAX=2500; BOTS=(Anna Ben Mia Tom); fails=0
lauf_port
rm -f "${O:?}"/*.log "${O:?}"/*.texte
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
ROUNDS=$(($(tr -cd , <<< "$MODES" | wc -c) + 1))
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --server-lang "$SPRACHE" --rounds $ROUNDS --modes "$MODES" \
	--vote "$VOTE" --mutation "$MUTATION" --autoquit $MAX > "$O/server.log" 2>&1 &
server=$!
lauf_server_bereit "$O/server.log" $!
pids=()
for i in "${!BOTS[@]}"; do
	"${LAUF_GODOT[@]}" --headless --path . res://tools/sprach_partie_netz_test.tscn -- --no-intro --join --port "$PORT" \
		--name "${BOTS[$i]}" --bot --auto-ready --auto-start ${#BOTS[@]} --lang "$([ $((i % 2)) = 0 ] && echo de || echo en)" \
		--texte "$O/${BOTS[$i]}.texte" --autoquit $((MAX - 5)) > "$O/${BOTS[$i]}.log" 2>&1 &
	pids+=($!)
done
begin=$(date +%s)
until grep -q "Endstand:" "$O/server.log" 2>/dev/null || [ $(($(date +%s) - begin)) -ge $((MAX - 10)) ] || ! kill -0 $server 2>/dev/null; do sleep 1; done
sleep 18 # Siegerehrung ansehen
kill "$server" "${pids[@]}" 2>/dev/null
wait 2>/dev/null
echo "Partie nach $(($(date +%s) - begin)) s zu Ende"
python3 tools/sprach_partie.py "$O" "$SPRACHE" "$MODES" "$(IFS=,; echo "${BOTS[*]}")" || fails=1
grep -h "SCRIPT ERROR\|^ERROR\|USER ERROR" "$O"/*.log | sort | uniq -c
grep -q "SCRIPT ERROR" "$O"/*.log && { echo "FEHLER  Skriptfehler"; fails=1; }
[ $fails = 0 ] && echo "alles gut"
exit $fails

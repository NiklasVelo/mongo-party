#!/bin/bash
# Dateinamen-Raten über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine ganze Partie. Jeder Bot muss in jeder
# Runde einen Bluff abschicken und abstimmen, alle lesen dieselben Dateinamen und Karten in derselben Reihenfolge.
# Mit WEGGANG=1 verlässt ein Bot mitten in der Partie das Spiel, ein anderer tritt spät bei: Nichts darf hängen.
# Die Menüs der Bots sind abwechselnd deutsch und englisch, die Dateien müssen alle in der Serversprache lesen.
# Aufruf (im Projektordner): tools/dateinamen_raten_lauf.sh AUSGABEORDNER [PORT [BOTS [SERVERSPRACHE [WEGGANG]]]]
# Testlauf-Argumente: 4 en
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; SPRACHE=${4:-de}; WEGGANG=${5:-0}; MAX=300; RUNDEN=3; fails=0
lauf_port
rm -f "${O:?}"/*.log "$O"/*.texte
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame dateinamen_raten --server-lang "$SPRACHE" \
	--autoquit $MAX > "$O/server.log" 2>&1 &
server=$!
lauf_server_bereit "$O/server.log" $!
pids=()
bot() { # bot NUMMER
	"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$1" --bot --auto-ready --auto-start "$BOTS" \
		--lang "$([ $(($1 % 2)) = 1 ] && echo de || echo en)" \
		--autoquit $((MAX - 5)) > "$O/bot$1.log" 2>&1 &
	pids+=($!)
}
for i in $(seq 1 "$BOTS"); do bot "$i"; done
begin=$(date +%s)
ende() { grep -q "Rundenergebnis" "$O/server.log" 2>/dev/null || [ $(($(date +%s) - begin)) -ge $MAX ]; }
bleiben=$BOTS
if [ "$WEGGANG" = 1 ]; then
	until grep -q "Dateinamen-Raten: Runde 2" "$O/server.log" || ende; do sleep 0.3; done
	kill "${pids[$((BOTS - 1))]}" # der letzte Bot geht, ein neuer kommt mitten in die Runde
	bleiben=$((BOTS - 1))
	bot $((BOTS + 1))
fi
until ende; do sleep 1; done
took=$(($(date +%s) - begin))
sleep 2
kill "$server" "${pids[@]}" 2>/dev/null
wait 2>/dev/null
echo "Partie nach $took s"
check "Partie startet" 'grep -q "Dateinamen-Raten: Runde 1 von $RUNDEN" "$O/server.log"'
check "Partie endet regulär" 'grep -q "Rundenergebnis" "$O/server.log" && ! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
check "alle $RUNDEN Dateien aufgelöst" '[ "$(grep -c "Dateinamen-Raten: Auflösung" "$O/server.log")" -eq $RUNDEN ]'
check "keine Datei doppelt" '[ -z "$(sed -n "s/^.*Dateinamen-Raten: Runde [0-9]* von [0-9]*, //p" "$O/server.log" | sort | uniq -d)" ]'
check "Endstand gemeldet" 'grep -q "Dateinamen-Raten: Endstand" "$O/server.log"'
[ "$WEGGANG" = 1 ] || check "kein Ersatz-Bluff nötig" '! grep -q "Dateinamen-Raten: Ersatz-Bluff" "$O/server.log"'
for i in $(seq 1 "$bleiben"); do
	check "Bot$i hat $RUNDEN Bluffs geschrieben" '[ "$(grep -c "Dateinamen-Raten: Bluff abgeschickt" "$O/bot$i.log")" -eq $RUNDEN ]'
	check "Bot$i hat $RUNDEN Mal abgestimmt" '[ "$(grep -c "Dateinamen-Raten: Stimme abgegeben" "$O/bot$i.log")" -eq $RUNDEN ]'
	# Was jeder gelesen hat, ohne den Anfang der Zeile (Uhrzeit)
	sed -n 's/^.*Dateinamen-Raten: \(Anzeige\|Karten\) /\1 /p' "$O/bot$i.log" > "$O/bot$i.texte"
	check "Bot$i liest dasselbe wie Bot1" '[ -s "$O/bot$i.texte" ] && cmp "$O/bot1.texte" "$O/bot$i.texte"'
done
if [ "$SPRACHE" = de ]; then source=minigames/dateinamen_raten/files.gd; else source=locale/$SPRACHE/content/dateinamen_raten.json; fi
known() { while read -r name; do grep -qF -- "\"$name\"" "$source" || { echo "$name"; return 1; }; done < <(sed -n 's/^Anzeige [0-9]*: //p' "$O/bot1.texte"); }
check "Dateien aus $source" known
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]

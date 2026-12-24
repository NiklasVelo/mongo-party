#!/bin/bash
# Pointen-Battle über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine ganze
# Runde. Jeder Bot muss alle seine Pointen abschicken und abstimmen, jedes Duell wird aufgelöst.
# Die Menüs der Bots sind abwechselnd deutsch und englisch, die Lückentexte müssen alle gleich in der Serversprache lesen.
# Aufruf (im Projektordner): tools/pointen_battle_lauf.sh AUSGABEORDNER [PORT [BOTS [SERVERSPRACHE]]]
# Testlauf-Argumente: 4 en
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; SPRACHE=${4:-de}; MAX=300; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame pointen_battle --server-lang "$SPRACHE" \
	--autoquit $MAX > "$O/server.log" 2>&1 &
server=$!
lauf_server_bereit "$O/server.log" $!
pids=()
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready --auto-start "$BOTS" \
		--lang "$([ $((i % 2)) = 1 ] && echo de || echo en)" \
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
# Bis 6 Spieler zwei Runden zu je BOTS Duellen, darüber eine
rounds=$([ "$BOTS" -le 6 ] && echo 2 || echo 1)
check "Runde startet" 'grep -q "Pointen-Battle: Runde 1 von $rounds" "$O/server.log"'
check "Runde endet regulär" 'grep -q "Rundenergebnis" "$O/server.log" && ! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
check "alle $((rounds * BOTS)) Duelle aufgelöst" '[ "$(grep -c "Pointen-Battle: Duell" "$O/server.log")" -eq $((rounds * BOTS)) ]'
check "keine Ersatzpointe nötig" '! grep -q "Pointen-Battle: Ersatzpointe" "$O/server.log"'
check "Endstand gemeldet" 'grep -q "Pointen-Battle: Endstand" "$O/server.log"'
for i in $(seq 1 "$BOTS"); do
	check "Bot$i hat $((rounds * 2)) Pointen geschrieben" '[ "$(grep -c "Pointen-Battle: Pointe abgeschickt" "$O/bot$i.log")" -eq $((rounds * 2)) ]'
	check "Bot$i hat abgestimmt" '[ "$(grep -c "Pointen-Battle: Stimme abgegeben" "$O/bot$i.log")" -ge $((rounds * (BOTS - 2))) ]'
done
# Was jeder Bot gelesen hat, ohne den Anfang der Zeile (Uhrzeit); „…“ steht für die Lücke
for i in $(seq 1 "$BOTS"); do sed -n 's/^.*Pointen-Battle: Anzeige //p' "$O/bot$i.log" > "$O/bot$i.texte"; done
check "alle $((rounds * BOTS)) Lückentexte gezeigt" '[ "$(wc -l < "$O/bot1.texte")" -eq $((rounds * BOTS)) ]'
for i in $(seq 2 "$BOTS"); do
	check "Bot$i liest dasselbe wie Bot1" 'cmp "$O/bot1.texte" "$O/bot$i.texte"'
done
if [ "$SPRACHE" = de ]; then source=minigames/pointen_battle/rules.gd; else source=locale/$SPRACHE/content/pointen_battle.json; fi
known() { while read -r _ text; do sed 's/___/…/' "$source" | sed 's/^\t*"//; s/",\{0,1\}$//' | grep -qxF -- "$text" || { echo "$text"; return 1; }; done < "$O/bot1.texte"; }
check "Lückentexte aus $source" known
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]

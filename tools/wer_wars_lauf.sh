#!/bin/bash
# „Wer war's?“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine ganze
# Runde (etwa eine Minute, weil die Bots schnell „Zur Abstimmung“ drücken). Genau einer muss Täter
# sein, jeder muss seinen Hinweis vorlegen, alle Einsprüche sehen, abstimmen und dasselbe Urteil
# sehen wie der Server.
# Aufruf (im Projektordner): [MUT=anonym] tools/wer_wars_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-7997}; BOTS=${3:-5}; MAX=200; fails=0
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
godot --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame wer_wars --mutation "${MUT:-aus}" \
	--records "$O/rekorde.json" --autoquit $MAX > "$O/server.log" 2>&1 &
server=$!
sleep 3
pids=()
for i in $(seq 1 "$BOTS"); do
	# Wer zuerst da ist, leitet die Partie; jeder Bot darf sie also starten.
	godot --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready --auto-start "$BOTS" \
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
culprit=$(grep -o "Wer war's: Urteil, Täter [^,]*" "$O/server.log" | head -1 | sed "s/.*Täter //")
check "Runde startet" 'grep -q "Wer war.s: Fall" "$O/server.log"'
check "Runde endet regulär" 'grep -q "Rundenergebnis" "$O/server.log" && ! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
check "Runde dauert höchstens 2 Minuten" '[ $took -le 120 ]'
check "Server kennt den Täter ($culprit)" '[ -n "$culprit" ]'
check "genau ein Täter" '[ "$(grep -l "Wer war.s: Rolle Täter" "$O"/bot*.log | wc -l)" = 1 ]'
check "der Bot mit der Täter-Rolle ist der Täter des Servers" 'grep -q "Wer war.s: Rolle Täter" "$O/$(echo "$culprit" | tr "B" "b").log"'
for i in $(seq 1 "$BOTS"); do
	L="$O/bot$i.log"
	check "Bot$i: Rolle, Hinweis vorgelegt, abgestimmt" 'grep -q "Wer war.s: Rolle" "$L" && grep -q "Wer war.s: Hinweis vorgelegt" "$L" && grep -q "Wer war.s: Stimme für" "$L"'
	check "Bot$i: sieht alle $BOTS Einsprüche" '[ "$(grep -c "Wer war.s: Einspruch von" "$L")" = "$BOTS" ]'
	check "Bot$i: dasselbe Urteil, alle Beweise" 'grep -q "Wer war.s: Urteil gesehen, Täter $culprit, $BOTS Beweise" "$L"'
done
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]

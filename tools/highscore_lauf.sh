#!/bin/bash
# Rekorde über das echte Netz prüfen: 1 Server und 2 Bots spielen zweimal dasselbe Minispiel,
# alle ohne Fenster. Dazwischen startet der Server neu. Dauert gut eine Minute.
# Aufruf (im Projektordner):
#   tools/highscore_lauf.sh AUSGABEORDNER [PORT [MINISPIEL SEKUNDEN UNSCHLAGBARER_WERT]]
# Beispiel für ein Spiel auf Zeit: tools/highscore_lauf.sh /tmp/rekorde 7990 kartrennen 160 1
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-7990}; GAME=${3:-tasten_duell}; SEC=${4:-50}; BEST=${5:-399}; FILE="$O/rekorde.json"; fails=0
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((SEC + 35)) "${GODOT:-godot}")
rm -f "$FILE" "$FILE".*
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
match() { # NUMMER
	"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame "$GAME" --mutation aus \
		--records "$FILE" --autoquit $((SEC + 5)) > "$O/server$1.log" 2>&1 &
	sleep 3
	for i in 1 2; do
		"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready \
			--auto-start 2 --autoquit "$SEC" > "$O/bot$1$i.log" 2>&1 &
	done
	wait
}

match 1
check "Rekord steht in der Datei" 'grep -q "$GAME" "$FILE"'
check "Server meldet den Rekord" 'grep -q "Neuer Rekord" "$O/server1.log"'
check "Bot 1 erfährt davon" 'grep -q "Neuer Rekord" "$O/bot11.log"'
check "Bot 2 erfährt davon" 'grep -q "Neuer Rekord" "$O/bot12.log"'
# Unschlagbarer Rekord, dann Neustart
echo '{"version":1,"records":{"'"$GAME"'":{"value":'"$BEST"',"name":"Anna","date":"2026-12-31"}}}' > "$FILE"
match 2
check "zweite Partie gespielt" 'grep -q "Rundenergebnis" "$O/server2.log"'
check "Rekord übersteht den Neustart" 'grep -q Anna "$FILE" && ! grep -q "Neuer Rekord" "$O/server2.log" "$O/bot21.log" "$O/bot22.log"'
check "Bots kennen den alten Rekord" 'grep -q "Bisheriger Rekord: Anna" "$O/bot21.log" && grep -q "Bisheriger Rekord: Anna" "$O/bot22.log"'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]

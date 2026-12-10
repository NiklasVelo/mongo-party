#!/bin/bash
# Rekorde über das echte Netz prüfen: 1 Server und 2 Bots spielen zweimal Tasten-Duell, alle
# ohne Fenster. Dazwischen startet der Server neu. Dauert gut eine Minute.
# Aufruf (im Projektordner): tools/highscore_lauf.sh AUSGABEORDNER [PORT]
set -u
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-7990}; FILE="$O/rekorde.json"; fails=0
rm -f "$FILE" "$FILE".*
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
match() { # NUMMER
	godot --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame tasten_duell \
		--records "$FILE" --autoquit 40 > "$O/server$1.log" 2>&1 &
	sleep 3
	for i in 1 2; do
		local start=""; [ $i = 1 ] && start="--auto-start 2"
		godot --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready \
			$start --autoquit 35 > "$O/bot$1$i.log" 2>&1 &
	done
	wait
}

match 1
check "Rekord steht in der Datei" 'grep -q tasten_duell "$FILE"'
check "Server meldet den Rekord" 'grep -q "Neuer Rekord" "$O/server1.log"'
check "Bot 1 erfährt davon" 'grep -q "Neuer Rekord" "$O/bot11.log"'
check "Bot 2 erfährt davon" 'grep -q "Neuer Rekord" "$O/bot12.log"'
# Unschlagbarer Rekord, dann Neustart
echo '{"version":1,"records":{"tasten_duell":{"value":399,"name":"Anna","date":"2026-12-31"}}}' > "$FILE"
match 2
check "zweite Partie gespielt" 'grep -q "Rundenergebnis" "$O/server2.log"'
check "Rekord übersteht den Neustart" 'grep -q Anna "$FILE" && ! grep -q "Neuer Rekord" "$O/server2.log" "$O/bot21.log" "$O/bot22.log"'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]

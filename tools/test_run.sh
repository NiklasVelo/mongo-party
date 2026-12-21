#!/bin/bash
# Automatischer Testlauf: 1 Server (headless), N Bots (headless), 1 sichtbarer Bot mit Screenshots.
# Aufruf (im Projektordner): tools/test_run.sh AUSGABEORDNER PORT MINISPIEL_ID ANZAHL_BOTS SEKUNDEN
# Zusätzliche Argumente für alle Instanzen über EXTRA, z. B.: EXTRA="--course 1" tools/test_run.sh ...
# Mit Konten (docs/plan-konten.md): KONTEN=1 tools/test_run.sh ...  startet einen Testdienst (Port PORT+1000),
#   der Server läuft mit --accounts-url und --allow-bots, die Bots sind Gäste, „Josh“ bekommt ein Testkonto.
#   Weitere Fenster mit Konto: KONTO_CLIENTS=2 (je ein Testkonto, Namen Konto1, Konto2 …).
# Ergebnis: AUSGABEORDNER/{server,bot1..,josh}.log und AUSGABEORDNER/shots/shot_XXX.png (1/s).
# Fehler finden: grep -h "SCRIPT ERROR" -A3 AUSGABEORDNER/*.log
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
O=$1; P="--port $2"; M=$3; N=$4; T=$5
mkdir -p "$O"
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((T + 38)) "${GODOT:-godot}")
SERVER_EXTRA=""; JOSH_EXTRA=""; ALL_EXTRA=""
if [ "${KONTEN:-0}" = 1 ]; then
	KPORT=$(($2 + 1000))
	# Datenbank im Ausgabeordner, damit man nach dem Lauf nachsehen kann (mongo-konten fortschritt …)
	KDB="$(realpath "$O")/konten.db"
	MONGO_KONTEN_DB="$KDB" timeout -k 5 $((T + 45)) \
		"$(dirname "${BASH_SOURCE[0]}")/konten_dev.sh" $KPORT > "$O/konten.log" 2>&1 &
	for _ in $(seq 1 40); do curl -fsS "http://127.0.0.1:$KPORT/v1/health" > /dev/null 2>&1 && break; sleep 0.25; done
	ALL_EXTRA="--accounts-url http://127.0.0.1:$KPORT"
	SERVER_EXTRA="--allow-bots"
	JOSH_EXTRA="--test-account Josh"
	# OFFIZIELL=1: Server bekommt einen Server-Schlüssel und meldet Ergebnisse (Fortschritt zählt)
	# Zweiter Lauf in denselben Ordner: Datenbank und Schlüssel bleiben (z. B. Rekorde nach Server-Neustart).
	if [ "${OFFIZIELL:-0}" = 1 ] && [ ! -s "$O/server.key" ]; then
		(cd "$(dirname "${BASH_SOURCE[0]}")/../account_service" && MONGO_KONTEN_DB="$KDB" \
			uv run --quiet mongo-konten server-neu test 127.0.0.1:$2 localhost:$2) | tail -1 > "$O/server.key"
		chmod 600 "$O/server.key"
	fi
	[ "${OFFIZIELL:-0}" = 1 ] && SERVER_EXTRA="$SERVER_EXTRA --server-key-file $(realpath "$O")/server.key"
fi
"${LAUF_GODOT[@]}" --headless --path . -- --server $P --rounds 1 --quick --minigame $M --records "$(realpath "$O")/rekorde.json" $ALL_EXTRA $SERVER_EXTRA $EXTRA --autoquit $((T+8)) > "$O/server.log" 2>&1 & sleep 1.5
total=$((N + 1 + ${KONTO_CLIENTS:-0}))
for i in $(seq 1 $N); do a=""; [ $i = 1 ] && a="--auto-start $total"; "${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join $P --name Bot$i --bot --auto-ready $a $ALL_EXTRA $EXTRA --autoquit $((T+6)) > "$O/bot$i.log" 2>&1 & sleep 0.3; done
for i in $(seq 1 ${KONTO_CLIENTS:-0}); do "${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join $P --bot --auto-ready --test-account Konto$i $ALL_EXTRA $EXTRA --autoquit $((T+6)) > "$O/konto$i.log" 2>&1 & sleep 0.3; done
"${LAUF_GODOT[@]}" --path . --disable-vsync --max-fps 20 --resolution 960x540 -- --no-intro --join $P --name Josh --bot --auto-ready $ALL_EXTRA $JOSH_EXTRA $EXTRA --screenshots "$O/shots" --autoquit $T > "$O/josh.log" 2>&1 &
wait

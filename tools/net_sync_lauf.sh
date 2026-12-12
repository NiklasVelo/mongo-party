#!/bin/bash
# Netz-Sync (Ticket 1997) über das echte Netz: 1 Server und N Bots ohne Fenster spielen ein
# Minispiel; der Server schaltet den Modus per --net-sync ein, die Bots loggen alle 5 s ihre
# Messwerte (Snapshot Age, Rückstand, Prediction Error). Dauert SEKUNDEN + ca. 25 s.
# Aufruf (im Projektordner): tools/net_sync_lauf.sh AUSGABEORDNER PORT MINISPIEL BOTS SEKUNDEN MODUS
#   MODUS: aus | interpolation | extrapolation | hybrid   (EXTRA="--potato-raw" für die Kartoffel)
# BOT_EXTRA="--net-sync-cycle": alle Bots bekommen das Argument, wirken tut es beim Spielleiter (Bot1)
# Ergebnis: AUSGABEORDNER/{server,bot1..}.log; Endet mit 1 bei SCRIPT ERROR oder fehlenden Messwerten.
set -u
O=${1:?Ausgabeordner fehlt}; PORT=${2:?Port fehlt}; M=${3:?Minispiel fehlt}; N=${4:-3}; T=${5:-40}; MODE=${6:-hybrid}
mkdir -p "$O"; O=$(realpath "$O")
godot --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame "$M" --records "$O/rekorde.json" \
	--net-sync "$MODE" --net-sync-debug ${EXTRA:-} --autoquit $((T + 20)) > "$O/server.log" 2>&1 & pids=$!
sleep 1.5
for i in $(seq 1 "$N"); do
	a=""; [ "$i" = 1 ] && a="--auto-start $N"
	godot --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready $a ${BOT_EXTRA:-} --autoquit $((T + 18)) \
		> "$O/bot$i.log" 2>&1 & pids="$pids $!"
	sleep 0.3
done
wait $pids
fails=0
grep -l "SCRIPT ERROR" "$O"/*.log && fails=1
grep -h "SCRIPT ERROR" -A3 "$O"/*.log | head -20
grep -h "Netz-Sync" "$O"/server.log | head -3
lines=$(grep -h "Netz-Sync $M" "$O"/bot*.log | wc -l)
grep -h "Netz-Sync $M" "$O"/bot*.log | tail -"$N"
[ "$lines" -gt 0 ] || { echo "keine Messwerte im Log"; fails=1; }
[ $fails = 0 ] && echo "alles gut ($lines Messzeilen)"
exit $fails

#!/bin/bash
# Netz-Sync (Ticket 1997) über das echte Netz: 1 Server und N Bots ohne Fenster spielen ein
# Minispiel; der Server schaltet den Modus per --net-sync ein, die Bots loggen alle 5 s ihre
# Messwerte (Snapshot Age, Rückstand, Prediction Error). Dauert SEKUNDEN + ca. 25 s.
# Aufruf (im Projektordner): tools/net_sync_lauf.sh AUSGABEORDNER PORT MINISPIEL BOTS SEKUNDEN MODUS
#   MODUS: aus | interpolation | extrapolation | hybrid   (EXTRA="--potato-raw" für die Kartoffel)
# BOT_EXTRA="--net-sync-cycle": alle Bots bekommen das Argument, wirken tut es beim Spielleiter (Bot1)
# Minispiele ohne Vorhersage (nicht in RemoteMotion.GAMES) haben nichts zu messen: Das Skript meldet
# „nicht anwendbar“ und endet mit 0, ohne zu starten. Ein Minispiel MIT Schalter ohne Messwerte bleibt rot.
# Ergebnis: AUSGABEORDNER/{server,bot1..}.log; Endet mit 1 bei SCRIPT ERROR oder fehlenden Messwerten.
# Testlauf-Argumente: piratenschiffe 3 40 extrapolation
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
O=${1:?Ausgabeordner fehlt}; PORT=${2:?Port fehlt}; M=${3:?Minispiel fehlt}; N=${4:-3}; T=${5:-40}; MODE=${6:-hybrid}
lauf_port
rm -f "${O:?}"/*.log
# Minispiele mit Vorhersage: die Liste GAMES in core/remote_motion.gd (einzige Quelle)
games=$(python3 -I - <<'PY'
import re
t = open("core/remote_motion.gd", encoding="utf-8").read()
m = re.search(r"const GAMES\s*:=\s*\[(.*?)\]", t, re.S)
print(" ".join(re.findall(r'"([a-z0-9_]+)"', m.group(1))) if m else "")
PY
)
[ -n "$games" ] || { echo "FEHLER: GAMES in core/remote_motion.gd nicht gefunden"; exit 1; }
case " $games " in *" $M "*) ;; *)
	echo "nicht anwendbar: $M hat keine Vorhersage (nicht in RemoteMotion.GAMES), Modus $MODE wird nicht gemessen"; exit 0;;
esac
mkdir -p "$O"; O=$(realpath "$O")
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((T + 50)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame "$M" \
	--net-sync "$MODE" --net-sync-debug ${EXTRA:-} --autoquit $((T + 20)) > "$O/server.log" 2>&1 & pids=$!
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$N"); do
	a=""; [ "$i" = 1 ] && a="--auto-start $N"
	"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready $a ${BOT_EXTRA:-} --autoquit $((T + 18)) \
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

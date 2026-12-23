# Gemeinsamer Teil der Lauf-Skripte (tools/*_lauf.sh, tools/test_run.sh), wird mit `.` eingebunden.
# Zweck: Ein Lauf darf keine Godot-Prozesse zurücklassen, auch nicht, wenn er von außen abgebrochen
# wird (`timeout 300 tools/x_lauf.sh …` trifft nur die Shell) oder ein Godot hängt (`--autoquit` ist
# nur ein Spiel-Timer und greift bei einem hängenden Godot nicht).
#  1. Jedes Skript startet Godot als `"${LAUF_GODOT[@]}" …` = `timeout -k 10 <Laufzeit + 30 s> godot`.
#     So endet auch ein hängender Godot nach spätestens Laufzeit + 40 s.
#  2. Bei EXIT, INT und TERM beendet das Skript alle noch laufenden Kinder (`jobs -p`) und wartet.
#     `timeout` reicht das Signal an Godot weiter und schießt es nach 10 s notfalls ab.
#  3. Eigener Port: `lauf_port` (nach PORT=…) reserviert einen freien, `lauf_server_bereit LOG PID` wartet
#     nach dem Start auf den eigenen Server. Erst danach dürfen Clients starten, sonst landen sie auf dem
#     Server eines anderen Laufs. War der Port doch belegt, beginnt das Skript mit einem neuen von vorn;
#     jeder andere Fehler beendet es sofort (Ergebnis 1). Ergebnis 75: nach 5 Versuchen kein Port.
LAUF_ARGS=("$@") # Argumente des Skripts, für den Neustart mit anderem Port
LAUF_DIR=$(dirname "${BASH_SOURCE[0]}")
LAUF_VERSUCHE=5
# Alle Nachkommen von PID (Kinder zuerst, dann PID selbst), damit auch `timeout` in einer
# Hintergrund-Funktion (z. B. eine Funktion mit `&`) samt Godot erwischt wird
lauf_baum() {
	local k
	for k in $(pgrep -P "$1" 2> /dev/null); do lauf_baum "$k"; done
	echo "$1"
}
lauf_kinder_beenden() {
	local p
	p=$(for k in $(jobs -p); do lauf_baum "$k"; done)
	# shellcheck disable=SC2086
	[ -n "$p" ] && kill $p 2> /dev/null
	wait 2> /dev/null
}
lauf_aufraeumen() {
	local rc=$?
	trap - EXIT INT TERM
	lauf_kinder_beenden
	exit "$rc"
}
trap lauf_aufraeumen EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Setzt PORT auf einen freien, reservierten Port (PORT vorher: „auto“ oder Wunschport). Dazu startet sich
# das Skript einmal über tools/lauf_port.py neu, deshalb gleich nach PORT=… aufrufen, vor allem anderen.
lauf_port() {
	if [ "${LAUF_PORT_PID:-}" = $$ ]; then
		PORT=$LAUF_PORT
		export -n LAUF_PORT LAUF_PORT_PID LAUF_PORT_FD LAUF_PORT_VERSUCH
		return
	fi
	unset LAUF_PORT_FD LAUF_PORT_VERSUCH # von einem anderen Skript geerbt
	exec python3 -I "$LAUF_DIR/lauf_port.py" "${PORT:-auto}" bash "$0" "${LAUF_ARGS[@]}"
}
# Der Port war beim Öffnen doch belegt: alles beenden und das Skript mit einem anderen Port neu beginnen
lauf_port_fehler() { # lauf_port_fehler WAS
	local n=${LAUF_PORT_VERSUCH:-1}
	echo "PORTFEHLER: $1 konnte seinen Port nicht öffnen (PORT $PORT, Versuch $n von $LAUF_VERSUCHE)"
	[ "$n" -lt "$LAUF_VERSUCHE" ] || exit 75
	lauf_kinder_beenden
	export LAUF_PORT_FD LAUF_PORT_VERSUCH=$((n + 1))
	exec python3 -I "$LAUF_DIR/lauf_port.py" auto bash "$0" "${LAUF_ARGS[@]}"
}
# Wartet, bis im LOG des eigenen Prozesses PID die Meldung BEREIT steht. BELEGT im Log = Portfehler.
lauf_warten() { # lauf_warten WAS LOG PID BEREIT BELEGT
	local ende=$((SECONDS + 90)) lebt=1
	while :; do
		kill -0 "$3" 2> /dev/null || lebt=0 # vor dem Log prüfen, damit die letzte Zeile nicht verloren geht
		grep -qi -- "$5" "$2" 2> /dev/null && lauf_port_fehler "$1"
		[ $lebt = 0 ] && { echo "FEHLER  $1 ist beim Start abgebrochen, Log $2:"; break; }
		grep -q -- "$4" "$2" 2> /dev/null && return 0
		[ $SECONDS -ge $ende ] && { echo "FEHLER  $1 ist nach 90 s nicht bereit, Log $2:"; break; }
		sleep 0.2
	done
	tail -n 20 "$2" 2> /dev/null
	exit 1
}
lauf_server_bereit() { # lauf_server_bereit LOG PID
	lauf_warten "Der Testserver" "$1" "$2" "Server läuft auf Port $PORT " "Couldn't create an ENet host"
}
lauf_konten_bereit() { # lauf_konten_bereit LOG PID (Konto-Dienst auf KPORT)
	lauf_warten "Der Konto-Dienst" "$1" "$2" "Uvicorn running on .*:$KPORT " "address already in use"
}

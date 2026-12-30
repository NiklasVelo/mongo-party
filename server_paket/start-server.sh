#!/usr/bin/env bash
# Startet den Mongo-Party-Server. Beenden mit Strg+C, dann verabschiedet er sich sauber.
# Starts the Mongo Party server. Stop it with Ctrl+C, it then shuts down cleanly.
set -u
cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" || exit 1

settings=server-settings.cfg
program=./MongoParty-Server.x86_64
stop_file="$PWD/.stop-server"

if [ ! -e "$settings" ]; then
	cp server-settings.template.cfg "$settings" || exit 1
	echo "Einstellungsdatei angelegt / settings file created: $PWD/$settings"
fi
# Passwort und Schlüssel gehen niemanden sonst auf diesem Rechner etwas an.
chmod 600 "$settings" 2>/dev/null
[ ! -e server-key.txt ] || chmod 600 server-key.txt 2>/dev/null
if [ ! -f "$program" ]; then
	echo "FEHLER / ERROR: $PWD/${program#./} fehlt / is missing." >&2
	exit 1
fi
[ -x "$program" ] || chmod +x "$program"

# Eigene Sitzung: Strg+C trifft sonst auch das Programm, und das wäre sofort weg, ohne den Port im Router zu schließen.
own_session=()
command -v setsid >/dev/null && own_session=(setsid)
rm -f "$stop_file"
"${own_session[@]}" "$program" --headless -- --server --server-config "$PWD/$settings" --stop-file "$stop_file" "$@" </dev/null &
pid=$!

stop() {
	trap '' INT TERM HUP
	: > "$stop_file"
	for _ in $(seq 60); do # höchstens 15 s
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.25
	done
	kill "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	rm -f "$stop_file"
	exit 0
}
trap stop INT TERM HUP
wait "$pid"
exit $?

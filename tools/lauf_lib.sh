# Gemeinsamer Teil der Lauf-Skripte (tools/*_lauf.sh, tools/test_run.sh), wird mit `.` eingebunden.
# Zweck: Ein Lauf darf keine Godot-Prozesse zurücklassen, auch nicht, wenn er von außen abgebrochen
# wird (`timeout 300 tools/x_lauf.sh …` trifft nur die Shell) oder ein Godot hängt (`--autoquit` ist
# nur ein Spiel-Timer und greift bei einem hängenden Godot nicht).
#  1. Jedes Skript startet Godot als `"${LAUF_GODOT[@]}" …` = `timeout -k 10 <Laufzeit + 30 s> godot`.
#     So endet auch ein hängender Godot nach spätestens Laufzeit + 40 s.
#  2. Bei EXIT, INT und TERM beendet das Skript alle noch laufenden Kinder (`jobs -p`) und wartet.
#     `timeout` reicht das Signal an Godot weiter und schießt es nach 10 s notfalls ab.
# Alle Nachkommen von PID (Kinder zuerst, dann PID selbst), damit auch `timeout` in einer
# Hintergrund-Funktion (z. B. `as` in spieler_lauf.sh) samt Godot erwischt wird
lauf_baum() {
	local k
	for k in $(pgrep -P "$1" 2> /dev/null); do lauf_baum "$k"; done
	echo "$1"
}
lauf_aufraeumen() {
	local rc=$? p
	trap - EXIT INT TERM
	p=$(for k in $(jobs -p); do lauf_baum "$k"; done)
	# shellcheck disable=SC2086
	[ -n "$p" ] && kill $p 2> /dev/null
	wait 2> /dev/null
	exit "$rc"
}
trap lauf_aufraeumen EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

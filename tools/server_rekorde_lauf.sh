#!/bin/bash
# Eigene Rekordliste eines selbst betriebenen Servers über das echte Netz (docs/serverliste.md), ohne Fenster: echter Konto-Dienst
# im Testmodus, ein Server mit dauerhaftem Schlüssel, zwei Bots mit Konto spielen eine Runde. Der Rekord steht in der Datei des
# Servers und beim Neustart wieder in der Anzeige, zentral zählt nichts. Gegenprobe (offizieller Server, derselbe Weg):
# tools/highscore_lauf.sh. Dauert gut eine Minute.
# Aufruf (im Projektordner): tools/server_rekorde_lauf.sh AUSGABEORDNER [PORT]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; fails=0
lauf_port
export no_proxy=127.0.0.1
rm -rf "${O:?}"/*.log "${O:?}"/konten.db* "${O:?}"/{id,schluessel} "${O:?}"/*_fertig "${O:?}/daten"
KPORT=$((PORT + 1000)); URL="http://127.0.0.1:$KPORT"; export MONGO_KONTEN_DB="$O/konten.db"
export XDG_DATA_HOME="$O/daten" # die Rekorde des Servers landen hier, nicht beim Benutzer
mkdir -p "$XDG_DATA_HOME"
LAUF_GODOT=(timeout -k 10 150 "${GODOT:-godot}" --headless --max-fps 60 --path .)
XDG_DATA_HOME= timeout -k 5 280 "$(dirname "${BASH_SOURCE[0]}")/konten_dev.sh" "$KPORT" > "$O/konten.log" 2>&1 &
konten=$!
lauf_konten_bereit "$O/konten.log" $!
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
warte() { # warte SEKUNDEN BEDINGUNG
	local ende=$((SECONDS + $1)); until eval "$2"; do [ $SECONDS -ge $ende ] && return 1; sleep 0.3; done
}
db() { python3 -c 'import sqlite3, sys; print(*sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone())' "$MONGO_KONTEN_DB" "$1"; }
(cd account_service && XDG_DATA_HOME= uv run --quiet mongo-konten serverliste an) > /dev/null
check "Besitzer legt den Server an" '"${LAUF_GODOT[@]}" res://tools/serverliste_netz_test.tscn -- --rolle rekorde --ordner "$O" \
	--accounts-url "$URL" --port "$PORT" --test-account rekorde > "$O/anlegen.log" 2>&1'
[ $fails = 0 ] || { tail -n 20 "$O/anlegen.log"; exit 1; }
partie() { # partie NUMMER
	pids=()
	"${LAUF_GODOT[@]}" -- --server --port "$PORT" --accounts-url "$URL" --server-key-file "$O/schluessel" --rounds 1 --quick \
		--minigame tasten_duell --mutation aus --mode solo > "$O/server$1.log" 2>&1 & pids+=($!)
	lauf_server_bereit "$O/server$1.log" $!
	check "Partie $1: der Server ist angemeldet" 'warte 40 "grep -q Server-ID \"$O/server'"$1"'.log\""'
	for name in Bert Carl; do
		"${LAUF_GODOT[@]}" -- --no-intro --lang de --accounts-url "$URL" --test-account "$name" --bot --auto-ready --auto-start 2 \
			--join 127.0.0.1 --port "$PORT" > "$O/$name$1.log" 2>&1 & pids+=($!)
	done
	check "Partie $1: eine Runde wurde gespielt" 'warte 90 "grep -q Rundenergebnis \"$O/server'"$1"'.log\""'
	sleep 2
	for p in "${pids[@]}"; do kill $(lauf_baum "$p") 2> /dev/null; done
	wait "${pids[@]}" 2> /dev/null
}
partie 1
DATEI=$(find "$XDG_DATA_HOME" -name "rekorde_server_$(cat "$O/id").json")
check "der Rekord steht in der Datei des Servers" '[ -n "$DATEI" ] && grep -q tasten_duell "$DATEI" && grep -Eq "Bert|Carl" "$DATEI"'
check "die Spieler erfahren vom neuen Rekord" 'grep -q "Neuer Rekord" "$O/Bert1.log" && grep -q "Neuer Rekord" "$O/Carl1.log"'
partie 2
check "nach dem Neustart kennt ihn jeder" 'grep -Eq "Bisheriger Rekord: (Bert|Carl)" "$O/Bert2.log" && grep -Eq "Bisheriger Rekord: (Bert|Carl)" "$O/Carl2.log"'
check "mit dem Namen des Servers" 'grep -q "Rekorde auf „Annas Keller“" "$O/Bert2.log"'
check "zentral zählt nichts" '[ "$(db "SELECT (SELECT COUNT(*) FROM results) + (SELECT COUNT(*) FROM records) + (SELECT COUNT(*) FROM coin_ledger)")" = 0 ]'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
kill $(lauf_baum "$konten") 2> /dev/null
wait 2> /dev/null
[ $fails = 0 ]

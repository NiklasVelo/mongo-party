#!/bin/bash
# Serverliste über das echte Netz (docs/serverliste.md), ohne Fenster: echter Konto-Dienst im Testmodus und ein Server mit dauerhaftem
# Schlüssel und Passwort. Er steht als erreichbar in der Liste (der Dienst klopft wirklich an), der Besitzer kommt ohne Passwort
# hinein, Bert nur mit; Bert wird rausgeworfen, Carl kommt mit Einladung und wird gesperrt, ein Gast kommt nicht herein, zentral zählt
# nichts. Dauert eine knappe Minute.
# Aufruf (im Projektordner): tools/serverliste_lauf.sh AUSGABEORDNER [PORT]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; fails=0
lauf_port
export no_proxy=127.0.0.1
rm -rf "${O:?}"/*.log "${O:?}"/konten.db* "${O:?}"/*_da "${O:?}"/*_fertig "${O:?}"/bert_versucht "${O:?}"/{id,schluessel,einladung}
KPORT=$((PORT + 1000)); URL="http://127.0.0.1:$KPORT"; export MONGO_KONTEN_DB="$O/konten.db"
LAUF_GODOT=(timeout -k 10 150 "${GODOT:-godot}" --headless --max-fps 60 --path .)
timeout -k 5 200 "$(dirname "${BASH_SOURCE[0]}")/konten_dev.sh" "$KPORT" > "$O/konten.log" 2>&1 &
konten=$!
lauf_konten_bereit "$O/konten.log" $!
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
db() { python3 -c 'import sqlite3, sys; print(*sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone())' "$MONGO_KONTEN_DB" "$1"; }
rolle() { # rolle NAME
	"${LAUF_GODOT[@]}" res://tools/serverliste_netz_test.tscn -- --rolle "$1" --ordner "$O" --accounts-url "$URL" --port "$PORT" \
		--test-account "$1" > "$O/$1.log" 2>&1
}
admin() { (cd account_service && uv run --quiet mongo-konten "$@"); }
check "ab Werk ist die Liste aus" 'admin serverliste | grep -q "ist AUS"'
admin serverliste an > /dev/null
check "Besitzer legt den Server an" 'rolle anlegen'
[ $fails = 0 ] || { tail -n 20 "$O/anlegen.log"; exit 1; }
"${LAUF_GODOT[@]}" -- --server --port "$PORT" --accounts-url "$URL" --server-key-file "$O/schluessel" > "$O/server.log" 2>&1 & pids=($!)
lauf_server_bereit "$O/server.log" $!
rolle besitzer & a=$!; rolle bert & b=$!; rolle carl & c=$!; rolle gast & d=$!
wait $a; check "Besitzer" "[ $? = 0 ]"; wait $b; check "Bert" "[ $? = 0 ]"; wait $c; check "Carl" "[ $? = 0 ]"; wait $d; check "Gast" "[ $? = 0 ]"
grep -h "^FEHLER" "$O"/*.log
check "zentral zählt nichts" '[ "$(db "SELECT (SELECT COUNT(*) FROM results) + (SELECT COUNT(*) FROM records) + (SELECT COUNT(*) FROM coin_ledger)")" = 0 ]'
check "das Passwort steht nirgends im Klartext" '! grep -aq kekse "$O"/konten.db* "$O"/server.log "$O"/konten.log'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
for p in "${pids[@]}" "$konten"; do kill $(lauf_baum "$p") 2> /dev/null; done
wait 2> /dev/null
[ $fails = 0 ]

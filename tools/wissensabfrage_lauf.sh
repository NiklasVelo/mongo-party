#!/bin/bash
# Gemischte Runde Wissensabfrage über das echte Netz: ein Server, ein deutscher und ein englischer Client bekommen
# dieselben Fragen, jeder liest sie in seiner Sprache, die richtige Antwort ist dieselbe. Dauert etwa zehn Sekunden.
# Aufruf (im Projektordner): tools/wissensabfrage_lauf.sh AUSGABEORDNER [PORT]
# Testlauf: standard (kurzer echter Netztest im Standardlauf)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}
lauf_port
rm -f "${O:?}"/*.log
LAUF_GODOT=(timeout -k 10 90 "${GODOT:-godot}")
run() { exec "${LAUF_GODOT[@]}" --headless --path . res://tools/wissensabfrage_netz_test.tscn -- --port "$PORT" "${@:2}" > "$O/$1.log" 2>&1; }
run server --server & server=$!
lauf_server_bereit "$O/server.log" $!
run client_de --name Anna --lang de & c1=$!
run client_en --name Ben --lang en & c2=$!
fails=0
for pid in $c1 $c2 $server; do wait "$pid" || fails=1; done
grep -hE "^(ok|FEHLER|QUIZ)|SCRIPT ERROR" "$O"/*.log
grep -q "SCRIPT ERROR" "$O"/*.log && fails=1
[ $fails = 0 ] && echo "alles gut"
exit $fails

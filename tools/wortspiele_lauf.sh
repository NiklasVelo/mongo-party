#!/bin/bash
# Kritzel-Raten und Fast Typers auf einem englischen Server über das echte Netz: ein Client spielt mit deutschen
# Anzeigen, einer mit englischen, Wörter, Text und Tastatur sind für beide englisch. Dauert etwa zehn Sekunden.
# Aufruf (im Projektordner): tools/wortspiele_lauf.sh AUSGABEORDNER [PORT]
# Testlauf: standard (kurzer echter Netztest im Standardlauf)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}
lauf_port
rm -f "${O:?}"/*.log
LAUF_GODOT=(timeout -k 10 90 "${GODOT:-godot}")
run() { exec "${LAUF_GODOT[@]}" --headless --path . res://tools/wortspiele_netz_test.tscn -- --port "$PORT" "${@:2}" > "$O/$1.log" 2>&1; }
run server --server --server-lang en & server=$!
lauf_server_bereit "$O/server.log" $!
run client_de --name Anna --lang de & c1=$!
run client_en --name Ben --lang en & c2=$!
fails=0
for pid in $c1 $c2 $server; do wait "$pid" || fails=1; done
grep -hE "^(ok|FEHLER|WORTSPIELE)|SCRIPT ERROR" "$O"/*.log
grep -q "SCRIPT ERROR" "$O"/*.log && fails=1
[ $fails = 0 ] && echo "alles gut"
exit $fails

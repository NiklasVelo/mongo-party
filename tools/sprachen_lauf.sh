#!/bin/bash
# Servernachrichten über das echte Netz (docs/sprachen.md): ein Server, ein deutscher und ein englischer Client bekommen
# dieselben Nachrichten und zeigen sie jeweils in ihrer Sprache. Dauert etwa fünf Sekunden.
# Aufruf (im Projektordner): tools/sprachen_lauf.sh AUSGABEORDNER [PORT]
# Testlauf: standard (kurzer echter Netztest im Standardlauf)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}
lauf_port
rm -f "${O:?}"/*.log
LAUF_GODOT=(timeout -k 10 60 "${GODOT:-godot}")
run() { exec "${LAUF_GODOT[@]}" --headless --path . res://tools/sprachen_netz_test.tscn -- --port "$PORT" "${@:2}" > "$O/$1.log" 2>&1; }
run server --server & server=$!
lauf_server_bereit "$O/server.log" $!
run client_de --bot --name "Team Türkis" --lang de & c1=$!
run client_en --bot --name Ben --lang en & c2=$!
fails=0
wait $c1 || fails=1
wait $c2 || fails=1
kill $server 2> /dev/null
wait 2> /dev/null
grep -hE "^(ok|FEHLER|SPRACHEN)|SCRIPT ERROR" "$O"/*.log
grep -q "SCRIPT ERROR" "$O"/*.log && fails=1
[ $fails = 0 ] && echo "alles gut"
exit $fails

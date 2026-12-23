#!/bin/bash
# Autos (Kosmetik) über das echte Netz prüfen: 1 Server und 2 Clients ohne Fenster sehen das Auto
# des anderen, eine unbekannte Kennung wird zum Standard-Kart. Dauert etwa zehn Sekunden.
# Aufruf (im Projektordner): tools/kart_abgleich_lauf.sh AUSGABEORDNER [PORT]
# Testlauf: standard (kurzer echter Netztest im Standardlauf)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
GODOT=${GODOT:-godot}
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}
lauf_port
rm -f "${O:?}"/*.log
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 120 "${GODOT:-godot}")
run() { exec "${LAUF_GODOT[@]}" --headless --path . res://tools/kart_abgleich_test.tscn -- --port "$PORT" "${@:2}" > "$O/$1.log" 2>&1; }
# --unlock-all: Die Bots sind Gäste, ohne den Schalter ließe der Server die gesperrten Autos nicht
# durch (der Server prüft, was jemand tragen darf)
run server --server --unlock-all & server=$!
lauf_server_bereit "$O/server.log" $!
# --bot: nichts wird gespeichert
run client1 --bot --name Anna --car auto_haifisch --other auto_rakete & c1=$!
run client2 --bot --name Ben --car auto_rakete --other auto_haifisch & c2=$!
fails=0
wait $c1 || fails=1
wait $c2 || fails=1
kill $server 2> /dev/null
wait 2> /dev/null
grep -hE "^(ok|FEHLER|ABGLEICH)|SCRIPT ERROR" "$O"/*.log
grep -q "SCRIPT ERROR" "$O"/*.log && fails=1
[ $fails = 0 ] && echo "alles gut"
exit $fails

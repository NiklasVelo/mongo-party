#!/bin/bash
# U-Bahn von Mongo Royale über das echte Netz: 1 Server, Anna mit schlechter Leitung (tools/lag_proxy.py), Ben mit guter. Beide steigen
# ein, fahren eine Station, steigen aus. Der Zug muss bei allen an derselben Stelle stehen. (Wer mitten in der Runde kommt, wartet auf
# die nächste; dass der Zug allein aus der Uhr folgt, prüft royale_ubahn_test.)
# Dauert etwa eine Minute. Aufruf (im Projektordner): tools/royale_ubahn_lauf.sh AUSGABEORDNER [PORT]
# Testlauf: standard (Mitfahren hängt am echten Netz)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; MAX=150; fails=0; S=res://tools/royale_ubahn_netz_test.tscn
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . $S -- --server --port "$PORT" --rounds 1 --quick \
	--minigame battle_royale --mode solo --mutation aus --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
LAG=$((PORT + 1000)) # gehört auch zu diesem Lauf
timeout $((MAX + 30)) python3 -I tools/lag_proxy.py $LAG "$PORT" 80 30 2 0 0 > "$O/leitung.log" 2>&1 & pids+=($!)
lauf_warten "Die schlechte Leitung" "$O/leitung.log" $! "bereit" "Address already in use"
client() {
	"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . $S -- --no-intro --join --port "$2" --name "$1" --bot \
		--auto-ready --auto-start 2 --autoquit $MAX > "$O/$1.log" 2>&1 & pids+=($!)
}
client Anna "$LAG"
client Ben "$PORT"
for t in $(seq 1 $MAX); do grep -q "^FERTIG" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
grep -hE "^(ok|FEHLER|MESSUNG) " "$O"/*.log
check "Server: beide sind mitgefahren und ausgestiegen" 'grep -q "^FERTIG gut" "$O/server.log"'
check "Anna und Ben ohne Fehler" '! grep -q "^FEHLER " "$O"/*.log && grep -q "^ok " "$O/Anna.log" && grep -q "^ok " "$O/Ben.log"'
# Direkt nach dem Hinstellen sind noch Meldungen aus der Luft unterwegs, danach darf nichts mehr abgelehnt werden
sed -n '/^RUHIG/,$p' "$O/server.log" | grep "abgelehnt"
check "beim Mitfahren wird niemand zurückgesetzt" 'grep -q "^RUHIG" "$O/server.log" && ! sed -n "/^RUHIG/,\$p" "$O/server.log" | grep -q "abgelehnt"'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
# Uhr der Züge: alle Rechner im selben Augenblick (Uhrzeit minus Zuguhr)
clock() { grep "^ZUGUHR" "$O/$1.log" | tail -3 | head -1 | cut -d" " -f2; }
for who in Anna Ben; do
	check "Zug bei $who wie beim Server (Uhrzeit minus Zuguhr: $(clock $who), Server $(clock server))" \
		'[ -n "$(clock $who)" ] && awk -v a="$(clock $who)" -v b="$(clock server)" "BEGIN { d = a - b; exit !(d < 0.5 && d > -0.5) }"'
done
[ $fails = 0 ]

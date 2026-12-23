#!/bin/bash
# Inventar von Mongo Royale über das echte Netz: 1 Server und 2 Clients (Anna, Ben), die das Fenster
# mit echten Tasten und Klicks bedienen. Dauert eine bis zwei Minuten.
# Aufruf (im Projektordner): [GL=DATEI] tools/royale_inventar_lauf.sh AUSGABEORDNER [PORT]
#   GL: Umgebung für Software-Grafik (tools/software_grafik.sh). Dann hat Anna ein Fenster und legt
#       Bilder in den Ausgabeordner; geprüft wird dabei auch, ob die Maus gefangen ist.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
GODOT=${GODOT:-godot}
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; MAX=200; fails=0; S=res://tools/royale_inventar_test.tscn
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
# Anna und Ben sind keine Testbots, brauchen also ein Konto: lokaler Konto-Dienst im Testmodus (wie in
# highscore_lauf.sh), jeder legt sich dort mit --test-account eines an („Anna 123“). Ohne ihn fragten sie
# den echten Dienst nach einem Ticket und traten nie bei.
KPORT=$((PORT + 1000)); URL="http://127.0.0.1:$KPORT"
rm -f "$O/konten.db" "$O/konten.db"-*
MONGO_KONTEN_DB="$O/konten.db" timeout -k 5 $((MAX + 60)) "$(dirname "${BASH_SOURCE[0]}")/konten_dev.sh" "$KPORT" \
	> "$O/konten.log" 2>&1 &
konten=$!
lauf_konten_bereit "$O/konten.log" $!
"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . $S -- --server --port "$PORT" --rounds 1 --quick --minigame battle_royale --mode solo \
	--accounts-url "$URL" --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
client() { echo "--no-intro --join --port $PORT --name $1 --test-account $1 --accounts-url $URL --auto-ready --auto-start 2 --autoquit $MAX"; }
if [ -n "${GL:-}" ]; then
	( . "$GL"; exec "${LAUF_GODOT[@]}" --path . --audio-driver Dummy --resolution 1280x720 $S -- $(client Anna) --bilder "$O" ) > "$O/Anna.log" 2>&1 & pids+=($!)
	sleep 5
else
	"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . $S -- $(client Anna) > "$O/Anna.log" 2>&1 & pids+=($!)
fi
"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . $S -- $(client Ben) > "$O/Ben.log" 2>&1 & pids+=($!)
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 4
kill "${pids[@]}" 2>/dev/null
wait "${pids[@]}" 2>/dev/null
kill $(lauf_baum "$konten") 2>/dev/null # Konto-Dienst (timeout, uv, uvicorn)
wait 2>/dev/null
# Letzter Stand, bevor das Inventar beim Ausscheiden auf den Boden fällt
last() { grep "^STAND $2 " "$O/$1.log" | grep -v '"-", "-", "-", "-", "-"' | tail -1 | cut -d" " -f3-; }
grep -hE "^(ok|FEHLER) " "$O/Anna.log" "$O/Ben.log"
check "kein Fehler bei Anna und Ben" '! grep -q "^FEHLER " "$O/Anna.log" "$O/Ben.log"'
check "alle Prüfungen gelaufen" '[ "$(grep -c "^ok " "$O/Anna.log")" = 10 ] && [ "$(grep -c "^ok " "$O/Ben.log")" = 4 ]'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O/server.log" "$O/Anna.log" "$O/Ben.log"'
for who in Anna Ben; do
	check "Server und $who haben am Ende dasselbe Inventar" '[ -n "$(last $who eigen)" ] && [ "$(last server $who)" = "$(last $who eigen)" ]'
done
check "Ben sieht in Annas Hand: Gewehr, nichts, Sniper" '[[ "$(grep "^SIEHT Anna" "$O/Ben.log" | cut -d" " -f3 | tr "\n" " ")" == *"rifle nichts sniper "* ]]'
[ $fails = 0 ]

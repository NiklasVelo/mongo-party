#!/bin/bash
# „U-Boot im Dunkeln“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Partie
# (zweieinhalb Minuten). Alle Rechner müssen gleich viele Pings, Torpedos, Treffer und versenkte Boote
# und denselben Endstand sehen. Dazu muss überhaupt gepingt, geschossen und getroffen werden.
# Dauert gut drei Minuten.
# Aufruf (im Projektordner): tools/uboot_sonar_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; MAX=260; fails=0
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/uboot_sonar_netz_test.tscn -- --server --port "$PORT" --rounds 1 --quick \
	--minigame uboot_sonar --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/uboot_sonar_netz_test.tscn -- --no-intro --join --port "$PORT" --name "Bot$i" \
		--bot --auto-ready --auto-start "$BOTS" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.4
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "$BOTS Spieler im Ergebnis" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
python3 -I - "$O" "$BOTS" <<'P' || fails=$((fails + 1))
import glob, os, sys
folder, bots_count, bad = sys.argv[1], int(sys.argv[2]), 0
def lines(name, word):
    return [l.split() for l in open(f"{folder}/{name}.log", errors="replace") if l.split()[:1] == [word]]
def check(what, ok):
    global bad
    print(("ok      " if ok else "FEHLER  ") + what)
    bad += not ok
bots = sorted(os.path.basename(f)[:-4] for f in glob.glob(folder + "/bot*.log"))
everyone = bots + ["server"]
check(f"{len(bots)} Bots gestartet", len(bots) == bots_count)
boats = {n: [w[1:] for w in lines(n, "BOOTE")] for n in everyone}
check("überall dieselben Boote und Felsen", all(len(b) == 1 for b in boats.values()) and len({tuple(b[0]) for b in boats.values()}) == 1)
ends = {n: lines(n, "ENDE") for n in everyone}
check("jeder Rechner sieht das Ende", all(len(e) == 1 for e in ends.values()))
check("überall derselbe Endstand", len({tuple(e[0][1:]) for e in ends.values() if e}) == 1)
for key, name in (("PING", "Pings"), ("TORPEDO", "Torpedos"), ("TREFFER", "Treffer"), ("VERSENKT", "versenkte Boote")):
    counts = {n: len(lines(n, key)) for n in everyone}
    check(f"{name} überall gleich oft ({sorted(set(counts.values()))})", len(set(counts.values())) == 1)
    check(f"{name}: mindestens einmal", max(counts.values()) > 0)
sys.exit(bad > 0)
P
[ $fails = 0 ]

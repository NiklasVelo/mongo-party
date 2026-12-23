#!/bin/bash
# „Kaiju-Alarm“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Partie.
# Alle Rechner müssen dasselbe Monster, gleich viele Schüsse, Treffer, Strahl-Ladungen, Monster-Angriffe, eingestürzte
# Häuser und Einheitswechsel und denselben Ausgang sehen. Dauert bis zu fünf Minuten.
# Aufruf (im Projektordner): tools/kaiju_alarm_lauf.sh AUSGABEORDNER [PORT [BOTS [STÄRKE]]]
#   STÄRKE: leicht, mittel (Standard) oder schwer (--bot-staerke)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-6}; LEVEL=${4:-mittel}; MAX=300; fails=0
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . res://tools/kaiju_alarm_netz_test.tscn -- --server --port "$PORT" \
	--rounds 1 --quick --minigame kaiju_alarm --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . res://tools/kaiju_alarm_netz_test.tscn -- --no-intro --join \
		--port "$PORT" --name "Bot$i" --bot --bot-staerke "$LEVEL" --auto-ready --auto-start "$BOTS" --autoquit $MAX \
		> "$O/bot$i.log" 2>&1 & pids+=($!)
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
monsters = {n: [tuple(w[1:]) for w in lines(n, "MONSTER")] for n in everyone}
check(f"überall dasselbe Monster und dieselbe Stadt ({monsters['server']})",
      len({tuple(m) for m in monsters.values()}) == 1 and len(monsters["server"]) == 1)
ends = {n: lines(n, "ENDE") for n in everyone}
check("jeder Rechner sieht das Ende", all(len(e) == 1 for e in ends.values()))
check(f"überall derselbe Ausgang ({ends['server'][0][1:] if ends['server'] else '-'})",
      len({tuple(e[0][1:]) for e in ends.values() if e}) == 1)
for key, name in (("SCHUSS", "Schüsse"), ("TREFFER", "Treffer"), ("LADUNG", "Ladungen des Strahls"), ("ANGRIFF", "Angriffe des Monsters"),
                  ("HAUS", "eingestürzte Häuser"), ("EINHEIT", "Einheitswechsel")):
    counts = {n: len(lines(n, key)) for n in everyone}
    check(f"{name} überall gleich oft ({sorted(set(counts.values()))})", len(set(counts.values())) == 1)
    check(f"{name}: mindestens einmal", max(counts.values()) > 0)
kinds = {w[2] for w in lines("server", "EINSTIEG")}
print("        Einheiten benutzt: " + ", ".join({"1": "Panzer", "2": "Jet", "3": "Mecha", "4": "erwischt"}[k] for k in sorted(kinds)))
sys.exit(bad > 0)
P
[ $fails = 0 ]

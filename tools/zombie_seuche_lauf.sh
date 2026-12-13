#!/bin/bash
# „Zombie-Seuche“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Runde.
# Alle Rechner müssen denselben Patienten null haben, dieselben Ansteckungen sehen, dieselben
# Schläger (aufgetaucht, aufgehoben, geschwungen, getroffen, zerbrochen) und Stufen erleben und das
# gleiche Ende. Dauert bis zu vier Minuten.
# Aufruf (im Projektordner): tools/zombie_seuche_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-7994}; BOTS=${3:-6}; MAX=240; fails=0
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
$GODOT --headless --max-fps 60 --path . res://tools/zombie_seuche_netz_test.tscn -- --server --port "$PORT" --rounds 1 --quick \
	--minigame zombie_seuche --mode solo --records "$O/rekorde.json" --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
sleep 4
for i in $(seq 1 "$BOTS"); do
	$GODOT --headless --max-fps 60 --path . res://tools/zombie_seuche_netz_test.tscn -- --no-intro --join --port "$PORT" --name "Bot$i" \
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
import glob, os, re, sys
folder, bots_count, bad = sys.argv[1], int(sys.argv[2]), 0
def lines(name, word):
    return [l.split() for l in open(f"{folder}/{name}.log", errors="replace") if l.split()[:1] == [word]]
def check(what, ok):
    global bad
    print(("ok      " if ok else "FEHLER  ") + what)
    bad += not ok
bots = sorted(os.path.basename(f)[:-4] for f in glob.glob(folder + "/bot*.log"))
names = bots + ["server"]
check(f"{len(bots)} Bots gestartet", len(bots) == bots_count)
server = open(f"{folder}/server.log", errors="replace").read()
infected = re.findall(r"Zombie-Seuche: (\S+) angesteckt", server)
zero = {n: lines(n, "PATIENT") for n in names}
check("jeder Rechner kennt genau einen Patienten null", all(len(z) == 1 for z in zero.values()))
check("überall denselben", len({z[0][1] for z in zero.values() if z}) == 1)
ends = {n: lines(n, "ENDE") for n in names}
check("jeder Rechner sieht das Ende", all(len(e) == 1 for e in ends.values()))
check("überall dasselbe Ende", len({tuple(e[0][1:]) for e in ends.values() if e}) == 1)
seen = {n: sorted(w[1] for w in lines(n, "INFIZIERT")) for n in names}
check(f"{len(infected)} Ansteckungen, jeder Rechner sieht alle", all(len(s) == len(infected) for s in seen.values()))
check("überall dieselben Angesteckten", len({tuple(s) for s in seen.values()}) == 1)
check("mindestens eine Ansteckung", len(infected) > 0)
for key, name in (("ANGESTECKT", "Ansteckungen"), ("STUFE", "Stufen"), ("SCHLAEGER", "Schläger aufgetaucht"),
                  ("AUFGEHOBEN", "Schläger aufgehoben"), ("SCHLAG", "Schwünge"), ("TREFFER", "Treffer"),
                  ("ZERBROCHEN", "zerbrochene Schläger")):
    counts = {n: len(lines(n, key)) for n in names}
    check(f"{name} überall gleich oft ({sorted(set(counts.values()))})", len(set(counts.values())) == 1)
sys.exit(bad > 0)
P
[ $fails = 0 ]

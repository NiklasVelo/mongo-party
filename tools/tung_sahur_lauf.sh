#!/bin/bash
# „Tung Tung Tung Sahur“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine
# Runde. Alle Rechner müssen denselben Jäger haben, jeden Weggeschlagenen wegfliegen sehen, dieselben
# Trommelschläge und Würfe erleben und das gleiche Ende. Dauert bis zu vier Minuten.
# Aufruf (im Projektordner): tools/tung_sahur_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-6}; MAX=240; fails=0
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/tung_sahur_netz_test.tscn -- --server --port "$PORT" --rounds 1 --quick \
	--minigame tung_sahur --mode solo --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/tung_sahur_netz_test.tscn -- --no-intro --join --port "$PORT" --name "Bot$i" \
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
check(f"{len(bots)} Bots gestartet", len(bots) == bots_count)
server = open(f"{folder}/server.log", errors="replace").read()
outs = re.findall(r"Tung Sahur: (\S+) ist raus", server)
hunters = {n: lines(n, "JAEGER") for n in bots + ["server"]}
check("jeder Rechner kennt genau einen Jäger", all(len(h) == 1 for h in hunters.values()))
check("überall derselben", len({h[0][1] for h in hunters.values() if h}) == 1)
ends = {n: lines(n, "ENDE") for n in bots + ["server"]}
check("jeder Rechner sieht das Ende", all(len(e) == 1 for e in ends.values()))
check("überall dasselbe Ende", len({tuple(e[0][1:]) for e in ends.values() if e}) == 1)
flights = {n: sorted(w[1] for w in lines(n, "FLUG")) for n in bots}
check(f"{len(outs)} Weggeschlagene, jeder Client sieht alle wegfliegen",
      all(len(f) == len(outs) for f in flights.values()))
check("alle Clients sehen dieselben Flüge", len({tuple(f) for f in flights.values()}) == 1)
drums = {n: len(lines(n, "TROMMEL")) for n in bots + ["server"]}
check(f"Trommel überall gleich oft ({sorted(set(drums.values()))})", len(set(drums.values())) == 1)
throws = {n: len(lines(n, "WURF")) for n in bots + ["server"]}
check(f"Wurf überall gleich oft ({sorted(set(throws.values()))})", len(set(throws.values())) == 1)
check("Jäger setzt beide Fähigkeiten ein", max(drums.values()) > 0 and max(throws.values()) > 0)
# Fallen, Boost, Zug und Endspurt: Kisten, Netze, Bärenfallen, Festsetzen, Boosts, Züge und ihre Treffer müssen überall gleich oft ankommen
for key, name in (("KISTE", "Kisten aufgehoben"), ("NETZ", "Netze geworfen"), ("FALLE", "Fallen ausgelegt"),
                  ("FESTGESETZT", "Jäger festgesetzt"), ("BOOST", "Boosts"), ("ZUG", "Züge"),
                  ("GESCHLEUDERT", "vom Zug geschleudert"), ("ENDSPURT", "Endspurt")):
    counts = {n: len(lines(n, key)) for n in bots + ["server"]}
    check(f"{name} überall gleich oft ({sorted(set(counts.values()))})", len(set(counts.values())) == 1)
    if key in ("KISTE", "BOOST"):
        check(f"{name}: mindestens einmal", max(counts.values()) > 0)
sys.exit(bad > 0)
P
[ $fails = 0 ]

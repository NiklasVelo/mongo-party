#!/bin/bash
# „Piratenschiffe“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Partie
# (zweieinhalb Minuten). Alle Rechner müssen dieselben Mannschaften und Rollen, gleich viele Schüsse,
# Treffer, versenkte Schiffe, Enterungen und Truhen und denselben Endstand sehen. Dazu muss überhaupt
# geschossen, getroffen und geentert werden (die Bots spielen alle Rollen). Dauert gut drei Minuten.
# Aufruf (im Projektordner): tools/piratenschiffe_lauf.sh AUSGABEORDNER [PORT [BOTS]]
#   BOTS: 4 (Standard, zwei Mannschaften zu zweit) oder z. B. 5 (das Spiel teilt selbst ein: 3 gegen 2)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-7996}; BOTS=${3:-4}; MAX=260; fails=0
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/piratenschiffe_netz_test.tscn -- --server --port "$PORT" --rounds 1 --quick \
	--minigame piratenschiffe --records "$O/rekorde.json" --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
sleep 4
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/piratenschiffe_netz_test.tscn -- --no-intro --join --port "$PORT" --name "Bot$i" \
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
ships = {n: [w[1:] for w in lines(n, "SCHIFFE")] for n in everyone}
check("überall dieselben Mannschaften und Rollen", all(len(s) == 1 for s in ships.values()) and len({tuple(s[0]) for s in ships.values()}) == 1)
ends = {n: lines(n, "ENDE") for n in everyone}
check("jeder Rechner sieht das Ende", all(len(e) == 1 for e in ends.values()))
check("überall derselbe Endstand", len({tuple(e[0][1:]) for e in ends.values() if e}) == 1)
check("es gibt Gold", any(int(g) > 0 for e in ends["server"] for g in e[1:]))
for key, name, needed in (("SCHUSS", "Schüsse", True), ("TREFFER", "Treffer", True), ("VERSENKT", "versenkte Schiffe", False),
        ("ENTERN", "Enterungen", True), ("KISTE", "Truhen", False)):
    counts = {n: len(lines(n, key)) for n in everyone}
    check(f"{name} überall gleich oft ({sorted(set(counts.values()))})", len(set(counts.values())) == 1)
    if needed:
        check(f"{name}: mindestens einmal", max(counts.values()) > 0)
sys.exit(bad > 0)
P
[ $fails = 0 ]

#!/bin/bash
# Sumo mit Schneebällen über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine
# Partie. Alle müssen dieselben Bälle an derselben Stelle zur selben Zeit sehen, und jeder Treffer,
# den der Server anerkennt, muss den Getroffenen wegstoßen. Dauert bis zu vier Minuten.
# Aufruf (im Projektordner): tools/sumo_schnee_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
GODOT=${GODOT:-godot}
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-6}; MAX=270; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/sumo_schnee_netz_test.tscn -- --server --port "$PORT" --rounds 1 --quick \
	--minigame sumo_ring --mutation schneebaelle --mode solo --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/sumo_schnee_netz_test.tscn -- --no-intro --join --port "$PORT" --name "Bot$i" \
		--bot --auto-ready --auto-start "$BOTS" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.4
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "$BOTS Spieler, mit Mutation" 'grep -q "Runde 1/1.*Mutation: Schneebälle" "$O/server.log" && [ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "aufgeräumt nach jedem Durchgang (alle Rechner)" '[ "$(grep -h ^ENDE "$O"/*.log | wc -l)" -ge "$((BOTS + 1))" ] && ! grep -h ^ENDE "$O"/*.log | grep -qv "übrig 0"'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
python3 -I - "$O" <<'P' || fails=$((fails + 1))
import glob, os, sys
folder, bad = sys.argv[1], 0
def lines(name, word):
    return [l.split() for l in open(f"{folder}/{name}.log", errors="replace") if l.startswith(word + " ")]
def balls(name): # (Durchgang, Nummer) -> (Ort und Größe, Zeit)
    return {(w[1], w[2]): (w[3], float(w[4])) for w in lines(name, "BALL")}
def check(what, ok):
    global bad
    print(("ok      " if ok else "FEHLER  ") + what)
    bad += not ok
server = balls("server")
bots = sorted(os.path.basename(f)[:-4] for f in glob.glob(folder + "/bot*.log"))
# Beim Abpfiff darf der letzte eben noch oder eben nicht mehr eingeschlagen sein
ends = {}
for (r, _), (_, t) in server.items():
    ends[r] = max(t, ends.get(r, 0))
missing, different, worst = 0, 0, 0.0
for bot in bots:
    seen = balls(bot)
    missing += sum(1 for k, (_, t) in server.items() if k not in seen and t < ends[k[0]] - 0.3)
    missing += sum(1 for k, (_, t) in seen.items() if k not in server and t < ends.get(k[0], 9e9) - 0.3)
    for k in seen.keys() & server.keys():
        different += seen[k][0] != server[k][0]
        worst = max(worst, abs(seen[k][1] - server[k][1]))
# Wie viele Bälle fallen, hängt von der Länge der Runde ab (Bots schubsen sich zufällig früh hinaus);
# der Test wirft selbst gezielte dazu, deshalb genügt eine Handvoll.
check(f"{len(server)} Bälle auf allen {len(bots) + 1} Rechnern ({missing} fehlen)", len(server) >= 4 and missing == 0)
check("überall an derselben Stelle und gleich groß", different == 0)
check(f"überall zur selben Zeit (größter Abstand {worst * 1000:.0f} ms)", worst < 0.15)
pushes = [(w[1], float(w[2])) for bot in bots for w in lines(bot, "STOSS")]
hits = [(w[1], float(w[2])) for w in lines("server", "TREFFER")]
# Wer im selben Augenblick ausscheidet, wird nicht mehr gestoßen: einer darf fehlen
lost = [h for h in hits if not any(i == h[0] and abs(t - h[1]) < 0.2 for i, t in pushes)]
check(f"{len(hits)} Treffer stoßen den Getroffenen weg ({len(lost)} ohne Stoß)", len(hits) > 0 and len(lost) <= 1)
sys.exit(bad > 0)
P
[ $fails = 0 ]

#!/bin/bash
# Kissenschlacht über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Runde.
# Alle müssen dieselben Kissen auf derselben Bahn fliegen und an derselben Stelle landen sehen, jeder
# Treffer, den der Server anerkennt, muss den Getroffenen wegstoßen, und Leute müssen vom Dach fallen.
# Dauert bis zu vier Minuten.
# Aufruf (im Projektordner): tools/kissenschlacht_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-6}; MAX=260; fails=0
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/kissenschlacht_netz_test.tscn -- --server --port "$PORT" --rounds 1 --quick \
	--minigame kissenschlacht --mode solo --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/kissenschlacht_netz_test.tscn -- --no-intro --join --port "$PORT" --name "Bot$i" \
		--bot --auto-ready --auto-start "$BOTS" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.4
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "$BOTS Spieler im Ergebnis" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "vom Dach gefallen: $(grep -c "ist raus" "$O/server.log")" '[ "$(grep -c "ist raus" "$O/server.log")" -ge 2 ]'
check "aufgeräumt nach jedem Durchgang (alle Rechner)" '[ "$(grep -h ^ENDE "$O"/*.log | wc -l)" -ge "$((BOTS + 1))" ] && ! grep -h ^ENDE "$O"/*.log | grep -qv "übrig 0"'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
python3 -I - "$O" <<'P' || fails=$((fails + 1))
import glob, os, sys
folder, bad = sys.argv[1], 0
def lines(name, word):
    return [l.split() for l in open(f"{folder}/{name}.log", errors="replace") if l.startswith(word + " ")]
def check(what, ok):
    global bad
    print(("ok      " if ok else "FEHLER  ") + what)
    bad += not ok
def pillows(name): # (Durchgang, Kennung) -> (Werfer, Bahn, Zeit)
    return {(w[1], w[2]): (w[3], w[4], float(w[5])) for w in lines(name, "KISSEN")}
server = pillows("server")
bots = sorted(os.path.basename(f)[:-4] for f in glob.glob(folder + "/bot*.log"))
# Kurz vor dem Ende eines Durchgangs geworfene kommen womöglich nicht mehr überall an
ends = {}
for (r, _), (_, _, t) in server.items():
    ends[r] = max(t, ends.get(r, 0))
# Den eigenen Wurf führt jeder Spieler schon ab dem Klick unter einer vorläufigen Kennung. Landet er,
# bevor der Server ihn bestätigt (Hindernis dicht vor dem Werfer, träge Verbindung), taucht er beim
# Werfer nie unter der Kennung des Servers auf. Beim Werfer zählt er deshalb nicht als fehlend.
ids = {}
for l in open(f"{folder}/server.log", errors="replace"):
    if "Spieler beigetreten: " in l:
        w = l.split("Spieler beigetreten: ")[1].split()
        ids[w[0]] = w[2].rstrip(")")
missing, different, worst = 0, 0, 0.0
for bot in bots:
    seen = pillows(bot)
    mine = ids.get("Bot" + bot[3:])
    missing += sum(1 for k, (who, _, t) in server.items() if k not in seen and who != mine and t < ends[k[0]] - 0.5)
    missing += sum(1 for k in seen if k not in server)
    for k in seen.keys() & server.keys():
        different += seen[k][:2] != server[k][:2]
        worst = max(worst, abs(seen[k][2] - server[k][2]))
check(f"{len(server)} Kissen auf allen {len(bots) + 1} Rechnern ({missing} fehlen)", len(server) >= 5 and missing == 0)
check("überall dieselbe Bahn", different == 0)
check(f"überall zur selben Zeit (größter Abstand {worst * 1000:.0f} ms)", worst < 0.3)
# Wo ein Kissen aufschlägt, rechnet jeder selbst aus: Es muss überall dieselbe Stelle sein
landed = {}
for name in ["server"] + bots:
    for w in lines(name, "LANDUNG"):
        landed.setdefault((w[1], w[2]), set()).add(w[3])
check(f"{len(landed)} Kissen landen überall an derselben Stelle", len(landed) > 0 and all(len(s) == 1 for s in landed.values()))
pushes = [(w[1], float(w[2])) for bot in bots for w in lines(bot, "STOSS")]
hits = [(w[1], float(w[2])) for w in lines("server", "TREFFER")]
lost = [h for h in hits if not any(i == h[0] and 0 <= t - h[1] < 0.5 for i, t in pushes)]
check(f"{len(hits)} Treffer stoßen den Getroffenen weg ({len(lost)} ohne Stoß)", len(hits) >= 3 and len(lost) <= 1)
pillow_hits = len(lines("server", "KISSENTREFFER"))
check(f"{pillow_hits} Treffer mit geworfenen Kissen", pillow_hits >= 1)
sys.exit(bad > 0)
P
[ $fails = 0 ]

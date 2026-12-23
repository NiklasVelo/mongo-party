#!/bin/bash
# Mongo-Mechs über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, bauen ihre Mechs und
# kämpfen. Alle Rechner müssen dieselben Mechs (aus denselben Teilen), dieselben Geschosse auf derselben
# Bahn, dieselben Ausgeschiedenen und denselben Endstand sehen; es muss getroffen und abgeschossen werden.
# Dauert bis zu vier Minuten.
# Aufruf (im Projektordner): tools/mongo_mechs_lauf.sh AUSGABEORDNER [PORT [BOTS [MODUS]]]
#   MODUS: solo (Standard) oder team
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-6}; MODE=${4:-solo}; MAX=240; fails=0
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/mongo_mechs_netz_test.tscn -- --server --port "$PORT" --rounds 1 --quick \
	--minigame mongo_mechs --mode "$MODE" --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/mongo_mechs_netz_test.tscn -- --no-intro --join --port "$PORT" --name "Bot$i" \
		--bot --auto-ready --auto-start "$BOTS" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.4
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "$BOTS Spieler im Ergebnis" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "nicht am Zeitlimit abgebrochen" '! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
check "aufgeräumt am Ende (alle Rechner)" '[ "$(grep -h "^ENDE" "$O"/*.log | wc -l)" -ge "$((BOTS + 1))" ] && ! grep -h "^ENDE" "$O"/*.log | grep -qv "geschosse 0"'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
python3 -I - "$O" "$BOTS" <<'P' || fails=$((fails + 1))
import glob, os, sys
folder, bots_count, bad = sys.argv[1], int(sys.argv[2]), 0
def lines(name, word):
    return [l.split() for l in open(f"{folder}/{name}.log", errors="replace") if l.startswith(word + " ")]
def check(what, ok):
    global bad
    print(("ok      " if ok else "FEHLER  ") + what)
    bad += not ok
bots = sorted(os.path.basename(f)[:-4] for f in glob.glob(folder + "/bot*.log"))
machines = ["server"] + bots
# Mechs: überall dieselben, alle aus den ausgelosten Teilen, nicht alle gleich
builds = {m: sorted(tuple(w[1:]) for w in lines(m, "BAU")) for m in machines}
check(f"{len(builds['server'])} Mechs auf allen {len(machines)} Rechnern gleich gebaut",
      len(builds["server"]) == bots_count and all(builds[m] == builds["server"] for m in machines))
parts = lines("server", "TEILE")
ok_parts = bool(parts) and all(b[1] in parts[0][1].split(",") and b[2] in parts[0][2].split(",") and b[3] in parts[0][3].split(",")
                               for b in builds["server"])
check("nur ausgeloste Teile verbaut", ok_parts)
check(f"{len(set(b[1:4] for b in builds['server']))} verschiedene Mechs", len(set(b[1:4] for b in builds["server"])) >= 2)
# Geschosse: jedes, das der Server anlegt, fliegt bei allen auf derselben Bahn (eigene dürfen fehlen, wenn
# sie schon vor der Bestätigung an einer Wand gelandet sind). Die Rechner sehen Geschosse nur einmal je Frame:
# Hinkt ein Spieler unter Last hinterher, bekommt er Abschuss und Treffer eines sehr kurzen Geschosses im selben
# Frame und sieht es nie. Das zählt nicht als fehlend, wenn das Geschoss beim Server kürzer lebte, als dieser
# Spieler gerade hinterherhinkte (gemessen am nächsten Geschoss, das er sah), plus zwei Frames.
ids = {}
for l in open(f"{folder}/server.log", errors="replace"):
    if "Spieler beigetreten: " in l:
        w = l.split("Spieler beigetreten: ")[1].split()
        ids[w[0]] = w[2].rstrip(")")
server = {w[1]: (w[2], w[3], float(w[4])) for w in lines("server", "GESCHOSS")}
last = max((t for _, _, t in server.values()), default=0)
gone = {w[1]: float(w[2]) for w in lines("server", "WEG")}
def unseeable(k, seen):
    if k not in gone:
        return False
    t = server[k][2]
    lags = [s[2] - server[j][2] for j, s in seen.items() if j in server and t <= server[j][2] <= t + 1.0]
    return bool(lags) and gone[k] - t < min(lags) + 0.034
excused = 0
missing, different, worst = 0, 0, 0.0
for bot in bots:
    seen = {w[1]: (w[2], w[3], float(w[4])) for w in lines(bot, "GESCHOSS")}
    mine = ids.get("Bot" + bot[3:])
    lost = [k for k, (who, _, t) in server.items() if k not in seen and who != mine and t < last - 0.5]
    excused += sum(1 for k in lost if unseeable(k, seen))
    missing += sum(1 for k in lost if not unseeable(k, seen))
    missing += sum(1 for k in seen if k not in server)
    for k in seen.keys() & server.keys():
        different += seen[k][:2] != server[k][:2]
        worst = max(worst, abs(seen[k][2] - server[k][2]))
check(f"{len(server)} Geschosse auf allen Rechnern ({missing} fehlen, {excused} zu kurz für einen Frame)", len(server) >= 20 and missing <= len(server) // 100)
check("überall dieselbe Bahn", different == 0)
check(f"überall zur selben Zeit (größter Abstand {worst * 1000:.0f} ms)", worst < 0.3)
hits = lines("server", "TREFFER")
check(f"{len(hits)} Treffer", len(hits) >= 5)
outs = {m: sorted(w[1] for w in lines(m, "RAUS")) for m in machines}
check(f"{len(outs['server'])} Mechs abgeschossen, überall dieselben", len(outs["server"]) >= 1
      and all(outs[m] == outs["server"] for m in machines))
scores = {m: sorted(tuple(w[1:]) for w in lines(m, "PUNKTE")) for m in machines}
check("überall derselbe Endstand", len(scores["server"]) == bots_count and all(scores[m] == scores["server"] for m in machines))
far = 0
end_hp = {w[1]: float(w[2]) for w in lines("server", "LP_ENDE")}
for bot in bots:
    for w in lines(bot, "LP_ENDE"):
        far += abs(float(w[2]) - end_hp.get(w[1], -99)) > 2.0
check("überall dieselben Lebenspunkte am Ende", far == 0 and len(end_hp) == bots_count)
sys.exit(bad > 0)
P
[ $fails = 0 ]

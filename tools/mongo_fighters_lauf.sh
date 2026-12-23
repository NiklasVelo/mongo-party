#!/bin/bash
# „Mongo Fighters“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen ein ganzes
# Turnier. Alle Rechner müssen dieselben Paarungen und Freilose haben, dieselben Helden sehen, jeden
# Kampf gleich ausgehen sehen (Sieger, Leben) und gleich viele Treffer, Blocks und Geschosse erleben.
# Dazu: Freilos genau bei ungerader Zahl, so viele Runden wie nötig, Platzierung nach Ausscheiden.
# Dauert je nach Zahl der Bots bis zu fünf Minuten.
# Aufruf (im Projektordner): tools/mongo_fighters_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-5}; MAX=330; fails=0
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . res://tools/mongo_fighters_netz_test.tscn -- --server --port "$PORT" \
	--rounds 1 --quick --minigame mongo_fighters --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . res://tools/mongo_fighters_netz_test.tscn -- --no-intro --join \
		--port "$PORT" --name "Bot$i" --bot --auto-ready --auto-start "$BOTS" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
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
everyone = bots + ["server"]
check(f"{len(bots)} Bots gestartet", len(bots) == bots_count)
rounds = {n: [l[1:] for l in lines(n, "RUNDE")] for n in everyone}
need, count = 0, bots_count
while count > 1:
    count, need = (count + 1) // 2, need + 1
check(f"Server spielt {need} Turnierrunden ({len(rounds['server'])})", len(rounds["server"]) == need)
check("alle Rechner sehen dieselben Paarungen und Freilose", all(r == rounds["server"] for r in rounds.values()))
alive = bots_count
for r in rounds["server"]:
    pairs = r[1].split(",")
    bye = r[3]
    names = [n for p in pairs for n in p.split("-")] + ([bye] if bye != "-" else [])
    check(f"Runde {r[0]}: {alive} dabei, Freilos {'ja' if bye != '-' else 'nein'}",
          len(names) == alive == len(set(names)) and (bye != "-") == (alive % 2 == 1))
    alive = (alive + 1) // 2
heroes = {n: [l[1:] for l in lines(n, "HELDEN")] for n in everyone}
check("alle Rechner sehen dieselben Helden", all(h == heroes["server"] for h in heroes.values()))
fights = {n: sorted(tuple(l[1:]) for l in lines(n, "KAMPF")) for n in everyone}
check(f"{len(fights['server'])} Kämpfe ({bots_count - 1} nötig), überall gleich ausgegangen",
      len(fights["server"]) == bots_count - 1 and all(f == fights["server"] for f in fights.values()))
check("jeder Kampf hat einen Sieger mit Leben übrig", all(int(f[4]) > 0 for f in fights["server"]))
counts = {n: lines(n, "ZAEHLER") for n in everyone}
check("jeder Rechner zählt am Ende", all(len(c) == 1 for c in counts.values()))
check(f"Treffer, Blocks, Geschosse, K.o. und Zeit überall gleich ({counts['server'][0][1:] if counts['server'] else '-'})",
      len({tuple(c[0]) for c in counts.values() if c}) == 1)
check("es wird getroffen", bool(counts["server"]) and int(counts["server"][0][1]) > 0)
if bots_count >= 3: # ab der zweiten Runde sitzt jemand auf der Bank
    tips = lines("server", "TIPPS")
    check(f"die Bank tippt ({tips[0][1] if tips else '-'})", bool(tips) and int(tips[0][1]) > 0)
ends = {n: lines(n, "ENDE") for n in everyone}
check("überall derselbe Turniersieger", len({tuple(e[0]) for e in ends.values() if e}) == 1 and all(ends.values()))
# Platzierung: Sieger vorn, dann nach Runde des Ausscheidens
server = open(f"{folder}/server.log", errors="replace").read()
result = re.search(r"Rundenergebnis: (.*)", server)
champion = ends["server"][0][1] if ends["server"] else "?"
check(f"Turniersieger {champion} ist Erster", bool(result) and result[1].startswith(f"1. {champion} "))
lost_in = {f[3]: int(f[0]) for f in fights["server"]}
places = dict((m[1], int(m[0])) for m in re.findall(r"(\d+)\. (Bot\d+)", result[1] if result else ""))
ordered = all(places.get(a, 0) < places.get(b, 0) for a in lost_in for b in lost_in if lost_in[a] > lost_in[b])
same = all(places.get(a) == places.get(b) for a in lost_in for b in lost_in if lost_in[a] == lost_in[b])
check("wer später ausscheidet, steht weiter vorn; gleiche Runde, gleicher Platz", ordered and same)
sys.exit(bad > 0)
P
[ $fails = 0 ]

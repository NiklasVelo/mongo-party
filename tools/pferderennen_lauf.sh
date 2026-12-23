#!/bin/bash
# Pferderennen über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Runde.
# Alle müssen dasselbe Rennen sehen (gleicher Sieger), die Auflösung muss bei allen ankommen und
# die Rangliste muss zu den Tipps passen. Dauert gut eine Minute.
# Aufruf (im Projektordner): tools/pferderennen_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; MAX=120; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame pferderennen --mode solo \
	--autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready \
		--auto-start "$BOTS" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.4
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "Runde mit $BOTS Spielern gespielt" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "Server hat aufgelöst" 'grep -q "Pferderennen: Sieger" "$O/server.log"'
winner() { grep -h "Pferderennen: Sieger" "$1" | sed 's/.*Sieger \(.*\), Tipps.*/\1/'; }
tips() { grep -h "Pferderennen: Sieger" "$1" | sed 's/.*Tipps //'; }
for i in $(seq 1 "$BOTS"); do
	check "Bot$i sieht denselben Sieger und dieselben Tipps wie der Server" \
		'[ -n "$(winner "$O/bot$i.log")" ] && [ "$(winner "$O/bot$i.log")" = "$(winner "$O/server.log")" ] && [ "$(tips "$O/bot$i.log")" = "$(tips "$O/server.log")" ]'
done
check "alle Bots haben getippt" '! tips "$O/server.log" | grep -q "=-1"'
# Wer auf den Sieger getippt hat, steht im Ergebnis auf Platz 1
python3 -I - "$O/server.log" <<'P' || fails=$((fails + 1))
import re, sys
text = open(sys.argv[1], errors="replace").read()
horse = re.search(r"Pferderennen: Sieger .*? \((\d)\), Tipps (.*)", text)
tips = dict(t.split("=") for t in horse[2].strip().split(", "))
winners = sorted(n for n, h in tips.items() if h == horse[1])
result = re.findall(r"Rundenergebnis[^\n]*", text)[-1]
places = {n: p for p, n in re.findall(r"(\d+)\. (Bot\d+)", result)}
ok = all((places.get(n) == "1") == (n in winners) or not winners or len(winners) == len(tips) for n in tips)
print(("ok      " if ok else "FEHLER  ") + "Platz 1 passt zu den Tipps (%s; %s)" % (winners, result.strip()))
sys.exit(0 if ok else 1)
P
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
[ $fails = 0 ]

#!/bin/bash
# Testlauf: nie (Lastmessung, kein Test)
# Testlauf-Zeit: 1500
# Lastmessung für private Runden und Konto-Dienst (docs/private-runden.md, „Wie viele Runden gehen?“): tools/runden_last.py
# und tools/konten_last.py nacheinander. Aufruf (im Projektordner): tools/last_lauf.sh AUSGABEORDNER [PORT]
# Umgebung: MINISPIELE, RUNDEN, BOTS, LEER wie die Schalter von runden_last.py.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}
lauf_port
export no_proxy=127.0.0.1
python3 tools/konten_last.py --port $((PORT + 1000)) 2>&1 | tee "$O/konten.txt"
python3 tools/runden_last.py --port "$PORT" ${MINISPIELE:+--minispiele "$MINISPIELE"} --runden "${RUNDEN:-1,2}" --bots "${BOTS:-12}" \
	--leer "${LEER:-10}" 2>&1 | tee "$O/runden.txt"
grep -q "je Sekunde" "$O/konten.txt" && grep -q "CPU" "$O/runden.txt"

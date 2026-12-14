#!/bin/bash
# Rohbilder für das Menü „Modi & Mutationen“: ein Host mit Fenster, dazu Bots ohne Fenster.
# (Host statt Server: Mit Software-Grafik ist der Client zu langsam und käme nicht mit.)
# Aufruf (im Projektordner): tools/modus_bild.sh AUSGABEORDNER PORT MINISPIEL BOTS HÖCHSTDAUER [KAMERA]
#   KAMERA (freiwillig): x,y,z,zx,zy,zz[,fov] – Standort und Blickziel, mehrere mit „/“.
#   EXTRA: weitere Argumente für den Host, z. B. EXTRA="--folge 0" (Kamera ab der 1. Figur).
#   GL: Datei mit den Umgebungsvariablen für Software-Grafik (docs/framework.md, „Bilder im Menü“).
# Ergebnis: hud_*.png (wie im Spiel), frei_*.png (ohne Anzeigen), kamera*_*.png
O=$(realpath -m "$1"); P="--port $2"; M=$3; N=$4; T=$5; K=${6:+--kamera=$6}
mkdir -p "$O"
( [ -n "$GL" ] && . "$GL"
  exec timeout -k 2 "$T" godot --path . --audio-driver Dummy --resolution 960x540 res://tools/modus_bild.tscn -- --no-intro --host $P --name Alex --bot --auto-ready --auto-start $((N+1)) --rounds 3 --quick --minigame "$M" --records "$O/rekorde.json" $EXTRA --bilder "$O" $K > "$O/host.log" 2>&1 ) &
HOST=$!
until grep -q "Phase\|Beigetreten\|ERROR" "$O/host.log" 2>/dev/null || ! kill -0 $HOST 2>/dev/null; do sleep 0.5; done
NAMES=(Mika Lena Tim Nora Finn Paula Olli Emma Ben Ida Max)
for i in $(seq 1 $N); do timeout "$T" godot --headless --path . --max-fps 20 res://tools/modus_bild.tscn -- --no-intro --join $P --name "${NAMES[i-1]}" --bot --auto-ready > "$O/bot$i.log" 2>&1 & BOTS="$BOTS $!"; sleep 0.2; done
wait $HOST
kill $BOTS 2>/dev/null
wait

#!/bin/bash
# Erzeugt die Geräusche der U-Bahn (Mongo Royale) aus den Szenen in tools/ubahn_klaenge/ mit Joshs Synthesizer Caduceus
# (Befehl „caduceus scene“, https://github.com/devjosh8/caduceus-synth) und legt sie als 16-Bit-Mono-WAV in assets/sounds ab.
#   tools/ubahn_klaenge.sh            CADUCEUS=Pfad, falls das Programm nicht im PATH liegt. Braucht ffmpeg.
# Die Zeiten passen zu br_metro_line.gd: Bremse steht nach 3,4 s, Einfahrt nach 7,5 s, Türen laufen 1,2 s nach Beginn des Warntons.
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
LIMIT="alimiter=limit=0.9:level=false"
for f in tools/ubahn_klaenge/*.toml; do
	"${CADUCEUS:-caduceus}" scene "$f" -o "$T/$(basename "$f" .toml).wav" --rate 44100 --bits 24
done
gain() { ffmpeg -hide_banner -i "$T/$1.wav" -af ebur128 -f null - 2>&1 | awk -v z="$2" '/^ +I:/ { g = z - $2 } END { printf "%.1f", g }'; }
save() { ffmpeg -v error -y "${@:2}" -ac 1 -ar 44100 -c:a pcm_s16le -map_metadata -1 -fflags +bitexact "assets/sounds/ubahn_$1.wav"; }
for name in bremse einfahrt tuer_auf; do
	save $name -i "$T/$name.wav" -af "volume=$(gain $name -19)dB,$LIMIT"
done
save gong -i "$T/gong.wav" -af "volume=$(gain gong -19)dB,$LIMIT"
# Warnton, dann schließen die Türen
save tuer_zu -i "$T/piepsen.wav" -i "$T/tuer_zu.wav" -filter_complex \
	"[0]volume=$(gain piepsen -22)dB[p];[1]volume=$(gain tuer_zu -19)dB,adelay=1200[t];[p][t]amix=inputs=2:normalize=0:duration=longest,$LIMIT"
# Schleife: dreimal hintereinander durch den Begrenzer, die mittlere behalten, sonst passt die Naht nicht
save fahrt -stream_loop 2 -i "$T/fahrt.wav" -af "volume=$(gain fahrt -19)dB,$LIMIT,atrim=start_sample=352800:end_sample=705600,asetpts=PTS-STARTPTS"

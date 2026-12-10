#!/usr/bin/env bash
# Ein Minispiel schnell anhören: lokaler Server, Bots ohne Fenster und ein Fenster zum
# Selberspielen. Fenster schließen beendet alles.
# Aufruf (im Projektordner): tools/sound_test.sh MINISPIEL_ID [ANZAHL_BOTS]
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
M="${1:?Aufruf: tools/sound_test.sh MINISPIEL_ID [ANZAHL_BOTS]}"
N="${2:-1}"
P="--port 7950"
pids=()
trap 'kill "${pids[@]}" 2>/dev/null' EXIT
godot --headless --path . -- --server $P --rounds 1 --quick --minigame "$M" >/dev/null 2>&1 & pids+=($!)
sleep 2
for i in $(seq 1 "$N"); do
	start=(); [ "$i" = 1 ] && start=(--auto-start "$((N + 1))")
	godot --headless --path . -- --no-intro --join $P --name "Bot$i" --bot --auto-ready "${start[@]}" >/dev/null 2>&1 & pids+=($!)
	sleep 0.3
done
godot --path . -- --no-intro --join $P --name Josh --auto-ready

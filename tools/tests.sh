#!/bin/bash
# Test-Suite von Mongo Party: findet alle Tests in tools/ selbst und lässt sie parallel laufen.
# Anleitung: docs/tests.md
#
# Aufruf (im Projektordner):
#   tools/tests.sh                Standardlauf (wenige Minuten): alle Szenen-, Skript- und Python-Tests
#   tools/tests.sh --lang         Standardlauf und dazu der lange Lauf (Netztests über das echte Netz,
#                                 alle Spielerzahlen im Zwölf-Test …; gut zehn Minuten)
#   tools/tests.sh --nur-lang     nur der lange Lauf
#   tools/tests.sh kart spieler   nur Tests, deren Name eines der Wörter enthält
# Schalter:
#   -j N          so viele Tests gleichzeitig (Standard: halb so viele wie Kerne, höchstens 8);
#                 Netztests (*_lauf.sh) danach, höchstens NETZ_JOBS gleichzeitig (Standard 3)
#   --aus ORDNER  Logs und Zusammenfassung (Standard: $TMPDIR/mongo_party_tests)
#   --liste       nur zeigen, welche Tests laufen würden
# Umgebung: GODOT = Godot-Programm (Standard: godot).
# Ende: 0 = alles grün, 1 = mindestens ein Test rot.
#
# Welche Datei ein Test ist (neue Tests landen ohne Zutun im Standardlauf):
#   tools/*_test.tscn             Szenen-Test   godot --headless --path . res://tools/x_test.tscn
#   tools/*_test.gd ohne .tscn    Skript-Test   godot --headless --path . --script tools/x_test.gd
#   tools/*_pruefen.py, *_test.py Python        python3 tools/x.py
#   tools/*_lauf.sh               Netztest      tools/x_lauf.sh AUSGABE auto [ARGUMENTE]  (immer lang)
# Rot ist ein Test bei Ergebnis ≠ 0, bei Zeitüberschreitung und bei „SCRIPT ERROR“ im Log.
# Ports: Jedes Lauf-Skript sucht und reserviert sich selbst einen freien (tools/lauf_lib.sh), mehrere
# Suiten auf einem Rechner stören sich also nicht. „PORTFEHLER“ = auch nach mehreren Versuchen kein Port.
# Steuerzeilen im Kopf einer Testdatei (in der .gd bzw. im Skript; „##“ oder „#“ davor):
#   Testlauf: lang                nur im langen Lauf
#   Testlauf: nie                 kein eigener Test (z. B. nur ein Rechner eines *_lauf.sh)
#   Testlauf-Zeit: 600            Zeitlimit in Sekunden (Standard 300)
#   Testlauf-Argumente: 4         zusätzliche Argumente (Szenen: nach „--“, Lauf-Skripte: nach PORT)
#   Testlauf-Standard: --schnell  Argumente nur im Standardlauf (im langen Lauf läuft der Test dann
#                                 noch einmal ohne sie, also vollständig)
#   Testlauf-Teile: 4             Szene in 4 Teilen parallel (bekommt „-- --teil K/4“)
# *_netz_test.tscn sind immer Rechner eines Lauf-Skripts und zählen nicht als eigener Test.
set -u
cd "$(dirname "$0")/.." || exit 2
GODOT=${GODOT:-godot}
cores=$(nproc 2>/dev/null || echo 4)
JOBS=$(( cores / 2 )); [ "$JOBS" -gt 8 ] && JOBS=8; [ "$JOBS" -lt 1 ] && JOBS=1
OUT=${TMPDIR:-/tmp}/mongo_party_tests
STANDARD=1; LONG=0; LIST=0; FILTER=()
while [ $# -gt 0 ]; do
	case $1 in
		--lang) LONG=1;;
		--nur-lang) LONG=1; STANDARD=0;;
		-j) JOBS=$2; shift;;
		-j*) JOBS=${1#-j};;
		--aus) OUT=$2; shift;;
		--liste) LIST=1;;
		-h|--help) sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0;;
		-*) echo "Unbekannter Schalter: $1" >&2; exit 2;;
		*) FILTER+=("$1");;
	esac
	shift
done

# Wert einer Steuerzeile „Testlauf-X: wert“ aus den ersten 40 Zeilen einer Datei
marker() { sed -n '1,40p' "$2" 2>/dev/null | sed -n "s/^#\{1,2\} *$1: *//p" | head -1; }
# Nur das erste Wort (lang, nie, Zahl); dahinter darf eine Begründung stehen
word() { local v; v=$(marker "$@"); echo "${v%% *}"; }

# Testliste: Zeilen „art|name|zeit|befehl…“ (befehl mit \x1f getrennt, AUS wird später ersetzt)
TESTS=()
add() { # add ART NAME ZEIT ARG…
	local kind=$1 name=$2 time=$3; shift 3
	if [ ${#FILTER[@]} -gt 0 ]; then
		local hit=0 w; for w in "${FILTER[@]}"; do [[ $name == *"$w"* ]] && hit=1; done
		[ $hit = 1 ] || return 0
	fi
	local IFS=$'\x1f'; TESTS+=("$kind|$name|$time|$*")
}
# Ob ein Test mit Markierung LAUF (standard/lang/nie) in diesem Lauf vorkommt
wanted() { [ "$1" = standard ] && [ $STANDARD = 1 ] || { [ "$1" = lang ] && [ $LONG = 1 ]; }; }

for f in tools/*_test.tscn; do
	n=$(basename "$f" .tscn); gd=${f%.tscn}.gd
	[[ $n == *_netz_test ]] && continue
	run=$(word Testlauf "$gd"); run=${run:-standard}
	grep -q netz_selbstlauf "$gd" 2>/dev/null && run=nie # läuft über sein *_lauf.sh (lang)
	[ "$run" = nie ] && continue
	time=$(word Testlauf-Zeit "$gd"); time=${time:-300}
	args=$(marker Testlauf-Argumente "$gd"); quick=$(marker Testlauf-Standard "$gd")
	parts=$(word Testlauf-Teile "$gd"); parts=${parts:-1}
	variants=()
	if [ -n "$quick" ] && [ "$run" = standard ]; then
		wanted standard && variants+=("standard|$args $quick")
		wanted lang && variants+=("lang|$args")
	else
		wanted "$run" && variants+=("$run|$args")
	fi
	for v in "${variants[@]}"; do
		kind=${v%%|*}; a=${v#*|}; suffix=""; [ ${#variants[@]} -gt 1 ] && [ "$kind" = lang ] && suffix="_voll"
		for k in $(seq 1 "$parts"); do
			teil=""; ps=""; [ "$parts" -gt 1 ] && { teil="--teil $k/$parts"; ps="_$k"; }
			extra="$a $teil"; extra=$(echo $extra)
			if [ -n "$extra" ]; then
				# shellcheck disable=SC2086
				add "$kind" "szene_$n$suffix$ps" "$time" "$GODOT" --headless --path . "res://tools/$n.tscn" -- $extra
			else
				add "$kind" "szene_$n$suffix$ps" "$time" "$GODOT" --headless --path . "res://tools/$n.tscn"
			fi
		done
	done
done
for f in tools/*_test.gd; do
	[ -f "${f%.gd}.tscn" ] && continue
	n=$(basename "$f" .gd); run=$(word Testlauf "$f"); run=${run:-standard}
	wanted "$run" || continue
	time=$(word Testlauf-Zeit "$f"); add "$run" "skript_$n" "${time:-300}" "$GODOT" --headless --path . --script "$f"
done
for f in tools/*_pruefen.py tools/*_test.py; do
	[ -f "$f" ] || continue
	n=$(basename "$f" .py); run=$(word Testlauf "$f"); run=${run:-standard}
	wanted "$run" || continue
	time=$(word Testlauf-Zeit "$f"); add "$run" "py_$n" "${time:-300}" python3 "$f"
done
# Patchnotes: ohne Argument prüft das Skript nur unveröffentlichte Versionen; die neueste Datei
# deshalb immer ausdrücklich (dev hinkt den Tags oft hinterher)
newest=$(ls docs/patchnotes/*.md 2>/dev/null | grep -E '/[0-9]+\.[0-9]+\.[0-9]+\.md$' | sort -V | tail -1)
[ -n "$newest" ] && wanted standard && add standard "py_patchnotes_pruefen_$(basename "$newest" .md)" 60 \
	python3 tools/patchnotes_pruefen.py "$newest"
for f in tools/*_lauf.sh; do
	n=$(basename "$f" _lauf.sh); run=$(word Testlauf "$f"); run=${run:-lang}
	wanted "$run" || continue
	time=$(word Testlauf-Zeit "$f"); args=$(marker Testlauf-Argumente "$f")
	# shellcheck disable=SC2086
	add "$run" "lauf_$n" "${time:-330}" bash "$f" @AUS@ auto $args
done

if [ ${#TESTS[@]} = 0 ]; then echo "Keine Tests gefunden."; exit 1; fi
if [ $LIST = 1 ]; then
	for t in "${TESTS[@]}"; do IFS='|' read -r kind name time cmd <<< "$t"; printf '%-8s %-44s %4ss  %s\n' \
		"$kind" "$name" "$time" "${cmd//$'\x1f'/ }"; done
	exit 0
fi

mkdir -p "$OUT"; OUT=$(realpath "$OUT")
# Dauer des letzten Laufs: Lange Tests zuerst starten, dann ist das Ende nicht ein einzelner Nachzügler
TIMES=$OUT/zeiten.txt; touch "$TIMES"
find "$OUT" -mindepth 1 -maxdepth 1 ! -name zeiten.txt -exec rm -rf {} +
mkdir -p "$OUT/logs" "$OUT/ergebnis"
order=()
for t in "${TESTS[@]}"; do
	IFS='|' read -r kind name time cmd <<< "$t"
	last=$(awk -v n="$name" '$1 == n {print $2}' "$TIMES"); [ -z "$last" ] && last=$(( time / 10 ))
	[ "$kind" = lang ] && last=$(( last + 100000 )) # lange Tests kommen nach dem Standardlauf
	order+=("$(printf '%07d' $(( 9999999 - last )))|$t")
done
mapfile -t order < <(printf '%s\n' "${order[@]}" | sort)

echo "Mongo Party Tests: ${#order[@]} Tests, $JOBS gleichzeitig, Logs in $OUT/logs"
# Einmal importieren (neue class_name, Ressourcen), sonst stolpern die ersten Tests parallel darüber
"$GODOT" --headless --path . --import > "$OUT/logs/import.log" 2>&1
T0=$(date +%s)

run_test() { # run_test NAME ZEIT BEFEHL…
	local name=$1 time=$2; shift 2
	local log=$OUT/logs/$name.log args=() a
	for a in "$@"; do a=${a//@AUS@/$OUT/aus/$name}; args+=("$a"); done
	[[ " $* " == *@AUS@* ]] && mkdir -p "$OUT/aus/$name"
	local t0 rc errors result note=""
	t0=$(date +%s)
	timeout -k 10 "$time" "${args[@]}" > "$log" 2>&1 < /dev/null; rc=$?
	errors=$(grep -c "SCRIPT ERROR" "$log")
	if [ $rc = 124 ] || [ $rc = 137 ]; then result="ZEIT"
	elif [ $rc = 75 ] && grep -q "^PORTFEHLER: " "$log"; then result="PORTFEHLER"
	elif [ $rc != 0 ]; then result="ROT($rc)"
	elif [ "$errors" != 0 ]; then result="ROT(${errors}xSCRIPT_ERROR)"
	else result="ok"; fi
	echo "$result $name $(( $(date +%s) - t0 ))" > "$OUT/ergebnis/$name"
	grep -q "^PORTFEHLER: " "$log" && note="  (Port war belegt, siehe Log)"
	printf '%-26s %-44s %4ss%s\n' "$result" "$name" "$(( $(date +%s) - t0 ))" "$note"
}

# Erst alles ohne Netz (JOBS gleichzeitig), dann die langen Netztests: Die starten je bis zu 13 Godot-Prozesse
# und vertragen Gedränge schlecht, deshalb höchstens NETZ_JOBS gleichzeitig.
NET_JOBS=${NETZ_JOBS:-3}
for phase in ohne_netz netz; do
	limit=$JOBS; [ $phase = netz ] && limit=$NET_JOBS
	running=0
	for entry in "${order[@]}"; do
		IFS='|' read -r _ kind name time cmd <<< "$entry"
		if [[ $name == lauf_* ]] && [ "$kind" = lang ]; then [ $phase = netz ] || continue; else [ $phase = ohne_netz ] || continue; fi
		IFS=$'\x1f' read -r -a argv <<< "$cmd"
		if [ $running -ge "$limit" ]; then wait -n; running=$((running - 1)); fi
		run_test "$name" "$time" "${argv[@]}" &
		running=$((running + 1))
	done
	wait
done

total=$(( $(date +%s) - T0 ))
cat "$OUT"/ergebnis/* | sort -k1,1 -k2 > "$OUT/ergebnis.txt"
# Zeiten für die Reihenfolge beim nächsten Mal
{ awk '{print $2, $3}' "$OUT/ergebnis.txt"; cat "$TIMES"; } | awk '!seen[$1]++' > "$TIMES.neu" && mv "$TIMES.neu" "$TIMES"
red=$(grep -vc '^ok ' "$OUT/ergebnis.txt")
echo
echo "Langsamste Tests:"; sort -k3 -n -r "$OUT/ergebnis.txt" | head -5 | awk '{printf "  %-44s %4ss\n", $2, $3}'
if [ "$red" = 0 ]; then
	echo "ALLE GRÜN: ${#order[@]} Tests in ${total}s"
	exit 0
fi
echo "ROT: $red von ${#order[@]} Tests (Logs in $OUT/logs):"
grep -v '^ok ' "$OUT/ergebnis.txt" | awk '{print "  " $1, $2}'
echo "Gesamtzeit ${total}s"
exit 1

#!/bin/bash
# Feste Spieler-IDs über das echte Netz prüfen: ein Server und mehrere Clients ohne Fenster, jeder
# mit eigenem Datenordner. Anmeldung, Betrugsversuche, Übernahme, Zählen, Neustart, Umstellen.
# Dauert gut zwei Minuten. Aufruf (im Projektordner): tools/spieler_lauf.sh AUSGABEORDNER [PORT]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-7980}; FILE="$O/spieler.json"; fails=0
rm -rf "$O/daten" "$FILE" "$FILE".* "$O"/*.log "$O"/trick.*
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
as() { # NAME, dann Godot-Argumente: eigener Datenordner, also eigener Rechner
	XDG_DATA_HOME="$O/daten/$1" timeout -k 10 150 godot --headless --path . "${@:2}"
}
folder() { echo "$O/daten/$1/godot/app_userdata/Mongo Party"; }
server() { # LAUF SEKUNDEN
	as Server -- --server --port "$PORT" --rounds 1 --quick --minigame tasten_duell --mutation aus --mode solo \
		--profiles "$FILE" --records "$O/rekorde.json" --autoquit "$2" > "$O/server$1.log" 2>&1 &
	sleep 4
}
join() { # LAUF NAME SEKUNDEN weitere Argumente
	as "$2" -- --no-intro --join --port "$PORT" --name "$2" --autoquit "$3" "${@:4}" > "$O/$2$1.log" 2>&1 &
}
trick() { # TRICK
	as "Trick_$1" res://tools/spieler_client.tscn -- --port "$PORT" --trick "$1" --data "$O/trick" > "$O/trick_$1.log" 2>&1
}
admin() { as Server -- --profiles "$FILE" --admin "$@" 2>&1; }
# Wert aus spieler.json: value NAME AUSDRUCK (p = Eintrag, d = ganze Datei)
value() { python3 -c 'import json,sys
d=json.load(open(sys.argv[1])); p=next((dict(v,uid=k) for k,v in d["players"].items() if v["name"]==sys.argv[2]),None)
print(eval(sys.argv[3]))' "$FILE" "$1" "$2" 2>&1; }
uid() { value "$1" 'p["uid"]'; }
old_save() { # NAME RUNDEN STÜCK
	mkdir -p "$(folder "$1")"
	echo '{"version":1,"counts":{"rounds":'"$2"',"wins":4,"points":90},"minigame_wins":{"showdown":1},"unlocked":["'"$3"'"],"equipped":{"hair":"'"$3"'"}}' > "$(folder "$1")/kosmetik.json"
}

# --- 1: Partie mit Anna und Ben (mit ID), einem Gast und Dora, die alten Fortschritt mitbringt
old_save Dora 25 zylinder
# Wer zuerst da ist, ist Spielleiter und startet, deshalb --auto-start bei allen
START="--auto-ready --auto-start 4"
server 1 60
join 1 Anna 55 --bot --with-uid $START
join 1 Ben 55 --bot --with-uid $START
join 1 Gast 55 --bot $START
join 1 Dora 55 $START
wait
check "Partie gespielt" 'grep -q "Endstand" "$O/server1.log"'
check "drei Spieler gespeichert, der Gast nicht" '[ "$(value x "sorted(v[\"name\"] for v in d[\"players\"].values())")" = "['\''Anna'\'', '\''Ben'\'', '\''Dora'\'']" ]'
# Je nach Tempo des Rechners fängt noch eine zweite Partie an
check "Server zählt Runde und Partie" '[ "$(value Anna "p[\"cosmetics\"][\"counts\"][\"rounds\"] > 0 < p[\"cosmetics\"][\"counts\"][\"matches\"]")" = True ]'
ROUNDS=$(value Dora 'p["cosmetics"]["counts"]["rounds"]')
check "Doras Fortschritt übernommen und weitergezählt ($ROUNDS Runden)" '[ "$ROUNDS" -gt 25 ] && [ "$(value Dora "\"zylinder\" in p[\"cosmetics\"][\"unlocked\"], p[\"cosmetics\"][\"equipped\"][\"hair\"]")" = "(True, '\''zylinder'\'')" ]'
check "Doras alte Datei ist unverändert" 'grep -q "\"rounds\":25" "$(folder Dora)/kosmetik.json"'
check "der Client zeigt den Stand des Servers" 'grep -q "\"rounds\": *$ROUNDS[,.]" "$(folder Dora)/kosmetik_server.json"'
check "privater Schlüssel nur auf dem eigenen Rechner" '[ -s "$(folder Anna)/spieler_schluessel.pem" ] && ! grep -rql "PRIVATE KEY" "$O"/*.log "$FILE" && [ ! -e "$(folder Server)/spieler_schluessel.pem" ]'
check "die UID geht nicht an Mitspieler" '! grep -q "$(uid Anna)" "$O"/Ben1.log "$O"/Dora1.log "$O"/Gast1.log'
DORA=$(uid Dora); ANNA=$(uid Anna)

# --- 2: Neustart des Servers, Betrugsversuche, zweites Fenster, gesperrtes Stück
# Ein Stück, das man in den kurzen Partien aus Lauf 1 nicht erspielen kann (8 verschiedene Minispiele gewinnen)
old_save Dora 99 ufo
echo '{"version":1,"unlocked":["ufo"],"equipped":{"hair":"ufo"},"equipped_changed":true}' > "$(folder Anna)/kosmetik_server.json"
server 2 45
join 2 Dora 12
sleep 1
join 2 Anna 12 --unlock-all
join 2b Dora 10
sleep 6
check "Dora trägt nach dem Neustart noch ihren Hut" '[ "$(value Dora "p[\"cosmetics\"][\"equipped\"]")" = "{'\''hair'\'': '\''zylinder'\''}" ]'
check "zweites Fenster mit derselben UID darf mitspielen" 'grep -q "Dora 2" "$O/server2.log"'
wait -n; sleep 7
check "gesperrtes Stück abgelehnt" 'grep -q "Anna darf nicht alles tragen: ufo" "$O/server2.log" && [ "$(value Anna "p[\"cosmetics\"][\"equipped\"]")" = "{}" ]'
check "Fortschritt wird nur einmal übernommen" '[ "$(value x "[(v[\"cosmetics\"][\"counts\"][\"rounds\"], \"ufo\" in v[\"cosmetics\"][\"unlocked\"]) for k, v in d[\"players\"].items() if k == \"$DORA\"]")" = "[($ROUNDS, False)]" ]'
check "UIDs nach dem Neustart gleich" '[ "$(value x "len(d[\"players\"]), \"$ANNA\" in d[\"players\"]")" = "(3, True)" ]'
trick ehrlich; trick wiederholen; trick falsch; trick leer
check "ehrliche Anmeldung klappt" 'grep -q ANGEMELDET "$O/trick_ehrlich.log"'
for t in wiederholen falsch leer; do
	check "Betrug abgewiesen: $t" 'grep -q "ABGEWIESEN: Anmeldung fehlgeschlagen" "$O/trick_$t.log" && ! grep -q ANGEMELDET "$O/trick_$t.log"'
done

# --- 3: neuer Rechner: erst ohne alles, dann umgestellt (der Server läuft dabei)
join 3 Neu 4
sleep 5
NEU=$(uid Neu)
check "neuer Rechner fängt von vorn an" 'grep -q "Stand vom Server: .* 0 Runden" "$O/Neu3.log"'
check "Werkzeug: umstellen" 'admin umstellen "$NEU" "$DORA" | grep -q "spielt jetzt mit dem Stand"'
check "Werkzeug: freischalten" 'admin freischalten "$ANNA" poempel | grep -q "Freigeschaltet für"'
check "Werkzeug: unbekanntes Stück" '! admin freischalten "$ANNA" gibtsnicht > /dev/null'
join 3b Neu 4
sleep 5
check "neuer Rechner hat den alten Stand" 'grep -q "Stand vom Server: .* $ROUNDS Runden" "$O/Neu3b.log"'
check "Werkzeug und Server überschreiben sich nicht" '[ "$(value x "\"poempel\" in d[\"players\"][\"$ANNA\"][\"cosmetics\"][\"unlocked\"], d[\"aliases\"] == {\"$NEU\": \"$DORA\"}")" = "(True, True)" ]'
wait
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]

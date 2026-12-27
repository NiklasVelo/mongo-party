#!/usr/bin/env python3
"""Prüft die Logs von tools/team_modus_lauf.sh: SERVERLOG BOTLOG… Testlauf: nie (braucht Logs)
In jeder Runde müssen Server und alle Bots dieselben Teams haben wie die Lobby, und jedes Team die Punkte für den Platz bekommen,
den das Minispiel seinen Mitgliedern gegeben hat."""
# Testlauf: nie
import re
import sys

POINTS = {1: 10, 2: 7, 3: 5, 4: 3}


def teams(line: str) -> dict:
    return {name: frozenset(members.split(", ")) for name, members in re.findall(r"(Team \S+) \(([^)]*)\)", line)}


def lines(path: str, what: str) -> list:
    return [line.split(what, 1)[1] for line in open(path, encoding="utf-8") if what in line]


def main() -> int:
    server, bots = sys.argv[1], sys.argv[2:]
    errors = []
    lobby = teams(lines(server, "] Team-Modus: ")[0])
    rounds = lines(server, "Teams der Runde: ")
    if len(lobby) != 2 or len(rounds) != 2 or not bots:
        errors.append(f"unvollständig: Lobby {lobby}, {len(rounds)} Teamrunden")
    for path in [server] + bots:
        seen = [teams(line) for line in lines(path, "Teams der Runde: ")]
        if len(seen) != len(rounds) or any(t != lobby for t in seen):
            errors.append(f"{path}: Teams {seen} statt {lobby}")
    totals = dict.fromkeys(lobby, 0)
    results, scores = lines(server, "Rundenergebnis: "), lines(server, "Teamwertung: ")
    if not len(results) == len(scores) == len(rounds):
        errors.append(f"{len(results)} Ergebnisse, {len(scores)} Teamwertungen")
    for result, score in zip(results, scores):
        places = {name: int(place) for place, name in re.findall(r"(\d+)\. (\S+) \+\d+", result)}
        got = {name: (int(place), int(points)) for place, name, points in re.findall(r"(\d+)\. (Team \S+) \+(\d+)", score)}
        for team, members in lobby.items():
            own = {places.get(m) for m in members}
            place = own.pop() if len(own) == 1 else None
            if place is None or got.get(team) != (place, POINTS[place]):
                errors.append(f"{team}: Plätze der Mitglieder {[places.get(m) for m in members]}, gewertet {got.get(team)}")
            totals[team] += got.get(team, (0, 0))[1]
    final = {name: int(total) for name, total in re.findall(r"(Team \S+) (\d+)", (lines(server, "Endstand: ") or [""])[0])}
    if final != totals:
        errors.append(f"Endstand {final} statt {totals}")
    print("\n".join(errors) if errors else f"Teams in {len(rounds)} Runden bei Server und {len(bots)} Bots gleich, Endstand {final}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())

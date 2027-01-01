"""Zentrale Gesamtrangliste über alle Minispiele: Woche, Monat, gesamt (docs/gesamtrangliste.md).

Die Punkteformel steht nur hier. In jedem Minispiel gibt es bis zu LIST_PLACES Punkte für den besten Platz in einer seiner
Bestenlisten (Platz 1: 10, Platz 2: 9 … Platz 10: 1) und 1 Punkt je Sieg, höchstens WIN_CAP. Gespielte Runden geben nichts.
Gleichstand teilt den besseren Platz, in den Bestenlisten wie in der Rangliste.

Bestenliste heißt hier: alle Werte, die offizielle Server mit report_record und report_board melden, je Konto der beste. Team-Werte
zählen für jeden aus dem Team. Konten führt der Dienst über accounts.id; die Server melden sie mit der Spieler-ID.

overall_rounds und overall_values sind die Quelle, overall_places und overall_scores daraus berechnet."""
from __future__ import annotations

import sqlite3
from collections.abc import Iterable
from datetime import date, datetime, timedelta

from . import db
from .rotation import TZ

LIST_PLACES = 10
WIN_CAP = 5
SHOWN = 100
ALL = "all"
LATE = 7 * 86400   # so alt darf eine nachgereichte Meldung sein, um noch in ihrer eigenen Woche zu landen


# --- Zeiträume -----------------------------------------------------------------------------------------

def _start(day: date) -> int:
    return int(datetime(day.year, day.month, day.day, tzinfo=TZ).timestamp())


def span(kind: str, at: int) -> tuple[str, int | None, int | None]:
    """(Kennung, Beginn, Ende) von „week“, „month“ oder „all“ zur Zeit at. Deutsche Zeit: Wochen beginnen Montag, Monate am
    Ersten, jeweils 0 Uhr. Das Ende gehört schon zum nächsten Zeitraum."""
    day = datetime.fromtimestamp(at, TZ).date()
    if kind == "week":
        first = day - timedelta(days=day.weekday())
        return f"w{first.isoformat()}", _start(first), _start(first + timedelta(days=7))
    if kind == "month":
        first = day.replace(day=1)
        return f"m{first.isoformat()[:7]}", _start(first), _start((first + timedelta(days=31)).replace(day=1))
    return ALL, None, None


def _periods(at: int) -> list[str]:
    return [span(kind, at)[0] for kind in ("week", "month", ALL)]


def moment(finished_at: int) -> int:
    """Wann die Runde zu Ende war. Ältere Server sagen es nicht (0): dann jetzt."""
    now = db.now()
    return min(now, max(finished_at, now - LATE)) if finished_at > 0 else now


def _forget_old(conn: sqlite3.Connection) -> None:
    """Nur der laufende und der vorige Zeitraum bleiben (und „gesamt“)."""
    now = db.now()
    keep = {ALL}
    for kind in ("week", "month"):
        _, first, _ = span(kind, now)
        assert first is not None
        keep |= {span(kind, now)[0], span(kind, first - 1)[0]}
    marks = ",".join("?" * len(keep))
    for table in ("overall_rounds", "overall_values", "overall_places", "overall_scores"):
        conn.execute(f"DELETE FROM {table} WHERE period NOT IN ({marks})", tuple(keep))


def _open(conn: sqlite3.Connection, at: int) -> list[str]:
    periods = _periods(at)
    if any(conn.execute("SELECT 1 FROM overall_scores WHERE period = ? LIMIT 1", (p,)).fetchone() is None for p in periods):
        _forget_old(conn)  # ein neuer Zeitraum beginnt
    return periods


# --- Melden (der Aufrufer hält die Transaktion und hat den Server geprüft: nur offizielle) ----------------

def add_round(conn: sqlite3.Connection, server: str, account_id: int, minigame: str, won: bool, at: int, game_version: str) -> None:
    """Eine gewertete Runde. Dass jede nur einmal zählt, stellt progress.apply_round sicher (Tabelle results)."""
    for period in _open(conn, at):
        conn.execute("INSERT INTO overall_rounds VALUES (?, ?, ?, ?, ?, 1, ?) ON CONFLICT DO UPDATE SET "
                     "rounds = rounds + 1, wins = wins + excluded.wins", (period, account_id, minigame, server, game_version, int(won)))
        _score(conn, period, [account_id])


def add_values(conn: sqlite3.Connection, server: str, name: str, fastest: bool, values: Iterable[tuple[int, float]], at: int,
               game_version: str) -> None:
    """Werte einer Runde für die Liste name („record:…“ oder „board:…“). Nochmal melden schadet nicht: Es zählt der beste."""
    for period in _open(conn, at):
        changed = False
        for account_id, value in values:
            changed |= conn.execute(
                "INSERT INTO overall_values VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT DO UPDATE SET sort = excluded.sort, at = excluded.at "
                "WHERE excluded.sort < sort", (period, name, account_id, server, game_version, value if fastest else -value, at)).rowcount > 0
        if changed:
            _score(conn, period, _rank(conn, period, name))


# --- Rechnen ------------------------------------------------------------------------------------------

def _rank(conn: sqlite3.Connection, period: str, name: str) -> set[int]:
    """Plätze einer Liste neu vergeben. Liefert die Konten, deren Punkte sich dadurch ändern können."""
    new: dict[int, int] = {}
    place, last = 0, None
    for r in conn.execute("SELECT v.account_id, v.sort FROM overall_values v JOIN accounts a ON a.id = v.account_id "
                          "WHERE v.period = ? AND v.list = ? AND a.status = 'active' ORDER BY v.sort, v.account_id", (period, name)):
        if r["account_id"] in new:
            continue
        if r["sort"] != last:
            place, last = len(new) + 1, r["sort"]
            if place > LIST_PLACES:
                break
        new[r["account_id"]] = LIST_PLACES + 1 - place
    old = {r["account_id"]: r["points"] for r in
           conn.execute("SELECT account_id, points FROM overall_places WHERE period = ? AND list = ?", (period, name))}
    minigame = name.split(":", 1)[1].split("/", 1)[0]
    changed = {a for a in old.keys() | new.keys() if old.get(a) != new.get(a)}
    for account_id in changed:
        if account_id in new:
            conn.execute("INSERT OR REPLACE INTO overall_places VALUES (?, ?, ?, ?, ?)", (period, name, account_id, minigame, new[account_id]))
        else:
            conn.execute("DELETE FROM overall_places WHERE period = ? AND list = ? AND account_id = ?", (period, name, account_id))
    return changed


def _score(conn: sqlite3.Connection, period: str, account_ids: Iterable[int]) -> None:
    for account_id in account_ids:
        who = (period, account_id)
        active = conn.execute("SELECT 1 FROM accounts WHERE id = ? AND status = 'active'", (account_id,)).fetchone()
        places = conn.execute("SELECT COALESCE(SUM(best), 0) FROM (SELECT MAX(points) AS best FROM overall_places "
                              "WHERE period = ? AND account_id = ? GROUP BY minigame)", who).fetchone()[0]
        rounds, wins, capped = conn.execute(
            "SELECT COALESCE(SUM(r), 0), COALESCE(SUM(w), 0), COALESCE(SUM(CASE WHEN minigame != '' THEN MIN(w, ?) END), 0) FROM "
            "(SELECT minigame, SUM(rounds) AS r, SUM(wins) AS w FROM overall_rounds WHERE period = ? AND account_id = ? GROUP BY minigame)",
            (WIN_CAP, *who)).fetchone()
        if active and (places or rounds or wins):
            conn.execute("INSERT OR REPLACE INTO overall_scores VALUES (?, ?, ?, ?, ?)", (*who, places + capped, wins, rounds))
        else:
            conn.execute("DELETE FROM overall_scores WHERE period = ? AND account_id = ?", who)


def rebuild(conn: sqlite3.Connection) -> None:
    """Alles Berechnete aus den Quellen neu: beim Start des Dienstes (nach der Migration, nach einer neuen Formel) und nach dem Entfernen."""
    _forget_old(conn)
    for table in ("overall_rounds", "overall_values"):  # gelöscht, während ein älterer Dienst lief
        conn.execute(f"DELETE FROM {table} WHERE account_id IN (SELECT id FROM accounts WHERE status = 'deleted')")
    conn.execute("DELETE FROM overall_places")
    conn.execute("DELETE FROM overall_scores")
    for r in conn.execute("SELECT DISTINCT period, list FROM overall_values").fetchall():
        _rank(conn, r["period"], r["list"])
    for r in conn.execute("SELECT period, account_id FROM overall_places UNION SELECT period, account_id FROM overall_rounds").fetchall():
        _score(conn, r["period"], [r["account_id"]])


def account_changed(conn: sqlite3.Connection, account_id: int) -> None:
    """Nach Sperren, Entsperren und Löschen: Nur aktive Konten stehen in der Liste, die hinter ihnen rücken auf."""
    row = conn.execute("SELECT status FROM accounts WHERE id = ?", (account_id,)).fetchone()
    lists = conn.execute("SELECT DISTINCT period, list FROM overall_values WHERE account_id = ?", (account_id,)).fetchall()
    periods = conn.execute("SELECT DISTINCT period FROM overall_rounds WHERE account_id = ?", (account_id,)).fetchall()
    if row is None or row["status"] == "deleted":
        for table in ("overall_rounds", "overall_values", "overall_scores"):
            conn.execute(f"DELETE FROM {table} WHERE account_id = ?", (account_id,))
    for r in lists:
        _score(conn, r["period"], _rank(conn, r["period"], r["list"]))
    for r in periods:
        _score(conn, r["period"], [account_id])


def remove(conn: sqlite3.Connection, server: str, game_version: str | None = None) -> int:
    """Alles entfernen, was ein Server (public_id) gemeldet hat, auf Wunsch nur mit einer Spielversion. Liefert die Zahl der Einträge."""
    count = 0
    for table in ("overall_rounds", "overall_values"):
        count += conn.execute(f"DELETE FROM {table} WHERE server = ? AND (? IS NULL OR game_version = ?)",
                              (server, game_version, game_version)).rowcount
    rebuild(conn)
    return count


# --- Lesen --------------------------------------------------------------------------------------------

def view(conn: sqlite3.Connection, kind: str, account_id: int | None) -> dict:
    """Für GET /v1/overall: die ersten SHOWN mit Punkten und der eigene Stand (place None = noch keine Punkte)."""
    period, first, end = span(kind, db.now())
    rows = conn.execute("SELECT s.*, a.display_name FROM overall_scores s JOIN accounts a ON a.id = s.account_id "
                        "WHERE s.period = ? AND s.points > 0 ORDER BY s.points DESC, s.account_id LIMIT ?", (period, SHOWN)).fetchall()
    entries: list[dict] = []
    for i, r in enumerate(rows):
        tied = i > 0 and rows[i - 1]["points"] == r["points"]
        entries.append({"place": entries[-1]["place"] if tied else i + 1, "name": r["display_name"], "me": r["account_id"] == account_id,
                        **_numbers(r)})
    return {"period": kind, "starts_at": first, "ends_at": end, "entries": entries, "me": _own(conn, period, account_id),
            "total": conn.execute("SELECT COUNT(*) FROM overall_scores WHERE period = ? AND points > 0", (period,)).fetchone()[0],
            "rules": {"places": LIST_PLACES, "wins": WIN_CAP}}


def _numbers(r: sqlite3.Row) -> dict:
    return {"points": r["points"], "wins": r["wins"], "rounds": r["rounds"]}


def _own(conn: sqlite3.Connection, period: str, account_id: int | None) -> dict | None:
    if account_id is None:
        return None
    r = conn.execute("SELECT * FROM overall_scores WHERE period = ? AND account_id = ?", (period, account_id)).fetchone()
    if r is None:
        return {"place": None, "points": 0, "wins": 0, "rounds": 0}
    better = conn.execute("SELECT COUNT(*) FROM overall_scores WHERE period = ? AND points > ?", (period, r["points"])).fetchone()[0]
    return {"place": better + 1 if r["points"] > 0 else None, **_numbers(r)}

"""Ewige Rekorde und Bestenlisten (Etappe 6), Regeln wie core/highscores.gd.

Nur offizielle Server melden. Einträge hängen an Konten (Team-Rekorde an mehreren), angezeigt wird der
aktuelle Anzeigename, bei gelöschten Konten „gelöschter Spieler“. Gäste (nur Testbots mit --allow-bots)
stehen mit ihrem Namen drin. Doppeltes Melden schadet nicht: Gleichstand ist nie besser.
"""
from __future__ import annotations

import json
import math
import re
import sqlite3
import time

from . import accounts, db, security

STEP = 0.01          # Zeiten und Punkte auf Hundertstel; was danach gleich ist, ist Gleichstand
BOARD_SIZE = 10
MAX_VALUE = 1e9
DELETED_NAME = "gelöschter Spieler"
GUEST_NAME_LENGTH = 16
VERSION_LENGTH = 40
_DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def snap(value: float) -> float:
    return round(round(value / STEP) * STEP, 2)


def is_valid(value: float) -> bool:
    return math.isfinite(value) and STEP <= value <= MAX_VALUE


def is_better(value: float, old: float | None, fastest: bool) -> bool:
    """Besser als der alte Wert? Gleichstand ist nicht besser."""
    if old is None:
        return True
    gain = snap(value) - old
    if fastest:
        gain = -gain
    return gain > STEP / 2


# --- Namen ---------------------------------------------------------------------------------------

def _holder(conn: sqlite3.Connection, p: dict, allow_number: bool) -> dict | None:
    """Ein Teilnehmer {player_id bzw. account_number, name} → {account_id, name}. Unbekannte Konten zählen nicht (None)."""
    ident = p.get("player_id") or p.get("account_number") or ""
    name = p.get("name", "")
    if ident:
        row = accounts.by_ident(conn, ident, allow_number)
        if row is None or row["status"] != "active":
            return None
        return {"account_id": row["id"], "name": ""}
    guest = security.clean_name(name)[:GUEST_NAME_LENGTH]
    return {"account_id": None, "name": guest} if guest else None


def _names(conn: sqlite3.Connection) -> dict[int, str]:
    rows = conn.execute("SELECT id, display_name, status FROM accounts").fetchall()
    return {r["id"]: (r["display_name"] if r["status"] != "deleted" and r["display_name"] else DELETED_NAME)
            for r in rows}


def _show(holders: list[dict], names: dict[int, str]) -> str:
    return " & ".join(names.get(h["account_id"], DELETED_NAME) if h["account_id"] is not None else h["name"]
                      for h in holders)


# --- Lesen ---------------------------------------------------------------------------------------

def get_record(conn: sqlite3.Connection, key: str, names: dict[int, str] | None = None) -> dict | None:
    row = conn.execute("SELECT * FROM records WHERE key = ?", (key,)).fetchone()
    if row is None:
        return None
    names = names if names is not None else _names(conn)
    return {"value": row["value"], "name": _show(json.loads(row["holders"]), names), "date": row["date"]}


def get_board(conn: sqlite3.Connection, key: str, names: dict[int, str] | None = None) -> list[dict]:
    """Bestenliste, bester zuerst; bei Gleichstand bleibt vorn, wer zuerst da war."""
    rows = _ordered(conn, key)
    names = names if names is not None else _names(conn)
    out = []
    for r in rows[:BOARD_SIZE]:
        holder = {"account_id": r["account_id"], "name": r["name"]}
        out.append({"value": r["value"], "name": _show([holder], names), "date": r["date"]})
    return out


def _ordered(conn: sqlite3.Connection, key: str) -> list[sqlite3.Row]:
    """Alle Einträge einer Liste, bester zuerst; Gleichstand: wer zuerst da war (Zeit, dann Einfügereihenfolge)."""
    rows = conn.execute("SELECT rowid AS rid, * FROM board_entries WHERE key = ?", (key,)).fetchall()
    if not rows:
        return []
    fastest = bool(rows[0]["fastest"])
    return sorted(rows, key=lambda r: ((r["value"] if fastest else -r["value"]), r["at"], r["rid"]))


def all_records(conn: sqlite3.Connection) -> dict:
    """Alles für GET /v1/records, im Aufbau der alten rekorde.json."""
    names = _names(conn)
    records = {r["key"]: get_record(conn, r["key"], names) for r in conn.execute("SELECT key FROM records")}
    boards = {r["key"]: get_board(conn, r["key"], names)
              for r in conn.execute("SELECT DISTINCT key FROM board_entries")}
    return {"records": records, "boards": boards}


# --- Melden --------------------------------------------------------------------------------------

def direction(conn: sqlite3.Connection, table: str, key: str, fastest: bool) -> bool:
    """Ist in dieser Liste kleiner besser? Die Richtung legt der erste Eintrag fest."""
    row = conn.execute(f"SELECT fastest FROM {table} WHERE key = ? LIMIT 1", (key,)).fetchone()
    return fastest if row is None else bool(row["fastest"])


def account_values(conn: sqlite3.Connection, entries: list[dict], allow_number: bool) -> list[tuple[int, float]]:
    """(Konto, Wert) für die Gesamtrangliste; entries wie bei submit_record. Gäste und unmögliche Werte fallen weg."""
    out = []
    for entry in entries:
        holders = [_holder(conn, p, allow_number) for p in entry["players"]]
        if is_valid(float(entry["value"])) and all(h is not None for h in holders):
            out += [(h["account_id"], snap(float(entry["value"]))) for h in holders if h is not None and h["account_id"] is not None]
    return out


def _date(raw: str) -> str:
    return raw if _DATE.match(raw or "") else _today()


def version(raw: str) -> str:
    """Spielversion des meldenden Servers, "" = unbekannt. Zu lang wird gekürzt: Daran soll kein Rekord scheitern."""
    return security.clean_name(raw)[:VERSION_LENGTH]


def _today() -> str:
    return time.strftime("%Y-%m-%d", time.gmtime(db.now()))


def submit_record(conn: sqlite3.Connection, server_id: int, key: str, fastest: bool, entries: list[dict],
                  date: str, allow_number: bool = True, game_version: str = "") -> dict:
    """entries: [{players: [{player_id (oder account_number), name}], value}]. Wie Highscores.best_entry: der beste Wert,
    gleich gute teilen sich den Rekord. Liefert {broken, record, old}."""
    old_row = conn.execute("SELECT * FROM records WHERE key = ?", (key,)).fetchone()
    if old_row is not None:
        fastest = bool(old_row["fastest"])  # Die Richtung legt der erste Rekord fest
    best: float | None = None
    holders: list[dict] = []
    for entry in entries:
        value = float(entry["value"])
        found = [_holder(conn, p, allow_number) for p in entry["players"]]
        if not is_valid(value) or not found or any(h is None for h in found):
            continue
        if is_better(value, best, fastest):
            best, holders = snap(value), list(found)
        elif not is_better(best, snap(value), fastest):
            holders += [h for h in found if h not in holders]
    old = get_record(conn, key)
    if best is None or not is_better(best, old_row["value"] if old_row else None, fastest):
        return {"broken": False, "record": old, "old": None}
    conn.execute(
        "INSERT INTO records (key, value, fastest, holders, date, server_id, at, game_version) VALUES (?, ?, ?, ?, ?, ?, ?, ?) "
        "ON CONFLICT(key) DO UPDATE SET value = excluded.value, holders = excluded.holders, date = excluded.date, "
        "server_id = excluded.server_id, at = excluded.at, game_version = excluded.game_version",
        (key, best, int(fastest), json.dumps(holders), _date(date), server_id, db.now(), version(game_version)),
    )
    return {"broken": True, "record": get_record(conn, key), "old": old}


def submit_board(conn: sqlite3.Connection, server_id: int, key: str, fastest: bool, entries: list[dict], date: str,
                 allow_number: bool = True, game_version: str = "") -> dict:
    """entries: [{player_id (oder account_number), name, value}], mehrere je Spieler erlaubt (der beste zählt).
    Liefert {board, new: [Plätze ab 0, die neu sind]}."""
    first = conn.execute("SELECT fastest FROM board_entries WHERE key = ? LIMIT 1", (key,)).fetchone()
    if first is not None:
        fastest = bool(first["fastest"])
    changed: set[str] = set()
    for entry in entries:
        value = float(entry["value"])
        holder = _holder(conn, entry, allow_number)
        if holder is None or not is_valid(value):
            continue
        hkey = f"a:{holder['account_id']}" if holder["account_id"] is not None else f"g:{holder['name'].casefold()}"
        old = conn.execute("SELECT value FROM board_entries WHERE key = ? AND holder = ?", (key, hkey)).fetchone()
        if not is_better(value, old["value"] if old else None, fastest):
            continue
        conn.execute(
            "INSERT INTO board_entries (key, holder, account_id, name, value, fastest, date, at, server_id, "
            "game_version) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(key, holder) DO UPDATE SET value = excluded.value, "
            "name = excluded.name, date = excluded.date, at = excluded.at, server_id = excluded.server_id, "
            "game_version = excluded.game_version",
            (key, hkey, holder["account_id"], holder["name"], snap(value), int(fastest), _date(date), db.now(),
             server_id, version(game_version)),
        )
        changed.add(hkey)
    new = [i for i, r in enumerate(_ordered(conn, key)[:BOARD_SIZE]) if r["holder"] in changed]
    return {"board": get_board(conn, key), "new": new}

"""Anonyme Statistik je Minispiel: Was wird bei der Abstimmung gewählt, was bekommt Daumen hoch oder runter?

Offizielle Server melden nur Summen (GameManager._report_vote und _flush_ratings). Gespeichert werden Zähler
je Minispiel, nie ein Konto. Der Schlüssel einer Meldung ist zufällig und hat keinen Bezug zum Rundenergebnis.
"""
from __future__ import annotations

import sqlite3

from . import db

KEEP_KEYS = 30 * 86400


def _claim(conn: sqlite3.Connection, key: str) -> bool:
    """True, wenn diese Meldung neu ist."""
    conn.execute("DELETE FROM mood_keys WHERE at < ?", (db.now() - KEEP_KEYS,))
    return conn.execute("INSERT OR IGNORE INTO mood_keys (key, at) VALUES (?, ?)", (key, db.now())).rowcount == 1


def _add(conn: sqlite3.Connection, minigame: str, title: str, **amounts: int) -> None:
    conn.execute("INSERT OR IGNORE INTO minigame_stats (minigame) VALUES (?)", (minigame,))
    # Spaltennamen kommen nur aus diesem Modul
    sets = ", ".join(f"{column} = {column} + ?" for column in amounts)
    conn.execute(f"UPDATE minigame_stats SET {sets}, title = ? WHERE minigame = ?", (*amounts.values(), title or minigame, minigame))


def add_vote(conn: sqlite3.Connection, key: str, options: list[dict]) -> bool:
    """options: [{minigame, title, votes, won}], alle Karten einer Abstimmung."""
    if not _claim(conn, key):
        return False
    voters = sum(o["votes"] for o in options)
    for o in options:
        _add(conn, o["minigame"], o["title"], offered=1, won=int(o["won"]), votes=o["votes"], voters=voters)
    return True


def add_rating(conn: sqlite3.Connection, key: str, minigame: str, title: str, up: int, down: int) -> bool:
    if not _claim(conn, key):
        return False
    _add(conn, minigame, title, thumbs_up=up, thumbs_down=down)
    return True


def overview(conn: sqlite3.Connection) -> list[dict]:
    return [dict(r) for r in conn.execute("SELECT * FROM minigame_stats ORDER BY minigame")]

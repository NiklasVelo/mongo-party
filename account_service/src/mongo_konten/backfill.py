"""Python-Schritt nach den SQL-Migrationen (Migration 008): was SQL nicht kann (argon2, HMAC, Zufall).

Läuft bei jedem Start, ist idempotent und arbeitet nur Zeilen ab, denen noch etwas fehlt, in Blöcken
zu BATCH Konten je Transaktion. Für jedes Altkonto:
- player_id: neue öffentliche Spieler-ID,
- recovery_hash = argon2id(Kontonummer): die bisherige Nummer ist der Wiederherstellungscode,
- recovery_lookup = HMAC(pepper, Nummer), solange kein Benutzername gewählt ist,
- username_reserved_key: Namensschutz, wenn der Anzeigename die Benutzernamen-Regeln schon erfüllt.
Gelöschte Konten und Konten ohne Passwort bekommen nur die Spieler-ID (kein Code).
"""
from __future__ import annotations

import sqlite3
from pathlib import Path

from . import config, db, security

BATCH = 100


def _player_ids(conn: sqlite3.Connection) -> int:
    done = 0
    while True:
        rows = conn.execute("SELECT id FROM accounts WHERE player_id IS NULL LIMIT ?", (BATCH,)).fetchall()
        if not rows:
            return done
        with db.Tx(conn):
            for r in rows:
                while True:
                    pid = security.new_player_id()
                    if not conn.execute("SELECT 1 FROM accounts WHERE player_id = ?", (pid,)).fetchone():
                        break
                conn.execute("UPDATE accounts SET player_id = ? WHERE id = ?", (pid, r["id"]))
        done += len(rows)


def _reserve(conn: sqlite3.Connection, row: sqlite3.Row) -> None:
    name = row["display_name"] or ""
    if security.username_problem(name) is not None:
        return
    key = security.username_key(name)
    taken = conn.execute("SELECT 1 FROM accounts WHERE (username_key = ? OR username_reserved_key = ?) AND id != ?",
                         (key, key, row["id"])).fetchone()
    if not taken:
        conn.execute("UPDATE accounts SET username_reserved_key = ? WHERE id = ?", (key, row["id"]))


def _recovery(conn: sqlite3.Connection, pepper: bytes) -> int:
    done = 0
    while True:
        rows = conn.execute(
            "SELECT id, number, display_name, username FROM accounts "
            "WHERE recovery_hash IS NULL AND status != 'deleted' AND pw_hash IS NOT NULL LIMIT ?", (BATCH,)).fetchall()
        if not rows:
            return done
        hashes = [security.hash_password(r["number"]) for r in rows]  # außerhalb der Schreibsperre rechnen
        with db.Tx(conn):
            for r, h in zip(rows, hashes):
                lookup = security.recovery_lookup(pepper, r["number"]) if r["username"] is None else None
                conn.execute("UPDATE accounts SET recovery_hash = ?, recovery_lookup = ?, recovery_set_at = ? "
                             "WHERE id = ? AND recovery_hash IS NULL", (h, lookup, db.now(), r["id"]))
                if r["username"] is None:
                    _reserve(conn, r)
        done += len(rows)


def run(conn: sqlite3.Connection, db_path: Path) -> dict:
    """Liefert, wie viele Konten ergänzt wurden (für Log und Tests)."""
    if conn.execute("PRAGMA user_version").fetchone()[0] < 8:
        return {"player_id": 0, "recovery": 0}
    pids = _player_ids(conn)
    recovery = 0
    if conn.execute("SELECT 1 FROM accounts WHERE recovery_hash IS NULL AND status != 'deleted' "
                    "AND pw_hash IS NOT NULL LIMIT 1").fetchone():
        recovery = _recovery(conn, config.pepper(db_path))
    return {"player_id": pids, "recovery": recovery}

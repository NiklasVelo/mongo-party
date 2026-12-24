"""Münzbuch (coin_ledger): jede Bewegung von Münzen außerhalb des Battle Pass. Der Pass zahlt direkt in den
Fortschritt ein und steht nicht im Buch."""
from __future__ import annotations

import sqlite3

from . import db

FROM_PASS = "battle-pass"              # ref der Nachtragszeile in close()
RESET = "fortschritt-reset"            # ref der Ausgleichszeile in close()


def add(conn: sqlite3.Connection, account_id: int, delta: int, reason: str, ref: str, balance: int) -> None:
    conn.execute("INSERT INTO coin_ledger (account_id, delta, reason, ref, balance, at) VALUES (?, ?, ?, ?, ?, ?)",
                 (account_id, delta, reason, ref, balance, db.now()))


def close(conn: sqlite3.Connection, account_id: int, coins: int) -> None:
    """Der Kontostand coins fällt auf 0 (Fortschritt zurückgesetzt). Danach ist auch die Summe des Buchs 0: Was der
    Pass eingezahlt hat, steht bisher nicht darin und wird nachgetragen, dann geht der ganze Stand ab.
    Zeilen ohne Bewegung entstehen nicht."""
    total = conn.execute("SELECT COALESCE(SUM(delta), 0) FROM coin_ledger WHERE account_id = ?", (account_id,)).fetchone()[0]
    if coins != total:
        add(conn, account_id, coins - total, "admin", FROM_PASS, coins)
    if coins:
        add(conn, account_id, -coins, "admin", RESET, 0)

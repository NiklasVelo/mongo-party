"""SQLite-Zugriff und Migrationen (PRAGMA user_version = Nummer der letzten Migration)."""
from __future__ import annotations

import sqlite3
import time
from pathlib import Path

MIGRATIONS = Path(__file__).resolve().parents[2] / "migrations"


def now() -> int:
    """Aktuelle Zeit in Sekunden. Tests ersetzen das per monkeypatch."""
    return int(time.time())


def connect(path: Path) -> sqlite3.Connection:
    path.parent.mkdir(parents=True, exist_ok=True)
    # check_same_thread=False: FastAPI öffnet die Verbindung (Abhängigkeit) und benutzt sie im Endpunkt
    # u. U. in verschiedenen Threads des Pools. Eine Verbindung gehört trotzdem nur einer Anfrage.
    conn = sqlite3.connect(path, timeout=10, isolation_level=None, check_same_thread=False)  # BEGIN/COMMIT selbst
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA busy_timeout = 10000")
    return conn


def migrate(path: Path) -> int:
    """Spielt fehlende Migrationen ein, liefert die neue Version."""
    conn = connect(path)
    try:
        conn.execute("PRAGMA journal_mode = WAL")
        version = conn.execute("PRAGMA user_version").fetchone()[0]
        for file in sorted(MIGRATIONS.glob("[0-9][0-9][0-9]_*.sql")):
            number = int(file.name[:3])
            if number <= version:
                continue
            # executescript schließt eine offene Transaktion selbst; deshalb alles in einem Skript.
            conn.executescript(f"BEGIN;\n{file.read_text()}\nPRAGMA user_version = {number};\nCOMMIT;")
            version = number
        from . import backfill  # erst hier: backfill braucht security/config, die db nicht kennen müssen
        backfill.run(conn, path)
        return version
    finally:
        conn.close()


class Tx:
    """with Tx(conn): ... – schreibende Transaktion (BEGIN IMMEDIATE), Rollback bei Fehler."""

    def __init__(self, conn: sqlite3.Connection):
        self.conn = conn

    def __enter__(self) -> sqlite3.Connection:
        self.conn.execute("BEGIN IMMEDIATE")
        return self.conn

    def __exit__(self, exc_type, exc, tb) -> None:
        self.conn.execute("ROLLBACK" if exc_type else "COMMIT")


def audit(conn: sqlite3.Connection, actor: str, action: str, detail: str = "") -> None:
    conn.execute("INSERT INTO audit (at, actor, action, detail) VALUES (?, ?, ?, ?)", (now(), actor, action, detail))

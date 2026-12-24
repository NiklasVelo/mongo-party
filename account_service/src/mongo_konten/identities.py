"""Verknüpfung eines Kontos mit der Kennung bei einem anderen Anbieter (Tabelle account_identities).

Nur Bausteine, bewusst ohne HTTP-Endpunkt: Wer link() oder accounts.create_without_password() aufruft, muss die
Kennung vorher selbst beim Anbieter geprüft haben. Eine Kennung, die der Client nur behauptet, reicht nie.
"""
from __future__ import annotations

import re
import sqlite3

from . import accounts, db
from .errors import ApiError
from .messages import text

_PROVIDER = re.compile(r"[a-z][a-z0-9_]{0,31}")
MAX_SUBJECT = 128


def check(provider: str, subject: str) -> None:
    """Aufrufer sind Programmteile, keine Spieler: Unsinn ist ein Programmfehler."""
    if not _PROVIDER.fullmatch(provider):
        raise ValueError("Ungültiger Anbieter.")
    if not subject or len(subject) > MAX_SUBJECT or subject != subject.strip() or not subject.isprintable():
        raise ValueError("Ungültige Kennung beim Anbieter.")


def find(conn: sqlite3.Connection, provider: str, subject: str) -> sqlite3.Row | None:
    """Konto zu einer geprüften Kennung (auch gesperrte: Der Aufrufer muss status prüfen, damit niemand
    eine Sperre mit einem neuen Konto umgeht)."""
    row = conn.execute("SELECT account_id FROM account_identities WHERE provider = ? AND subject = ?",
                       (provider, subject)).fetchone()
    return accounts.by_id(conn, row["account_id"]) if row else None


def link(conn: sqlite3.Connection, account_id: int, provider: str, subject: str) -> None:
    """Geprüfte Kennung mit dem Konto verknüpfen; eine bestehende Verknüpfung wird nie ersetzt.
    Aufrufer hält die Transaktion."""
    check(provider, subject)
    account = accounts.by_id(conn, account_id)
    if account is None or account["status"] != "active":
        raise ApiError(403, "account_inactive", text("account_inactive"))
    owner = find(conn, provider, subject)
    if owner is not None:
        if owner["id"] == account_id:
            return
        raise ApiError(409, "identity_taken", text("identity_taken"))
    if conn.execute("SELECT 1 FROM account_identities WHERE provider = ? AND account_id = ?",
                    (provider, account_id)).fetchone():
        raise ApiError(409, "already_linked", text("already_linked"))
    conn.execute("INSERT INTO account_identities (provider, subject, account_id, created_at) VALUES (?, ?, ?, ?)",
                 (provider, subject, account_id, db.now()))
    db.audit(conn, f"account:{account_id}", "identity_link", provider)


def of_account(conn: sqlite3.Connection, account_id: int) -> list[dict]:
    """Anbieter eines Kontos (ohne die Kennung)."""
    return [dict(r) for r in conn.execute(
        "SELECT provider, created_at FROM account_identities WHERE account_id = ? ORDER BY provider", (account_id,))]

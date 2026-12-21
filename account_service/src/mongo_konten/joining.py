"""Beitreten mit Konto: Tickets, Anwesenheit (eine Verbindung je Konto), offizielle Server."""
from __future__ import annotations

import json
import secrets
import sqlite3

from . import db, security
from .errors import ApiError

TICKET_SECONDS = 60
PRESENCE_TIMEOUT = 90          # ohne Herzschlag gilt man nach so vielen Sekunden als weg
MAX_ADDR = 100


def normalize_addr(raw: str) -> str:
    """'Halluzinator.de:7777 ' -> 'halluzinator.de:7777'; ohne Port -> :7777."""
    addr = raw.strip().lower()
    if ":" not in addr.rsplit("]", 1)[-1]:
        addr += ":7777"
    if not addr or len(addr) > MAX_ADDR or any(ch.isspace() for ch in addr):
        raise ApiError(422, "bad_server", "Ungültige Server-Adresse.")
    return addr


def playing_elsewhere(conn: sqlite3.Connection, account_id: int, instance: str) -> sqlite3.Row | None:
    row = conn.execute("SELECT * FROM presence WHERE account_id = ?", (account_id,)).fetchone()
    if row and row["instance"] != instance and db.now() - row["last_beat"] < PRESENCE_TIMEOUT:
        return row
    return None


def new_ticket(conn: sqlite3.Connection, account_id: int, instance: str, server: str) -> str:
    if playing_elsewhere(conn, account_id, instance):
        raise ApiError(409, "already_playing", "Dieses Konto spielt schon (in einem anderen Fenster oder auf einem anderen PC).")
    ticket = secrets.token_urlsafe(32)
    t = db.now()
    conn.execute("DELETE FROM join_tickets WHERE expires_at < ?", (t - 3600,))
    conn.execute(
        "INSERT INTO join_tickets (ticket_hash, account_id, instance, server_addr, expires_at) VALUES (?, ?, ?, ?, ?)",
        (security.token_hash(ticket), account_id, instance, normalize_addr(server), t + TICKET_SECONDS),
    )
    return ticket


def server_by_key(conn: sqlite3.Connection, key: str | None) -> sqlite3.Row | None:
    if not key:
        return None
    return conn.execute("SELECT * FROM servers WHERE key_hash = ?", (security.token_hash(key),)).fetchone()


def redeem(conn: sqlite3.Connection, ticket: str, server: sqlite3.Row | None) -> dict:
    """Ticket einlösen (genau einmal). Offizielle Server nehmen nur Tickets für ihre eigenen Adressen."""
    row = conn.execute("SELECT * FROM join_tickets WHERE ticket_hash = ?", (security.token_hash(ticket),)).fetchone()
    t = db.now()
    if row is None or row["used_at"] is not None or row["expires_at"] <= t:
        raise ApiError(403, "bad_ticket", "Anmeldung abgelaufen. Bitte noch einmal beitreten.")
    if server is not None and row["server_addr"] not in json.loads(server["addresses"]):
        raise ApiError(403, "wrong_server", "Dieses Ticket gilt für einen anderen Server.")
    account = conn.execute("SELECT * FROM accounts WHERE id = ?", (row["account_id"],)).fetchone()
    if account is None or account["status"] != "active":
        raise ApiError(403, "bad_ticket", "Konto nicht aktiv.")
    if playing_elsewhere(conn, account["id"], row["instance"]):
        raise ApiError(409, "already_playing", "Dieses Konto spielt schon.")
    redeemed_by = f"server:{server['id']}" if server is not None else "inoffiziell"
    conn.execute("UPDATE join_tickets SET used_at = ?, redeemed_by = ? WHERE ticket_hash = ?", (t, redeemed_by, row["ticket_hash"]))
    # Ab jetzt gilt das Konto als anwesend, auch bevor der erste Herzschlag kommt.
    beat(conn, account["id"], row["instance"], row["server_addr"])
    if server is not None:
        conn.execute("UPDATE servers SET last_seen_at = ? WHERE id = ?", (t, server["id"]))
    # account_number trägt für 3.0-Server ebenfalls die Spieler-ID: die alte Nummer verlässt den Dienst nicht mehr.
    return {
        "account_number": account["player_id"],
        "player_id": account["player_id"],
        "display_name": account["display_name"],
        "official_server": bool(server is not None and server["official"]),
    }


def beat(conn: sqlite3.Connection, account_id: int, instance: str, server_addr: str | None) -> None:
    """Herzschlag des Clients; server_addr None = nicht mehr verbunden."""
    if server_addr is None:
        conn.execute("DELETE FROM presence WHERE account_id = ? AND instance = ?", (account_id, instance))
        return
    conn.execute(
        "INSERT INTO presence (account_id, instance, server_addr, last_beat) VALUES (?, ?, ?, ?) "
        "ON CONFLICT(account_id) DO UPDATE SET instance = excluded.instance, server_addr = excluded.server_addr, "
        "last_beat = excluded.last_beat",
        (account_id, instance, normalize_addr(server_addr), db.now()),
    )


def add_server(conn: sqlite3.Connection, name: str, addresses: list[str]) -> str:
    """Offiziellen Server anlegen; liefert den Schlüssel (nur einmal sichtbar)."""
    if not addresses:
        raise ApiError(422, "no_address", "Mindestens eine Adresse angeben, z. B. halluzinator.de:7777")
    key = secrets.token_urlsafe(32)
    conn.execute(
        "INSERT INTO servers (name, key_hash, addresses, created_at) VALUES (?, ?, ?, ?)",
        (name, security.token_hash(key), json.dumps([normalize_addr(a) for a in addresses]), db.now()),
    )
    db.audit(conn, "admin", "server_add", name)
    return key

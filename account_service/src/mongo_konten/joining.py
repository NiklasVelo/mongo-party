"""Beitreten mit Konto: Tickets (je für genau einen Server, servers.py), Anwesenheit (eine Verbindung je Konto)."""
from __future__ import annotations

import secrets
import sqlite3

from . import db, hosting, security, servers
from .errors import ApiError
from .messages import text

TICKET_SECONDS = 60
BEAT_SECONDS = 3               # so oft meldet sich das Spiel (steht auch in der Antwort auf /v1/presence)
MISSED_BEATS = 3               # so viele Herzschläge dürfen ausfallen, dann gilt man als weg (nach 9 s)
OLD_BEAT_SECONDS = 30          # Spiele bis 3.2 melden sich alle 30 s und schicken kein interval mit
JOIN_GRACE = 30                # nach dem Einlösen des Tickets: Zeit bis zum ersten Herzschlag


def playing_elsewhere(conn: sqlite3.Connection, account_id: int, instance: str) -> sqlite3.Row | None:
    row = conn.execute("SELECT * FROM presence WHERE account_id = ?", (account_id,)).fetchone()
    if row and row["instance"] != instance and db.now() < row["gone_at"]:
        return row
    return None


def new_ticket(conn: sqlite3.Connection, account_id: int, instance: str, server: str, server_id: int | None,
               round_id: str | None = None) -> str:
    """server: Adresse für die Anwesenheit. server_id: Nur dieser Server kann das Ticket einlösen; None = Server ohne
    Kennung, nur für alte Spiele (api.join_ticket). round_id: nur diese private Runde (rounds.py)."""
    other = playing_elsewhere(conn, account_id, instance)
    if other:
        raise ApiError(409, "already_playing", text("already_playing_until", other['gone_at'] - db.now()))
    ticket = secrets.token_urlsafe(32)
    t = db.now()
    conn.execute("DELETE FROM join_tickets WHERE expires_at < ?", (t - 3600,))
    conn.execute(
        "INSERT INTO join_tickets (ticket_hash, account_id, instance, server_addr, expires_at, round_id, server_id) "
        "VALUES (?, ?, ?, ?, ?, ?, ?)",
        (security.token_hash(ticket), account_id, instance, servers.normalize_addr(server), t + TICKET_SECONDS, round_id, server_id),
    )
    return ticket


def _in_round(conn: sqlite3.Connection, server: sqlite3.Row | None, round_id: str) -> bool:
    return server is not None and conn.execute(
        "SELECT 1 FROM rounds WHERE id = ? AND server_id = ? AND state != 'ended'", (round_id, server["id"])).fetchone() is not None


def redeem(conn: sqlite3.Connection, ticket: str, server: sqlite3.Row | None, round_id: str = "") -> dict:
    """Ticket einlösen (genau einmal). Das kann nur der Server, für den es ausgestellt ist, bei privaten Runden (round_id)
    nur genau diese Runde."""
    row = conn.execute("SELECT * FROM join_tickets WHERE ticket_hash = ?", (security.token_hash(ticket),)).fetchone()
    t = db.now()
    if row is None or row["used_at"] is not None or row["expires_at"] <= t:
        raise ApiError(403, "bad_ticket", text("ticket_expired"))
    if (row["round_id"] or "") != round_id or (round_id and not _in_round(conn, server, round_id)):
        raise ApiError(403, "wrong_server", text("ticket_other_server"))
    if row["server_id"] != (server["id"] if server is not None else None):
        raise ApiError(403, "wrong_server", text("ticket_other_server"))
    account = conn.execute("SELECT * FROM accounts WHERE id = ?", (row["account_id"],)).fetchone()
    if account is None or account["status"] != "active":
        raise ApiError(403, "bad_ticket", text("account_inactive"))
    host = hosting.of(conn, server)
    if host is not None and hosting.is_banned(conn, server["id"], account["id"]):  # inzwischen gesperrt
        raise ApiError(403, "server_banned", text("server_banned"))
    if playing_elsewhere(conn, account["id"], row["instance"]):
        raise ApiError(409, "already_playing", text("already_playing"))
    redeemed_by = f"server:{server['id']}" if server is not None else "inoffiziell"
    conn.execute("UPDATE join_tickets SET used_at = ?, redeemed_by = ? WHERE ticket_hash = ?", (t, redeemed_by, row["ticket_hash"]))
    # Ab jetzt gilt das Konto als anwesend, auch bevor der erste Herzschlag kommt.
    beat(conn, account["id"], row["instance"], row["server_addr"], timeout=JOIN_GRACE)
    if server is not None:
        conn.execute("UPDATE servers SET last_seen_at = ? WHERE id = ?", (t, server["id"]))
    # account_number trägt für 3.0-Server ebenfalls die Spieler-ID: die alte Nummer verlässt den Dienst nicht mehr.
    answer = {
        "account_number": account["player_id"],
        "player_id": account["player_id"],
        "display_name": account["display_name"],
        "official_server": bool(server is not None and server["official"]),
    }
    if host is not None:  # nur dem Server mit dauerhaftem Schlüssel: Dieser Spieler darf hier rauswerfen und sperren
        answer["owner"] = host["owner_id"] == account["id"]
    return answer


def beat(conn: sqlite3.Connection, account_id: int, instance: str, server_addr: str | None,
         interval: int | None = None, timeout: int | None = None) -> None:
    """Herzschlag des Clients; server_addr None = nicht mehr verbunden. interval: so oft meldet er sich
    (fehlt bei Spielen bis 3.2). timeout: feste Frist statt MISSED_BEATS Herzschlägen."""
    if server_addr is None:
        conn.execute("DELETE FROM presence WHERE account_id = ? AND instance = ?", (account_id, instance))
        return
    t = db.now()
    gone_at = t + (timeout or MISSED_BEATS * (interval or OLD_BEAT_SECONDS))
    conn.execute(
        "INSERT INTO presence (account_id, instance, server_addr, last_beat, gone_at) VALUES (?, ?, ?, ?, ?) "
        "ON CONFLICT(account_id) DO UPDATE SET instance = excluded.instance, server_addr = excluded.server_addr, "
        "last_beat = excluded.last_beat, gone_at = excluded.gone_at",
        (account_id, instance, servers.normalize_addr(server_addr), t, gone_at),
    )


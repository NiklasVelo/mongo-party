"""Private Runden mit Einladungscode (docs/private-runden.md).

Der Spieler bestellt eine Runde und bekommt sofort einen Code. Der Verwalter auf dem Spielserver fragt laufend nach
(sync), startet je Bestellung einen Serverprozess und meldet Port und Spielerzahl. Wer den Code hat, bekommt vom Dienst
Adresse und Einmal-Ticket; das Ticket gilt nur in dieser Runde. Der Code geht nie über die Spielverbindung."""
from __future__ import annotations

import secrets
import sqlite3

from . import db, joining, servers
from .errors import ApiError
from .messages import text

# Ohne Vokale (keine Wörter) und ohne alles, was sich verwechseln lässt. 24^8 ≈ 1,1 * 10^11 Codes.
ALPHABET = "BCDFGHJKMNPQRSTVWXYZ3479"
CODE_LENGTH = 8
# Falsch abgelesen: kommt im Code nicht vor, sieht aber so aus wie
LOOKALIKES = str.maketrans({"8": "B", "6": "G", "5": "S", "2": "Z", "0": "Q", "O": "Q", "U": "V", "A": "4", "E": "3"})

MAX_PLAYERS = 12                       # wie NetworkManager.MAX_PLAYERS im Spiel
HOST_GONE = 20                         # so lange nichts vom Verwalter gehört: nicht erreichbar
START_SECONDS = 60                     # so lange darf ein Start höchstens dauern
MAX_LIVE_PER_ACCOUNT = 2
MAX_PER_HOUR = 12                      # je Konto
KEEP_ENDED = 24 * 3600                 # so lange heißt es noch „beendet“ statt „gibt es nicht“


def new_code() -> str:
    return "".join(secrets.choice(ALPHABET) for _ in range(CODE_LENGTH))


def format_code(code: str) -> str:
    return code[:4] + "-" + code[4:]


def normalize_code(raw: str) -> str | None:
    """'k7mq 4xpt' -> 'K7MQ4XPT', None = kann kein Code sein."""
    code = "".join(ch for ch in raw.upper() if ch not in " -–_.").translate(LOOKALIKES)
    return code if len(code) == CODE_LENGTH and all(ch in ALPHABET for ch in code) else None


# --- Für Spieler ----------------------------------------------------------------------------

def _online_hosts(conn: sqlite3.Connection) -> list[sqlite3.Row]:
    """Erreichbare Verwalter mit freien Plätzen (free), der leerste zuerst."""
    return conn.execute(
        "SELECT h.*, h.max_rounds - (SELECT COUNT(*) FROM rounds r WHERE r.server_id = h.server_id AND r.state != 'ended') "
        "AS free FROM round_hosts h JOIN servers s ON s.id = h.server_id "
        "WHERE s.official = 1 AND h.max_rounds > 0 AND h.last_seen_at > ? ORDER BY free DESC, h.server_id",
        (db.now() - HOST_GONE,)).fetchall()


def status(conn: sqlite3.Connection, account_id: int) -> dict:
    """Gibt es private Runden gerade? code: die eigene laufende Runde ("" = keine), z. B. nach einem Absturz."""
    hosts = _online_hosts(conn)
    own = conn.execute("SELECT code FROM rounds WHERE owner_id = ? AND state != 'ended' ORDER BY created_at DESC, rowid DESC",
                       (account_id,)).fetchone()
    return {"available": bool(hosts), "free": sum(max(0, h["free"]) for h in hosts),
            "code": format_code(own["code"]) if own and hosts else ""}


def create(conn: sqlite3.Connection, account_id: int, limited: bool = True) -> dict:
    t = db.now()
    conn.execute("DELETE FROM rounds WHERE state = 'ended' AND ended_at < ?", (t - KEEP_ENDED,))
    hosts = _online_hosts(conn)
    if not hosts:
        raise ApiError(503, "rounds_offline", text("rounds_offline"))
    if limited:
        live = conn.execute("SELECT COUNT(*) FROM rounds WHERE owner_id = ? AND state != 'ended'", (account_id,)).fetchone()[0]
        if live >= MAX_LIVE_PER_ACCOUNT:
            raise ApiError(409, "too_many_rounds", text("too_many_rounds", MAX_LIVE_PER_ACCOUNT))
        recent = conn.execute("SELECT COUNT(*) FROM rounds WHERE owner_id = ? AND created_at > ?",
                              (account_id, t - 3600)).fetchone()[0]
        if recent >= MAX_PER_HOUR:
            raise ApiError(429, "rounds_slow_down", text("rounds_slow_down"))
    if hosts[0]["free"] <= 0:
        raise ApiError(409, "rounds_full", text("rounds_full"))
    code = new_code()
    while conn.execute("SELECT 1 FROM rounds WHERE code = ?", (code,)).fetchone():
        code = new_code()
    conn.execute("INSERT INTO rounds (id, code, server_id, owner_id, state, created_at) VALUES (?, ?, ?, ?, 'requested', ?)",
                 (secrets.token_hex(12), code, hosts[0]["server_id"], account_id, t))
    return {"code": format_code(code), "state": "starting"}


def find(conn: sqlite3.Connection, raw_code: str) -> sqlite3.Row | None:
    code = normalize_code(raw_code)
    return conn.execute("SELECT r.*, h.address, h.last_seen_at FROM rounds r JOIN round_hosts h ON h.server_id = r.server_id "
                        "WHERE r.code = ?", (code,)).fetchone() if code else None


def join(conn: sqlite3.Connection, row: sqlite3.Row, account_id: int, instance: str) -> dict:
    """Startet die Runde noch: state "starting" (das Spiel fragt gleich wieder). Sonst Adresse und Ticket."""
    if row["state"] == "ended":
        if row["reason"] in ("failed", "timeout"):
            raise ApiError(410, "round_failed", text("round_failed"))
        raise ApiError(410, "round_ended", text("round_ended"))
    if row["last_seen_at"] <= db.now() - HOST_GONE:
        raise ApiError(503, "rounds_offline", text("rounds_offline"))
    if row["state"] != "open":
        return {"state": "starting", "code": format_code(row["code"])}
    server = servers.normalize_addr(f"{row['address']}:{row['port']}")
    # Wer nach einem Absturz zurückkommt, belegt seinen Platz noch: den vollen Server darf er trotzdem ansteuern.
    back = conn.execute("SELECT 1 FROM presence WHERE account_id = ? AND server_addr = ?", (account_id, server)).fetchone()
    if row["players"] >= MAX_PLAYERS and not back:
        raise ApiError(409, "round_full", text("round_full", MAX_PLAYERS))
    ticket = joining.new_ticket(conn, account_id, instance, server, row["server_id"], row["id"])
    return {"state": "open", "code": format_code(row["code"]), "address": row["address"], "port": row["port"], "ticket": ticket,
            "official": True}


# --- Für den Verwalter ----------------------------------------------------------------------

def _end(conn: sqlite3.Connection, round_id: str, reason: str) -> None:
    conn.execute("UPDATE rounds SET state = 'ended', reason = ?, players = 0, ended_at = ? WHERE id = ? AND state != 'ended'",
                 (reason[:20], db.now(), round_id))


def sync(conn: sqlite3.Connection, server_id: int, address: str, max_rounds: int, reported: list[dict]) -> dict:
    """Der Verwalter meldet alle seine Runden und erfährt, was er starten und beenden soll. Beliebig oft wiederholbar:
    Eine Bestellung steht so lange in start, bis er sie meldet. Was er nicht (mehr) kennt, ist beendet, z. B. nach
    einem Neustart."""
    t = db.now()
    conn.execute("INSERT INTO round_hosts (server_id, address, max_rounds, last_seen_at) VALUES (?, ?, ?, ?) "
                 "ON CONFLICT(server_id) DO UPDATE SET address = excluded.address, max_rounds = excluded.max_rounds, "
                 "last_seen_at = excluded.last_seen_at", (server_id, address, max_rounds, t))
    known = {r["id"]: r for r in conn.execute("SELECT * FROM rounds WHERE server_id = ? AND state != 'ended'", (server_id,))}
    stop, seen = [], set()
    for r in reported:
        seen.add(r["id"])
        old = known.get(r["id"])
        if r["state"] == "ended":
            _end(conn, r["id"], r["reason"] or "stopped")
        elif old is None:
            stop.append(r["id"])
        elif (old["state"], old["port"], old["players"]) != (r["state"], r["port"], r["players"]):
            conn.execute("UPDATE rounds SET state = ?, port = ?, players = ? WHERE id = ?",
                         (r["state"], r["port"], r["players"], r["id"]))
    start = []
    for r in known.values():
        if r["id"] in seen:
            continue
        if r["state"] != "requested":
            _end(conn, r["id"], "lost")
        elif r["created_at"] < t - START_SECONDS:
            _end(conn, r["id"], "timeout")
        else:
            start.append(r["id"])
    return {"start": start, "stop": stop}

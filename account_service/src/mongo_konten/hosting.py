"""Selbst betriebene Server für die Serverliste (docs/serverliste.md): Besitzer, Zugang, Einladungen, Sperren, Meldungen.

Der Server selbst darf nur sagen, dass er läuft (Version, Sprache, Spielerzahl), Spieler bei sich sperren und die eigenen Einstellungen
setzen (Einstellungsdatei des Serverpakets, docs/server-hosten.md). Alles andere stellt der Besitzer mit seinem Konto ein. Wer hinein darf, entscheidet der Dienst beim Ausstellen des Tickets (admit), nie der
Server und nie über die unverschlüsselte Spielverbindung. Was von Spielern oder Servern kommt, wird gesäubert (clean_title …)."""
from __future__ import annotations

import re
import secrets
import sqlite3
import unicodedata

from . import codes, db, security, servers
from .errors import ApiError
from .messages import text

KEY_PREFIX = "mongo-server-"           # daran erkennt der Dienst einen dauerhaften Schlüssel, auch einen ungültigen
REVOKED = "widerrufen-"                # statt des Hashes: passt zu keinem Schlüssel
SWITCH = "server_list"
MAX_PLAYERS = 12                       # wie NetworkManager.MAX_PLAYERS im Spiel
MIN_PLAYERS = 2                        # wie ServerConfig.MIN_PLAYERS
MAX_PER_ACCOUNT = 3
MAX_LISTED = 300
TITLE_MIN, TITLE_MAX = 3, 32
PASSWORD_MIN, PASSWORD_MAX = 4, 64
CODE_LENGTH = 10                       # länger als bei privaten Runden (8): So sind beide nicht zu verwechseln
MAX_INVITES = 20
INVITE_MAX_HOURS = 30 * 24
MAX_BANS = 1000
REPORT_REASONS = ("name", "behaviour", "cheating", "other")
NOTE_MAX = 200
REPORTS_PER_DAY = 10
ACCESS = ("public", "password", "invite")


# --- Säubern --------------------------------------------------------------------------------

def _clean(raw: str, limit: int) -> str:
    """Nur sichtbare Zeichen, kein BBCode, keine Türme aus Akzenten, eine Zeile."""
    out: list[str] = []
    marks = 0
    for ch in unicodedata.normalize("NFC", raw[:limit * 8]):
        kind = unicodedata.category(ch)
        if kind in ("Zs", "Zl", "Zp") or ch in "\t\r\n":
            ch = " "
        elif kind[0] == "C":           # Steuer- und unsichtbare Zeichen, Schreibrichtung, nicht vergebene
            continue
        marks = marks + 1 if kind[0] == "M" else 0
        if marks <= 2:
            out.append(ch)
    line = "".join(out).replace("[", "(").replace("]", ")")
    return " ".join(line.split())[:limit].strip()


def clean_title(raw: str) -> str:
    title = _clean(raw, TITLE_MAX)
    if sum(ch.isalnum() for ch in title) < TITLE_MIN:
        raise ApiError(422, "bad_title", text("server_title_short", TITLE_MIN))
    return title


def clean_version(raw: str) -> str:
    return raw if re.fullmatch(r"[0-9A-Za-z.+-]{1,24}", raw) else ""


def clean_language(raw: str) -> str:
    return raw if re.fullmatch(r"[a-z]{2,3}([_-][A-Za-z]{2,8})?", raw) else ""


# --- Schalter -------------------------------------------------------------------------------

def is_on(conn: sqlite3.Connection) -> bool:
    row = conn.execute("SELECT enabled FROM switches WHERE name = ?", (SWITCH,)).fetchone()
    return row is not None and bool(row["enabled"])


def switch(conn: sqlite3.Connection, on: bool, who: str) -> None:
    conn.execute("INSERT INTO switches (name, enabled) VALUES (?, ?) ON CONFLICT(name) DO UPDATE SET enabled = excluded.enabled",
                 (SWITCH, int(on)))
    db.audit(conn, who, "server_list", "an" if on else "aus")


def need_on(conn: sqlite3.Connection) -> None:
    if not is_on(conn):
        raise ApiError(503, "server_list_off", text("server_list_off"))


# --- Schlüssel und Besitz -------------------------------------------------------------------

_JOINED = "SELECT h.*, s.public_id, s.key_hash, s.last_seen_at, s.seen_ip, s.port, a.player_id AS owner_player_id, a.display_name AS owner_name, " \
          "a.status AS owner_status FROM hosted h JOIN servers s ON s.id = h.server_id JOIN accounts a ON a.id = h.owner_id "


def of(conn: sqlite3.Connection, server: sqlite3.Row | None) -> sqlite3.Row | None:
    """Einstellungen dieses Servers, None = keiner mit dauerhaftem Schlüssel (eigener oder namenloser fremder)."""
    return conn.execute(_JOINED + "WHERE h.server_id = ?", (server["id"],)).fetchone() if server is not None else None


def owned(conn: sqlite3.Connection, account_id: int, public_id: str) -> sqlite3.Row:
    row = conn.execute(_JOINED + "WHERE s.public_id = ? AND h.owner_id = ?", (public_id, account_id)).fetchone()
    if row is None:
        raise ApiError(404, "no_such_server", text("no_such_server"))
    return row


def check_key(conn: sqlite3.Connection, key: str | None, server: sqlite3.Row | None) -> None:
    """Ein dauerhafter Schlüssel, der nicht (mehr) gilt, darf nicht als namenloser Server durchgehen: Der hätte weder Passwort
    noch Sperren. Dasselbe gilt, wenn das Konto des Besitzers gesperrt ist."""
    if (key or "").startswith(KEY_PREFIX):
        host = of(conn, server)
        if host is None or host["owner_status"] != "active":
            raise ApiError(403, "bad_server_key", text("bad_server_key"))


def _new_key() -> str:
    return KEY_PREFIX + security.new_token()


def new_key(conn: sqlite3.Connection, row: sqlite3.Row, who: str) -> str:
    """Neuer Schlüssel, der alte gilt sofort nicht mehr. Nur jetzt im Klartext."""
    key = _new_key()
    _set_key(conn, row, security.token_hash(key))
    db.audit(conn, who, "server_key_new", row["public_id"])
    return key


def revoke_key(conn: sqlite3.Connection, row: sqlite3.Row, who: str) -> None:
    _set_key(conn, row, REVOKED + secrets.token_hex(16))
    db.audit(conn, who, "server_key_revoke", row["public_id"])


def _set_key(conn: sqlite3.Connection, row: sqlite3.Row, key_hash: str) -> None:
    """Der laufende Server ist damit abgehängt: nicht mehr in der Liste, offene Tickets weg."""
    conn.execute("UPDATE servers SET key_hash = ?, last_seen_at = 0 WHERE id = ?", (key_hash, row["server_id"]))
    _drop_tickets(conn, row["server_id"])


def _drop_tickets(conn: sqlite3.Connection, server_id: int) -> None:
    """Der Zugang hat sich geändert: Wer schon ein Ticket hat, aber noch nicht da ist, muss neu fragen."""
    conn.execute("DELETE FROM join_tickets WHERE server_id = ? AND used_at IS NULL", (server_id,))


def check_password(password: str) -> None:
    if len(password) < PASSWORD_MIN:
        raise ApiError(422, "bad_password", text("password_short", PASSWORD_MIN))
    if len(password) > PASSWORD_MAX:
        raise ApiError(422, "bad_password", text("password_long", PASSWORD_MAX))


def create(conn: sqlite3.Connection, account_id: int, title: str, access: str, pw_hash: str | None, guests: bool) -> tuple[sqlite3.Row, str]:
    """(Server, Schlüssel). pw_hash rechnet der Aufrufer vorher (nie in der Transaktion)."""
    need_on(conn)
    if conn.execute("SELECT COUNT(*) FROM hosted WHERE owner_id = ?", (account_id,)).fetchone()[0] >= MAX_PER_ACCOUNT:
        raise ApiError(409, "too_many_servers", text("too_many_servers", MAX_PER_ACCOUNT))
    title, t, key = clean_title(title), db.now(), _new_key()
    server_id = conn.execute("INSERT INTO servers (name, key_hash, addresses, official, created_at) VALUES (?, ?, '[]', 0, ?)",
                             ("selbst-" + secrets.token_hex(8), security.token_hash(key), t)).lastrowid
    conn.execute("INSERT INTO hosted (server_id, owner_id, title, access, pw_hash, guests, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
                 (server_id, account_id, title, access, pw_hash, int(guests and access == "public"), t))
    row = conn.execute(_JOINED + "WHERE h.server_id = ?", (server_id,)).fetchone()
    db.audit(conn, f"account:{account_id}", "server_create", f"{row['public_id']} {title}")
    return row, key


def update(conn: sqlite3.Connection, row: sqlite3.Row, title: str | None, access: str | None, pw_hash: str | None, guests: bool | None,
           who: str = "") -> None:
    """None = bleibt. Wechsel auf „Passwort“ braucht eines."""
    access = access or row["access"]
    pw_hash = (pw_hash or row["pw_hash"]) if access == "password" else None
    if access == "password" and pw_hash is None:
        raise ApiError(422, "bad_password", text("password_short", PASSWORD_MIN))
    guests = bool(row["guests"]) if guests is None else guests
    new_title = row["title"] if title is None else clean_title(title)
    conn.execute("UPDATE hosted SET title = ?, access = ?, pw_hash = ?, guests = ? WHERE server_id = ?",
                 (new_title, access, pw_hash, int(guests and access == "public"), row["server_id"]))
    if (access, pw_hash) != (row["access"], row["pw_hash"]):
        _drop_tickets(conn, row["server_id"])
    if new_title != row["title"]:
        db.audit(conn, who or f"account:{row['owner_id']}", "server_title", f"{row['public_id']} {new_title}")


def delete(conn: sqlite3.Connection, row: sqlite3.Row, who: str) -> None:
    conn.execute("DELETE FROM hosted WHERE server_id = ?", (row["server_id"],))  # zuerst, sonst hält ihn der Trigger fest
    conn.execute("DELETE FROM servers WHERE id = ?", (row["server_id"],))
    db.audit(conn, who, "server_delete", f"{row['public_id']} {row['title']}")


def forget_account(conn: sqlite3.Connection, account_id: int) -> None:
    """Konto gelöscht: seine Server, Sperren und Meldungen auch."""
    for row in conn.execute(_JOINED + "WHERE h.owner_id = ?", (account_id,)).fetchall():
        delete(conn, row, f"account:{account_id}")
    conn.execute("DELETE FROM server_bans WHERE account_id = ?", (account_id,))
    conn.execute("DELETE FROM server_reports WHERE account_id = ?", (account_id,))


# --- Meldung des Servers --------------------------------------------------------------------

def announced(conn: sqlite3.Connection, host: sqlite3.Row, before: sqlite3.Row, version: str, language: str, players: int,
              max_players: int = MAX_PLAYERS) -> None:
    """Nach servers.announce. before: Zeile in servers davor."""
    conn.execute("UPDATE hosted SET version = ?, language = ?, players = ?, max_players = ? WHERE server_id = ?",
                 (clean_version(version), clean_language(language), max(0, min(players, MAX_PLAYERS)),
                  max(MIN_PLAYERS, min(max_players, MAX_PLAYERS)), host["server_id"]))
    if (before["seen_ip"], before["port"]) != (host["seen_ip"], host["port"]):
        conn.execute("UPDATE hosted SET reachable = NULL, checked_at = NULL WHERE server_id = ?", (host["server_id"],))


def closed(conn: sqlite3.Connection, server_id: int) -> None:
    """Der Server hört auf: sofort aus der Liste."""
    conn.execute("UPDATE servers SET last_seen_at = 0 WHERE id = ?", (server_id,))
    conn.execute("UPDATE hosted SET players = 0 WHERE server_id = ?", (server_id,))


# --- Zugang ---------------------------------------------------------------------------------

def by_code(conn: sqlite3.Connection, raw: str) -> sqlite3.Row | None:
    """Server (Zeile aus servers) zu einem gültigen Einladungscode. Ausgeschaltet gibt es keine Einladungen."""
    code = codes.normalize(raw, CODE_LENGTH)
    if code is None or not is_on(conn):
        return None
    return conn.execute("SELECT s.* FROM server_invites i JOIN servers s ON s.id = i.server_id WHERE i.code = ? AND i.expires_at > ?",
                        (code, db.now())).fetchone()


def is_banned(conn: sqlite3.Connection, server_id: int, account_id: int) -> bool:
    return conn.execute("SELECT 1 FROM server_bans WHERE server_id = ? AND account_id = ?", (server_id, account_id)).fetchone() is not None


def needs_password(conn: sqlite3.Connection, host: sqlite3.Row | None, account_id: int, invited: bool) -> bool:
    """Darf dieses Konto auf den Server? Sagt, ob dafür noch das Passwort zu prüfen ist, sonst Fehler oder Ja.
    invited: Es kam mit einem gültigen Code für genau diesen Server. Der ersetzt das Passwort, hebt aber keine Sperre auf."""
    if host is None:                   # eigene und namenlose fremde Server: wie immer
        return False
    if host["owner_status"] != "active":
        raise ApiError(404, "unknown_server", text("unknown_server"))
    if host["owner_id"] == account_id:
        return False
    if is_banned(conn, host["server_id"], account_id):
        raise ApiError(403, "server_banned", text("server_banned"))
    if invited or host["access"] == "public":
        return False
    if host["access"] == "invite":
        raise ApiError(403, "invite_required", text("invite_required"))
    return True


# --- Einladungen ----------------------------------------------------------------------------

def invites(conn: sqlite3.Connection, server_id: int) -> list[dict]:
    return [{"id": r["id"], "code": codes.pretty(r["code"]), "expires_at": r["expires_at"]} for r in
            conn.execute("SELECT * FROM server_invites WHERE server_id = ? AND expires_at > ? ORDER BY id DESC", (server_id, db.now()))]


def invite(conn: sqlite3.Connection, server_id: int, hours: int) -> dict:
    need_on(conn)
    t = db.now()
    conn.execute("DELETE FROM server_invites WHERE expires_at <= ?", (t,))
    if conn.execute("SELECT COUNT(*) FROM server_invites WHERE server_id = ?", (server_id,)).fetchone()[0] >= MAX_INVITES:
        raise ApiError(409, "too_many_invites", text("too_many_invites", MAX_INVITES))
    code = codes.new(CODE_LENGTH)
    while conn.execute("SELECT 1 FROM server_invites WHERE code = ?", (code,)).fetchone():
        code = codes.new(CODE_LENGTH)
    conn.execute("INSERT INTO server_invites (server_id, code, created_at, expires_at) VALUES (?, ?, ?, ?)",
                 (server_id, code, t, t + hours * 3600))
    return invites(conn, server_id)[0]


def revoke_invite(conn: sqlite3.Connection, server_id: int, invite_id: int) -> None:
    conn.execute("DELETE FROM server_invites WHERE server_id = ? AND id = ?", (server_id, invite_id))
    _drop_tickets(conn, server_id)


# --- Sperren --------------------------------------------------------------------------------

def ban(conn: sqlite3.Connection, host: sqlite3.Row, player_id: str, who: str) -> None:
    account = conn.execute("SELECT * FROM accounts WHERE player_id = ?", (player_id.strip().lower(),)).fetchone()
    if account is None or account["status"] == "deleted":
        raise ApiError(404, "unknown_account", text("unknown_account"))
    if account["id"] == host["owner_id"]:
        raise ApiError(409, "own_server", text("own_server"))
    if conn.execute("SELECT COUNT(*) FROM server_bans WHERE server_id = ?", (host["server_id"],)).fetchone()[0] >= MAX_BANS:
        raise ApiError(409, "too_many_bans", text("too_many_bans", MAX_BANS))
    conn.execute("INSERT OR IGNORE INTO server_bans (server_id, account_id, created_at) VALUES (?, ?, ?)",
                 (host["server_id"], account["id"], db.now()))
    conn.execute("DELETE FROM join_tickets WHERE server_id = ? AND account_id = ? AND used_at IS NULL", (host["server_id"], account["id"]))
    db.audit(conn, who, "server_ban", f"{host['public_id']} {account['player_id']}")


def unban(conn: sqlite3.Connection, host: sqlite3.Row, player_id: str) -> None:
    conn.execute("DELETE FROM server_bans WHERE server_id = ? AND account_id = (SELECT id FROM accounts WHERE player_id = ?)",
                 (host["server_id"], player_id.strip().lower()))


def bans(conn: sqlite3.Connection, server_id: int) -> list[dict]:
    return [dict(r) for r in conn.execute(
        "SELECT a.player_id, a.display_name AS name, b.created_at AS at FROM server_bans b JOIN accounts a ON a.id = b.account_id "
        "WHERE b.server_id = ? ORDER BY b.created_at DESC, a.id", (server_id,))]


# --- Melden und Ausblenden ------------------------------------------------------------------

def report(conn: sqlite3.Connection, account_id: int, public_id: str, reason: str, note: str) -> None:
    need_on(conn)
    host = conn.execute(_JOINED + "WHERE s.public_id = ?", (public_id,)).fetchone()
    if host is None:
        raise ApiError(404, "unknown_server", text("unknown_server"))
    if host["owner_id"] == account_id:
        raise ApiError(409, "own_server", text("own_server"))
    t = db.now()
    others = conn.execute("SELECT COUNT(*) FROM server_reports WHERE account_id = ? AND created_at > ? AND server_id != ?",
                          (account_id, t - 86400, host["server_id"])).fetchone()[0]
    if others >= REPORTS_PER_DAY:
        raise ApiError(429, "report_limit", text("report_limit"))
    conn.execute("INSERT OR REPLACE INTO server_reports (server_id, account_id, reason, note, title, created_at) VALUES (?, ?, ?, ?, ?, ?)",
                 (host["server_id"], account_id, reason, _clean(note, NOTE_MAX), host["title"], t))


def hide(conn: sqlite3.Connection, public_id: str, hidden: bool, who: str) -> None:
    n = conn.execute("UPDATE hosted SET hidden_at = ? WHERE server_id = (SELECT id FROM servers WHERE public_id = ?)",
                     (db.now() if hidden else None, public_id)).rowcount
    if not n:
        raise ApiError(404, "no_such_server", text("no_such_server"))
    db.audit(conn, who, "server_hide" if hidden else "server_show", public_id)


def clear_reports(conn: sqlite3.Connection, public_id: str, who: str) -> None:
    conn.execute("DELETE FROM server_reports WHERE server_id = (SELECT id FROM servers WHERE public_id = ?)", (public_id,))
    db.audit(conn, who, "server_reports_clear", public_id)


# --- Ansichten ------------------------------------------------------------------------------

def _online(r: sqlite3.Row) -> bool:
    return (r["last_seen_at"] or 0) > db.now() - servers.FOREIGN_GONE


def _entry(r: sqlite3.Row) -> dict:
    """Was jeder sieht. Ohne Adresse und ohne Besitzer: Die Adresse gibt es erst mit dem Ticket."""
    return {"server_id": r["public_id"], "title": r["title"], "access": r["access"], "version": r["version"], "language": r["language"],
            "players": r["players"], "max_players": r["max_players"], "reachable": None if r["reachable"] is None else bool(r["reachable"])}


def listing(conn: sqlite3.Connection, account_id: int) -> dict:
    """Die Liste: läuft gerade, nicht ausgeblendet, nicht „nur mit Einladung“. Zuerst, was erreichbar ist und wo gespielt wird."""
    if not is_on(conn):
        return {"available": False, "servers": [], "more": False}
    rows = conn.execute(
        _JOINED + "WHERE s.last_seen_at > ? AND h.hidden_at IS NULL AND h.access != 'invite' AND a.status = 'active' "
        "AND NOT EXISTS (SELECT 1 FROM server_bans b WHERE b.server_id = h.server_id AND b.account_id = ?) "
        "ORDER BY COALESCE(h.reachable, 0) DESC, h.players DESC, h.server_id LIMIT ?",
        (db.now() - servers.FOREIGN_GONE, account_id, MAX_LISTED + 1)).fetchall()
    return {"available": True, "servers": [_entry(r) | {"mine": r["owner_id"] == account_id} for r in rows[:MAX_LISTED]],
            "more": len(rows) > MAX_LISTED}


def owner_view(r: sqlite3.Row) -> dict:
    return _entry(r) | {"guests": bool(r["guests"]), "online": _online(r), "hidden": r["hidden_at"] is not None,
                        "has_key": not r["key_hash"].startswith(REVOKED), "created_at": r["created_at"]}


def mine(conn: sqlite3.Connection, account_id: int) -> dict:
    rows = conn.execute(_JOINED + "WHERE h.owner_id = ? ORDER BY h.server_id", (account_id,)).fetchall()
    return {"available": is_on(conn), "servers": [owner_view(r) for r in rows], "max": MAX_PER_ACCOUNT}


def admin_view(conn: sqlite3.Connection) -> dict:
    """Alle selbst betriebenen Server, gemeldete zuerst."""
    found: dict[int, list[dict]] = {}
    for r in conn.execute("SELECT r.*, a.player_id, a.display_name FROM server_reports r JOIN accounts a ON a.id = r.account_id "
                          "ORDER BY r.created_at DESC"):
        found.setdefault(r["server_id"], []).append({"reason": r["reason"], "note": r["note"], "title": r["title"], "at": r["created_at"],
                                                     "player_id": r["player_id"], "name": r["display_name"]})
    items = [_entry(r) | {"online": _online(r), "hidden": r["hidden_at"] is not None, "guests": bool(r["guests"]),
                          "owner": r["owner_name"], "owner_id": r["owner_player_id"], "created_at": r["created_at"],
                          "last_seen_at": r["last_seen_at"] or None, "reports": found.get(r["server_id"], [])}
             for r in conn.execute(_JOINED + "ORDER BY h.server_id")]
    items.sort(key=lambda s: (-len(s["reports"]), not s["online"]))
    return {"enabled": is_on(conn), "servers": items}

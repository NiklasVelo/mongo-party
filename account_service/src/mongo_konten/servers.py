"""Welcher Server ist das? Jeder hat eine öffentliche Kennung (public_id), jedes Beitritts-Ticket gilt für genau eine.

Eigene Server (official = 1) legt nur der Admin an (server-neu). Fremde (Host-Modus, selbst betriebene) melden sich mit
einem selbst gewürfelten Schlüssel an und sind immer official = 0: Der Dienst nimmt von ihnen nichts an, was Münzen,
Fortschritt oder Rekorde ändert (api.require_official). Fremde mit dauerhaftem Schlüssel gehören einem Konto (hosting.py), sie
bleiben auch ohne Meldung bestehen.

Der Spieler sagt, wohin er verbindet; der Server sagt nur seinen Port. Seine Adresse sieht der Dienst selbst. Könnte ein
Server seine Kennung oder Adresse frei behaupten, gäbe sich ein böser als ein anderer aus und reichte das Ticket weiter."""
from __future__ import annotations

import ipaddress
import json
import secrets
import sqlite3

from . import db, security
from .errors import ApiError
from .messages import text

ANNOUNCE_SECONDS = 30          # so oft melden sich fremde Server
FOREIGN_GONE = 100             # so lange nichts gehört: nicht mehr da
FOREIGN_KEEP = 3600            # danach vergessen
MAX_FOREIGN_PER_NET = 20       # gleichzeitig, je Anschluss
MAX_LOCAL = 16
MAX_ADDR = 100

Ip = ipaddress.IPv4Address | ipaddress.IPv6Address


def normalize_addr(raw: str) -> str:
    """'Halluzinator.de:7777 ' -> 'halluzinator.de:7777'; ohne Port -> :7777."""
    addr = raw.strip().lower()
    if ":" not in addr.rsplit("]", 1)[-1]:
        addr += ":7777"
    if not addr or len(addr) > MAX_ADDR or any(ch.isspace() for ch in addr):
        raise ApiError(422, "bad_server", text("bad_server"))
    return addr


def parse_ip(raw: str) -> Ip | None:
    try:
        ip = ipaddress.ip_address(raw.strip().strip("[]").split("%")[0])
    except ValueError:
        return None
    return getattr(ip, "ipv4_mapped", None) or ip


def net(ip: Ip) -> str:
    """Der Anschluss: bei IPv4 die Adresse, bei IPv6 das /64 (dort hat jedes Gerät eine eigene)."""
    return str(ip if ip.version == 4 else ipaddress.ip_network((ip, 64), strict=False))


def by_key(conn: sqlite3.Connection, key: str | None) -> sqlite3.Row | None:
    if not key:
        return None
    return conn.execute("SELECT * FROM servers WHERE key_hash = ?", (security.token_hash(key),)).fetchone()


def add_official(conn: sqlite3.Connection, name: str, addresses: list[str]) -> str:
    """Eigenen Server anlegen; liefert den Schlüssel (nur einmal sichtbar)."""
    if not addresses:
        raise ApiError(422, "no_address", text("no_address"))
    key = secrets.token_urlsafe(32)
    conn.execute(
        "INSERT INTO servers (name, key_hash, addresses, official, created_at) VALUES (?, ?, ?, 1, ?)",
        (name, security.token_hash(key), json.dumps([normalize_addr(a) for a in addresses]), db.now()),
    )
    db.audit(conn, "admin", "server_add", name)
    return key


def announce(conn: sqlite3.Connection, key: str, client_ip: str, port: int, local: list[str]) -> sqlite3.Row:
    """Ein Server meldet sich (alle ANNOUNCE_SECONDS). Unbekannter Schlüssel = neuer fremder Server."""
    seen = parse_ip(client_ip)
    if seen is None:
        raise ApiError(422, "bad_server", text("bad_server"))
    t = db.now()
    known = by_key(conn, key)
    if known is not None and known["official"]:  # eigener: Seine Adressen stehen fest, hier ist nichts zu ändern
        return known
    ips = {ip for ip in map(parse_ip, local[:MAX_LOCAL]) if ip is not None}
    # Öffentliche Adressen darf er nur am eigenen Anschluss nennen
    local_ips = json.dumps(sorted(str(ip) for ip in ips if not ip.is_global or net(ip) == net(seen)))
    if known is None or known["seen_ip"] != str(seen) or known["port"] != port or (known["last_seen_at"] or 0) < t - FOREIGN_GONE:
        # Vergessen, was lange weg ist, und denselben Rechner vor einem Neustart. Die mit Besitzer bleiben (Trigger hosted_stays).
        conn.execute("DELETE FROM servers WHERE official = 0 AND key_hash != ? AND "
                     "(last_seen_at < ? OR (seen_ip = ? AND port = ? AND local_ips = ?))",
                     (security.token_hash(key), t - FOREIGN_KEEP, str(seen), port, local_ips))
        count = conn.execute("SELECT COUNT(*) FROM servers WHERE official = 0 AND seen_net = ? AND key_hash != ? AND "
                             "(last_seen_at > ? OR id NOT IN (SELECT server_id FROM hosted))",
                             (net(seen), security.token_hash(key), t - FOREIGN_GONE)).fetchone()[0]
        if count >= MAX_FOREIGN_PER_NET:
            raise ApiError(503, "busy", text("busy"))
    if known is None:
        conn.execute("INSERT INTO servers (name, key_hash, addresses, official, created_at) VALUES (?, ?, '[]', 0, ?)",
                     ("fremd-" + secrets.token_hex(8), security.token_hash(key), t))
    conn.execute("UPDATE servers SET seen_ip = ?, seen_net = ?, port = ?, local_ips = ?, last_seen_at = ? WHERE key_hash = ?",
                 (str(seen), net(seen), port, local_ips, t, security.token_hash(key)))
    row = by_key(conn, key)
    assert row is not None
    return row


def by_public_id(conn: sqlite3.Connection, public_id: str) -> sqlite3.Row | None:
    """Fremde nur, solange sie sich melden."""
    return conn.execute("SELECT * FROM servers WHERE public_id = ? AND (official = 1 OR last_seen_at > ?)",
                        (public_id, db.now() - FOREIGN_GONE)).fetchone()


def address_of(server: sqlite3.Row) -> tuple[str, int]:
    """(Rechner, Port), unter denen ihn jeder erreicht."""
    if not server["official"]:
        return server["seen_ip"], server["port"]
    host, port = json.loads(server["addresses"])[0].rsplit(":", 1)
    return host.strip("[]"), int(port)


def by_address(conn: sqlite3.Connection, addr: str, ip: str | None, client_ip: str) -> sqlite3.Row | None:
    """Der Server, zu dem ein Spieler verbinden will. addr: eingetippt, normalisiert. ip: wohin das Spiel wirklich
    verbindet (fehlt bei alten Spielen). None = unbekannt oder nicht eindeutig: dann gibt es kein Ticket."""
    host, _, port = addr.rpartition(":")
    target = parse_ip(ip if ip is not None else host)
    wanted = {addr, f"{target}:{port}"}
    # Nach einem Schlüsselwechsel (server-neu mit derselben Adresse) gilt der neueste Eintrag
    for r in conn.execute("SELECT * FROM servers WHERE official = 1 ORDER BY id DESC"):
        if wanted & set(json.loads(r["addresses"])):
            return r
    if target is None or not port.isdigit():
        return None
    me = parse_ip(client_ip)
    rows = conn.execute("SELECT * FROM servers WHERE official = 0 AND port = ? AND last_seen_at > ? AND (seen_ip = ? OR seen_net IN (?, ?))",
                        (int(port), db.now() - FOREIGN_GONE, str(target), net(target), net(me) if me else "")).fetchall()
    found = [r for r in rows if _is_at(r, target, me)]
    if len(found) > 1:  # Wer einen Besitzer hat, geht vor: Ein namenloser am selben Anschluss soll ihn nicht verdecken
        hosted = {r["server_id"] for r in conn.execute("SELECT server_id FROM hosted")}
        found = [r for r in found if r["id"] in hosted]
    return found[0] if len(found) == 1 else None


def _is_at(server: sqlite3.Row, target: Ip, me: Ip | None) -> bool:
    if str(target) == server["seen_ip"]:
        return True
    at_home = me is not None and net(me) == server["seen_net"]
    if target.is_loopback:
        return at_home
    # Adressen im Heimnetz gibt es überall: Sie gelten nur für Spieler am selben Anschluss
    return str(target) in json.loads(server["local_ips"]) and (target.is_global or at_home)

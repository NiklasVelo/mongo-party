"""Schutz vor Massen-Registrierung und Passwort-Raten. Im Testmodus aus."""
from __future__ import annotations

import sqlite3

from . import db
from .errors import ApiError
from .messages import text

REGISTER_PER_IP_PER_DAY = 10
DAY = 86400
# Login-Bremse: ab so vielen Fehlversuchen muss man warten; die Wartezeit verdoppelt sich je
# weiterem Fehlversuch, höchstens MAX_DELAY. Nie ganz gesperrt.
FAIL_FREE_ACCOUNT = 5          # je IP + Konto
FAIL_FREE_IP = 30              # je IP über alle Konten
BASE_DELAY = 2
MAX_DELAY = 15 * 60
FAIL_FORGET = 24 * 3600        # Zähler verfällt nach einem Tag ohne Fehlversuch
# Wiederherstellung (Code statt Passwort): strenger, Wartezeit bis 1 h, dazu je Konto über alle IPs eine
# Pause nach REC_ACCOUNT_MAX Fehlversuchen in 24 h. Der Login mit Passwort bleibt dabei möglich.
REC_FREE_USER = 3              # je IP + Benutzername
REC_FREE_IP = 10               # je IP
REC_MAX_DELAY = 3600
REC_ACCOUNT_MAX = 20
REC_ACCOUNT_PAUSE = 24 * 3600


def check_register(conn: sqlite3.Connection, ip: str) -> None:
    t = db.now()
    allowed = conn.execute("SELECT 1 FROM register_allow WHERE ip = ? AND until_at > ?", (ip, t)).fetchone()
    if allowed:
        return
    count = conn.execute("SELECT COUNT(*) FROM register_log WHERE ip = ? AND created_at > ?", (ip, t - DAY)).fetchone()[0]
    if count >= REGISTER_PER_IP_PER_DAY:
        raise ApiError(429, "register_limit", text("register_limit"))


def log_register(conn: sqlite3.Connection, ip: str) -> None:
    conn.execute("INSERT INTO register_log (ip, created_at) VALUES (?, ?)", (ip, db.now()))


def _keys(ip: str, who: str) -> list[tuple[str, int, int]]:
    """who: "user:<Benutzername klein>" oder (Phase A) "acct:<Nummer>"."""
    return [(f"ip:{ip}|{who}", FAIL_FREE_ACCOUNT, MAX_DELAY), (f"ip:{ip}", FAIL_FREE_IP, MAX_DELAY)]


def _rec_keys(ip: str, who: str) -> list[tuple[str, int, int]]:
    """who: "user:<key>" oder "code" (Wiederherstellung ohne Benutzernamen)."""
    return [(f"rec:ip:{ip}|{who}", REC_FREE_USER, REC_MAX_DELAY), (f"rec:ip:{ip}", REC_FREE_IP, REC_MAX_DELAY)]


def _delay(count: int, free: int, max_delay: int = MAX_DELAY) -> int:
    if count < free:
        return 0
    return min(max_delay, BASE_DELAY * 2 ** (count - free))


def _check(conn: sqlite3.Connection, keys: list[tuple[str, int, int]], forget: int = FAIL_FORGET) -> None:
    """Wirft 429 mit Retry-After, wenn seit dem letzten Fehlversuch noch nicht lange genug gewartet wurde."""
    t = db.now()
    wait = 0
    for key, free, max_delay in keys:
        row = conn.execute("SELECT count, last_at FROM login_fail WHERE key = ?", (key,)).fetchone()
        if not row or t - row["last_at"] > forget:
            continue
        wait = max(wait, row["last_at"] + _delay(row["count"], free, max_delay) - t)
    if wait > 0:
        raise ApiError(429, "slow_down", text("slow_down", wait), {"Retry-After": str(wait)})


# Anmelden und Wiederherstellen prüfen das Passwort außerhalb der Transaktion. Damit gleichzeitige Versuche nicht alle an
# der Bremse vorbeikommen, zählt jeder schon vor dem Prüfen als Fehlversuch (start_…) und wird erst zurückgenommen,
# wenn das Passwort stimmt (…_ok). Bricht der Dienst dazwischen ab, bleibt er gezählt.
Attempt = list[tuple[str, int, int]]   # je Zähler: Schlüssel, Zeit dieses Versuchs, Zeit des Fehlversuchs davor


def _start(conn: sqlite3.Connection, keys: list[str]) -> Attempt:
    """Aufrufer hält die Transaktion und hat gerade die Bremse geprüft."""
    t = db.now()
    attempt = []
    for key in keys:
        row = conn.execute("SELECT last_at FROM login_fail WHERE key = ?", (key,)).fetchone()
        attempt.append((key, t, row["last_at"] if row else t))
    _count(conn, keys)
    return attempt


def _take_back(conn: sqlite3.Connection, attempt: Attempt) -> None:
    """Nur diesen einen Versuch zurücknehmen, andere Fehlversuche bleiben stehen."""
    for key, at, before in attempt:
        conn.execute("UPDATE login_fail SET count = count - 1, last_at = CASE WHEN last_at = ? THEN ? ELSE last_at END "
                     "WHERE key = ?", (at, before, key))
        conn.execute("DELETE FROM login_fail WHERE key = ? AND count <= 0", (key,))


def _count(conn: sqlite3.Connection, keys: list[str], forget: int = FAIL_FORGET) -> None:
    t = db.now()
    for key in keys:
        conn.execute(
            "INSERT INTO login_fail (key, count, last_at) VALUES (?, 1, ?) "
            "ON CONFLICT(key) DO UPDATE SET count = CASE WHEN ? - last_at > ? THEN 1 ELSE count + 1 END, last_at = ?",
            (key, t, t, forget, t),
        )


def start_login(conn: sqlite3.Connection, ip: str, who: str) -> Attempt:
    """Vor dem Prüfen des Passworts, in einer Transaktion: 429 oder als Fehlversuch zählen."""
    keys = _keys(ip, who)
    _check(conn, keys)
    return _start(conn, [k for k, _, _ in keys])


def login_ok(conn: sqlite3.Connection, ip: str, who: str, attempt: Attempt) -> None:
    _take_back(conn, attempt)
    conn.execute("DELETE FROM login_fail WHERE key = ?", (f"ip:{ip}|{who}",))


# Bestätigung mit dem Passwort trotz gültiger Sitzung (Passwort ändern, neuer Code, Konto löschen). Gezählt wird je Sitzung, egal
# von welchem Anschluss: Wer eine Sitzung gestohlen hat, bekommt ohne das Passwort keine zweite. Bewusst nicht je Konto, sonst
# sperrte der Dieb den Besitzer aus. Der meldet sich neu an und hat mit der neuen Sitzung einen frischen Zähler; ändert er
# das Passwort, endet die gestohlene. Der Zähler je Anschluss ist derselbe wie beim Anmelden.
# Schlüssel ist der Hash des Tokens, nicht die Nummer der Sitzung: SQLite vergibt die Nummer einer gelöschten neu.

def _session_key(token_hash: str) -> str:
    return f"session:{token_hash}"


def start_confirm(conn: sqlite3.Connection, ip: str, token_hash: str) -> Attempt:
    """Wie start_login."""
    keys = [(_session_key(token_hash), FAIL_FREE_ACCOUNT, MAX_DELAY), (f"ip:{ip}", FAIL_FREE_IP, MAX_DELAY)]
    _check(conn, keys)
    return _start(conn, [k for k, _, _ in keys])


def confirm_ok(conn: sqlite3.Connection, token_hash: str, attempt: Attempt) -> None:
    _take_back(conn, attempt)
    conn.execute("DELETE FROM login_fail WHERE key = ?", (_session_key(token_hash),))


def _check_recover(conn: sqlite3.Connection, ip: str, who: str, account_id: int | None) -> None:
    _check(conn, _rec_keys(ip, who))
    if account_id is None:
        return
    row = conn.execute("SELECT count, last_at FROM login_fail WHERE key = ?", (f"rec:acct:{account_id}",)).fetchone()
    if row and row["count"] >= REC_ACCOUNT_MAX and db.now() - row["last_at"] < REC_ACCOUNT_PAUSE:
        wait = row["last_at"] + REC_ACCOUNT_PAUSE - db.now()
        raise ApiError(429, "recover_paused", text("recover_paused"), {"Retry-After": str(wait)})


def start_recover(conn: sqlite3.Connection, ip: str, who: str, account_id: int | None) -> Attempt:
    """Wie start_login, für den Wiederherstellungscode."""
    _check_recover(conn, ip, who, account_id)
    keys = [k for k, _, _ in _rec_keys(ip, who)]
    if account_id is not None:
        keys.append(f"rec:acct:{account_id}")
    return _start(conn, keys)


def recover_ok(conn: sqlite3.Connection, ip: str, who: str, account_id: int, attempt: Attempt) -> None:
    _take_back(conn, attempt)
    conn.execute("DELETE FROM login_fail WHERE key IN (?, ?)", (f"rec:ip:{ip}|{who}", f"rec:acct:{account_id}"))


# Einladungscodes privater Runden: Wer rät, muss nach wenigen Fehlversuchen immer länger warten. Ein richtiger Code
# setzt den Zähler nicht zurück, sonst käme man mit einer eigenen Runde an der Bremse vorbei.
CODE_FREE_ACCOUNT = 8
CODE_FREE_IP = 30
CODE_FORGET = 3600


def _code_keys(ip: str, account_id: int) -> list[tuple[str, int, int]]:
    return [(f"round:acct:{account_id}", CODE_FREE_ACCOUNT, MAX_DELAY), (f"round:ip:{ip}", CODE_FREE_IP, MAX_DELAY)]


def check_code(conn: sqlite3.Connection, ip: str, account_id: int) -> None:
    _check(conn, _code_keys(ip, account_id), CODE_FORGET)


def code_failed(conn: sqlite3.Connection, ip: str, account_id: int) -> None:
    _count(conn, [k for k, _, _ in _code_keys(ip, account_id)], CODE_FORGET)


# Einladungscodes selbst betriebener Server: wie bei privaten Runden, mit eigenen Zählern.
def _invite_keys(net: str, account_id: int) -> list[tuple[str, int, int]]:
    return [(f"invite:acct:{account_id}", CODE_FREE_ACCOUNT, MAX_DELAY), (f"invite:ip:{net}", CODE_FREE_IP, MAX_DELAY)]


def check_invite(conn: sqlite3.Connection, net: str, account_id: int) -> None:
    _check(conn, _invite_keys(net, account_id), CODE_FORGET)


def invite_failed(conn: sqlite3.Connection, net: str, account_id: int) -> None:
    _count(conn, [k for k, _, _ in _invite_keys(net, account_id)], CODE_FORGET)


# Passwort eines selbst betriebenen Servers: je Konto und Server, dazu je Anschluss über alle Konten und Server. Nie je Server
# allein, sonst sperrte ein Fremder alle anderen aus.
def start_server_password(conn: sqlite3.Connection, net: str, account_id: int, server_id: int) -> Attempt:
    """Wie start_login."""
    keys = [(f"server:{server_id}|acct:{account_id}", FAIL_FREE_ACCOUNT, MAX_DELAY), (f"server:ip:{net}", FAIL_FREE_IP, MAX_DELAY)]
    _check(conn, keys)
    return _start(conn, [k for k, _, _ in keys])


def server_password_ok(conn: sqlite3.Connection, account_id: int, server_id: int, attempt: Attempt) -> None:
    _take_back(conn, attempt)
    conn.execute("DELETE FROM login_fail WHERE key = ?", (f"server:{server_id}|acct:{account_id}",))


def cleanup(conn: sqlite3.Connection) -> None:
    """Datenschutz: IP-Spuren nach 7 Tagen löschen."""
    cutoff = db.now() - 7 * DAY
    conn.execute("DELETE FROM register_log WHERE created_at < ?", (cutoff,))
    conn.execute("DELETE FROM login_fail WHERE last_at < ?", (cutoff,))
    conn.execute("DELETE FROM register_allow WHERE until_at < ?", (db.now(),))

"""Schutz vor Massen-Registrierung und Passwort-Raten. Im Testmodus aus."""
from __future__ import annotations

import sqlite3

from . import db
from .errors import ApiError

REGISTER_PER_IP_PER_DAY = 10
DAY = 86400
# Login-Bremse: ab so vielen Fehlversuchen muss man warten; die Wartezeit verdoppelt sich je
# weiterem Fehlversuch, höchstens MAX_DELAY. Nie ganz gesperrt.
FAIL_FREE_ACCOUNT = 5          # je IP + Konto
FAIL_FREE_IP = 30              # je IP über alle Konten
BASE_DELAY = 2
MAX_DELAY = 15 * 60
FAIL_FORGET = 24 * 3600        # Zähler verfällt nach einem Tag ohne Fehlversuch


def check_register(conn: sqlite3.Connection, ip: str) -> None:
    t = db.now()
    allowed = conn.execute("SELECT 1 FROM register_allow WHERE ip = ? AND until_at > ?", (ip, t)).fetchone()
    if allowed:
        return
    count = conn.execute("SELECT COUNT(*) FROM register_log WHERE ip = ? AND created_at > ?", (ip, t - DAY)).fetchone()[0]
    if count >= REGISTER_PER_IP_PER_DAY:
        raise ApiError(429, "register_limit", "Von diesem Anschluss wurden heute schon zu viele Konten angelegt. Morgen wieder oder beim Admin melden.")


def log_register(conn: sqlite3.Connection, ip: str) -> None:
    conn.execute("INSERT INTO register_log (ip, created_at) VALUES (?, ?)", (ip, db.now()))


def _keys(ip: str, number: str) -> list[tuple[str, int]]:
    return [(f"ip:{ip}|acct:{number}", FAIL_FREE_ACCOUNT), (f"ip:{ip}", FAIL_FREE_IP)]


def _delay(count: int, free: int) -> int:
    if count < free:
        return 0
    return min(MAX_DELAY, BASE_DELAY * 2 ** (count - free))


def check_login(conn: sqlite3.Connection, ip: str, number: str) -> None:
    """Wirft 429 mit Retry-After, wenn seit dem letzten Fehlversuch noch nicht lange genug gewartet wurde."""
    t = db.now()
    wait = 0
    for key, free in _keys(ip, number):
        row = conn.execute("SELECT count, last_at FROM login_fail WHERE key = ?", (key,)).fetchone()
        if not row or t - row["last_at"] > FAIL_FORGET:
            continue
        wait = max(wait, row["last_at"] + _delay(row["count"], free) - t)
    if wait > 0:
        raise ApiError(429, "slow_down", f"Zu viele Fehlversuche. Bitte {wait} s warten.", {"Retry-After": str(wait)})


def login_failed(conn: sqlite3.Connection, ip: str, number: str) -> None:
    t = db.now()
    for key, _ in _keys(ip, number):
        conn.execute(
            "INSERT INTO login_fail (key, count, last_at) VALUES (?, 1, ?) "
            "ON CONFLICT(key) DO UPDATE SET count = CASE WHEN ? - last_at > ? THEN 1 ELSE count + 1 END, last_at = ?",
            (key, t, t, FAIL_FORGET, t),
        )


def login_ok(conn: sqlite3.Connection, ip: str, number: str) -> None:
    conn.execute("DELETE FROM login_fail WHERE key = ?", (f"ip:{ip}|acct:{number}",))


def cleanup(conn: sqlite3.Connection) -> None:
    """Datenschutz: IP-Spuren nach 7 Tagen löschen."""
    cutoff = db.now() - 7 * DAY
    conn.execute("DELETE FROM register_log WHERE created_at < ?", (cutoff,))
    conn.execute("DELETE FROM login_fail WHERE last_at < ?", (cutoff,))
    conn.execute("DELETE FROM register_allow WHERE until_at < ?", (db.now(),))

"""Konten und Sitzungen: Logik ohne HTTP (benutzt von api.py und admin.py)."""
from __future__ import annotations

import secrets
import sqlite3

from . import db, security
from .errors import ApiError

SESSION_DAYS = 90
SESSION_SECONDS = SESSION_DAYS * 86400
EXTEND_AFTER = 86400                      # Ablauf höchstens einmal am Tag nach hinten schieben
NAME_COOLDOWN = 7 * 86400
NUMBER_TRIES = 20


def _name_or_raise(raw: str) -> tuple[str, str]:
    name = security.clean_name(raw)
    problem = security.name_problem(name)
    if problem:
        raise ApiError(422, "bad_name", problem)
    return name, security.name_key(name)


def _password_or_raise(password: str) -> None:
    problem = security.password_problem(password)
    if problem:
        raise ApiError(422, "bad_password", problem)


def _name_taken(conn: sqlite3.Connection, key: str, except_id: int | None = None) -> bool:
    row = conn.execute("SELECT id FROM accounts WHERE name_key = ?", (key,)).fetchone()
    return row is not None and row["id"] != except_id


def create(conn: sqlite3.Connection, display_name: str, password: str) -> sqlite3.Row:
    """Neues Konto mit frischer Kontonummer. Aufrufer hält die Transaktion."""
    name, key = _name_or_raise(display_name)
    _password_or_raise(password)
    if _name_taken(conn, key):
        raise ApiError(409, "name_taken", "Dieser Name ist schon vergeben.")
    pw_hash = security.hash_password(password)
    for _ in range(NUMBER_TRIES):
        number = security.new_account_number()
        if conn.execute("SELECT 1 FROM accounts WHERE number = ?", (number,)).fetchone():
            continue
        cur = conn.execute(
            "INSERT INTO accounts (number, pw_hash, display_name, name_key, created_at) VALUES (?, ?, ?, ?, ?)",
            (number, pw_hash, name, key, db.now()),
        )
        db.audit(conn, f"account:{cur.lastrowid}", "register")
        return by_id(conn, cur.lastrowid)
    raise ApiError(500, "no_number", "Konnte keine Kontonummer erzeugen. Bitte noch einmal versuchen.")


def by_id(conn: sqlite3.Connection, account_id: int) -> sqlite3.Row | None:
    return conn.execute("SELECT * FROM accounts WHERE id = ?", (account_id,)).fetchone()


def by_number(conn: sqlite3.Connection, number: str) -> sqlite3.Row | None:
    return conn.execute("SELECT * FROM accounts WHERE number = ?", (number,)).fetchone()


def new_session(conn: sqlite3.Connection, account_id: int, device: str = "") -> tuple[str, int]:
    token = security.new_token()
    t = db.now()
    expires = t + SESSION_SECONDS
    conn.execute(
        "INSERT INTO sessions (account_id, token_hash, created_at, expires_at, last_used_at, device) VALUES (?, ?, ?, ?, ?, ?)",
        (account_id, security.token_hash(token), t, expires, t, device[:40]),
    )
    return token, expires


def session_account(conn: sqlite3.Connection, token: str) -> tuple[sqlite3.Row, sqlite3.Row] | None:
    """(Sitzung, Konto) zu einem gültigen Token; verlängert die Sitzung bei Nutzung."""
    session = conn.execute("SELECT * FROM sessions WHERE token_hash = ?", (security.token_hash(token),)).fetchone()
    t = db.now()
    if session is None or session["expires_at"] <= t:
        return None
    account = by_id(conn, session["account_id"])
    if account is None or account["status"] != "active":
        return None
    if t - session["last_used_at"] >= EXTEND_AFTER:
        conn.execute("UPDATE sessions SET last_used_at = ?, expires_at = ? WHERE id = ?", (t, t + SESSION_SECONDS, session["id"]))
    return session, account


def end_sessions(conn: sqlite3.Connection, account_id: int, keep_session_id: int | None = None) -> None:
    conn.execute("DELETE FROM sessions WHERE account_id = ? AND id IS NOT ?", (account_id, keep_session_id))


def login(conn: sqlite3.Connection, number: str, password: str) -> sqlite3.Row | None:
    """Konto bei richtigem Passwort, sonst None (gleiche Antwort für unbekannte Nummer)."""
    account = by_number(conn, number)
    pw_hash = account["pw_hash"] if account is not None and account["status"] == "active" else None
    if not security.verify_password(pw_hash, password):
        return None
    conn.execute("UPDATE accounts SET last_login_at = ? WHERE id = ?", (db.now(), account["id"]))
    return account


def change_password(conn: sqlite3.Connection, account: sqlite3.Row, old: str, new: str, keep_session_id: int | None) -> None:
    if not security.verify_password(account["pw_hash"], old):
        raise ApiError(403, "wrong_password", "Das bisherige Passwort stimmt nicht.")
    _password_or_raise(new)
    conn.execute("UPDATE accounts SET pw_hash = ?, must_change_pw = 0 WHERE id = ?", (security.hash_password(new), account["id"]))
    end_sessions(conn, account["id"], keep_session_id)
    db.audit(conn, f"account:{account['id']}", "password")


def rename(conn: sqlite3.Connection, account: sqlite3.Row, raw: str, by_admin: bool = False) -> str:
    name, key = _name_or_raise(raw)
    t = db.now()
    if not by_admin and account["name_changed_at"] and t - account["name_changed_at"] < NAME_COOLDOWN:
        days = (account["name_changed_at"] + NAME_COOLDOWN - t + 86399) // 86400
        raise ApiError(429, "name_cooldown", f"Den Namen kannst du in {days} Tag(en) wieder ändern.")
    if _name_taken(conn, key, account["id"]):
        raise ApiError(409, "name_taken", "Dieser Name ist schon vergeben.")
    conn.execute(
        "UPDATE accounts SET display_name = ?, name_key = ?, name_changed_at = ? WHERE id = ?",
        (name, key, account["name_changed_at"] if by_admin else t, account["id"]),
    )
    db.audit(conn, "admin" if by_admin else f"account:{account['id']}", "rename")
    return name


def delete(conn: sqlite3.Connection, account: sqlite3.Row) -> None:
    """Endgültig: Zugang, Name und Sitzungen weg; die Nummer bleibt als Grabstein (nie neu vergeben)."""
    conn.execute(
        "UPDATE accounts SET pw_hash = NULL, display_name = NULL, name_key = NULL, status = 'deleted' WHERE id = ?",
        (account["id"],),
    )
    end_sessions(conn, account["id"])
    conn.execute("DELETE FROM progress WHERE account_id = ?", (account["id"],))
    db.audit(conn, f"account:{account['id']}", "delete")


def admin_reset_password(conn: sqlite3.Connection, account: sqlite3.Row) -> str:
    temp = "-".join(secrets.token_hex(2) for _ in range(3))  # z. B. 3f9a-0c1e-77d2
    conn.execute("UPDATE accounts SET pw_hash = ?, must_change_pw = 1 WHERE id = ?", (security.hash_password(temp), account["id"]))
    end_sessions(conn, account["id"])
    db.audit(conn, "admin", "password_reset", account["number"])
    return temp


def public(account: sqlite3.Row) -> dict:
    return {
        "account_number": account["number"],
        "account_number_display": security.format_number(account["number"]),
        "display_name": account["display_name"],
        "must_change_pw": bool(account["must_change_pw"]),
        "name_changed_at": account["name_changed_at"],
        "created_at": account["created_at"],
    }

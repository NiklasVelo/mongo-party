"""Konten und Sitzungen: Logik ohne HTTP (benutzt von api.py und admin.py).

Passwörter und Codes prüfen und hashen dauert mit Absicht (argon2) und passiert deshalb nie in einer Transaktion, sonst stünden
alle anderen Schreibzugriffe still. Der Ablauf ist immer: Konto lesen, rechnen, dann in der Transaktion mit unchanged()
bzw. still_valid() sicherstellen, dass das Konto noch gilt und sich das Geprüfte nicht inzwischen geändert hat."""
from __future__ import annotations

import secrets
import sqlite3
from typing import NamedTuple

from . import db, hosting, origins, overall, security
from .errors import ApiError
from .messages import text

SESSION_DAYS = 90
SESSION_SECONDS = SESSION_DAYS * 86400
FRESH_SECONDS = 600                       # Konto ohne Passwort: so frisch muss die Anmeldung für Heikles sein
EXTEND_AFTER = 86400                      # Ablauf höchstens einmal am Tag nach hinten schieben
NAME_COOLDOWN = 7 * 86400
NUMBER_TRIES = 20
USERNAME_HOLD = 30 * 86400                # Benutzername eines gelöschten Kontos erst danach wieder frei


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


def _username_or_raise(raw: str, admin: bool = False) -> tuple[str, str]:
    name = raw.strip()
    problem = security.username_problem(name, admin)
    if problem:
        raise ApiError(422, "bad_username", problem)
    return name, security.username_key(name)


def _free_old_usernames(conn: sqlite3.Connection) -> None:
    """Benutzernamen gelöschter Konten nach der Haltefrist freigeben."""
    conn.execute("UPDATE accounts SET username_key = NULL WHERE status = 'deleted' AND username_key IS NOT NULL "
                 "AND username_freed_at <= ?", (db.now(),))


def username_taken(conn: sqlite3.Connection, key: str, except_id: int | None = None, reservations: bool = True) -> bool:
    """Vergeben (auch: gelöschtes Konto in der Haltefrist) oder, in Phase A, für ein Altkonto reserviert."""
    _free_old_usernames(conn)
    row = conn.execute("SELECT id FROM accounts WHERE username_key = ?", (key,)).fetchone()
    if row is not None and row["id"] != except_id:
        return True
    if reservations:
        row = conn.execute("SELECT id FROM accounts WHERE username_reserved_key = ?", (key,)).fetchone()
        return row is not None and row["id"] != except_id
    return False


class Code(NamedTuple):
    """Wiederherstellungscode: Klartext (normalisiert) und Hash."""
    plain: str
    hash: str


def make_code() -> Code:
    plain = security.new_recovery_code()
    return Code(plain, security.hash_password(plain))


def _store_recovery(conn: sqlite3.Connection, account_id: int, code: Code, has_username: bool, pepper: bytes) -> None:
    """Code als Hash speichern; Suchschlüssel nur, solange kein Benutzername gewählt ist."""
    lookup = None if has_username else security.recovery_lookup(pepper, code.plain)
    conn.execute("UPDATE accounts SET recovery_hash = ?, recovery_lookup = ?, recovery_set_at = ? WHERE id = ?",
                 (code.hash, lookup, db.now(), account_id))


def _new_player_id(conn: sqlite3.Connection) -> str:
    while True:
        pid = security.new_player_id()
        if not conn.execute("SELECT 1 FROM accounts WHERE player_id = ?", (pid,)).fetchone():
            return pid


class Secrets(NamedTuple):
    """Alles für ein neues Konto, dessen Berechnung dauert."""
    number: str
    pw_hash: str
    code: Code


def make_secrets(password: str, with_username: bool) -> Secrets:
    """Ohne Benutzernamen (3.0-Spiele, nur Phase A) ist der Code die Kontonummer."""
    number = security.new_account_number()
    return Secrets(number, security.hash_password(password),
                   make_code() if with_username else Code(number, security.hash_password(number)))


def check_new(conn: sqlite3.Connection, display_name: str, password: str, username: str | None,
              reservations: bool = True) -> tuple[str, str, str | None, str | None]:
    """Geht dieses neue Konto? Liefert (Name, Schlüssel, Benutzername, Schlüssel)."""
    name, key = _name_or_raise(display_name)
    user = ukey = None
    if username is not None:
        user, ukey = _username_or_raise(username)
    _password_or_raise(password)
    if ukey is not None and username_taken(conn, ukey, reservations=reservations):
        raise ApiError(409, "username_taken", text("username_taken"))
    if _name_taken(conn, key):
        raise ApiError(409, "name_taken", text("name_taken"))
    return name, key, user, ukey


def create(conn: sqlite3.Connection, display_name: str, password: str, username: str | None, pepper: bytes,
           made: Secrets, reservations: bool = True) -> tuple[sqlite3.Row, str]:
    """Neues Konto. Liefert (Konto, Wiederherstellungscode im Klartext, nur dieses eine Mal).
    made: vorher mit make_secrets berechnet. Aufrufer hält die Transaktion."""
    name, key, user, ukey = check_new(conn, display_name, password, username, reservations)
    account = _insert(conn, name, key, made.pw_hash, user, ukey, made.number)
    _store_recovery(conn, account["id"], made.code, user is not None, pepper)
    return by_id(conn, account["id"]), made.code.plain


def _insert(conn: sqlite3.Connection, name: str, key: str, pw_hash: str | None, user: str | None = None,
            ukey: str | None = None, fixed_number: str | None = None) -> sqlite3.Row:
    """Zeile mit freier Kontonummer und Spieler-ID anlegen; alles andere hat der Aufrufer geprüft."""
    for _ in range(NUMBER_TRIES):
        number = fixed_number or security.new_account_number()
        if conn.execute("SELECT 1 FROM accounts WHERE number = ?", (number,)).fetchone():
            continue
        cur = conn.execute(
            "INSERT INTO accounts (number, pw_hash, display_name, name_key, created_at, username, username_key, player_id) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (number, pw_hash, name, key, db.now(), user, ukey, _new_player_id(conn)),
        )
        db.audit(conn, f"account:{cur.lastrowid}", "register")
        return by_id(conn, cur.lastrowid)
    raise ApiError(500, "no_number", text("no_number"))


def create_without_password(conn: sqlite3.Connection, display_name: str, provider: str, subject: str) -> sqlite3.Row:
    """Neues Konto, das sich nur über einen Anbieter anmeldet: ohne Passwort, Benutzernamen und
    Wiederherstellungscode. Bewusst ohne HTTP-Endpunkt; der Aufrufer muss die Kennung beim Anbieter geprüft haben
    (identities.py) und hält die Transaktion, damit nie ein Konto ohne Zugang übrig bleibt."""
    from . import identities  # erst hier: identities braucht dieses Modul
    identities.check(provider, subject)
    name, key = _name_or_raise(display_name)
    if identities.find(conn, provider, subject) is not None:
        raise ApiError(409, "identity_taken", text("identity_taken"))
    if _name_taken(conn, key):
        raise ApiError(409, "name_taken", text("name_taken"))
    account = _insert(conn, name, key, None)
    identities.link(conn, account["id"], provider, subject)
    return account


def by_id(conn: sqlite3.Connection, account_id: int) -> sqlite3.Row | None:
    return conn.execute("SELECT * FROM accounts WHERE id = ?", (account_id,)).fetchone()


def by_number(conn: sqlite3.Connection, number: str) -> sqlite3.Row | None:
    return conn.execute("SELECT * FROM accounts WHERE number = ?", (number,)).fetchone()


def by_username(conn: sqlite3.Connection, raw: str) -> sqlite3.Row | None:
    """Nur Konten, die den Namen wirklich tragen (nicht gelöschte in der Haltefrist)."""
    return conn.execute("SELECT * FROM accounts WHERE username_key = ? AND status != 'deleted'",
                        (security.username_key(raw),)).fetchone()


def by_player_id(conn: sqlite3.Connection, pid: str) -> sqlite3.Row | None:
    return conn.execute("SELECT * FROM accounts WHERE player_id = ?", (pid.strip().lower(),)).fetchone()


def by_ident(conn: sqlite3.Connection, ident: str, allow_number: bool) -> sqlite3.Row | None:
    """Kennung von Spielservern: Spieler-ID; in Phase A hilfsweise noch die alte Kontonummer
    (3.0-Server, die vor dem Dienst-Update eingelöste Spieler führen)."""
    if not ident:
        return None
    account = by_player_id(conn, ident)
    if account is None and allow_number:
        number = security.normalize_number(ident)
        account = by_number(conn, number) if number else None
    return account


def by_admin_ident(conn: sqlite3.Connection, ident: str) -> sqlite3.Row | None:
    """Admin: Spieler-ID, Benutzername oder Kontonummer."""
    ident = ident.strip()
    if not ident:
        return None
    account = by_player_id(conn, ident)
    if account is None:
        number = security.normalize_number(ident)
        account = by_number(conn, number) if number else None
    if account is None:
        account = conn.execute("SELECT * FROM accounts WHERE username_key = ?", (security.username_key(ident),)).fetchone()
    return account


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


def password_ok(account: sqlite3.Row | None, password: str) -> bool:
    """Stimmt das Passwort? Rechnet auch für unbekannte und gesperrte Konten (gleiche Antwort und Zeit)."""
    return security.verify_password(account["pw_hash"] if usable(account) else None, password)


def usable(account: sqlite3.Row | None) -> bool:
    return account is not None and account["status"] == "active"


def unchanged(checked: sqlite3.Row, now: sqlite3.Row | None, column: str) -> bool:
    """In der Transaktion: Ist es noch dasselbe, aktive Konto mit demselben Hash (pw_hash oder recovery_hash) wie beim Prüfen?"""
    return usable(now) and now["id"] == checked["id"] and now[column] == checked[column]


def still_valid(conn: sqlite3.Connection, session: sqlite3.Row, checked: sqlite3.Row) -> sqlite3.Row:
    """Für Endpunkte mit Sitzung, in der Transaktion nach dem Prüfen des Passworts: Sitzung noch da, Konto und Passwort noch
    dieselben? Liefert das Konto frisch gelesen."""
    if conn.execute("SELECT 1 FROM sessions WHERE id = ? AND token_hash = ?", (session["id"], session["token_hash"])).fetchone() is None:
        raise ApiError(401, "not_logged_in", text("not_logged_in"))
    account = by_id(conn, checked["id"])
    if not usable(account):
        raise ApiError(401, "not_logged_in", text("not_logged_in"))
    if not unchanged(checked, account, "pw_hash"):
        raise ApiError(403, "wrong_password", text("wrong_password"))
    return account


def has_password(account: sqlite3.Row) -> bool:
    return account["pw_hash"] is not None


def confirm(account: sqlite3.Row, session: sqlite3.Row, password: str) -> None:
    """Bestätigung vor Heiklem (Konto löschen): das Passwort. Konten ohne Passwort müssen sich gerade eben
    angemeldet haben, eine gestohlene ältere Sitzung reicht also nicht."""
    if has_password(account):
        if not security.verify_password(account["pw_hash"], password):
            raise ApiError(403, "wrong_password", text("wrong_password"))
    elif db.now() - session["created_at"] > FRESH_SECONDS:
        raise ApiError(403, "reauth_required", text("reauth_required"))


def need_password(account: sqlite3.Row) -> None:
    if not has_password(account):
        raise ApiError(409, "no_password", text("no_password"))


def check_new_password(account: sqlite3.Row, new: str) -> None:
    need_password(account)
    _password_or_raise(new)


def check_change(account: sqlite3.Row, old: str, new: str) -> str:
    """Bisheriges Passwort prüfen; liefert den Hash des neuen (vorher check_new_password) für change_password."""
    if not security.verify_password(account["pw_hash"], old):
        raise ApiError(403, "wrong_password", text("wrong_old_password"))
    return security.hash_password(new)


def change_password(conn: sqlite3.Connection, account: sqlite3.Row, new_hash: str, keep_session_id: int | None) -> None:
    conn.execute("UPDATE accounts SET pw_hash = ?, must_change_pw = 0 WHERE id = ?", (new_hash, account["id"]))
    end_sessions(conn, account["id"], keep_session_id)
    db.audit(conn, f"account:{account['id']}", "password")


def rename(conn: sqlite3.Connection, account: sqlite3.Row, raw: str, by_admin: bool = False) -> str:
    name, key = _name_or_raise(raw)
    t = db.now()
    if not by_admin and account["name_changed_at"] and t - account["name_changed_at"] < NAME_COOLDOWN:
        days = (account["name_changed_at"] + NAME_COOLDOWN - t + 86399) // 86400
        raise ApiError(429, "name_cooldown", text("name_cooldown", days))
    if _name_taken(conn, key, account["id"]):
        raise ApiError(409, "name_taken", text("name_taken"))
    conn.execute(
        "UPDATE accounts SET display_name = ?, name_key = ?, name_changed_at = ? WHERE id = ?",
        (name, key, account["name_changed_at"] if by_admin else t, account["id"]),
    )
    db.audit(conn, "admin" if by_admin else f"account:{account['id']}", "rename")
    return name


def delete(conn: sqlite3.Connection, account: sqlite3.Row) -> None:
    """Endgültig: Zugang, Name, Code und Sitzungen weg; die Nummer bleibt als Grabstein (nie neu vergeben).
    Der Benutzername bleibt USERNAME_HOLD lang belegt, damit ihn niemand gleich übernimmt."""
    conn.execute(
        "UPDATE accounts SET pw_hash = NULL, display_name = NULL, name_key = NULL, status = 'deleted', "
        "recovery_hash = NULL, recovery_lookup = NULL, username_reserved_key = NULL, username_freed_at = ? WHERE id = ?",
        (db.now() + USERNAME_HOLD, account["id"]),
    )
    end_sessions(conn, account["id"])
    conn.execute("DELETE FROM progress WHERE account_id = ?", (account["id"],))
    origins.forget(conn, account["id"])
    # Verknüpfungen weg: Die Kennung beim Anbieter ist personenbezogen und darf später ein neues Konto anlegen.
    conn.execute("DELETE FROM account_identities WHERE account_id = ?", (account["id"],))
    hosting.forget_account(conn, account["id"])
    overall.account_changed(conn, account["id"])
    db.audit(conn, f"account:{account['id']}", "delete")


# --- Benutzername und Wiederherstellung ------------------------------------------------------

def set_username(conn: sqlite3.Connection, account: sqlite3.Row, raw: str, reservations: bool = True,
                 by_admin: bool = False) -> str:
    """Spieler: genau einmal (Altkonten). Admin: jederzeit, auch reservierte Namen."""
    if account["username"] is not None and not by_admin:
        raise ApiError(409, "username_set", text("username_set"))
    name, key = _username_or_raise(raw, admin=by_admin)
    if username_taken(conn, key, account["id"], reservations=reservations and not by_admin):
        raise ApiError(409, "username_taken", text("username_taken"))
    # Eigene Reservierung gibt es danach nicht mehr; die Suchspalte braucht es mit Benutzernamen nicht.
    conn.execute("UPDATE accounts SET username = ?, username_key = ?, username_reserved_key = NULL, "
                 "recovery_lookup = NULL WHERE id = ?", (name, key, account["id"]))
    if by_admin:
        conn.execute("UPDATE accounts SET username_reserved_key = NULL WHERE username_reserved_key = ? AND id != ?",
                     (key, account["id"]))
    db.audit(conn, "admin" if by_admin else f"account:{account['id']}", "username", account["player_id"] or "")
    return name


def suggest_username(conn: sqlite3.Connection, account: sqlite3.Row, reservations: bool = True) -> str:
    """Freier Benutzername aus dem Anzeigenamen (für das Pflichtfenster der Altkonten)."""
    if account["username"] is not None:
        return account["username"]
    reserved = account["username_reserved_key"]
    if reserved and security.username_key(account["display_name"] or "") == reserved:
        return account["display_name"]
    base = security.username_from_display(account["display_name"] or "")
    if len(base) < security.USERNAME_MIN or base.isdigit() or security.username_problem(base) is not None:
        base = ("Spieler_" + base)[:security.USERNAME_MAX].rstrip("_.-") if base else "Spieler"
    for n in range(1, 10000):
        suffix = "" if n == 1 else str(n)
        candidate = base[:security.USERNAME_MAX - len(suffix)].rstrip("_.-") + suffix
        if (security.username_problem(candidate) is None
                and not username_taken(conn, security.username_key(candidate), account["id"], reservations)):
            return candidate
    return ""


def new_recovery_code(conn: sqlite3.Connection, account: sqlite3.Row, code: Code, pepper: bytes) -> None:
    """Neuen Code (make_code) eintragen; der alte ist sofort ungültig.
    Konten ohne Passwort bekommen keinen: Er setzt nur ein Passwort neu und wäre hier ein zweiter Zugang."""
    need_password(account)
    _store_recovery(conn, account["id"], code, account["username"] is not None, pepper)
    db.audit(conn, f"account:{account['id']}", "recovery_code")


def recovery_account(conn: sqlite3.Connection, username: str, code: str, pepper: bytes) -> sqlite3.Row | None:
    """Konto zu Benutzername + Code, noch ohne den Code zu prüfen (recovery_ok). Ohne Benutzernamen: Code allein, aber
    nur für Konten, die noch keinen Benutzernamen haben (Suchspalte)."""
    normalized = security.normalize_code(code)
    if username.strip():
        return by_username(conn, username)
    if normalized:
        return conn.execute("SELECT * FROM accounts WHERE recovery_lookup = ? AND username IS NULL",
                            (security.recovery_lookup(pepper, normalized),)).fetchone()
    return None


def recovery_ok(account: sqlite3.Row | None, code: str) -> bool:
    """Stimmt der Code? Rechnet auch für unbekannte Konten (gleiche Antwortzeit)."""
    return security.verify_password(account["recovery_hash"] if usable(account) else None, security.normalize_code(code) or code)


def recover(conn: sqlite3.Connection, account: sqlite3.Row, new_hash: str, new_code: Code, pepper: bytes) -> None:
    """Passwort per Code neu setzen: alle Sitzungen enden, neuer Code (alter ungültig)."""
    conn.execute("UPDATE accounts SET pw_hash = ?, must_change_pw = 0 WHERE id = ?", (new_hash, account["id"]))
    end_sessions(conn, account["id"])
    db.audit(conn, f"account:{account['id']}", "recover")
    new_recovery_code(conn, account, new_code, pepper)


def temp_password() -> tuple[str, str]:
    """Einmal-Passwort für den Admin-Reset: (Klartext, Hash), z. B. 3f9a-0c1e-77d2."""
    temp = "-".join(secrets.token_hex(2) for _ in range(3))
    return temp, security.hash_password(temp)


def admin_reset_password(conn: sqlite3.Connection, account: sqlite3.Row, temp_hash: str) -> None:
    """temp_hash: aus temp_password()."""
    if not has_password(account) and account["username"] is None:
        # Mit dem Passwort allein könnte sich niemand anmelden, und das Spiel hielte es für ein Altkonto.
        raise ApiError(409, "no_username", text("no_username"))
    conn.execute("UPDATE accounts SET pw_hash = ?, must_change_pw = 1 WHERE id = ?", (temp_hash, account["id"]))
    end_sessions(conn, account["id"])
    db.audit(conn, "admin", "password_reset", account["player_id"] or "")


def public(account: sqlite3.Row) -> dict:
    """Was der Kontoinhaber über sich sieht. Die alte Kontonummer nur, solange noch kein Benutzername
    gewählt ist: 3.0-Spiele brauchen sie, das neue Spiel zeigt sie im Pflichtfenster als Code. Konten ohne
    Passwort brauchen weder Benutzernamen noch Nummer (needs_username öffnet das Pflichtfenster)."""
    old_account = account["username"] is None and has_password(account)
    out = {
        "username": account["username"],
        "player_id": account["player_id"],
        "needs_username": old_account,
        "has_password": has_password(account),
        "display_name": account["display_name"],
        "must_change_pw": bool(account["must_change_pw"]),
        "name_changed_at": account["name_changed_at"],
        "created_at": account["created_at"],
        "recovery_set_at": account["recovery_set_at"],
    }
    if old_account:
        out["account_number"] = account["number"]
        out["account_number_display"] = security.format_number(account["number"])
    return out

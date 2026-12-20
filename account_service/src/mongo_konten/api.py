"""HTTP-Endpunkte für Spieler (Etappe 1: Konten und Sitzungen)."""
from __future__ import annotations

import sqlite3
from collections.abc import Iterator
from typing import Annotated

from fastapi import APIRouter, Depends, Header, Request
from pydantic import BaseModel, Field

from . import accounts, db, joining, limits, security
from .errors import ApiError

router = APIRouter(prefix="/v1")


# --- Abhängigkeiten -------------------------------------------------------------------------

def get_conn(request: Request) -> Iterator[sqlite3.Connection]:
    conn = db.connect(request.app.state.settings.db_path)
    try:
        yield conn
    finally:
        conn.close()


Conn = Annotated[sqlite3.Connection, Depends(get_conn)]


def client_ip(request: Request) -> str:
    """Echte IP: Hinter Caddy (Verbindung von 127.0.0.1) der letzte Eintrag in X-Forwarded-For."""
    peer = request.client.host if request.client else ""
    forwarded = request.headers.get("x-forwarded-for", "")
    if peer in ("127.0.0.1", "::1") and forwarded:
        return forwarded.split(",")[-1].strip()
    return peer


def test_mode(request: Request) -> bool:
    return request.app.state.settings.test_mode


class Auth:
    def __init__(self, session: sqlite3.Row, account: sqlite3.Row):
        self.session, self.account = session, account


def require_auth(conn: Conn, authorization: Annotated[str | None, Header()] = None) -> Auth:
    token = (authorization or "").removeprefix("Bearer ").strip()
    found = accounts.session_account(conn, token) if token else None
    if found is None:
        raise ApiError(401, "not_logged_in", "Bitte neu anmelden.")
    return Auth(*found)


AuthDep = Annotated[Auth, Depends(require_auth)]


# --- Modelle --------------------------------------------------------------------------------

class RegisterIn(BaseModel):
    display_name: str = Field(max_length=200)
    password: str = Field(max_length=500)
    device: str = Field(default="", max_length=100)


class LoginIn(BaseModel):
    account_number: str = Field(max_length=40)
    password: str = Field(max_length=500)
    device: str = Field(default="", max_length=100)


class PasswordIn(BaseModel):
    old: str = Field(max_length=500)
    new: str = Field(max_length=500)


class NameIn(BaseModel):
    display_name: str = Field(max_length=200)


class DeleteIn(BaseModel):
    password: str = Field(max_length=500)


# --- Endpunkte ------------------------------------------------------------------------------

@router.post("/register")
def register(body: RegisterIn, request: Request, conn: Conn) -> dict:
    ip = client_ip(request)
    with db.Tx(conn):
        if not test_mode(request):
            limits.check_register(conn, ip)
        account = accounts.create(conn, body.display_name, body.password)
        limits.log_register(conn, ip)
        token, expires = accounts.new_session(conn, account["id"], body.device)
    return {**accounts.public(account), "session_token": token, "expires_at": expires}


@router.post("/login")
def login(body: LoginIn, request: Request, conn: Conn) -> dict:
    ip = client_ip(request)
    number = security.normalize_number(body.account_number) or body.account_number[:40]
    bremse = not test_mode(request)
    if bremse:
        limits.check_login(conn, ip, number)
    with db.Tx(conn):
        account = accounts.login(conn, number, body.password)
        if account is None:
            if bremse:
                limits.login_failed(conn, ip, number)
            failed = True
        else:
            failed = False
            limits.login_ok(conn, ip, number)
            token, expires = accounts.new_session(conn, account["id"], body.device)
            limits.cleanup(conn)
    if failed:  # erst nach dem COMMIT werfen, sonst wäre der Fehlversuch nicht gezählt
        raise ApiError(401, "wrong_login", "Kontonummer oder Passwort falsch.")
    return {**accounts.public(account), "session_token": token, "expires_at": expires}


@router.post("/logout")
def logout(auth: AuthDep, conn: Conn) -> dict:
    with db.Tx(conn):
        conn.execute("DELETE FROM sessions WHERE id = ?", (auth.session["id"],))
    return {"ok": True}


@router.post("/password")
def password(body: PasswordIn, auth: AuthDep, conn: Conn) -> dict:
    with db.Tx(conn):
        accounts.change_password(conn, auth.account, body.old, body.new, auth.session["id"])
    return {"ok": True}


@router.get("/me")
def me(auth: AuthDep) -> dict:
    return {**accounts.public(auth.account), "session_expires_at": auth.session["expires_at"]}


@router.put("/me/name")
def set_name(body: NameIn, auth: AuthDep, conn: Conn) -> dict:
    with db.Tx(conn):
        name = accounts.rename(conn, auth.account, body.display_name)
    return {"display_name": name}


@router.delete("/me")
def delete_me(body: DeleteIn, auth: AuthDep, conn: Conn) -> dict:
    if not security.verify_password(auth.account["pw_hash"], body.password):
        raise ApiError(403, "wrong_password", "Das Passwort stimmt nicht.")
    with db.Tx(conn):
        accounts.delete(conn, auth.account)
    return {"ok": True}


# --- Beitreten (Etappe 4) -------------------------------------------------------------------

class TicketIn(BaseModel):
    server: str = Field(max_length=100)
    instance: str = Field(min_length=8, max_length=64)


class PresenceIn(BaseModel):
    server: str | None = Field(default=None, max_length=100)
    instance: str = Field(min_length=8, max_length=64)


class RedeemIn(BaseModel):
    ticket: str = Field(max_length=100)


@router.post("/join-ticket")
def join_ticket(body: TicketIn, auth: AuthDep, conn: Conn) -> dict:
    if auth.account["must_change_pw"]:
        raise ApiError(403, "must_change_pw", "Bitte zuerst ein eigenes Passwort festlegen.")
    with db.Tx(conn):
        ticket = joining.new_ticket(conn, auth.account["id"], body.instance, body.server)
    return {"ticket": ticket, "expires_in": joining.TICKET_SECONDS}


@router.post("/presence")
def presence(body: PresenceIn, auth: AuthDep, conn: Conn) -> dict:
    with db.Tx(conn):
        joining.beat(conn, auth.account["id"], body.instance, body.server)
    return {"ok": True, "interval": 30}


@router.post("/tickets/redeem")
def redeem(body: RedeemIn, conn: Conn, x_server_key: Annotated[str | None, Header()] = None) -> dict:
    """Jeder Server/Host darf einlösen; mit gültigem X-Server-Key gilt er als offizieller Server."""
    with db.Tx(conn):
        server = joining.server_by_key(conn, x_server_key)
        if x_server_key and server is None:
            raise ApiError(403, "bad_server_key", "Unbekannter Server-Schlüssel.")
        return joining.redeem(conn, body.ticket, server)

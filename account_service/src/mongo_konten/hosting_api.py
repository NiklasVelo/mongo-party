"""HTTP-Endpunkte der Serverliste (hosting.py, docs/serverliste.md). Beitreten geht über /v1/join-ticket (api.py)."""
from __future__ import annotations

import sqlite3
from typing import Annotated, Literal

from fastapi import APIRouter, Header, Request
from pydantic import BaseModel, Field

from . import db, hosting, security, servers
from .api import AuthDep, Conn, _may_play, client_net, password_place
from .errors import ApiError
from .messages import text

router = APIRouter(prefix="/v1")

Access = Literal["public", "password", "invite"]


class CreateIn(BaseModel):
    title: str = Field(max_length=200)
    access: Access = "public"
    password: str = Field(default="", max_length=200)
    guests: bool = False


class UpdateIn(BaseModel):
    """Was fehlt, bleibt."""
    title: str | None = Field(default=None, max_length=200)
    access: Access | None = None
    password: str | None = Field(default=None, max_length=200)
    guests: bool | None = None


class InviteIn(BaseModel):
    hours: int = Field(ge=1, le=hosting.INVITE_MAX_HOURS)


class BanIn(BaseModel):
    player_id: str = Field(min_length=1, max_length=40)


class ReportIn(BaseModel):
    reason: Literal["name", "behaviour", "cheating", "other"]
    note: str = Field(default="", max_length=1000)


def _edit(request: Request, auth: AuthDep) -> int:
    """Gemeinsame Prüfung aller Änderungen: Pflichtfenster erledigt, nicht zu viele. Liefert die Kontonummer (id)."""
    _may_play(auth)
    request.app.state.throttle.check("edit", str(auth.account["id"]))
    return auth.account["id"]


def _hash(request: Request, password: str) -> str:
    hosting.check_password(password)
    with password_place(request):      # dauert, deshalb nie in der Transaktion
        return security.hash_password(password)


# --- Für alle Spieler -----------------------------------------------------------------------

@router.get("/servers")
def server_list(request: Request, auth: AuthDep, conn: Conn) -> dict:
    """available false = abgeschaltet: Das Spiel zeigt dann nichts davon."""
    request.app.state.throttle.check("list", str(auth.account["id"]))
    return hosting.listing(conn, auth.account["id"])


@router.post("/servers/{server_id}/report")
def report(server_id: str, body: ReportIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    account_id = _edit(request, auth)
    with db.Tx(conn):
        hosting.report(conn, account_id, server_id, body.reason, body.note)
    return {"ok": True}


# --- Für den Besitzer -----------------------------------------------------------------------

@router.get("/servers/mine")
def mine(auth: AuthDep, conn: Conn) -> dict:
    return hosting.mine(conn, auth.account["id"])


@router.post("/servers")
def create(body: CreateIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    """key steht nur in dieser Antwort."""
    account_id = _edit(request, auth)
    hosting.need_on(conn)
    pw_hash = _hash(request, body.password) if body.access == "password" else None
    with db.Tx(conn):
        row, key = hosting.create(conn, account_id, body.title, body.access, pw_hash, body.guests)
    return {"server": hosting.owner_view(row), "key": key}


@router.put("/servers/{server_id}")
def update(server_id: str, body: UpdateIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    account_id = _edit(request, auth)
    access = body.access or hosting.owned(conn, account_id, server_id)["access"]
    pw_hash = _hash(request, body.password) if access == "password" and body.password else None
    with db.Tx(conn):
        hosting.update(conn, hosting.owned(conn, account_id, server_id), body.title, body.access, pw_hash, body.guests)
        return {"server": hosting.owner_view(hosting.owned(conn, account_id, server_id))}


@router.delete("/servers/{server_id}")
def delete(server_id: str, request: Request, auth: AuthDep, conn: Conn) -> dict:
    account_id = _edit(request, auth)
    with db.Tx(conn):
        row = hosting.owned(conn, account_id, server_id)
        if row["hidden_at"] is not None:  # sonst legte er ihn gleich neu an
            raise ApiError(409, "server_hidden", text("server_hidden"))
        hosting.delete(conn, row, f"account:{account_id}")
    return {"ok": True}


@router.post("/servers/{server_id}/key")
def new_key(server_id: str, request: Request, auth: AuthDep, conn: Conn) -> dict:
    account_id = _edit(request, auth)
    with db.Tx(conn):
        key = hosting.new_key(conn, hosting.owned(conn, account_id, server_id), f"account:{account_id}")
    return {"key": key}


@router.delete("/servers/{server_id}/key")
def revoke_key(server_id: str, request: Request, auth: AuthDep, conn: Conn) -> dict:
    account_id = _edit(request, auth)
    with db.Tx(conn):
        hosting.revoke_key(conn, hosting.owned(conn, account_id, server_id), f"account:{account_id}")
    return {"ok": True}


@router.get("/servers/{server_id}/invites")
def invites(server_id: str, auth: AuthDep, conn: Conn) -> dict:
    return {"invites": hosting.invites(conn, hosting.owned(conn, auth.account["id"], server_id)["server_id"])}


@router.post("/servers/{server_id}/invites")
def invite(server_id: str, body: InviteIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    account_id = _edit(request, auth)
    with db.Tx(conn):
        return hosting.invite(conn, hosting.owned(conn, account_id, server_id)["server_id"], body.hours)


@router.delete("/servers/{server_id}/invites/{invite_id}")
def revoke_invite(server_id: str, invite_id: int, request: Request, auth: AuthDep, conn: Conn) -> dict:
    account_id = _edit(request, auth)
    with db.Tx(conn):
        hosting.revoke_invite(conn, hosting.owned(conn, account_id, server_id)["server_id"], invite_id)
    return {"ok": True}


@router.get("/servers/{server_id}/bans")
def bans(server_id: str, auth: AuthDep, conn: Conn) -> dict:
    return {"bans": hosting.bans(conn, hosting.owned(conn, auth.account["id"], server_id)["server_id"])}


@router.post("/servers/{server_id}/bans")
def ban(server_id: str, body: BanIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    account_id = _edit(request, auth)
    with db.Tx(conn):
        hosting.ban(conn, hosting.owned(conn, account_id, server_id), body.player_id, f"account:{account_id}")
    return {"ok": True}


@router.delete("/servers/{server_id}/bans/{player_id}")
def unban(server_id: str, player_id: str, request: Request, auth: AuthDep, conn: Conn) -> dict:
    account_id = _edit(request, auth)
    with db.Tx(conn):
        hosting.unban(conn, hosting.owned(conn, account_id, server_id), player_id)
    return {"ok": True}


# --- Für den Server -------------------------------------------------------------------------

@router.post("/server/ban")
def server_ban(body: BanIn, request: Request, conn: Conn, x_server_key: Annotated[str | None, Header()] = None) -> dict:
    """Der Besitzer sperrt im Spiel jemanden; dessen Spieler-ID kennt nur der Server. Wirkt nur bei ihm selbst."""
    request.app.state.throttle.check("announce", client_net(request))
    with db.Tx(conn):
        host = _by_key(conn, x_server_key)
        hosting.ban(conn, host, body.player_id, f"server:{host['public_id']}")
    return {"ok": True}


@router.put("/server/settings")
def server_settings(body: UpdateIn, request: Request, conn: Conn, x_server_key: Annotated[str | None, Header()] = None) -> dict:
    """Einstellungsdatei des Serverpakets: Der Server setzt beim Start seine eigenen Einstellungen, was fehlt, bleibt. Wer den
    Schlüssel hat, betreibt den Server; mehr als hier geht damit nicht (keine Einladungen, kein Ausblenden, kein Schlüsselwechsel)."""
    request.app.state.throttle.check("announce", client_net(request))
    host = _by_key(conn, x_server_key)
    request.app.state.throttle.check("edit", "server:" + host["public_id"])
    pw_hash = None
    if (body.access or host["access"]) == "password" and body.password:
        hosting.check_password(body.password)
        with password_place(request):  # dauert, deshalb nie in der Transaktion
            # Bei jedem Start dasselbe Passwort: Dann bleiben der Hash und die schon ausgestellten Tickets, wie sie sind.
            same = host["pw_hash"] is not None and security.verify_password(host["pw_hash"], body.password)
            pw_hash = host["pw_hash"] if same else security.hash_password(body.password)
    with db.Tx(conn):
        host = _by_key(conn, x_server_key)  # inzwischen widerrufen?
        hosting.update(conn, host, body.title, body.access, pw_hash, body.guests, f"server:{host['public_id']}")
    return {"ok": True}


def _by_key(conn: sqlite3.Connection, key: str | None) -> sqlite3.Row:
    server = servers.by_key(conn, key)
    hosting.check_key(conn, key, server)
    host = hosting.of(conn, server)
    if host is None:
        raise ApiError(403, "bad_server_key", text("bad_server_key"))
    return host

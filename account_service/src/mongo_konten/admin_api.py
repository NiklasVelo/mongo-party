"""Admin-API für das Admin-Portal (halluzinator.de, Seite „Mongo Konten“).

Nur von diesem Rechner erreichbar: Verbindung von 127.0.0.1/::1 OHNE X-Forwarded-For (also nicht über
Caddy; Caddy sperrt /admin/ zusätzlich) und mit dem Admin-Token aus MONGO_KONTEN_ADMIN_TOKEN_FILE
(Standard ~/.config/mongo-konten/admin.token, Rechte 600). Ohne Token-Datei ist die API aus.
Jede Aktion steht im audit-Log (wer = "portal").
"""
from __future__ import annotations

import hmac
import json
import os
from pathlib import Path
from typing import Annotated

from fastapi import APIRouter, Depends, Header, Request
from pydantic import BaseModel, Field

from . import accounts, db, hosting, identities, joining, mood, origins, overall, progress, security, shop
from .api import Conn
from .errors import ApiError
from .messages import text

TOKEN_FILE = Path(os.environ.get("MONGO_KONTEN_ADMIN_TOKEN_FILE", Path.home() / ".config/mongo-konten/admin.token"))
WHO = "portal"


def _token() -> str:
    try:
        return TOKEN_FILE.read_text().strip()
    except OSError:
        return ""


def require_admin(request: Request, authorization: Annotated[str | None, Header()] = None) -> None:
    peer = request.client.host if request.client else ""
    expected = _token()
    given = (authorization or "").removeprefix("Bearer ").strip()
    if (not expected or peer not in ("127.0.0.1", "::1", "testclient")
            or request.headers.get("x-forwarded-for") or not hmac.compare_digest(given, expected)):
        raise ApiError(404, "not_found", text("not_found"))


router = APIRouter(prefix="/admin/v1", dependencies=[Depends(require_admin)])


def _rules(request: Request) -> progress.Rules:
    return request.app.state.rules


def _account(conn, ident: str):
    """Spieler-ID (bevorzugt, steht nicht im Klartext-Geheimnis), Benutzername oder alte Kontonummer."""
    account = accounts.by_admin_ident(conn, ident)
    if account is None or account["status"] == "deleted":
        raise ApiError(404, "no_account", text("no_account"))
    return account


def _online(conn) -> dict[int, str]:
    return {r["account_id"]: r["server_addr"] for r in
            conn.execute("SELECT account_id, server_addr FROM presence WHERE gone_at > ?", (db.now(),))}


def _row(r, online: dict[int, str], data: dict | None = None) -> dict:
    out = {
        "player_id": r["player_id"], "username": r["username"],
        # Alte Kontonummer (= Wiederherstellungscode der Altkonten): nur für das Admin-Portal, das sie bisher
        # als Kennung nutzt. URLs bitte mit player_id bauen.
        "number": r["number"], "number_display": security.format_number(r["number"]),
        "name": r["display_name"], "status": r["status"], "must_change_pw": bool(r["must_change_pw"]),
        "created_at": r["created_at"], "last_login_at": r["last_login_at"],
        "online": r["id"] in online, "server": online.get(r["id"]) or None,
    }
    if data is not None:
        p = data["pass"]
        out.update(tier=p["tier"], xp=p["xp"], coins=p["coins"], unlocked=len(data["unlocked"]))
    return out


@router.get("/overview")
def overview(request: Request, conn: Conn) -> dict:
    rules = _rules(request)
    online = _online(conn)
    rows = conn.execute("SELECT * FROM accounts WHERE status != 'deleted' ORDER BY id DESC").fetchall()
    items = [_row(r, online, progress.load(conn, r["id"], rules)) for r in rows]
    servers = [{
        "name": s["name"], "addresses": json.loads(s["addresses"]), "last_seen_at": s["last_seen_at"],
        "online": [a["name"] for a in items if a["online"] and a["server"] in json.loads(s["addresses"])],
    } for s in conn.execute("SELECT * FROM servers WHERE official = 1 ORDER BY id")]
    return {"accounts": items, "servers": servers, "catalog_size": len(rules.catalog),
            "online_total": sum(a["online"] for a in items), "minigames": mood.overview(conn), "now": db.now()}


@router.get("/accounts/{ident}")
def detail(ident: str, request: Request, conn: Conn) -> dict:
    account = _account(conn, ident)
    data = progress.load(conn, account["id"], _rules(request))
    out = _row(account, _online(conn), data)
    out.update(counts=data["counts"], unlocked_ids=sorted(data["unlocked"]), equipped=data.get("equipped", {}),
               origins=origins.of_account(conn, account["id"]), has_password=accounts.has_password(account),
               identities=identities.of_account(conn, account["id"]))
    out["audit"] = [dict(r) for r in conn.execute(
        "SELECT at, actor, action, detail FROM audit WHERE detail LIKE ? OR detail LIKE ? OR actor = ? "
        "ORDER BY id DESC LIMIT 20", (f"%{account['number']}%", f"%{account['player_id']}%", f"account:{account['id']}"))]
    return out


class NameIn(BaseModel):
    name: str = Field(max_length=64)


class CoinsIn(BaseModel):
    delta: int = Field(ge=-1_000_000, le=1_000_000)


@router.post("/accounts/{ident}/password-reset")
def password_reset(ident: str, conn: Conn) -> dict:
    temp, temp_hash = accounts.temp_password()
    with db.Tx(conn):
        accounts.admin_reset_password(conn, _account(conn, ident), temp_hash)
    return {"ok": True, "temp_password": temp}


@router.post("/accounts/{ident}/ban")
def ban(ident: str, conn: Conn) -> dict:
    return _status(conn, ident, "banned")


@router.post("/accounts/{ident}/unban")
def unban(ident: str, conn: Conn) -> dict:
    return _status(conn, ident, "active")


def _status(conn, ident: str, status: str) -> dict:
    with db.Tx(conn):
        account = _account(conn, ident)
        conn.execute("UPDATE accounts SET status = ? WHERE id = ?", (status, account["id"]))
        if status == "banned":
            accounts.end_sessions(conn, account["id"])
        overall.account_changed(conn, account["id"])
        db.audit(conn, WHO, status, account["player_id"])
    return {"ok": True}


@router.post("/accounts/{ident}/name")
def rename(ident: str, body: NameIn, conn: Conn) -> dict:
    with db.Tx(conn):
        name = accounts.rename(conn, _account(conn, ident), body.name, by_admin=True)
    return {"ok": True, "name": name}


class UsernameIn(BaseModel):
    username: str = Field(max_length=64)


@router.post("/accounts/{ident}/username")
def set_username(ident: str, body: UsernameIn, conn: Conn) -> dict:
    """Benutzername vergeben oder ändern (Spieler selbst können das nicht), auch reservierte Namen."""
    with db.Tx(conn):
        name = accounts.set_username(conn, _account(conn, ident), body.username, by_admin=True)
    return {"ok": True, "username": name}


@router.post("/accounts/{ident}/coins")
def coins(ident: str, body: CoinsIn, request: Request, conn: Conn) -> dict:
    with db.Tx(conn):
        balance = shop.admin_coins(conn, _account(conn, ident)["id"], body.delta, _rules(request))
    return {"ok": True, "coins": balance}


@router.post("/accounts/{ident}/unlock-all")
def unlock_all(ident: str, request: Request, conn: Conn) -> dict:
    """Wirklich alles: Erfolge, Shop und Battle Pass (Joshs Vorgabe)."""
    rules = _rules(request)
    with db.Tx(conn):
        account = _account(conn, ident)
        data = progress.load(conn, account["id"], rules)
        new = [cid for cid in sorted(rules.catalog) if cid not in data["unlocked"]]
        data["unlocked"].extend(new)
        progress.save(conn, account["id"], data, rules, {cid: (origins.ADMIN, "") for cid in new})
        db.audit(conn, WHO, "unlock_all", f"{account['player_id']} +{len(new)}")
    return {"ok": True, "added": len(new), "unlocked": len(data["unlocked"])}


@router.post("/accounts/{ident}/progress-reset")
def progress_reset(ident: str, conn: Conn) -> dict:
    with db.Tx(conn):
        account = _account(conn, ident)
        progress.reset(conn, account["id"])
        db.audit(conn, WHO, "progress_reset", account["player_id"])
    return {"ok": True}


@router.post("/accounts/{ident}/delete")
def delete(ident: str, conn: Conn) -> dict:
    with db.Tx(conn):
        account = _account(conn, ident)
        accounts.delete(conn, account)
        db.audit(conn, WHO, "admin_delete", account["player_id"])
    return {"ok": True}


# --- Serverliste (hosting.py) ---------------------------------------------------------------

class SwitchIn(BaseModel):
    enabled: bool


@router.get("/servers")
def hosted_servers(conn: Conn) -> dict:
    """Schalter, alle selbst betriebenen Server und die Meldungen dazu (gemeldete zuerst)."""
    return hosting.admin_view(conn)


@router.post("/server-list")
def server_list_switch(body: SwitchIn, conn: Conn) -> dict:
    with db.Tx(conn):
        hosting.switch(conn, body.enabled, WHO)
    return {"ok": True, "enabled": body.enabled}


@router.post("/servers/{server_id}/hide")
def hide_server(server_id: str, conn: Conn) -> dict:
    return _hide(conn, server_id, True)


@router.post("/servers/{server_id}/show")
def show_server(server_id: str, conn: Conn) -> dict:
    return _hide(conn, server_id, False)


def _hide(conn, server_id: str, hidden: bool) -> dict:
    with db.Tx(conn):
        hosting.hide(conn, server_id, hidden, WHO)
    return {"ok": True, "hidden": hidden}


@router.post("/servers/{server_id}/reports-clear")
def clear_reports(server_id: str, conn: Conn) -> dict:
    with db.Tx(conn):
        hosting.clear_reports(conn, server_id, WHO)
    return {"ok": True}

"""HTTP-Endpunkte für Spieler (Etappe 1: Konten und Sitzungen)."""
from __future__ import annotations

import sqlite3
from collections.abc import Iterator
from contextlib import contextmanager
from typing import Annotated

from fastapi import APIRouter, Depends, Header, Query, Request
from pydantic import BaseModel, Field

from . import accounts, db, hosting, joining, limits, mood, overall, progress, reach, records, rounds, security, servers, shop
from .errors import ApiError
from .messages import text

router = APIRouter(prefix="/v1")
beat_router = APIRouter(prefix="/v1")   # app.py hängt ihn als ersten ein: FastAPI probiert die Pfade der Reihe nach durch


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


def client_net(request: Request) -> str:
    """Anschluss für Bremsen: bei IPv6 das /64, sonst hätte jeder Milliarden Adressen zum Raten."""
    ip = client_ip(request)
    parsed = servers.parse_ip(ip)
    return servers.net(parsed) if parsed else ip


def test_mode(request: Request) -> bool:
    return request.app.state.settings.test_mode


def phase_a(request: Request) -> bool:
    """Übergangsfrist: Login mit Kontonummer, Registrieren ohne Benutzernamen, Namensschutz der Altkonten."""
    return request.app.state.settings.number_login(db.now())


def pepper(request: Request) -> bytes:
    return request.app.state.pepper


@contextmanager
def password_place(request: Request) -> Iterator[None]:
    """Um alles, was Passwörter rechnet: begrenzt, wie viele solche Anfragen gleichzeitig laufen und warten (hashing.py)."""
    with request.app.state.password_queue.place(client_ip(request), limit_ip=not test_mode(request)):
        yield


class Auth:
    def __init__(self, session: sqlite3.Row, account: sqlite3.Row):
        self.session, self.account = session, account


def bearer(authorization: str | None) -> str:
    return (authorization or "").removeprefix("Bearer ").strip()


def require_auth(conn: Conn, authorization: Annotated[str | None, Header()] = None) -> Auth:
    token = bearer(authorization)
    found = accounts.session_account(conn, token) if token else None
    if found is None:
        raise ApiError(401, "not_logged_in", text("not_logged_in"))
    return Auth(*found)


AuthDep = Annotated[Auth, Depends(require_auth)]


def start_confirm(request: Request, conn: sqlite3.Connection, auth: Auth) -> limits.Attempt:
    """Vor jeder Bestätigung mit dem Passwort trotz gültiger Sitzung: Bremse prüfen und den Versuch zählen."""
    if test_mode(request) or not accounts.has_password(auth.account):
        return []
    with db.Tx(conn):
        return limits.start_confirm(conn, client_ip(request), auth.session["token_hash"])


# --- Modelle --------------------------------------------------------------------------------

class RegisterIn(BaseModel):
    username: str | None = Field(default=None, max_length=100)   # fehlt nur bei 3.0-Spielen (Phase A)
    display_name: str = Field(max_length=200)
    password: str = Field(max_length=500)
    device: str = Field(default="", max_length=100)


class LoginIn(BaseModel):
    username: str = Field(default="", max_length=100)
    account_number: str = Field(default="", max_length=40)       # nur in der Übergangsfrist (Phase A)
    password: str = Field(max_length=500)
    device: str = Field(default="", max_length=100)


class RecoverIn(BaseModel):
    username: str = Field(default="", max_length=100)            # leer: Code allein (Konto ohne Benutzernamen)
    code: str = Field(max_length=60)
    new_password: str = Field(max_length=500)
    device: str = Field(default="", max_length=100)


class UsernameIn(BaseModel):
    username: str = Field(max_length=100)


class RecoveryCodeIn(BaseModel):
    password: str = Field(max_length=500)


class PasswordIn(BaseModel):
    old: str = Field(max_length=500)
    new: str = Field(max_length=500)


class NameIn(BaseModel):
    display_name: str = Field(max_length=200)


class DeleteIn(BaseModel):
    password: str = Field(default="", max_length=500)            # leer nur bei Konten ohne Passwort


# --- Endpunkte ------------------------------------------------------------------------------

@router.post("/register")
def register(body: RegisterIn, request: Request, conn: Conn) -> dict:
    ip = client_ip(request)

    def check() -> None:
        if not test_mode(request):
            limits.check_register(conn, ip)
        if body.username is None and not phase_a(request):
            raise ApiError(422, "update_required", text("update_required"))

    with password_place(request):
        with db.Tx(conn):  # erst prüfen, dann rechnen; unten in der Transaktion alles noch einmal
            check()
            accounts.check_new(conn, body.display_name, body.password, body.username, reservations=phase_a(request))
        made = accounts.make_secrets(body.password, body.username is not None)
        with db.Tx(conn):
            check()
            account, code = accounts.create(conn, body.display_name, body.password, body.username, pepper(request), made,
                                            reservations=phase_a(request))
            limits.log_register(conn, ip)
            token, expires = accounts.new_session(conn, account["id"], body.device)
    answer = {**accounts.public(account), "session_token": token, "expires_at": expires}
    if body.username is not None:  # 3.0-Spiele: dort ist die Kontonummer der Code (steht schon in public)
        answer["recovery_code"] = security.format_code(code)
    return answer


@router.post("/login")
def login(body: LoginIn, request: Request, conn: Conn) -> dict:
    ip = client_ip(request)
    if body.username.strip():
        who = "user:" + security.username_key(body.username)[:40]
        find = lambda: accounts.by_username(conn, body.username)  # noqa: E731
        wrong = text("wrong_login")
    else:
        if not phase_a(request):
            raise ApiError(401, "number_login_ended", text("number_login_ended"))
        number = security.normalize_number(body.account_number) or body.account_number[:40]
        who = "acct:" + number
        find = lambda: accounts.by_number(conn, number)  # noqa: E731
        wrong = text("wrong_login_number")
    bremse = not test_mode(request)
    attempt: limits.Attempt = []
    with password_place(request):
        if bremse:
            with db.Tx(conn):
                attempt = limits.start_login(conn, ip, who)
        checked = find()
        if accounts.password_ok(checked, body.password):  # dauert, deshalb außerhalb der Transaktion
            with db.Tx(conn):
                account = find()
                if accounts.unchanged(checked, account, "pw_hash"):
                    limits.login_ok(conn, ip, who, attempt)
                    conn.execute("UPDATE accounts SET last_login_at = ? WHERE id = ?", (db.now(), account["id"]))
                    token, expires = accounts.new_session(conn, account["id"], body.device)
                    limits.cleanup(conn)
                    return {**accounts.public(account), "session_token": token, "expires_at": expires}
    raise ApiError(401, "wrong_login", wrong)


@router.post("/recover")
def recover(body: RecoverIn, request: Request, conn: Conn) -> dict:
    """Passwort vergessen: Benutzername + Wiederherstellungscode + neues Passwort. Ohne Benutzernamen nur für
    Konten, die noch keinen haben (Code allein). Danach: alle Sitzungen beendet, neuer Code (einmal sichtbar)."""
    ip = client_ip(request)
    who = "user:" + security.username_key(body.username)[:40] if body.username.strip() else "code"
    problem = security.password_problem(body.new_password)
    if problem:  # vor dem Code prüfen: ein Tippfehler im Passwort soll keinen Fehlversuch kosten
        raise ApiError(422, "bad_password", problem)
    bremse = not test_mode(request)
    find = lambda: accounts.recovery_account(conn, body.username, body.code, pepper(request))  # noqa: E731
    attempt: limits.Attempt = []
    with password_place(request):
        if bremse:
            with db.Tx(conn):
                target = accounts.by_username(conn, body.username) if body.username.strip() else None
                attempt = limits.start_recover(conn, ip, who, target["id"] if target is not None else None)
        checked = find()
        if accounts.recovery_ok(checked, body.code):  # dauert, deshalb außerhalb der Transaktion
            new_hash, code = security.hash_password(body.new_password), accounts.make_code()
            with db.Tx(conn):
                account = find()
                if accounts.unchanged(checked, account, "recovery_hash"):
                    accounts.recover(conn, account, new_hash, code, pepper(request))
                    limits.recover_ok(conn, ip, who, account["id"], attempt)
                    conn.execute("UPDATE accounts SET last_login_at = ? WHERE id = ?", (db.now(), account["id"]))
                    token, expires = accounts.new_session(conn, account["id"], body.device)
                    account = accounts.by_id(conn, account["id"])
                    return {**accounts.public(account), "session_token": token, "expires_at": expires,
                            "recovery_code": security.format_code(code.plain)}
    raise ApiError(401, "wrong_recovery", text("wrong_recovery"))


@router.post("/logout")
def logout(auth: AuthDep, conn: Conn) -> dict:
    with db.Tx(conn):
        conn.execute("DELETE FROM sessions WHERE id = ?", (auth.session["id"],))
    return {"ok": True}


@router.post("/password")
def password(body: PasswordIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    accounts.check_new_password(auth.account, body.new)  # zuerst: ein Tippfehler im neuen soll keinen Fehlversuch kosten
    with password_place(request):
        attempt = start_confirm(request, conn, auth)
        new_hash = accounts.check_change(auth.account, body.old, body.new)
        with db.Tx(conn):
            account = accounts.still_valid(conn, auth.session, auth.account)
            limits.confirm_ok(conn, auth.session["token_hash"], attempt)
            accounts.change_password(conn, account, new_hash, auth.session["id"])
    return {"ok": True}


def get_rules(request: Request) -> progress.Rules:
    return request.app.state.rules


RulesDep = Annotated[progress.Rules, Depends(get_rules)]


@router.get("/me")
def me(auth: AuthDep, conn: Conn, rules: RulesDep) -> dict:
    data = progress.load(conn, auth.account["id"], rules)
    return {**accounts.public(auth.account), "session_expires_at": auth.session["expires_at"],
            "progress": progress.public(data)}


class EquippedIn(BaseModel):
    equipped: dict[str, str] = Field(max_length=20)


@router.put("/me/equipped")
def set_equipped(body: EquippedIn, auth: AuthDep, conn: Conn, rules: RulesDep) -> dict:
    """Getragenes ändern; der Dienst nimmt nur freigeschaltete Stücke am richtigen Platz."""
    with db.Tx(conn):
        equipped = progress.set_equipped(conn, auth.account["id"], body.equipped, rules)
    return {"equipped": equipped}


class EmoteWheelIn(BaseModel):
    wheel: list[str] = Field(max_length=16)


@router.put("/me/emotes")
def set_emote_wheel(body: EmoteWheelIn, auth: AuthDep, conn: Conn, rules: RulesDep) -> dict:
    """Belegung des Emote-Rads (Kennung oder "" je Platz, [] = von selbst); nur freigeschaltete Emotes bleiben."""
    with db.Tx(conn):
        wheel = progress.set_emote_wheel(conn, auth.account["id"], body.wheel, rules)
    return {"emote_wheel": wheel}


@router.get("/pass")
def battle_pass_view(auth: AuthDep, conn: Conn, rules: RulesDep) -> dict:
    return progress.pass_view(progress.load(conn, auth.account["id"], rules), rules)


class BuyIn(BaseModel):
    item: str = Field(max_length=40)
    price: int = Field(ge=0, le=1_000_000)


@router.get("/shop")
def shop_view(auth: AuthDep, conn: Conn, rules: RulesDep) -> dict:
    return shop.view(progress.load(conn, auth.account["id"], rules), rules)


@router.post("/shop/buy")
def shop_buy(body: BuyIn, auth: AuthDep, conn: Conn, rules: RulesDep) -> dict:
    with db.Tx(conn):
        return shop.buy(conn, auth.account["id"], body.item, body.price, rules)


@router.get("/me/username-suggestion")
def username_suggestion(request: Request, auth: AuthDep, conn: Conn) -> dict:
    return {"username": accounts.suggest_username(conn, auth.account, phase_a(request))}


@router.post("/me/username")
def set_username(body: UsernameIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    """Altkonten wählen ihren Benutzernamen genau einmal (Pflichtfenster im Spiel)."""
    with db.Tx(conn):
        name = accounts.set_username(conn, auth.account, body.username, phase_a(request))
        account = accounts.by_id(conn, auth.account["id"])
    return accounts.public(account) | {"username": name}


@router.post("/me/recovery-code")
def new_recovery_code(body: RecoveryCodeIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    """Neuen Wiederherstellungscode erzeugen (Passwort nötig); der alte ist sofort ungültig."""
    accounts.need_password(auth.account)
    with password_place(request):
        attempt = start_confirm(request, conn, auth)
        accounts.confirm(auth.account, auth.session, body.password)
        code = accounts.make_code()
        with db.Tx(conn):
            account = accounts.still_valid(conn, auth.session, auth.account)
            limits.confirm_ok(conn, auth.session["token_hash"], attempt)
            accounts.new_recovery_code(conn, account, code, pepper(request))
            account = accounts.by_id(conn, account["id"])
    return {"recovery_code": security.format_code(code.plain), "recovery_set_at": account["recovery_set_at"]}


@router.put("/me/name")
def set_name(body: NameIn, auth: AuthDep, conn: Conn) -> dict:
    with db.Tx(conn):
        name = accounts.rename(conn, auth.account, body.display_name)
    return {"display_name": name}


@router.delete("/me")
def delete_me(body: DeleteIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    """Konto löschen. Bestätigung: das Passwort, bei Konten ohne Passwort eine frische Anmeldung."""
    with password_place(request):
        attempt = start_confirm(request, conn, auth)
        accounts.confirm(auth.account, auth.session, body.password)
        with db.Tx(conn):
            account = accounts.still_valid(conn, auth.session, auth.account)
            limits.confirm_ok(conn, auth.session["token_hash"], attempt)
            accounts.delete(conn, account)
    return {"ok": True}


# --- Beitreten (Etappe 4) -------------------------------------------------------------------

class TicketIn(BaseModel):
    """server_id (Kennung), invite (Einladungscode) oder server ("host:port") mit ip. Nur alte Spiele schicken server allein.
    password und invite nur für selbst betriebene Server (hosting.py)."""
    server: str = Field(default="", max_length=100)
    ip: str | None = Field(default=None, max_length=64)          # wohin das Spiel wirklich verbindet, "" = unbekannt
    server_id: str = Field(default="", max_length=40)
    password: str = Field(default="", max_length=200)
    invite: str = Field(default="", max_length=40)
    instance: str = Field(min_length=8, max_length=64)


class PresenceIn(BaseModel):
    server: str | None = Field(default=None, max_length=100)
    instance: str = Field(min_length=8, max_length=64)
    interval: int | None = Field(default=None, ge=2, le=30)     # so oft meldet sich das Spiel (fehlt bis 3.2)


class RedeemIn(BaseModel):
    ticket: str = Field(max_length=100)
    round: str = Field(default="", max_length=40)                # Kennung der privaten Runde (sonst leer)


@router.post("/join-ticket")
def join_ticket(body: TicketIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    """Ticket für genau einen Server. Kennt der Dienst ihn nicht, gibt es keines (unknown_server): Das Spiel tritt dann
    ohne Konto bei, und der Server bekommt nichts, womit er sich woanders als dieser Spieler ausgeben könnte."""
    if auth.account["must_change_pw"]:
        raise ApiError(403, "must_change_pw", text("must_change_pw"))
    by_id = body.server_id or body.invite
    addr = "" if by_id else servers.normalize_addr(body.server)
    account_id = auth.account["id"]

    def find() -> sqlite3.Row | None:
        if body.server_id:
            return servers.by_public_id(conn, body.server_id)
        if body.invite:
            invited = hosting.by_code(conn, body.invite)
            return servers.by_public_id(conn, invited["public_id"]) if invited is not None else None
        return servers.by_address(conn, addr, body.ip, client_ip(request))

    def issue(server: sqlite3.Row) -> dict:
        host, port = servers.address_of(server)
        ticket = joining.new_ticket(conn, account_id, body.instance, addr or f"{host}:{port}", server["id"])
        hosted = hosting.of(conn, server)  # Name für die Anzeige: vom Dienst, nicht vom Server
        return {"ticket": ticket, "expires_in": joining.TICKET_SECONDS, "server_id": server["public_id"],
                "official": bool(server["official"]), "address": host, "port": port} | ({"title": hosted["title"]} if hosted is not None else {})

    with db.Tx(conn):
        server = find()
        if server is None and not body.invite:
            old_game = not body.server_id and body.ip is None
            if not old_game or not request.app.state.settings.open_tickets(db.now()):
                raise ApiError(404, "unknown_server", text("server_offline" if by_id else "unknown_server"))
            ticket = joining.new_ticket(conn, account_id, body.instance, addr, None)
            return {"ticket": ticket, "expires_in": joining.TICKET_SECONDS}
        invited = _check_invite(conn, request, body.invite, server, account_id)
        if server is not None and (not body.invite or invited):
            if not hosting.needs_password(conn, hosting.of(conn, server), account_id, invited):
                return issue(server)
    if body.invite and not invited:  # nach dem COMMIT, sonst zählte der Fehlversuch nicht
        raise ApiError(404, "invite_unknown", text("invite_unknown"))
    if server is None:
        raise ApiError(404, "unknown_server", text("server_offline"))
    if not body.password:
        raise ApiError(403, "server_password_needed", text("server_password_needed"))
    host = hosting.of(conn, server)
    attempt: limits.Attempt = []
    with password_place(request):
        if not test_mode(request):
            with db.Tx(conn):
                attempt = limits.start_server_password(conn, client_net(request), account_id, server["id"])
        if host is not None and security.verify_password(host["pw_hash"], body.password):  # dauert, deshalb außerhalb der Transaktion
            with db.Tx(conn):
                server = find()
                now = hosting.of(conn, server)
                if now is not None and now["server_id"] == host["server_id"] and now["pw_hash"] == host["pw_hash"]:
                    hosting.needs_password(conn, now, account_id, False)  # inzwischen gesperrt?
                    limits.server_password_ok(conn, account_id, server["id"], attempt)
                    return issue(server)
    raise ApiError(403, "server_password_wrong", text("server_password_wrong"))


def _check_invite(conn: sqlite3.Connection, request: Request, code: str, server: sqlite3.Row | None, account_id: int) -> bool:
    """Gilt der Code, und zwar für diesen Server? Zählt Fehlversuche; Aufrufer hält die Transaktion."""
    if not code:
        return False
    if not test_mode(request):
        limits.check_invite(conn, client_net(request), account_id)
    target = hosting.by_code(conn, code)
    if target is None:
        if not test_mode(request):
            limits.invite_failed(conn, client_net(request), account_id)
        return False
    return server is None or target["id"] == server["id"]


class AnnounceIn(BaseModel):
    port: int = Field(ge=1, le=65535)
    local: list[Annotated[str, Field(max_length=64)]] = Field(default_factory=list, max_length=64)  # Adressen im Heimnetz
    # Nur für die Serverliste, sonst ohne Wirkung
    version: str = Field(default="", max_length=200)
    language: str = Field(default="", max_length=40)
    players: int = Field(default=0, ge=0, le=1000)
    max_players: int = Field(default=hosting.MAX_PLAYERS, ge=0, le=1000)
    open: bool = True                                            # False = der Server hört gerade auf


@router.post("/server/announce")
def server_announce(body: AnnounceIn, request: Request, conn: Conn, x_server_key: Annotated[str, Header(min_length=32, max_length=100)]) -> dict:
    """Ein fremder Server meldet sich, damit Tickets für ihn gelten. Den Schlüssel würfelt er selbst; offiziell wird er
    dadurch nie (das trägt nur der Admin ein)."""
    request.app.state.throttle.check("announce", client_net(request))
    with db.Tx(conn):
        before = servers.by_key(conn, x_server_key)
        hosting.check_key(conn, x_server_key, before)
        host = hosting.of(conn, before)
        if host is not None and not body.open:
            hosting.closed(conn, host["server_id"])
            return {"server_id": host["public_id"], "official": False, "interval": servers.ANNOUNCE_SECONDS}
        server = servers.announce(conn, x_server_key, client_ip(request), body.port, body.local)
        if host is not None:
            assert before is not None
            hosting.announced(conn, hosting.of(conn, server), before, body.version, body.language, body.players, body.max_players)
            host = hosting.of(conn, server)
    answer = {"server_id": server["public_id"], "official": bool(server["official"]), "interval": servers.ANNOUNCE_SECONDS}
    if host is None:
        return answer
    reach.recheck(request.app.state.reach, host)
    return answer | {"hosted": True, "title": host["title"], "access": host["access"], "guests": bool(host["guests"]),
                     "reachable": None if host["reachable"] is None else bool(host["reachable"])}


@beat_router.post("/presence")
async def presence(body: PresenceIn, request: Request, authorization: Annotated[str | None, Header()] = None) -> dict:
    """Herzschlag. Bewusst async und ohne AuthDep und Conn: gesammelt geschrieben und dort auch die Sitzung geprüft (beats.py)."""
    token = bearer(authorization)
    if not token:
        raise ApiError(401, "not_logged_in", text("not_logged_in"))
    await request.app.state.beats.beat(token, body.instance, body.server, body.interval)
    return {"ok": True, "interval": joining.BEAT_SECONDS}


@router.post("/tickets/redeem")
def redeem(body: RedeemIn, conn: Conn, rules: RulesDep, x_server_key: Annotated[str | None, Header()] = None) -> dict:
    """Nur der Server, für den das Ticket gilt (X-Server-Key). Ohne Schlüssel nur Tickets alter Spiele.
    Dazu Getragenes und Freigeschaltetes (zum Anzeigen und Prüfen beim Umziehen)."""
    with db.Tx(conn):
        server = servers.by_key(conn, x_server_key)
        if x_server_key and server is None:
            raise ApiError(403, "bad_server_key", text("bad_server_key"))
        hosting.check_key(conn, x_server_key, server)
        answer = joining.redeem(conn, body.ticket, server, body.round)
    account = accounts.by_player_id(conn, answer["player_id"])
    assert account is not None  # eben eingelöst
    data = progress.load(conn, account["id"], rules)
    return {**answer, "equipped": progress.worn(data, rules), "unlocked": data["unlocked"]}


# --- Private Runden (rounds.py) ---------------------------------------------------------------------

class RoundJoinIn(BaseModel):
    code: str = Field(max_length=40)
    instance: str = Field(min_length=8, max_length=64)


def _may_play(auth: Auth) -> None:
    if auth.account["must_change_pw"]:
        raise ApiError(403, "must_change_pw", text("must_change_pw"))


@router.get("/rounds")
def rounds_status(auth: AuthDep, conn: Conn) -> dict:
    """Bietet unser Server gerade private Runden an? Sonst zeigt das Menü sie nicht."""
    return rounds.status(conn, auth.account["id"])


@router.post("/rounds")
def rounds_create(request: Request, auth: AuthDep, conn: Conn) -> dict:
    """Runde bestellen; der Code gilt sofort, beitreten geht, sobald der Serverprozess läuft."""
    _may_play(auth)
    with db.Tx(conn):
        return rounds.create(conn, auth.account["id"], limited=not test_mode(request))


@router.post("/rounds/join")
def rounds_join(body: RoundJoinIn, request: Request, auth: AuthDep, conn: Conn) -> dict:
    _may_play(auth)
    ip, limited = client_ip(request), not test_mode(request)
    with db.Tx(conn):
        if limited:  # in der Transaktion: Gleichzeitige Versuche kommen so nicht an der Bremse vorbei
            limits.check_code(conn, ip, auth.account["id"])
        row = rounds.find(conn, body.code)
        if row is not None:
            return rounds.join(conn, row, auth.account["id"], body.instance)
        if limited:
            limits.code_failed(conn, ip, auth.account["id"])
    raise ApiError(404, "round_unknown", text("round_unknown"))  # nach dem COMMIT, sonst zählte der Fehlversuch nicht


# --- Fortschritt von offiziellen Servern (Etappe 5) -------------------------------------------------

def require_official(conn: Conn, x_server_key: Annotated[str | None, Header()] = None) -> sqlite3.Row:
    server = servers.by_key(conn, x_server_key)
    if server is None or not server["official"]:
        raise ApiError(403, "not_official", text("not_official"))
    return server


OfficialDep = Annotated[sqlite3.Row, Depends(require_official)]


class RoundReport(BaseModel):
    id: str = Field(min_length=1, max_length=40)
    state: str = Field(pattern="^(starting|open|ended)$")
    port: int = Field(default=0, ge=0, le=65535)
    players: int = Field(default=0, ge=0, le=100)
    reason: str = Field(default="", max_length=20)


class RoundSyncIn(BaseModel):
    address: str = Field(min_length=1, max_length=80, pattern=r"^[A-Za-z0-9.\-:\[\]]+$")
    max_rounds: int = Field(ge=0, le=500)
    rounds: list[RoundReport] = Field(default_factory=list, max_length=1000)


@router.post("/server/rounds")
def server_rounds(body: RoundSyncIn, server: OfficialDep, conn: Conn) -> dict:
    """Regelmäßige Meldung des Rundenverwalters (tools/runden_verwalter.py). Antwort: { start: [id], stop: [id] }."""
    with db.Tx(conn):
        return rounds.sync(conn, server["id"], body.address, body.max_rounds, [r.model_dump() for r in body.rounds])


# Spieler werden über die Spieler-ID geführt (Feld player_id). Das Feld account_number heißt aus
# Verträglichkeit mit 3.0-Servern noch so; es enthält seit dem Dienst-Update ebenfalls die Spieler-ID
# (so liefert sie /tickets/redeem), in der Übergangsfrist hilfsweise noch eine alte Kontonummer.

class RoundPlayer(BaseModel):
    account_number: str = Field(default="", max_length=20)   # "" = Gast (Bot), zählt nur für die Plätze
    player_id: str = Field(default="", max_length=20)
    place: int = Field(ge=0, le=100)
    points: int = Field(default=0, ge=-1000, le=1000)


class MatchPlayer(BaseModel):
    account_number: str = Field(default="", max_length=20)
    player_id: str = Field(default="", max_length=20)
    total: int = Field(ge=-100000, le=100000)
    played: bool = True


class ResultsIn(BaseModel):
    round_key: str = Field(min_length=1, max_length=100)
    kind: str = Field(default="round", pattern="^(round|match)$")
    minigame: str = Field(default="", max_length=64)
    team_round: bool = False
    seconds: float = Field(default=0.0, ge=0, le=36000)
    players: list[dict] = Field(max_length=32)
    game_version: str = Field(default="", max_length=200)        # diese drei fehlen bei Servern bis 3.7
    finished_at: int = Field(default=0, ge=0)                    # Unix-Zeit: Nachgereichtes zählt zu seiner Woche
    ranked: bool = True                                          # False = nicht für die Gesamtrangliste (später z. B. mit Mods)


class EventIn(BaseModel):
    event_key: str = Field(min_length=1, max_length=100)
    account_number: str = Field(default="", max_length=20)
    player_id: str = Field(default="", max_length=20)
    key: str = Field(max_length=40)
    amount: int = Field(default=1, ge=1, le=100)


@router.post("/server/results")
def server_results(body: ResultsIn, request: Request, server: OfficialDep, conn: Conn, rules: RulesDep) -> dict:
    """Rundenergebnis oder Partie-Ende. Liefert je Konto {fresh, progress}; zählt je round_key genau einmal."""
    model = RoundPlayer if body.kind == "round" else MatchPlayer
    try:
        players = [model(**p).model_dump() for p in body.players]
    except (TypeError, ValueError):
        raise ApiError(422, "invalid", text("invalid"))
    payload = {**body.model_dump(), "players": players}
    with db.Tx(conn):
        conn.execute("UPDATE servers SET last_seen_at = ? WHERE id = ?", (db.now(), server["id"]))
        if body.kind == "round":
            payload["game_version"] = records.version(body.game_version)
            answer = progress.apply_round(conn, server["id"], payload, rules, phase_a(request),
                                          server["public_id"] if body.ranked else None)
        else:
            answer = progress.apply_match(conn, server["id"], payload, rules, phase_a(request))
    return {"players": answer}


@router.post("/server/events")
def server_events(body: EventIn, request: Request, server: OfficialDep, conn: Conn, rules: RulesDep) -> dict:
    with db.Tx(conn):
        answer = progress.apply_event(conn, server["id"], body.model_dump(), rules, phase_a(request))
    return {"players": answer}


# --- Rekorde (Etappe 6) --------------------------------------------------------------------------

class RecordPlayer(BaseModel):
    account_number: str = Field(default="", max_length=20)   # "" = Gast (nur Testbots), dann zählt name
    player_id: str = Field(default="", max_length=20)
    name: str = Field(default="", max_length=64)


class RecordEntry(BaseModel):
    players: list[RecordPlayer] = Field(min_length=1, max_length=16)
    value: float


class BoardEntry(RecordPlayer):
    value: float


class RecordsIn(BaseModel):
    key: str = Field(min_length=1, max_length=160)
    fastest: bool = False          # Rekord: kleiner ist besser (Zeiten)
    board_fastest: bool | None = None  # Bestenliste, fehlt = wie fastest
    date: str = Field(default="", max_length=10)
    game_version: str = Field(default="", max_length=200)      # fehlt bei Servern bis 3.5
    finished_at: int = Field(default=0, ge=0)                  # wie bei ResultsIn
    ranked: bool = True
    record: list[RecordEntry] = Field(default_factory=list, max_length=32)   # Rekord-Kandidaten der Runde
    board: list[BoardEntry] = Field(default_factory=list, max_length=200)    # Werte für die Bestenliste


@router.post("/server/records")
def server_records(body: RecordsIn, request: Request, server: OfficialDep, conn: Conn) -> dict:
    """Rekord-Meldung einer Runde (report_record / report_board). Der Dienst entscheidet endgültig."""
    with db.Tx(conn):
        conn.execute("UPDATE servers SET last_seen_at = ? WHERE id = ?", (db.now(), server["id"]))
        answer: dict = {"key": body.key}
        if body.record:
            answer["record"] = records.submit_record(conn, server["id"], body.key, body.fastest,
                                                     [e.model_dump() for e in body.record], body.date,
                                                     phase_a(request), body.game_version)
        if body.board:
            board_fastest = body.fastest if body.board_fastest is None else body.board_fastest
            answer["board"] = records.submit_board(conn, server["id"], body.key, board_fastest,
                                                   [e.model_dump() for e in body.board], body.date,
                                                   phase_a(request), body.game_version)
        if body.ranked:
            _rank_values(conn, server, body, phase_a(request))
    return answer


def _rank_values(conn: sqlite3.Connection, server: sqlite3.Row, body: RecordsIn, allow_number: bool) -> None:
    """Dieselben Werte für die Gesamtrangliste: Dort zählt jeder, nicht nur der beste. Nach submit_…, das die Richtung festlegt."""
    board = [{"players": [e.model_dump()], "value": e.value} for e in body.board]
    board_fastest = body.fastest if body.board_fastest is None else body.board_fastest
    for kind, table, fastest, entries in (("record", "records", body.fastest, [e.model_dump() for e in body.record]),
                                          ("board", "board_entries", board_fastest, board)):
        values = records.account_values(conn, entries, allow_number)
        if values:
            overall.add_values(conn, server["public_id"], f"{kind}:{body.key}", records.direction(conn, table, body.key, fastest),
                               values, overall.moment(body.finished_at), records.version(body.game_version))


# --- Anonyme Statistik (Abstimmung und Daumen) ----------------------------------------------------

MinigameId = Annotated[str, Field(pattern="^[a-z0-9_]{1,64}$")]
MoodKey = Annotated[str, Field(pattern="^[0-9a-f]{32}$")]


class VoteOption(BaseModel):
    minigame: MinigameId
    title: str = Field(default="", max_length=60)
    votes: int = Field(ge=0, le=32)
    won: bool = False


class VotesIn(BaseModel):
    key: MoodKey
    options: list[VoteOption] = Field(min_length=2, max_length=6)


class RatingsIn(BaseModel):
    key: MoodKey
    minigame: MinigameId
    title: str = Field(default="", max_length=60)
    up: int = Field(ge=0, le=32)
    down: int = Field(ge=0, le=32)


@router.post("/server/votes")
def server_votes(body: VotesIn, server: OfficialDep, conn: Conn) -> dict:
    """Ergebnis einer Abstimmung, nur Stimmen je Minispiel (nie wer)."""
    with db.Tx(conn):
        return {"counted": mood.add_vote(conn, body.key, [o.model_dump() for o in body.options])}


@router.post("/server/ratings")
def server_ratings(body: RatingsIn, server: OfficialDep, conn: Conn) -> dict:
    """Daumen einer Runde, nur die Summen."""
    with db.Tx(conn):
        return {"counted": mood.add_rating(conn, body.key, body.minigame, body.title, body.up, body.down)}


@router.get("/records")
def get_records(conn: Conn) -> dict:
    """Alle Rekorde und Bestenlisten (öffentlich lesbar), Namen aktuell."""
    return records.all_records(conn)


@router.get("/overall")
def get_overall(conn: Conn, period: Annotated[str, Query(pattern="^(week|month|all)$")] = "week",
                authorization: Annotated[str | None, Header()] = None) -> dict:
    """Gesamtrangliste (öffentlich lesbar). Mit gültiger Sitzung steht unter „me“ auch der eigene Stand."""
    token = bearer(authorization)
    found = accounts.session_account(conn, token) if token else None
    return overall.view(conn, period, found[1]["id"] if found is not None else None)


@router.get("/server/worn/{player_id}")
def server_worn(player_id: str, request: Request, conn: Conn, rules: RulesDep) -> dict:
    """Aktuell Getragenes (jeder Server/Host), z. B. nachdem jemand im Menü umgezogen ist."""
    account = accounts.by_ident(conn, player_id, phase_a(request))
    if account is None or account["status"] != "active":
        raise ApiError(404, "unknown_account", text("unknown_account"))
    data = progress.load(conn, account["id"], rules)
    return {"equipped": progress.worn(data, rules), "unlocked": data["unlocked"]}

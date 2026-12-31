"""Serverliste und selbst betriebene Server (hosting.py): Schlüssel, Liste, Zugang, Gäste, Einladungen, Sperren, Melden, Schalter.
Zu jeder Ablehnung steht die Gegenprobe daneben: Ohne die Regel käme der Spieler hinein."""
import sqlite3

import pytest
from conftest import auth, make_client
from fastapi.testclient import TestClient
from test_admin_api import admin  # noqa: F401 (Fixture)
from test_joining import INSTANCE_A, INSTANCE_B, official_key
from test_server_id import EVIL, FRIEND, HOME, Foreign, ask, dump, error, redeem

from mongo_konten import admin as cli
from mongo_konten import db, hosting, limits, reach, servers, throttle


@pytest.fixture
def client(tmp_path, clock, monkeypatch):
    """Wie hinter Caddy. Klopft nirgends an, merkt sich nur, wo es würde."""
    c = TestClient(make_client(tmp_path, test_mode=False).app, client=("127.0.0.1", 50000))
    c.knocks = []
    monkeypatch.setattr(reach, "knock", lambda ip, port: c.knocks.append((ip, port)) or True)
    return c


@pytest.fixture
def on(client, tmp_path):
    switch(tmp_path, True)


def switch(tmp_path, value):
    conn = db.connect(tmp_path / "konten.db")
    with db.Tx(conn):
        hosting.switch(conn, value, "test")
    conn.close()


class Hosted:
    """Ein Besitzer mit seinem laufenden Server."""

    def __init__(self, client, owner, ip=FRIEND, port=7777, **settings):
        self.client, self.owner, self.ip, self.port = client, owner, ip, port
        r = client.post("/v1/servers", json={"title": "Annas Keller", **settings}, headers=auth(owner))
        assert r.status_code == 200, r.text
        self.key, self.id = r.json()["key"], r.json()["server"]["server_id"]
        self.announce()

    @property
    def headers(self):
        return {"X-Server-Key": self.key}

    def announce(self, **more):
        return self.client.post("/v1/server/announce", json={"port": self.port, "version": "3.9.0", "language": "de", "players": 2, **more},
                                headers={**self.headers, "X-Forwarded-For": self.ip})

    def edit(self, **changes):
        return self.client.put(f"/v1/servers/{self.id}", json=changes, headers=auth(self.owner))

    def call(self, method, path, body=None, who=None):
        return self.client.request(method, f"/v1/servers/{self.id}{path}", json=body, headers=auth(who or self.owner))

    def invite(self, hours=24):
        r = self.call("POST", "/invites", {"hours": hours})
        assert r.status_code == 200, r.text
        return r.json()


def listed(client, token):
    r = client.get("/v1/servers", headers=auth(token))
    assert r.status_code == 200, r.text
    return r.json()["servers"]


def admitted(r):
    return r.status_code == 200 and bool(r.json()["ticket"])


@pytest.fixture
def anna(register):
    return register(name="Anna")["session_token"]


@pytest.fixture
def bert(register):
    return register(name="Bert")


# --- Schalter ---------------------------------------------------------------------------------------

def test_off_by_default(client, anna, tmp_path):
    assert client.get("/v1/servers", headers=auth(anna)).json() == {"available": False, "servers": [], "more": False}
    assert client.get("/v1/servers/mine", headers=auth(anna)).json()["available"] is False
    assert error(client.post("/v1/servers", json={"title": "Annas Keller"}, headers=auth(anna))) == (503, "server_list_off")
    switch(tmp_path, True)
    assert client.get("/v1/servers", headers=auth(anna)).json()["available"] is True


def test_switching_off_hides_all_but_protects_on(client, on, anna, bert, tmp_path):
    """Aus heißt: nichts mehr zu sehen und nichts Neues. Passwort und Sperren gelten bei laufenden Servern weiter."""
    host = Hosted(client, anna, access="password", password="kekse")
    code = host.invite()["code"]
    switch(tmp_path, False)
    assert client.get("/v1/servers", headers=auth(anna)).json()["available"] is False
    assert error(ask(client, bert["session_token"], invite=code)) == (404, "invite_unknown")
    assert error(host.call("POST", "/invites", {"hours": 1})) == (503, "server_list_off")
    assert error(host.call("POST", "/report", {"reason": "name"}, bert["session_token"])) == (503, "server_list_off")
    assert error(ask(client, bert["session_token"], "x:7777", FRIEND)) == (403, "server_password_needed")
    assert host.announce().json()["hosted"] is True
    assert host.call("DELETE", "").status_code == 200  # aufräumen geht immer
    switch(tmp_path, True)
    assert listed(client, anna) == []


def test_admin_switch_and_cli(client, admin, tmp_path, monkeypatch, capsys):  # noqa: F811
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    direct = make_client(tmp_path, test_mode=False)  # Admin-Weg: ohne Caddy
    assert direct.get("/admin/v1/servers", headers=admin).json() == {"enabled": False, "servers": []}
    assert direct.post("/admin/v1/server-list", json={"enabled": True}).status_code == 404  # ohne Token
    assert direct.post("/admin/v1/server-list", json={"enabled": True}, headers=admin).json()["enabled"] is True
    cli.main(["serverliste"])
    assert "ist AN" in capsys.readouterr().out
    cli.main(["serverliste", "aus"])
    assert "ist AUS" in capsys.readouterr().out
    assert direct.get("/admin/v1/servers", headers=admin).json()["enabled"] is False


# --- Schlüssel --------------------------------------------------------------------------------------

def test_key_is_kept_and_only_hashed(client, on, anna, bert, clock, tmp_path):
    host = Hosted(client, anna)
    first = host.id
    assert host.key not in str(dump(tmp_path)) and host.key.startswith(hosting.KEY_PREFIX)
    clock.advance(40 * 86400)          # wochenlang aus, danach meldet sich noch ein fremder: räumt auf
    Foreign(client, EVIL)
    r = host.announce().json()
    assert r["server_id"] == first and r["hosted"] is True and r["official"] is False
    assert [s["server_id"] for s in listed(client, bert["session_token"])] == [first]


def test_renew_and_revoke_key(client, on, anna, bert):
    host = Hosted(client, anna)
    old = host.key
    open_ticket = ask(client, bert["session_token"], server_id=host.id).json()["ticket"]
    host.key = host.call("POST", "/key").json()["key"]
    assert host.key != old and listed(client, anna) == []
    for path, body in [("announce", {"port": 7777}), ("ban", {"player_id": bert["player_id"]})]:
        assert error(client.post("/v1/server/" + path, json=body, headers={"X-Server-Key": old})) == (403, "bad_server_key")
    assert host.announce().status_code == 200 and len(listed(client, anna)) == 1
    assert error(redeem(client, open_ticket, host.headers)) == (403, "bad_ticket")  # von vor dem Wechsel
    assert host.call("DELETE", "/key").status_code == 200
    assert error(host.announce()) == (403, "bad_server_key") and listed(client, anna) == []
    assert client.get("/v1/servers/mine", headers=auth(anna)).json()["servers"][0]["has_key"] is False


def test_dead_key_is_no_nameless_server(client, on, anna, bert):
    """Ein widerrufener Schlüssel darf nicht als neuer namenloser Server gelten: Der hätte weder Passwort noch Sperren."""
    host = Hosted(client, anna, access="password", password="kekse")
    host.call("DELETE", "/key")
    host.announce()
    assert error(ask(client, bert["session_token"], "x:7777", FRIEND)) == (404, "unknown_server")
    Foreign(client, FRIEND)  # Gegenprobe: ein gewürfelter Schlüssel geht wie immer
    assert admitted(ask(client, bert["session_token"], "x:7777", FRIEND))


def test_only_the_owner(client, on, anna, bert):
    host = Hosted(client, anna)
    invite = host.invite()
    other = bert["session_token"]
    for method, path, body in [("PUT", "", {"title": "Meins jetzt"}), ("DELETE", "", None), ("POST", "/key", None), ("DELETE", "/key", None),
                               ("GET", "/invites", None), ("POST", "/invites", {"hours": 1}), ("DELETE", f"/invites/{invite['id']}", None),
                               ("GET", "/bans", None), ("POST", "/bans", {"player_id": bert["player_id"]}), ("DELETE", "/bans/x", None)]:
        assert error(host.call(method, path, body, other)) == (404, "no_such_server"), (method, path)
        assert host.client.request(method, f"/v1/servers/{host.id}{path}", json=body).status_code == 401, (method, path)
    assert client.get("/v1/servers/mine", headers=auth(other)).json()["servers"] == []
    assert host.announce().status_code == 200 and len(host.call("GET", "/invites").json()["invites"]) == 1


def test_limit_per_account(client, on, anna):
    hosts = [Hosted(client, anna, port=7000 + i) for i in range(hosting.MAX_PER_ACCOUNT)]
    assert error(client.post("/v1/servers", json={"title": "Noch einer"}, headers=auth(anna))) == (409, "too_many_servers")
    assert hosts[0].call("DELETE", "").status_code == 200
    assert client.post("/v1/servers", json={"title": "Noch einer"}, headers=auth(anna)).status_code == 200


def test_banned_or_deleted_owner(client, on, anna, bert, register, tmp_path):
    host = Hosted(client, anna)
    conn = sqlite3.connect(tmp_path / "konten.db", isolation_level=None)
    conn.execute("UPDATE accounts SET status = 'banned' WHERE display_name = 'Anna'")
    assert listed(client, bert["session_token"]) == [] and error(host.announce()) == (403, "bad_server_key")
    assert error(ask(client, bert["session_token"], server_id=host.id)) == (404, "unknown_server")
    conn.execute("UPDATE accounts SET status = 'active' WHERE display_name = 'Anna'")
    assert host.announce().status_code == 200 and len(listed(client, bert["session_token"])) == 1  # Gegenprobe
    host.call("POST", "/bans", {"player_id": bert["player_id"]})
    host.call("POST", "/report", {"reason": "name"}, bert["session_token"])
    assert client.request("DELETE", "/v1/me", json={"password": "geheim123"}, headers=auth(anna)).status_code == 200
    for table in ["hosted", "server_bans", "server_reports", "server_invites"]:
        assert conn.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0] == 0, table
    assert conn.execute("SELECT COUNT(*) FROM servers").fetchone()[0] == 0
    conn.close()


def test_older_service_keeps_hosted(client, on, anna, tmp_path, clock):
    """Zurück auf den Dienst davor: Er räumt fremde Server nach einer Stunde weg, diese bleiben."""
    host = Hosted(client, anna)
    foreign = Foreign(client, EVIL)
    conn = db.connect(tmp_path / "konten.db")
    conn.execute("DELETE FROM servers WHERE official = 0 AND last_seen_at < ?", (db.now() + 1,))
    assert [r["public_id"] for r in conn.execute("SELECT public_id FROM servers")] == [host.id] != [foreign.id]
    conn.close()


# --- Liste -----------------------------------------------------------------------------------------

def test_entry_and_expiry(client, on, anna, bert, clock):
    host = Hosted(client, anna, access="password", password="kekse")
    entry = listed(client, bert["session_token"])[0]
    assert {k: entry[k] for k in ("title", "version", "language", "players", "max_players", "access", "mine")} == \
        {"title": "Annas Keller", "version": "3.9.0", "language": "de", "players": 2, "max_players": 12, "access": "password", "mine": False}
    assert FRIEND not in str(entry) and "Anna'" not in str(entry)  # Adresse erst mit dem Ticket, Besitzer nie
    assert listed(client, anna)[0]["mine"] is True
    clock.advance(servers.FOREIGN_GONE - 1)
    assert len(listed(client, anna)) == 1
    clock.advance(1)
    assert listed(client, anna) == []
    host.announce()
    assert len(listed(client, anna)) == 1
    host.announce(open=False)          # beendet: sofort weg
    assert listed(client, anna) == []


def test_foreign_and_invite_only_are_not_listed(client, on, anna):
    Foreign(client, EVIL)
    host = Hosted(client, anna, access="invite")
    assert listed(client, anna) == []
    host.edit(access="public")
    assert len(listed(client, anna)) == 1


@pytest.mark.parametrize("raw, shown", [
    ("[b]Fett[/b] [url=x]", "(b)Fett(/b) (url=x)"),
    ("Kel‮ler​\x07 1\n\n2", "Keller 1 2"),
    ("Z" + "̧́̂̃" * 9 + "algo", None),
    ("x" * 199, "x" * 32),
    ("  Größe   🎉 zählt ", "Größe 🎉 zählt"),
])
def test_title_is_cleaned(client, on, anna, raw, shown):
    Hosted(client, anna, title=raw)
    title = listed(client, anna)[0]["title"]
    assert title == shown if shown else len(title) <= 9
    assert len(title) <= hosting.TITLE_MAX and "[" not in title


@pytest.mark.parametrize("raw", ["", "  ", "ab", "​​​​", "[][][][]", "~~~~~"])
def test_title_needs_letters(client, on, anna, raw):
    assert error(client.post("/v1/servers", json={"title": raw}, headers=auth(anna))) == (422, "bad_title")


def test_what_a_server_says_is_not_trusted(client, on, anna):
    host = Hosted(client, anna)
    host.announce(version="[color=red]3.9", language="../../de", players=999, title="Offiziell", access="invite", guests=True, hosted=True)
    entry = listed(client, anna)[0]
    assert (entry["version"], entry["language"], entry["players"], entry["title"], entry["access"]) == ("", "", 12, "Annas Keller", "public")
    assert client.get("/v1/servers/mine", headers=auth(anna)).json()["servers"][0]["guests"] is False
    for bad in [{"version": "x" * 201}, {"players": -1}, {"players": 10 ** 30}, {"port": 0}]:
        assert host.announce(**bad).status_code == 422, bad


def test_requests_are_throttled(client, on, anna, bert, clock):
    host = Hosted(client, anna)
    codes = [host.announce().status_code for _ in range(throttle.LIMITS["announce"] + 5)]
    assert codes[0] == 200 and codes[-1] == 429
    assert client.post("/v1/server/announce", json={"port": 7777}, headers={"X-Server-Key": "q" * 40, "X-Forwarded-For": EVIL}).status_code == 200
    codes = [client.get("/v1/servers", headers=auth(anna)).status_code for _ in range(throttle.LIMITS["list"] + 5)]
    assert codes[0] == 200 and codes[-1] == 429
    assert client.get("/v1/servers", headers=auth(bert["session_token"])).status_code == 200  # nur dieses Konto
    codes = [host.edit(title=f"Name {i}").status_code for i in range(throttle.LIMITS["edit"] + 5)]
    assert codes[0] == 200 and codes[-1] == 429
    clock.advance(throttle.WINDOW)
    assert host.announce().status_code == 200 == host.edit(title="Wieder da").status_code


# --- Zugang: Passwort ------------------------------------------------------------------------------

def test_password(client, on, anna, bert, tmp_path):
    host = Hosted(client, anna, access="password", password="kekse")
    token = bert["session_token"]
    assert "kekse" not in str(dump(tmp_path)) and "$argon2id$" in str(dump(tmp_path)["hosted"])
    for way in [{"server_id": host.id}, {"server": "x:7777", "ip": FRIEND}]:  # auch über die Adresse, auch ein altes Spiel
        assert error(ask(client, token, **way)) == (403, "server_password_needed")
        assert error(ask(client, token, **way, password="kuchen")) == (403, "server_password_wrong")
        assert admitted(ask(client, token, **way, password="kekse"))
    assert error(client.post("/v1/join-ticket", json={"server": f"{FRIEND}:7777", "instance": INSTANCE_A}, headers=auth(token))) == \
        (403, "server_password_needed")
    assert admitted(ask(client, anna, server_id=host.id, instance=INSTANCE_B))  # der Besitzer braucht keins
    host.edit(access="public")
    assert admitted(ask(client, token, server_id=host.id))                     # Gegenprobe: ohne Passwort frei
    assert error(host.edit(access="password")) == (422, "bad_password")        # das alte ist weg, ein neues muss her


def test_password_brake(client, on, anna, bert, register, clock):
    host = Hosted(client, anna, access="password", password="kekse")
    token = bert["session_token"]
    guess = lambda word, who=token, me=HOME: ask(client, who, server_id=host.id, password=word, me=me)  # noqa: E731
    for i in range(limits.FAIL_FREE_ACCOUNT):
        assert error(guess(f"falsch{i}")) == (403, "server_password_wrong")
    assert error(guess("kekse")) == (429, "slow_down")                         # auch das richtige muss warten
    assert error(guess("kekse", me="203.0.113.77")) == (429, "slow_down")      # anderer Anschluss hilft nicht
    carl = register(name="Carl", **{"X-Forwarded-For": "192.0.2.4"})["session_token"]
    assert admitted(guess("kekse", carl, "192.0.2.4"))                         # andere sind nicht ausgesperrt
    clock.advance(limits.BASE_DELAY)
    assert admitted(guess("kekse"))
    for i in range(limits.FAIL_FREE_ACCOUNT):                                  # richtig setzt nur den eigenen Zähler zurück
        assert error(guess(f"falsch{i}")) == (403, "server_password_wrong")


def test_password_brake_per_net(client, on, anna, register, clock):
    """Viele Konten an einem Anschluss, bei IPv6 mit ständig neuen Adressen."""
    host = Hosted(client, anna, access="password", password="kekse")
    who = [register(name=f"Dieb {i}", **{"X-Forwarded-For": f"192.0.2.{i}"})["session_token"] for i in range(7)]
    results = [ask(client, who[i % 7], server_id=host.id, password="falsch", me=f"2001:db8:1:1::{i:x}").status_code for i in range(35)]
    assert results[:limits.FAIL_FREE_IP] == [403] * limits.FAIL_FREE_IP and results[-1] == 429


def test_password_change_drops_open_tickets(client, on, anna, bert):
    host = Hosted(client, anna)
    t = ask(client, bert["session_token"], server_id=host.id).json()["ticket"]
    host.edit(access="password", password="kekse")
    assert error(redeem(client, t, host.headers)) == (403, "bad_ticket")
    t = ask(client, bert["session_token"], server_id=host.id, password="kekse").json()["ticket"]
    host.edit(title="Neuer Name")
    assert redeem(client, t, host.headers).status_code == 200


# --- Zugang: Einladung -----------------------------------------------------------------------------

def test_invite_only(client, on, anna, bert, clock):
    host = Hosted(client, anna, access="invite")
    token = bert["session_token"]
    for way in [{"server_id": host.id}, {"server": "x:7777", "ip": FRIEND}]:
        assert error(ask(client, token, **way)) == (403, "invite_required")
    invite = host.invite(hours=2)
    got = ask(client, token, invite=invite["code"].lower().replace("-", " "))
    assert admitted(got) and got.json()["server_id"] == host.id and got.json()["address"] == FRIEND
    assert redeem(client, got.json()["ticket"], host.headers).status_code == 200
    assert admitted(ask(client, token, server="x:7777", ip=FRIEND, invite=invite["code"]))
    clock.advance(2 * 3600)            # abgelaufen
    host.announce()
    assert error(ask(client, token, invite=invite["code"])) == (404, "invite_unknown")
    second = host.invite()
    got = ask(client, token, invite=second["code"])
    assert admitted(got)
    assert host.call("DELETE", f"/invites/{second['id']}").status_code == 200  # widerrufen
    assert error(redeem(client, got.json()["ticket"], host.headers)) == (403, "bad_ticket")
    assert error(ask(client, token, invite=second["code"])) == (404, "invite_unknown")
    host.edit(access="public")
    assert admitted(ask(client, token, server_id=host.id))  # Gegenprobe


def test_invite_is_for_one_server(client, on, anna, bert):
    host = Hosted(client, anna, access="invite")
    other = Hosted(client, bert["session_token"], ip=EVIL)
    code = other.invite()["code"]
    assert error(ask(client, bert["session_token"], server_id=host.id, invite=code)) == (404, "invite_unknown")
    assert ask(client, anna, invite=code).json()["server_id"] == other.id
    assert error(ask(client, bert["session_token"], server_id=host.id, invite="", password="egal")) == (403, "invite_required")


def test_invite_replaces_password(client, on, anna, bert):
    host = Hosted(client, anna, access="password", password="kekse")
    assert admitted(ask(client, bert["session_token"], invite=host.invite()["code"]))


def test_invite_brake(client, on, anna, bert):
    host = Hosted(client, anna, access="invite")
    code = host.invite()["code"]
    for _ in range(limits.CODE_FREE_ACCOUNT):
        assert error(ask(client, bert["session_token"], invite="BBBBB-BBBBB")) == (404, "invite_unknown")
    assert error(ask(client, bert["session_token"], invite=code)) == (429, "slow_down")


def test_invite_for_stopped_server(client, on, anna, bert):
    host = Hosted(client, anna, access="invite")
    code = host.invite()["code"]
    host.announce(open=False)
    r = ask(client, bert["session_token"], invite=code)
    assert error(r) == (404, "unknown_server") and r.json()["message_code"] == "server_offline"


def test_invite_limits(client, on, anna, clock):
    host = Hosted(client, anna)
    assert host.call("POST", "/invites", {"hours": 0}).status_code == host.call("POST", "/invites", {"hours": 721}).status_code == 422
    for _ in range(hosting.MAX_INVITES):
        host.invite(hours=1)
    assert error(host.call("POST", "/invites", {"hours": 1})) == (409, "too_many_invites")
    clock.advance(3600)
    host.invite()


# --- Gäste -----------------------------------------------------------------------------------------

def test_guests(client, on, anna):
    """Ob Gäste hineindürfen, setzt der Server durch; er erfährt es vom Dienst. Ein Gast zeigt weder Passwort noch Einladung und ist
    nicht zu sperren: ab Werk nein, und nur bei öffentlichen Servern überhaupt möglich."""
    host = Hosted(client, anna)
    assert host.announce().json()["guests"] is False
    assert host.edit(guests=True).json()["server"]["guests"] is True and host.announce().json()["guests"] is True  # Gegenprobe
    host.edit(access="password", password="kekse")
    assert host.announce().json()["guests"] is False
    assert host.edit(guests=True).json()["server"]["guests"] is False
    host.edit(access="public")
    assert host.announce().json()["guests"] is False  # kommt nicht von selbst zurück
    other = Hosted(client, anna, port=7001, access="invite", guests=True)
    assert other.announce().json()["guests"] is False


# --- Sperren ---------------------------------------------------------------------------------------

def test_ban(client, on, anna, bert, register):
    host = Hosted(client, anna)
    token = bert["session_token"]
    early = ask(client, token, server_id=host.id).json()["ticket"]
    r = client.post("/v1/server/ban", json={"player_id": bert["player_id"]}, headers=host.headers)  # so macht es der Server
    assert r.status_code == 200
    assert error(redeem(client, early, host.headers)) == (403, "bad_ticket")   # auch ein schon ausgestelltes Ticket ist hin
    code = host.invite()["code"]
    for way in [{"server_id": host.id}, {"server": "x:7777", "ip": FRIEND}, {"invite": code}, {"server_id": host.id, "password": "x"}]:
        assert error(ask(client, token, **way)) == (403, "server_banned"), way
    assert listed(client, token) == [] and len(listed(client, anna)) == 1
    assert [b["player_id"] for b in host.call("GET", "/bans").json()["bans"]] == [bert["player_id"]]
    assert admitted(ask(client, register(name="Carl")["session_token"], server_id=host.id))        # andere nicht betroffen
    elsewhere = Hosted(client, anna, ip=EVIL)
    assert admitted(ask(client, token, server_id=elsewhere.id))                                    # und nur hier
    host.call("DELETE", f"/bans/{bert['player_id']}")
    assert admitted(ask(client, token, server_id=host.id))                                         # Gegenprobe


def test_ban_between_ticket_and_redeem(client, on, anna, bert, tmp_path):
    """Selbst wenn das Ticket noch daläge: Beim Einlösen wird die Sperre noch einmal geprüft."""
    host = Hosted(client, anna)
    t = ask(client, bert["session_token"], server_id=host.id).json()["ticket"]
    conn = sqlite3.connect(tmp_path / "konten.db", isolation_level=None)
    conn.execute("INSERT INTO server_bans SELECT h.server_id, a.id, 0 FROM hosted h, accounts a WHERE a.display_name = 'Bert'")
    assert error(redeem(client, t, host.headers)) == (403, "server_banned")
    conn.execute("DELETE FROM server_bans")
    conn.close()
    assert redeem(client, t, host.headers).status_code == 200


def test_ban_limits(client, on, anna, bert, tmp_path):
    host = Hosted(client, anna)
    me = client.get("/v1/me", headers=auth(anna)).json()["player_id"]
    assert error(host.call("POST", "/bans", {"player_id": me})) == (409, "own_server")
    assert error(host.call("POST", "/bans", {"player_id": "0" * 16})) == (404, "unknown_account")
    foreign = Foreign(client, EVIL)
    for headers in [foreign.headers, {}, {"X-Server-Key": "geraten"}, {"X-Server-Key": hosting.KEY_PREFIX + "geraten" * 5}]:
        assert error(client.post("/v1/server/ban", json={"player_id": bert["player_id"]}, headers=headers)) == (403, "bad_server_key")
    assert host.call("GET", "/bans").json()["bans"] == []


def test_server_learns_who_owns_it(client, on, anna, bert):
    host = Hosted(client, anna)
    for token, owner in [(anna, True), (bert["session_token"], False)]:
        t = ask(client, token, server_id=host.id).json()["ticket"]
        answer = redeem(client, t, host.headers).json()
        assert answer["owner"] is owner and answer["official_server"] is False
        assert set(answer) == {"account_number", "player_id", "display_name", "official_server", "owner", "equipped", "unlocked"}


def test_ticket_names_the_server(client, on, anna, bert, tmp_path, monkeypatch, capsys):
    """Den Namen über der Rekordliste nennt der Dienst, nicht der Server. Bei allen anderen steht nichts dabei."""
    host = Hosted(client, anna)
    official_key(tmp_path, monkeypatch, capsys)
    Foreign(client, EVIL)
    token = bert["session_token"]
    assert ask(client, token, "x:7777", FRIEND).json()["title"] == "Annas Keller"
    assert ask(client, token, server_id=host.id).json()["title"] == "Annas Keller"
    assert ask(client, token, invite=host.invite()["code"]).json()["title"] == "Annas Keller"
    for addr, ip in [(f"{EVIL}:7777", EVIL), ("halluzinator.de:7777", "45.81.234.133")]:
        assert "title" not in ask(client, token, addr, ip).json()


def test_hosted_server_counts_nothing(client, on, anna, bert):
    """Ein dauerhafter Schlüssel ändert nichts daran: Münzen, Fortschritt und Rekorde nur von unseren Servern."""
    host = Hosted(client, anna)
    for path in ["results", "events", "records", "rounds", "votes", "ratings"]:
        assert error(client.post("/v1/server/" + path, json={
            "round_key": "r", "players": [], "event_key": "e", "key": "0" * 32, "address": "x", "max_rounds": 1, "minigame": "a", "up": 1,
            "down": 0, "options": [{"minigame": "a", "votes": 1}, {"minigame": "b", "votes": 0}]}, headers=host.headers)) == \
            (403, "not_official"), path


def test_nameless_neighbour_does_not_shadow(client, on, anna, bert):
    """Am selben Anschluss meldet sich noch ein namenloser Server mit demselben Port: Passwort und Kennung bleiben die des anderen."""
    host = Hosted(client, anna, access="password", password="kekse")
    Foreign(client, FRIEND, local=["192.168.1.9"])
    assert error(ask(client, bert["session_token"], "x:7777", FRIEND)) == (403, "server_password_needed")
    assert ask(client, bert["session_token"], "x:7777", FRIEND, password="kekse").json()["server_id"] == host.id


def test_own_servers_stay_as_they_are(client, on, register, tmp_path, monkeypatch, capsys):
    key = official_key(tmp_path, monkeypatch, capsys)
    token = register()["session_token"]
    got = ask(client, token, "halluzinator.de:7777", password="egal")
    assert got.json()["official"] is True and listed(client, token) == []
    answer = redeem(client, got.json()["ticket"], {"X-Server-Key": key}).json()
    assert answer["official_server"] is True and "owner" not in answer


# --- Melden und Ausblenden -------------------------------------------------------------------------

def test_report_and_hide(client, on, anna, bert, admin, tmp_path, monkeypatch, capsys):  # noqa: F811
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    direct = make_client(tmp_path, test_mode=False)
    host = Hosted(client, anna, title="Böser Name")
    token = bert["session_token"]
    assert host.call("POST", "/report", {"reason": "name", "note": "erst"}, token).status_code == 200
    assert host.call("POST", "/report", {"reason": "behaviour", "note": "[b]zweitens[/b]\n" + "x" * 900}, token).status_code == 200
    host.edit(title="Harmlos")
    view = direct.get("/admin/v1/servers", headers=admin).json()["servers"][0]
    assert view["owner"] == "Anna" and view["title"] == "Harmlos" and len(view["reports"]) == 1  # je Spieler die neueste
    note = view["reports"][0]
    assert note["reason"] == "behaviour" and note["title"] == "Böser Name" and note["note"].startswith("(b)zweitens(/b) x") and len(note["note"]) <= 200
    assert len(listed(client, token)) == 1  # Melden allein blendet nichts aus
    assert direct.post(f"/admin/v1/servers/{host.id}/hide", headers=admin).json()["hidden"] is True
    assert listed(client, token) == [] == listed(client, anna)
    host.edit(title="Neuer Anlauf")
    assert listed(client, token) == [] and client.get("/v1/servers/mine", headers=auth(anna)).json()["servers"][0]["hidden"] is True
    assert error(host.call("DELETE", "")) == (409, "server_hidden")  # sonst legte er ihn gleich neu an
    cli.main(["serverliste"])
    out = capsys.readouterr().out
    assert "ausgeblendet" in out and "zweitens" in out and "Böser Name" in out
    cli.main(["server-einblenden", host.id])
    assert len(listed(client, token)) == 1
    direct.post(f"/admin/v1/servers/{host.id}/reports-clear", headers=admin)
    assert direct.get("/admin/v1/servers", headers=admin).json()["servers"][0]["reports"] == []
    assert direct.post("/admin/v1/servers/gibtsnicht/hide", headers=admin).status_code == 404


def test_report_limits(client, on, anna, bert, register, tmp_path):
    host = Hosted(client, anna)
    assert error(host.call("POST", "/report", {"reason": "name"}, anna)) == (409, "own_server")
    assert host.call("POST", "/report", {"reason": "quatsch"}, bert["session_token"]).status_code == 422
    conn = sqlite3.connect(tmp_path / "konten.db", isolation_level=None)
    for i in range(hosting.REPORTS_PER_DAY):
        sid = conn.execute("INSERT INTO servers (name, key_hash, addresses, official, created_at) VALUES (?, ?, '[]', 0, 0)", (f"n{i}", f"k{i}")).lastrowid
        conn.execute("INSERT INTO hosted (server_id, owner_id, title, access, created_at) VALUES (?, 1, 'Nr', 'public', 0)", (sid,))
        conn.execute("INSERT INTO server_reports SELECT ?, id, 'name', '', 'Nr', ? FROM accounts WHERE display_name = 'Bert'", (sid, db.now()))
    conn.close()
    assert error(host.call("POST", "/report", {"reason": "name"}, bert["session_token"])) == (429, "report_limit")
    assert host.call("POST", "/report", {"reason": "name"}, register(name="Carl")["session_token"]).status_code == 200


def test_entfernen_by_admin(client, on, anna, tmp_path, monkeypatch, capsys):
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    host = Hosted(client, anna)
    cli.main(["server-liste"])
    name = next(line.split()[0] for line in capsys.readouterr().out.splitlines() if host.id in line)
    cli.main(["server-entfernen", name])
    assert "Entfernt." in capsys.readouterr().out and error(host.announce()) == (403, "bad_server_key")


# --- Einstellungsdatei des Serverpakets ---------------------------------------------------------------

def put_settings(client, key, **body):
    return client.put("/v1/server/settings", json=body, headers={"X-Server-Key": key})


def test_server_sets_its_own_settings(client, on, anna, bert, tmp_path):
    host, token = Hosted(client, anna), bert["session_token"]
    other = Hosted(client, anna, ip=EVIL)
    assert admitted(ask(client, token, server_id=host.id))
    assert put_settings(client, host.key, title="Neuer [b]Name", access="password", password="kekse").status_code == 200
    assert error(ask(client, token, server_id=host.id)) == (403, "server_password_needed")
    assert admitted(ask(client, token, server_id=host.id, password="kekse"))
    assert admitted(ask(client, token, server_id=other.id))  # der andere Server bleibt, wie er war
    assert "kekse" not in str(dump(tmp_path))
    shown = {s["server_id"]: s["title"] for s in listed(client, token)}
    assert shown == {host.id: "Neuer (b)Name", other.id: "Annas Keller"}
    assert put_settings(client, host.key, access="invite").status_code == 200  # was fehlt, bleibt
    assert error(ask(client, token, server_id=host.id)) == (403, "invite_required")
    assert client.get("/v1/servers/mine", headers=auth(anna)).json()["servers"][0]["title"] == "Neuer (b)Name"


def test_same_password_keeps_open_tickets(client, on, anna, bert):
    """Neustart mit derselben Datei wirft niemanden aus dem Beitritt; ein anderes Passwort schon."""
    host, token = Hosted(client, anna, access="password", password="kekse"), bert["session_token"]
    ticket = ask(client, token, server_id=host.id, password="kekse").json()["ticket"]
    assert put_settings(client, host.key, access="password", password="kekse").status_code == 200
    assert redeem(client, ticket, host.headers).status_code == 200
    ticket = ask(client, token, server_id=host.id, password="kekse").json()["ticket"]
    assert put_settings(client, host.key, access="password", password="kuchen").status_code == 200
    assert error(redeem(client, ticket, host.headers)) == (403, "bad_ticket")


def test_settings_need_a_valid_key_and_values(client, on, anna, bert):
    host = Hosted(client, anna)
    for key in ["mongo-server-" + "x" * 43, "z" * 40, ""]:
        assert error(put_settings(client, key, title="Geklaut")) == (403, "bad_server_key")
    assert client.put("/v1/server/settings", json={"title": "Geklaut"}).status_code == 403
    assert error(put_settings(client, host.key, title="?")) == (422, "bad_title")
    assert error(put_settings(client, host.key, access="password")) == (422, "bad_password")
    assert error(put_settings(client, host.key, access="password", password="abc")) == (422, "bad_password")
    assert put_settings(client, host.key, access="friends").status_code == 422
    assert listed(client, bert["session_token"])[0]["title"] == "Annas Keller"
    host.call("DELETE", "/key")
    assert error(put_settings(client, host.key, title="Zu spät")) == (403, "bad_server_key")


def test_max_players_is_shown(client, on, anna, bert):
    host = Hosted(client, anna)
    for told, shown in [(None, 12), (6, 6), (0, 2), (900, 12)]:
        host.announce(**({} if told is None else {"max_players": told}))
        assert listed(client, bert["session_token"])[0]["max_players"] == shown


def test_settings_change_only_the_own_four_values(client, on, anna, bert, tmp_path):
    """Der Schlüssel setzt Name, Zugang, Passwort und Gäste seines Servers, sonst nichts, auch nicht mit weiteren Feldern."""
    host, other = Hosted(client, anna), Hosted(client, bert["session_token"], ip=EVIL)
    before = dump(tmp_path, "audit", "hosted")
    rows = {r["server_id"]: r for r in hosted_rows(tmp_path)}
    assert put_settings(client, host.key, title="Neuer Name", access="public", guests=True, server_id=other.id, owner_id=2, hidden_at=1,
                        max_players=3, players=9, server_key="mongo-server-" + "y" * 43, official=True).status_code == 200
    assert dump(tmp_path, "audit", "hosted") == before
    changed = [(r["public_id"], k) for r in hosted_rows(tmp_path) for k in r if r[k] != rows[r["server_id"]][k]]
    assert sorted(changed) == [(host.id, "guests"), (host.id, "title")]


def hosted_rows(tmp_path):
    conn = db.connect(tmp_path / "konten.db")
    rows = [dict(r) for r in conn.execute("SELECT h.*, s.public_id FROM hosted h JOIN servers s ON s.id = h.server_id")]
    conn.close()
    return rows


def test_settings_of_blocked_servers_and_limit(client, on, anna, bert, tmp_path):
    host, token = Hosted(client, anna), bert["session_token"]
    conn = db.connect(tmp_path / "konten.db")
    hosting.hide(conn, host.id, True, "test")
    assert put_settings(client, host.key, title="Anderer Name").status_code == 200
    assert listed(client, token) == []                           # ausgeblendet bleibt ausgeblendet
    hosting.hide(conn, host.id, False, "test")
    codes = [put_settings(client, host.key, title=f"Name {i:03}").status_code for i in range(throttle.LIMITS["edit"] + 5)]
    assert codes[0] == 200 and codes[-1] == 429
    conn.execute("UPDATE accounts SET status = 'banned' WHERE id = (SELECT owner_id FROM hosted)")
    conn.commit()
    conn.close()
    assert error(put_settings(client, host.key, title="Gesperrt")) == (403, "bad_server_key")
    assert put_settings(client, "", title="x" * 201).status_code == 422 and "xxx" not in put_settings(client, "", title="x" * 201).text


def test_migration_018_with_existing_servers(tmp_path, monkeypatch, clock):
    """Datenbank vom Stand davor, mit einem Server: bekommt zwölf Plätze, und der ältere Dienst kann weiter anlegen."""
    old = tmp_path / "alt"
    old.mkdir()
    for f in db.MIGRATIONS.glob("*.sql"):
        if int(f.name[:3]) < 18:
            (old / f.name).write_text(f.read_text(encoding="utf-8"), encoding="utf-8")
    path, now = tmp_path / "bestand.db", db.MIGRATIONS
    monkeypatch.setattr(db, "MIGRATIONS", old)
    assert db.migrate(path) == 17
    insert = "INSERT INTO hosted (server_id, owner_id, title, access, pw_hash, guests, created_at) VALUES (?, 1, 'Alter Keller', 'password', 'h', 0, 5)"
    conn = sqlite3.connect(path)
    conn.execute("INSERT INTO accounts (id, number, display_name, created_at, status) VALUES (1, '1111222233334444', 'Anna', 0, 'active')")
    for i in (7, 8):
        conn.execute("INSERT INTO servers (id, name, key_hash, addresses, official, created_at) VALUES (?, ?, ?, '[]', 0, 0)", (i, f"s{i}", f"k{i}"))
    conn.execute(insert, (7,))
    conn.commit()
    monkeypatch.setattr(db, "MIGRATIONS", now)
    assert db.migrate(path) >= 18 and db.migrate(path) >= 18
    conn.execute(insert, (8,))
    assert conn.execute("SELECT title, access, pw_hash, max_players FROM hosted").fetchall() == [("Alter Keller", "password", "h", 12)] * 2
    conn.close()

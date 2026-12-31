"""Beitritt über die Server-ID (servers.py): Ein Ticket gilt für genau einen Server, und fremde Server zählen zentral nie."""
import sqlite3

import pytest
from conftest import auth, make_client
from fastapi.testclient import TestClient
from test_joining import INSTANCE_A, INSTANCE_B, official_key
from test_progress import round_body

from mongo_konten import admin, config, db, servers

EVIL, FRIEND, HOME = "198.51.100.1", "198.51.100.2", "203.0.113.9"


@pytest.fixture
def client(tmp_path, clock):
    """Verbindung wie hinter Caddy: X-Forwarded-For gilt."""
    return TestClient(make_client(tmp_path, test_mode=False).app, client=("127.0.0.1", 50000))


class Foreign:
    def __init__(self, client, ip, port=7777, local=(), key=None):
        self.client, self.ip, self.port, self.local = client, ip, port, list(local)
        self.headers = {"X-Server-Key": key or f"schluessel-{ip}-{port}-{len(self.local)}".ljust(40, "x")}
        self.id = self.announce().json()["server_id"]

    def announce(self):
        r = self.client.post("/v1/server/announce", json={"port": self.port, "local": self.local},
                             headers={**self.headers, "X-Forwarded-For": self.ip})
        assert r.status_code == 200, r.text
        assert r.json()["official"] is False
        return r


def ask(client, token, server="", ip="", me=HOME, instance=INSTANCE_A, **more):
    body = {"instance": instance, "server": server, "ip": ip, **more}
    return client.post("/v1/join-ticket", json=body, headers={**auth(token), "X-Forwarded-For": me})


def redeem(client, t, headers=None, **more):
    return client.post("/v1/tickets/redeem", json={"ticket": t, **more}, headers=headers or {})


def error(r):
    return r.status_code, r.json()["error"]


def dump(tmp_path, *without):
    conn = sqlite3.connect(tmp_path / "konten.db")
    tables = [r[0] for r in conn.execute("SELECT name FROM sqlite_master WHERE type = 'table'") if r[0] not in without]
    rows = {t: conn.execute(f"SELECT * FROM {t}").fetchall() for t in tables}
    conn.close()
    return rows


def test_foreign_server_cannot_forward_ticket(client, register, tmp_path, monkeypatch, capsys):
    """Ein böser Server bekommt ein Ticket und versucht, woanders als dieser Spieler aufzutreten."""
    official = {"X-Server-Key": official_key(tmp_path, monkeypatch, capsys)}
    evil, friend = Foreign(client, EVIL), Foreign(client, FRIEND)
    got = ask(client, register()["session_token"], f"{EVIL}:7777", EVIL).json()
    assert got["server_id"] == evil.id != friend.id and got["official"] is False
    for other in [friend.headers, official, {}]:  # {} = Server ohne Kennung
        assert error(redeem(client, got["ticket"], other)) == (403, "wrong_server")
    assert redeem(client, got["ticket"], evil.headers).json()["official_server"] is False
    assert error(redeem(client, got["ticket"], evil.headers)) == (403, "bad_ticket")  # nur einmal


def test_ticket_for_our_server_is_useless_elsewhere(client, register, tmp_path, monkeypatch, capsys):
    """Auch ein mitgelesenes Ticket: Die Spielverbindung ist nicht verschlüsselt."""
    official = {"X-Server-Key": official_key(tmp_path, monkeypatch, capsys)}
    evil = Foreign(client, EVIL)
    got = ask(client, register()["session_token"], "Halluzinator.de:7777", "45.81.234.133").json()
    assert got["official"] is True
    for other in [evil.headers, {}]:
        assert error(redeem(client, got["ticket"], other)) == (403, "wrong_server")
    assert redeem(client, got["ticket"], official).json()["official_server"] is True


def test_server_learns_no_secrets(client, register):
    host = Foreign(client, FRIEND)
    me = register(username="geheimername")
    got = redeem(client, ask(client, me["session_token"], ip=FRIEND, server="x.example:7777").json()["ticket"], host.headers)
    assert set(got.json()) == {"account_number", "player_id", "display_name", "official_server", "equipped", "unlocked"}
    for secret in [me["session_token"], me["recovery_code"], me["username"]]:
        assert secret not in got.text


def test_join_by_server_id(client, register, clock, tmp_path, monkeypatch, capsys):
    """Der Dienst nennt die Adresse."""
    host = Foreign(client, FRIEND, port=7801)
    official_key(tmp_path, monkeypatch, capsys)
    token = register()["session_token"]
    got = ask(client, token, server_id=host.id).json()
    assert (got["address"], got["port"], got["official"]) == (FRIEND, 7801, False)
    assert redeem(client, got["ticket"], host.headers).status_code == 200
    ours = ask(client, token, "halluzinator.de:7777").json()
    got = ask(client, token, server_id=ours["server_id"]).json()
    assert (got["address"], got["port"], got["official"]) == ("halluzinator.de", 7777, True)
    assert error(ask(client, token, server_id="gibtsnicht")) == (404, "unknown_server")
    clock.advance(servers.FOREIGN_GONE)
    assert error(ask(client, token, server_id=host.id)) == (404, "unknown_server")


def test_unknown_server_gets_no_ticket(client, register):
    token = register()["session_token"]
    assert error(ask(client, token, "fremd.example:7777", EVIL)) == (404, "unknown_server")
    assert error(ask(client, token, "fremd.example:7777")) == (404, "unknown_server")  # Name nicht auflösbar
    assert error(ask(client, token)) == (404, "unknown_server")
    Foreign(client, EVIL, port=7778)
    assert error(ask(client, token, f"{EVIL}:7777", EVIL)) == (404, "unknown_server")


def test_nobody_can_claim_an_address(client, register, tmp_path, monkeypatch, capsys):
    """Ein Server sagt nur Port und Adressen im eigenen Netz. Fremde öffentliche Adressen zählen nicht."""
    official_key(tmp_path, monkeypatch, capsys)
    evil = Foreign(client, EVIL, local=[FRIEND, "45.81.234.133", "192.168.1.5", "2001:4860::1", "unsinn", "fe80::1%eth0"])
    token = register()["session_token"]
    assert error(ask(client, token, f"{FRIEND}:7777", FRIEND)) == (404, "unknown_server")
    assert error(ask(client, token, "[2001:4860::1]:7777", "2001:4860::1")) == (404, "unknown_server")
    assert ask(client, token, "45.81.234.133:7777", "45.81.234.133").json()["official"] is True
    # 192.168.1.5 gibt es in jedem Heimnetz: Es gilt nur am selben Anschluss
    assert error(ask(client, token, "192.168.1.5:7777", "192.168.1.5")) == (404, "unknown_server")
    assert ask(client, token, "192.168.1.5:7777", "192.168.1.5", me=EVIL).json()["server_id"] == evil.id


def test_home_network(client, register):
    pc = Foreign(client, HOME, local=["192.168.1.5", "127.0.0.1"])
    token = register()["session_token"]
    for ip in ["192.168.1.5", "127.0.0.1", "::1", HOME]:
        assert ask(client, token, "rechner:7777", ip).json()["server_id"] == pc.id, ip
    # Zweiter Rechner am selben Anschluss, gleicher Port: im Heimnetz eindeutig, von außen nicht
    laptop = Foreign(client, HOME, local=["192.168.1.6"])
    assert ask(client, token, "laptop:7777", "192.168.1.6").json()["server_id"] == laptop.id
    assert ask(client, token, "rechner:7777", "192.168.1.5").json()["server_id"] == pc.id
    assert error(ask(client, token, "zuhause.example:7777", HOME, me=FRIEND)) == (404, "unknown_server")


def test_ipv6(client, register):
    """Am selben Anschluss hat jedes Gerät eine eigene Adresse, das /64 ist gleich."""
    pc = Foreign(client, "2001:db9:1:2::10", local=["2001:db9:1:2::11", "fd00::5"])
    token = register()["session_token"]
    for ip, me in [("2001:db9:1:2::10", HOME), ("2001:db9:1:2::11", HOME), ("2001:DB9:1:2:0:0:0:11", HOME), ("fd00::5", "2001:db9:1:2::99")]:
        assert ask(client, token, "x:7777", ip, me=me).json()["server_id"] == pc.id, ip
    assert error(ask(client, token, "x:7777", "fd00::5", me="2001:db9:1:3::99")) == (404, "unknown_server")


def test_restart_and_moving(client, register):
    old = Foreign(client, FRIEND, key="a" * 40)
    new = Foreign(client, FRIEND, key="b" * 40)  # neuer Schlüssel, gleicher Rechner: ersetzt den alten Eintrag
    token = register()["session_token"]
    got = ask(client, token, f"{FRIEND}:7777", FRIEND).json()
    assert got["server_id"] == new.id != old.id
    assert error(redeem(client, got["ticket"], old.headers)) == (403, "bad_server_key")
    new.ip = HOME  # neue Adresse vom Anbieter: Kennung bleibt
    assert new.announce().json()["server_id"] == new.id
    assert error(ask(client, token, f"{FRIEND}:7777", FRIEND)) == (404, "unknown_server")


def test_announcing_is_limited(client, clock):
    for i in range(servers.MAX_FOREIGN_PER_NET):
        Foreign(client, EVIL, port=8000 + i)
    body = {"port": 9000}
    again = {"X-Server-Key": "z" * 40, "X-Forwarded-For": EVIL}
    assert error(client.post("/v1/server/announce", json=body, headers=again)) == (503, "busy")
    Foreign(client, FRIEND)
    clock.advance(servers.FOREIGN_KEEP + 1)
    assert client.post("/v1/server/announce", json=body, headers=again).status_code == 200
    for key in ["", "kurz"]:
        assert client.post("/v1/server/announce", json=body, headers={"X-Server-Key": key}).status_code == 422
    assert client.post("/v1/server/announce", json={"port": 0}, headers=again).status_code == 422


def test_foreign_server_counts_nothing(client, register, tmp_path, monkeypatch, capsys):
    """Alles, womit ein Server zentral etwas ändern könnte, einmal als fremder Server: Die Datenbank bleibt Zeile für Zeile
    gleich. Danach dasselbe als eigener: Dann ändert sie sich."""
    official = {"X-Server-Key": official_key(tmp_path, monkeypatch, capsys)}
    me = register(name="Anna")
    pid = me["player_id"]
    evil = Foreign(client, EVIL)
    assert redeem(client, ask(client, me["session_token"], ip=EVIL, server="x:7777").json()["ticket"], evil.headers).status_code == 200
    calls = [
        ("results", round_body("r1", (pid, 1, 10))),
        ("results", {"round_key": "m1", "kind": "match", "players": [{"player_id": pid, "total": 50}]}),
        ("events", {"event_key": "e1", "player_id": pid, "key": "tung_hits"}),
        ("records", {"key": "kart", "fastest": True, "record": [{"players": [{"player_id": pid}], "value": 1.0}],
                     "board": [{"player_id": pid, "value": 1.0}]}),
        ("rounds", {"address": "boese.example", "max_rounds": 9}),
        ("votes", {"key": "0" * 32, "options": [{"minigame": "a", "votes": 1, "won": True}, {"minigame": "b", "votes": 0}]}),
        ("ratings", {"key": "1" * 32, "minigame": "a", "up": 1, "down": 0}),
    ]
    paths = {r.path.removeprefix("/v1/server/") for r in _routes(client) if r.path.startswith("/v1/server/") and r.methods & {"POST", "PUT"}}
    # announce, ban und settings (nur bei sich selbst, test_hosting.py) ändern zentral nichts
    assert paths - {"announce", "ban", "settings"} == {c[0] for c in calls}, "neuer Endpunkt für Server: hier aufnehmen"
    before = dump(tmp_path)
    for path, body in calls:
        for headers in [evil.headers, {}, {"X-Server-Key": "geraten"}]:
            assert error(client.post("/v1/server/" + path, json=body, headers=headers)) == (403, "not_official"), path
    assert dump(tmp_path) == before
    for path, body in calls:
        before = dump(tmp_path, "servers")
        assert client.post("/v1/server/" + path, json=body, headers=official).status_code == 200, path
        assert dump(tmp_path, "servers") != before, path


def _routes(client):
    from mongo_konten import api, hosting_api
    return [*api.router.routes, *hosting_api.router.routes]


def test_announcing_never_makes_official(client, register, tmp_path, monkeypatch, capsys):
    key = official_key(tmp_path, monkeypatch, capsys)
    before = dump(tmp_path)
    r = client.post("/v1/server/announce", json={"port": 1}, headers={"X-Server-Key": key, "X-Forwarded-For": EVIL})
    assert r.json()["official"] is True and dump(tmp_path) == before  # eigener Server: Eintrag bleibt, wie der Admin ihn anlegte
    client.post("/v1/server/announce", json={"port": 1, "official": True, "name": "vps", "addresses": ["halluzinator.de:7777"]},
                headers={"X-Server-Key": "q" * 40, "X-Forwarded-For": EVIL})
    assert ask(client, register()["session_token"], ip=EVIL, server="x:1").json()["official"] is False


def test_old_games(client, register, tmp_path, monkeypatch, capsys, clock):
    """Spiele vor der Server-ID schicken nur die Adresse. Bei unseren Servern gilt das Ticket trotzdem nur dort, bei Servern
    ohne Kennung wie früher; ein angemeldeter Server nimmt so ein Ticket nie."""
    official = {"X-Server-Key": official_key(tmp_path, monkeypatch, capsys)}
    friend = Foreign(client, FRIEND)
    token = register()["session_token"]

    def old(server):
        return client.post("/v1/join-ticket", json={"server": server, "instance": INSTANCE_A}, headers=auth(token))
    t = old("halluzinator.de:7777").json()["ticket"]
    assert error(redeem(client, t)) == (403, "wrong_server")
    assert redeem(client, t, official).status_code == 200
    t = old("alter-host.example:7777").json()["ticket"]
    for headers in [friend.headers, official]:
        assert error(redeem(client, t, headers)) == (403, "wrong_server")
    assert redeem(client, t).status_code == 200


def test_end_of_old_tickets(tmp_path, clock, monkeypatch):
    monkeypatch.setenv("MONGO_KONTEN_ALTE_TICKETS_BIS", "2027-03-01")
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    settings = config.load()
    assert settings.open_tickets(settings.open_tickets_until - 1) and not settings.open_tickets(settings.open_tickets_until)
    from mongo_konten.app import create_app
    client = TestClient(create_app(settings))
    token = client.post("/v1/register", json={"username": "josh", "display_name": "Josh", "password": "geheim123"}).json()["session_token"]
    body = {"server": "x.example:7777", "instance": INSTANCE_A}
    assert client.post("/v1/join-ticket", json=body, headers=auth(token)).status_code == 200
    clock.t = settings.open_tickets_until
    assert error(client.post("/v1/join-ticket", json=body, headers=auth(token))) == (404, "unknown_server")


def test_one_connection_per_account(client, register):
    host = Foreign(client, FRIEND)
    token = register()["session_token"]
    redeem(client, ask(client, token, server_id=host.id).json()["ticket"], host.headers)
    assert error(ask(client, token, server_id=host.id, instance=INSTANCE_B)) == (409, "already_playing")


def test_new_key_for_the_same_address(client, register, tmp_path, monkeypatch, capsys):
    """Schlüsselwechsel: Der neueste Eintrag gilt, server-neu sagt es dazu."""
    official_key(tmp_path, monkeypatch, capsys)
    admin.main(["server-neu", "vps2", "Halluzinator.de"])
    out = capsys.readouterr().out
    assert "Achtung: halluzinator.de:7777" in out
    t = ask(client, register()["session_token"], "halluzinator.de:7777").json()["ticket"]
    assert redeem(client, t, {"X-Server-Key": out.strip().splitlines()[-1]}).status_code == 200


def test_server_list_and_portal(client, tmp_path, monkeypatch, capsys):
    official_key(tmp_path, monkeypatch, capsys)
    host = Foreign(client, EVIL)
    admin.main(["server-liste"])
    ours, foreign = capsys.readouterr().out.strip().splitlines()
    assert "eigener" in ours and "fremd" in foreign and host.id in foreign and f"{EVIL}:7777" in foreign


def test_older_service_adds_a_server(client, tmp_path):
    """Nach einem Schritt zurück legt der ältere Dienst Server ohne Kennung an: Die Datenbank ergänzt sie."""
    conn = db.connect(tmp_path / "konten.db")
    conn.execute("INSERT INTO servers (name, key_hash, addresses, created_at) VALUES ('alt', 'x', '[\"a:1\"]', 1)")
    row = conn.execute("SELECT * FROM servers").fetchone()
    conn.close()
    assert len(row["public_id"]) == 16 and row["official"] == 1

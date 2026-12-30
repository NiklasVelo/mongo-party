"""Private Runden: bestellen, starten, beitreten, beenden (rounds.py). Der Verwalter ist hier nur nachgestellt."""
import re

import pytest
from conftest import auth, make_client
from test_joining import INSTANCE_A, INSTANCE_B, official_key, ticket

from mongo_konten import admin, codes, config, db, limits, rounds


class Host:
    """Verwalter, der alles sofort tut, was der Dienst sagt."""

    def __init__(self, client, key, max_rounds=3, address="spiel.example"):
        self.client, self.key, self.max_rounds, self.address = client, key, max_rounds, address
        self.live: dict[str, dict] = {}

    def sync(self, *extra):
        r = self.client.post("/v1/server/rounds", headers={"X-Server-Key": self.key}, json={
            "address": self.address, "max_rounds": self.max_rounds, "rounds": [*self.live.values(), *extra]})
        assert r.status_code == 200, r.text
        return r.json()

    def work(self):
        """Bestellungen abholen und als offen melden."""
        for round_id in self.sync()["start"]:
            self.live[round_id] = {"id": round_id, "state": "open", "port": 7801 + len(self.live), "players": 0}
        return self.sync()


@pytest.fixture
def host(client, tmp_path, monkeypatch, capsys):
    h = Host(client, official_key(tmp_path, monkeypatch, capsys))
    h.sync()
    return h


def create(client, token):
    return client.post("/v1/rounds", headers=auth(token))


def join(client, token, code, instance=INSTANCE_A, **headers):
    return client.post("/v1/rounds/join", json={"code": code, "instance": instance}, headers=auth(token) | headers)


def redeem(client, t, key="", round_id=""):
    return client.post("/v1/tickets/redeem", json={"ticket": t, "round": round_id}, headers={"X-Server-Key": key} if key else {})


def error(r):
    return r.status_code, r.json()["error"]


def test_create_and_join(client, register, host):
    anna, bert = register(name="Anna")["session_token"], register(name="Bert")["session_token"]
    r = create(client, anna)
    code = r.json()["code"]
    assert r.status_code == 200 and re.fullmatch(f"[{codes.ALPHABET}]{{4}}-[{codes.ALPHABET}]{{4}}", code)
    assert join(client, anna, code).json() == {"state": "starting", "code": code}
    host.work()
    got = join(client, bert, " " + code.lower().replace("-", " ")).json()  # Schreibweise egal
    assert (got["state"], got["address"], got["port"]) == ("open", "spiel.example", 7801)
    round_id = next(iter(host.live))
    answer = redeem(client, got["ticket"], host.key, round_id)
    assert answer.status_code == 200 and answer.json()["display_name"] == "Bert" and answer.json()["official_server"]
    assert error(redeem(client, got["ticket"], host.key, round_id)) == (403, "bad_ticket")  # nur einmal
    assert round_id not in got.values() and client.get("/v1/rounds", headers=auth(anna)).json()["code"] == code


def test_ticket_only_for_its_round(client, register, host):
    """Weder eine andere Runde noch der öffentliche Server noch ein fremder Host kann es einlösen, und mit einem
    gewöhnlichen Ticket kommt niemand ohne Code in eine Runde."""
    token = register()["session_token"]
    codes = [create(client, token).json()["code"] for _ in range(2)]
    host.work()
    ids = {r["port"]: r["id"] for r in host.live.values()}
    got = join(client, token, codes[0]).json()
    other = next(i for port, i in ids.items() if port != got["port"])
    for key, round_id in [(host.key, other), (host.key, ""), ("", ""), ("", ids[got["port"]]), (host.key, "erfunden")]:
        assert error(redeem(client, got["ticket"], key, round_id)) == (403, "wrong_server"), (key, round_id)
    for address in ["halluzinator.de:7777", f"spiel.example:{got['port']}"]:
        plain = ticket(client, token, server=address).json()["ticket"]
        assert error(redeem(client, plain, host.key, ids[got["port"]])) == (403, "wrong_server")
    assert redeem(client, got["ticket"], host.key, ids[got["port"]]).status_code == 200


def test_without_manager(client, register):
    """Kein Verwalter eingeschaltet: Das Menü blendet private Runden aus, der öffentliche Server bleibt, wie er war."""
    token = register()["session_token"]
    assert client.get("/v1/rounds", headers=auth(token)).json() == {"available": False, "free": 0, "code": ""}
    assert error(create(client, token)) == (503, "rounds_offline")


def test_manager_gone(client, register, host, clock):
    token = register()["session_token"]
    code = create(client, token).json()["code"]
    host.work()
    clock.advance(rounds.HOST_GONE)
    assert not client.get("/v1/rounds", headers=auth(token)).json()["available"]
    assert error(join(client, token, code)) == (503, "rounds_offline")
    host.sync()  # nur die Verbindung zum Dienst war weg: Die Runde läuft weiter
    assert join(client, token, code).json()["state"] == "open"


def test_manager_restarted(client, register, host):
    """Nach einem Neustart kennt er keine Runde mehr: Sie gilt als beendet, eine wartende Bestellung nicht."""
    token = register()["session_token"]
    old = create(client, token).json()["code"]
    host.work()
    waiting = create(client, token).json()["code"]
    host.live.clear()
    assert len(host.sync()["start"]) == 1
    assert error(join(client, token, old)) == (410, "round_ended")
    host.work()
    assert join(client, token, waiting).json()["state"] == "open"


def test_order_repeated_until_reported(client, register, host):
    """Geht eine Antwort verloren, kommt die Bestellung noch einmal; danach nicht mehr."""
    create(client, register()["session_token"])
    first, second = host.sync()["start"], host.sync()["start"]
    assert len(first) == 1 and first == second
    assert host.sync({"id": first[0], "state": "starting"}) == {"start": [], "stop": []}


def test_failed_start(client, register, host):
    token = register()["session_token"]
    code = create(client, token).json()["code"]
    host.sync({"id": host.sync()["start"][0], "state": "ended", "reason": "failed"})
    assert error(join(client, token, code)) == (410, "round_failed")


def test_order_times_out(client, register, host, clock):
    token = register()["session_token"]
    code = create(client, token).json()["code"]
    round_id = host.sync()["start"][0]
    clock.advance(rounds.START_SECONDS + 1)
    assert host.sync() == {"start": [], "stop": []}
    assert error(join(client, token, code)) == (410, "round_failed")
    assert host.sync({"id": round_id, "state": "open", "port": 7801})["stop"] == [round_id]  # doch noch gestartet: weg damit


def test_ended_then_forgotten(client, register, host, clock):
    token = register()["session_token"]
    code = create(client, token).json()["code"]
    host.work()
    round_id, _ = host.live.popitem()
    host.sync({"id": round_id, "state": "ended", "reason": "empty"})
    assert error(join(client, token, code)) == (410, "round_ended")
    clock.advance(rounds.KEEP_ENDED + 1)
    host.sync()
    create(client, token)
    assert error(join(client, token, code)) == (404, "round_unknown")


def test_full_round(client, register, host):
    anna, bert = register(name="Anna")["session_token"], register(name="Bert")["session_token"]
    code = create(client, anna).json()["code"]
    host.work()
    (round_id, state), = host.live.items()
    redeem(client, join(client, anna, code).json()["ticket"], host.key, round_id)
    state["players"] = rounds.MAX_PLAYERS
    host.sync()
    r = join(client, bert, code)
    assert error(r) == (409, "round_full") and r.json()["message_args"] == [12]
    assert join(client, anna, code).status_code == 200  # wer schon drin war, darf nach einem Absturz zurück


def test_same_limit_as_the_game():
    source = (config.REPO_ROOT / "core/network_manager.gd").read_text()
    assert f"const MAX_PLAYERS := {rounds.MAX_PLAYERS}\n" in source


def test_capacity(client, register, host):
    host.max_rounds = 1
    host.sync()
    anna, bert = register(name="Anna")["session_token"], register(name="Bert")["session_token"]
    assert create(client, anna).status_code == 200
    assert error(create(client, bert)) == (409, "rounds_full")
    host.max_rounds = 0  # abgeschaltet, ohne laufende Runden zu beenden
    host.sync()
    assert error(create(client, bert)) == (503, "rounds_offline")


def test_rounds_per_account(client, register, host, clock):
    host.max_rounds = 100
    host.sync()
    token = register()["session_token"]
    for i in range(rounds.MAX_PER_HOUR):
        assert create(client, token).status_code == 200
        if i % 2:
            assert error(create(client, token)) == (409, "too_many_rounds")
            host.work()
            ended = [{**r, "state": "ended"} for r in host.live.values()]
            host.live.clear()
            host.sync(*ended)
    assert error(create(client, token)) == (429, "rounds_slow_down")
    clock.advance(3601)
    host.sync()
    assert create(client, token).status_code == 200


def test_guessing_is_slowed_down(client, register, host, clock):
    token = register()["session_token"]
    code = create(client, token).json()["code"]
    host.work()
    for _ in range(limits.CODE_FREE_ACCOUNT - 1):
        assert error(join(client, token, "BBBB-BBBB")) == (404, "round_unknown")
        assert join(client, token, code).status_code == 200  # der eigene Code setzt die Bremse nicht zurück
    assert error(join(client, token, "BBBB-BBBB")) == (404, "round_unknown")
    for guess in ["BBBB-BBBC", code]:
        r = join(client, token, guess)
        assert error(r) == (429, "slow_down") and int(r.headers["Retry-After"]) > 0
    clock.advance(limits.CODE_FORGET + 1)
    host.sync()
    assert join(client, token, code).status_code == 200


def test_guessing_with_many_accounts(client, register, host, clock):
    tokens = [register(name=f"Spieler{i}")["session_token"] for i in range(6)]
    results = [join(client, tokens[i % 6], "BBBB-BBBB").status_code for i in range(40)]
    assert results == [404] * limits.CODE_FREE_IP + [429] * (40 - limits.CODE_FREE_IP)


def test_nonsense_codes(client, register, host):
    token = register()["session_token"]
    for code in ["", "-", "BBBB", "BBBB-BBBBB", "ÄÖÜß-1111", "'; DROP TABLE rounds"]:
        assert error(join(client, token, code)) in [(404, "round_unknown"), (429, "slow_down")]


def test_codes():
    made = {codes.new(rounds.CODE_LENGTH) for _ in range(2000)}
    assert len(made) == 2000 and all(codes.normalize(codes.pretty(c), rounds.CODE_LENGTH) == c for c in made)
    assert not set(codes.ALPHABET) & set("AEIOU01258")
    assert codes.normalize("8bcd 5fg6", rounds.CODE_LENGTH) == "BBCDSFGG"
    assert len(codes.ALPHABET) ** rounds.CODE_LENGTH > 10 ** 11


def test_only_official_servers_manage(client, register):
    for key in ["", "geraten"]:
        r = client.post("/v1/server/rounds", json={"address": "x", "max_rounds": 5}, headers={"X-Server-Key": key})
        assert error(r) == (403, "not_official")


def test_needs_login_and_own_password(client, host, register, tmp_path, monkeypatch, capsys):
    for r in [client.get("/v1/rounds"), client.post("/v1/rounds"),
              client.post("/v1/rounds/join", json={"code": "x", "instance": INSTANCE_A})]:
        assert r.status_code == 401
    data = register()
    admin.main(["passwort-reset", data["player_id"]])
    temp = capsys.readouterr().out.split(": ")[1].split()[0]
    token = client.post("/v1/login", json={"username": data["username"], "password": temp}).json()["session_token"]
    assert error(create(client, token)) == error(join(client, token, "BBBB-BBBB")) == (403, "must_change_pw")


def test_one_connection_per_account(client, register, host):
    token = register()["session_token"]
    code = create(client, token).json()["code"]
    host.work()
    redeem(client, join(client, token, code).json()["ticket"], host.key, next(iter(host.live)))
    assert error(join(client, token, code, instance=INSTANCE_B)) == (409, "already_playing")


def test_rounds_survive_a_service_restart(client, register, host, tmp_path):
    token = register()["session_token"]
    code = create(client, token).json()["code"]
    host.work()
    host.client = make_client(tmp_path, test_mode=False)
    assert join(host.client, token, code).json()["state"] == "open"


def test_removing_the_server_removes_its_rounds(client, register, host, tmp_path):
    create(client, register()["session_token"])
    host.work()
    admin.main(["runden"])
    admin.main(["server-entfernen", "vps"])
    conn = db.connect(tmp_path / "konten.db")
    assert conn.execute("SELECT (SELECT COUNT(*) FROM rounds) + (SELECT COUNT(*) FROM round_hosts)").fetchone()[0] == 0
    conn.close()

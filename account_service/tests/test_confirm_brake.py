"""Gestohlene Sitzung: Passwort ändern, neuer Wiederherstellungscode und Konto löschen lassen sich nicht zum Durchprobieren des
Passworts benutzen, und der Besitzer kommt trotzdem immer an sein Konto."""
import pytest
from fastapi.testclient import TestClient

from conftest import auth, make_client
from mongo_konten import db, limits
from test_password_lock import NEW, PW, Gate, codes, login

WRONG = "falsch123"
FREE = limits.FAIL_FREE_ACCOUNT


def change(client, token, pw, new=NEW, **headers):
    return client.post("/v1/password", json={"old": pw, "new": new}, headers=auth(token) | headers)


def code(client, token, pw, **headers):
    return client.post("/v1/me/recovery-code", json={"password": pw}, headers=auth(token) | headers)


def delete(client, token, pw, **headers):
    return client.request("DELETE", "/v1/me", json={"password": pw}, headers=auth(token) | headers)


WAYS = [change, code, delete]


@pytest.fixture
def conn(client):
    c = db.connect(client.app.state.settings.db_path)
    yield c
    c.close()


@pytest.fixture
def caddy(client):
    """Derselbe Dienst, angesprochen wie über Caddy: Nur dann gilt X-Forwarded-For."""
    return TestClient(client.app, client=("127.0.0.1", 50000))


def fails(conn):
    return {r["key"].split(":")[0]: r["count"] for r in conn.execute("SELECT key, count FROM login_fail")}


@pytest.mark.parametrize("way", WAYS)
def test_brake_after_wrong_passwords(client, register, clock, way):
    token = register()["session_token"]
    for _ in range(FREE):
        r = way(client, token, WRONG)
        assert r.status_code == 403 and r.json()["error"] == "wrong_password"
    r = way(client, token, PW)  # auch das richtige muss jetzt warten, sonst verriete die Antwort es
    assert r.status_code == 429 and r.json()["error"] == "slow_down" and r.headers["Retry-After"] == str(limits.BASE_DELAY)
    clock.advance(limits.BASE_DELAY)
    assert way(client, token, WRONG).status_code == 403
    assert way(client, token, WRONG).headers["Retry-After"] == str(2 * limits.BASE_DELAY)
    clock.advance(2 * limits.BASE_DELAY)
    assert way(client, token, PW).status_code == 200


def test_all_ways_and_connections_count_together(caddy, register, conn):
    """Weder ein anderer Endpunkt noch ein anderer Anschluss gibt neue Versuche."""
    token = register()["session_token"]
    for i in range(FREE):
        assert WAYS[i % 3](caddy, token, WRONG, **{"X-Forwarded-For": f"10.0.0.{i}"}).status_code == 403
    assert conn.execute("SELECT COUNT(*) FROM login_fail WHERE key LIKE 'ip:10.0.0.%'").fetchone()[0] == FREE
    for i, way in enumerate(WAYS):
        assert way(caddy, token, PW, **{"X-Forwarded-For": f"10.0.1.{i}"}).status_code == 429


@pytest.mark.parametrize("way", WAYS)
def test_brake_holds_in_parallel(client, register, monkeypatch, way):
    token = register()["session_token"]
    gate = Gate(monkeypatch)
    answers = gate.together([lambda: way(client, token, WRONG)] * 24, waiting=FREE)
    assert gate.count == FREE and codes(answers).count(403) == FREE and set(codes(answers)) <= {403, 429, 503}


def test_waiting_time_is_capped(client, register, clock):
    """Höchstens 15 Minuten, egal wie viel vorher probiert wurde."""
    token = register()["session_token"]
    for _ in range(FREE + 20):
        assert change(client, token, WRONG).status_code == 403
        clock.advance(limits.MAX_DELAY)
    change(client, token, WRONG)
    assert int(change(client, token, PW).headers["Retry-After"]) == limits.MAX_DELAY
    clock.advance(limits.MAX_DELAY)
    assert change(client, token, PW).status_code == 200


def test_owner_gets_in_and_throws_the_thief_out(client, caddy, register):
    """Der Dieb hält seine Bremse dauernd am Anschlag. Der Besitzer meldet sich neu an und ändert das Passwort."""
    stolen = register()["session_token"]
    thief = {"X-Forwarded-For": "6.6.6.6"}
    for _ in range(FREE):
        change(caddy, stolen, WRONG, **thief)
    assert change(caddy, stolen, WRONG, **thief).status_code == 429
    mine = login(client).json()["session_token"]
    assert change(client, mine, PW).status_code == 200
    assert client.get("/v1/me", headers=auth(stolen)).status_code == 401
    assert client.get("/v1/me", headers=auth(mine)).status_code == 200


def test_fresh_session_after_logout(client, register, conn):
    """Abmelden und neu anmelden reicht auch, wenn SQLite der neuen Sitzung dieselbe Nummer gibt."""
    token = register()["session_token"]
    for _ in range(FREE):
        code(client, token, WRONG)
    before = conn.execute("SELECT id FROM sessions").fetchone()[0]
    client.post("/v1/logout", headers=auth(token))
    token = login(client).json()["session_token"]
    assert conn.execute("SELECT id FROM sessions").fetchone()[0] == before
    assert code(client, token, PW).status_code == 200


def test_thief_does_not_brake_login_or_other_accounts(client, register):
    stolen = register()["session_token"]
    other = register(name="Bert")["session_token"]
    for _ in range(FREE + 1):
        change(client, stolen, WRONG)
    assert login(client).status_code == 200
    assert code(client, other, PW).status_code == 200


def test_connection_brake_is_shared_with_login(client, register, monkeypatch):
    monkeypatch.setattr(limits, "FAIL_FREE_IP", 4)
    tokens = [register(name=n)["session_token"] for n in ("Josh", "Bert")]
    for token in tokens:
        for _ in range(2):
            assert change(client, token, WRONG).status_code == 403
    assert change(client, tokens[1], WRONG).status_code == 429 and login(client).status_code == 429


@pytest.mark.parametrize("way", WAYS)
def test_right_password_leaves_nothing(client, register, conn, way):
    token = register()["session_token"]
    way(client, token, WRONG)
    assert fails(conn) == {"session": 1, "ip": 1}
    assert way(client, token, PW).status_code == 200
    assert fails(conn) == {"ip": 1}  # der falsche zählt für den Anschluss weiter, wie beim Anmelden


def test_bad_new_password_costs_no_attempt(client, register, conn):
    token = register()["session_token"]
    for _ in range(FREE + 2):
        assert change(client, token, PW, new="kurz").json()["error"] == "bad_password"
    assert fails(conn) == {}


def test_account_without_password(client, register, conn):
    """Dort zählt die frische Anmeldung, es gibt nichts zu raten."""
    token = register()["session_token"]
    conn.execute("UPDATE accounts SET pw_hash = NULL")
    assert delete(client, token, "").status_code == 200 and fails(conn) == {}


def test_off_in_test_mode(tmp_path, clock):
    client = make_client(tmp_path, test_mode=True)
    token = client.post("/v1/register", json={"username": "Josh", "display_name": "Josh", "password": PW}).json()["session_token"]
    assert [code(client, token, WRONG).status_code for _ in range(FREE + 2)] == [403] * (FREE + 2)

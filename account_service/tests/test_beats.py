"""Herzschläge (beats.py): gesammelt geschrieben, aber für jedes Spiel wie einzeln."""
import logging
import sqlite3
from concurrent.futures import ThreadPoolExecutor

import pytest
from fastapi.testclient import TestClient

from conftest import auth
from mongo_konten import accounts, beats, db

SERVER = "halluzinator.de:7777"


@pytest.fixture
def conn(client):
    c = db.connect(client.app.state.settings.db_path)
    yield c
    c.close()


@pytest.fixture
def slow(monkeypatch):
    """Sammelt länger, damit wirklich mehrere in eine Transaktion kommen."""
    monkeypatch.setattr(beats, "GATHER", 0.3)


def beat(client, token, server=SERVER, instance="fenster-1", interval=3):
    return client.post("/v1/presence", json={"server": server, "instance": instance, "interval": interval}, headers=auth(token))


def together(*jobs):
    with ThreadPoolExecutor(len(jobs)) as pool:
        return [f.result() for f in [pool.submit(job) for job in jobs]]


def rows(conn):
    return {r["account_id"]: (r["instance"], r["server_addr"], r["gone_at"]) for r in conn.execute("SELECT * FROM presence")}


def count_transactions(monkeypatch):
    real, count = beats.Beats._write, []
    monkeypatch.setattr(beats.Beats, "_write", lambda self, batch: count.append(len(batch)) or real(self, batch))
    return count


def test_many_beats_share_a_transaction(client, register, conn, clock, monkeypatch, slow):
    tokens = [register(name=f"Spieler{i}")["session_token"] for i in range(8)]
    batches = count_transactions(monkeypatch)
    answers = together(*[lambda t=t, i=i: beat(client, t, instance=f"fenster-{i}") for i, t in enumerate(tokens)])
    assert [r.status_code for r in answers] == [200] * 8 and answers[0].json() == {"ok": True, "interval": 3}
    assert sum(batches) == 8 and len(batches) < 8
    assert rows(conn) == {i + 1: (f"fenster-{i}", SERVER, clock() + 9) for i in range(8)}


def test_bad_beats_do_not_disturb_the_others(client, register, conn, clock, slow):
    good, bad = register(name="Gut")["session_token"], register(name="Schlecht")["session_token"]
    banned, out = register(name="Gesperrt")["session_token"], register(name="Weg")["session_token"]
    conn.execute("UPDATE accounts SET status = 'banned' WHERE display_name = 'Gesperrt'")
    client.post("/v1/logout", headers=auth(out))
    answers = together(lambda: beat(client, "erfunden"), lambda: beat(client, bad, server="mit leerzeichen"), lambda: beat(client, good),
                       lambda: beat(client, banned), lambda: beat(client, out))
    assert [r.status_code for r in answers] == [401, 422, 200, 401, 401]
    assert [r.json().get("error") for r in answers] == ["not_logged_in", "bad_server", None, "not_logged_in", "not_logged_in"]
    assert list(rows(conn)) == [1]


def test_beat_needs_login(client):
    assert client.post("/v1/presence", json={"server": SERVER, "instance": "fenster-1"}).status_code == 401


def test_expired_session(client, register, clock):
    token = register()["session_token"]
    clock.advance(accounts.SESSION_SECONDS)
    assert beat(client, token).status_code == 401


def test_beat_extends_session(client, register, conn, clock):
    token = register()["session_token"]
    clock.advance(accounts.EXTEND_AFTER)
    beat(client, token)
    assert conn.execute("SELECT expires_at FROM sessions").fetchone()[0] == clock() + accounts.SESSION_SECONDS


def test_old_and_new_games_keep_their_own_deadline(client, register, conn, clock, slow):
    old, new = register(name="Alt")["session_token"], register(name="Neu")["session_token"]
    together(lambda: client.post("/v1/presence", json={"server": SERVER, "instance": "fenster-1"}, headers=auth(old)), lambda: beat(client, new))
    assert {i: r[2] - clock() for i, r in rows(conn).items()} == {1: 90, 2: 9}


def test_leaving_is_effective_with_the_answer(client, register, conn):
    token = register()["session_token"]
    for _ in range(3):
        beat(client, token)
        assert rows(conn)
        beat(client, token, server=None)
        assert not rows(conn)


def test_locked_database_recovers(client, register, conn, monkeypatch):
    """Hält jemand die Schreibsperre zu lange, scheitert nur dieser Herzschlag; der nächste geht wieder."""
    token = register()["session_token"]
    real = db.connect

    def impatient(path):
        c = real(path)
        c.execute("PRAGMA busy_timeout = 50")
        return c

    monkeypatch.setattr(db, "connect", impatient)
    conn.execute("BEGIN IMMEDIATE")
    with pytest.raises(sqlite3.OperationalError):
        beat(client, token)
    conn.execute("ROLLBACK")
    assert beat(client, token).status_code == 200 and rows(conn)


def test_access_log_without_good_beats(client):
    log = logging.getLogger("uvicorn.access")

    def shown(path, status):
        return bool(log.filter(logging.LogRecord("uvicorn.access", 20, "", 0, "", ("1.2.3.4:5", "POST", path, "1.1", status), None)))
    assert not shown("/v1/presence", 200)
    assert shown("/v1/presence", 401) and shown("/v1/presence", 500) and shown("/v1/login", 200)


def test_unexpected_error_hits_only_one(client, register, conn, monkeypatch, slow):
    """Ein Spieler darf nie die Herzschläge anderer scheitern lassen, die in dieselbe Transaktion geraten sind."""
    bad, good = register(name="Schlecht")["session_token"], register(name="Gut")["session_token"]
    real = beats._write_one

    def write_one(c, b):
        if b.token == bad:
            raise ValueError("unerwartet")
        real(c, b)

    monkeypatch.setattr(beats, "_write_one", write_one)
    quiet = TestClient(client.app, raise_server_exceptions=False)
    answers = together(lambda: beat(quiet, bad), lambda: beat(quiet, good))
    assert [r.status_code for r in answers] == [500, 200] and list(rows(conn)) == [2]


def test_half_characters_are_refused(client, register):
    """Halbes Unicode-Zeichen: Das könnte SQLite nicht speichern."""
    r = client.post("/v1/presence", content='{"server": "a:1", "instance": "fenster-\\ud800"}',
                    headers=auth(register()["session_token"]) | {"Content-Type": "application/json"})
    assert r.status_code == 422

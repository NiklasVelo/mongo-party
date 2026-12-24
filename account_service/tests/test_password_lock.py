"""Passwörter prüfen, ohne die anderen aufzuhalten (hashing.py): nie unter der Schreibsperre rechnen, danach alles noch
einmal prüfen, die Bremse auch bei gleichzeitigen Versuchen, höchstens so viele Rechnungen wie erlaubt."""
import sqlite3
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import pytest
from argon2 import Type

from conftest import auth, make_client
from mongo_konten import accounts, admin, db, hashing, limits, security

PW, NEW = "geheim123", "anderes456"


def login(client, password=PW, username="Josh"):
    return client.post("/v1/login", json={"username": username, "password": password})


def recover(client, code, new=NEW, username="Josh"):
    return client.post("/v1/recover", json={"username": username, "code": code, "new_password": new})


@pytest.fixture
def conn(client):
    c = db.connect(client.app.state.settings.db_path)
    yield c
    c.close()


@pytest.fixture
def during(monkeypatch):
    """during(tu): tu läuft genau einmal, nachdem das nächste Passwort geprüft ist und bevor der Dienst weitermacht."""
    real, todo = security.verify_password, []

    def verify(pw_hash, password):
        result = real(pw_hash, password)
        if todo:
            todo.pop()()
        return result

    monkeypatch.setattr(security, "verify_password", verify)
    return todo.append


class Gate:
    """Hält alle Prüfungen an, bis release() kommt, und zählt sie."""

    def __init__(self, monkeypatch):
        self.open, self.count, self.running, self.most = threading.Event(), 0, 0, 0
        self.lock, real = threading.Lock(), security._hasher
        gate = self

        class Hasher:
            def _run(self, work, *args):
                with gate.lock:
                    gate.count += 1
                    gate.running += 1
                    gate.most = max(gate.most, gate.running)
                try:
                    assert gate.open.wait(20)
                    return work(*args)
                finally:
                    with gate.lock:
                        gate.running -= 1

            def verify(self, *args):
                return self._run(real.verify, *args)

            def hash(self, *args):
                return self._run(real.hash, *args)

        monkeypatch.setattr(security, "_hasher", Hasher())

    def together(self, jobs, waiting):
        """Alle zugleich starten; erst weiter, wenn höchstens `waiting` noch keine Antwort haben."""
        with ThreadPoolExecutor(len(jobs)) as pool:
            futures = [pool.submit(job) for job in jobs]
            until = time.monotonic() + 15
            while sum(not f.done() for f in futures) > waiting and time.monotonic() < until:
                time.sleep(0.01)
            left = sum(not f.done() for f in futures)
            self.open.set()
            answers = [f.result() for f in futures]
        assert left <= waiting
        return answers


def codes(answers):
    return sorted(r.status_code for r in answers)


def test_hash_strength_stays():
    params = security._hasher
    assert params.type is Type.ID
    assert params.time_cost >= 3 and params.memory_cost >= 65536 and params.parallelism >= 4 and params.hash_len >= 32


def test_never_hashing_with_write_lock(client, register, register_old, conn, tmp_path, monkeypatch, capsys):
    real, hashes = security._hasher, []

    def free():
        other = sqlite3.connect(client.app.state.settings.db_path, timeout=0, isolation_level=None)
        other.execute("BEGIN IMMEDIATE")  # scheitert, wenn gerade jemand die Schreibsperre hält
        other.execute("ROLLBACK")
        other.close()

    class Hasher:
        def verify(self, *args):
            free()
            hashes.append("verify")
            return real.verify(*args)

        def hash(self, *args):
            free()
            hashes.append("hash")
            return real.hash(*args)

    monkeypatch.setattr(security, "_hasher", Hasher())

    def did(*expected):
        assert hashes == list(expected)
        hashes.clear()

    me = register()
    did("hash", "hash")
    register_old(name="Alt")
    did("hash", "hash")
    assert login(client).status_code == 200
    did("verify")
    assert login(client, "falsch123").status_code == 401
    did("verify")
    assert login(client, username="niemand").status_code == 401
    did("verify")
    again = recover(client, me["recovery_code"])
    assert again.status_code == 200
    did("verify", "hash", "hash")
    head = auth(again.json()["session_token"])
    assert client.post("/v1/password", json={"old": NEW, "new": PW}, headers=head).status_code == 200
    did("verify", "hash")
    assert client.post("/v1/me/recovery-code", json={"password": PW}, headers=head).status_code == 200
    did("verify", "hash")
    assert client.request("DELETE", "/v1/me", json={"password": PW}, headers=head).status_code == 200
    did("verify")
    register(name="Bert")
    did("hash", "hash")
    admin.cmd_passwort_reset(conn, ["Bert"])
    did("hash")


def _change(conn, sql):
    def run():
        with db.Tx(conn):
            conn.execute(sql)
    return run


@pytest.mark.parametrize("sql", [
    "UPDATE accounts SET pw_hash = (SELECT pw_hash FROM accounts WHERE display_name = 'Bert') WHERE display_name = 'Josh'",
    "UPDATE accounts SET status = 'banned' WHERE display_name = 'Josh'",
    "UPDATE accounts SET pw_hash = NULL WHERE display_name = 'Josh'",
])
def test_login_checks_account_again(client, register, conn, during, sql):
    register()
    register(name="Bert", password=NEW)
    before = conn.execute("SELECT COUNT(*) FROM sessions").fetchone()[0]
    during(_change(conn, sql))
    r = login(client)
    assert r.status_code == 401 and r.json()["error"] == "wrong_login"
    assert conn.execute("SELECT COUNT(*) FROM sessions").fetchone()[0] == before


def test_login_during_deletion(client, register, conn, during):
    me = register()

    def delete():
        with db.Tx(conn):
            accounts.delete(conn, accounts.by_player_id(conn, me["player_id"]))
    during(delete)
    assert login(client).status_code == 401
    assert conn.execute("SELECT COUNT(*) FROM sessions").fetchone()[0] == 0


def test_old_password_useless_after_recovery_in_between(client, register, during):
    """Jemand kennt das alte Passwort und will es ändern, während der Besitzer sein Konto wiederherstellt."""
    me = register()
    during(lambda: recover(client, me["recovery_code"], "besitzer99"))
    r = client.post("/v1/password", json={"old": PW, "new": NEW}, headers=auth(me["session_token"]))
    assert r.status_code == 401
    assert login(client, NEW).status_code == 401
    assert login(client, "besitzer99").status_code == 200


@pytest.mark.parametrize("method,path,body", [
    ("POST", "/v1/password", {"old": PW, "new": "drittes789"}),
    ("POST", "/v1/me/recovery-code", {"password": PW}),
    ("DELETE", "/v1/me", {"password": PW}),
])
def test_changed_password_in_between(client, register, conn, during, method, path, body):
    """Dieselbe Sitzung ändert zugleich das Passwort: Die Bestätigung mit dem alten gilt nicht mehr."""
    me = register()
    other = security.hash_password(NEW)

    def change():
        with db.Tx(conn):
            conn.execute("UPDATE accounts SET pw_hash = ?", (other,))
    during(change)
    r = client.request(method, path, json=body, headers=auth(me["session_token"]))
    assert r.status_code == 403 and r.json()["error"] == "wrong_password"
    assert login(client, NEW).status_code == 200


def test_recovery_code_works_only_once_in_parallel(client, register, monkeypatch):
    me = register()
    gate = Gate(monkeypatch)
    answers = gate.together([lambda: recover(client, me["recovery_code"])] * 3, waiting=3)
    assert codes(answers) == [200, 401, 401]


def test_brake_per_account_holds_in_parallel(client, register, monkeypatch, conn):
    register()
    gate = Gate(monkeypatch)
    free = limits.FAIL_FREE_ACCOUNT
    answers = gate.together([lambda: login(client, "falsch123")] * 24, waiting=free)
    assert gate.count == free                    # kein einziger Versuch mehr als nacheinander
    assert codes(answers).count(401) == free and set(codes(answers)) <= {401, 429, 503}
    assert login(client).status_code == 429


def test_brake_per_ip_holds_in_parallel(client, register, monkeypatch):
    monkeypatch.setattr(limits, "FAIL_FREE_IP", 3)
    gate = Gate(monkeypatch)
    answers = gate.together([lambda i=i: login(client, username=f"name{i}") for i in range(20)], waiting=3)
    assert gate.count == 3 and codes(answers).count(401) == 3


def test_recover_brake_holds_in_parallel(client, register, monkeypatch):
    register()
    gate = Gate(monkeypatch)
    answers = gate.together([lambda: recover(client, "0000-0000-0000-0000")] * 20, waiting=limits.REC_FREE_USER)
    assert gate.count == limits.REC_FREE_USER and codes(answers).count(401) == limits.REC_FREE_USER


def test_recover_pause_counts_running_attempts(client, register, conn):
    """Über viele Anschlüsse: Auch noch laufende Versuche zählen für die Pause je Konto."""
    register()
    for i in range(limits.REC_ACCOUNT_MAX):
        with db.Tx(conn):
            limits.start_recover(conn, f"10.0.0.{i}", "user:josh", 1)
    with pytest.raises(limits.ApiError) as error, db.Tx(conn):
        limits.start_recover(conn, "10.0.1.1", "user:josh", 1)
    assert error.value.code == "recover_paused"


def test_right_password_does_not_count(client, register, conn, clock):
    """Richtige Anmeldungen zählen nicht als Fehlversuch und schieben die Bremse des Anschlusses nicht hinaus."""
    register()
    rows = lambda: [tuple(r) for r in conn.execute("SELECT key, count, last_at FROM login_fail ORDER BY key")]  # noqa: E731
    assert login(client).status_code == 200 and rows() == []
    login(client, "falsch123", "niemand")
    before = rows()
    assert len(before) == 2
    clock.advance(10)
    for _ in range(limits.FAIL_FREE_IP + 5):
        assert login(client).status_code == 200
    assert rows() == before


def test_running_login_keeps_other_failures(conn, clock):
    """Zwei Versuche überlappen: Der richtige nimmt nur sich selbst zurück."""
    with db.Tx(conn):
        right = limits.start_login(conn, "1.1.1.1", "user:a")
    clock.advance(1)
    with db.Tx(conn):
        limits.start_login(conn, "1.1.1.1", "user:b")
    with db.Tx(conn):
        limits.login_ok(conn, "1.1.1.1", "user:a", right)
    left = {r["key"]: (r["count"], r["last_at"]) for r in conn.execute("SELECT * FROM login_fail")}
    assert left == {"ip:1.1.1.1": (1, clock()), "ip:1.1.1.1|user:b": (1, clock())}


def test_register_limit_holds_in_parallel(client, register, monkeypatch, conn):
    monkeypatch.setattr(limits, "REGISTER_PER_IP_PER_DAY", 2)
    gate = Gate(monkeypatch)
    answers = gate.together([lambda i=i: client.post("/v1/register", json={
        "username": f"neu{i}", "display_name": f"Neu {i}", "password": PW}) for i in range(6)], waiting=6)
    assert codes(answers) == [200, 200, 429, 429, 429, 429]
    assert conn.execute("SELECT COUNT(*) FROM accounts").fetchone()[0] == 2


def test_register_same_name_in_parallel(client, monkeypatch, conn):
    gate = Gate(monkeypatch)
    answers = gate.together([lambda i=i: client.post("/v1/register", json={
        "username": "gleich", "display_name": f"Neu {i}", "password": PW}) for i in range(4)], waiting=4)
    assert codes(answers) == [200, 409, 409, 409]
    assert {r.json()["error"] for r in answers if r.status_code == 409} == {"username_taken"}


def test_hashes_are_capped_and_others_go_on(tmp_path, clock, monkeypatch):
    """Viele Anmeldungen zugleich: höchstens `slots` Rechnungen, der Rest wartet oder bekommt 503, Herzschläge gehen weiter."""
    client = make_client(tmp_path, test_mode=True)  # ohne Grenze je Anschluss: Hier kommen alle vom selben
    token = client.post("/v1/register", json={"username": "Josh", "display_name": "Josh", "password": PW}).json()["session_token"]
    monkeypatch.setattr(security, "_slots", hashing.Slots(2))
    gate = Gate(monkeypatch)
    beats = []

    def beat():
        until = time.monotonic() + 15
        while gate.running < 2 and time.monotonic() < until:
            time.sleep(0.01)
        beats.append(client.post("/v1/presence", json={"server": "a:1", "instance": "fenster-1", "interval": 3}, headers=auth(token)))
        return beats[-1]

    answers = gate.together([lambda: login(client)] * 36 + [beat], waiting=hashing.MAX_WORKING)
    assert beats[0].status_code == 200
    assert gate.most == 2
    assert codes(answers) == [200] * (hashing.MAX_WORKING + 1) + [503] * (36 - hashing.MAX_WORKING)
    refused = next(r for r in answers if r.status_code == 503)
    assert refused.json()["error"] == "busy" and refused.headers["Retry-After"] == str(hashing.RETRY_AFTER)
    assert login(client).status_code == 200      # alle Plätze sind wieder frei


def test_one_connection_cannot_take_all_places():
    queue = hashing.Queue(total=4, per_ip=2)
    with queue.place("a"), queue.place("a"):
        with pytest.raises(hashing.ApiError) as error:
            with queue.place("a"):
                pass
        assert error.value.status == 503
        with queue.place("b"), queue.place("c"):
            with pytest.raises(hashing.ApiError):
                with queue.place("d"):
                    pass
    with queue.place("a"), queue.place("a"):
        pass


def test_slots_from_environment(monkeypatch):
    monkeypatch.setenv("MONGO_KONTEN_HASHES", "3")
    assert hashing.default_slots() == 3
    monkeypatch.setenv("MONGO_KONTEN_HASHES", "0")
    assert hashing.default_slots() == 1
    monkeypatch.delenv("MONGO_KONTEN_HASHES")
    assert 1 <= hashing.default_slots() <= 4

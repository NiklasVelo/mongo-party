"""Konten ohne Passwort und Verknüpfung mit anderen Anbietern (identities.py). Es gibt dafür noch keinen
öffentlichen Weg; geprüft wird auch, dass keiner entsteht."""
import sqlite3

import pytest
from conftest import auth

from mongo_konten import accounts, admin, db, identities
from mongo_konten.errors import ApiError


@pytest.fixture
def conn(client, tmp_path):
    c = db.connect(tmp_path / "konten.db")
    yield c
    c.close()


@pytest.fixture
def linked(conn):
    """Konto ohne Passwort samt Sitzung, wie es eine spätere Anmeldung über einen Anbieter anlegt."""
    def _linked(name="Linus", subject="4711"):
        with db.Tx(conn):
            account = accounts.create_without_password(conn, name, "anbieter", subject)
            token, _ = accounts.new_session(conn, account["id"])
        return account, token
    return _linked


def raises(error, func, *args):
    with pytest.raises(ApiError) as e:
        func(*args)
    assert e.value.code == error


def test_unique_in_both_directions(conn, register, linked):
    anna, bert = (accounts.by_player_id(conn, register(name=n)["player_id"]) for n in ("Anna", "Bert"))
    identities.link(conn, anna["id"], "anbieter", "1")
    identities.link(conn, anna["id"], "anbieter", "1")  # noch einmal dasselbe: nichts passiert
    identities.link(conn, anna["id"], "zweiter", "1")   # gleiche Kennung bei einem anderen Anbieter
    raises("identity_taken", identities.link, conn, bert["id"], "anbieter", "1")
    raises("already_linked", identities.link, conn, anna["id"], "anbieter", "2")
    raises("identity_taken", accounts.create_without_password, conn, "Carl", "anbieter", "1")
    assert identities.find(conn, "anbieter", "1")["id"] == anna["id"] and identities.find(conn, "anbieter", "2") is None
    assert [i["provider"] for i in identities.of_account(conn, anna["id"])] == ["anbieter", "zweiter"]
    # auch die Datenbank selbst lässt es nicht zu
    for row in (("anbieter", "1", bert["id"]), ("anbieter", "2", anna["id"])):
        with pytest.raises(sqlite3.IntegrityError):
            conn.execute("INSERT INTO account_identities VALUES (?, ?, ?, 0)", row)
    for provider, subject in (("", "1"), ("Groß", "1"), ("anbieter", ""), ("anbieter", " 1"), ("anbieter", "x" * 129)):
        with pytest.raises(ValueError):
            identities.link(conn, bert["id"], provider, subject)
    # Die Kennung ist personenbezogen und steht nicht im Protokoll
    assert {r["detail"] for r in conn.execute("SELECT detail FROM audit WHERE action = 'identity_link'")} == {"anbieter", "zweiter"}


def test_no_forced_window(client, linked):
    _, token = linked()
    me = client.get("/v1/me", headers=auth(token)).json()
    assert me["needs_username"] is False and me["has_password"] is False and me["must_change_pw"] is False
    assert me["username"] is None and "account_number" not in me and me["recovery_set_at"] is None
    # spielen und Fenster öffnen geht wie immer
    t = client.post("/v1/join-ticket", json={"server": "x:1", "instance": "fenster-aaaaaaaa"}, headers=auth(token))
    assert client.post("/v1/tickets/redeem", json={"ticket": t.json()["ticket"]}).json()["display_name"] == "Linus"
    assert client.get("/v1/shop", headers=auth(token)).status_code == 200


def test_accounts_with_password_unchanged(client, register, register_old):
    new, old = register(name="Anna"), register_old(name="Bert")
    assert new["needs_username"] is False and new["has_password"] is True
    assert old["needs_username"] is True and old["has_password"] is True and len(old["account_number"]) == 16


def test_no_public_way_to_account_without_password(client, conn, register):
    """Registrieren verlangt ein Passwort; Felder eines Anbieters werden überall ignoriert."""
    extra = {"provider": "anbieter", "subject": "1", "identity": {"provider": "anbieter", "subject": "1"}}
    for body in ({}, {"password": ""}, {"password": None}, {"password": "kurz"}):
        r = client.post("/v1/register", json={"username": "Max", "display_name": "Max", **body, **extra})
        assert r.status_code == 422, r.text
    anna = register(name="Anna")
    for method, path, body in (("POST", "/v1/login", {"username": "Anna"}), ("POST", "/v1/login", {"username": "Anna", "password": ""}),
                               ("POST", "/v1/recover", {"username": "Anna", "code": "", "new_password": "geheim123"})):
        assert client.request(method, path, json={**body, **extra}).status_code in (401, 422)
    client.post("/v1/me/username", json={"username": "neu", **extra}, headers=auth(anna["session_token"]))
    assert conn.execute("SELECT COUNT(*) FROM accounts WHERE pw_hash IS NULL").fetchone()[0] == 0
    assert conn.execute("SELECT COUNT(*) FROM account_identities").fetchone()[0] == 0
    # Verknüpfungen kommen in keinem Pfad der API vor
    from mongo_konten import admin_api, api
    paths = [r.path for r in api.router.routes + admin_api.router.routes]
    assert len(paths) > 20 and not [p for p in paths if "ident" in p.replace("{ident}", "") or "link" in p]


def test_nobody_gets_in_with_a_password(client, conn, linked, tmp_path):
    """Weder Kontonummer noch Benutzername noch Code öffnen ein Konto ohne Passwort, auch nicht nach einem Neustart
    (backfill.py gibt Altkonten ihre Nummer als Code)."""
    account, token = linked()
    db.migrate(tmp_path / "konten.db")
    account = accounts.by_id(conn, account["id"])
    assert account["recovery_hash"] is None and account["recovery_lookup"] is None and account["username_reserved_key"] is None
    assert client.post("/v1/me/username", json={"username": "linus"}, headers=auth(token)).status_code == 200
    for body in ({"account_number": account["number"]}, {"username": "linus"}):
        for password in ("", "None", account["number"]):
            assert client.post("/v1/login", json={**body, "password": password}).status_code in (401, 429)
    conn.execute("DELETE FROM login_fail")
    for username in ("", "linus"):
        for code in (account["number"], "", "None"):
            r = client.post("/v1/recover", json={"username": username, "code": code, "new_password": "geheim123"})
            assert r.status_code in (401, 429)
    assert accounts.by_id(conn, account["id"])["pw_hash"] is None


def test_recovery_code_and_password_need_a_password(client, linked):
    _, token = linked()
    r = client.post("/v1/me/recovery-code", json={"password": ""}, headers=auth(token))
    assert r.status_code == 409 and r.json()["error"] == "no_password"
    r = client.post("/v1/password", json={"old": "", "new": "geheim123"}, headers=auth(token))
    assert r.status_code == 409 and r.json()["error"] == "no_password"


def test_delete_needs_fresh_login(client, conn, clock, linked):
    account, token = linked()
    clock.advance(accounts.FRESH_SECONDS + 1)
    r = client.request("DELETE", "/v1/me", json={"password": "egal"}, headers=auth(token))
    assert r.status_code == 403 and r.json()["error"] == "reauth_required"
    fresh, _ = accounts.new_session(conn, account["id"])
    assert client.request("DELETE", "/v1/me", json={}, headers=auth(fresh)).status_code == 200
    assert identities.find(conn, "anbieter", "4711") is None
    again, _ = linked()  # dieselbe Kennung darf neu anfangen, auch der Name ist wieder frei
    assert again["id"] != account["id"]


def test_delete_with_password_still_needs_it(client, conn, register):
    """Auch frisch angemeldet und mit Verknüpfung: Wer ein Passwort hat, muss es eingeben."""
    anna = register(name="Anna")
    identities.link(conn, accounts.by_player_id(conn, anna["player_id"])["id"], "anbieter", "1")
    for body in ({}, {"password": ""}, {"password": "falsch123"}):
        r = client.request("DELETE", "/v1/me", json=body, headers=auth(anna["session_token"]))
        assert r.status_code == 403 and r.json()["error"] == "wrong_password"
    assert client.request("DELETE", "/v1/me", json={"password": "geheim123"}, headers=auth(anna["session_token"])).status_code == 200
    assert conn.execute("SELECT COUNT(*) FROM account_identities").fetchone()[0] == 0


def test_banned_stays_banned(conn, linked, tmp_path, monkeypatch):
    account, _ = linked()
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["sperren", account["player_id"]])
    assert identities.find(conn, "anbieter", "4711")["status"] == "banned"
    raises("identity_taken", accounts.create_without_password, conn, "Neu", "anbieter", "4711")
    raises("account_inactive", identities.link, conn, account["id"], "zweiter", "1")


def test_admin_reset_only_with_username(conn, client, linked):
    account, _ = linked()
    raises("no_username", accounts.admin_reset_password, conn, account, "hash")
    accounts.set_username(conn, account, "linus", by_admin=True)
    temp, temp_hash = accounts.temp_password()
    accounts.admin_reset_password(conn, accounts.by_id(conn, account["id"]), temp_hash)
    r = client.post("/v1/login", json={"username": "linus", "password": temp}).json()
    assert r["must_change_pw"] is True and r["has_password"] is True and r["needs_username"] is False

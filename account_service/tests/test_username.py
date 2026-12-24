"""Login mit Benutzername + Passwort, Wiederherstellungscode, Übernahme der Altkonten
(docs/konzepte/login-benutzername-passwort.md)."""
import shutil
import sqlite3

import pytest
from fastapi.testclient import TestClient

from conftest import auth

from mongo_konten import accounts, admin, backfill, config, db, limits, security
from mongo_konten.app import create_app

PW = "geheim123"


def register_body(username, name=None, password=PW):
    return {"username": username, "display_name": name or username, "password": password}


# --- Regeln ---------------------------------------------------------------------------------------

@pytest.mark.parametrize("name", ["Max", "max_99", "a.b-c", "Spieler_7", "x" * 20, "9lives", "Ende_"])
def test_username_rules_ok(name):
    assert security.username_problem(name) is None


@pytest.mark.parametrize("name", ["ab", "x" * 21, "Jörg", "max mustermann", "_max", ".max", "a__b", "a.-b",
                                  "1234567890123456", "Admin", "ad_min", "mongo-party", "Test", "gast", "max🦆"])
def test_username_rules_bad(name):
    assert security.username_problem(name) is not None


def test_reserved_name_allowed_for_admin():
    assert security.username_problem("admin", admin=True) is None


def test_suggestion_from_display_name():
    assert security.username_from_display("Jörg Müller") == "Joerg_Mueller"
    assert security.username_from_display("Ölfürst 🦆 <b>") == "Oelfuerst_b"
    assert security.username_from_display("  -- Max --  ") == "Max"
    assert security.username_from_display("🦆🦆") == ""


def test_code_format_and_normalize():
    code = security.new_recovery_code()
    assert len(code) == 16 and all(ch in security.CODE_ALPHABET for ch in code)
    shown = security.format_code(code)
    assert shown.count("-") == 3 and security.normalize_code(shown) == code
    assert security.normalize_code(shown.lower().replace("-", " ")) == code
    # Verwechselbare Zeichen: O → 0, I/L → 1
    assert security.normalize_code("OOOO-IIII-LLLL-AAAA") == "0000111111110000"[:12] + "AAAA"
    # Alte Codes = Kontonummern, mit und ohne Leerzeichen
    assert security.normalize_code("1234 5678 9012 3456") == "1234567890123456"
    assert security.normalize_code("0234567890123456") is None
    assert security.normalize_code("zu kurz") is None


# --- Registrieren und Anmelden --------------------------------------------------------------------

def test_register_username_taken_without_case(client):
    assert client.post("/v1/register", json=register_body("Max_1")).status_code == 200
    r = client.post("/v1/register", json=register_body("MAX_1", name="Anderer"))
    assert r.status_code == 409 and r.json()["error"] == "username_taken"
    r = client.post("/v1/register", json=register_body("ab", name="Kurz"))
    assert r.status_code == 422 and r.json()["error"] == "bad_username"
    r = client.post("/v1/register", json=register_body("admin", name="Chef"))
    assert r.status_code == 422 and "reserviert" in r.json()["message"]


def test_code_only_stored_as_hash(client, tmp_path):
    data = client.post("/v1/register", json=register_body("Geheimnis")).json()
    code = security.normalize_code(data["recovery_code"])
    raw = b"".join(p.read_bytes() for p in tmp_path.glob("konten.db*"))
    assert code.encode() not in raw and data["recovery_code"].encode() not in raw
    row = sqlite3.connect(tmp_path / "konten.db").execute(
        "SELECT recovery_hash, recovery_lookup FROM accounts").fetchone()
    assert row[0].startswith("$argon2id$") and row[1] is None  # Suchspalte nur ohne Benutzernamen
    audit = sqlite3.connect(tmp_path / "konten.db").execute("SELECT detail FROM audit").fetchall()
    assert all(code not in d for (d,) in audit)


def test_login_by_username_brake_key(client, register, clock):
    """Die Bremse zählt je Benutzername (jede Schreibweise ist derselbe)."""
    register(username="Brems")
    for i in range(limits.FAIL_FREE_ACCOUNT):
        user = "brems" if i % 2 else "BREMS"
        assert client.post("/v1/login", json={"username": user, "password": "falsch123"}).status_code == 401
    assert client.post("/v1/login", json={"username": "Brems", "password": PW}).status_code == 429


# --- Wiederherstellung ----------------------------------------------------------------------------

def recover(client, code, username="", new_password="neuesPasswort"):
    return client.post("/v1/recover", json={"username": username, "code": code, "new_password": new_password})


def test_recover_sets_password_ends_sessions_and_renews_code(client, register):
    data = register(username="Vergesslich")
    other = client.post("/v1/login", json={"username": "Vergesslich", "password": PW}).json()["session_token"]
    r = recover(client, data["recovery_code"].lower().replace("-", ""), "vergesslich")
    assert r.status_code == 200, r.text
    answer = r.json()
    assert answer["session_token"] and answer["recovery_code"] != data["recovery_code"]
    for token in (data["session_token"], other):
        assert client.get("/v1/me", headers=auth(token)).status_code == 401
    assert client.get("/v1/me", headers=auth(answer["session_token"])).status_code == 200
    assert client.post("/v1/login", json={"username": "Vergesslich", "password": PW}).status_code == 401
    assert client.post("/v1/login", json={"username": "Vergesslich", "password": "neuesPasswort"}).status_code == 200
    # Alter Code gilt nicht mehr, der neue schon
    assert recover(client, data["recovery_code"], "Vergesslich").status_code == 401
    assert recover(client, answer["recovery_code"], "Vergesslich", "drittesPasswort").status_code == 200


def test_recover_clears_must_change_pw(client, register, tmp_path, monkeypatch, capsys):
    data = register(username="Zurueck")
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["passwort-reset", "Zurueck"])
    r = recover(client, data["recovery_code"], "Zurueck")
    assert r.status_code == 200 and r.json()["must_change_pw"] is False


def test_recover_same_answer_for_unknown(client, register):
    data = register(username="Echt")
    wrong_code = recover(client, "AAAA-BBBB-CCCC-DDDD", "Echt")
    unknown = recover(client, data["recovery_code"], "Unecht")
    assert wrong_code.status_code == unknown.status_code == 401
    assert wrong_code.json() == unknown.json()


def test_recover_bad_new_password_costs_no_try(client, register):
    data = register(username="Tippfehler")
    for _ in range(limits.REC_FREE_USER + 2):
        r = recover(client, data["recovery_code"], "Tippfehler", new_password="kurz")
        assert r.status_code == 422
    assert recover(client, data["recovery_code"], "Tippfehler").status_code == 200


def test_recover_brake(client, register, clock):
    data = register(username="Ziel")
    for _ in range(limits.REC_FREE_USER):
        assert recover(client, "AAAA-BBBB-CCCC-DDDD", "Ziel").status_code == 401
    r = recover(client, data["recovery_code"], "Ziel")  # auch der richtige Code wartet
    assert r.status_code == 429 and int(r.headers["Retry-After"]) > 0
    # Wartezeit verdoppelt sich bis höchstens 1 h
    for _ in range(15):
        clock.advance(limits.REC_MAX_DELAY)
        assert recover(client, "AAAA-BBBB-CCCC-DDDD", "Ziel").status_code == 401
    r = recover(client, "AAAA-BBBB-CCCC-DDDD", "Ziel")
    assert r.status_code == 429 and int(r.headers["Retry-After"]) <= limits.REC_MAX_DELAY


def test_recover_pause_per_account_keeps_password_login(client, register, clock):
    """Je Konto über alle IPs: nach 20 Fehlversuchen ist die Wiederherstellung einen Tag pausiert."""
    data = register(username="Belagert")
    for _ in range(limits.REC_ACCOUNT_MAX):
        clock.advance(limits.REC_MAX_DELAY)  # immer lange genug gewartet: die IP-Bremse greift nicht
        assert recover(client, "AAAA-BBBB-CCCC-DDDD", "Belagert").status_code == 401
    clock.advance(limits.REC_MAX_DELAY)
    r = recover(client, data["recovery_code"], "Belagert")
    assert r.status_code == 429 and r.json()["error"] == "recover_paused"
    assert client.post("/v1/login", json={"username": "Belagert", "password": PW}).status_code == 200
    clock.advance(limits.REC_ACCOUNT_PAUSE)
    assert recover(client, data["recovery_code"], "Belagert").status_code == 200


def test_new_recovery_code_needs_password(client, register):
    data = register(username="Vorsicht")
    token = data["session_token"]
    r = client.post("/v1/me/recovery-code", json={"password": "falsch123"}, headers=auth(token))
    assert r.status_code == 403
    r = client.post("/v1/me/recovery-code", json={"password": PW}, headers=auth(token))
    assert r.status_code == 200
    new = r.json()["recovery_code"]
    assert new != data["recovery_code"]
    assert recover(client, data["recovery_code"], "Vorsicht").status_code == 401
    assert recover(client, new, "Vorsicht").status_code == 200


# --- Altkonten (3.0) und Übergangsfrist -----------------------------------------------------------

def test_old_account_chooses_username_once(client, register_old):
    data = register_old(name="Jörg Müller")
    token = data["session_token"]
    assert client.get("/v1/me", headers=auth(token)).json()["needs_username"] is True
    suggestion = client.get("/v1/me/username-suggestion", headers=auth(token)).json()["username"]
    assert suggestion == "Joerg_Mueller"
    r = client.post("/v1/me/username", json={"username": "Joerg"}, headers=auth(token))
    assert r.status_code == 200 and r.json()["username"] == "Joerg" and r.json()["needs_username"] is False
    assert "account_number" not in r.json()
    again = client.post("/v1/me/username", json={"username": "Joerg2"}, headers=auth(token))
    assert again.status_code == 409 and again.json()["error"] == "username_set"
    assert client.post("/v1/login", json={"username": "joerg", "password": PW}).status_code == 200
    # Die alte Nummer bleibt der Wiederherstellungscode (jetzt mit Benutzername)
    assert recover(client, data["account_number_display"], "Joerg").status_code == 200


def test_old_account_number_as_code_without_username(client, register_old):
    """Konto ohne Benutzernamen: Code allein reicht (Suchspalte), danach ein neuer Code."""
    data = register_old(name="Ohne Namen")
    r = recover(client, data["account_number"])
    assert r.status_code == 200 and r.json()["needs_username"] is True
    new = r.json()["recovery_code"]
    assert recover(client, data["account_number"]).status_code == 401
    assert recover(client, new, new_password="nochEinPasswort").status_code == 200


def test_code_alone_not_for_accounts_with_username(client, register):
    data = register(username="Hatnamen")
    assert recover(client, data["recovery_code"]).status_code == 401


def test_suggestion_avoids_taken_names(client, register, register_old):
    register(username="Joerg", name="Joerg")
    old = register_old(name="Jörg")
    sug = client.get("/v1/me/username-suggestion", headers=auth(old["session_token"])).json()["username"]
    assert sug == "Joerg2"
    short = register_old(name="🦆🦆🦆")
    sug = client.get("/v1/me/username-suggestion", headers=auth(short["session_token"])).json()["username"]
    assert security.username_problem(sug) is None and sug.startswith("Spieler")


def test_set_username_conflict(client, register, register_old):
    register(username="Belegt", name="Belegt")
    old = register_old(name="Spaeter")
    r = client.post("/v1/me/username", json={"username": "belegt"}, headers=auth(old["session_token"]))
    assert r.status_code == 409 and r.json()["error"] == "username_taken"


def test_deleted_username_held_30_days(client, register, clock):
    data = register(username="Weg")
    client.request("DELETE", "/v1/me", json={"password": PW}, headers=auth(data["session_token"]))
    r = client.post("/v1/register", json=register_body("weg", name="Nachfolger"))
    assert r.status_code == 409 and r.json()["error"] == "username_taken"
    assert client.post("/v1/login", json={"username": "Weg", "password": PW}).status_code == 401
    clock.advance(accounts.USERNAME_HOLD)
    assert client.post("/v1/register", json=register_body("weg", name="Nachfolger")).status_code == 200


def test_admin_sets_username(client, register_old, tmp_path, monkeypatch, capsys):
    data = register_old(name="Chef")
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["benutzername", data["player_id"], "admin"])
    assert "admin" in capsys.readouterr().out
    assert client.post("/v1/login", json={"username": "Admin", "password": PW}).status_code == 200


# --- Migration einer 3.0-Datenbank ----------------------------------------------------------------

@pytest.fixture
def old_db(tmp_path, monkeypatch, clock):
    """DB im Stand von 3.0 (Migration 007) mit drei Konten, eines gelöscht."""
    old = tmp_path / "migrationen-3.0"
    old.mkdir()
    for f in sorted(db.MIGRATIONS.glob("00[1-7]_*.sql")):
        shutil.copy(f, old / f.name)
    monkeypatch.setattr(db, "MIGRATIONS", old)
    path = tmp_path / "konten.db"
    assert db.migrate(path) == 7
    conn = sqlite3.connect(path)
    rows = [("1111222233334444", "Max_99", "active"), ("5555666677778888", "Jörg", "active"),
            ("9999000011112222", None, "deleted")]
    for number, name, status in rows:
        conn.execute("INSERT INTO accounts (number, pw_hash, display_name, name_key, created_at, status) "
                     "VALUES (?, ?, ?, ?, 0, ?)", (number, security.hash_password(PW) if name else None, name,
                                                   security.name_key(name) if name else None, status))
    conn.commit()
    conn.close()
    monkeypatch.undo()
    monkeypatch.setattr(db, "now", clock)
    return path


def old_client(path, until=None):
    settings = config.Settings(db_path=path, test_mode=False, assets_dir=config.REPO_ROOT / "assets",
                               number_login_until=until)
    return TestClient(create_app(settings))


def test_migration_keeps_accounts_and_number_is_code(old_db):
    client = old_client(old_db)
    conn = sqlite3.connect(old_db)
    conn.row_factory = sqlite3.Row
    rows = {r["number"]: r for r in conn.execute("SELECT * FROM accounts")}
    assert conn.execute("PRAGMA user_version").fetchone()[0] == max(int(f.name[:3]) for f in db.MIGRATIONS.glob("*.sql"))
    assert all(len(r["player_id"]) == 16 for r in rows.values())
    max_row, joerg, gone = rows["1111222233334444"], rows["5555666677778888"], rows["9999000011112222"]
    assert max_row["recovery_hash"].startswith("$argon2id$") and max_row["recovery_lookup"]
    assert gone["recovery_hash"] is None
    # Namensschutz nur, wenn der Anzeigename schon ein gültiger Benutzername ist
    assert max_row["username_reserved_key"] == "max_99" and joerg["username_reserved_key"] is None
    # Login mit Nummer (Übergangsfrist), dann Pflicht: Benutzername
    r = client.post("/v1/login", json={"account_number": "1111 2222 3333 4444", "password": PW})
    assert r.status_code == 200 and r.json()["needs_username"] is True
    token = r.json()["session_token"]
    assert client.get("/v1/me/username-suggestion", headers=auth(token)).json()["username"] == "Max_99"
    # Nummer als Code mit Leerzeichen und ohne
    assert recover(client, "5555 6666 7777 8888").status_code == 200
    assert recover(client, "1111-2222-3333-4444").status_code == 200


def test_backfill_is_idempotent(old_db):
    old_client(old_db)
    conn = sqlite3.connect(old_db)
    conn.row_factory = sqlite3.Row
    before = [dict(r) for r in conn.execute("SELECT * FROM accounts ORDER BY id")]
    assert backfill.run(conn, old_db) == {"player_id": 0, "recovery": 0}
    db.migrate(old_db)
    after = [dict(r) for r in conn.execute("SELECT * FROM accounts ORDER BY id")]
    assert before == after


def test_reservation_protects_old_name_in_phase_a(old_db, clock):
    client = old_client(old_db)
    r = client.post("/v1/register", json=register_body("max_99", name="Dieb"))
    assert r.status_code == 409 and r.json()["error"] == "username_taken"
    token = client.post("/v1/login", json={"account_number": "1111222233334444", "password": PW}).json()["session_token"]
    assert client.post("/v1/me/username", json={"username": "MAX_99"}, headers=auth(token)).status_code == 200


def test_phase_b(old_db, clock):
    """Nach der Übergangsfrist: kein Login mit Nummer, kein Registrieren ohne Benutzernamen, kein Namensschutz;
    Konten ohne Benutzernamen kommen über den Code allein herein."""
    client = old_client(old_db, until=clock.t - 1)
    r = client.post("/v1/login", json={"account_number": "1111222233334444", "password": PW})
    assert r.status_code == 401 and r.json()["error"] == "number_login_ended"
    r = client.post("/v1/register", json={"display_name": "Altes Spiel", "password": PW})
    assert r.status_code == 422 and r.json()["error"] == "update_required"
    assert client.post("/v1/register", json=register_body("Max_99", name="Neuer Max")).status_code == 200
    r = recover(client, "5555666677778888")
    assert r.status_code == 200 and r.json()["needs_username"] is True
    token = r.json()["session_token"]
    assert client.post("/v1/me/username", json={"username": "Joerg"}, headers=auth(token)).status_code == 200


# --- Spieler-ID statt Nummer (3.0-Verträglichkeit) ------------------------------------------------

def test_number_not_given_out_and_player_id_works(old_db, clock, tmp_path, monkeypatch, capsys):
    client = old_client(old_db)
    monkeypatch.setenv("MONGO_KONTEN_DB", str(old_db))
    admin.main(["server-neu", "vps", "halluzinator.de:7777"])
    key = capsys.readouterr().out.strip().splitlines()[-1]
    login = client.post("/v1/login", json={"account_number": "1111222233334444", "password": PW}).json()
    token, pid = login["session_token"], login["player_id"]
    t = client.post("/v1/join-ticket", json={"server": "halluzinator.de", "instance": "fenster-aaaa"},
                    headers=auth(token)).json()["ticket"]
    answer = client.post("/v1/tickets/redeem", json={"ticket": t}, headers={"X-Server-Key": key}).json()
    assert answer["account_number"] == answer["player_id"] == pid
    assert "1111222233334444" not in str(answer)
    # 3.0-Server melden die Kennung im Feld account_number zurück
    body = {"round_key": "r1", "minigame": "sumo", "players": [{"account_number": pid, "place": 1, "points": 10}]}
    r = client.post("/v1/server/results", json=body, headers={"X-Server-Key": key})
    assert list(r.json()["players"]) == [pid]
    body = {"round_key": "r2", "minigame": "sumo", "players": [{"player_id": pid, "place": 1, "points": 10}]}
    assert list(client.post("/v1/server/results", json=body, headers={"X-Server-Key": key}).json()["players"]) == [pid]
    assert client.get(f"/v1/server/worn/{pid}").status_code == 200
    # Übergangsfrist: alte Nummern (vor dem Update eingelöst) zählen noch
    body = {"round_key": "r3", "minigame": "sumo",
            "players": [{"account_number": "1111222233334444", "place": 1, "points": 10}]}
    assert list(client.post("/v1/server/results", json=body, headers={"X-Server-Key": key}).json()["players"])
    assert client.get("/v1/server/worn/1111222233334444").status_code == 200


def test_numbers_rejected_for_servers_in_phase_b(old_db, clock):
    client = old_client(old_db, until=clock.t - 1)
    assert client.get("/v1/server/worn/1111222233334444").status_code == 404

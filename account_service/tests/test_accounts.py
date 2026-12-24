import sqlite3

from conftest import auth

from mongo_konten import admin, limits


# --- Registrieren -----------------------------------------------------------------------------

def test_register_gives_username_code_and_session(client, register):
    data = register(username="Josh_99")
    assert data["username"] == "Josh_99" and data["display_name"] == "Josh" and data["needs_username"] is False
    assert len(data["player_id"]) == 16 and int(data["player_id"], 16) >= 0
    code = data["recovery_code"]
    assert len(code) == 19 and code.count("-") == 3
    # Die Kontonummer verlässt den Dienst bei neuen Konten nicht mehr
    assert "account_number" not in data
    me = client.get("/v1/me", headers=auth(data["session_token"])).json()
    assert me["username"] == "Josh_99" and me["player_id"] == data["player_id"] and "account_number" not in me
    assert "recovery_code" not in me and me["recovery_set_at"]


def test_register_old_client_gives_16_digit_number(client, register_old):
    """3.0-Spiele registrieren ohne Benutzernamen (Übergangsfrist): Nummer wie gehabt, Benutzername fehlt."""
    data = register_old()
    number = data["account_number"]
    assert len(number) == 16 and number.isdigit() and number[0] != "0"
    assert data["account_number_display"] == " ".join(number[i:i + 4] for i in range(0, 16, 4))
    assert data["needs_username"] is True and data["username"] is None and "recovery_code" not in data
    me = client.get("/v1/me", headers=auth(data["session_token"])).json()
    assert me["account_number"] == number


def test_numbers_and_player_ids_are_unique(register_old, register):
    numbers = {register_old(name=f"Spieler{i}")["account_number"] for i in range(8)}
    assert len(numbers) == 8
    ids = {register(name=f"Neu{i}")["player_id"] for i in range(2)}
    assert len(ids) == 2


def test_password_is_hashed(client, register, tmp_path):
    register(password="geheim123")
    row = sqlite3.connect(tmp_path / "konten.db").execute("SELECT pw_hash FROM accounts").fetchone()
    assert row[0].startswith("$argon2id$") and "geheim123" not in row[0]


def test_short_password_rejected(client):
    r = client.post("/v1/register", json={"display_name": "Josh", "password": "kurz"})
    assert r.status_code == 422 and r.json()["error"] == "bad_password"


def test_name_rules(client, register):
    register(name="  Max\nMustermann\x00  ")
    # Steuerzeichen weg, Rand-Leerzeichen weg, eindeutig ohne Groß/Klein
    r = client.post("/v1/register", json={"display_name": "MAXMUSTERMANN", "password": "geheim123"})
    assert r.status_code == 409 and r.json()["error"] == "name_taken"
    assert client.post("/v1/register", json={"display_name": "ab", "password": "geheim123"}).json()["error"] == "bad_name"
    assert client.post("/v1/register", json={"display_name": "x" * 17, "password": "geheim123"}).json()["error"] == "bad_name"
    # alles erlaubt: Emojis, Umlaute, Sonderzeichen
    assert register(name="Ölfürst 🦆 <b>")["display_name"] == "Ölfürst 🦆 <b>"


def test_register_limit_per_ip(client, register, tmp_path):
    for i in range(limits.REGISTER_PER_IP_PER_DAY):
        register(name=f"Spieler{i}")
    r = client.post("/v1/register", json={"display_name": "Zuviel", "password": "geheim123"})
    assert r.status_code == 429 and r.json()["error"] == "register_limit"


def test_register_limit_resets_next_day(client, register, clock):
    for i in range(limits.REGISTER_PER_IP_PER_DAY):
        register(name=f"Spieler{i}")
    clock.advance(limits.DAY + 1)
    register(name="Morgen")


def test_admin_register_allow(client, register, tmp_path, monkeypatch):
    for i in range(limits.REGISTER_PER_IP_PER_DAY):
        register(name=f"Spieler{i}")
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["registrierung-frei", "testclient"])
    register(name="LanParty")


# --- Anmelden und Bremse ---------------------------------------------------------------------

def test_login_with_any_case(client, register):
    data = register(username="Max_99")
    for user in ("Max_99", "max_99", "MAX_99", " max_99 "):
        r = client.post("/v1/login", json={"username": user, "password": "geheim123"})
        assert r.status_code == 200, user
        assert r.json()["session_token"] != data["session_token"] and r.json()["username"] == "Max_99"


def test_old_account_login_with_number_and_spaces(client, register_old):
    data = register_old()
    r = client.post("/v1/login", json={"account_number": data["account_number_display"], "password": "geheim123"})
    assert r.status_code == 200 and r.json()["needs_username"] is True
    assert r.json()["session_token"] != data["session_token"]


def test_wrong_login_same_answer(client, register):
    data = register()
    wrong_pw = client.post("/v1/login", json={"username": data["username"], "password": "falsch123"})
    unknown = client.post("/v1/login", json={"username": "gibtsnicht", "password": "falsch123"})
    assert wrong_pw.status_code == unknown.status_code == 401
    assert wrong_pw.json() == unknown.json()
    assert "Benutzername" in wrong_pw.json()["message"]


def test_login_brake_slows_but_never_locks(client, register, clock):
    data = register()
    login = lambda pw: client.post("/v1/login", json={"username": data["username"], "password": pw})
    for _ in range(limits.FAIL_FREE_ACCOUNT):
        assert login("falsch123").status_code == 401
    r = login("geheim123")  # sofort danach: bremsen, auch mit richtigem Passwort
    assert r.status_code == 429 and int(r.headers["Retry-After"]) > 0
    clock.advance(int(r.headers["Retry-After"]))
    assert login("geheim123").status_code == 200
    # nach Erfolg ist die Bremse für dieses Konto wieder frei
    assert login("falsch123").status_code == 401


def test_login_brake_max_delay(client, register, clock):
    data = register()
    for _ in range(40):  # immer lange genug gewartet, damit jeder Versuch zählt
        clock.advance(limits.MAX_DELAY)
        assert client.post("/v1/login", json={"username": data["username"], "password": "falsch123"}).status_code == 401
    r = client.post("/v1/login", json={"username": data["username"], "password": "falsch123"})
    assert r.status_code == 429 and int(r.headers["Retry-After"]) <= limits.MAX_DELAY


# --- Sitzungen ---------------------------------------------------------------------------------

def test_session_expires_after_90_days_unused(client, register, clock):
    token = register()["session_token"]
    clock.advance(90 * 86400 + 1)
    assert client.get("/v1/me", headers=auth(token)).status_code == 401


def test_session_extends_on_use(client, register, clock):
    token = register()["session_token"]
    for _ in range(5):  # 5 × 60 Tage, immer wieder benutzt
        clock.advance(60 * 86400)
        assert client.get("/v1/me", headers=auth(token)).status_code == 200


def test_logout(client, register):
    token = register()["session_token"]
    assert client.post("/v1/logout", headers=auth(token)).status_code == 200
    assert client.get("/v1/me", headers=auth(token)).status_code == 401


def test_password_change_ends_other_sessions(client, register):
    data = register()
    other = client.post("/v1/login", json={"username": data["username"], "password": "geheim123"}).json()["session_token"]
    r = client.post("/v1/password", json={"old": "geheim123", "new": "neuesPasswort"}, headers=auth(data["session_token"]))
    assert r.status_code == 200
    assert client.get("/v1/me", headers=auth(data["session_token"])).status_code == 200
    assert client.get("/v1/me", headers=auth(other)).status_code == 401
    assert client.post("/v1/login", json={"username": data["username"], "password": "neuesPasswort"}).status_code == 200


def test_password_change_needs_old(client, register):
    data = register()
    r = client.post("/v1/password", json={"old": "falsch123", "new": "neuesPasswort"}, headers=auth(data["session_token"]))
    assert r.status_code == 403


# --- Namen ändern -----------------------------------------------------------------------------

def test_rename_once_per_week(client, register, clock):
    token = register()["session_token"]
    assert client.put("/v1/me/name", json={"display_name": "Neuer Name"}, headers=auth(token)).status_code == 200
    r = client.put("/v1/me/name", json={"display_name": "Noch einer"}, headers=auth(token))
    assert r.status_code == 429 and r.json()["error"] == "name_cooldown"
    clock.advance(7 * 86400)
    assert client.put("/v1/me/name", json={"display_name": "Noch einer"}, headers=auth(token)).json()["display_name"] == "Noch einer"


def test_rename_taken(client, register):
    register(name="Belegt")
    token = register(name="Josh")["session_token"]
    r = client.put("/v1/me/name", json={"display_name": "belegt"}, headers=auth(token))
    assert r.status_code == 409


# --- Konto löschen ------------------------------------------------------------------------------

def test_delete_needs_password_and_frees_name(client, register, tmp_path):
    data = register(name="Josh")
    token = data["session_token"]
    assert client.request("DELETE", "/v1/me", json={"password": "falsch123"}, headers=auth(token)).status_code == 403
    assert client.request("DELETE", "/v1/me", json={"password": "geheim123"}, headers=auth(token)).status_code == 200
    assert client.get("/v1/me", headers=auth(token)).status_code == 401
    assert client.post("/v1/login", json={"username": "Josh", "password": "geheim123"}).status_code == 401
    # Anzeigename sofort frei, Benutzername erst nach der Haltefrist
    assert register(name="Josh", username="Josh2")["player_id"] != data["player_id"]
    # Grabstein: Konto bleibt als gelöscht stehen, ohne Code
    rows = sqlite3.connect(tmp_path / "konten.db").execute(
        "SELECT status, recovery_hash FROM accounts WHERE player_id = ?", (data["player_id"],)).fetchall()
    assert rows == [("deleted", None)]


# --- Admin --------------------------------------------------------------------------------------

def test_admin_password_reset(client, register, tmp_path, monkeypatch, capsys):
    data = register()
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["passwort-reset", data["username"].upper()])
    temp = capsys.readouterr().out.split(": ")[1].split()[0]
    assert client.get("/v1/me", headers=auth(data["session_token"])).status_code == 401
    r = client.post("/v1/login", json={"username": data["username"], "password": temp})
    assert r.status_code == 200 and r.json()["must_change_pw"] is True
    token = r.json()["session_token"]
    client.post("/v1/password", json={"old": temp, "new": "eigenesPasswort"}, headers=auth(token))
    assert client.get("/v1/me", headers=auth(token)).json()["must_change_pw"] is False


def test_admin_ban(client, register, tmp_path, monkeypatch):
    data = register()
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["sperren", data["player_id"]])
    assert client.get("/v1/me", headers=auth(data["session_token"])).status_code == 401
    assert client.post("/v1/login", json={"username": data["username"], "password": "geheim123"}).status_code == 401
    admin.main(["entsperren", data["player_id"]])
    assert client.post("/v1/login", json={"username": data["username"], "password": "geheim123"}).status_code == 200


def test_admin_name_and_list(client, register, tmp_path, monkeypatch, capsys):
    data = register(name="Josh")
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["name", data["player_id"], "Josh der Große"])
    admin.main(["liste", "große"])
    out = capsys.readouterr().out
    assert "Josh der Große" in out and data["player_id"] in out and data["username"] in out


def test_errors_are_german_json(client):
    r = client.get("/v1/me")
    assert r.status_code == 401 and r.json() == {"error": "not_logged_in", "message": "Bitte neu anmelden.",
                                                 "message_code": "not_logged_in", "message_args": []}
    r = client.post("/v1/login", json={"nope": 1})
    assert r.status_code == 422 and r.json()["error"] == "invalid"


def test_admin_backup_keeps_n(client, register, tmp_path, monkeypatch, clock):
    register()
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    target = tmp_path / "sicherung"
    for _ in range(4):
        admin.main(["sichern", str(target), "3"])
        clock.advance(86400)
    files = sorted(target.glob("konten-*.db"))
    assert len(files) == 3
    copy = sqlite3.connect(files[-1])
    assert copy.execute("SELECT COUNT(*) FROM accounts").fetchone()[0] == 1


def test_name_max_16(client, register):
    assert register(name="x" * 16)["display_name"] == "x" * 16

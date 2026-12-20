import sqlite3

from conftest import auth

from mongo_konten import admin, limits


# --- Registrieren -----------------------------------------------------------------------------

def test_register_gives_16_digit_number_and_session(client, register):
    data = register()
    number = data["account_number"]
    assert len(number) == 16 and number.isdigit() and number[0] != "0"
    assert data["account_number_display"] == " ".join(number[i:i + 4] for i in range(0, 16, 4))
    assert data["display_name"] == "Josh"
    me = client.get("/v1/me", headers=auth(data["session_token"])).json()
    assert me["account_number"] == number


def test_numbers_are_unique(register):
    numbers = {register(name=f"Spieler{i}")["account_number"] for i in range(8)}
    assert len(numbers) == 8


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

def test_login_with_spaces(client, register):
    data = register()
    r = client.post("/v1/login", json={"account_number": data["account_number_display"], "password": "geheim123"})
    assert r.status_code == 200
    assert r.json()["session_token"] != data["session_token"]


def test_wrong_login_same_answer(client, register):
    data = register()
    wrong_pw = client.post("/v1/login", json={"account_number": data["account_number"], "password": "falsch123"})
    unknown = client.post("/v1/login", json={"account_number": "9999999999999999", "password": "falsch123"})
    assert wrong_pw.status_code == unknown.status_code == 401
    assert wrong_pw.json() == unknown.json()


def test_login_brake_slows_but_never_locks(client, register, clock):
    data = register()
    login = lambda pw: client.post("/v1/login", json={"account_number": data["account_number"], "password": pw})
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
        assert client.post("/v1/login", json={"account_number": data["account_number"], "password": "falsch123"}).status_code == 401
    r = client.post("/v1/login", json={"account_number": data["account_number"], "password": "falsch123"})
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
    other = client.post("/v1/login", json={"account_number": data["account_number"], "password": "geheim123"}).json()["session_token"]
    r = client.post("/v1/password", json={"old": "geheim123", "new": "neuesPasswort"}, headers=auth(data["session_token"]))
    assert r.status_code == 200
    assert client.get("/v1/me", headers=auth(data["session_token"])).status_code == 200
    assert client.get("/v1/me", headers=auth(other)).status_code == 401
    assert client.post("/v1/login", json={"account_number": data["account_number"], "password": "neuesPasswort"}).status_code == 200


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
    assert client.post("/v1/login", json={"account_number": data["account_number"], "password": "geheim123"}).status_code == 401
    assert register(name="Josh")["account_number"] != data["account_number"]
    # Grabstein: Nummer bleibt belegt
    rows = sqlite3.connect(tmp_path / "konten.db").execute("SELECT status FROM accounts WHERE number = ?", (data["account_number"],)).fetchall()
    assert rows == [("deleted",)]


# --- Admin --------------------------------------------------------------------------------------

def test_admin_password_reset(client, register, tmp_path, monkeypatch, capsys):
    data = register()
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["passwort-reset", data["account_number_display"]])
    temp = capsys.readouterr().out.split(": ")[1].split()[0]
    assert client.get("/v1/me", headers=auth(data["session_token"])).status_code == 401
    r = client.post("/v1/login", json={"account_number": data["account_number"], "password": temp})
    assert r.status_code == 200 and r.json()["must_change_pw"] is True
    token = r.json()["session_token"]
    client.post("/v1/password", json={"old": temp, "new": "eigenesPasswort"}, headers=auth(token))
    assert client.get("/v1/me", headers=auth(token)).json()["must_change_pw"] is False


def test_admin_ban(client, register, tmp_path, monkeypatch):
    data = register()
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["sperren", data["account_number"]])
    assert client.get("/v1/me", headers=auth(data["session_token"])).status_code == 401
    assert client.post("/v1/login", json={"account_number": data["account_number"], "password": "geheim123"}).status_code == 401
    admin.main(["entsperren", data["account_number"]])
    assert client.post("/v1/login", json={"account_number": data["account_number"], "password": "geheim123"}).status_code == 200


def test_admin_name_and_list(client, register, tmp_path, monkeypatch, capsys):
    data = register(name="Josh")
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["name", data["account_number"], "Josh der Große"])
    admin.main(["liste", "große"])
    out = capsys.readouterr().out
    assert "Josh der Große" in out and data["account_number_display"] in out


def test_errors_are_german_json(client):
    r = client.get("/v1/me")
    assert r.status_code == 401 and r.json() == {"error": "not_logged_in", "message": "Bitte neu anmelden."}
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

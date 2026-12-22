from conftest import auth

from mongo_konten import admin

INSTANCE_A = "fenster-aaaaaaaa"
INSTANCE_B = "fenster-bbbbbbbb"


def ticket(client, token, server="halluzinator.de:7777", instance=INSTANCE_A):
    return client.post("/v1/join-ticket", json={"server": server, "instance": instance}, headers=auth(token))


def official_key(tmp_path, monkeypatch, capsys, *addresses):
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["server-neu", "vps", *(addresses or ("halluzinator.de:7777", "45.81.234.133:7777"))])
    return capsys.readouterr().out.strip().splitlines()[-1]


def test_ticket_redeem_once(client, register):
    data = register(name="Josh")
    r = ticket(client, data["session_token"])
    assert r.status_code == 200 and r.json()["expires_in"] == 60
    t = r.json()["ticket"]
    got = client.post("/v1/tickets/redeem", json={"ticket": t})
    assert got.status_code == 200
    answer = got.json()
    assert {k: answer[k] for k in ("account_number", "display_name", "official_server")} == \
        {"account_number": data["player_id"], "display_name": "Josh", "official_server": False}
    again = client.post("/v1/tickets/redeem", json={"ticket": t})
    assert again.status_code == 403 and again.json()["error"] == "bad_ticket"


def test_ticket_expires(client, register, clock):
    t = ticket(client, register()["session_token"]).json()["ticket"]
    clock.advance(61)
    assert client.post("/v1/tickets/redeem", json={"ticket": t}).status_code == 403


def test_ticket_needs_login(client):
    assert client.post("/v1/join-ticket", json={"server": "x:1", "instance": INSTANCE_A}).status_code == 401


def test_official_server(client, register, tmp_path, monkeypatch, capsys):
    key = official_key(tmp_path, monkeypatch, capsys)
    token = register()["session_token"]
    t = ticket(client, token, server="Halluzinator.de").json()["ticket"]  # Port 7777 ergänzt, Groß/klein egal
    r = client.post("/v1/tickets/redeem", json={"ticket": t}, headers={"X-Server-Key": key})
    assert r.status_code == 200 and r.json()["official_server"] is True


def test_official_server_rejects_ticket_for_other_address(client, register, tmp_path, monkeypatch, capsys):
    """Ein fremder Host bekommt ein Ticket für seine Adresse und versucht es beim offiziellen Server."""
    key = official_key(tmp_path, monkeypatch, capsys)
    token = register()["session_token"]
    t = ticket(client, token, server="boeser-host.de:7777").json()["ticket"]
    r = client.post("/v1/tickets/redeem", json={"ticket": t}, headers={"X-Server-Key": key})
    assert r.status_code == 403 and r.json()["error"] == "wrong_server"


def test_wrong_server_key(client, register):
    t = ticket(client, register()["session_token"]).json()["ticket"]
    r = client.post("/v1/tickets/redeem", json={"ticket": t}, headers={"X-Server-Key": "geraten"})
    assert r.status_code == 403 and r.json()["error"] == "bad_server_key"


def test_second_window_rejected(client, register):
    token = register()["session_token"]
    t = ticket(client, token, instance=INSTANCE_A).json()["ticket"]
    client.post("/v1/tickets/redeem", json={"ticket": t})
    r = ticket(client, token, instance=INSTANCE_B)
    assert r.status_code == 409 and r.json()["error"] == "already_playing"
    # dasselbe Fenster darf neu verbinden (z. B. nach Verbindungsabbruch)
    assert ticket(client, token, instance=INSTANCE_A).status_code == 200


def test_crash_frees_account_after_15_seconds(client, register, clock):
    """Neue Spiele melden sich alle 5 s: Nach einem Absturz ist das Konto schnell wieder frei."""
    token = register()["session_token"]
    t = ticket(client, token, instance=INSTANCE_A).json()["ticket"]
    client.post("/v1/tickets/redeem", json={"ticket": t})
    for _ in range(5):
        r = client.post("/v1/presence", json={"server": "halluzinator.de:7777", "instance": INSTANCE_A, "interval": 5},
                        headers=auth(token))
        assert r.json()["interval"] == 5
        clock.advance(5)
    clock.advance(9)  # 14 s seit dem letzten Herzschlag
    r = ticket(client, token, instance=INSTANCE_B)
    assert r.status_code == 409 and "spätestens 1 s" in r.json()["message"]
    clock.advance(1)
    assert ticket(client, token, instance=INSTANCE_B).status_code == 200


def test_crash_before_first_beat(client, register, clock):
    token = register()["session_token"]
    t = ticket(client, token, instance=INSTANCE_A).json()["ticket"]
    client.post("/v1/tickets/redeem", json={"ticket": t})
    clock.advance(29)
    assert ticket(client, token, instance=INSTANCE_B).status_code == 409
    clock.advance(1)
    assert ticket(client, token, instance=INSTANCE_B).status_code == 200


def test_old_game_beats_every_30_seconds(client, register, clock):
    token = register()["session_token"]
    t = ticket(client, token, instance=INSTANCE_A).json()["ticket"]
    client.post("/v1/tickets/redeem", json={"ticket": t})
    for _ in range(3):  # Herzschläge halten die Anwesenheit
        clock.advance(30)
        client.post("/v1/presence", json={"server": "halluzinator.de:7777", "instance": INSTANCE_A}, headers=auth(token))
    assert ticket(client, token, instance=INSTANCE_B).status_code == 409
    clock.advance(91)  # Absturz: kein Herzschlag mehr
    assert ticket(client, token, instance=INSTANCE_B).status_code == 200


def test_presence_cleared_on_leave(client, register):
    token = register()["session_token"]
    t = ticket(client, token, instance=INSTANCE_A).json()["ticket"]
    client.post("/v1/tickets/redeem", json={"ticket": t})
    client.post("/v1/presence", json={"server": None, "instance": INSTANCE_A}, headers=auth(token))
    assert ticket(client, token, instance=INSTANCE_B).status_code == 200


def test_must_change_password_blocks_join(client, register, tmp_path, monkeypatch, capsys):
    data = register()
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["passwort-reset", data["player_id"]])
    temp = capsys.readouterr().out.split(": ")[1].split()[0]
    token = client.post("/v1/login", json={"username": data["username"], "password": temp}).json()["session_token"]
    r = ticket(client, token)
    assert r.status_code == 403 and r.json()["error"] == "must_change_pw"


def test_admin_server_list_and_remove(client, tmp_path, monkeypatch, capsys):
    key = official_key(tmp_path, monkeypatch, capsys, "halluzinator.de:7777")
    admin.main(["server-liste"])
    assert "vps" in capsys.readouterr().out
    admin.main(["server-entfernen", "vps"])
    assert client.post("/v1/tickets/redeem", json={"ticket": "x"}, headers={"X-Server-Key": key}).json()["error"] == "bad_server_key"

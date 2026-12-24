"""Rekorde zentral (Etappe 6): nur offizielle Server, besser als bisher, Bestenliste je Konto, Namen aktuell."""
from conftest import auth
from test_joining import official_key

from mongo_konten import records


def setup(client, register, tmp_path, monkeypatch, capsys):
    key = official_key(tmp_path, monkeypatch, capsys)
    anna, bert = register(name="Anna"), register(name="Bert")
    return {"X-Server-Key": key}, anna, bert


def rec(*players, value):
    return {"players": [{"account_number": n} for n in players], "value": value}


def post(client, server, **body):
    r = client.post("/v1/server/records", json=body, headers=server)
    assert r.status_code == 200, r.text
    return r.json()


def test_only_official_servers(client, register):
    anna = register(name="Anna")
    body = {"key": "flieger", "record": [rec(anna["player_id"], value=12.0)]}
    assert client.post("/v1/server/records", json=body).status_code == 403
    assert client.post("/v1/server/records", json=body, headers={"X-Server-Key": "x"}).status_code == 403
    assert client.get("/v1/records").json() == {"records": {}, "boards": {}}


def test_record_only_when_better(client, register, tmp_path, monkeypatch, capsys):
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    a, b = anna["player_id"], bert["player_id"]
    first = post(client, server, key="kart", fastest=True, date="2026-12-21", record=[rec(a, value=61.234)])
    assert first["record"]["broken"] and first["record"]["record"] == {"value": 61.23, "name": "Anna", "date": "2026-12-21"}
    # langsamer, gleich schnell (nach Rundung) und doppelt gemeldet: kein neuer Rekord
    for value in (70.0, 61.231, 61.234):
        again = post(client, server, key="kart", fastest=True, record=[rec(b, value=value)])
        assert not again["record"]["broken"] and again["record"]["record"]["name"] == "Anna"
    better = post(client, server, key="kart", fastest=True, record=[rec(b, value=59.0)])
    assert better["record"]["broken"] and better["record"]["old"]["name"] == "Anna"
    assert client.get("/v1/records").json()["records"]["kart"]["name"] == "Bert"


def test_record_per_server_language(client, register, tmp_path, monkeypatch, capsys):
    """Fast Typers meldet je Serversprache unter einem eigenen Schlüssel; der alte bleibt der deutsche."""
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    post(client, server, key="fast_typers", record=[rec(anna["player_id"], value=500)])
    english = post(client, server, key="fast_typers/en", record=[rec(bert["player_id"], value=300)])
    assert english["record"]["broken"] and english["record"]["old"] is None
    found = client.get("/v1/records").json()["records"]
    assert {k: (r["value"], r["name"]) for k, r in found.items()} == {
        "fast_typers": (500, "Anna"), "fast_typers/en": (300, "Bert")}


def test_team_and_ties(client, register, tmp_path, monkeypatch, capsys):
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    a, b = anna["player_id"], bert["player_id"]
    team = post(client, server, key="imbiss", record=[rec(a, b, value=300)])
    assert team["record"]["record"]["name"] == "Anna & Bert"
    tie = post(client, server, key="tasten", record=[rec(a, value=50), rec(b, value=50.001), rec(a, value=10)])
    assert tie["record"]["record"]["name"] == "Anna & Bert" and tie["record"]["record"]["value"] == 50


def test_invalid_values_and_unknown_accounts(client, register, tmp_path, monkeypatch, capsys):
    server, anna, _ = setup(client, register, tmp_path, monkeypatch, capsys)
    for entry in (rec(anna["player_id"], value=0), rec(anna["player_id"], value=1e12),
                  rec("9999 9999 9999 9999", value=5)):
        assert not post(client, server, key="x", record=[entry])["record"]["broken"]
    assert client.get("/v1/records").json()["records"] == {}


def test_board_best_per_account(client, register, tmp_path, monkeypatch, capsys):
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    a, b = anna["player_id"], bert["player_id"]
    r = post(client, server, key="sonar", board=[{"account_number": a, "value": 5}, {"account_number": a, "value": 8},
                                                {"account_number": b, "value": 6}, {"name": "Bot1", "value": 2}])
    assert [(e["name"], e["value"]) for e in r["board"]["board"]] == [("Anna", 8), ("Bert", 6), ("Bot1", 2)]
    assert r["board"]["new"] == [0, 1, 2]
    worse = post(client, server, key="sonar", board=[{"account_number": a, "value": 7}])
    assert worse["board"]["new"] == []
    # Gleichstand: wer zuerst da war, bleibt vorn
    tie = post(client, server, key="sonar", board=[{"account_number": b, "value": 8}])
    assert [e["name"] for e in tie["board"]["board"][:2]] == ["Anna", "Bert"] and tie["board"]["new"] == [1]


def test_board_keeps_ten(client, register, tmp_path, monkeypatch, capsys):
    server, anna, _ = setup(client, register, tmp_path, monkeypatch, capsys)
    post(client, server, key="k", board=[{"name": f"Bot{i}", "value": i} for i in range(1, 15)])
    board = client.get("/v1/records").json()["boards"]["k"]
    assert len(board) == records.BOARD_SIZE and board[0]["name"] == "Bot14"
    low = post(client, server, key="k", board=[{"account_number": anna["player_id"], "value": 1.5}])
    assert low["board"]["new"] == []  # nicht unter den besten zehn


def test_names_follow_account(client, register, tmp_path, monkeypatch, capsys):
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    post(client, server, key="flieger", record=[rec(anna["player_id"], value=40)],
         board=[{"account_number": bert["player_id"], "value": 30}])
    r = client.put("/v1/me/name", json={"display_name": "Annika"}, headers=auth(anna["session_token"]))
    assert r.status_code == 200, r.text
    d = client.request("DELETE", "/v1/me", json={"password": "geheim123"}, headers=auth(bert["session_token"]))
    assert d.status_code == 200
    data = client.get("/v1/records").json()
    assert data["records"]["flieger"]["name"] == "Annika"
    assert data["boards"]["flieger"][0]["name"] == records.DELETED_NAME

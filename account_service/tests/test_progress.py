"""Fortschritt im Dienst: Ergebnisse vom offiziellen Server, genau einmal, /me, /pass, Getragenes."""
from conftest import auth
from test_joining import official_key

from mongo_konten import admin, config
from mongo_konten.rules import battle_pass as bp

CFG = bp.load(config.REPO_ROOT / "assets" / "battle_pass.json")


def round_body(key, *players, minigame="flieger", seconds=150.0, team=False):
    return {"round_key": key, "kind": "round", "minigame": minigame, "team_round": team, "seconds": seconds,
            "players": [{"account_number": n, "place": place, "points": pts} for n, place, pts in players]}


def setup(client, register, tmp_path, monkeypatch, capsys):
    key = official_key(tmp_path, monkeypatch, capsys)
    anna, bert = register(name="Anna"), register(name="Bert")
    return {"X-Server-Key": key}, anna, bert


def me(client, account):
    return client.get("/v1/me", headers=auth(account["session_token"])).json()["progress"]


def test_new_account_has_start_items(client, register):
    data = register()
    p = client.get("/v1/me", headers=auth(data["session_token"])).json()["progress"]
    assert p["counts"]["rounds"] == 0 and p["pass"] == {"xp": 0, "tier": 0, "coins": 0, "earned": 0}
    assert "partyhut" in p["unlocked"] or p["unlocked"], "Startstücke fehlen"
    assert "last_round" not in p


def test_round_counts_once(client, register, tmp_path, monkeypatch, capsys):
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    body = round_body("s1:1", (anna["account_number"], 1, 10), (bert["account_number"], 2, 7), ("", 3, 0))
    r = client.post("/v1/server/results", json=body, headers=server)
    assert r.status_code == 200, r.text
    players = r.json()["players"]
    assert set(players) == {anna["account_number"], bert["account_number"]}
    a = me(client, anna)
    assert a["counts"]["rounds"] == 1 and a["counts"]["wins"] == 1 and a["minigame_wins"] == {"flieger": 1}
    assert a["pass"]["xp"] == bp.round_xp(10, True, 150, CFG)
    b = me(client, bert)
    assert b["counts"]["wins"] == 0 and b["counts"]["last_places"] == 0  # Gast war Letzter
    assert b["pass"]["xp"] == bp.round_xp(7, False, 150, CFG)
    # Neusenden nach Netzfehler: zählt nicht noch einmal
    again = client.post("/v1/server/results", json=body, headers=server)
    assert again.status_code == 200 and again.json()["players"][anna["account_number"]]["fresh"] == []
    assert me(client, anna)["pass"]["xp"] == a["pass"]["xp"] and me(client, anna)["counts"]["rounds"] == 1


def test_only_official_servers_report(client, register):
    anna = register(name="Anna")
    body = round_body("x", (anna["account_number"], 1, 10), ("", 2, 0))
    assert client.post("/v1/server/results", json=body).status_code == 403
    r = client.post("/v1/server/results", json=body, headers={"X-Server-Key": "geraten"})
    assert r.status_code == 403 and r.json()["error"] == "not_official"
    assert me(client, anna)["counts"]["rounds"] == 0


def test_lonely_round_and_unknown_accounts(client, register, tmp_path, monkeypatch, capsys):
    server, anna, _ = setup(client, register, tmp_path, monkeypatch, capsys)
    r = client.post("/v1/server/results", json=round_body("k", (anna["account_number"], 1, 10)), headers=server)
    assert r.status_code == 200 and me(client, anna)["counts"]["rounds"] == 0
    r = client.post("/v1/server/results", json=round_body("k2", ("9999999999999999", 1, 10), ("", 2, 0)),
                    headers=server)
    assert r.status_code == 200 and r.json()["players"] == {}


def test_tiers_and_fresh(client, register, tmp_path, monkeypatch, capsys):
    """Runden bis Stufe 2: Münzen aus Stufe 1, Rote Wollmütze aus Stufe 2, beides in fresh gemeldet."""
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    fresh = []
    for i in range(50):
        body = round_body(f"r{i}", (anna["account_number"], 1, 10), (bert["account_number"], 2, 7), seconds=0)
        fresh += client.post("/v1/server/results", json=body, headers=server).json()["players"][anna["account_number"]]["fresh"]
        if me(client, anna)["pass"]["tier"] >= 2:
            break
    # Pass-Stücke kommen als Stufe (wie im Spiel: Feier im Battle-Pass-Fenster, keine eigene Meldung)
    assert "battle_pass:1" in fresh and "battle_pass:2" in fresh and "wollmuetze_rot" not in fresh
    assert "wollmuetze_rot" in me(client, anna)["unlocked"]
    assert "propellermuetze" in fresh  # Erfolg (Flieger gewonnen) wird normal gemeldet
    p = client.get("/v1/pass", headers=auth(anna["session_token"])).json()
    assert p["tier"] == 2 and p["coins"] == 50 and p["tiers"] == 40 and p["rewards"]["2"] == "wollmuetze_rot"
    assert p["progress"] == bp.progress(p["xp"], CFG)


def test_match(client, register, tmp_path, monkeypatch, capsys):
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    body = {"round_key": "s1:match", "kind": "match", "players": [
        {"account_number": bert["account_number"], "total": 5, "played": True},
        {"account_number": anna["account_number"], "total": 20, "played": True},
        {"account_number": "", "total": 1, "played": True}]}
    assert client.post("/v1/server/results", json=body, headers=server).status_code == 200
    assert client.post("/v1/server/results", json=body, headers=server).status_code == 200
    a, b = me(client, anna), me(client, bert)
    assert a["counts"]["matches"] == 1 and a["counts"]["match_wins"] == 1
    assert a["pass"]["xp"] == bp.match_xp(True, CFG)
    assert b["counts"]["matches"] == 1 and b["counts"]["match_wins"] == 0
    # Wer gerade erst dazugekommen ist (keine Runde gespielt), bekommt keine Partie
    late = register(name="Carl")
    body = {"round_key": "s2:match", "kind": "match", "players": [
        {"account_number": late["account_number"], "total": 0, "played": False},
        {"account_number": anna["account_number"], "total": 3, "played": True}]}
    client.post("/v1/server/results", json=body, headers=server)
    assert me(client, late)["counts"]["matches"] == 0


def test_events_tung_hits(client, register, tmp_path, monkeypatch, capsys):
    server, anna, _ = setup(client, register, tmp_path, monkeypatch, capsys)
    fresh = []
    for i in range(25):
        body = {"event_key": f"e{i}", "account_number": anna["account_number"], "key": "tung_hits", "amount": 1}
        r = client.post("/v1/server/events", json=body, headers=server)
        assert r.status_code == 200
        fresh += r.json()["players"][anna["account_number"]]["fresh"]
    client.post("/v1/server/events", json=body, headers=server)  # dieselbe Meldung noch einmal
    assert me(client, anna)["counts"]["tung_hits"] == 25 and fresh == ["triple_t"]
    bad = {"event_key": "z", "account_number": anna["account_number"], "key": "rounds", "amount": 5}
    assert client.post("/v1/server/events", json=bad, headers=server).status_code == 422


def test_equipped_and_worn(client, register):
    anna = register(name="Anna")
    unlocked = me(client, anna)["unlocked"]
    start = unlocked[0]
    from mongo_konten.rules import catalog
    cat = catalog.load(config.REPO_ROOT / "assets")
    slot = cat[start].slot
    r = client.put("/v1/me/equipped", json={"equipped": {slot: start, "face": "triple_t", "hair": "gibtsnicht"}},
                   headers=auth(anna["session_token"]))
    assert r.status_code == 200 and r.json()["equipped"] == {slot: start}
    w = client.get(f"/v1/server/worn/{anna['account_number']}")
    assert w.status_code == 200 and w.json()["equipped"] == {slot: start}
    assert client.get("/v1/server/worn/1234").status_code == 404
    assert client.put("/v1/me/equipped", json={"equipped": {}}).status_code == 401


def test_redeem_brings_progress(client, register):
    anna = register(name="Anna")
    t = client.post("/v1/join-ticket", json={"server": "x:1", "instance": "fenster-aaaaaaaa"},
                    headers=auth(anna["session_token"])).json()["ticket"]
    got = client.post("/v1/tickets/redeem", json={"ticket": t}).json()
    assert got["equipped"] == {} and got["unlocked"] == me(client, anna)["unlocked"]


def test_admin_unlock_and_reset(client, register, tmp_path, monkeypatch, capsys):
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    admin.main(["freischalten", anna["account_number"], "triple_t"])
    assert "triple_t" in me(client, anna)["unlocked"]
    client.post("/v1/server/results", json=round_body("q", (anna["account_number"], 1, 10),
                                                      (bert["account_number"], 2, 0)), headers=server)
    admin.main(["fortschritt", anna["account_number"]])
    assert "Pass-Stufe 0" in capsys.readouterr().out
    admin.main(["fortschritt-reset", anna["account_number"]])
    p = me(client, anna)
    assert p["counts"]["rounds"] == 0 and "triple_t" not in p["unlocked"]


def test_delete_removes_progress(client, register, tmp_path, monkeypatch, capsys):
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    client.post("/v1/server/results", json=round_body("q", (anna["account_number"], 1, 10),
                                                      (bert["account_number"], 2, 0)), headers=server)
    r = client.request("DELETE", "/v1/me", json={"password": "geheim123"}, headers=auth(anna["session_token"]))
    assert r.status_code == 200
    r = client.post("/v1/server/results", json=round_body("q2", (anna["account_number"], 1, 10),
                                                          (bert["account_number"], 2, 0)), headers=server)
    assert anna["account_number"] not in r.json()["players"]

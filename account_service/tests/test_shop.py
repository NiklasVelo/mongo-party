import sqlite3

from conftest import auth

from mongo_konten import admin


import pytest

from mongo_konten import rotation


@pytest.fixture(autouse=True)
def everything_on_offer(monkeypatch):
    """Diese Tests prüfen Kaufen, nicht die Rotation: alles ist im Angebot."""
    monkeypatch.setattr(rotation, "DAILY", 1000)
    rotation._selection.cache_clear()
    yield
    rotation._selection.cache_clear()


def coins(tmp_path, monkeypatch, number, delta):
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["muenzen", number, f"{delta:+d}"])


def test_offer_lists_shop_pieces_with_price(client, register):
    data = client.get("/v1/shop", headers=auth(register()["session_token"])).json()
    assert data["coins"] == 0
    items = {i["id"]: i for i in data["items"]}
    assert items["raeubermaske"]["price"] == 600 and items["raeubermaske"]["owned"] is False
    assert items["skimaske"]["price"] == 300
    assert all(i["price"] in (150, 300, 600, 1200) for i in items.values())
    assert "partyhut" not in items  # Startstück, nicht im Shop


def test_buy(client, register, tmp_path, monkeypatch):
    acc = register()
    token = acc["session_token"]
    coins(tmp_path, monkeypatch, acc["account_number"], 700)
    r = client.post("/v1/shop/buy", json={"item": "raeubermaske", "price": 600}, headers=auth(token))
    assert r.status_code == 200 and r.json()["coins"] == 100 and r.json()["bought"] == "raeubermaske"
    me = client.get("/v1/me", headers=auth(token)).json()["progress"]
    assert "raeubermaske" in me["unlocked"] and me["pass"]["coins"] == 100
    # tragen geht jetzt
    eq = client.put("/v1/me/equipped", json={"equipped": {"face": "raeubermaske"}}, headers=auth(token)).json()
    assert eq["equipped"] == {"face": "raeubermaske"}
    db = sqlite3.connect(tmp_path / "konten.db")
    assert db.execute("SELECT delta, reason, balance FROM coin_ledger ORDER BY id").fetchall() == [(700, "admin", 700), (-600, "shop", 100)]
    assert db.execute("SELECT item, price FROM purchases").fetchall() == [("raeubermaske", 600)]


def test_not_enough_coins(client, register, tmp_path, monkeypatch):
    acc = register()
    coins(tmp_path, monkeypatch, acc["account_number"], 100)
    r = client.post("/v1/shop/buy", json={"item": "skimaske", "price": 300}, headers=auth(acc["session_token"]))
    assert r.status_code == 402 and r.json()["error"] == "not_enough_coins" and "200" in r.json()["message"]
    assert client.get("/v1/shop", headers=auth(acc["session_token"])).json()["coins"] == 100


def test_double_buy_and_wrong_price(client, register, tmp_path, monkeypatch):
    acc = register()
    token = acc["session_token"]
    coins(tmp_path, monkeypatch, acc["account_number"], 1000)
    assert client.post("/v1/shop/buy", json={"item": "skimaske", "price": 150}, headers=auth(token)).json()["error"] == "price_changed"
    assert client.post("/v1/shop/buy", json={"item": "skimaske", "price": 300}, headers=auth(token)).status_code == 200
    r = client.post("/v1/shop/buy", json={"item": "skimaske", "price": 300}, headers=auth(token))
    assert r.status_code == 409 and r.json()["error"] == "already_owned"
    assert client.get("/v1/shop", headers=auth(token)).json()["coins"] == 700


def test_not_buyable(client, register, tmp_path, monkeypatch):
    acc = register()
    coins(tmp_path, monkeypatch, acc["account_number"], 5000)
    for item in ("partyhut", "grinsemaske", "gibtsnicht"):  # Start, Battle Pass, unbekannt
        r = client.post("/v1/shop/buy", json={"item": item, "price": 150}, headers=auth(acc["session_token"]))
        assert r.status_code == 404, item


def test_shop_pieces_not_unlocked_by_playing(client, register):
    """Shop-Stücke gibt es nur noch im Shop, nicht mehr über die alte Ersatzbedingung."""
    me = client.get("/v1/me", headers=auth(register()["session_token"])).json()["progress"]
    assert "raeubermaske" not in me["unlocked"]


def test_shop_needs_login(client):
    assert client.get("/v1/shop").status_code == 401

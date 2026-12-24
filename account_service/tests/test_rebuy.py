"""Neukauf nach dem Zurücksetzen durch den Admin (Migration 014): Der alte Kauf bleibt als Nachweis stehen,
sperrt aber den nächsten nicht mehr. Bezahlt wird je Stück und Stand höchstens einmal."""
from concurrent.futures import ThreadPoolExecutor

import pytest
from conftest import auth, make_client
from test_bestand import NOW, TOKEN, old_db  # noqa: F401  (old_db ist eine Fixture)
from test_joining import official_key
from test_progress import round_body
from test_shop import everything_on_offer  # noqa: F401  (gilt von selbst für alle Tests hier)

from mongo_konten import admin, admin_api, db, origins

ITEM, PRICE = "raeubermaske", 600


@pytest.fixture
def path(tmp_path, monkeypatch):
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    return tmp_path / "konten.db"


def rows(path, sql, *args) -> list[tuple]:
    conn = db.connect(path)
    try:
        return [tuple(r) for r in conn.execute(sql, args)]
    finally:
        conn.close()


def purchases(path) -> list[tuple]:
    return rows(path, "SELECT id, account_id, item, price, at, reset_at FROM purchases ORDER BY id")


def buy(client, token, item=ITEM, price=PRICE):
    return client.post("/v1/shop/buy", json={"item": item, "price": price}, headers=auth(token))


def coins(client, token) -> int:
    return client.get("/v1/shop", headers=auth(token)).json()["coins"]


def bought_then_reset(client, register, clock, path, reset=lambda pid: admin.main(["fortschritt-reset", pid])):
    acc = register()
    admin.main(["muenzen", acc["player_id"], "+700"])
    assert buy(client, acc["session_token"]).status_code == 200
    clock.advance(60)
    reset(acc["player_id"])
    clock.advance(60)
    return acc["player_id"], acc["session_token"]


def test_buy_again_after_reset(client, register, clock, path):
    pid, token = bought_then_reset(client, register, clock, path)
    assert coins(client, token) == 0
    admin.main(["muenzen", pid, "+1000"])
    r = buy(client, token)
    assert r.status_code == 200 and r.json()["coins"] == 400 and r.json()["bought"] == ITEM
    assert ITEM in client.get("/v1/me", headers=auth(token)).json()["progress"]["unlocked"]
    # Beide Käufe stehen da, der alte als zurückgesetzt; die Herkunft zeigt auf den neuen
    t = clock.t
    assert purchases(path) == [(1, 1, ITEM, 600, t - 120, t - 60), (2, 1, ITEM, 600, t, None)]
    assert rows(path, "SELECT delta FROM coin_ledger WHERE reason = 'shop'") == [(-600,), (-600,)]
    assert rows(path, "SELECT source, ref FROM unlock_origins WHERE item = ?", ITEM) == [("coins", "2")]
    # und noch einmal von vorn
    admin.main(["fortschritt-reset", pid])
    admin.main(["muenzen", pid, "+600"])
    assert buy(client, token).status_code == 200
    assert [p[5] is None for p in purchases(path)] == [False, False, True]


def test_reset_in_portal(client, register, clock, path):
    """Der zweite Weg zum Zurücksetzen: die Admin-API."""
    def reset(pid):
        conn = db.connect(path)
        try:
            admin_api.progress_reset(pid, conn)
        finally:
            conn.close()
    pid, token = bought_then_reset(client, register, clock, path, reset)
    admin.main(["muenzen", pid, "+600"])
    assert buy(client, token).status_code == 200
    assert len(purchases(path)) == 2


@pytest.mark.parametrize("parallel", [False, True])
def test_repeated_request_pays_once(client, register, clock, path, parallel):
    pid, token = bought_then_reset(client, register, clock, path)
    admin.main(["muenzen", pid, "+5000"])
    if parallel:
        with ThreadPoolExecutor(max_workers=8) as pool:
            answers = list(pool.map(lambda _: buy(client, token), range(8)))
    else:
        answers = [buy(client, token) for _ in range(3)]
    codes = sorted(r.status_code for r in answers)
    assert codes == [200] + [409] * (len(answers) - 1)
    assert {r.json()["error"] for r in answers if r.status_code == 409} == {"already_owned"}
    assert coins(client, token) == 4400 and len(purchases(path)) == 2


def test_not_enough_coins_after_reset(client, register, clock, path):
    pid, token = bought_then_reset(client, register, clock, path)
    admin.main(["muenzen", pid, "+599"])
    before = purchases(path)
    r = buy(client, token)
    assert r.status_code == 402 and r.json()["error"] == "not_enough_coins"
    assert coins(client, token) == 599 and purchases(path) == before
    assert ITEM not in client.get("/v1/me", headers=auth(token)).json()["progress"]["unlocked"]


def test_others_keep_their_purchase(client, register, clock, path):
    bert = register(name="Bert")
    admin.main(["muenzen", bert["player_id"], "+2000"])
    assert buy(client, bert["session_token"]).status_code == 200
    bought_then_reset(client, register, clock, path)
    r = buy(client, bert["session_token"])
    assert r.status_code == 409 and r.json()["error"] == "already_owned"
    assert coins(client, bert["session_token"]) == 1400
    assert [(p[1], p[5] is None) for p in purchases(path)] == [(1, True), (2, False)]


def test_reset_purchase_is_no_evidence(client, register, clock, path):
    """Nach dem Zurücksetzen von Hand freigeschaltet: Der alte Kauf erklärt das Stück nicht mehr."""
    pid, _ = bought_then_reset(client, register, clock, path)
    admin.main(["freischalten", pid, ITEM])
    conn = db.connect(path)
    conn.execute("DELETE FROM unlock_origins")  # wie nach einem Zwischenlauf des alten Dienstes
    conn.close()
    admin.main(["muenzen", pid, "+1"])
    assert rows(path, "SELECT source FROM unlock_origins WHERE item = ?", ITEM) == [("admin",)]


def test_paid_but_missing_is_handed_out_free(client, register, clock, path):
    """Gültiger Kauf ohne Zurücksetzen, Stück trotzdem weg: aushändigen statt Fehler oder zweiter Zahlung."""
    acc = register()
    admin.main(["muenzen", acc["player_id"], "+700"])
    assert buy(client, acc["session_token"]).status_code == 200
    conn = db.connect(path)
    conn.execute("DELETE FROM progress")
    conn.close()
    r = buy(client, acc["session_token"])
    assert r.status_code == 200 and r.json()["coins"] == 0 and r.json()["bought"] == ITEM
    assert ITEM in client.get("/v1/me", headers=auth(acc["session_token"])).json()["progress"]["unlocked"]
    assert len(purchases(path)) == 1


def test_resets_before_the_migration(old_db, tmp_path, monkeypatch):  # noqa: F811
    """Altbestand: Wer vor Migration 014 zurückgesetzt wurde, kann auch wieder kaufen. Alle Käufe bleiben."""
    monkeypatch.setenv("MONGO_KONTEN_DB", str(old_db))
    conn = db.connect(old_db)
    bought = [(41, 5, "skimaske", NOW - 300), (42, 5, ITEM, NOW - 100), (43, 2, ITEM, NOW - 300)]
    conn.executemany("INSERT INTO purchases (id, account_id, item, price, at) VALUES (?, ?, ?, 600, ?)", bought)
    # Emil zweimal zurückgesetzt (Protokoll mit Spieler-ID), Bert einmal (vor Migration 008: mit Kontonummer)
    conn.executemany("INSERT INTO audit (at, actor, action, detail) VALUES (?, 'admin', 'progress_reset', ?)",
                     [(NOW - 200, "00000000000000e5"), (NOW - 150, "00000000000000e5"), (NOW - 90, "1000000000000022")])
    conn.execute("DELETE FROM progress WHERE account_id = 2")
    conn.close()
    client = make_client(tmp_path, test_mode=False)
    assert rows(old_db, "SELECT id, reset_at, refunded_at FROM purchases ORDER BY id") == [
        (31, None, None), (32, None, NOW - 230), (41, NOW - 200, None), (42, None, None), (43, NOW - 90, None)]
    assert coins(client, TOKEN) == 1234  # Anna wurde nie zurückgesetzt und besitzt ihr Stück weiter
    assert buy(client, TOKEN).json()["error"] == "already_owned"
    token = client.post("/v1/login", json={"account_number": "1000000000000022", "password": "geheim123"}).json()["session_token"]
    admin.main(["muenzen", "00000000000000b2", "+600"])
    assert buy(client, token).status_code == 200
    conn = db.connect(old_db)
    assert origins.of_account(conn, 1)[ITEM]["ref"] == "31"
    conn.close()


def test_pass_and_achievements_again_after_reset(client, register, clock, path, tmp_path, monkeypatch, capsys):
    """Pass-Stufen und Erfolge haben keine solche Sperre: Sie lassen sich nach dem Zurücksetzen neu erspielen."""
    server = {"X-Server-Key": official_key(tmp_path, monkeypatch, capsys)}
    anna, bert = register(name="Anna"), register(name="Bert")

    def play(prefix):
        for i in range(50):
            r = client.post("/v1/server/results", headers=server,
                            json=round_body(f"{prefix}{i}", (anna["player_id"], 1, 10), (bert["player_id"], 2, 7)))
            assert r.status_code == 200
        got = {i: s for i, s in rows(path, "SELECT item, source FROM unlock_origins WHERE account_id = 1")}
        assert got["wollmuetze_rot"] == "pass" and got["propellermuetze"] == "achievement"
        return got, coins(client, anna["session_token"])

    first = play("a")
    admin.main(["fortschritt-reset", anna["player_id"]])
    assert rows(path, "SELECT * FROM unlock_origins WHERE account_id = 1") == []
    assert play("b") == first

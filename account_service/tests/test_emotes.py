"""Freischaltbare Emotes: Katalog, Migration alter Stände (Version 1), Belegung des Emote-Rads, Kauf, Erfolg.
Gleiche Fälle wie tools/emote_freischalten_test.gd im Spiel."""
import json
import sqlite3

import pytest
from conftest import auth
from test_progress import me, round_body, setup

from mongo_konten import config, db, rotation
from mongo_konten.rules import battle_pass as bp
from mongo_konten.rules import catalog, stats

ASSETS = config.REPO_ROOT / "assets"
CFG = bp.load(ASSETS / "battle_pass.json")
CAT = catalog.load(ASSETS)
EMOTES = {cid: c for cid, c in CAT.items() if c.is_emote}
START = sorted(cid for cid, c in EMOTES.items() if c.unlock_type == "start")


@pytest.fixture(autouse=True)
def everything_on_offer(monkeypatch):
    monkeypatch.setattr(rotation, "DAILY", 1000)
    rotation._selection.cache_clear()
    yield
    rotation._selection.cache_clear()


def put_wheel(client, account, wheel):
    return client.put("/v1/me/emotes", json={"wheel": wheel}, headers=auth(account["session_token"]))


def emote_of(kind: str, source: str | None = None) -> str:
    return sorted(cid for cid, c in EMOTES.items() if c.unlock_type == kind and (source is None or c.source == source))[0]


# --- Katalog ---------------------------------------------------------------------------------

def test_catalog_has_all_emotes_with_rarity():
    files = list((ASSETS / "emotes").glob("*.json"))
    # Emotes zu einem Kosmetikstück (Klavier) kennt der Dienst nicht: nichts freizuschalten, nichts zu speichern
    worn = [f for f in files if json.loads(f.read_text(encoding="utf-8"))["source"] == "worn"]
    assert [f.stem for f in worn] == ["klavier"] and "klavier" not in CAT
    files = [f for f in files if f not in worn]
    assert len(EMOTES) == len(files) > 0
    for c in EMOTES.values():
        assert c.slot == catalog.EMOTE_SLOT and c.rarity in ("common", "rare", "epic", "legendary"), c.id
        assert c.source in ("start", "pass", "shop", "earned"), c.id
    cosmetic_ids = {f.stem for f in (ASSETS / "kosmetik").glob("*.json")}
    assert not cosmetic_ids & {f.stem for f in files}, "Emote heißt wie eine Kosmetik"
    assert 3 <= len(START) <= 8, "ein paar Grund-Emotes von Anfang an, damit das Rad nie leer ist"
    assert set(stats.LEGACY_EMOTES) <= set(EMOTES), "alte Emote-Kennungen dürfen nie verschwinden"


def test_legacy_list_matches_game():
    game = (config.REPO_ROOT / "core" / "cosmetics" / "cosmetic_stats.gd").read_text(encoding="utf-8")
    block = game.split("const LEGACY_EMOTES: Array[String] = [", 1)[1].split("]", 1)[0]
    assert sorted(json.loads("[" + block.replace("\n", " ").replace("\t", "") + "]")) == sorted(stats.LEGACY_EMOTES)
    assert f"const WHEEL_SLOTS := {stats.WHEEL_SLOTS}" in game
    block = game.split("const REVOKED_EMOTES: Array[String] = [", 1)[1].split("]", 1)[0]
    assert sorted(json.loads("[" + block + "]")) == sorted(stats.REVOKED_EMOTES)
    assert f"const VERSION := {stats.VERSION}" in game
    assert "const FORMER_WIN_EMOTES := { %s }" % ", ".join(
        f'"{k}": {v}' for k, v in stats.FORMER_WIN_EMOTES.items()) in game


# --- Neue Konten und Migration ---------------------------------------------------------------------

def test_new_account_only_has_start_emotes(client, register):
    p = me(client, register())
    owned = [cid for cid in p["unlocked"] if cid in EMOTES]
    assert sorted(owned) == START
    assert p["version"] == stats.VERSION and p["emote_wheel"] == []


KEPT = sorted(set(stats.LEGACY_EMOTES) - set(stats.REVOKED_EMOTES))


def test_old_progress_keeps_all_emotes(client, register, tmp_path):
    """Stand von vorher (version 1): Damals waren alle Emotes frei, also bleiben sie es (außer den entzogenen)."""
    acc = register()
    conn = sqlite3.connect(tmp_path / "konten.db")
    account_id = conn.execute("SELECT id FROM accounts").fetchone()[0]
    old = {"version": 1, "counts": {"rounds": 3}, "unlocked": ["partyhut"], "equipped": {"hair": "partyhut"}}
    conn.execute("INSERT INTO progress (account_id, data, updated_at) VALUES (?, ?, 0)", (account_id, json.dumps(old)))
    conn.commit()
    p = me(client, acc)
    assert set(KEPT) <= set(p["unlocked"]) and "partyhut" in p["unlocked"]
    assert not set(stats.REVOKED_EMOTES) & set(p["unlocked"])
    assert p["counts"]["rounds"] == 3 and p["equipped"] == {"hair": "partyhut"} and p["version"] == stats.VERSION
    # Gespeichert als neue Version bleibt alles da, auch nach erneutem Laden
    assert put_wheel(client, acc, ["tanzen"]).status_code == 200
    stored = json.loads(conn.execute("SELECT data FROM progress").fetchone()[0])
    assert stored["version"] == stats.VERSION and set(KEPT) <= set(stored["unlocked"])
    assert me(client, acc)["emote_wheel"][0] == "tanzen"


def test_normalize_versions():
    assert not set(stats.LEGACY_EMOTES) & set(stats.normalize(None, CFG)["unlocked"])
    assert not set(stats.LEGACY_EMOTES) & set(stats.normalize({}, CFG)["unlocked"])
    assert not set(stats.LEGACY_EMOTES) & set(stats.normalize({"version": 2}, CFG)["unlocked"])
    assert not set(stats.LEGACY_EMOTES) & set(stats.normalize({"version": True}, CFG)["unlocked"])
    assert sorted(stats.normalize({"version": 1}, CFG)["unlocked"]) == KEPT


def test_revoked_emotes_are_taken_from_everyone():
    """Version 3: alles außer den Basis-Emotes wird entzogen, auch vom Rad."""
    for cid in stats.REVOKED_EMOTES:
        assert EMOTES[cid].source in ("pass", "shop", "earned"), cid
    assert sorted(set(EMOTES) - set(stats.REVOKED_EMOTES)) == START, "nur die Basis-Emotes bleiben"
    old = {"version": 2, "unlocked": ["winken", "pissen", "wurm", "partyhut"],
           "emote_wheel": ["pissen", "winken", "haufen", "tanzen"]}
    data = stats.normalize(old, CFG)
    assert data["unlocked"] == ["winken", "partyhut"]
    assert data["emote_wheel"][:4] == ["", "winken", "", "tanzen"]
    assert stats.normalize({"version": 2, "emote_wheel": ["rauchen"]}, CFG)["emote_wheel"] == []
    # Danach (Version 3, z. B. neu gekauft) bleibt es
    again = stats.normalize({**data, "unlocked": data["unlocked"] + ["pissen"]}, CFG)
    assert "pissen" in again["unlocked"] and stats.normalize(again, CFG) == again
    # Später dazugekommene Emotes (Bengalo) stehen in der Liste, ein Kauf ab Version 3 bleibt trotzdem
    bought = stats.normalize({"version": 4, "unlocked": ["winken", "bengalo"], "emote_wheel": ["bengalo"]}, CFG)
    assert "bengalo" in bought["unlocked"] and bought["emote_wheel"][:1] == ["bengalo"]


def test_former_win_emotes_are_in_shop_and_kept():
    """Version 4: Kopfstand gibt es im Shop (selten, wie Six Seven); wer vorher 5 Siege hatte, behält ihn."""
    for cid in stats.FORMER_WIN_EMOTES:
        c = EMOTES[cid]
        assert c.source == "shop" and c.unlock_type == "shop" and c.price == EMOTES["six_seven"].price, cid
        assert c.rarity == "rare", cid
    assert EMOTES["salto"].source == "earned" and EMOTES["salto"].unlock_type == "different_wins"
    for version in (1, 2, 3):
        done = stats.normalize({"version": version, "counts": {"wins": 5}, "unlocked": ["winken"]}, CFG)
        assert "kopfstand" in done["unlocked"] and done["version"] == stats.VERSION, version
        assert "kopfstand" not in stats.normalize({"version": version, "counts": {"wins": 4}}, CFG)["unlocked"]
        assert stats.normalize(done, CFG) == done
    # Danach zählen Siege nicht mehr: nur noch kaufen
    fresh = stats.normalize({"version": stats.VERSION, "counts": {"wins": 50}}, CFG)
    assert "kopfstand" not in fresh["unlocked"] and not stats.is_unlocked(EMOTES["kopfstand"], fresh)
    assert "kopfstand" not in stats.normalize({"counts": {"wins": 50}}, CFG)["unlocked"]
    kept = stats.normalize({"version": 3, "unlocked": ["kopfstand"]}, CFG)
    assert stats.is_unlocked(EMOTES["kopfstand"], kept)


def test_revoked_purchases_are_refunded(client, register, tmp_path):
    """007_emotes_entziehen.sql: Käufe entzogener Emotes werden erstattet und gelöscht."""
    buyer, other = register(name="Kaeufer"), register(name="Andere")
    path = tmp_path / "konten.db"
    conn = sqlite3.connect(path)
    ids = dict(conn.execute("SELECT display_name, id FROM accounts").fetchall())
    conn.execute("DELETE FROM progress")
    for name, coins_left in (("Kaeufer", 50), ("Andere", 70)):
        data = {"version": 2, "unlocked": ["winken", "wurm", "pissen", "six_seven"], "emote_wheel": ["wurm", "winken"],
                "pass": {"xp": 0, "tier": 0, "coins": coins_left, "earned": 0}}
        conn.execute("INSERT INTO progress (account_id, data, updated_at) VALUES (?, ?, 0)", (ids[name], json.dumps(data)))
    for item, price in (("wurm", 300), ("pissen", 600), ("six_seven", 300)):
        conn.execute("INSERT INTO purchases (account_id, item, price, at) VALUES (?, ?, ?, 0)", (ids["Kaeufer"], item, price))
    conn.commit()
    # Nur 007 noch einmal (die späteren Migrationen sind nicht wiederholbar)
    conn.executescript((db.MIGRATIONS / "007_emotes_entziehen.sql").read_text())
    conn.close()
    conn = sqlite3.connect(path)
    assert conn.execute("SELECT COUNT(*) FROM purchases").fetchone()[0] == 0
    ledger = conn.execute("SELECT account_id, delta, reason, balance FROM coin_ledger").fetchall()
    assert ledger == [(ids["Kaeufer"], 1200, "refund", 1250)]
    p = me(client, buyer)
    assert p["pass"]["coins"] == 1250 and "six_seven" not in p["unlocked"]
    assert not set(stats.REVOKED_EMOTES) & set(p["unlocked"]) and p["emote_wheel"][:2] == ["", "winken"]
    q = me(client, other)
    assert q["pass"]["coins"] == 70 and not set(stats.REVOKED_EMOTES) & set(q["unlocked"])


def test_migration_gives_accounts_without_progress_the_old_emotes(client, register, tmp_path):
    """006_emotes.sql: Konten ohne Fortschritt (vor dem Update angelegt, nie gespielt) gelten als alter Stand."""
    old, fresh = register(name="Alt"), register(name="Neu")
    path = tmp_path / "konten.db"
    conn = sqlite3.connect(path)
    conn.execute("DELETE FROM progress")
    old_id = conn.execute("SELECT id FROM accounts WHERE display_name = 'Alt'").fetchone()[0]
    conn.commit()
    # Nur „Alt“ gab es vor dem Update: „Neu“ wird erst danach angelegt (hier: Zeile nach der Migration löschen).
    # 006 und 007 noch einmal einspielen (die späteren Migrationen sind nicht wiederholbar).
    for name in ("006_emotes.sql", "007_emotes_entziehen.sql"):
        conn.executescript((db.MIGRATIONS / name).read_text())
    conn.close()
    conn = sqlite3.connect(path)
    conn.execute("DELETE FROM progress WHERE account_id != ?", (old_id,))
    conn.commit()
    assert set(KEPT) <= set(me(client, old)["unlocked"])
    assert not set(stats.LEGACY_EMOTES) - set(START) & set(me(client, fresh)["unlocked"])


# --- Emote-Rad --------------------------------------------------------------------------------

def test_wheel_only_takes_unlocked_emotes(client, register):
    acc = register()
    locked = emote_of("shop", "shop")
    r = put_wheel(client, acc, [START[1], locked, START[1], "partyhut", "gibtsnicht", START[0]])
    assert r.status_code == 200, r.text
    wheel = r.json()["emote_wheel"]
    assert len(wheel) == stats.WHEEL_SLOTS
    assert wheel[:6] == [START[1], "", "", "", "", START[0]] and not any(wheel[6:])
    assert me(client, acc)["emote_wheel"] == wheel
    # Leeres Rad = wieder von selbst belegen
    assert put_wheel(client, acc, []).json()["emote_wheel"] == []
    assert put_wheel(client, acc, [""] * 16).json()["emote_wheel"] == []
    assert put_wheel(client, acc, ["x"] * 17).status_code == 422
    assert put_wheel(client, acc, [START[0]]).status_code == 200
    assert client.put("/v1/me/emotes", json={"wheel": []}).status_code == 401


def test_bought_emote_lands_on_wheel(client, register, tmp_path, monkeypatch):
    from test_shop import coins
    acc = register()
    item = emote_of("shop", "shop")
    price = EMOTES[item].price
    coins(tmp_path, monkeypatch, acc["player_id"], price)
    put_wheel(client, acc, [START[0]])
    r = client.post("/v1/shop/buy", json={"item": item, "price": price}, headers=auth(acc["session_token"]))
    assert r.status_code == 200, r.text
    p = me(client, acc)
    assert item in p["unlocked"] and p["emote_wheel"][:2] == [START[0], item]
    offer = {i["id"]: i for i in client.get("/v1/shop", headers=auth(acc["session_token"])).json()["items"]}
    assert offer[item]["slot"] == "emote" and offer[item]["owned"] is True


def test_bengalo_is_epic_shop_emote(client, register):
    """Bengalo (Leuchtfackel) gibt es nur im Shop, episch, zum Preis der anderen epischen Shop-Emotes."""
    flare = EMOTES["bengalo"]
    assert (flare.rarity, flare.source, flare.unlock_type) == ("epic", "shop", "shop")
    epic_prices = {c.price for c in EMOTES.values() if c.rarity == "epic" and c.source == "shop"}
    assert epic_prices == {flare.price} == {600}
    acc = register()
    offer = {i["id"]: i for i in client.get("/v1/shop", headers=auth(acc["session_token"])).json()["items"]}
    assert offer["bengalo"]["slot"] == "emote" and offer["bengalo"]["price"] == 600
    assert offer["bengalo"]["owned"] is False


def test_earned_emote_is_reported_and_placed(client, register, tmp_path, monkeypatch, capsys):
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    item = min((c for c in EMOTES.values() if c.unlock_type == "last_places"), key=lambda c: c.unlock_count).id
    needed = EMOTES[item].unlock_count
    put_wheel(client, bert, START)
    fresh = []
    for i in range(needed):
        body = round_body(f"l{i}", (anna["player_id"], 1, 10), (bert["player_id"], 2, 7))
        fresh += client.post("/v1/server/results", json=body, headers=server).json()["players"][bert["player_id"]]["fresh"]
    assert item in fresh
    p = me(client, bert)
    assert item in p["unlocked"] and p["emote_wheel"][len(START)] == item
    # Der Spielserver sieht es beim Nachfragen (Prüfung vor dem Abspielen)
    worn = client.get(f"/v1/server/worn/{bert['player_id']}").json()
    assert item in worn["unlocked"] and not set(EMOTES) - set(START) - {item} & set(worn["unlocked"])


# --- Jonglieren (Battle Pass) ------------------------------------------------------------------------

JUGGLE, JUGGLE_TIER = "jonglieren", 21
late_tiers = pytest.mark.parametrize("tier", [JUGGLE_TIER, 40, 43])


def pass_state(tier, **extra):
    return {"version": stats.VERSION, "unlocked": list(START),
            "pass": {"xp": bp.xp_for_tier(tier, CFG), "tier": tier, "coins": 777, "earned": 777}, **extra}


def test_juggle_is_rare_and_only_in_pass(client, register):
    c = EMOTES[JUGGLE]
    assert (c.rarity, c.source, c.unlock_type, c.unlock_count, c.price) == ("rare", "pass", "pass", JUGGLE_TIER, 0)
    assert CFG.REWARDS[JUGGLE_TIER] == JUGGLE and bp.reward_coins(JUGGLE_TIER, CFG) == 125, "Münzen der Stufe bleiben"
    acc = register()
    offer = {i["id"] for i in client.get("/v1/shop", headers=auth(acc["session_token"])).json()["items"]}
    assert offer and JUGGLE not in offer
    assert client.post("/v1/shop/buy", json={"item": JUGGLE, "price": 0},
                       headers=auth(acc["session_token"])).status_code >= 400
    data = stats.normalize(None, CFG)
    data["counts"] = {k: stats.MAX_COUNT for k in data["counts"]}
    data["minigame_wins"] = {f"m{i}": 50 for i in range(100)}
    data["pass"]["tier"] = JUGGLE_TIER - 1
    assert JUGGLE not in stats.collect_unlocks(data, CAT)


def test_juggle_tier_gives_emote_and_coins():
    data = stats.normalize(None, CFG)
    bp.add_xp(data, bp.xp_for_tier(JUGGLE_TIER - 1, CFG), CFG)
    bp.advance(data, CFG, CAT)
    coins = data["pass"]["coins"]
    assert JUGGLE not in data["unlocked"]
    owned = json.loads(json.dumps(data))
    owned["unlocked"].append(JUGGLE)
    for state, gain in ((data, 125), (owned, 125 + CFG.OWNED_COINS)):
        bp.add_xp(state, bp.tier_cost(JUGGLE_TIER, CFG), CFG)
        assert bp.advance(state, CFG, CAT) == [JUGGLE_TIER]
        assert state["unlocked"].count(JUGGLE) == 1 and state["pass"]["coins"] == coins + gain


@late_tiers
def test_juggle_is_given_late(client, register, tmp_path, tier):
    """Stufe vor dem Update erreicht: Emote kommt beim nächsten Laden nach, auch aufs eigene Rad; Münzen bleiben."""
    acc = register()
    conn = sqlite3.connect(tmp_path / "konten.db")
    account_id = conn.execute("SELECT id FROM accounts").fetchone()[0]
    old = pass_state(tier, emote_wheel=["winken", "", "tanzen"])
    conn.execute("INSERT OR REPLACE INTO progress (account_id, data, updated_at) VALUES (?, ?, 0)", (account_id, json.dumps(old)))
    conn.commit()
    p = me(client, acc)
    assert JUGGLE in p["unlocked"] and p["emote_wheel"][:3] == ["winken", JUGGLE, "tanzen"] and p["pass"]["coins"] == 777
    assert JUGGLE in client.get(f"/v1/server/worn/{acc['player_id']}").json()["unlocked"]
    # Vom Rad genommen bleibt es unten
    assert put_wheel(client, acc, ["winken", "", "tanzen"]).status_code == 200
    p = me(client, acc)
    assert JUGGLE in p["unlocked"] and JUGGLE not in p["emote_wheel"]


def test_juggle_lands_on_wheel_when_tier_is_reached(client, register, tmp_path, monkeypatch, capsys):
    server, anna, bert = setup(client, register, tmp_path, monkeypatch, capsys)
    conn = sqlite3.connect(tmp_path / "konten.db")
    old = pass_state(JUGGLE_TIER - 1, emote_wheel=["winken"])
    old["pass"]["xp"] = bp.xp_for_tier(JUGGLE_TIER, CFG) - 1
    account_id = conn.execute("SELECT id FROM accounts WHERE player_id = ?", (anna["player_id"],)).fetchone()[0]
    conn.execute("INSERT OR REPLACE INTO progress (account_id, data, updated_at) VALUES (?, ?, 0)", (account_id, json.dumps(old)))
    conn.commit()
    body = round_body("j1", (anna["player_id"], 1, 10), (bert["player_id"], 2, 7))
    answer = client.post("/v1/server/results", json=body, headers=server).json()["players"][anna["player_id"]]
    assert f"battle_pass:{JUGGLE_TIER}" in answer["fresh"]
    p = me(client, anna)
    assert JUGGLE in p["unlocked"] and p["emote_wheel"][:2] == ["winken", JUGGLE]


def test_auto_wheel_is_not_filled_in():
    data = stats.normalize(None, CFG)
    stats.collect_unlocks(data, CAT)
    stats.place_new_emotes(data, [emote_of("shop", "shop")], CAT)
    assert data["emote_wheel"] == []
    full = stats.normalize({"emote_wheel": START * 4}, CFG)
    assert full["emote_wheel"][:len(START)] == START and full["emote_wheel"].count("") == 16 - len(START)

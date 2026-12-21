from datetime import date, timedelta

from conftest import auth

from mongo_konten import admin, rotation

IDS = [f"stueck{i:02d}" for i in range(20)]


def test_same_day_same_selection():
    d = date(2026, 12, 21)
    assert rotation.selection(d, IDS) == rotation.selection(d, list(reversed(IDS)))
    assert len(rotation.selection(d, IDS)) == rotation.DAILY


def test_changes_daily_without_repeat():
    d = date(2026, 12, 21)
    for k in range(30):
        today, yesterday = rotation.selection(d + timedelta(days=k), IDS), rotation.selection(d + timedelta(days=k - 1), IDS)
        assert not set(today) & set(yesterday)


def test_few_items_all_shown():
    assert sorted(rotation.selection(date(2026, 1, 1), IDS[:4])) == IDS[:4]


def test_every_item_comes_eventually():
    seen = set()
    for k in range(60):
        seen |= set(rotation.selection(date(2026, 1, 1) + timedelta(days=k), IDS))
    assert seen == set(IDS)


def test_featured_rarest_first():
    rarity = {"a": "common", "b": "legendary", "c": "rare", "d": "epic"}
    assert rotation.featured(list(rarity), rarity) == ["b", "d"]


def test_rotation_midnight_berlin(clock):
    clock.t = 1_797_894_000  # 2026-12-22 00:00 Europe/Berlin
    assert rotation.today().isoformat() == "2026-12-22"
    clock.t -= 1
    assert rotation.today().isoformat() == "2026-12-21"
    assert rotation.next_rotation_at() == 1_797_894_000


def test_shop_offers_only_todays_pieces(client, register, tmp_path, monkeypatch):
    acc = register()
    token = acc["session_token"]
    view = client.get("/v1/shop", headers=auth(token)).json()
    assert len(view["items"]) == rotation.DAILY
    assert sum(i["featured"] for i in view["items"]) == rotation.FEATURED
    assert view["items"][0]["featured"] and view["next_rotation_at"] > view["server_time"]
    today = {i["id"] for i in view["items"]}
    monkeypatch.setenv("MONGO_KONTEN_DB", str(tmp_path / "konten.db"))
    admin.main(["muenzen", acc["account_number"], "+5000"])
    from mongo_konten import config, progress, shop
    rules = progress.Rules(config.REPO_ROOT / "assets")
    other = next(i for i in shop.shop_ids(rules) if i not in today)
    r = client.post("/v1/shop/buy", json={"item": other, "price": rules.catalog[other].price}, headers=auth(token))
    assert r.status_code == 409 and r.json()["error"] == "not_today"


def test_grace_after_midnight(clock):
    clock.t = 1_797_894_000 + 60  # 1 Minute nach Mitternacht
    yesterday = rotation.selection(rotation.today() - timedelta(days=1), IDS)
    assert rotation.buyable(yesterday[0], IDS)
    clock.advance(rotation.GRACE_SECONDS)
    assert not rotation.buyable(yesterday[0], IDS)

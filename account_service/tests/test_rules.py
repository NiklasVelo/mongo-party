"""Regeln wie im Spiel: dieselben Fälle wie tools/kosmetik_test.gd und tools/battle_pass_test.gd."""
import json
import math

import pytest

from mongo_konten import config
from mongo_konten.rules import battle_pass as bp
from mongo_konten.rules import catalog, stats

ASSETS = config.REPO_ROOT / "assets"
CFG = bp.load(ASSETS / "battle_pass.json")
CAT = catalog.load(ASSETS)


def empty():
    return stats.normalize(None, CFG)


def result(i, place):
    return {"id": i, "place": place, "points": 10 if place == 1 else 1}


# --- Daten -----------------------------------------------------------------------------------

def test_battle_pass_json_matches_game_numbers():
    assert CFG.TIERS == 40 and CFG.FIRST_TIER_XP == 100 and CFG.TIER_STEP == 5
    assert len(CFG.REWARDS) == CFG.TIERS and set(CFG.REWARDS) == set(range(1, CFG.TIERS + 1))


def test_rewards_exist_and_only_in_pass():
    seen = {}
    for tier, reward in CFG.REWARDS.items():
        if isinstance(reward, str):
            c = CAT.get(reward)
            assert c is not None, f"Belohnung {reward} gibt es nicht"
            assert c.source == "pass" and c.unlock_type == "pass" and c.unlock_count == tier, c.id
            assert reward not in seen
            seen[reward] = tier
        else:
            assert reward > 0
    for c in CAT.values():
        if c.source == "pass":
            assert seen.get(c.id) == c.unlock_count, c.id
    assert bp.reward_coins(CFG.TIERS + 3, CFG) == CFG.BONUS_COINS


def test_catalog_reads_all_files():
    files = list((ASSETS / "kosmetik").glob("*.json")) + list((ASSETS / "emotes").glob("*.json"))
    # Nur das Klavier fehlt: Es gehört zum Beethoven-Gesicht (source "worn"), hier gibt es nichts freizuschalten
    assert {f.stem for f in files} - set(CAT) == {"klavier"} and len(CAT) == len(files) - 1
    assert any(c.unlock_type == "start" for c in CAT.values())


# --- Stufen und EP ---------------------------------------------------------------------------

def test_tiers():
    assert bp.tier_for_xp(0, CFG) == 0
    for tier in range(1, CFG.TIERS + 6):
        xp = bp.xp_for_tier(tier, CFG)
        assert bp.tier_for_xp(xp, CFG) == tier
        assert bp.tier_for_xp(xp - 1, CFG) == tier - 1
        if 1 < tier <= CFG.TIERS:
            assert bp.tier_cost(tier, CFG) > bp.tier_cost(tier - 1, CFG)
    assert bp.progress(bp.xp_for_tier(3, CFG) + 7, CFG) == [7, bp.tier_cost(4, CFG)]
    rounds = bp.xp_for_tier(CFG.TIERS, CFG) / bp.round_xp(4, False, 120, CFG)
    assert 300 < rounds < 700


@pytest.mark.parametrize("raw", [None, 5, "x", [], {}, {"xp": "viel"}, {"xp": -5, "coins": math.inf}, {"xp": math.nan}])
def test_normalize_broken_pass(raw):
    assert bp.normalize(raw, CFG) == {"xp": 0, "tier": 0, "coins": 0, "earned": 0}


def test_normalize_limits_tier_by_xp():
    data = bp.normalize({"xp": bp.xp_for_tier(2, CFG), "tier": 30, "coins": 12.0}, CFG)
    assert data["tier"] == 2 and data["coins"] == 12
    assert stats.normalize({"pass": {"xp": 500}}, CFG)["pass"]["xp"] == 500


def test_xp():
    assert bp.round_xp(0, False, 0, CFG) == CFG.XP_ROUND
    assert bp.round_xp(10, True, 0, CFG) == CFG.XP_ROUND + 10 + CFG.XP_WIN
    assert bp.round_xp(0, False, 61, CFG) == CFG.XP_ROUND + 2 * CFG.XP_PER_MINUTE
    assert bp.round_xp(0, False, 99999, CFG) == CFG.XP_ROUND + CFG.MAX_MINUTES * CFG.XP_PER_MINUTE
    assert bp.round_xp(-50, False, -10, CFG) == CFG.XP_ROUND
    assert bp.match_xp(True, CFG) == CFG.XP_MATCH + CFG.XP_MATCH_WIN


def test_advance():
    data = empty()
    bp.add_xp(data, bp.xp_for_tier(2, CFG), CFG)
    assert bp.advance(data, CFG, CAT) == [1, 2]
    assert "wollmuetze_rot" in data["unlocked"]
    assert data["pass"]["coins"] == 50 and data["pass"]["earned"] == 50
    assert bp.advance(data, CFG, CAT) == [] and data["pass"]["coins"] == 50
    data["unlocked"].append("spaghettibart")  # schon vorhanden: Münzen statt Stück
    bp.add_xp(data, bp.tier_cost(3, CFG) + bp.tier_cost(4, CFG), CFG)
    assert bp.advance(data, CFG, CAT) == [3, 4]
    assert data["pass"]["coins"] == 50 + 50 + CFG.OWNED_COINS
    assert data["unlocked"].count("spaghettibart") == 1
    full = empty()
    bp.add_xp(full, bp.xp_for_tier(CFG.TIERS + 2, CFG), CFG)
    assert len(bp.advance(full, CFG, CAT)) == CFG.TIERS + 2
    assert all(r in full["unlocked"] for r in CFG.REWARDS.values() if isinstance(r, str))
    coins = 2 * CFG.BONUS_COINS + sum(bp.reward_coins(t, CFG) for t in CFG.REWARDS)
    assert full["pass"]["coins"] == coins


def test_wool_hat_only_via_pass():
    data = empty()
    data["counts"]["rounds"] = 1000
    assert not any(cid.startswith("wollmuetze") for cid in stats.collect_unlocks(data, CAT))


# --- Zählen ----------------------------------------------------------------------------------

def test_counting():
    data = empty()
    won = [result(1, 1), result(2, 2), result(3, 3)]
    assert stats.add_round(data, won, 1, "flieger", False, "a")
    assert not stats.add_round(data, won, 1, "flieger", False, "a")
    assert data["counts"]["wins"] == 1 and data["minigame_wins"]["flieger"] == 1
    stats.add_round(data, won, 1, "flieger", True, "b")
    assert data["counts"]["best_streak"] == 2 and data["counts"]["team_wins"] == 1
    stats.add_round(data, won, 3, "flieger", False, "c")
    assert data["streak"] == 0 and data["counts"]["best_streak"] == 2
    assert data["counts"]["last_places"] == 1 and data["counts"]["rounds"] == 3
    assert not stats.add_round(data, won, 9, "flieger", False, "d")           # Zuschauer
    assert not stats.add_round(data, [result(1, 1)], 1, "flieger", False, "e")  # allein
    stats.add_round(data, [result(1, 1), result(2, 1)], 1, "flieger", False, "f")
    assert data["counts"]["wins"] == 2 and data["counts"]["last_places"] == 1  # alle Erster: kein Sieg
    standings = [{"name": "Eva", "total": 20}, {"name": "Max", "total": 5}]
    assert stats.add_match(data, standings, "eva", "m")
    assert not stats.add_match(data, standings, "eva", "m")
    assert data["counts"]["match_wins"] == 1 and data["counts"]["matches"] == 1
    stats.add_match(data, standings, "Max", "n")
    assert data["counts"]["match_wins"] == 1 and data["counts"]["matches"] == 2


def test_broken_saves():
    clean = empty()
    for raw in [None, 5, "x", [], {"counts": 5}, {"counts": {"wins": "x"}}, {"unlocked": "partyhut"}]:
        assert stats.normalize(raw, CFG) == clean
    assert stats.normalize({"counts": {"wins": 1e300}}, CFG)["counts"]["wins"] == stats.MAX_COUNT
    data = stats.normalize({"unlocked": ["alt"], "counts": {"rounds": 3}}, CFG)
    assert stats.normalize(json.loads(json.dumps(data)), CFG) == data
    assert "alt" in data["unlocked"]


def test_every_cosmetic_reachable():
    fresh = empty()
    for cid in stats.collect_unlocks(fresh, CAT):
        assert CAT[cid].unlock_type == "start", cid
    assert stats.collect_unlocks(fresh, CAT) == []
    for c in CAT.values():
        if c.unlock_type == "start":
            continue
        if c.unlock_type == "shop":  # nur durch Kauf (tests/test_shop.py)
            assert c.price > 0 and not stats.is_unlocked(c, empty()), c.id
            continue
        data = empty()
        if c.unlock_type == "win_minigame":
            data["minigame_wins"][c.unlock_minigame] = c.unlock_count
        elif c.unlock_type == "different_wins":
            for i in range(c.unlock_count):
                data["minigame_wins"][f"m{i}"] = 1
        elif c.unlock_type == "win_streak":
            data["counts"]["best_streak"] = c.unlock_count
        elif c.unlock_type == "pass":
            data["pass"]["tier"] = c.unlock_count
        else:
            data["counts"][c.unlock_type] = c.unlock_count
        assert not stats.is_unlocked(c, empty()), c.id
        assert stats.is_unlocked(c, data), c.id
        assert c.id in stats.collect_unlocks(data, CAT)
        data["counts"] = empty()["counts"]
        data["pass"] = empty()["pass"]
        assert stats.is_unlocked(c, data), f"{c.id} ging wieder verloren"


def test_tung_hits():
    triple = CAT["triple_t"]
    assert triple.unlock_type == "tung_hits" and triple.unlock_count == 25
    data = empty()
    assert not stats.add_count(data, "rounds") and not stats.add_count(data, "gibt_es_nicht")
    assert not stats.add_count(data, "tung_hits", 0) and not stats.add_count(data, "tung_hits", -3)
    for _ in range(24):
        assert stats.add_count(data, "tung_hits")
    assert stats.progress(triple, data) == (24, 25)
    assert "triple_t" not in stats.collect_unlocks(data, CAT)
    stats.add_count(data, "tung_hits")
    assert "triple_t" in stats.collect_unlocks(data, CAT) and stats.collect_unlocks(data, CAT) == []
    cap = empty()
    cap["counts"]["tung_hits"] = stats.MAX_COUNT - 2
    assert stats.add_count(cap, "tung_hits", 5) and cap["counts"]["tung_hits"] == stats.MAX_COUNT


def test_allowed_equipped():
    data = empty()
    stats.collect_unlocks(data, CAT)
    start = next(c for c in CAT.values() if c.unlock_type == "start")
    locked = next(c for c in CAT.values() if c.unlock_type == "pass" and c.slot != start.slot)
    got = stats.allowed_equipped({start.slot: start.id, locked.slot: locked.id, "rucksack": "x"}, data, CAT)
    assert got.get(start.slot) == start.id and locked.id not in got.values() and "rucksack" not in got
    other_slot = next(s for s in catalog.SLOTS if s != start.slot)
    assert stats.allowed_equipped({other_slot: start.id}, data, CAT) == {}

"""Battle Pass wie core/battle_pass/battle_pass.gd. Zahlen und Belohnungen stehen in
assets/battle_pass.json (einzige Quelle für Spiel und Dienst), die Rechnung ist hier nachgebaut."""
from __future__ import annotations

import json
import math
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

FRESH_PREFIX = "battle_pass:"
_NUMBERS = ("TIERS", "FIRST_TIER_XP", "TIER_STEP", "BONUS_COINS", "OWNED_COINS", "XP_ROUND", "XP_PER_POINT",
            "XP_WIN", "XP_PER_MINUTE", "MAX_MINUTES", "XP_MATCH", "XP_MATCH_WIN", "MAX_XP")


@dataclass(frozen=True)
class Config:
    TIERS: int
    FIRST_TIER_XP: int
    TIER_STEP: int
    BONUS_COINS: int
    OWNED_COINS: int
    XP_ROUND: int
    XP_PER_POINT: int
    XP_WIN: int
    XP_PER_MINUTE: int
    MAX_MINUTES: int
    XP_MATCH: int
    XP_MATCH_WIN: int
    MAX_XP: int
    REWARDS: dict  # Stufe -> Kennung (str) oder Münzen (int)
    EXTRA_COINS: dict  # Stufe -> Münzen zusätzlich zum Stück


@lru_cache(maxsize=4)
def load(json_file: Path) -> Config:
    """assets/battle_pass.json lesen (Schlüssel klein geschrieben, z. B. "tiers", "rewards")."""
    data = json.loads(Path(json_file).read_text())
    values = {}
    for name in _NUMBERS:
        value = data.get(name.lower())
        if not isinstance(value, int) or isinstance(value, bool):
            raise ValueError(f"{json_file}: {name.lower()} fehlt oder ist keine ganze Zahl")
        values[name] = value
    rewards = {}
    for tier, reward in (data.get("rewards") or {}).items():
        if isinstance(reward, (int, str)) and not isinstance(reward, bool):
            rewards[int(tier)] = reward
    extra = {int(tier): coins for tier, coins in (data.get("extra_coins") or {}).items()
             if isinstance(coins, int) and not isinstance(coins, bool)}
    return Config(**values, REWARDS=rewards, EXTRA_COINS=extra)


def summary(cfg: Config) -> dict:
    """Für /v1/pass: Zahlen und Belohnungen, wie sie das Spiel anzeigt."""
    return {
        "tiers": cfg.TIERS, "bonus_coins": cfg.BONUS_COINS, "owned_coins": cfg.OWNED_COINS,
        "rewards": {str(t): r for t, r in sorted(cfg.REWARDS.items())},
        "extra_coins": {str(t): c for t, c in sorted(cfg.EXTRA_COINS.items())},
    }


def progress(xp: int, cfg: Config) -> list[int]:
    """[EP seit der erreichten Stufe, EP bis zur nächsten] wie BattlePass.progress."""
    tier = tier_for_xp(xp, cfg)
    return [xp - xp_for_tier(tier, cfg), tier_cost(tier + 1, cfg)]


def normalize(raw, cfg: Config) -> dict:
    source = raw if isinstance(raw, dict) else {}
    data = {}
    for key in ("xp", "tier", "coins", "earned"):
        value = source.get(key)
        ok = isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)
        data[key] = int(min(max(value, 0), cfg.MAX_XP)) if ok else 0
    data["tier"] = min(data["tier"], tier_for_xp(data["xp"], cfg))
    return data


def tier_cost(tier: int, cfg: Config) -> int:
    return cfg.FIRST_TIER_XP + cfg.TIER_STEP * (min(tier, cfg.TIERS) - 1)


def xp_for_tier(tier: int, cfg: Config) -> int:
    total = sum(tier_cost(t, cfg) for t in range(1, min(tier, cfg.TIERS) + 1))
    if tier > cfg.TIERS:
        total += (tier - cfg.TIERS) * tier_cost(cfg.TIERS, cfg)
    return total


def tier_for_xp(xp: int, cfg: Config) -> int:
    tier = 0
    needed = 0
    while tier < cfg.TIERS:
        needed += tier_cost(tier + 1, cfg)
        if xp < needed:
            return tier
        tier += 1
    return cfg.TIERS + (xp - needed) // tier_cost(cfg.TIERS, cfg)


def round_xp(points: int, won: bool, seconds: float, cfg: Config) -> int:
    minutes = min(math.ceil(max(seconds, 0.0) / 60.0), cfg.MAX_MINUTES)
    return cfg.XP_ROUND + max(points, 0) * cfg.XP_PER_POINT + (cfg.XP_WIN if won else 0) + minutes * cfg.XP_PER_MINUTE


def match_xp(won: bool, cfg: Config) -> int:
    return cfg.XP_MATCH + (cfg.XP_MATCH_WIN if won else 0)


def add_xp(cosmetics: dict, amount: int, cfg: Config) -> None:
    p = cosmetics["pass"]
    p["xp"] = min(max(p["xp"] + max(amount, 0), 0), cfg.MAX_XP)


def reward_coins(tier: int, cfg: Config) -> int:
    if tier > cfg.TIERS:
        return cfg.BONUS_COINS
    reward = cfg.REWARDS.get(tier)
    return reward if isinstance(reward, int) else cfg.EXTRA_COINS.get(tier, 0)


def advance(cosmetics: dict, cfg: Config, known_ids) -> list[int]:
    """Belohnungen aller neu erreichten Stufen vergeben; liefert die Stufen."""
    p = cosmetics["pass"]
    reached = []
    target = tier_for_xp(p["xp"], cfg)
    while p["tier"] < target:
        p["tier"] += 1
        tier = p["tier"]
        reached.append(tier)
        reward = cfg.REWARDS.get(tier) if tier <= cfg.TIERS else None
        coins = reward_coins(tier, cfg)
        if isinstance(reward, str) and reward in known_ids:
            if reward in cosmetics["unlocked"]:
                coins += cfg.OWNED_COINS
            else:
                cosmetics["unlocked"].append(reward)
        p["coins"] = min(p["coins"] + coins, cfg.MAX_XP)
        p["earned"] = min(p["earned"] + coins, cfg.MAX_XP)
    return reached

"""Zählen und Freischalten wie core/cosmetics/cosmetic_stats.gd (Aufbau der Daten gleich, damit das
Spiel sie unverändert anzeigen kann)."""
from __future__ import annotations

import math

from . import battle_pass
from .catalog import SLOTS, Cosmetic

# Aufbau der Daten. 2: Emotes sind freischaltbar. Ein Stand mit version 1 stammt von vorher, als alle
# Emotes frei waren: Er behält sie (LEGACY_EMOTES). Gleiche Liste in core/cosmetics/cosmetic_stats.gd, nie ändern.
# 3: Alle Emotes außer den vier Basis-Emotes (REVOKED_EMOTES) wurden entzogen; jeder Stand vor Version 3
# verliert sie (auch vom Emote-Rad). Erfolgs-Emotes kommen zurück, sobald die Bedingung erfüllt ist.
# Käufe davon erstattet Migration 007. Später dazugekommene Emotes (z. B. bengalo) stehen auch in der Liste;
# sie wirken nur auf Stände vor Version 3, Käufe werden immer mit der aktuellen Version gespeichert.
# 4: Kopfstand kam vom Erfolg (5 Siege) in den Shop. Ein Stand vor Version 4, der die Bedingung erfüllt,
# behält ihn (FORMER_WIN_EMOTES, gleiche Tabelle in core/cosmetics/cosmetic_stats.gd).
VERSION = 4
LEGACY_EMOTES = ("haufen", "helikopter", "jubeln", "kopfstand", "lachen", "pissen", "rauchen", "salto",
                 "six_seven", "tanzen", "umfallen", "weinen", "winken", "wurm")
REVOKED_EMOTES = ("bengalo", "demon_shot", "haufen", "helikopter", "jonglieren", "kopfkreisel", "kopfstand", "pissen",
                  "rauchen", "salto", "six_seven", "umfallen", "weinen", "wurm")
FORMER_WIN_EMOTES = {"kopfstand": 5}
# Plätze im Emote-Rad (zwei Seiten zu je acht); [] = von selbst belegt (alle freigeschalteten nach order)
WHEEL_SLOTS = 16
MAX_ID_LENGTH = 32

COUNTS = ("rounds", "wins", "matches", "match_wins", "last_places", "team_wins", "points", "best_streak", "tung_hits")
EVENT_COUNTS = ("tung_hits",)
MAX_COUNT = 1_000_000


def _count(value) -> int:
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
        return 0
    return int(min(max(value, 0), MAX_COUNT))


def normalize(raw, cfg: battle_pass.Config) -> dict:
    source = raw if isinstance(raw, dict) else {}
    raw_counts = source.get("counts") if isinstance(source.get("counts"), dict) else {}
    wins = {}
    if isinstance(source.get("minigame_wins"), dict):
        wins = {str(k): _count(v) for k, v in source["minigame_wins"].items()}
    unlocked = []
    for cid in source.get("unlocked") if isinstance(source.get("unlocked"), list) else []:
        if isinstance(cid, str) and cid not in unlocked:
            unlocked.append(cid)
    version = source.get("version")
    numeric = isinstance(version, (int, float)) and not isinstance(version, bool)
    old = numeric and version < 3
    if version == 1 and old:
        unlocked += [e for e in LEGACY_EMOTES if e not in unlocked]
    wheel = normalize_wheel(source.get("emote_wheel"))
    if old:
        unlocked = [e for e in unlocked if e not in REVOKED_EMOTES]
        wheel = normalize_wheel(["" if e in REVOKED_EMOTES else e for e in wheel])
    counts = {k: _count(raw_counts.get(k)) for k in COUNTS}
    if numeric and version < 4:
        unlocked += [e for e, need in FORMER_WIN_EMOTES.items() if counts["wins"] >= need and e not in unlocked]
    equipped = {}
    if isinstance(source.get("equipped"), dict):
        equipped = {s: source["equipped"][s] for s in SLOTS if isinstance(source["equipped"].get(s), str)}
    return {
        "version": VERSION,
        "counts": counts,
        "minigame_wins": wins,
        "streak": _count(source.get("streak")),
        "unlocked": unlocked,
        "equipped": equipped,
        "emote_wheel": wheel,
        "last_round": source["last_round"] if isinstance(source.get("last_round"), str) else "",
        "last_match": source["last_match"] if isinstance(source.get("last_match"), str) else "",
        "pass": battle_pass.normalize(source.get("pass"), cfg),
    }


def add_round(data: dict, results: list, my_id: int, minigame_id: str, team_mode: bool, key: str) -> bool:
    """results: [{id, place, points}] aller Gewerteten der Runde. Allein gespielte Runden zählen nicht."""
    if data["last_round"] == key:
        return False
    mine = None
    places = []
    for r in results:
        place = int(r.get("place", 0))
        if place <= 0:
            continue
        places.append(place)
        if int(r.get("id", 0)) == my_id:
            mine = r
    if mine is None or len(places) < 2:
        return False
    data["last_round"] = key
    counts = data["counts"]
    place = int(mine["place"])
    last = max(places)
    counts["rounds"] += 1
    counts["points"] += int(mine.get("points", 0))
    if place == 1 and last > 1:  # alle gemeinsam Erster: niemand hat gewonnen
        counts["wins"] += 1
        if team_mode:
            counts["team_wins"] += 1
        data["minigame_wins"][minigame_id] = int(data["minigame_wins"].get(minigame_id, 0)) + 1
        data["streak"] += 1
        counts["best_streak"] = max(counts["best_streak"], data["streak"])
    else:
        data["streak"] = 0
        if place == last and last > 1:
            counts["last_places"] += 1
    return True


def add_count(data: dict, key: str, amount: int = 1) -> bool:
    if key not in EVENT_COUNTS or amount <= 0:
        return False
    data["counts"][key] = min(int(data["counts"][key]) + amount, MAX_COUNT)
    return True


def add_match(data: dict, standings: list, my_name: str, key: str) -> bool:
    """standings: [{name, total}] absteigend sortiert."""
    if data["last_match"] == key:
        return False
    mine = next((s for s in standings if str(s.get("name", "")).lower() == my_name.lower()), None)
    if mine is None or len(standings) < 2:
        return False
    data["last_match"] = key
    data["counts"]["matches"] += 1
    best = int(standings[0]["total"])
    if int(mine["total"]) == best and int(standings[-1]["total"]) < best:
        data["counts"]["match_wins"] += 1
    return True


def progress(c: Cosmetic, data: dict) -> tuple[int, int]:
    if c.unlock_type == "start":
        value = c.unlock_count
    elif c.unlock_type == "win_minigame":
        value = int(data["minigame_wins"].get(c.unlock_minigame, 0))
    elif c.unlock_type == "different_wins":
        value = sum(1 for w in data["minigame_wins"].values() if w > 0)
    elif c.unlock_type == "win_streak":
        value = data["counts"]["best_streak"]
    elif c.unlock_type == "shop":
        value = 0  # nur durch Kauf (steht dann in "unlocked")
    elif c.unlock_type == "pass":
        value = int(data.get("pass", {}).get("tier", 0))
    else:
        value = int(data["counts"].get(c.unlock_type, 0))
    return min(value, c.unlock_count), c.unlock_count


def is_unlocked(c: Cosmetic | None, data: dict) -> bool:
    if c is None:
        return False
    if c.id in data["unlocked"]:
        return True
    reached, needed = progress(c, data)
    return reached >= needed


def collect_unlocks(data: dict, catalog: dict[str, Cosmetic]) -> list[str]:
    fresh = []
    for c in catalog.values():
        if c.id not in data["unlocked"] and is_unlocked(c, data):
            data["unlocked"].append(c.id)
            fresh.append(c.id)
    return fresh


def allowed_equipped(wanted: dict, data: dict, catalog: dict[str, Cosmetic]) -> dict:
    """Nur bekannte, zum Platz passende und freigeschaltete Stücke (wie PlayerProfiles._allowed)."""
    result = {}
    for slot, cid in (wanted or {}).items():
        c = catalog.get(cid) if isinstance(cid, str) else None
        if slot in SLOTS and c is not None and c.slot == slot and is_unlocked(c, data):
            result[slot] = cid
    return result


# --- Emote-Rad -------------------------------------------------------------------------------------

def normalize_wheel(raw) -> list[str]:
    """WHEEL_SLOTS Einträge (Kennung oder ""), keine doppelt; ganz leer oder Unsinn = [] (von selbst belegt)."""
    if not isinstance(raw, list):
        return []
    wheel: list[str] = []
    for entry in raw[:WHEEL_SLOTS]:
        cid = entry if isinstance(entry, str) and len(entry) <= MAX_ID_LENGTH else ""
        wheel.append("" if cid in wheel else cid)
    if not any(wheel):
        return []
    return wheel + [""] * (WHEEL_SLOTS - len(wheel))


def allowed_wheel(wanted, data: dict, catalog: dict[str, Cosmetic]) -> list[str]:
    """Nur freigeschaltete Emotes bleiben auf ihrem Platz, alles andere wird "" (wie allowed_equipped)."""
    result = []
    for cid in normalize_wheel(wanted):
        c = catalog.get(cid)
        result.append(cid if c is not None and c.is_emote and is_unlocked(c, data) else "")
    return normalize_wheel(result)


def place_new_emotes(data: dict, fresh: list[str], catalog: dict[str, Cosmetic]) -> None:
    """Neu freigeschaltete Emotes auf freie Plätze eines selbst belegten Rads legen (ein volles Rad bleibt,
    wie es ist). Ein von selbst belegtes Rad nimmt sie ohnehin auf."""
    wheel = data["emote_wheel"]
    if not wheel:
        return
    for cid in fresh:
        c = catalog.get(cid)
        if c is None or not c.is_emote or cid in wheel or "" not in wheel:
            continue
        wheel[wheel.index("")] = cid

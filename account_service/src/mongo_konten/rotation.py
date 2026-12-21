"""Tägliche Shop-Rotation (Etappe 7b): jeden Tag um 0:00 Uhr Europe/Berlin ein neues Angebot.

Die Auswahl ist rein aus dem Datum berechnet (feste Saat), alle sehen dasselbe, nichts muss gespeichert
werden. Stücke vom Vortag kommen nicht direkt wieder, solange genug andere da sind.
"""
from __future__ import annotations

import hashlib
import random
from functools import lru_cache
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from . import db

TZ = ZoneInfo("Europe/Berlin")
DAILY = 6
FEATURED = 2
GRACE_SECONDS = 600
EPOCH = date(2026, 12, 1)  # Beginn der Kette; nie ändern, sonst ändert sich jedes Angebot  # kurz nach Mitternacht darf man noch das Angebot von gestern kaufen
RARITY_ORDER = {"legendary": 0, "epic": 1, "rare": 2, "common": 3}


def today(now: int | None = None) -> date:
    return datetime.fromtimestamp(db.now() if now is None else now, TZ).date()


def next_rotation_at(now: int | None = None) -> int:
    d = today(now) + timedelta(days=1)
    return int(datetime(d.year, d.month, d.day, tzinfo=TZ).timestamp())


def _seeded(day: date, ids: list[str]) -> list[str]:
    seed = int.from_bytes(hashlib.sha256(f"mongo-shop-{day.isoformat()}".encode()).digest()[:8], "big")
    shuffled = sorted(ids)
    random.Random(seed).shuffle(shuffled)
    return shuffled


@lru_cache(maxsize=4096)
def _selection(day: date, ids: tuple[str, ...]) -> tuple[str, ...]:
    if len(ids) <= DAILY or day <= EPOCH:
        return tuple(_seeded(day, list(ids))[:DAILY])
    # Kette ab EPOCH: jeder Tag meidet die Stücke des Vortags (Zwischenstände im Cache)
    previous = set(_selection(day - timedelta(days=1), ids))  # liegt dank _selection_iter schon im Cache
    order = _seeded(day, list(ids))
    fresh = [i for i in order if i not in previous]
    if len(fresh) < DAILY:
        fresh += [i for i in order if i in previous][: DAILY - len(fresh)]
    return tuple(fresh[:DAILY])


def _selection_iter(day: date, ids: tuple[str, ...]) -> tuple[str, ...]:
    """Ohne tiefe Rekursion: ab EPOCH vorwärts rechnen und den Cache füllen."""
    d = EPOCH
    while d < day:
        _selection(d, ids)
        d += timedelta(days=1)
    return _selection(day, ids)


def selection(day: date, shop_ids: list[str]) -> list[str]:
    """Die Stücke des Tages (höchstens DAILY). Aufeinanderfolgende Tage überschneiden sich nie, solange es
    genug Stücke gibt: jeder Tag meidet das Angebot des Vortags (Kette ab EPOCH)."""
    return list(_selection_iter(day, tuple(sorted(set(shop_ids)))))


def featured(items: list[str], rarity: dict[str, str]) -> list[str]:
    """Die seltensten Stücke des Tages kommen groß nach oben."""
    return sorted(items, key=lambda i: (RARITY_ORDER.get(rarity.get(i, "common"), 9), items.index(i)))[:FEATURED]


def buyable(item: str, shop_ids: list[str], now: int | None = None) -> bool:
    t = db.now() if now is None else now
    if item in selection(today(t), shop_ids):
        return True
    return item in selection(today(t - GRACE_SECONDS), shop_ids)

"""Katalog aus assets/kosmetik/*.json und assets/emotes/*.json (nur was die Regeln brauchen).

Emotes stehen mit slot "emote" im selben Katalog: Sie werden genauso freigeschaltet (Bedingung, Shop) und
teilen sich die Liste "unlocked" (Kennungen sind über beide Ordner eindeutig, prüft tools/emotes_pruefen.py)."""
from __future__ import annotations

import json
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

SLOTS = ("hair", "face", "beard", "body", "feet", "kart", "plane")
EMOTE_SLOT = "emote"


@dataclass(frozen=True)
class Cosmetic:
    id: str
    name: str
    slot: str
    source: str
    rarity: str
    unlock_type: str
    unlock_count: int
    unlock_minigame: str
    price: int


    @property
    def is_emote(self) -> bool:
        return self.slot == EMOTE_SLOT


@lru_cache(maxsize=4)
def load(assets_dir: Path) -> dict[str, Cosmetic]:
    """Alle gültigen Stücke, sortiert nach Kennung (wie CosmeticRegistry.all()), danach die Emotes."""
    result: dict[str, Cosmetic] = {}
    for folder in ("kosmetik", "emotes"):
        for file in sorted((assets_dir / folder).glob("*.json")):
            item = _read(file, folder == "emotes")
            # source "worn": Emote gehört zu einem Kosmetikstück und wird nie selbst freigeschaltet oder aufs Rad
            # gelegt (das Spiel legt es auf Platz 1, solange man das Stück trägt)
            if item is not None and item.source != "worn" and item.id not in result:
                result[item.id] = item
    return result


def _read(file: Path, emote: bool) -> Cosmetic | None:
    try:
        data = json.loads(file.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict):
        return None
    unlock = data.get("unlock") if isinstance(data.get("unlock"), dict) else {}
    slot = EMOTE_SLOT if emote else data.get("slot")
    if slot not in SLOTS and slot != EMOTE_SLOT:
        return None
    return Cosmetic(
            id=file.stem,
            name=str(data.get("name", file.stem)),
            slot=slot,
            source=str(data.get("source", "earned")),
            rarity=str(data.get("rarity", "common")),
            unlock_type=str(unlock.get("type", "")),
            unlock_count=max(1, int(unlock.get("count", 1) or 1)),
            unlock_minigame=str(unlock.get("minigame", "")),
            price=int(data.get("price", 0) or 0),
        )

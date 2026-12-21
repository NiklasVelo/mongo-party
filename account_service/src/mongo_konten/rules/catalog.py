"""Kosmetik-Katalog aus assets/kosmetik/*.json (nur was die Regeln brauchen)."""
from __future__ import annotations

import json
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

SLOTS = ("hair", "face", "beard", "body", "feet", "kart", "plane")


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


@lru_cache(maxsize=4)
def load(assets_dir: Path) -> dict[str, Cosmetic]:
    """Alle gültigen Stücke, sortiert nach Kennung (wie CosmeticRegistry.all())."""
    result: dict[str, Cosmetic] = {}
    for file in sorted((assets_dir / "kosmetik").glob("*.json")):
        try:
            data = json.loads(file.read_text())
        except (OSError, ValueError):
            continue
        unlock = data.get("unlock") if isinstance(data.get("unlock"), dict) else {}
        if data.get("slot") not in SLOTS:
            continue
        result[file.stem] = Cosmetic(
            id=file.stem,
            name=str(data.get("name", file.stem)),
            slot=data["slot"],
            source=str(data.get("source", "earned")),
            rarity=str(data.get("rarity", "common")),
            unlock_type=str(unlock.get("type", "")),
            unlock_count=max(1, int(unlock.get("count", 1) or 1)),
            unlock_minigame=str(unlock.get("minigame", "")),
            price=int(data.get("price", 0) or 0),
        )
    return result

"""Einstellungen aus der Umgebung. Keine Geheimnisse im Code oder Repo."""
from __future__ import annotations

import os
import tempfile
from dataclasses import dataclass
from pathlib import Path

DEFAULT_DB = Path.home() / ".local/share/mongo-konten/konten.db"
# Wurzel des Spiel-Repos (Monorepo): Der Dienst liest assets/kosmetik/*.json und assets/battle_pass.json.
REPO_ROOT = Path(__file__).resolve().parents[3]


@dataclass(frozen=True)
class Settings:
    db_path: Path
    test_mode: bool
    assets_dir: Path


def load() -> Settings:
    """MONGO_KONTEN_TEST=1: frische Temp-DB, Rate-Limits aus (nur lokal, z. B. tools/konten_dev.sh)."""
    test_mode = os.environ.get("MONGO_KONTEN_TEST") == "1"
    db = os.environ.get("MONGO_KONTEN_DB")
    if db:
        db_path = Path(db)
    elif test_mode:
        db_path = Path(tempfile.mkdtemp(prefix="mongo-konten-test-")) / "konten.db"
    else:
        db_path = DEFAULT_DB
    assets = Path(os.environ.get("MONGO_KONTEN_ASSETS", REPO_ROOT / "assets"))
    return Settings(db_path=db_path, test_mode=test_mode, assets_dir=assets)

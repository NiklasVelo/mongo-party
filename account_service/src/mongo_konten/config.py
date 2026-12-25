"""Einstellungen aus der Umgebung. Keine Geheimnisse im Code oder Repo."""
from __future__ import annotations

import os
import secrets
import tempfile
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

DEFAULT_DB = Path.home() / ".local/share/mongo-konten/konten.db"
# Wurzel des Spiel-Repos (Monorepo): Der Dienst liest assets/kosmetik/*.json und assets/battle_pass.json.
REPO_ROOT = Path(__file__).resolve().parents[3]


@dataclass(frozen=True)
class Settings:
    db_path: Path
    test_mode: bool
    assets_dir: Path
    # Ende der Übergangsfrist (Phase A): bis dahin Anmelden mit alter Kontonummer, Registrieren ohne
    # Benutzernamen (3.0-Spiele) und Namensschutz der Altkonten. None = Phase A ohne Ende.
    number_login_until: int | None = None
    # Bis dahin bekommen alte Spiele (vor der Server-ID) noch Tickets für Server ohne Kennung. None = ohne Ende.
    open_tickets_until: int | None = None

    def number_login(self, now: int) -> bool:
        """Phase A: Kontonummer gilt noch als Login."""
        return self.number_login_until is None or now < self.number_login_until

    def open_tickets(self, now: int) -> bool:
        return self.open_tickets_until is None or now < self.open_tickets_until


def _date(raw: str | None) -> int | None:
    """'2027-02-15' → Unix-Zeit (Mitternacht UTC), leer → None."""
    if not raw:
        return None
    return int(datetime.strptime(raw.strip(), "%Y-%m-%d").replace(tzinfo=timezone.utc).timestamp())


def pepper(db_path: Path) -> bytes:
    """Geheimer Schlüssel für recovery_lookup (HMAC). MONGO_KONTEN_PEPPER_FILE oder neben der DB
    (konten.pepper, Rechte 600, beim ersten Start erzeugt). Liegt bewusst nicht in der Datenbank.
    Geht die Datei verloren, klappt nur die Wiederherstellung per Code allein (Konten ohne Benutzernamen)
    nicht mehr; der Admin-Reset bleibt."""
    path = Path(os.environ.get("MONGO_KONTEN_PEPPER_FILE", db_path.parent / "konten.pepper"))
    try:
        return path.read_bytes().strip()
    except FileNotFoundError:
        path.parent.mkdir(parents=True, exist_ok=True)
        value = secrets.token_hex(32).encode()
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(value)
        return value


def load() -> Settings:
    """MONGO_KONTEN_TEST=1: frische Temp-DB, Rate-Limits aus (nur lokal, z. B. tools/konten_dev.sh).
    MONGO_KONTEN_NUMMER_LOGIN_BIS=JJJJ-MM-TT: Ende der Übergangsfrist (Login mit Kontonummer).
    MONGO_KONTEN_ALTE_TICKETS_BIS=JJJJ-MM-TT: ab dann keine Tickets mehr für Server ohne Kennung."""
    test_mode = os.environ.get("MONGO_KONTEN_TEST") == "1"
    db = os.environ.get("MONGO_KONTEN_DB")
    if db:
        db_path = Path(db)
    elif test_mode:
        db_path = Path(tempfile.mkdtemp(prefix="mongo-konten-test-")) / "konten.db"
    else:
        db_path = DEFAULT_DB
    assets = Path(os.environ.get("MONGO_KONTEN_ASSETS", REPO_ROOT / "assets"))
    until = _date(os.environ.get("MONGO_KONTEN_NUMMER_LOGIN_BIS"))
    tickets = _date(os.environ.get("MONGO_KONTEN_ALTE_TICKETS_BIS"))
    return Settings(db_path=db_path, test_mode=test_mode, assets_dir=assets, number_login_until=until, open_tickets_until=tickets)

import pytest
from fastapi.testclient import TestClient

from mongo_konten import config, db, security
from mongo_konten.app import create_app


class Clock:
    """Steuerbare Zeit für Sitzungen, Bremse und Namenssperre."""

    def __init__(self):
        self.t = 1_800_000_000

    def __call__(self) -> int:
        return self.t

    def advance(self, seconds: int) -> None:
        self.t += seconds


@pytest.fixture
def clock(monkeypatch):
    c = Clock()
    monkeypatch.setattr(db, "now", c)
    return c


def make_client(tmp_path, test_mode: bool) -> TestClient:
    settings = config.Settings(db_path=tmp_path / "konten.db", test_mode=test_mode, assets_dir=config.REPO_ROOT / "assets")
    return TestClient(create_app(settings))


@pytest.fixture
def client(tmp_path, clock):
    """Wie im Betrieb: Rate-Limits und Login-Bremse an."""
    return make_client(tmp_path, test_mode=False)


@pytest.fixture
def register(client):
    """Registrieren wie das neue Spiel: mit Benutzername (Standard: aus dem Anzeigenamen)."""
    def _register(name="Josh", password="geheim123", username=None, **headers):
        username = username or security.username_from_display(name)
        r = client.post("/v1/register", json={"username": username, "display_name": name, "password": password},
                        headers=headers)
        assert r.status_code == 200, r.text
        return r.json()
    return _register


@pytest.fixture
def register_old(client):
    """Registrieren wie ein 3.0-Spiel (ohne Benutzernamen, nur in der Übergangsfrist)."""
    def _register(name="Josh", password="geheim123", **headers):
        r = client.post("/v1/register", json={"display_name": name, "password": password}, headers=headers)
        assert r.status_code == 200, r.text
        return r.json()
    return _register


def auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}

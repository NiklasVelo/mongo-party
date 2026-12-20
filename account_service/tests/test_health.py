from fastapi.testclient import TestClient

from mongo_konten import config
from mongo_konten.app import create_app


def test_health(tmp_path):
    settings = config.Settings(db_path=tmp_path / "k.db", test_mode=True, assets_dir=config.REPO_ROOT / "assets")
    client = TestClient(create_app(settings))
    r = client.get("/v1/health")
    assert r.status_code == 200
    assert r.json() == {"ok": True, "api": "v1", "test_mode": True}


def test_assets_found():
    # Monorepo: der Dienst findet die Kosmetik-Dateien des Spiels.
    assert any((config.REPO_ROOT / "assets/kosmetik").glob("*.json"))

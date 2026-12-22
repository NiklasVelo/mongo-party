import pytest

from mongo_konten import admin_api

TOKEN = "t" * 40


@pytest.fixture
def admin(client, tmp_path, monkeypatch):
    f = tmp_path / "admin.token"
    f.write_text(TOKEN)
    monkeypatch.setattr(admin_api, "TOKEN_FILE", f)
    return {"Authorization": f"Bearer {TOKEN}"}


def test_needs_token_and_no_proxy(client, admin):
    assert client.get("/admin/v1/overview").status_code == 404
    assert client.get("/admin/v1/overview", headers={"Authorization": "Bearer falsch"}).status_code == 404
    assert client.get("/admin/v1/overview", headers={**admin, "X-Forwarded-For": "1.2.3.4"}).status_code == 404
    assert client.get("/admin/v1/overview", headers=admin).status_code == 200


def test_off_without_token_file(client, tmp_path, monkeypatch):
    monkeypatch.setattr(admin_api, "TOKEN_FILE", tmp_path / "fehlt")
    assert client.get("/admin/v1/overview", headers={"Authorization": "Bearer "}).status_code == 404


def test_actions(client, admin, register):
    acc = register()
    n = acc["player_id"]
    ov = client.get("/admin/v1/overview", headers=admin).json()
    assert [a["player_id"] for a in ov["accounts"]] == [n]
    r = client.post(f"/admin/v1/accounts/{n}/unlock-all", headers=admin, json={}).json()
    assert r["unlocked"] == ov["catalog_size"]
    assert client.post(f"/admin/v1/accounts/{n}/coins", headers=admin, json={"delta": 250}).json()["coins"] == 250
    temp = client.post(f"/admin/v1/accounts/{n}/password-reset", headers=admin, json={}).json()["temp_password"]
    assert client.post("/v1/login", json={"username": acc["username"], "password": temp}).status_code == 200
    assert client.post(f"/admin/v1/accounts/{n}/name", headers=admin, json={"name": "Neuer Name"}).json()["name"] == "Neuer Name"
    client.post(f"/admin/v1/accounts/{n}/ban", headers=admin, json={})
    assert client.get(f"/admin/v1/accounts/{n}", headers=admin).json()["status"] == "banned"
    client.post(f"/admin/v1/accounts/{n}/unban", headers=admin, json={})
    client.post(f"/admin/v1/accounts/{n}/progress-reset", headers=admin, json={})
    d = client.get(f"/admin/v1/accounts/{n}", headers=admin).json()
    assert d["coins"] == 0 and d["status"] == "active" and d["audit"]
    client.post(f"/admin/v1/accounts/{n}/delete", headers=admin, json={})
    assert client.get(f"/admin/v1/accounts/{n}", headers=admin).status_code == 404

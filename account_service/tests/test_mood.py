from mongo_konten import admin_api, db, servers


def _server(client):
    conn = db.connect(client.app.state.settings.db_path)
    try:
        with db.Tx(conn):
            key = servers.add_official(conn, "test", ["127.0.0.1:7777"])
    finally:
        conn.close()
    return {"X-Server-Key": key}


def _vote(key="a" * 32, votes=(3, 1, 0), won=0):
    games = ("sumo_ring", "malerei", "stichfest")
    return {"key": key, "options": [{"minigame": g, "votes": v, "won": i == won} for i, (g, v) in enumerate(zip(games, votes))]}


def test_only_official_servers(client):
    assert client.post("/v1/server/votes", json=_vote()).status_code == 403
    assert client.post("/v1/server/ratings", json={"key": "b" * 32, "minigame": "malerei", "up": 1, "down": 0}).status_code == 403


def test_counts_once_and_shows_in_overview(client, tmp_path, monkeypatch):
    head = _server(client)
    assert client.post("/v1/server/votes", json=_vote(), headers=head).json() == {"counted": True}
    assert client.post("/v1/server/votes", json=_vote(), headers=head).json() == {"counted": False}
    client.post("/v1/server/votes", json=_vote("c" * 32, (0, 2, 2), 2), headers=head)
    rating = {"key": "b" * 32, "minigame": "malerei", "up": 4, "down": 1}
    client.post("/v1/server/ratings", json=rating, headers=head)
    client.post("/v1/server/ratings", json=rating, headers=head)
    token = tmp_path / "admin.token"
    token.write_text("t" * 40)
    monkeypatch.setattr(admin_api, "TOKEN_FILE", token)
    rows = client.get("/admin/v1/overview", headers={"Authorization": "Bearer " + "t" * 40}).json()["minigames"]
    stats = {r["minigame"]: r for r in rows}
    assert stats["sumo_ring"] == {"minigame": "sumo_ring", "title": "sumo_ring", "offered": 2, "won": 1, "votes": 3, "voters": 8,
                                  "thumbs_up": 0, "thumbs_down": 0}
    assert stats["stichfest"]["won"] == 1 and stats["stichfest"]["votes"] == 2
    assert (stats["malerei"]["thumbs_up"], stats["malerei"]["thumbs_down"]) == (4, 1)


def test_rejects_nonsense(client):
    head = _server(client)
    assert client.post("/v1/server/votes", json=_vote(votes=(-1, 0, 0)), headers=head).status_code == 422
    bad = {"key": "b" * 32, "minigame": "<script>", "up": 1, "down": 0}
    assert client.post("/v1/server/ratings", json=bad, headers=head).status_code == 422

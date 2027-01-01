"""Zentrale Gesamtrangliste: Formel, Gleichstand, Zeiträume, doppelte und fremde Meldungen, gelöschte und gesperrte Konten, Entfernen."""
from datetime import datetime

import pytest
from conftest import auth
from test_joining import official_key
from test_progress import round_body

from mongo_konten import admin, db, overall, security
from mongo_konten.rotation import TZ

WED = int(datetime(2027, 1, 13, 12, 0, tzinfo=TZ).timestamp())


@pytest.fixture
def world(client, clock, register, tmp_path, monkeypatch, capsys):
    clock.t = WED
    return World(client, clock, register, tmp_path, official_key(tmp_path, monkeypatch, capsys))


class World:
    def __init__(self, client, clock, register, tmp_path, key):
        self.client, self.clock, self.register, self.path = client, clock, register, tmp_path / "konten.db"
        self.server = {"X-Server-Key": key}
        self.count = 0
        self.people = {name: register(name=name) for name in ("Anna", "Bert", "Carl")}

    def id(self, name):
        return self.people[name]["player_id"]

    def round(self, winner, loser, minigame="kartrennen", key=None, **extra):
        """loser bekommt Platz 2. Liefert die Antwort."""
        self.count += 1
        body = round_body(key or f"r{self.count}", (self.id(winner), 1, 10), (self.id(loser), 2, 7)) | {"minigame": minigame} | extra
        r = self.client.post("/v1/server/results", json=body, headers=self.server)
        assert r.status_code == 200, r.text

    def values(self, key, *entries, fastest=True, kind="record", **extra):
        rows = [{"players": [{"player_id": self.id(n)}], "value": v} if kind == "record" else {"player_id": self.id(n), "value": v}
                for n, v in entries]
        r = self.client.post("/v1/server/records", json={"key": key, "fastest": fastest, kind: rows, **extra}, headers=self.server)
        assert r.status_code == 200, r.text

    def list(self, period="week", me=None):
        r = self.client.get("/v1/overall", params={"period": period}, headers=auth(self.people[me]["session_token"]) if me else {})
        assert r.status_code == 200, r.text
        return r.json()

    def rows(self, period="week"):
        return [(e["place"], e["name"], e["points"], e["wins"], e["rounds"]) for e in self.list(period)["entries"]]

    def db(self):
        return db.connect(self.path)


def test_empty(world):
    got = world.list("week", me="Anna")
    assert got["entries"] == [] and got["total"] == 0 and got["me"] == {"place": None, "points": 0, "wins": 0, "rounds": 0}
    assert got["rules"] == {"places": 10, "wins": 5}
    assert world.client.get("/v1/overall", params={"period": "year"}).status_code == 422
    assert world.client.get("/v1/overall", headers=auth("abgelaufen")).json()["me"] is None


def test_formula(world):
    """Breite schlägt Masse: Anna gewinnt 20-mal dasselbe Spiel, Bert ist in zweien vorn dabei."""
    for _ in range(20):
        world.round("Anna", "Carl")
    world.round("Bert", "Carl", "sumo_ring")
    world.values("kartrennen", ("Anna", 62.0), ("Bert", 60.0), ("Carl", 70.0))
    world.values("sand_run", ("Bert", 300), ("Carl", 200), fastest=False)
    assert world.rows() == [(1, "Bert", 10 + 10 + 1, 1, 1), (2, "Carl", 8 + 9, 0, 21), (3, "Anna", 9 + overall.WIN_CAP, 20, 20)]
    assert world.rows("week") == world.rows("month") == world.rows("all")


def test_best_list_of_a_minigame_counts(world):
    """Varianten und Mutationen sind eigene Listen: Es zählt nur der beste Platz im Minispiel, nicht jede Variante extra."""
    world.values("kartrennen", ("Anna", 62.0), ("Bert", 60.0))
    world.values("kartrennen/Mutation Eis", ("Anna", 80.0))
    world.values("kartrennen", ("Anna", 20.0), ("Bert", 21.0), kind="board")
    assert [r[:3] for r in world.rows()] == [(1, "Anna", 10), (1, "Bert", 10)]


def test_ties_share_the_place(world):
    world.values("kartrennen", ("Anna", 60.001), ("Bert", 60.0), ("Carl", 61.0))
    assert [r[:3] for r in world.rows()] == [(1, "Anna", 10), (1, "Bert", 10), (3, "Carl", 8)]
    assert world.list(me="Bert")["me"]["place"] == 1 and world.list(me="Carl")["me"]["place"] == 3
    assert [e["me"] for e in world.list(me="Carl")["entries"]] == [False, False, True]


def test_only_ten_places_and_moving_up(world):
    for i in range(9):
        name = f"Extra{i}"
        row = world.db().execute("INSERT INTO accounts (number, display_name, name_key, created_at, player_id, pw_hash) VALUES (?,?,?,0,?,'x') "
                                 "RETURNING player_id", (str(i), name, name.lower(), f"{i:016x}")).fetchone()
        world.people[name] = {"player_id": row[0]}
    world.values("kartrennen", *[(f"Extra{i}", 50.0 + i) for i in range(9)], ("Anna", 60.0), ("Bert", 61.0))
    points = {r[1]: r[2] for r in world.rows()}
    assert points["Extra0"] == 10 and points["Anna"] == 1 and "Bert" not in points
    world.values("kartrennen", ("Bert", 40.0))
    points = {r[1]: r[2] for r in world.rows()}
    assert points["Bert"] == 10 and points["Extra0"] == 9 and "Anna" not in points


def test_all_win_or_alone_is_no_win(world):
    world.client.post("/v1/server/results", json=round_body("x", (world.id("Anna"), 1, 10), (world.id("Bert"), 1, 10)), headers=world.server)
    world.client.post("/v1/server/results", json=round_body("y", (world.id("Anna"), 1, 10)), headers=world.server)
    assert world.rows() == [] and world.list(me="Anna")["me"] == {"place": None, "points": 0, "wins": 0, "rounds": 1}


def test_same_report_twice(world):
    for _ in range(3):
        world.round("Anna", "Bert", key="gleich")
        world.values("kartrennen", ("Anna", 60.0))
    assert world.rows() == [(1, "Anna", 11, 1, 1)]


@pytest.mark.parametrize("before, after, changes", [
    ((2027, 1, 17, 23, 59, 59), (2027, 1, 18, 0, 0, 0), {"week"}),           # Sonntag auf Montag
    ((2027, 1, 31, 23, 59, 59), (2027, 2, 1, 0, 0, 0), {"week", "month"}),   # Monatswechsel an einem Montag
    ((2027, 6, 30, 23, 59, 59), (2027, 7, 1, 0, 0, 0), {"month"}),           # mitten in der Woche, Sommerzeit
    ((2026, 12, 31, 23, 59, 59), (2027, 1, 1, 0, 0, 0), {"month"}),          # Jahreswechsel: die Woche läuft weiter
    ((2027, 3, 28, 23, 59, 59), (2027, 3, 29, 0, 0, 0), {"week"}),           # Woche mit Umstellung auf Sommerzeit
])
def test_borders(world, before, after, changes):
    def at(parts):
        return int(datetime(*parts, tzinfo=TZ).timestamp())
    assert at(after) - at(before) == 1
    world.clock.t = at(before)
    world.round("Anna", "Bert")
    ends = {p: world.list(p)["ends_at"] for p in ("week", "month")}
    world.clock.t = at(after)
    for period in ("week", "month"):
        assert (world.rows(period) == []) == (period in changes), period
        assert (ends[period] == at(after)) == (period in changes), period
    assert world.rows("all") == [(1, "Anna", 1, 1, 1)]


def test_late_report_counts_for_its_own_week(world):
    sunday = int(datetime(2027, 1, 17, 23, 50, tzinfo=TZ).timestamp())
    world.clock.t = sunday + 3600  # schon Montag
    world.round("Anna", "Bert", finished_at=sunday)
    world.values("kartrennen", ("Anna", 60.0), finished_at=sunday)
    assert world.rows("week") == [] and world.rows("month") == [(1, "Anna", 11, 1, 1)]
    world.round("Anna", "Bert", finished_at=sunday + 10 ** 9)  # Uhr des Servers geht vor: zählt als jetzt
    assert world.rows("week") == [(1, "Anna", 1, 1, 1)]


def test_old_periods_are_forgotten(world):
    world.round("Anna", "Bert")
    for _ in range(10):
        world.clock.advance(7 * 86400)
        world.round("Anna", "Bert")
    conn = world.db()
    for table in ("overall_rounds", "overall_scores"):
        periods = {r[0] for r in conn.execute(f"SELECT DISTINCT period FROM {table}")}
        assert len(periods) == 5 and "all" in periods, periods
    assert world.rows("all") == [(1, "Anna", 5, 11, 11)]


def test_other_servers_and_unranked_rounds_do_not_count(world):
    key = {"X-Server-Key": "f" * 40}  # fremder Server, wie servers.announce ihn anlegt
    world.db().execute("INSERT INTO servers (name, key_hash, addresses, official, created_at) VALUES ('fremd', ?, '[]', 0, 0)",
                       (security.token_hash(key["X-Server-Key"]),))
    body = round_body("fremd", (world.id("Anna"), 1, 10), (world.id("Bert"), 2, 7))
    values = {"key": "kartrennen", "record": [{"players": [{"player_id": world.id("Anna")}], "value": 1}]}
    for headers in (key, {"X-Server-Key": "x"}, {}):
        assert world.client.post("/v1/server/results", json=body, headers=headers).json()["error"] == "not_official"
        assert world.client.post("/v1/server/records", json=values, headers=headers).status_code == 403
    world.round("Anna", "Bert", ranked=False)
    world.values("kartrennen", ("Anna", 60.0), ranked=False)
    assert world.rows("all") == [] and world.client.get("/v1/records").json()["records"]["kartrennen"]["name"] == "Anna"


def test_deleted_account_disappears(world):
    world.round("Anna", "Bert")
    world.values("kartrennen", ("Anna", 60.0), ("Bert", 61.0))
    r = world.client.request("DELETE", "/v1/me", json={"password": "geheim123"}, headers=auth(world.people["Anna"]["session_token"]))
    assert r.status_code == 200
    for period in ("week", "month", "all"):
        assert world.rows(period) == [(1, "Bert", 10, 0, 1)]  # rückt auf
    conn = world.db()
    for table in ("overall_rounds", "overall_values", "overall_places", "overall_scores"):
        assert conn.execute(f"SELECT COUNT(*) FROM {table} WHERE account_id = 1").fetchone()[0] == 0, table


def test_banned_account_is_hidden_until_unbanned(world, capsys):
    world.round("Anna", "Bert")
    world.values("kartrennen", ("Anna", 60.0), ("Bert", 61.0))
    before = world.rows()
    admin.main(["sperren", world.id("Anna")])
    assert world.rows() == [(1, "Bert", 10, 0, 1)]
    admin.main(["entsperren", world.id("Anna")])
    assert world.rows() == before == [(1, "Anna", 11, 1, 1), (2, "Bert", 9, 0, 1)]


def test_rename_shows_the_new_name(world):
    world.round("Anna", "Bert")
    admin.main(["name", world.id("Anna"), "Zora"])
    assert world.rows()[0][1] == "Zora"


def test_remove_reports_of_one_server(world, capsys):
    """Was ein Server falsch gemeldet hat, geht gezielt weg; der echte Wert davor kommt wieder hervor."""
    world.values("kartrennen", ("Anna", 60.0), ("Bert", 55.0), game_version="3.8.0")
    world.round("Anna", "Bert", game_version="3.8.0")
    before = world.rows("all")
    good, capsys_out = dict(world.server), capsys.readouterr()
    admin.main(["server-neu", "zweiter", "zwei.example:7777"])
    world.server = {"X-Server-Key": max(capsys.readouterr().out.split(), key=len)}
    world.values("kartrennen", ("Anna", 0.5), game_version="3.9.0")
    world.round("Anna", "Bert", game_version="3.9.1")
    assert world.rows("all")[0][:3] == (1, "Anna", 12)
    admin.main(["rangliste-entfernen", "zweiter", "3.9.0"])
    assert world.rows("all")[0][:3] == (1, "Anna", 11)
    public_id = world.db().execute("SELECT public_id FROM servers WHERE name = 'zweiter'").fetchone()[0]
    admin.main(["server-entfernen", "zweiter"])
    admin.main(["rangliste-entfernen", public_id])
    assert world.rows("all") == before and good != world.server


def test_computed_tables_match_a_rebuild(world):
    """Nach vielen gemischten Meldungen steht dasselbe da wie nach einem Neuaufbau."""
    names = ["Anna", "Bert", "Carl"]
    for i in range(40):
        a, b = names[i % 3], names[(i * 7 + 1) % 3]
        if a != b:
            world.round(a, b, f"spiel{i % 4}")
        world.values(f"spiel{i % 4}/v{i % 2}", (a, 50 + (i * 37) % 23), (b, 50 + (i * 11) % 23), fastest=i % 4 < 2)
        world.clock.advance(20 * 3600)
    conn = world.db()

    def tables():
        return [[tuple(r) for r in conn.execute(f"SELECT * FROM {t} ORDER BY 1, 2, 3")] for t in ("overall_places", "overall_scores")]
    before = tables()
    with db.Tx(conn):
        overall.rebuild(conn)
    assert len(before[1]) > 9 and tables() == before


def test_queries_use_the_index(world):
    """Die Liste bleibt auch mit vielen Spielern schnell: Gelesen wird nach Punkten sortiert aus dem Index."""
    plan = [r["detail"] for r in world.db().execute("EXPLAIN QUERY PLAN SELECT s.*, a.display_name FROM overall_scores s JOIN accounts a "
            "ON a.id = s.account_id WHERE s.period = 'all' AND s.points > 0 ORDER BY s.points DESC, s.account_id LIMIT 100")]
    assert any("overall_scores_order" in d for d in plan) and not any("TEMP B-TREE" in d for d in plan), plan

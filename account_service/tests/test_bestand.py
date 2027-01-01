"""Bestand übersteht die Migrationen 011 bis 013: Datenbank auf Stand 010 mit Beispieldaten füllen, Dienst starten,
Vorher und Nachher Zeile für Zeile vergleichen. Dazu die Herkunft des Altbestands und neuer Freischaltungen."""
import json
import sqlite3

import pytest
from conftest import auth, make_client
from test_joining import official_key
from test_progress import round_body

from mongo_konten import admin, backfill, config, db, origins, progress, rotation, security

NOW = 1_800_000_000
HOSTING = {"switches", "hosted", "server_invites", "server_bans", "server_reports"}
OVERALL = {"overall_rounds", "overall_values", "overall_places", "overall_scores"}
OLD = 10                    # letzte Migration vor diesem Umbau
TOKEN = "sitzung-anna"
SERVER_KEY = "schluessel-vps"
CAT = progress.Rules(config.REPO_ROOT / "assets").catalog


def state(version=4, unlocked=(), coins=0, tier=0, xp=0, wins=0, mini=None, equipped=None):
    return {"version": version, "counts": {"rounds": 40, "wins": wins, "points": 300}, "minigame_wins": mini or {},
            "streak": 1, "unlocked": list(unlocked), "equipped": equipped or {}, "emote_wheel": [],
            "last_round": "", "last_match": "", "pass": {"xp": xp, "tier": tier, "coins": coins, "earned": coins}}


START = sorted(c.id for c in CAT.values() if c.unlock_type == "start")
# Konto 1: Startstücke, Erfolg, Pass, Kauf, Admin und ein Stück, dessen Herkunft niemand mehr kennt
ANNA = state(unlocked=[*START, "propellermuetze", "wollmuetze_rot", "raeubermaske", "triple_t", "skimaske", "gibtsnichtmehr"],
             coins=1234, tier=5, xp=20000, wins=3, mini={"flieger": 2}, equipped={"face": "raeubermaske"})


def fill(conn):
    pw, code = security.hash_password("geheim123"), security.hash_password("K7QX9M2DHT4R0BWE")
    rows = [  # id, number, pw_hash, name, status, username, player_id, recovery_hash
        (1, "1000000000000011", pw, "Anna", "active", "Anna", "00000000000000a1", code),
        (2, "1000000000000022", pw, "Bert", "active", None, "00000000000000b2", security.hash_password("1000000000000022")),
        (3, "1000000000000033", pw, "Carl", "banned", "Carl", "00000000000000c3", code),
        (4, "1000000000000044", None, None, "deleted", "Dora", "00000000000000d4", None),
        (5, "1000000000000055", pw, "Emil", "active", "Emil", "00000000000000e5", code),
    ]
    for i, number, pw_hash, name, status, user, pid, rec in rows:
        conn.execute("INSERT INTO accounts (id, number, pw_hash, display_name, name_key, created_at, status, username, "
                     "username_key, username_freed_at, recovery_hash, recovery_set_at, player_id) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)",
                     (i, number, pw_hash, name, name and name.casefold(), NOW - 1000, status, user, user and user.lower(),
                      NOW + 86400 if status == "deleted" else None, rec, NOW - 900, pid))
    conn.execute("INSERT INTO sessions (account_id, token_hash, created_at, expires_at, last_used_at) VALUES (1, ?, ?, ?, ?)",
                 (security.token_hash(TOKEN), NOW - 500, NOW + 86400 * 80, NOW - 500))
    conn.execute("INSERT INTO servers (id, name, key_hash, addresses, created_at) VALUES (7, 'vps', ?, '[\"x:7777\"]', ?)",
                 (security.token_hash(SERVER_KEY), NOW - 5000))
    for account, data in ((1, ANNA), (2, {"version": 1}), (3, state(version=2, unlocked=["wurm", "tanzen"], wins=6)),
                          (5, state(unlocked=[*START, *sorted(CAT)], coins=5))):
        conn.execute("INSERT INTO progress VALUES (?, ?, ?)", (account, json.dumps(dict(data)), NOW - 300))
    conn.execute("INSERT INTO purchases (id, account_id, item, price, at) VALUES (31, 1, 'raeubermaske', 600, ?)", (NOW - 250,))
    conn.execute("INSERT INTO purchases (id, account_id, item, price, at, refunded_at) VALUES (32, 1, 'skimaske', 300, ?, ?)",
                 (NOW - 240, NOW - 230))
    conn.execute("INSERT INTO coin_ledger (account_id, delta, reason, ref, balance, at) VALUES (1, -600, 'shop', 'raeubermaske', 1234, ?)", (NOW - 250,))
    # Admin: vor Migration 008 mit der Kontonummer, danach mit der Spieler-ID; „alles“ nennt die Stücke nicht
    conn.execute("INSERT INTO audit (at, actor, action, detail) VALUES (?, 'admin', 'unlock', '1000000000000011 triple_t')", (NOW - 200,))
    conn.execute("INSERT INTO audit (at, actor, action, detail) VALUES (?, 'portal', 'unlock_all', '00000000000000e5 +99')", (NOW - 200,))
    conn.execute("INSERT INTO results (server_id, round_key, account_id, payload, applied_at) VALUES (7, 'r1', 1, '{}', ?)", (NOW - 200,))
    conn.execute("INSERT INTO presence VALUES (5, 'fenster-aaaaaaaa', 'x:7777', ?, ?)", (NOW - 5, NOW + 4))
    for key, value, fast, holders in (("kart", 61.2, 1, [{"account_id": 1, "name": ""}]),
                                      ("imbiss", 300, 0, [{"account_id": 2, "name": ""}, {"account_id": 4, "name": ""}])):
        conn.execute("INSERT INTO records VALUES (?, ?, ?, ?, '2026-12-01', 7, ?)", (key, value, fast, json.dumps(holders), NOW - 100))
    for holder, account, name, value in (("a:1", 1, "", 30.5), ("a:4", 4, "", 31), ("g:bot1", None, "Bot1", 32)):
        conn.execute("INSERT INTO board_entries VALUES ('kart/runde', ?, ?, ?, ?, 1, '2026-12-01', ?)", (holder, account, name, value, NOW - 100))
    conn.execute("INSERT INTO minigame_stats VALUES ('flieger', 'Flieger', 4, 2, 9, 12, 5, 1)")


def dump(path) -> dict:
    conn = sqlite3.connect(path)
    conn.row_factory = sqlite3.Row
    try:
        tables = [r[0] for r in conn.execute("SELECT name FROM sqlite_master WHERE type = 'table'")]
        return {t: [dict(r) for r in conn.execute(f"SELECT rowid AS _rowid, * FROM {t} ORDER BY rowid")] for t in tables}
    finally:
        conn.close()


@pytest.fixture
def old_db(tmp_path, clock):
    path = tmp_path / "konten.db"
    conn = db.connect(path)
    for file in sorted(db.MIGRATIONS.glob("*.sql")):
        if int(file.name[:3]) <= OLD:
            conn.executescript(f"BEGIN;\n{file.read_text()}\nCOMMIT;")
    conn.execute(f"PRAGMA user_version = {OLD}")
    with db.Tx(conn):
        fill(conn)
    conn.close()
    return path


def test_nothing_is_lost(old_db, tmp_path):
    before = dump(old_db)
    assert "unlock_origins" not in before and len(before) >= 14
    make_client(tmp_path, test_mode=False)
    make_client(tmp_path, test_mode=False)  # zweiter Start ändert nichts mehr
    after = dump(old_db)
    for table, rows in before.items():
        kept = [{k: r[k] for k in old} for old, r in zip(rows, after[table])]
        assert kept == rows and len(after[table]) == len(rows), table
    assert set(after) - set(before) == {"account_identities", "unlock_origins", "round_hosts", "rounds", *HOSTING, *OVERALL}
    assert all(after[t] == [] for t in HOSTING)  # auch der Schalter der Serverliste: ab Werk aus
    assert after["account_identities"] == after["round_hosts"] == after["rounds"] == []
    assert all(r["server_id"] is None and r["game_version"] == "" for r in after["board_entries"])
    assert all(r["server_id"] == 7 and r["game_version"] == "" for r in after["records"])
    conn = sqlite3.connect(old_db)
    assert conn.execute("PRAGMA foreign_key_check").fetchall() == []
    assert conn.execute("PRAGMA integrity_check").fetchone()[0] == "ok"
    conn.close()


def test_old_accounts_work_as_before(old_db, tmp_path):
    client = make_client(tmp_path, test_mode=False)
    me = client.get("/v1/me", headers=auth(TOKEN)).json()  # die Sitzung von vorher gilt weiter
    assert me["username"] == "Anna" and me["needs_username"] is False
    assert set(ANNA["unlocked"]) <= set(me["progress"]["unlocked"])
    assert me["progress"]["pass"]["coins"] == 1234 and me["progress"]["equipped"] == {"face": "raeubermaske"}
    assert client.post("/v1/login", json={"username": "anna", "password": "geheim123"}).status_code == 200
    bert = client.post("/v1/login", json={"account_number": "1000 0000 0000 0022", "password": "geheim123"}).json()
    assert bert["needs_username"] is True and bert["account_number"] == "1000000000000022"
    assert client.post("/v1/login", json={"username": "Carl", "password": "geheim123"}).status_code == 401
    boards = client.get("/v1/records").json()
    assert boards["records"]["kart"] == {"value": 61.2, "name": "Anna", "date": "2026-12-01"}
    assert [(e["name"], e["value"]) for e in boards["boards"]["kart/runde"]] == [
        ("Anna", 30.5), ("gelöschter Spieler", 31), ("Bot1", 32)]


def test_overall_starts_with_what_is_stored(old_db, tmp_path):
    """Migration 019: „gesamt“ beginnt mit Rekorden, Bestenlisten und Siegen, die gespeichert sind; Woche und Monat leer."""
    client = make_client(tmp_path, test_mode=False)
    got = client.get("/v1/overall", params={"period": "all"}, headers=auth(TOKEN)).json()
    # Anna: Rekord und schnellste Runde in kart (bester Platz zählt), 2 Siege in flieger; 1 Sieg ohne Minispiel gibt keine Punkte.
    # Carl ist gesperrt, Dora gelöscht; beide fehlen.
    assert [(e["place"], e["name"], e["points"], e["wins"], e["rounds"]) for e in got["entries"]] == [(1, "Anna", 12, 3, 40), (2, "Bert", 10, 0, 0)]
    assert got["me"] == {"place": 1, "points": 12, "wins": 3, "rounds": 40}
    for period in ("week", "month"):
        assert client.get("/v1/overall", params={"period": period}).json()["entries"] == []
    after = dump(old_db)
    assert {(r["account_id"], r["list"]) for r in after["overall_values"]} == {(1, "record:kart"), (1, "board:kart/runde"), (2, "record:imbiss")}
    assert all(r["server"] == after["servers"][0]["public_id"] for r in after["overall_values"] if r["list"].startswith("record:"))
    make_client(tmp_path, test_mode=False)  # zweiter Start ändert nichts
    assert dump(old_db) == after


def test_overall_from_database_018(old_db, tmp_path):
    """Nur der letzte Schritt (018 auf 019), dazu ein Fortschritt, der kein gültiges JSON ist."""
    conn = db.connect(old_db)
    for file in sorted(db.MIGRATIONS.glob("*.sql")):
        if OLD < int(file.name[:3]) <= 18:
            conn.executescript(f"BEGIN;\n{file.read_text()}\nCOMMIT;")
    conn.execute("PRAGMA user_version = 18")
    conn.execute("UPDATE progress SET data = 'kaputt{' WHERE account_id = 2")
    conn.close()
    before = dump(old_db)
    assert db.migrate(old_db) >= 19
    after = dump(old_db)
    untouched = set(before) - {"accounts"}  # dort ergänzt backfill.py Fehlendes
    assert {t: after[t] for t in untouched} == {t: before[t] for t in untouched}
    rounds = sorted((r["account_id"], r["minigame"], r["wins"], r["rounds"]) for r in after["overall_rounds"])
    assert rounds == [(1, "", 1, 40), (1, "flieger", 2, 0), (3, "", 6, 40), (5, "", 0, 40)]


def sources(path, account_id) -> dict:
    conn = db.connect(path)
    try:
        return {k: v["source"] for k, v in origins.of_account(conn, account_id).items()}
    finally:
        conn.close()


def test_origins_of_old_unlocks(old_db, tmp_path):
    make_client(tmp_path, test_mode=False)
    conn = db.connect(old_db)
    anna = origins.of_account(conn, 1)
    conn.close()
    assert set(anna) == set(ANNA["unlocked"])
    assert all(anna[i]["source"] == "start" for i in START)
    assert anna["raeubermaske"] == {"source": "coins", "ref": "31", "at": NOW - 250}
    assert anna["triple_t"] == {"source": "admin", "ref": "", "at": NOW - 200}
    assert anna["propellermuetze"] == {"source": "achievement", "ref": "", "at": None}
    assert anna["wollmuetze_rot"] == {"source": "pass", "ref": "2", "at": None}
    assert anna["skimaske"]["source"] == "legacy"        # Kauf erstattet, trotzdem noch da: nicht belegbar
    assert anna["gibtsnichtmehr"]["source"] == "legacy"  # steht nicht mehr im Katalog
    # „alles freischalten“: nichts davon ist belegt außer den Startstücken
    emil = sources(old_db, 5)
    assert {emil[c.id] for c in CAT.values() if c.unlock_type in ("shop", "pass", "win_minigame")} == {"legacy"}
    # Kopfstand war früher ein Erfolg und wird übernommen; entzogene Emotes stehen nicht da
    carl = sources(old_db, 3)
    assert carl["kopfstand"] == "legacy" and "wurm" not in carl


def test_new_unlocks_name_their_origin(client, register, tmp_path, monkeypatch, capsys):
    monkeypatch.setattr(rotation, "DAILY", 1000)
    rotation._selection.cache_clear()
    server = {"X-Server-Key": official_key(tmp_path, monkeypatch, capsys)}
    anna, bert = register(name="Anna"), register(name="Bert")
    pid, path = anna["player_id"], tmp_path / "konten.db"
    for i in range(50):
        client.post("/v1/server/results", json=round_body(f"r{i}", (pid, 1, 10), (bert["player_id"], 2, 7)), headers=server)
    for i in range(25):
        client.post("/v1/server/events", json={"event_key": f"e{i}", "player_id": pid, "key": "tung_hits"}, headers=server)
    admin.main(["muenzen", pid, "+5000"])
    admin.main(["freischalten", pid, "skimaske"])
    r = client.post("/v1/shop/buy", json={"item": "raeubermaske", "price": 600}, headers=auth(anna["session_token"]))
    assert r.status_code == 200
    unlocked = client.get("/v1/me", headers=auth(anna["session_token"])).json()["progress"]["unlocked"]
    conn = db.connect(path)
    got = origins.of_account(conn, 1)
    purchase = conn.execute("SELECT id FROM purchases").fetchone()["id"]
    conn.close()
    assert set(got) == set(unlocked) and "legacy" not in {o["source"] for o in got.values()}
    assert got["raeubermaske"] == {"source": "coins", "ref": str(purchase), "at": NOW}
    assert got["skimaske"] == {"source": "admin", "ref": "", "at": NOW}
    assert got["wollmuetze_rot"] == {"source": "pass", "ref": "2", "at": NOW}
    assert got["propellermuetze"] == got["triple_t"] == {"source": "achievement", "ref": "", "at": NOW}
    assert got[START[0]]["source"] == "start"
    # Zurücksetzen löscht auch die Herkunft
    admin.main(["fortschritt-reset", pid])
    assert sources(path, 1) == {}
    rotation._selection.cache_clear()


def test_first_origin_stays(old_db, tmp_path):
    """Neue Speicherungen ändern vorhandene Zeilen nicht; fehlende (alter Dienst lief zwischendurch) kommen dazu."""
    client = make_client(tmp_path, test_mode=False)
    conn = db.connect(old_db)
    conn.execute("DELETE FROM unlock_origins WHERE account_id = 1 AND item IN ('raeubermaske', 'skimaske')")
    client.put("/v1/me/equipped", json={"equipped": {}}, headers=auth(TOKEN))
    got = origins.of_account(conn, 1)
    conn.close()
    assert got["raeubermaske"]["source"] == "coins" and got["skimaske"]["source"] == "legacy" and got["triple_t"]["source"] == "admin"


def test_records_name_server_and_version(old_db, tmp_path):
    client = make_client(tmp_path, test_mode=False)
    server = {"X-Server-Key": SERVER_KEY}

    def post(value, **extra):
        body = {"key": "kart/runde", "fastest": True, "board": [{"player_id": "00000000000000a1", "value": value}],
                "record": [{"players": [{"player_id": "00000000000000a1"}], "value": value}], **extra}
        assert client.post("/v1/server/records", json=body, headers=server).status_code == 200
        after = dump(old_db)
        return next(r for r in after["board_entries"] if r["holder"] == "a:1"), next(r for r in after["records"] if r["key"] == "kart/runde")

    board, _ = post(31.0, game_version="9.9.9")  # nicht besser: alter Eintrag samt unbekannter Herkunft bleibt
    assert board["value"] == 30.5 and board["server_id"] is None and board["game_version"] == ""
    for row in post(29.0, game_version="3.6.0"):
        assert row["value"] == 29.0 and row["server_id"] == 7 and row["game_version"] == "3.6.0"
    for row in post(28.0):  # Server ohne das neue Feld meldet weiter
        assert row["value"] == 28.0 and row["server_id"] == 7 and row["game_version"] == ""
    for row in post(27.0, game_version="x" * 150):  # zu lang: gekürzt statt abgelehnt
        assert row["value"] == 27.0 and len(row["game_version"]) == 40
    # Server entfernt: Eintrag bleibt
    conn = db.connect(old_db)
    conn.execute("DELETE FROM servers")
    conn.close()
    assert client.get("/v1/records").json()["boards"]["kart/runde"][0]["value"] == 27.0


def test_backfill_leaves_accounts_alone(old_db, tmp_path):
    make_client(tmp_path, test_mode=False)
    conn = db.connect(old_db)
    assert backfill.run(conn, old_db) == {"player_id": 0, "recovery": 0}
    assert origins.backfill(conn, progress.Rules(config.REPO_ROOT / "assets")) == 0
    conn.close()

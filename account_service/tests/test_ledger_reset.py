"""Zurücksetzen durch den Admin steht im Münzbuch: Summe = Kontostand, in derselben Transaktion."""
import json

import pytest
from test_rebuy import buy, coins, path, rows  # noqa: F401  (path ist eine Fixture)
from test_shop import everything_on_offer  # noqa: F401  (gilt von selbst für alle Tests hier)

from mongo_konten import admin, db, ledger, progress


def book(path):
    return rows(path, "SELECT delta, reason, ref, balance FROM coin_ledger ORDER BY id")


def total(path):
    return rows(path, "SELECT COALESCE(SUM(delta), 0) FROM coin_ledger")[0][0]


def earn_from_pass(path, amount):
    """Der Pass zahlt ein, ohne Zeile im Buch."""
    conn = db.connect(path)
    try:
        with db.Tx(conn):
            data = json.loads(conn.execute("SELECT data FROM progress").fetchone()[0])
            data["pass"]["coins"] += amount
            conn.execute("UPDATE progress SET data = ?", (json.dumps(data),))
    finally:
        conn.close()


def test_reset_writes_one_balancing_row(client, register, path):
    acc = register()
    admin.main(["muenzen", acc["player_id"], "+700"])
    assert buy(client, acc["session_token"]).status_code == 200
    admin.main(["fortschritt-reset", acc["player_id"]])
    assert book(path)[2:] == [(-100, "admin", ledger.RESET, 0)]
    assert total(path) == coins(client, acc["session_token"]) == 0
    admin.main(["fortschritt-reset", acc["player_id"]])  # noch einmal: nichts mehr auszugleichen
    assert len(book(path)) == 3


def test_coins_from_the_pass_are_entered_first(client, register, path):
    acc = register()
    admin.main(["muenzen", acc["player_id"], "+700"])
    buy(client, acc["session_token"])
    earn_from_pass(path, 250)
    admin.main(["fortschritt-reset", acc["player_id"]])
    assert book(path)[2:] == [(250, "admin", ledger.FROM_PASS, 350), (-350, "admin", ledger.RESET, 0)]
    assert total(path) == 0
    admin.main(["muenzen", acc["player_id"], "+40"])
    assert total(path) == coins(client, acc["session_token"]) == 40


def test_balance_zero_without_history(client, register, path):
    admin.main(["fortschritt-reset", register()["player_id"]])
    assert book(path) == []


def test_balance_zero_after_spending_pass_coins(client, register, path):
    """Stand 0, aber die Summe ist -600, weil der Pass die Münzen gezahlt hatte."""
    acc = register()
    admin.main(["muenzen", acc["player_id"], "+1"])
    earn_from_pass(path, 599)
    assert buy(client, acc["session_token"]).status_code == 200
    assert coins(client, acc["session_token"]) == 0 and total(path) == -599
    admin.main(["fortschritt-reset", acc["player_id"]])
    assert book(path)[2:] == [(599, "admin", ledger.FROM_PASS, 0)]
    assert total(path) == 0


def test_same_transaction(client, register, path, monkeypatch):
    """Scheitert das Zurücksetzen danach, bleiben Münzen und Buch, wie sie waren."""
    acc = register()
    admin.main(["muenzen", acc["player_id"], "+700"])
    before = book(path)

    def broken(*_):
        raise RuntimeError("kaputt")
    monkeypatch.setattr(progress.origins, "forget", broken)
    with pytest.raises(RuntimeError):
        admin.main(["fortschritt-reset", acc["player_id"]])
    assert book(path) == before and coins(client, acc["session_token"]) == 700


def test_other_accounts_untouched(client, register, path):
    a, b = register(name="Anna"), register(name="Bert")
    admin.main(["muenzen", a["player_id"], "+10"])
    admin.main(["muenzen", b["player_id"], "+20"])
    admin.main(["fortschritt-reset", a["player_id"]])
    assert rows(path, "SELECT account_id, SUM(delta) FROM coin_ledger GROUP BY account_id") == [(1, 0), (2, 20)]

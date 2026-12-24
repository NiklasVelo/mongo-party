"""Herkunft jeder Freischaltung (Tabelle unlock_origins).

Was freigeschaltet ist, entscheidet weiter allein progress.data.unlocked. progress.save ruft sync() auf; neue Wege
zu einem Stück geben dort ihre Herkunft mit (gained). Es zählt die erste Herkunft, sie wird nie überschrieben.
Fehlt die Angabe (Altbestand, Stücke von Anfang an, nachträglich erfüllte Bedingungen), wird nur eingetragen, was
sich belegen lässt, sonst LEGACY.
"""
from __future__ import annotations

import json
import sqlite3

from . import db
from .rules import stats

START = "start"                # von Anfang an frei
ACHIEVEMENT = "achievement"    # Erfolg (Bedingung im Spiel erfüllt)
PASS = "pass"                  # Battle Pass, ref = Stufe
COINS = "coins"                # mit Mongo-Münzen gekauft, ref = purchases.id
ADMIN = "admin"                # von Hand freigeschaltet
LEGACY = "legacy"              # unbekannt/übernommen
SOURCES = (START, ACHIEVEMENT, PASS, COINS, ADMIN, LEGACY)

Origin = tuple[str, str]       # (source, ref)


def by_rule(c) -> Origin:
    """Herkunft eines Stücks, dessen Bedingung erfüllt ist."""
    if c.unlock_type == "start":
        return START, ""
    if c.unlock_type == "pass":
        return PASS, str(c.unlock_count)
    return ACHIEVEMENT, ""


class _Evidence:
    """Belege eines Kontos: Käufe, Admin-Protokoll, erfüllte Bedingungen."""

    def __init__(self, conn: sqlite3.Connection, account_id: int, data: dict, catalog: dict):
        self.data, self.catalog = data, catalog
        self.bought = {r["item"]: r for r in conn.execute(
            "SELECT id, item, at FROM purchases WHERE account_id = ? AND currency = 'coins' AND refunded_at IS NULL "
            "AND reset_at IS NULL", (account_id,))}
        self.by_admin: dict[str, int] = {}
        account = conn.execute("SELECT number, player_id FROM accounts WHERE id = ?", (account_id,)).fetchone()
        idents = (account["number"], account["player_id"]) if account else ()
        # „freischalten“ schreibt "<Kennung des Kontos> stück stück …" (vor Migration 008 mit der Kontonummer)
        for ident in filter(None, idents):
            for r in conn.execute("SELECT at, detail FROM audit WHERE actor = 'admin' AND action = 'unlock' "
                                  "AND substr(detail, 1, ?) = ? ORDER BY id", (len(ident) + 1, ident + " ")):
                for item in r["detail"].split(" ")[1:]:
                    self.by_admin.setdefault(item, r["at"])

    def of(self, item: str) -> tuple[str, str, int | None]:
        if item in self.bought:
            row = self.bought[item]
            return COINS, str(row["id"]), row["at"]
        c = self.catalog.get(item)
        if c is not None and c.unlock_type == "start":
            return START, "", None
        if item in self.by_admin:
            return ADMIN, "", self.by_admin[item]
        if c is not None:
            reached, needed = stats.progress(c, self.data)
            if reached >= needed:
                return (*by_rule(c), None)
        return LEGACY, "", None


def of_account(conn: sqlite3.Connection, account_id: int) -> dict[str, dict]:
    return {r["item"]: {"source": r["source"], "ref": r["ref"], "at": r["at"]} for r in conn.execute(
        "SELECT * FROM unlock_origins WHERE account_id = ? ORDER BY item", (account_id,))}


def sync(conn: sqlite3.Connection, account_id: int, data: dict, catalog: dict,
         gained: dict[str, Origin] | None = None) -> None:
    """Zeilen an data["unlocked"] angleichen: fehlende eintragen, Zeilen verschwundener Stücke löschen
    (kommt ein Stück später neu, gilt die neue Herkunft). Aufrufer hält die Transaktion."""
    gained = gained or {}
    known = {r["item"] for r in conn.execute("SELECT item FROM unlock_origins WHERE account_id = ?", (account_id,))}
    unlocked = set(data["unlocked"])
    for item in known - unlocked:
        conn.execute("DELETE FROM unlock_origins WHERE account_id = ? AND item = ?", (account_id, item))
    missing = [item for item in data["unlocked"] if item not in known]
    if not missing:
        return
    evidence = None
    rows = []
    for item in missing:
        if item in gained:
            source, ref = gained[item]
            rows.append((account_id, item, source, ref, db.now()))
        else:
            evidence = evidence or _Evidence(conn, account_id, data, catalog)
            rows.append((account_id, item, *evidence.of(item)))
    conn.executemany("INSERT INTO unlock_origins (account_id, item, source, ref, at) VALUES (?, ?, ?, ?, ?)", rows)


def forget(conn: sqlite3.Connection, account_id: int) -> None:
    """Fortschritt gelöscht oder zurückgesetzt: Es gibt nichts mehr, das eine Herkunft hätte."""
    conn.execute("DELETE FROM unlock_origins WHERE account_id = ?", (account_id,))


def backfill(conn: sqlite3.Connection, rules) -> int:
    """Altbestand eintragen, liefert die Zahl der Konten. Läuft bei jedem Start des Dienstes, arbeitet aber nur
    Konten ohne jede Zeile ab. progress bleibt unberührt."""
    ids = [r["account_id"] for r in conn.execute(
        "SELECT account_id FROM progress WHERE account_id NOT IN (SELECT account_id FROM unlock_origins)")]
    done = 0
    for account_id in ids:
        with db.Tx(conn):
            row = conn.execute("SELECT data FROM progress WHERE account_id = ?", (account_id,)).fetchone()
            try:
                raw = json.loads(row["data"]) if row else None
            except ValueError:
                raw = None
            data = stats.normalize(raw, rules.cfg)
            if data["unlocked"]:
                sync(conn, account_id, data, rules.catalog)
                done += 1
    return done

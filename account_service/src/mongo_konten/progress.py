"""Fortschritt je Konto (Tabelle progress): lesen, Rundenergebnisse anwenden, Getragenes prüfen.

Gerechnet wird nur hier (rules/), das Spiel zeigt nur an. Ergebnisse kommen ausschließlich von offiziellen
Servern und zählen je (Server, round_key, Konto) genau einmal (Tabelle results).
"""
from __future__ import annotations

import json
import sqlite3
from pathlib import Path

from . import db
from .errors import ApiError
from .rules import battle_pass, catalog, stats

MAX_DATA = 64 * 1024


class Rules:
    """Daten aus assets/ (Kosmetik-Katalog und Battle Pass), einmal je Dienst geladen."""

    def __init__(self, assets_dir: Path):
        self.catalog = catalog.load(Path(assets_dir))
        self.cfg = battle_pass.load(Path(assets_dir) / "battle_pass.json")


def load(conn: sqlite3.Connection, account_id: int, rules: Rules) -> dict:
    """Stand des Kontos; Stücke von Anfang an sind immer freigeschaltet."""
    row = conn.execute("SELECT data FROM progress WHERE account_id = ?", (account_id,)).fetchone()
    raw = None
    if row:
        try:
            raw = json.loads(row["data"])
        except ValueError:
            raw = None
    data = stats.normalize(raw, rules.cfg)
    stats.collect_unlocks(data, rules.catalog)
    return data


def save(conn: sqlite3.Connection, account_id: int, data: dict) -> None:
    text = json.dumps(data, separators=(",", ":"))
    if len(text) > MAX_DATA:
        raise ApiError(507, "progress_too_big", "Fortschritt zu groß.")
    conn.execute(
        "INSERT INTO progress (account_id, data, updated_at) VALUES (?, ?, ?) "
        "ON CONFLICT(account_id) DO UPDATE SET data = excluded.data, updated_at = excluded.updated_at",
        (account_id, text, db.now()),
    )


def public(data: dict) -> dict:
    """Was Spiel und Server sehen (ohne die alten Doppelzähl-Schlüssel)."""
    return {k: v for k, v in data.items() if k not in ("last_round", "last_match")}


def worn(data: dict, rules: Rules) -> dict:
    """Getragenes, nur was (noch) erlaubt ist."""
    return stats.allowed_equipped(data["equipped"], data, rules.catalog)


def set_equipped(conn: sqlite3.Connection, account_id: int, wanted: dict, rules: Rules) -> dict:
    data = load(conn, account_id, rules)
    data["equipped"] = stats.allowed_equipped(wanted, data, rules.catalog)
    save(conn, account_id, data)
    return data["equipped"]


def set_emote_wheel(conn: sqlite3.Connection, account_id: int, wanted: list, rules: Rules) -> list[str]:
    """Belegung des Emote-Rads speichern; nur freigeschaltete Emotes ([] = von selbst belegen)."""
    data = load(conn, account_id, rules)
    data["emote_wheel"] = stats.allowed_wheel(wanted, data, rules.catalog)
    save(conn, account_id, data)
    return data["emote_wheel"]


def pass_view(data: dict, rules: Rules) -> dict:
    p = data["pass"]
    return {**p, "progress": battle_pass.progress(p["xp"], rules.cfg), **battle_pass.summary(rules.cfg)}


# --- Ergebnisse vom offiziellen Server ----------------------------------------------------------

def _claim(conn: sqlite3.Connection, server_id: int, key: str, account_id: int, payload: dict) -> bool:
    """True, wenn diese Meldung für das Konto neu ist (sonst wurde sie schon angewendet)."""
    cur = conn.execute(
        "INSERT OR IGNORE INTO results (server_id, round_key, account_id, payload, applied_at) VALUES (?, ?, ?, ?, ?)",
        (server_id, key, account_id, json.dumps(payload, separators=(",", ":")), db.now()),
    )
    return cur.rowcount == 1


def _finish(data: dict, rules: Rules) -> list[str]:
    tiers = battle_pass.advance(data, rules.cfg, rules.catalog)
    fresh = stats.collect_unlocks(data, rules.catalog)
    stats.place_new_emotes(data, fresh, rules.catalog)
    return fresh + [f"{battle_pass.FRESH_PREFIX}{t}" for t in tiers]


def _accounts(conn: sqlite3.Connection, numbers: list[str]) -> dict[str, int]:
    """Kontonummer -> id, nur aktive Konten."""
    found = {}
    for number in numbers:
        row = conn.execute("SELECT id FROM accounts WHERE number = ? AND status = 'active'", (number,)).fetchone()
        if row:
            found[number] = row["id"]
    return found


def apply_round(conn: sqlite3.Connection, server_id: int, body: dict, rules: Rules) -> dict:
    """body: round_key, minigame, team_round, seconds, players [{account_number ("" = Gast), place, points}].
    Liefert je Konto {fresh, progress}."""
    players = body["players"]
    ids = _accounts(conn, [p["account_number"] for p in players if p["account_number"]])
    results = [{"id": i + 1, "place": p["place"], "points": p["points"]} for i, p in enumerate(players)]
    answer = {}
    for i, p in enumerate(players):
        account_id = ids.get(p["account_number"])
        if account_id is None:
            continue
        data = load(conn, account_id, rules)
        fresh: list[str] = []
        if _claim(conn, server_id, body["round_key"], account_id, {"kind": "round", **p}):
            before = dict(data["counts"])
            data["last_round"] = ""  # Doppelzählung verhindert hier die Tabelle results
            if stats.add_round(data, results, i + 1, body["minigame"], body["team_round"], body["round_key"]):
                battle_pass.add_xp(data, battle_pass.round_xp(
                    data["counts"]["points"] - before["points"], data["counts"]["wins"] > before["wins"],
                    body["seconds"], rules.cfg), rules.cfg)
                fresh = _finish(data, rules)
                save(conn, account_id, data)
        answer[p["account_number"]] = {"fresh": fresh, "progress": public(data)}
    return answer


def apply_match(conn: sqlite3.Connection, server_id: int, body: dict, rules: Rules) -> dict:
    """body: round_key, players [{account_number, total, played}] (alle der Endwertung, Gäste mit "").
    Gezählt wird nur, wer in der Partie mindestens eine Runde gespielt hat (played)."""
    players = sorted(body["players"], key=lambda p: -p["total"])
    standings = [{"name": f"#{i}", "total": p["total"]} for i, p in enumerate(players)]
    ids = _accounts(conn, [p["account_number"] for p in players if p["account_number"] and p["played"]])
    answer = {}
    for i, p in enumerate(players):
        account_id = ids.get(p["account_number"])
        if account_id is None or not p["played"]:
            continue
        data = load(conn, account_id, rules)
        fresh: list[str] = []
        if _claim(conn, server_id, body["round_key"], account_id, {"kind": "match", **p}):
            wins_before = data["counts"]["match_wins"]
            data["last_match"] = ""
            if stats.add_match(data, standings, f"#{i}", body["round_key"]):
                battle_pass.add_xp(data, battle_pass.match_xp(data["counts"]["match_wins"] > wins_before, rules.cfg),
                                   rules.cfg)
                fresh = _finish(data, rules)
                save(conn, account_id, data)
        answer[p["account_number"]] = {"fresh": fresh, "progress": public(data)}
    return answer


def apply_event(conn: sqlite3.Connection, server_id: int, body: dict, rules: Rules) -> dict:
    """body: event_key (eindeutig), account_number, key (z. B. tung_hits), amount."""
    ids = _accounts(conn, [body["account_number"]])
    account_id = ids.get(body["account_number"])
    if account_id is None:
        raise ApiError(404, "unknown_account", "Konto unbekannt.")
    if body["key"] not in stats.EVENT_COUNTS:
        raise ApiError(422, "unknown_count", "Unbekannter Zähler.")
    data = load(conn, account_id, rules)
    fresh: list[str] = []
    if _claim(conn, server_id, "event:" + body["event_key"], account_id, {"kind": "event", **body}):
        if stats.add_count(data, body["key"], body["amount"]):
            fresh = _finish(data, rules)
            save(conn, account_id, data)
    return {body["account_number"]: {"fresh": fresh, "progress": public(data)}}

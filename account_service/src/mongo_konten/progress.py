"""Fortschritt je Konto (Tabelle progress): lesen, Rundenergebnisse anwenden, Getragenes prüfen.

Gerechnet wird nur hier (rules/), das Spiel zeigt nur an. Ergebnisse kommen ausschließlich von offiziellen
Servern und zählen je (Server, round_key, Konto) genau einmal (Tabelle results).
"""
from __future__ import annotations

import json
import sqlite3
from pathlib import Path

from . import accounts, db, ledger, origins, overall
from .errors import ApiError
from .messages import text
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
    # Nachgereicht: ein neues Emote auf einer längst erreichten Pass-Stufe kommt gleich aufs eigene Rad
    late = [cid for cid in stats.collect_unlocks(data, rules.catalog) if rules.catalog[cid].unlock_type == "pass"]
    stats.place_new_emotes(data, late, rules.catalog)
    return data


def save(conn: sqlite3.Connection, account_id: int, data: dict, rules: Rules,
         gained: dict[str, origins.Origin] | None = None) -> None:
    """gained: Herkunft der Stücke, die gerade eben dazukamen (origins.py). Neue Wege zu einem Stück geben sie
    immer mit, sonst steht dort „unbekannt“."""
    raw = json.dumps(data, separators=(",", ":"))
    if len(raw) > MAX_DATA:
        raise ApiError(507, "progress_too_big", text("progress_too_big"))
    conn.execute(
        "INSERT INTO progress (account_id, data, updated_at) VALUES (?, ?, ?) "
        "ON CONFLICT(account_id) DO UPDATE SET data = excluded.data, updated_at = excluded.updated_at",
        (account_id, raw, db.now()),
    )
    origins.sync(conn, account_id, data, rules.catalog, gained)


def _coins(conn: sqlite3.Connection, account_id: int) -> int:
    row = conn.execute("SELECT data FROM progress WHERE account_id = ?", (account_id,)).fetchone()
    try:
        return max(0, int(json.loads(row["data"])["pass"]["coins"])) if row else 0
    except (ValueError, KeyError, TypeError):
        return 0


def reset(conn: sqlite3.Connection, account_id: int) -> None:
    """Fortschritt auf null (nur Admin): Zähler, Freischaltungen, Pass und Münzen. Das Münzbuch bekommt eine
    Ausgleichszeile, seine Summe passt danach zum Kontostand. Käufe bleiben als Nachweis stehen, gelten aber nicht
    mehr; dasselbe Stück lässt sich neu kaufen. Aufrufer hält die Transaktion."""
    ledger.close(conn, account_id, _coins(conn, account_id))
    conn.execute("DELETE FROM progress WHERE account_id = ?", (account_id,))
    origins.forget(conn, account_id)
    conn.execute("UPDATE purchases SET reset_at = ? WHERE account_id = ? AND refunded_at IS NULL AND reset_at IS NULL",
                 (db.now(), account_id))


def public(data: dict) -> dict:
    """Was Spiel und Server sehen (ohne die alten Doppelzähl-Schlüssel)."""
    return {k: v for k, v in data.items() if k not in ("last_round", "last_match")}


def worn(data: dict, rules: Rules) -> dict:
    """Getragenes, nur was (noch) erlaubt ist."""
    return stats.allowed_equipped(data["equipped"], data, rules.catalog)


def set_equipped(conn: sqlite3.Connection, account_id: int, wanted: dict, rules: Rules) -> dict:
    data = load(conn, account_id, rules)
    data["equipped"] = stats.allowed_equipped(wanted, data, rules.catalog)
    save(conn, account_id, data, rules)
    return data["equipped"]


def set_emote_wheel(conn: sqlite3.Connection, account_id: int, wanted: list, rules: Rules) -> list[str]:
    """Belegung des Emote-Rads speichern; nur freigeschaltete Emotes ([] = von selbst belegen)."""
    data = load(conn, account_id, rules)
    data["emote_wheel"] = stats.allowed_wheel(wanted, data, rules.catalog)
    save(conn, account_id, data, rules)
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


def _finish(data: dict, rules: Rules) -> tuple[list[str], dict[str, origins.Origin]]:
    """Neue Stufen und Stücke vergeben. Liefert (Meldungen fürs Spiel, Herkunft der neuen Stücke)."""
    before = set(data["unlocked"])
    tiers = battle_pass.advance(data, rules.cfg, rules.catalog)
    from_pass = [cid for cid in data["unlocked"] if cid not in before]
    fresh = stats.collect_unlocks(data, rules.catalog)
    stats.place_new_emotes(data, from_pass + fresh, rules.catalog)
    gained = {cid: origins.by_rule(rules.catalog[cid]) for cid in fresh}
    by_item = {rules.cfg.REWARDS.get(t): t for t in tiers}
    gained.update({cid: (origins.PASS, str(by_item[cid])) for cid in from_pass})
    return fresh + [f"{battle_pass.FRESH_PREFIX}{t}" for t in tiers], gained


def _ident(p: dict) -> str:
    """Kennung eines gemeldeten Spielers: player_id, sonst das Feld account_number (3.0-Server)."""
    return p.get("player_id") or p.get("account_number") or ""


def _accounts(conn: sqlite3.Connection, idents: list[str], allow_number: bool) -> dict[str, int]:
    """Spieler-ID (Phase A auch alte Kontonummer) -> id, nur aktive Konten."""
    found = {}
    for ident in idents:
        row = accounts.by_ident(conn, ident, allow_number)
        if row is not None and row["status"] == "active":
            found[ident] = row["id"]
    return found


def apply_round(conn: sqlite3.Connection, server_id: int, body: dict, rules: Rules, allow_number: bool = True,
                overall_as: str | None = None) -> dict:
    """body: round_key, minigame, team_round, seconds, players [{account_number ("" = Gast), place, points}].
    overall_as: public_id des Servers, wenn die Runde für die Gesamtrangliste zählt. Liefert je Konto {fresh, progress}."""
    players = body["players"]
    ids = _accounts(conn, [_ident(p) for p in players if _ident(p)], allow_number)
    results = [{"id": i + 1, "place": p["place"], "points": p["points"]} for i, p in enumerate(players)]
    answer = {}
    for i, p in enumerate(players):
        account_id = ids.get(_ident(p))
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
                if overall_as is not None:
                    overall.add_round(conn, overall_as, account_id, body["minigame"], data["counts"]["wins"] > before["wins"],
                                      overall.moment(body.get("finished_at", 0)), body.get("game_version", ""))
                fresh, gained = _finish(data, rules)
                save(conn, account_id, data, rules, gained)
        answer[_ident(p)] = {"fresh": fresh, "progress": public(data)}
    return answer


def apply_match(conn: sqlite3.Connection, server_id: int, body: dict, rules: Rules, allow_number: bool = True) -> dict:
    """body: round_key, players [{account_number, total, played}] (alle der Endwertung, Gäste mit "").
    Gezählt wird nur, wer in der Partie mindestens eine Runde gespielt hat (played)."""
    players = sorted(body["players"], key=lambda p: -p["total"])
    standings = [{"name": f"#{i}", "total": p["total"]} for i, p in enumerate(players)]
    ids = _accounts(conn, [_ident(p) for p in players if _ident(p) and p["played"]], allow_number)
    answer = {}
    for i, p in enumerate(players):
        account_id = ids.get(_ident(p))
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
                fresh, gained = _finish(data, rules)
                save(conn, account_id, data, rules, gained)
        answer[_ident(p)] = {"fresh": fresh, "progress": public(data)}
    return answer


def apply_event(conn: sqlite3.Connection, server_id: int, body: dict, rules: Rules, allow_number: bool = True) -> dict:
    """body: event_key (eindeutig), player_id bzw. account_number, key (z. B. tung_hits), amount."""
    ident = _ident(body)
    ids = _accounts(conn, [ident], allow_number) if ident else {}
    account_id = ids.get(ident)
    if account_id is None:
        raise ApiError(404, "unknown_account", text("unknown_account"))
    if body["key"] not in stats.EVENT_COUNTS:
        raise ApiError(422, "unknown_count", text("unknown_count"))
    data = load(conn, account_id, rules)
    fresh: list[str] = []
    if _claim(conn, server_id, "event:" + body["event_key"], account_id, {"kind": "event", **body}):
        if stats.add_count(data, body["key"], body["amount"]):
            fresh, gained = _finish(data, rules)
            save(conn, account_id, data, rules, gained)
    return {ident: {"fresh": fresh, "progress": public(data)}}

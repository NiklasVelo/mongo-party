"""Shop mit Mongo-Münzen (Etappe 7). Angebot = die Stücke des Tages (rotation.py) aus allen mit source "shop".
Kauf: Münzen abziehen, Stück freischalten, Münzbuch und Kauf eintragen – alles in einer Transaktion."""
from __future__ import annotations

import sqlite3

from . import db, origins, progress, rotation
from .rules import stats
from .errors import ApiError
from .messages import text


def shop_ids(rules: progress.Rules) -> list[str]:
    return [c.id for c in rules.catalog.values() if c.source == "shop" and c.price > 0]


def offer(data: dict, rules: progress.Rules) -> list[dict]:
    """Angebot des Tages; hervorgehobene Stücke zuerst."""
    ids = rotation.selection(rotation.today(), shop_ids(rules))
    top = rotation.featured(ids, {i: rules.catalog[i].rarity for i in ids})
    items = []
    for cid in top + [i for i in ids if i not in top]:
        c = rules.catalog[cid]
        items.append({"id": c.id, "name": c.name, "slot": c.slot, "rarity": c.rarity, "price": c.price,
                      "owned": c.id in data["unlocked"], "featured": cid in top})
    return items


def view(data: dict, rules: progress.Rules) -> dict:
    return {"coins": data["pass"]["coins"], "items": offer(data, rules),
            "rotation_day": rotation.today().isoformat(), "next_rotation_at": rotation.next_rotation_at(),
            "server_time": db.now()}


def ledger(conn: sqlite3.Connection, account_id: int, delta: int, reason: str, ref: str, balance: int) -> None:
    conn.execute("INSERT INTO coin_ledger (account_id, delta, reason, ref, balance, at) VALUES (?, ?, ?, ?, ?, ?)",
                 (account_id, delta, reason, ref, balance, db.now()))


def buy(conn: sqlite3.Connection, account_id: int, item: str, price: int, rules: progress.Rules) -> dict:
    """price: der Preis, den der Spieler gesehen hat. Weicht er ab, wird nicht gekauft (veraltete Anzeige)."""
    c = rules.catalog.get(item)
    if c is None or c.source != "shop" or c.price <= 0:
        raise ApiError(404, "not_in_shop", text("not_in_shop"))
    if not rotation.buyable(item, shop_ids(rules)):
        raise ApiError(409, "not_today", text("not_today"))
    if price != c.price:
        raise ApiError(409, "price_changed", text("price_changed", c.price))
    data = progress.load(conn, account_id, rules)
    if item in data["unlocked"]:
        raise ApiError(409, "already_owned", text("already_owned"))
    paid = conn.execute("SELECT id FROM purchases WHERE account_id = ? AND item = ? AND refunded_at IS NULL "
                        "AND reset_at IS NULL", (account_id, item)).fetchone()
    if paid is not None:  # gültig bezahlt, aber nicht (mehr) im Fortschritt: aushändigen, nicht noch einmal abziehen
        data["unlocked"].append(item)
        stats.place_new_emotes(data, [item], rules.catalog)
        progress.save(conn, account_id, data, rules, {item: (origins.COINS, str(paid["id"]))})
        db.audit(conn, f"account:{account_id}", "buy_restored", item)
        return {**view(data, rules), "bought": item}
    coins = data["pass"]["coins"]
    if coins < c.price:
        raise ApiError(402, "not_enough_coins", text("not_enough_coins", c.price - coins))
    data["pass"]["coins"] = coins - c.price
    data["unlocked"].append(item)
    stats.place_new_emotes(data, [item], rules.catalog)  # gekauftes Emote gleich aufs Rad, wenn Platz ist
    cur = conn.execute("INSERT INTO purchases (account_id, item, price, at) VALUES (?, ?, ?, ?)",
                       (account_id, item, c.price, db.now()))
    progress.save(conn, account_id, data, rules, {item: (origins.COINS, str(cur.lastrowid))})
    ledger(conn, account_id, -c.price, "shop", item, data["pass"]["coins"])
    db.audit(conn, f"account:{account_id}", "buy", f"{item} {c.price}")
    return {**view(data, rules), "bought": item}


def admin_coins(conn: sqlite3.Connection, account_id: int, delta: int, rules: progress.Rules) -> int:
    data = progress.load(conn, account_id, rules)
    data["pass"]["coins"] = max(0, data["pass"]["coins"] + delta)
    progress.save(conn, account_id, data, rules)
    ledger(conn, account_id, delta, "admin", "", data["pass"]["coins"])
    db.audit(conn, "admin", "coins", str(delta))
    return data["pass"]["coins"]

"""Shop mit Mongo-Münzen (Etappe 7). Angebot = alle Stücke mit source "shop" und Preis aus der JSON.
Kauf: Münzen abziehen, Stück freischalten, Münzbuch und Kauf eintragen – alles in einer Transaktion."""
from __future__ import annotations

import sqlite3

from . import db, progress
from .errors import ApiError


def offer(data: dict, rules: progress.Rules) -> list[dict]:
    items = []
    for c in rules.catalog.values():
        if c.source != "shop" or c.price <= 0:
            continue
        items.append({"id": c.id, "name": c.name, "slot": c.slot, "rarity": c.rarity, "price": c.price,
                      "owned": c.id in data["unlocked"]})
    items.sort(key=lambda i: (i["owned"], i["price"], i["name"]))
    return items


def view(data: dict, rules: progress.Rules) -> dict:
    return {"coins": data["pass"]["coins"], "items": offer(data, rules)}


def ledger(conn: sqlite3.Connection, account_id: int, delta: int, reason: str, ref: str, balance: int) -> None:
    conn.execute("INSERT INTO coin_ledger (account_id, delta, reason, ref, balance, at) VALUES (?, ?, ?, ?, ?, ?)",
                 (account_id, delta, reason, ref, balance, db.now()))


def buy(conn: sqlite3.Connection, account_id: int, item: str, price: int, rules: progress.Rules) -> dict:
    """price: der Preis, den der Spieler gesehen hat. Weicht er ab, wird nicht gekauft (veraltete Anzeige)."""
    c = rules.catalog.get(item)
    if c is None or c.source != "shop" or c.price <= 0:
        raise ApiError(404, "not_in_shop", "Dieses Stück gibt es nicht im Shop.")
    if price != c.price:
        raise ApiError(409, "price_changed", f"Der Preis hat sich geändert: jetzt {c.price} Münzen.")
    data = progress.load(conn, account_id, rules)
    if item in data["unlocked"]:
        raise ApiError(409, "already_owned", "Das hast du schon.")
    coins = data["pass"]["coins"]
    if coins < c.price:
        raise ApiError(402, "not_enough_coins", f"Dafür fehlen dir noch {c.price - coins} Münzen.")
    data["pass"]["coins"] = coins - c.price
    data["unlocked"].append(item)
    progress.save(conn, account_id, data)
    conn.execute("INSERT INTO purchases (account_id, item, price, at) VALUES (?, ?, ?, ?)",
                 (account_id, item, c.price, db.now()))
    ledger(conn, account_id, -c.price, "shop", item, data["pass"]["coins"])
    db.audit(conn, f"account:{account_id}", "buy", f"{item} {c.price}")
    return {**view(data, rules), "bought": item}


def admin_coins(conn: sqlite3.Connection, account_id: int, delta: int, rules: progress.Rules) -> int:
    data = progress.load(conn, account_id, rules)
    data["pass"]["coins"] = max(0, data["pass"]["coins"] + delta)
    progress.save(conn, account_id, data)
    ledger(conn, account_id, delta, "admin", "", data["pass"]["coins"])
    db.audit(conn, "admin", "coins", str(delta))
    return data["pass"]["coins"]

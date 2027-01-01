"""Admin-Werkzeug (auf dem Server, direkt auf der Datenbank).

KONTO = Spieler-ID, Benutzername oder (alte) Kontonummer.

  uv run mongo-konten liste [SUCHE]
  uv run mongo-konten passwort-reset KONTO
  uv run mongo-konten sperren KONTO | entsperren KONTO
  uv run mongo-konten name KONTO NEUER_NAME
  uv run mongo-konten benutzername KONTO BENUTZERNAME   (vergeben/ändern, auch reservierte Namen)
  uv run mongo-konten registrierung-frei IP [STUNDEN]     (Standard 24)
  uv run mongo-konten sichern ZIELORDNER [ANZAHL]         (Standard 14 Stände behalten)
  uv run mongo-konten server-neu NAME ADRESSE...          (offizieller Server, z. B. halluzinator.de:7777)
  uv run mongo-konten server-liste | server-entfernen NAME
  uv run mongo-konten serverliste [an|aus]                (Serverliste im Spiel; ohne Angabe: Schalter, Server, Meldungen)
  uv run mongo-konten server-ausblenden SERVER-ID | server-einblenden SERVER-ID
  uv run mongo-konten runden                                (private Runden, die gerade laufen)
  uv run mongo-konten rangliste-entfernen SERVER [VERSION]  (aus der Gesamtrangliste: alles, was dieser Server gemeldet hat;
                                                             SERVER = Name oder Server-ID)
  uv run mongo-konten fortschritt KONTO                     (Pass, Zähler, Freigeschaltetes anzeigen)
  uv run mongo-konten freischalten KONTO KENNUNG...         (Kosmetik von Hand)
  uv run mongo-konten fortschritt-reset KONTO
  uv run mongo-konten muenzen KONTO +N|-N                (Mongo-Münzen gutschreiben/abziehen)

Datenbank: MONGO_KONTEN_DB oder ~/.local/share/mongo-konten/konten.db.
"""
from __future__ import annotations

import sqlite3
import sys
from datetime import datetime
from pathlib import Path

import json

from . import accounts, config, db, hosting, origins, overall, progress, security, servers, shop
from .rules import stats


def _fmt_time(t: int | None) -> str:
    return datetime.fromtimestamp(t).strftime("%Y-%m-%d %H:%M") if t else "–"


def _account(conn, raw: str):
    account = accounts.by_admin_ident(conn, raw)
    if account is None:
        raise SystemExit(f"Kein Konto mit der Kennung {raw}.")
    return account


def cmd_liste(conn, args: list[str]) -> None:
    search = " ".join(args).strip()
    rows = conn.execute(
        "SELECT * FROM accounts WHERE status != 'deleted' AND (? = '' OR name_key LIKE ? OR username_key LIKE ? "
        "OR number LIKE ? OR player_id LIKE ?) ORDER BY id",
        (search, f"%{security.name_key(search)}%", f"%{search.lower()}%", f"%{search.replace(' ', '')}%",
         f"%{search.lower()}%"),
    ).fetchall()
    for r in rows:
        flag = "" if r["status"] == "active" else f"  [{r['status']}]"
        user = r["username"] or "(kein Benutzername)"
        print(f"{r['player_id']}  {user:<20}  {r['display_name']:<32}  letzter Login {_fmt_time(r['last_login_at'])}{flag}")
    print(f"{len(rows)} Konto/Konten")


def cmd_passwort_reset(conn, args: list[str]) -> None:
    temp, temp_hash = accounts.temp_password()
    with db.Tx(conn):
        account = _account(conn, " ".join(args))
        accounts.admin_reset_password(conn, account, temp_hash)
    print(f"Neues Einmal-Passwort für {account['display_name']}: {temp}")
    print("Der Spieler muss beim nächsten Anmelden ein eigenes Passwort wählen. Alle Sitzungen sind beendet.")


def _set_status(conn, args: list[str], status: str) -> None:
    with db.Tx(conn):
        account = _account(conn, " ".join(args))
        if account["status"] == "deleted":
            raise SystemExit("Das Konto ist gelöscht.")
        conn.execute("UPDATE accounts SET status = ? WHERE id = ?", (status, account["id"]))
        if status == "banned":
            accounts.end_sessions(conn, account["id"])
        overall.account_changed(conn, account["id"])
        db.audit(conn, "admin", status, account["player_id"])
    print(f"{account['display_name']}: {'gesperrt' if status == 'banned' else 'entsperrt'}.")


def cmd_name(conn, args: list[str]) -> None:
    if len(args) < 2:
        raise SystemExit("Aufruf: name KONTO NEUER_NAME")
    with db.Tx(conn):
        account = _account(conn, args[0])
        name = accounts.rename(conn, account, " ".join(args[1:]), by_admin=True)
    print(f"Name geändert: {account['display_name']} → {name}")


def cmd_benutzername(conn, args: list[str]) -> None:
    if len(args) != 2:
        raise SystemExit("Aufruf: benutzername KONTO BENUTZERNAME")
    with db.Tx(conn):
        account = _account(conn, args[0])
        name = accounts.set_username(conn, account, args[1], by_admin=True)
    print(f"Benutzername von {account['display_name']}: {name}")


def cmd_registrierung_frei(conn, args: list[str]) -> None:
    if not args:
        raise SystemExit("Aufruf: registrierung-frei IP [STUNDEN]")
    hours = int(args[1]) if len(args) > 1 else 24
    until = db.now() + hours * 3600
    with db.Tx(conn):
        conn.execute("INSERT OR REPLACE INTO register_allow (ip, until_at) VALUES (?, ?)", (args[0], until))
        db.audit(conn, "admin", "register_allow", f"{hours} h")
    print(f"{args[0]} darf bis {_fmt_time(until)} beliebig viele Konten anlegen.")


def cmd_sichern(conn, args: list[str]) -> None:
    """Konsistente Kopie per SQLite-Backup-API (auch während der Dienst läuft), alte Stände löschen."""
    if not args:
        raise SystemExit("Aufruf: sichern ZIELORDNER [ANZAHL]")
    target = Path(args[0]).expanduser()
    keep = int(args[1]) if len(args) > 1 else 14
    target.mkdir(parents=True, exist_ok=True)
    file = target / f"konten-{datetime.fromtimestamp(db.now()).strftime('%Y%m%d-%H%M%S')}.db"
    out = sqlite3.connect(file)
    try:
        conn.backup(out)
    finally:
        out.close()
    file.chmod(0o600)
    old = sorted(target.glob("konten-*.db"))[:-keep]
    for f in old:
        f.unlink()
    print(f"Gesichert: {file} ({file.stat().st_size // 1024} KB), {len(old)} alte Stände gelöscht.")


def cmd_server_neu(conn, args: list[str]) -> None:
    if len(args) < 2:
        raise SystemExit("Aufruf: server-neu NAME ADRESSE...   (z. B. server-neu vps halluzinator.de:7777 45.81.234.133:7777)")
    new = {servers.normalize_addr(a) for a in args[1:]}
    for r in conn.execute("SELECT name, addresses FROM servers WHERE official = 1").fetchall():
        for address in sorted(new & set(json.loads(r["addresses"]))):
            print(f"Achtung: {address} hat schon der Server {r['name']}. Tickets gelten ab jetzt nur noch für {args[0]}.")
    with db.Tx(conn):
        key = servers.add_official(conn, args[0], args[1:])
    print(f"Offizieller Server {args[0]} angelegt. Schlüssel (nur jetzt sichtbar, in eine Datei mit Rechten 600 legen):")
    print(key)


def cmd_server_liste(conn, args: list[str]) -> None:
    for r in conn.execute("SELECT * FROM servers ORDER BY official DESC, id"):
        where = ", ".join(json.loads(r["addresses"])) if r["official"] else "%s:%s" % servers.address_of(r) if r["port"] else "nie gestartet"
        print(f"{r['name']:<16} {'eigener' if r['official'] else 'fremd  '} {r['public_id']}  {where}  zuletzt {_fmt_time(r['last_seen_at'])}")


def cmd_server_entfernen(conn, args: list[str]) -> None:
    with db.Tx(conn):
        # Selbst betriebene mit Besitzer: erst hosted, sonst hält der Trigger hosted_stays die Zeile fest
        conn.execute("DELETE FROM hosted WHERE server_id = (SELECT id FROM servers WHERE name = ?)", (" ".join(args),))
        n = conn.execute("DELETE FROM servers WHERE name = ?", (" ".join(args),)).rowcount
        db.audit(conn, "admin", "server_remove", " ".join(args))
    print("Entfernt." if n else "Kein Server mit diesem Namen.")


def cmd_serverliste(conn, args: list[str]) -> None:
    if args and args[0] not in ("an", "aus"):
        raise SystemExit("Aufruf: serverliste [an|aus]")
    if args:
        with db.Tx(conn):
            hosting.switch(conn, args[0] == "an", "admin")
    view = hosting.admin_view(conn)
    print(f"Die Serverliste ist {'AN' if view['enabled'] else 'AUS'}.")
    for s in view["servers"]:
        flags = [s["access"], "läuft" if s["online"] else "aus", "ausgeblendet" if s["hidden"] else "",
                 {True: "erreichbar", False: "nicht erreichbar", None: ""}[s["reachable"]] if s["online"] else ""]
        print(f"{s['server_id']}  {s['title']:<32}  {', '.join(f for f in flags if f)}  {s['players']} Spieler  von {s['owner']} ({s['owner_id']})")
        for r in s["reports"]:
            print(f"    gemeldet {_fmt_time(r['at'])} von {r['name']} ({r['player_id']}): {r['reason']}, hieß „{r['title']}“. {r['note']}".rstrip())
    print(f"{len(view['servers'])} selbst betriebene(r) Server, {sum(len(s['reports']) for s in view['servers'])} Meldung(en)")


def _hide(conn, args: list[str], hidden: bool) -> None:
    with db.Tx(conn):
        hosting.hide(conn, " ".join(args), hidden, "admin")
    print("Ausgeblendet." if hidden else "Wieder zu sehen.")


def cmd_runden(conn, args: list[str]) -> None:
    for h in conn.execute("SELECT s.name, h.* FROM round_hosts h JOIN servers s ON s.id = h.server_id ORDER BY s.name"):
        print(f"Verwalter {h['name']} ({h['address']}): höchstens {h['max_rounds']} Runden, zuletzt {_fmt_time(h['last_seen_at'])}")
    rows = conn.execute("SELECT r.*, a.display_name FROM rounds r LEFT JOIN accounts a ON a.id = r.owner_id "
                        "WHERE r.state != 'ended' ORDER BY r.created_at").fetchall()
    for r in rows:  # ohne Code: Der gehört nur den Eingeladenen
        print(f"{r['id'][:8]}  Port {r['port'] or '–':<5}  {r['state']:<9}  {r['players']:>2} Spieler  "
              f"seit {_fmt_time(r['created_at'])}  von {r['display_name'] or '–'}")
    print(f"{len(rows)} Runde(n)")


def cmd_rangliste_entfernen(conn, args: list[str]) -> None:
    if not 1 <= len(args) <= 2:
        raise SystemExit("Aufruf: rangliste-entfernen SERVER [VERSION]")
    with db.Tx(conn):
        row = conn.execute("SELECT public_id FROM servers WHERE name = ?", (args[0],)).fetchone()
        server = row["public_id"] if row else args[0]  # Entfernte Server gibt es nur noch als Server-ID
        n = overall.remove(conn, server, args[1] if len(args) > 1 else None)
        db.audit(conn, "admin", "overall_remove", " ".join([server, *args[1:]]))
    print(f"{n} Einträge aus der Gesamtrangliste entfernt. Rekorde und Fortschritt bleiben, wie sie sind.")


def _rules():
    return progress.Rules(config.load().assets_dir)


def cmd_fortschritt(conn, args: list[str]) -> None:
    account = _account(conn, " ".join(args))
    data = progress.load(conn, account["id"], _rules())
    p = data["pass"]
    print(f"{account['display_name']}: Pass-Stufe {p['tier']} ({p['xp']} EP), {p['coins']} Münzen")
    print("Zähler: " + ", ".join(f"{k} {v}" for k, v in data["counts"].items()))
    print(f"Freigeschaltet ({len(data['unlocked'])}): " + ", ".join(data["unlocked"]))


def cmd_freischalten(conn, args: list[str]) -> None:
    if len(args) < 2:
        raise SystemExit("Aufruf: freischalten KONTO KENNUNG...")
    rules = _rules()
    unknown = [cid for cid in args[1:] if cid not in rules.catalog]
    if unknown:
        raise SystemExit("Unbekannte Kennung: " + ", ".join(unknown))
    with db.Tx(conn):
        account = _account(conn, args[0])
        data = progress.load(conn, account["id"], rules)
        new = [cid for cid in args[1:] if cid not in data["unlocked"]]
        data["unlocked"].extend(new)
        stats.place_new_emotes(data, new, rules.catalog)
        progress.save(conn, account["id"], data, rules, {cid: (origins.ADMIN, "") for cid in new})
        db.audit(conn, "admin", "unlock", f"{account['player_id']} {' '.join(new)}")
    print(f"{account['display_name']}: freigeschaltet {', '.join(new) or '(alles schon vorhanden)'}")


def cmd_fortschritt_reset(conn, args: list[str]) -> None:
    with db.Tx(conn):
        account = _account(conn, " ".join(args))
        progress.reset(conn, account["id"])
        db.audit(conn, "admin", "progress_reset", account["player_id"])
    print(f"{account['display_name']}: Fortschritt zurückgesetzt (Zähler, Freischaltungen, Pass, Münzen).")


def cmd_muenzen(conn, args: list[str]) -> None:
    if len(args) < 2 or not args[-1].lstrip("+-").isdigit():
        raise SystemExit("Aufruf: muenzen KONTO +N|-N")
    delta = int(args[-1])
    with db.Tx(conn):
        account = _account(conn, " ".join(args[:-1]))
        balance = shop.admin_coins(conn, account["id"], delta, _rules())
    print(f"{account['display_name']}: {delta:+d} Münzen, Stand jetzt {balance}.")


COMMANDS = {
    "rangliste-entfernen": cmd_rangliste_entfernen,
    "fortschritt": cmd_fortschritt,
    "freischalten": cmd_freischalten,
    "fortschritt-reset": cmd_fortschritt_reset,
    "muenzen": cmd_muenzen,
    "liste": cmd_liste,
    "passwort-reset": cmd_passwort_reset,
    "sperren": lambda c, a: _set_status(c, a, "banned"),
    "entsperren": lambda c, a: _set_status(c, a, "active"),
    "name": cmd_name,
    "benutzername": cmd_benutzername,
    "registrierung-frei": cmd_registrierung_frei,
    "sichern": cmd_sichern,
    "server-neu": cmd_server_neu,
    "server-liste": cmd_server_liste,
    "server-entfernen": cmd_server_entfernen,
    "serverliste": cmd_serverliste,
    "server-ausblenden": lambda c, a: _hide(c, a, True),
    "server-einblenden": lambda c, a: _hide(c, a, False),
    "runden": cmd_runden,
}


def main(argv: list[str] | None = None) -> None:
    argv = sys.argv[1:] if argv is None else argv
    if not argv or argv[0] not in COMMANDS:
        print(__doc__)
        raise SystemExit(0 if not argv else 2)
    settings = config.load()
    db.migrate(settings.db_path)
    conn = db.connect(settings.db_path)
    try:
        COMMANDS[argv[0]](conn, argv[1:])
    except Exception as exc:  # ApiError & Co. als lesbare Meldung
        message = getattr(exc, "message", None)
        if message:
            raise SystemExit(message)
        raise
    finally:
        conn.close()


if __name__ == "__main__":
    main()

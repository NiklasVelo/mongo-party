"""Herzschläge billig verarbeiten: Das ist mit Abstand die häufigste Anfrage (je Spieler eine alle 3 s).

Als gewöhnlicher Endpunkt kostete jeder Herzschlag eine eigene Datenbankverbindung, mehrere Threadwechsel und ein eigenes COMMIT,
und bei vielen zugleich standen alle Threads vor der Schreibsperre. Jetzt schreibt ein einziger Thread alles, was in GATHER
Sekunden zusammenkommt, in einer Transaktion. Beantwortet wird ein Herzschlag weiterhin erst nach dem COMMIT, Sitzung und Konto
werden wie überall in derselben Transaktion geprüft."""
from __future__ import annotations

import asyncio
import sqlite3
import threading
import time
import weakref
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import NamedTuple

from . import accounts, db, joining
from .errors import ApiError
from .messages import text

GATHER = 0.02                  # so lange sammeln: höchstens 50 Transaktionen je Sekunde, für den Spieler nicht zu merken


class Beat(NamedTuple):
    token: str
    instance: str
    server: str | None         # None = nicht mehr verbunden
    interval: int | None
    loop: asyncio.AbstractEventLoop
    done: asyncio.Future


class Beats:
    def __init__(self, path: Path):
        self._path = path
        self._lock = threading.Lock()
        self._waiting: list[Beat] = []
        self._writing = False
        self._writer = ThreadPoolExecutor(1, thread_name_prefix="herzschlag")
        self._conn: sqlite3.Connection | None = None   # nur der Schreib-Thread benutzt sie

    async def beat(self, token: str, instance: str, server: str | None, interval: int | None) -> None:
        """Wartet, bis der Herzschlag gespeichert ist. ApiError wie bei jedem Endpunkt mit Sitzung."""
        loop = asyncio.get_running_loop()
        entry = Beat(token, instance, server, interval, loop, loop.create_future())
        with self._lock:
            self._waiting.append(entry)
            start, self._writing = not self._writing, True
        if start:
            self._writer.submit(self._write_all)
        await entry.done

    def _write_all(self) -> None:
        while True:
            time.sleep(GATHER)
            with self._lock:
                batch, self._waiting = self._waiting, []
                if not batch:
                    self._writing = False
                    return
            try:
                results = self._write(batch)
            except Exception as error:  # Datenbank gesperrt o. Ä.: Alle dieser Runde scheitern, die nächste versucht es neu
                self._close()
                results = [error] * len(batch)
            _answer(batch, results)

    def _write(self, batch: list[Beat]) -> list[Exception | None]:
        if self._conn is None:
            self._conn = db.connect(self._path)
            self._closer = weakref.finalize(self, self._conn.close)
        results: list[Exception | None] = []
        with db.Tx(self._conn) as conn:
            for b in batch:
                try:
                    _write_one(conn, b)
                    results.append(None)
                except sqlite3.Error:  # die Datenbank selbst: betrifft alle
                    raise
                except Exception as error:  # nur diesen, z. B. abgelaufene Sitzung oder Text, den SQLite nicht nimmt
                    results.append(error)
        return results

    def _close(self) -> None:
        if self._conn is not None:
            self._closer()
            self._conn = None


def _write_one(conn: sqlite3.Connection, b: Beat) -> None:
    found = accounts.session_account(conn, b.token)
    if found is None:
        raise ApiError(401, "not_logged_in", text("not_logged_in"))
    joining.beat(conn, found[1]["id"], b.instance, b.server, b.interval)


def _answer(batch: list[Beat], results: list[Exception | None]) -> None:
    """Je Ereignisschleife nur einmal wecken, nicht je Herzschlag."""
    loops: dict[asyncio.AbstractEventLoop, list[tuple[asyncio.Future, Exception | None]]] = {}
    for b, result in zip(batch, results):
        loops.setdefault(b.loop, []).append((b.done, result))
    for loop, answers in loops.items():
        try:
            loop.call_soon_threadsafe(_finish, answers)
        except RuntimeError:  # Dienst wird gerade beendet
            pass


def _finish(answers: list[tuple[asyncio.Future, Exception | None]]) -> None:
    for future, error in answers:
        if future.done():  # Verbindung inzwischen abgebrochen
            continue
        if error is None:
            future.set_result(None)
        else:
            future.set_exception(error)

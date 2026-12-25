#!/usr/bin/env python3
"""Lastmessung des Konto-Dienstes: Wie viele Anfragen je Sekunde schafft er, und wie lange dauern sie?

  tools/konten_last.py [--gleichzeitig 16] [--sekunden 8] [--port 11990]
  tools/konten_last.py --spieler 900,1200,1800   nur Herzschläge, so viele Spieler zugleich, jeder alle 3 s im eigenen Takt

Gemessen wird jede Anfrage für sich, dazu der Herzschlag, während gleich viele andere Spieler sich anmelden: Teure Anmeldungen
dürfen die Spielenden nicht ausbremsen. Startet tools/konten_dev.sh (frische Datenbank, ohne Rate-Limits) und fragt ihn über 127.0.0.1, für
jede Anfrage eine neue Verbindung wie das Spiel. HTTPS und Caddy sind nicht dabei. Mit --spieler wartet niemand auf den anderen: Kommt der Dienst
nicht nach, wachsen die Antwortzeiten. „Zu spät“ heißt nach mehr als 3 s, also nach dem nächsten Herzschlag. Zwei Stände vergleichen: aus dem
Hauptordner des anderen Standes heraus aufrufen, gestartet wird der Dienst des aktuellen Ordners.
Nie gegen den echten Dienst: Es gibt absichtlich keinen Schalter für die Adresse."""
import argparse
import asyncio
import hashlib
import http.client
import json
import multiprocessing
import os
import random
import signal
import sqlite3
import subprocess
import tempfile
import time


def call(port, path, body, token="", key=""):
    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=30)
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    if key:
        headers["X-Server-Key"] = key
    connection.request("POST", path, json.dumps(body), headers)
    answer = connection.getresponse()
    data = answer.read()
    connection.close()
    if answer.status != 200:
        raise RuntimeError("%s: %d %s" % (path, answer.status, data[:200]))
    return json.loads(data)


def account(port, name):
    data = call(port, "/v1/register", {"username": name, "display_name": name, "password": "geheim123"})
    return data["session_token"]


def register(port, i, token):
    account(port, "neu%d.%s" % (i, os.urandom(4).hex()))


def login(port, i, token):
    call(port, "/v1/login", {"username": "last%d" % i, "password": "geheim123"})


def join(port, i, token):
    """Ein Beitritt: Ticket holen (Spieler) und einlösen (Server)."""
    ticket = call(port, "/v1/join-ticket", {"server": "last.example:7777", "instance": "fenster-%d" % i}, token)["ticket"]
    call(port, "/v1/tickets/redeem", {"ticket": ticket})


def beat(port, i, token):
    call(port, "/v1/presence", {"server": "last.example:7777", "instance": "fenster-%d" % i, "interval": 3}, token)


def worker(args):
    port, i, token, work, until = args
    times, errors = [], []
    while time.monotonic() < until:
        start = time.monotonic()
        try:
            work(port, i, token)
            times.append(time.monotonic() - start)
        except (RuntimeError, OSError) as error:
            errors.append(str(error))
    return times, errors


BEAT_SECONDS = 3
SENDERS = 4                      # Prozesse, auf die sich die Spieler verteilen


def seed(path, count):
    """Konten mit Sitzung direkt in die Datenbank des Testdienstes: Registrieren dauerte bei so vielen zu lange."""
    conn = sqlite3.connect(path, timeout=30)
    t = int(time.time())
    with conn:
        for i in range(count):
            name, token = "viele%d" % i, "sitzung-%d" % i
            made = conn.execute("INSERT INTO accounts (number, display_name, name_key, created_at, username, username_key, player_id) "
                                "VALUES (?, ?, ?, ?, ?, ?, ?)", ("viele%d" % i, name, name, t, name, name, "%016x" % i))
            conn.execute("INSERT INTO sessions (account_id, token_hash, created_at, expires_at, last_used_at) VALUES (?, ?, ?, ?, ?)",
                         (made.lastrowid, hashlib.sha256(token.encode()).hexdigest(), t, t + 86400, t))
    conn.close()


async def one_beat(port, i):
    body = json.dumps({"server": "last.example:7777", "instance": "fenster-%d" % i, "interval": BEAT_SECONDS}).encode()
    reader, writer = await asyncio.open_connection("127.0.0.1", port)
    try:
        writer.write(b"POST /v1/presence HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Type: application/json\r\nConnection: close\r\n"
                     b"Authorization: Bearer sitzung-%d\r\nContent-Length: %d\r\n\r\n%s" % (i, len(body), body))
        answer = await reader.read()
    finally:
        writer.close()
    if not answer.startswith(b"HTTP/1.1 200 "):
        raise RuntimeError(answer[:120].decode(errors="replace") or "keine Antwort")


def players(args):
    """Einige Spieler, jeder schickt alle BEAT_SECONDS einen Herzschlag, auch wenn der vorige noch nicht beantwortet ist."""
    port, numbers, start, seconds = args
    times, errors = [], []

    async def beat_at(due, i):
        await asyncio.sleep(due - time.monotonic())
        try:
            await asyncio.wait_for(one_beat(port, i), 20)
            times.append(time.monotonic() - due)
        except (RuntimeError, OSError, TimeoutError) as error:
            errors.append(str(error) or type(error).__name__)

    async def run():
        await asyncio.gather(*(beat_at(start + random.random() * BEAT_SECONDS + k * BEAT_SECONDS, i)
                               for i in numbers for k in range(max(1, round(seconds / BEAT_SECONDS)))))

    asyncio.run(run())
    return times, errors


def measure_players(port, path, counts, seconds):
    seed(path, max(counts))
    with multiprocessing.Pool(SENDERS) as pool:
        for count in counts:
            start = time.monotonic() + 1
            parts = pool.map(players, [(port, range(k, count, SENDERS), start, seconds) for k in range(SENDERS)], 1)
            late = sum(t > BEAT_SECONDS for part, _ in parts for t in part)
            show("%d Spieler, %.0f/s nötig" % (count, count / BEAT_SECONDS), parts, max(time.monotonic() - start, seconds))
            print("%34s zu spät: %d, Last %.1f" % ("", late, os.getloadavg()[0]), flush=True)


def show(name, parts, seconds):
    times = sorted(t for part, _ in parts for t in part) or [0]
    errors = [e for _, part in parts for e in part]
    print("%-32s %6.1f je Sekunde   Median %4.0f ms, 95%% %4.0f ms, höchstens %5.0f ms, %d Fehler%s" % (name, len(times) / seconds,
          1000 * times[len(times) // 2], 1000 * times[int(len(times) * 0.95)], 1000 * times[-1], len(errors),
          " (%s)" % errors[0] if errors else ""), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--gleichzeitig", type=int, default=16)
    parser.add_argument("--sekunden", type=float, default=8)
    parser.add_argument("--port", type=int, default=11990)
    parser.add_argument("--spieler", type=lambda text: [int(n) for n in text.split(",")], default=[])
    o = parser.parse_args()
    folder = tempfile.TemporaryDirectory(prefix="konten-last-")
    path = os.path.join(folder.name, "konten.db")
    service = subprocess.Popen(["tools/konten_dev.sh", str(o.port)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True,
                               env={**os.environ, "MONGO_KONTEN_DB": path})
    try:
        for _ in range(300):
            try:
                tokens = [account(o.port, "last0")]
                break
            except OSError:
                time.sleep(0.2)
        else:
            raise SystemExit("Konto-Dienst startet nicht")
        if o.spieler:
            print("%s: %d Kerne, Last vorher %.1f" % (os.uname().nodename, os.cpu_count(), os.getloadavg()[0]))
            measure_players(o.port, path, o.spieler, o.sekunden)
            return
        tokens += [account(o.port, "last%d" % i) for i in range(1, o.gleichzeitig)]
        print("%s: %d Kerne, Last vorher %.1f, %d gleichzeitige Spieler" % (os.uname().nodename, os.cpu_count(), os.getloadavg()[0], o.gleichzeitig))
        with multiprocessing.Pool(2 * o.gleichzeitig) as pool:
            for tasks in ([("Anmelden mit Passwort", login)], [("Konto anlegen", register)], [("Beitreten (Ticket + einlösen)", join)],
                          [("Herzschlag", beat)], [("Herzschlag, während …", beat), ("… andere sich anmelden", login)]):
                start = time.monotonic()
                until = start + o.sekunden
                results = [pool.map_async(worker, [(o.port, i, t, work, until) for i, t in enumerate(tokens)], 1) for _, work in tasks]
                results = [r.get() for r in results]
                seconds = time.monotonic() - start
                for (name, _), parts in zip(tasks, results):
                    show(name, parts, seconds)
    finally:
        os.killpg(service.pid, signal.SIGTERM)
        service.wait()
        folder.cleanup()


if __name__ == "__main__":
    main()

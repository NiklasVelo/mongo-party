#!/usr/bin/env python3
"""Lastmessung des Konto-Dienstes: Wie viele Anfragen je Sekunde schafft er, und wie lange dauern sie?

  tools/konten_last.py [--gleichzeitig 16] [--sekunden 8] [--port 11990]

Startet tools/konten_dev.sh (frische Datenbank, ohne Rate-Limits) und fragt ihn über 127.0.0.1, für jede Anfrage eine neue Verbindung
wie das Spiel. HTTPS und Caddy sind nicht dabei. Nie gegen den echten Dienst: Es gibt absichtlich keinen Schalter für die Adresse."""
import argparse
import http.client
import json
import multiprocessing
import os
import signal
import subprocess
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
    data = json.loads(answer.read())
    connection.close()
    if answer.status != 200:
        raise RuntimeError("%s: %d %s" % (path, answer.status, data))
    return data


def account(port, i):
    data = call(port, "/v1/register", {"username": "last%d" % i, "display_name": "Last %d" % i, "password": "geheim123"})
    return data["session_token"]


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
    times = []
    while time.monotonic() < until:
        start = time.monotonic()
        work(port, i, token)
        times.append(time.monotonic() - start)
    return times


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--gleichzeitig", type=int, default=16)
    parser.add_argument("--sekunden", type=float, default=8)
    parser.add_argument("--port", type=int, default=11990)
    o = parser.parse_args()
    service = subprocess.Popen(["tools/konten_dev.sh", str(o.port)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    try:
        for _ in range(300):
            try:
                tokens = [account(o.port, 0)]
                break
            except OSError:
                time.sleep(0.2)
        else:
            raise SystemExit("Konto-Dienst startet nicht")
        tokens += [account(o.port, i) for i in range(1, o.gleichzeitig)]
        print("%s: %d Kerne, Last vorher %.1f, %d gleichzeitige Spieler" % (os.uname().nodename, os.cpu_count(), os.getloadavg()[0], o.gleichzeitig))
        with multiprocessing.Pool(o.gleichzeitig) as pool:
            for name, work in (("Anmelden mit Passwort", login), ("Beitreten (Ticket + einlösen)", join), ("Herzschlag", beat)):
                until = time.monotonic() + o.sekunden
                start = time.monotonic()
                times = sorted(t for part in pool.map(worker, [(o.port, i, t, work, until) for i, t in enumerate(tokens)], 1) for t in part)
                print("%-30s %6.0f je Sekunde   Median %4.0f ms, 95%% %4.0f ms, höchstens %4.0f ms" % (name, len(times) / (time.monotonic() - start),
                      1000 * times[len(times) // 2], 1000 * times[int(len(times) * 0.95)], 1000 * times[-1]), flush=True)
    finally:
        os.killpg(service.pid, signal.SIGTERM)
        service.wait()


if __name__ == "__main__":
    main()

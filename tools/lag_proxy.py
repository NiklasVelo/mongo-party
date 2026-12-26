#!/usr/bin/env python3
"""Schlechte Leitung zum Testen: reicht UDP zwischen einem Client und dem Server weiter und hält Pakete auf.

Aufruf: python3 tools/lag_proxy.py HORCHPORT SERVERPORT [VERZÖGERUNG_MS [SCHWANKUNG_MS [VERLUST_PROZENT [ALLE_S FÜR_S]]]]
  Verzögerung und Schwankung je Richtung; alle ALLE_S Sekunden kommt FÜR_S Sekunden lang gar nichts durch.
Danach spielt ein Client über --port HORCHPORT. Schreibt „bereit“, sobald er horcht; endet mit SIGTERM.
"""
import heapq
import random
import select
import socket
import sys
import time


def main():
    listen, server = int(sys.argv[1]), int(sys.argv[2])
    delay, jitter, loss, every, hold = ([float(a) for a in sys.argv[3:8]] + [0.0] * 5)[:5]
    rng = random.Random(7)
    front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    front.bind(("127.0.0.1", listen))
    links = {}  # Adresse des Clients -> Socket zum Server
    owner = {}  # Socket -> Adresse
    queue = []
    count = 0
    start = time.monotonic()
    print("bereit", flush=True)
    while True:
        now = time.monotonic()
        while queue and queue[0][0] <= now:
            _, _, sock, data, to = heapq.heappop(queue)
            try:
                sock.sendto(data, to)
            except OSError:
                pass  # Server oder Client schon weg
        wait = max(0.0, min(0.05, queue[0][0] - now)) if queue else 0.05
        for sock in select.select([front, *owner], [], [], wait)[0]:
            try:
                data, sender = sock.recvfrom(65536)
            except OSError:
                continue
            if sock is front:
                if sender not in links:
                    links[sender] = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                    links[sender].bind(("127.0.0.1", 0))
                    owner[links[sender]] = sender
                out, to = links[sender], ("127.0.0.1", server)
            else:
                out, to = front, owner[sock]
            now = time.monotonic()
            gone = every > 0 and now - start > 5 and (now - start) % every < hold
            if gone or rng.random() * 100 < loss:
                continue
            count += 1
            heapq.heappush(queue, (now + (delay + rng.random() * jitter) / 1000, count, out, data, to))


if __name__ == "__main__":
    main()

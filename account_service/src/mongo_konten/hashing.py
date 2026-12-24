"""Teure Passwort-Rechnungen (argon2: je 64 MB und mehrere Threads) dosieren.

Zwei Grenzen für den ganzen Dienst:
- Slots: so viele Rechnungen laufen höchstens gleichzeitig, egal wer sie auslöst (security.py). Wer keinen Slot hat, wartet.
- Queue: so viele Anfragen mit Passwort sind höchstens gleichzeitig in Arbeit, je Anschluss noch weniger. Alle weiteren bekommen
  sofort „gerade viel los“ (503). Sonst würden Wartende alle Threads des Dienstes belegen (FastAPI hat 40) und auch
  Herzschläge und Beitritte blockieren.

Nie rechnen, während man die Schreibsperre der Datenbank hält: Alle anderen Schreibzugriffe stünden so lange still."""
from __future__ import annotations

import os
import threading
from collections import Counter
from collections.abc import Iterator
from contextlib import contextmanager

from .errors import ApiError
from .messages import text

MAX_WORKING = 16               # Anfragen mit Passwort zugleich (laufend und wartend); der Rest der Threads bleibt frei
MAX_WORKING_PER_IP = 8
RETRY_AFTER = 2


def default_slots() -> int:
    """MONGO_KONTEN_HASHES oder halb so viele wie Kerne, 1 bis 4 (4 sind 256 MB)."""
    value = os.environ.get("MONGO_KONTEN_HASHES")
    if value:
        return max(1, int(value))
    return max(1, min(4, len(os.sched_getaffinity(0)) // 2))


class Slots:
    def __init__(self, count: int):
        self.count = count
        self._free = threading.BoundedSemaphore(count)

    def __enter__(self) -> None:
        self._free.acquire()

    def __exit__(self, *_) -> None:
        self._free.release()


class Queue:
    def __init__(self, total: int = MAX_WORKING, per_ip: int = MAX_WORKING_PER_IP):
        self.total, self.per_ip = total, per_ip
        self._lock = threading.Lock()
        self._working: Counter[str] = Counter()

    @contextmanager
    def place(self, ip: str, limit_ip: bool = True) -> Iterator[None]:
        with self._lock:
            if self._working.total() >= self.total or (limit_ip and self._working[ip] >= self.per_ip):
                raise ApiError(503, "busy", text("busy"), {"Retry-After": str(RETRY_AFTER)})
            self._working[ip] += 1
        try:
            yield
        finally:
            with self._lock:
                self._working[ip] -= 1
                if not self._working[ip]:
                    del self._working[ip]

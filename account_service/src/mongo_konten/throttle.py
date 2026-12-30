"""Einfache Drossel im Speicher: höchstens so viele Anfragen je Minute und Schlüssel (Anschluss oder Konto). Gilt je Prozess, der
Dienst läuft mit einem. Für Passwörter und Codes ist sie nicht gedacht, das macht limits.py in der Datenbank."""
from __future__ import annotations

import threading

from . import db
from .errors import ApiError
from .messages import text

WINDOW = 60
MAX_KEYS = 20000

# Je Minute. Ein Server meldet sich zweimal je Minute, an einem Anschluss laufen höchstens 20.
LIMITS = {"announce": 120, "list": 40, "edit": 30}


class Throttle:
    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._start = 0
        self._counts: dict[tuple[str, str], int] = {}

    def check(self, kind: str, who: str) -> None:
        t = db.now()
        with self._lock:
            if not 0 <= t - self._start < WINDOW or len(self._counts) >= MAX_KEYS:
                self._start, self._counts = t, {}
            count = self._counts[(kind, who)] = self._counts.get((kind, who), 0) + 1
            wait = self._start + WINDOW - t
        if count > LIMITS[kind]:
            raise ApiError(429, "too_many_requests", text("too_many_requests"), {"Retry-After": str(wait)})

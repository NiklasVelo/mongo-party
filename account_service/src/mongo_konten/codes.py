"""Einladungscodes zum Abtippen: private Runden (rounds.py) und selbst betriebene Server (hosting.py), verschieden lang."""
from __future__ import annotations

import secrets

# Ohne Vokale (keine Wörter) und ohne alles, was sich verwechseln lässt. 24^8 ≈ 1,1 * 10^11 Codes.
ALPHABET = "BCDFGHJKMNPQRSTVWXYZ3479"
# Falsch abgelesen: kommt im Code nicht vor, sieht aber so aus wie
LOOKALIKES = str.maketrans({"8": "B", "6": "G", "5": "S", "2": "Z", "0": "Q", "O": "Q", "U": "V", "A": "4", "E": "3"})


def new(length: int) -> str:
    return "".join(secrets.choice(ALPHABET) for _ in range(length))


def pretty(code: str) -> str:
    half = len(code) // 2
    return code[:half] + "-" + code[half:]


def normalize(raw: str, length: int) -> str | None:
    """'k7mq 4xpt' -> 'K7MQ4XPT', None = kann kein Code sein."""
    code = "".join(ch for ch in raw.upper() if ch not in " -–_.").translate(LOOKALIKES)
    return code if len(code) == length and all(ch in ALPHABET for ch in code) else None

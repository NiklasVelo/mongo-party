"""Passwörter, Tokens, Kontonummern, Anzeigenamen."""
from __future__ import annotations

import hashlib
import secrets
import unicodedata

from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError, VerifyMismatchError

PASSWORD_MIN = 8
PASSWORD_MAX = 128
NAME_MIN = 3
NAME_MAX = 16  # wie MAX_NAME_LENGTH im Spiel (core/network_manager.gd)
NUMBER_DIGITS = 16

_hasher = PasswordHasher()  # argon2id mit Standardparametern
# Für unbekannte Kontonummern trotzdem einmal prüfen, damit die Antwortzeit nichts verrät.
_DUMMY_HASH = _hasher.hash("mongo-party-dummy-passwort")


def hash_password(password: str) -> str:
    return _hasher.hash(password)


def verify_password(pw_hash: str | None, password: str) -> bool:
    try:
        return _hasher.verify(pw_hash or _DUMMY_HASH, password) and pw_hash is not None
    except (VerifyMismatchError, VerificationError, InvalidHashError):
        return False


def password_problem(password: str) -> str | None:
    """Deutscher Fehlertext oder None."""
    if len(password) < PASSWORD_MIN:
        return f"Das Passwort braucht mindestens {PASSWORD_MIN} Zeichen."
    if len(password) > PASSWORD_MAX:
        return f"Das Passwort darf höchstens {PASSWORD_MAX} Zeichen haben."
    return None


def new_token() -> str:
    return secrets.token_urlsafe(32)


def token_hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def new_account_number() -> str:
    """16 Ziffern aus dem Krypto-Zufall, erste Ziffer 1–9."""
    return str(secrets.randbelow(9) + 1) + "".join(str(secrets.randbelow(10)) for _ in range(NUMBER_DIGITS - 1))


def normalize_number(raw: str) -> str | None:
    """Eingabe mit Leerzeichen/Bindestrichen → 16 Ziffern, sonst None."""
    digits = "".join(ch for ch in raw if ch not in " -\t")
    if len(digits) == NUMBER_DIGITS and digits.isdigit() and digits[0] != "0":
        return digits
    return None


def format_number(number: str) -> str:
    return " ".join(number[i:i + 4] for i in range(0, len(number), 4))


def clean_name(raw: str) -> str:
    """Alles erlaubt, nur Steuerzeichen und Zeilen-/Absatztrenner raus, Rand-Leerzeichen weg."""
    kept = "".join(ch for ch in raw if unicodedata.category(ch) not in ("Cc", "Zl", "Zp"))
    return " ".join(kept.split(" ")).strip()


def name_key(name: str) -> str:
    return unicodedata.normalize("NFKC", name).casefold()


def name_problem(name: str) -> str | None:
    if len(name) < NAME_MIN:
        return f"Der Name braucht mindestens {NAME_MIN} Zeichen."
    if len(name) > NAME_MAX:
        return f"Der Name darf höchstens {NAME_MAX} Zeichen haben."
    return None

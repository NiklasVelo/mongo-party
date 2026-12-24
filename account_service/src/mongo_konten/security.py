"""Passwörter, Tokens, Kontonummern, Benutzernamen, Wiederherstellungscodes, Anzeigenamen."""
from __future__ import annotations

import hashlib
import hmac
import re
import secrets
import unicodedata

from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError, VerifyMismatchError

from .hashing import Slots, default_slots
from .messages import Message, text

PASSWORD_MIN = 8
PASSWORD_MAX = 128
NAME_MIN = 3
NAME_MAX = 16  # wie MAX_NAME_LENGTH im Spiel (core/network_manager.gd)
NUMBER_DIGITS = 16

_hasher = PasswordHasher()  # argon2id mit Standardparametern
_slots = Slots(default_slots())  # so viele Rechnungen höchstens gleichzeitig (hashing.py)
# Für unbekannte Kontonummern trotzdem einmal prüfen, damit die Antwortzeit nichts verrät.
_DUMMY_HASH = _hasher.hash("mongo-party-dummy-passwort")


def hash_password(password: str) -> str:
    """Dauert (Absicht). Nie in einer Transaktion aufrufen (hashing.py)."""
    with _slots:
        return _hasher.hash(password)


def verify_password(pw_hash: str | None, password: str) -> bool:
    """Dauert (Absicht). Nie in einer Transaktion aufrufen (hashing.py)."""
    try:
        with _slots:
            return _hasher.verify(pw_hash or _DUMMY_HASH, password) and pw_hash is not None
    except (VerifyMismatchError, VerificationError, InvalidHashError):
        return False


def password_problem(password: str) -> Message | None:
    """Deutscher Fehlertext oder None."""
    if len(password) < PASSWORD_MIN:
        return text("password_short", PASSWORD_MIN)
    if len(password) > PASSWORD_MAX:
        return text("password_long", PASSWORD_MAX)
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


def name_problem(name: str) -> Message | None:
    if len(name) < NAME_MIN:
        return text("name_short", NAME_MIN)
    if len(name) > NAME_MAX:
        return text("name_long", NAME_MAX)
    return None


# --- Benutzernamen (Login) -------------------------------------------------------------------

USERNAME_MIN = 3
USERNAME_MAX = 20
_USERNAME_RE = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9]|[_.-](?=[A-Za-z0-9]))*[_.-]?")
_PUNCT = "_.-"
# Nicht frei wählbar (der Admin kann sie trotzdem vergeben). Verglichen wird ohne _ . -
RESERVED = {
    "admin", "administrator", "root", "system", "server", "support", "mod", "moderator", "mongo",
    "mongoparty", "konto", "konten", "gast", "guest", "bot", "test", "null", "none", "geloescht",
    "gelöscht", "deleted",
}


def username_key(name: str) -> str:
    """Vergleichsschlüssel: ohne Groß/Klein (Benutzernamen sind reines ASCII)."""
    return name.strip().lower()


def username_problem(name: str, admin: bool = False) -> Message | None:
    """Deutscher Fehlertext oder None. admin=True erlaubt reservierte Namen."""
    if len(name) < USERNAME_MIN:
        return text("username_short", USERNAME_MIN)
    if len(name) > USERNAME_MAX:
        return text("username_long", USERNAME_MAX)
    if not name.isascii() or any(not (ch.isalnum() or ch in _PUNCT) for ch in name):
        return text("username_chars")
    if not name[0].isalnum():
        return text("username_start")
    if not _USERNAME_RE.fullmatch(name):
        return text("username_marks")
    if name.isdigit():
        return text("username_digits")
    if not admin and "".join(ch for ch in name.lower() if ch not in _PUNCT) in RESERVED:
        return text("username_reserved")
    return None


_TRANSLIT = {"ä": "ae", "ö": "oe", "ü": "ue", "Ä": "Ae", "Ö": "Oe", "Ü": "Ue", "ß": "ss", " ": "_"}


def username_from_display(display: str) -> str:
    """Vorschlag aus dem Anzeigenamen: Umlaute umschreiben, Leerzeichen → _, Rest der Regeln erzwingen.
    Kann kürzer als USERNAME_MIN sein (Aufrufer ergänzt dann)."""
    text = "".join(_TRANSLIT.get(ch, ch) for ch in display)
    text = unicodedata.normalize("NFKD", text)
    out = ""
    for ch in text:
        if not ch.isascii() or not (ch.isalnum() or ch in _PUNCT):
            continue
        if ch in _PUNCT and (not out or out[-1] in _PUNCT):
            continue
        out += ch
    return out[:USERNAME_MAX].rstrip(_PUNCT)


# --- Wiederherstellungscode ------------------------------------------------------------------

CODE_ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"  # Crockford-Base32 (ohne I, L, O, U)
CODE_LENGTH = 16                                      # 80 Bit
_CODE_FIX = {"O": "0", "I": "1", "L": "1"}


def new_recovery_code() -> str:
    """Neuer Code, normalisiert (16 Zeichen). Anzeige mit format_code."""
    return "".join(secrets.choice(CODE_ALPHABET) for _ in range(CODE_LENGTH))


def normalize_code(raw: str) -> str | None:
    """Eingabe → normalisierter Code oder None. Alte Codes (= Kontonummern, 16 Ziffern) bleiben gültig."""
    text = "".join(ch for ch in raw if ch not in " -\t").upper()
    if len(text) != CODE_LENGTH:
        return None
    if text.isdigit():
        return normalize_number(text)
    text = "".join(_CODE_FIX.get(ch, ch) for ch in text)
    return text if all(ch in CODE_ALPHABET for ch in text) else None


def format_code(code: str) -> str:
    """Neue Codes in 4er-Gruppen mit Bindestrich, alte (Ziffern) wie die Kontonummer mit Leerzeichen."""
    if code.isdigit():
        return format_number(code)
    return "-".join(code[i:i + 4] for i in range(0, len(code), 4))


def recovery_lookup(pepper: bytes, code: str) -> str:
    """Suchschlüssel für Konten ohne Benutzernamen (Wiederherstellung mit dem Code allein)."""
    return hmac.new(pepper, code.encode(), hashlib.sha256).hexdigest()


def new_player_id() -> str:
    """Öffentliche Spieler-ID: 16 Hex-Zeichen (64 Bit Zufall). Kein Geheimnis, erlaubt nichts."""
    return secrets.token_hex(8)

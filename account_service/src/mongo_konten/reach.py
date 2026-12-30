"""Ist ein selbst betriebener Server von außen erreichbar? Der Dienst klopft einmal per UDP an.

Damit sich das nicht dazu benutzen lässt, andere anzusprechen:
- Ziel ist immer die Adresse, von der sich der Server selbst per HTTPS gemeldet hat (servers.announce), nie eine genannte.
- Nur öffentliche Adressen und Ports ab 1024.
- Ein kleines Paket (52 Byte), höchstens zweimal, und je Ziel höchstens alle RECHECK_BAD Sekunden, egal wie viele Server
  sich von dort melden. Die Antwort ist nicht größer als eine gewöhnliche Verbindungsanfrage, zu holen ist damit nichts.
- Als erreichbar gilt nur, wer auf unsere zufällige Kennung richtig antwortet.

Geklopft wird mit dem Anfang einer gewöhnlichen ENet-Verbindung (die spricht Godot), danach sagt der Dienst gleich wieder ab: Der
Server vergibt also keinen Platz und merkt sonst nichts."""
from __future__ import annotations

import ipaddress
import logging
import secrets
import socket
import sqlite3
import struct
import threading
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from . import db

WAIT = 1.5                     # Sekunden je Versuch
TRIES = 2
WORKERS = 4
MAX_WAITING = 200              # mehr stehen nie an; wer nicht drankommt, wird bei der nächsten Meldung geprüft
RECHECK_GOOD = 300
RECHECK_BAD = 60
MIN_PORT = 1024

log = logging.getLogger(__name__)

# Protokoll: https://github.com/lsalzman/enet, include/enet/protocol.h
_NO_PEER, _SENT_TIME = 0xFFF, 0x8000
_ACK, _CONNECT, _VERIFY, _DISCONNECT = 1, 2, 3, 4
_WANT_ACK = 0x80
_VERIFY_BODY = ">HBB8I4s"      # Platz, Sitzung hin/zurück, acht Zahlen, unsere Kennung
_VERIFY_SIZE = 4 + struct.calcsize(_VERIFY_BODY)


def allowed(ip: str, port: int, local: bool = False) -> bool:
    """local: nur im Testmodus, dann (und nur dann) auch der eigene Rechner."""
    try:
        a = ipaddress.ip_address(ip)
    except ValueError:
        return False
    if port < MIN_PORT or port > 65535:
        return False
    if local and a.is_loopback:
        return True
    if a.version == 6 and (a.ipv4_mapped or a.sixtofour or a.teredo or a in ipaddress.ip_network("64:ff9b::/96")):
        return False           # darin steckt eine andere Adresse
    return a.is_global and not (a.is_multicast or a.is_reserved or a.is_unspecified or a.is_loopback or a.is_link_local)


def _connect_packet(connect_id: bytes) -> bytes:
    return (struct.pack(">HH", _NO_PEER | _SENT_TIME, 0) + struct.pack(">BBH", _CONNECT | _WANT_ACK, 0xFF, 1)
            + struct.pack(">HBB8I", 0, 0xFF, 0xFF, 1392, 65536, 1, 0, 0, 5000, 2, 2) + connect_id + bytes(4))


def _read_answer(data: bytes, connect_id: bytes) -> tuple[int, int] | None:
    """(Platz, Sitzung), wenn der Server unsere Anfrage annimmt."""
    if len(data) < 4:
        return None
    flags = struct.unpack_from(">H", data)[0]
    at = 4 if flags & _SENT_TIME else 2
    while at + 4 <= len(data):
        command = data[at] & 0x0F
        if command == _ACK:
            at += 8
        elif command == _VERIFY and at + _VERIFY_SIZE <= len(data):
            body = struct.unpack_from(_VERIFY_BODY, data, at + 4)
            return (body[0] & 0xFFF, body[2] & 3) if body[-1] == connect_id else None
        else:
            return None
    return None


def knock(ip: str, port: int) -> bool:
    """Aufrufer hat allowed() geprüft."""
    family = socket.AF_INET6 if ":" in ip else socket.AF_INET
    with socket.socket(family, socket.SOCK_DGRAM) as s:
        s.settimeout(WAIT)
        try:
            s.connect((ip, port))  # nimmt danach nur Antworten von genau dort an
            for _ in range(TRIES):
                connect_id = secrets.token_bytes(4)
                s.send(_connect_packet(connect_id))
                try:
                    answer = _read_answer(s.recv(2048), connect_id)
                except TimeoutError:
                    continue
                if answer is not None:
                    peer, session = answer
                    bye = struct.pack(">HBBHI", peer | session << 12, _DISCONNECT, 0xFF, 1, 0)
                    s.send(bye)
                    return True
        except OSError:            # abgelehnt, kein Weg dorthin
            return False
    return False


class Reach:
    """Klopft im Hintergrund an und trägt das Ergebnis bei allen Servern mit dieser Adresse ein."""

    def __init__(self, path: Path, local: bool = False):
        self._path, self._local = path, local
        self._lock = threading.Lock()
        self._asked: dict[tuple[str, int], int] = {}
        self._waiting = 0
        self._pool = ThreadPoolExecutor(WORKERS, thread_name_prefix="erreichbar")

    def ask(self, ip: str, port: int) -> bool:
        """True = es wird geprüft."""
        if not allowed(ip, port, self._local):
            return False
        t = db.now()
        with self._lock:
            self._asked = {k: at for k, at in self._asked.items() if t - at < RECHECK_BAD}
            if (ip, port) in self._asked or self._waiting >= MAX_WAITING:
                return False
            self._asked[(ip, port)] = t
            self._waiting += 1
        self._pool.submit(self._check, ip, port)
        return True

    def _check(self, ip: str, port: int) -> None:
        try:
            store(self._path, ip, port, knock(ip, port))
        except sqlite3.Error:
            log.exception("Erreichbarkeit nicht gespeichert")
        finally:
            with self._lock:
                self._waiting -= 1


def store(path: Path, ip: str, port: int, ok: bool) -> None:
    conn = db.connect(path)
    try:
        with db.Tx(conn):
            conn.execute("UPDATE hosted SET reachable = ?, checked_at = ? WHERE server_id IN "
                         "(SELECT id FROM servers WHERE seen_ip = ? AND port = ?)", (int(ok), db.now(), ip, port))
    finally:
        conn.close()


def recheck(reach: Reach, host: sqlite3.Row) -> None:
    """host: Zeile aus hosting.of. Prüft, wenn das letzte Ergebnis alt genug ist."""
    age = db.now() - (host["checked_at"] or 0)
    if age >= (RECHECK_GOOD if host["reachable"] else RECHECK_BAD):
        reach.ask(host["seen_ip"], host["port"])

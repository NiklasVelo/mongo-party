#!/usr/bin/env python3
"""Sucht einen freien Port für einen Netztest, reserviert ihn und startet damit einen Befehl.

Aufruf (nur aus lauf_port in tools/lauf_lib.sh): python3 -I tools/lauf_port.py WUNSCH BEFEHL...
  WUNSCH: „auto“ oder eine Portnummer (wird genommen, wenn sie frei ist, sonst ein anderer Port)

Ein Lauf braucht UDP auf PORT (ENet, der Spielserver) und zum Teil TCP auf PORT + 1000 (Konto-Dienst).

Reservierung: Dieses Programm belegt TCP auf PORT (nur `bind`, kein `listen`; das Spiel nutzt dort nur
UDP) und ersetzt sich dann per exec durch BEFEHL, der den offenen Socket erbt, samt allen Kindern. Das
gilt für den ganzen Rechner, auch zwischen Aufträgen mit eigenem $TMPDIR, und das Betriebssystem gibt den
Port von selbst frei, sobald der letzte Prozess des Laufs endet, auch nach kill -9. Eine Sperrdatei
könnte liegen bleiben oder für andere unsichtbar sein. Gegen Programme, die sich nicht an die Reservierung
halten, hilft die Wiederholung in lauf_lib.sh.

BEFEHL bekommt LAUF_PORT, LAUF_PORT_PID (für wen der Port gilt) und LAUF_PORT_FD (der Socket).
"""
import errno
import os
import random
import socket
import sys

SERVICE_OFFSET = 1000  # Konto-Dienst (KPORT in den Lauf-Skripten)
# Gerade Tausender von 12000 bis 30999: So trifft PORT + 1000 nie den Port eines anderen Laufs. Alles
# unter 32768, dort beginnen die Ports, die Linux selbst an ausgehende Verbindungen vergibt.
CANDIDATES = [p for start in range(12000, 32000, 2000) for p in range(start, start + 1000)]


def is_free(kind, port):
    """Ob niemand den Port belegt, weder über IPv6 (dort horcht Godot) noch über IPv4."""
    for family, address in ((socket.AF_INET6, "::"), (socket.AF_INET, "0.0.0.0")):
        try:
            with socket.socket(family, kind) as s:
                if family == socket.AF_INET6:
                    s.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 1)
                s.bind((address, port))
        except OSError as e:
            if family == socket.AF_INET6 and e.errno in (errno.EAFNOSUPPORT, errno.EADDRNOTAVAIL):
                continue  # Rechner ohne IPv6
            return False
    return True


def reserve(port):
    """Socket, der den Port reserviert, oder None. Erst reservieren, dann prüfen: So gewinnt von zwei
    gleichzeitigen Läufen immer genau einer."""
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        s.bind(("127.0.0.1", port))
    except OSError:
        s.close()
        return None
    if is_free(socket.SOCK_DGRAM, port) and is_free(socket.SOCK_STREAM, port + SERVICE_OFFSET):
        return s
    s.close()
    return None


def main():
    wish, command = sys.argv[1], sys.argv[2:]
    old = os.environ.pop("LAUF_PORT_FD", "")
    if old.isdigit():  # Reservierung des vorigen Versuchs
        try:
            os.close(int(old))
        except OSError:
            pass
    ports = random.sample(CANDIDATES, len(CANDIDATES))
    if wish != "auto":
        if not wish.isdigit() or not 1024 <= int(wish) <= 65535 - SERVICE_OFFSET:
            sys.exit("FEHLER: Port muss „auto“ oder eine Zahl von 1024 bis %d sein: %s" % (65535 - SERVICE_OFFSET, wish))
        ports.insert(0, int(wish))
    for port in ports:
        held = reserve(port)
        if held:
            break
        if str(port) == wish:
            print("Port %s ist belegt, nehme einen anderen" % wish, flush=True)
    else:
        sys.exit("FEHLER: kein freier Port gefunden")
    print("Port %d (reserviert)" % port, flush=True)
    held.set_inheritable(True)
    os.environ.update(LAUF_PORT=str(port), LAUF_PORT_PID=str(os.getpid()), LAUF_PORT_FD=str(held.fileno()))
    os.execvp(command[0], command)


if __name__ == "__main__":
    main()

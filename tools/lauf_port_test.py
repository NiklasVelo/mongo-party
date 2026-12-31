#!/usr/bin/env python3
"""Test der Portwahl der Netztests (tools/lauf_lib.sh, tools/lauf_port.py; docs/tests.md, „Ports der Netztests“).

Ein falsches Godot (kleines Skript) spielt Server und Clients, so dauert es nur Sekunden:
- viele gleichzeitige Läufe bekommen verschiedene Ports, nach dem Ende (auch kill -9) ist der Port frei,
- belegte Ports (UDP, TCP + 1000 für den Konto-Dienst, IPv4 und IPv6) werden gemieden,
- kann der Server seinen Port nicht öffnen, geht es mit einem anderen weiter und nie zum fremden Server,
- jeder andere Fehler wird nicht wiederholt, und jedes Lauf-Skript nutzt die gemeinsamen Funktionen.

Aufruf: python3 tools/lauf_port_test.py   (Ergebnis 0 = alles gut)
"""
import glob
import os
import re
import signal
import socket
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PORT_PY = os.path.join(ROOT, "tools", "lauf_port.py")
failed = 0
checks = 0

# Lauf-Skript mit einem Server und einem Client. ART: gut | port N (die ersten N Versuche scheitern am
# Port, dort antwortet ein fremder Server) | kaputt (Absturz) | test (der Test selbst ist rot)
RUN = """#!/bin/bash
set -u
. "%s/tools/lauf_lib.sh"
O=$1; PORT=${2:-auto}
lauf_port
rm -f "$O"/*.log
echo "$PORT" >> "$O/versuche"
"$GODOT" server "$PORT" "$O" > "$O/server.log" 2>&1 &
lauf_server_bereit "$O/server.log" $!
echo "$PORT" >> "$O/clients"
[ "$ART" != test ]
""" % ROOT
FAKE = """#!/bin/bash
n=$(wc -l < "$3/versuche")
case $ART in
	port*) [ "$n" -le "${ART#port }" ] && { echo "ERROR: Couldn't create an ENet host."; sleep 30; };;
	kaputt) echo "SCRIPT ERROR: kaputt"; exit 1;;
esac
echo "Dedizierter Server läuft auf Port $2 (max. 12 Spieler)"
exec sleep 30
"""


def check(ok, what):
    global failed, checks
    checks += 1
    if not ok:
        failed += 1
        print("FEHLER:", what)


def hold(wish="auto", **kwargs):
    """Reserviert einen Port, bis der Prozess endet: (Prozess, Port)."""
    proc = subprocess.Popen([sys.executable, "-I", PORT_PY, wish, "sh", "-c", "echo $LAUF_PORT; exec sleep 60"],
                            stdout=subprocess.PIPE, text=True, **kwargs)
    line = proc.stdout.readline()
    while line and not line.strip().isdigit():
        line = proc.stdout.readline()
    return proc, int(line or 0)


def stop(proc):
    proc.send_signal(signal.SIGKILL)
    proc.wait()
    proc.stdout.close()


def test_reserve():
    # Erst alle starten, dann lesen: Sie suchen wirklich gleichzeitig, und alle wollen denselben Port
    first, port = hold()
    stop(first)
    command = [sys.executable, "-I", PORT_PY, str(port), "sh", "-c", "echo P $LAUF_PORT; exec sleep 60"]
    procs = [subprocess.Popen(command, stdout=subprocess.PIPE, text=True) for _ in range(20)]
    ports = []
    for proc in procs:
        for line in proc.stdout:
            if line.startswith("P "):
                ports.append(int(line[2:]))
                break
    check(len(ports) == 20 and len(set(ports)) == 20, "gleichzeitige Läufe teilen sich einen Port: %s" % sorted(ports))
    check(ports.count(port) == 1, "freier Wunschport wurde nicht genau einmal vergeben")
    for proc in procs:
        stop(proc)
    again, got = hold(str(port))
    check(got == port, "Port nach kill -9 nicht wieder frei")
    stop(again)


def test_busy():
    probe, port = hold()
    stop(probe)
    cases = [("UDP über IPv4", socket.AF_INET, socket.SOCK_DGRAM, "0.0.0.0", port),
             ("UDP nur auf 127.0.0.1", socket.AF_INET, socket.SOCK_DGRAM, "127.0.0.1", port),
             ("TCP des Konto-Dienstes", socket.AF_INET, socket.SOCK_STREAM, "127.0.0.1", port + 1000)]
    if socket.has_ipv6 and os.path.exists("/proc/net/if_inet6"):
        cases.append(("UDP über IPv6 (wie Godot)", socket.AF_INET6, socket.SOCK_DGRAM, "::", port))
    for what, family, kind, address, number in cases:
        with socket.socket(family, kind) as s:
            s.bind((address, number))
            proc, got = hold(str(port))
            check(got not in (0, port), "%s belegt, trotzdem genommen" % what)
            stop(proc)


def run(kind, port="auto"):
    """Ein Lauf mit dem falschen Godot: (Ergebnis, Ausgabe, Ports der Versuche, Ports der Clients)."""
    with tempfile.TemporaryDirectory() as folder:
        for name, text in (("x_lauf.sh", RUN), ("godot", FAKE)):
            with open(os.path.join(folder, name), "w", encoding="utf-8") as f:
                f.write(text)
            os.chmod(os.path.join(folder, name), 0o755)
        env = dict(os.environ, ART=kind, GODOT=os.path.join(folder, "godot"))
        done = subprocess.run(["bash", os.path.join(folder, "x_lauf.sh"), folder, port], env=env, text=True,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60)

        def numbers(name):
            path = os.path.join(folder, name)
            return open(path).read().split() if os.path.exists(path) else []
        return done.returncode, done.stdout, numbers("versuche"), numbers("clients")


def test_retry():
    code, out, tries, clients = run("gut")
    check(code == 0 and len(tries) == 1 and clients == tries, "einfacher Lauf: %s\n%s" % (code, out))
    code, out, tries, clients = run("port 2")
    check(code == 0 and len(set(tries)) == 3 and out.count("PORTFEHLER") == 2, "Portfehler nicht wiederholt: %s\n%s" % (code, out))
    check(clients == tries[-1:], "Client am fremden Server: Versuche %s, Clients %s" % (tries, clients))
    code, out, tries, clients = run("port 99")
    check(code == 75 and len(tries) == 5 and not clients, "endloser Portfehler: %s, %d Versuche\n%s" % (code, len(tries), out))
    # Echte Fehler: genau ein Versuch, rot
    code, out, tries, clients = run("kaputt")
    check(code == 1 and len(tries) == 1 and not clients and "SCRIPT ERROR: kaputt" in out, "Absturz des Servers verdeckt: %s\n%s" % (code, out))
    code, out, tries, clients = run("test")
    check(code == 1 and len(tries) == 1, "roter Test wiederholt: %s\n%s" % (code, out))


def test_scripts():
    """Kein Lauf-Skript darf einen Server starten, ohne Port zu reservieren und auf ihn zu warten."""
    scripts = sorted(glob.glob(os.path.join(ROOT, "tools", "*_lauf.sh"))) + [os.path.join(ROOT, "tools", "test_run.sh")]
    check(len(scripts) > 20, "Lauf-Skripte nicht gefunden")
    for path in scripts:
        text = open(path, encoding="utf-8").read()
        name = os.path.basename(path)
        check(re.search(r"^lauf_port\b", text, re.M), "%s ruft lauf_port nicht auf" % name)
        check(len(re.findall(r"^\s*lauf_server_bereit ", text, re.M)) == len(re.findall(r" --server |^[^#\n]*\bstarten .*& lauf=", text, re.M)),  # starten: über das Startskript des Serverpakets
              "%s wartet nicht mit lauf_server_bereit auf den eigenen Server" % name)
        if "konten_dev.sh\"" in text:
            check("lauf_konten_bereit " in text, "%s wartet nicht mit lauf_konten_bereit" % name)


for test in (test_reserve, test_busy, test_retry, test_scripts):
    began = time.time()
    test()
    print("%s: %.1f s" % (test.__name__, time.time() - began))
print("%d Prüfungen, %d Fehler" % (checks, failed))
sys.exit(1 if failed else 0)

#!/usr/bin/env python3
"""Rundenverwalter von Mongo Party: startet je privater Runde einen eigenen Serverprozess und beendet leere.

Anleitung, Einrichten und Einstellungen: docs/private-runden.md. Braucht nur Python 3.9 und Linux, keine Pakete.

  runden_verwalter.py --schluessel-datei DATEI --adresse spiel.example [--ports 7801-7820] [--hoechstens 10] …

Ablauf: Der Verwalter fragt den Konto-Dienst jede Sekunde nach Bestellungen (nur ausgehendes HTTPS, er öffnet selbst
keinen Port), startet die Serverprozesse und meldet Port und Spielerzahl zurück. Jeder Prozess schreibt seinen Stand
in eine Datei (core/round_server.gd). Fällt der Dienst aus, laufen die Runden weiter.

Keine verwaisten Prozesse: Linux beendet jeden Serverprozess mit dem Verwalter (PR_SET_PDEATHSIG), auch bei kill -9;
außerdem räumt der Verwalter beim Start auf, was in seinem Ordner noch läuft, und eine leere Runde endet auch von
selbst. Ein zweiter Verwalter auf demselben Ordner startet nicht.
"""
import argparse
import ctypes
import fcntl
import json
import os
import re
import shlex
import shutil
import signal
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request

SYNC_SECONDS = 1.0          # so oft fragt er den Dienst
HTTP_TIMEOUT = 5.0
START_TIMEOUT = 45.0        # so lange darf ein Serverprozess bis „bereit“ brauchen
HANG_SECONDS = 60.0         # so alt darf sein letzter Stand sein, sonst hängt er
STOP_SECONDS = 5.0          # so viel Zeit bekommt er zum Beenden, dann SIGKILL
MAX_LOG = 5 * 1024 * 1024
PR_SET_PDEATHSIG = 1
LIBC = ctypes.CDLL(None, use_errno=True)


def log(text):
    print(text, flush=True)


def port_range(raw):
    match = re.fullmatch(r"(\d+)(?:-(\d+))?", raw.strip())
    first, last = (int(match[1]), int(match[2] or match[1])) if match else (0, 0)
    if not 1024 <= first <= last <= 65535:
        raise argparse.ArgumentTypeError("Ports als VON-BIS angeben, z. B. 7801-7820 (1024 bis 65535)")
    return range(first, last + 1)


def port_free(port):
    """Hat niemand anderes den UDP-Port? Godot horcht auf IPv6 und IPv4 zugleich."""
    for family, address in ((socket.AF_INET6, "::"), (socket.AF_INET, "0.0.0.0")):
        try:
            with socket.socket(family, socket.SOCK_DGRAM) as s:
                if family == socket.AF_INET6:
                    s.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 1)
                s.bind((address, port))
        except OSError as e:
            if family == socket.AF_INET6 and e.errno != 98:  # Rechner ohne IPv6 (98 = belegt)
                continue
            return False
    return True


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


class Round:
    def __init__(self, round_id, port, folder):
        self.id, self.port, self.folder = round_id, port, folder
        self.process = None
        self.started = time.monotonic()
        self.state = "starting"          # starting, open, ended
        self.players = 0
        self.reason = ""                 # warum beendet
        self.kill_at = None              # Beenden läuft: danach SIGKILL
        self.status_file = os.path.join(folder, "stand.json")

    def report(self):
        return {"id": self.id, "state": self.state, "port": self.port, "players": self.players, "reason": self.reason}


# Godot liest neben seinem Programm eine override.cfg. Damit schreibt nur ein so gestarteter Server jede Zeile sofort in sein Log
# (server.log), sonst fehlen nach einem Absturz die letzten. Das Spiel der Spieler puffert weiter: Es läuft aus einem anderen Ordner.
OVERRIDE = "override.cfg"
SERVER_SETTINGS = "[application]\nrun/flush_stdout_on_print=true\n"


class Manager:
    def __init__(self, options):
        self.o = options
        self.rounds = {}                 # id -> Round (laufende)
        self.ended = {}                  # id -> letzte Meldung, bis der Dienst sie hat
        self.running = True
        self.offline = False
        self.next_sync = 0.0
        self.server_args = None

    # --- Prozesse -----------------------------------------------------------------------

    def folder(self, port):
        """Datenordner je Port, bleibt erhalten: Darin liegen auch Ergebnisse, die der Dienst noch nicht hat
        (user://ausstehend.json); die nächste Runde auf dem Port reicht sie nach."""
        return os.path.join(self.o.daten, "runde-%d" % port)

    def pending(self, port):
        for root, _, files in os.walk(self.folder(port)):
            if "ausstehend.json" in files:
                try:
                    return os.path.getsize(os.path.join(root, "ausstehend.json")) > 2
                except OSError:
                    return False
        return False

    def pick_port(self):
        used = {r.port for r in self.rounds.values()}
        free = [p for p in self.o.ports if p not in used]
        free.sort(key=lambda p: not self.pending(p))  # zuerst, wo noch Ergebnisse warten
        return next((p for p in free if port_free(p)), None)

    def program(self):
        """Befehl zum Starten. Aus einem einzelnen Programm wird je Fassung eine eigene Kopie: Godot liest seine Daten
        laufend aus der Programmdatei nach, ein Update mitten in der Runde würde sie sonst zerstören."""
        if len(self.o.programm) > 1:
            return self.o.programm
        source = self.o.programm[0]
        info = os.stat(source)
        folder = os.path.join(self.o.daten, "programm")
        target = os.path.join(folder, "%d-%d" % (info.st_mtime_ns, info.st_size))
        if not os.path.exists(target):
            os.makedirs(folder, exist_ok=True)
            in_use = {os.path.basename(r.process.args[0]) for r in self.rounds.values()}
            for name in os.listdir(folder):
                if name not in in_use and name != OVERRIDE:
                    os.unlink(os.path.join(folder, name))
            shutil.copyfile(source, target + ".neu")
            os.chmod(target + ".neu", 0o755)
            os.replace(target + ".neu", target)
        with open(os.path.join(folder, OVERRIDE), "w", encoding="utf-8") as f:
            f.write(SERVER_SETTINGS)
        return [target]

    def start(self, round_id):
        if len(self.rounds) >= self.o.hoechstens:
            return self.refuse(round_id, "die Obergrenze von %d Runden ist erreicht" % self.o.hoechstens)
        port = self.pick_port()
        if port is None:
            return self.refuse(round_id, "kein Port in %d-%d ist frei" % (self.o.ports[0], self.o.ports[-1]))
        r = Round(round_id, port, self.folder(port))
        try:
            os.makedirs(r.folder, mode=0o700, exist_ok=True)
            if os.path.exists(r.status_file):
                os.unlink(r.status_file)
            command = self.program() + ["--headless", "--", "--server", "--port", str(port), "--round", round_id,
                "--round-status", r.status_file, "--round-wait", str(self.o.warten), "--round-empty", str(self.o.leer),
                "--accounts-url", self.o.dienst, "--server-key-file", self.o.schluessel_datei] + self.o.spiel_argumente
            env = {**os.environ, "HOME": r.folder, "XDG_DATA_HOME": r.folder + "/daten", "XDG_CONFIG_HOME": r.folder + "/config",
                   "XDG_CACHE_HOME": r.folder + "/cache"}
            log_path = os.path.join(r.folder, "server.log")
            if os.path.exists(log_path):
                os.replace(log_path, log_path + ".1")
            parent = os.getpid()

            def die_with_parent():
                LIBC.prctl(PR_SET_PDEATHSIG, signal.SIGKILL)
                if os.getppid() != parent:
                    os._exit(1)  # der Verwalter ist genau jetzt gestorben

            with open(log_path, "wb") as out:
                r.process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
                                             env=env, preexec_fn=die_with_parent, start_new_session=True)
            with open(os.path.join(r.folder, "pid"), "w", encoding="utf-8") as f:
                f.write(str(r.process.pid))
        except OSError as e:
            if r.process:
                r.process.kill()
                r.process.wait()
            return self.refuse(round_id, str(e))
        self.rounds[round_id] = r
        log("Runde %s: startet auf Port %d (%d von %d)" % (round_id[:8], port, len(self.rounds), self.o.hoechstens))

    def refuse(self, round_id, why):
        log("Runde %s: nicht gestartet, %s" % (round_id[:8], why))
        self.ended[round_id] = {"id": round_id, "state": "ended", "reason": "failed"}

    def stop(self, r, reason):
        if r.kill_at is None:
            r.reason = r.reason or reason
            r.kill_at = time.monotonic() + STOP_SECONDS
            r.process.terminate()

    def watch(self):
        """Stand aller Prozesse lesen, beendete austragen, hängende abschießen."""
        now = time.monotonic()
        for r in list(self.rounds.values()):
            code = r.process.poll()
            status = read_json(r.status_file)
            if code is not None:
                if not r.reason:
                    r.reason = str(status.get("ended") or ("failed" if r.state == "starting" else "crash"))
                log("Runde %s: beendet (%s, Ergebnis %d, Port %d)" % (r.id[:8], r.reason, code, r.port))
                if r.reason in ("failed", "crash"):
                    log("  Log: %s" % os.path.join(r.folder, "server.log"))
                r.state = "ended"
                self.ended[r.id] = r.report()
                del self.rounds[r.id]
                try:
                    os.unlink(os.path.join(r.folder, "pid"))
                except OSError:
                    pass
                continue
            if r.kill_at is not None:
                if now > r.kill_at:
                    r.process.kill()
                continue
            if status and r.state == "starting":
                r.state = "open"
                log("Runde %s: bereit nach %.1f s" % (r.id[:8], now - r.started))
            if status.get("ended") and r.state == "open":  # nimmt niemanden mehr an, reicht nur noch Ergebnisse nach
                r.state, r.players, r.reason = "ended", 0, str(status["ended"])
            if r.state == "open":
                r.players = int(status.get("players", r.players))
                try:
                    age = time.time() - os.stat(r.status_file).st_mtime
                except OSError:
                    age = 0.0
                if age > HANG_SECONDS:
                    log("Runde %s: meldet sich seit %d s nicht mehr" % (r.id[:8], age))
                    self.stop(r, "crash")
                elif now - r.started > self.o.hoechstdauer * 3600:
                    self.stop(r, "stopped")
                elif os.path.getsize(os.path.join(r.folder, "server.log")) > MAX_LOG:
                    os.truncate(os.path.join(r.folder, "server.log"), 0)
            elif r.state == "starting" and now - r.started > START_TIMEOUT:
                self.stop(r, "failed")

    def sweep(self):
        """Beim Start: Was ein früherer Verwalter in diesem Ordner zurückgelassen hat, beenden (nur zur Sicherheit)."""
        for name in os.listdir(self.o.daten):
            pid_file = os.path.join(self.o.daten, name, "pid")
            if not name.startswith("runde-") or not os.path.exists(pid_file):
                continue
            try:
                with open(pid_file, encoding="utf-8") as f:
                    pid = int(f.read())
                with open("/proc/%d/cmdline" % pid, "rb") as f:
                    mine = os.path.join(self.o.daten, name, "stand.json").encode() in f.read().split(b"\0")
                if mine:  # die Nummer kann inzwischen einem anderen Programm gehören
                    log("Verwaisten Serverprozess %d beendet (%s)" % (pid, name))
                    os.kill(pid, signal.SIGKILL)
            except (OSError, ValueError):
                pass
            os.unlink(pid_file)

    # --- Konto-Dienst -------------------------------------------------------------------

    def sync(self):
        sent = list(self.ended)
        body = {"address": self.o.adresse, "max_rounds": self.o.hoechstens if self.running else 0,
                "rounds": [r.report() for r in self.rounds.values()] + list(self.ended.values())}
        with open(self.o.schluessel_datei, encoding="utf-8") as f:
            key = f.read().strip()
        request = urllib.request.Request(self.o.dienst + "/v1/server/rounds", json.dumps(body).encode(),
                                         {"Content-Type": "application/json", "X-Server-Key": key})
        try:
            with urllib.request.urlopen(request, timeout=HTTP_TIMEOUT) as answer:
                data = json.load(answer)
            start, stop = list(data["start"]), list(data["stop"])
        except (OSError, ValueError, KeyError, TypeError) as e:
            if not self.offline:
                hint = {403: " (Server-Schlüssel falsch oder nicht offiziell)", 404: " (der Dienst kennt noch keine privaten Runden)"}
                log("Konto-Dienst: %s%s, versuche es weiter" % (e, hint.get(getattr(e, "code", 0), "")))
            self.offline = True
            return False
        if self.offline:
            log("Konto-Dienst wieder erreichbar")
        self.offline = False
        for round_id in sent:
            del self.ended[round_id]
        for round_id in stop:
            if round_id in self.rounds:
                self.stop(self.rounds[round_id], "stopped")
        for round_id in start:
            if self.running and round_id not in self.rounds and re.fullmatch(r"[0-9a-f]{8,40}", str(round_id)):
                self.start(round_id)
        return True

    # --- Ablauf -------------------------------------------------------------------------

    def tick(self):
        self.watch()
        if time.monotonic() >= self.next_sync:
            ok = self.sync()
            self.next_sync = time.monotonic() + (SYNC_SECONDS if ok else 5 * SYNC_SECONDS)

    def run(self):
        while self.running:
            self.tick()
            time.sleep(0.2)
        self.shut_down()

    def shut_down(self):
        log("Verwalter endet, %d Runden werden beendet" % len(self.rounds))
        for r in self.rounds.values():
            self.stop(r, "stopped")
        while self.rounds:
            self.watch()
            time.sleep(0.05)
        self.sync()  # max_rounds 0: Das Menü bietet sofort keine privaten Runden mehr an


def parse(argv=None):
    env = os.environ.get
    parser = argparse.ArgumentParser(description="Startet und beendet die Serverprozesse privater Runden (docs/private-runden.md).")
    parser.add_argument("--schluessel-datei", default=env("MONGO_RUNDEN_SCHLUESSEL", ""), help="Schlüssel aus „mongo-konten server-neu“")
    parser.add_argument("--adresse", default=env("MONGO_RUNDEN_ADRESSE", ""), help="öffentlicher Name dieses Rechners, ohne Port")
    parser.add_argument("--ports", type=port_range, default=env("MONGO_RUNDEN_PORTS", "7801-7820"), help="UDP-Ports VON-BIS")
    parser.add_argument("--hoechstens", type=int, default=int(env("MONGO_RUNDEN_HOECHSTENS", "10")), help="so viele Runden gleichzeitig")
    parser.add_argument("--dienst", default=env("MONGO_RUNDEN_DIENST", "https://konten.halluzinator.de"), help="Adresse des Konto-Dienstes")
    parser.add_argument("--programm", type=shlex.split, default=env("MONGO_RUNDEN_PROGRAMM", "/opt/mongo-party/MongoParty.x86_64"),
                        help="Spiel, das als Server startet (zum Entwickeln auch „godot --path ORDNER“)")
    parser.add_argument("--daten", default=env("MONGO_RUNDEN_DATEN", "/var/lib/mongo-party-runden"), help="eigener Datenordner")
    parser.add_argument("--warten", type=int, default=180, help="Sekunden, bis eine nie betretene Runde schließt")
    parser.add_argument("--leer", type=int, default=60, help="Sekunden, bis eine verlassene Runde schließt")
    parser.add_argument("--hoechstdauer", type=float, default=12.0, help="Stunden, nach denen eine Runde auf jeden Fall endet")
    parser.add_argument("--spiel-argumente", type=shlex.split, default=[], help="zusätzliche Argumente für die Server (zum Testen)")
    o = parser.parse_args(argv)
    if not o.schluessel_datei or not os.path.isfile(o.schluessel_datei):
        parser.error("--schluessel-datei fehlt oder ist keine Datei")
    if not re.fullmatch(r"[A-Za-z0-9.:\[\]-]+", o.adresse):
        parser.error("--adresse fehlt oder ist ungültig (Name oder IP ohne Port)")
    if not re.match(r"https://|http://(127\.0\.0\.1|localhost)(?:[:/]|$)", o.dienst):
        parser.error("--dienst muss mit https:// beginnen")  # sonst ginge der Schlüssel offen übers Netz
    if not 1 <= o.hoechstens <= len(o.ports):
        parser.error("--hoechstens muss zwischen 1 und der Zahl der Ports (%d) liegen" % len(o.ports))
    if not o.programm or not shutil.which(o.programm[0]):
        parser.error("--programm nicht gefunden: " + " ".join(o.programm))
    o.programm[0] = os.path.abspath(shutil.which(o.programm[0]))
    o.dienst = o.dienst.rstrip("/")
    o.schluessel_datei, o.daten = os.path.abspath(o.schluessel_datei), os.path.abspath(o.daten)
    return o


def main():
    options = parse()
    os.makedirs(options.daten, mode=0o700, exist_ok=True)
    lock = open(os.path.join(options.daten, "sperre"), "w", encoding="utf-8")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        sys.exit("FEHLER: Auf %s läuft schon ein Verwalter." % options.daten)
    manager = Manager(options)

    def end(*_):
        manager.running = False
    signal.signal(signal.SIGTERM, end)
    signal.signal(signal.SIGINT, end)
    manager.sweep()
    log("Verwalter bereit: höchstens %d Runden, Ports %d-%d, Adresse %s, Dienst %s" % (
        options.hoechstens, options.ports[0], options.ports[-1], options.adresse, options.dienst))
    manager.run()


if __name__ == "__main__":
    main()

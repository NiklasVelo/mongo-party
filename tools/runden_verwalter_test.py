#!/usr/bin/env python3
"""Rundenverwalter (tools/runden_verwalter.py) ohne Godot und ohne echten Konto-Dienst prüfen: Starten, Obergrenze,
Ports, Abstürze, Hänger, Neustart ohne verwaiste Prozesse, Programmtausch während einer Runde. Der Dienst und der
Serverprozess sind nachgestellt; das Zusammenspiel mit den echten prüft tools/private_runde_lauf.sh.
Testlauf-Zeit: 180"""
import http.server
import importlib.util
import json
import os
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest

sys.dont_write_bytecode = True
TOOL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "runden_verwalter.py")

# Serverprozess: Der Anfang der Kennung bestimmt, was er tut
FAKE = '''#!%s -I
import json, os, socket, sys, time
def value(key): return sys.argv[sys.argv.index(key) + 1]
round_id, path = value("--round"), value("--round-status")
print("Fassung 1", flush=True)
if round_id.startswith("fa11"): sys.exit(1)
s = socket.socket(socket.AF_INET6, socket.SOCK_DGRAM); s.bind(("::", int(value("--port"))))
def write(**data):
    with open(path + ".neu", "w") as f: json.dump(data, f)
    os.replace(path + ".neu", path)
if round_id.startswith("bad0"): time.sleep(600)
write(players=3)
if round_id.startswith("dead"): time.sleep(0.5); os._exit(9)
if round_id.startswith("e0"): time.sleep(0.5); write(players=0, ended="empty"); sys.exit(0)
time.sleep(600)
''' % sys.executable


class Service(http.server.ThreadingHTTPServer):
    """Konto-Dienst: gibt orders als Bestellungen heraus, bis der Verwalter sie meldet."""
    daemon_threads = True

    def __init__(self):
        super().__init__(("127.0.0.1", 0), Handler)
        self.orders, self.stops, self.seen, self.key, self.max_rounds, self.broken = [], [], {}, "", None, False
        threading.Thread(target=self.serve_forever, daemon=True).start()


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        s = self.server
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if s.broken:
            return self.send_error(503)
        s.key, s.max_rounds = self.headers["X-Server-Key"], body["max_rounds"]
        for r in body["rounds"]:
            s.seen.setdefault(r["id"], []).append(r)
        s.live = {r["id"]: r for r in body["rounds"] if r["state"] != "ended"}
        answer = json.dumps({"start": [i for i in s.orders if i not in s.seen], "stop": s.stops}).encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(answer)))
        self.end_headers()
        self.wfile.write(answer)

    def log_message(self, *args):
        pass


def alive(pid):
    try:
        with open("/proc/%d/stat" % pid) as f:
            return f.read().rsplit(")", 1)[1].split()[0] != "Z"
    except OSError:
        return False


def free_ports(count):
    """Freie Nachbarports, wie lauf_port.py unterhalb der von Linux selbst vergebenen."""
    for first in range(20000 + os.getpid() % 5000, 32000 - count):
        try:
            for port in range(first, first + count):
                with socket.socket(socket.AF_INET6, socket.SOCK_DGRAM) as s:
                    s.bind(("::", port))
            return first
        except OSError:
            continue
    raise RuntimeError("keine freien Ports")


class ManagerTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.data = os.path.join(self.dir.name, "daten")
        self.program = os.path.join(self.dir.name, "spiel")
        self.write_program(FAKE)
        self.key_file = os.path.join(self.dir.name, "schluessel")
        with open(self.key_file, "w") as f:
            f.write("geheim\n")
        self.service = Service()
        self.addCleanup(self.service.server_close)
        self.addCleanup(self.service.shutdown)
        self.first = free_ports(4)
        self.managers = []
        self.addCleanup(self.end_all)

    def write_program(self, text):
        with open(self.program + ".neu", "w") as f:
            f.write(text)
        os.chmod(self.program + ".neu", 0o755)
        os.replace(self.program + ".neu", self.program)

    def end_all(self):
        for m in self.managers:
            if m.poll() is None:
                m.kill()
            m.wait()

    def command(self, *extra):
        return [sys.executable, "-I", TOOL, "--schluessel-datei", self.key_file, "--adresse", "spiel.example", "--ports",
                "%d-%d" % (self.first, self.first + 3), "--hoechstens", "3", "--programm", self.program, "--daten", self.data,
                "--dienst", "http://127.0.0.1:%d" % self.service.server_port, *extra]

    def manager(self, *extra):
        self.log = os.path.join(self.dir.name, "log%d" % len(self.managers))
        with open(self.log, "w") as out:
            m = subprocess.Popen(self.command(*extra), stdout=out, stderr=out, env={**os.environ, "no_proxy": "127.0.0.1"})
        self.managers.append(m)
        return m

    def wait(self, condition, what, seconds=20):
        until = time.monotonic() + seconds
        while time.monotonic() < until:
            result = condition()
            if result:
                return result
            time.sleep(0.05)
        with open(self.log) as f:
            self.fail("%s nicht eingetreten\n%s\n%s" % (what, self.service.seen, f.read()))

    def state(self, round_id):
        return (self.service.seen.get(round_id) or [{"state": ""}])[-1]

    def open_round(self, round_id):
        self.service.orders.append(round_id)
        return self.wait(lambda: self.state(round_id)["state"] == "open" and self.state(round_id), round_id + " offen")

    def pid(self, port):
        with open(os.path.join(self.data, "runde-%d" % port, "pid")) as f:
            return int(f.read())

    def test_start_report_and_limit(self):
        self.manager()
        ports = {self.open_round("aaaa000%d" % i)["port"] for i in range(3)}
        self.assertEqual(len(ports), 3)
        self.assertEqual((self.service.key, self.service.max_rounds), ("geheim", 3))
        self.assertEqual(self.state("aaaa0000")["players"], 3)
        self.service.orders.append("aaaa0009")  # eine zu viel
        self.wait(lambda: self.state("aaaa0009")["state"] == "ended", "abgelehnt")
        self.assertEqual(self.state("aaaa0009")["reason"], "failed")
        self.service.stops = ["aaaa0000"]
        self.wait(lambda: self.state("aaaa0000")["state"] == "ended", "auf Wunsch beendet")
        self.open_round("aaaa0004")  # der Platz ist wieder frei

    def test_crash_failure_and_empty(self):
        self.manager()
        steady = self.open_round("aaaa0000")
        for round_id, reason in [("dead0000", "crash"), ("fa110000", "failed"), ("e0000000", "empty")]:
            self.service.orders.append(round_id)
            self.wait(lambda: self.state(round_id)["state"] == "ended", round_id + " beendet")
            self.assertEqual(self.state(round_id)["reason"], reason)
        self.assertTrue(alive(self.pid(steady["port"])))  # die Nachbarrunde merkt nichts

    def test_busy_port_is_skipped(self):
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.bind(("0.0.0.0", self.first))
            self.manager()
            self.assertEqual(self.open_round("aaaa0000")["port"], self.first + 1)

    def test_unsent_results_go_first(self):
        folder = os.path.join(self.data, "runde-%d" % (self.first + 2), "daten")
        os.makedirs(folder)
        with open(os.path.join(folder, "ausstehend.json"), "w") as f:
            f.write('[{"path": "/v1/server/results"}]')
        self.manager()
        self.assertEqual(self.open_round("aaaa0000")["port"], self.first + 2)

    def test_no_orphans(self):
        """Weder nach kill -9 noch nach einem geordneten Ende bleibt ein Serverprozess übrig."""
        for how in (signal.SIGKILL, signal.SIGTERM):
            m = self.manager()
            round_id = "aaaa%04d" % how
            pid = self.pid(self.open_round(round_id)["port"])
            m.send_signal(how)
            m.wait(15)
            self.wait(lambda: not alive(pid), "Serverprozess weg (Signal %d)" % how)
        self.assertEqual((self.state(round_id)["state"], self.service.max_rounds), ("ended", 0))
        self.manager()
        self.wait(lambda: self.service.max_rounds == 3, "neuer Verwalter")
        self.assertEqual(self.service.live, {})

    def test_sweeps_leftovers(self):
        """Ein Prozess, der trotz allem noch läuft, wird beim Start beendet, ein fremder mit derselben Nummer nicht."""
        others = []
        for i, mine in enumerate([True, False]):
            folder = os.path.join(self.data, "runde-%d" % (self.first + i))
            os.makedirs(folder)
            marker = [os.path.join(folder, "stand.json")] if mine else []
            p = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(600)", *marker])
            self.addCleanup(p.wait)
            self.addCleanup(p.kill)
            others.append(p)
            with open(os.path.join(folder, "pid"), "w") as f:
                f.write(str(p.pid))
        self.manager()
        self.wait(lambda: not alive(others[0].pid), "Überbleibsel beendet")
        self.assertTrue(alive(others[1].pid))

    def test_second_manager_refused(self):
        self.manager()
        self.wait(lambda: self.service.max_rounds == 3, "erster Verwalter")
        second = subprocess.run(self.command(), capture_output=True, text=True, timeout=20)
        self.assertNotEqual(second.returncode, 0)
        self.assertIn("läuft schon ein Verwalter", second.stderr)

    def test_service_outage(self):
        """Fällt der Dienst aus, laufen die Runden weiter und werden danach wieder gemeldet."""
        self.manager()
        pid = self.pid(self.open_round("aaaa0000")["port"])
        self.service.broken = True
        time.sleep(2)
        self.service.seen.clear()
        self.service.broken = False
        self.wait(lambda: self.state("aaaa0000")["state"] == "open", "wieder gemeldet")
        self.assertTrue(alive(pid))

    def test_update_while_playing(self):
        """Ein Update tauscht das Programm aus: Laufende Runden behalten ihre Fassung, neue nehmen die neue."""
        self.manager()
        first = self.open_round("aaaa0000")
        self.write_program(FAKE.replace("Fassung 1", "Fassung zwei"))
        second = self.open_round("aaaa0001")
        for r, text in ((first, "Fassung 1"), (second, "Fassung zwei")):
            with open("/proc/%d/cmdline" % self.pid(r["port"]), "rb") as f:
                program = [a for a in f.read().decode().split("\0") if "/programm/" in a][0]
            with open(program) as f:
                self.assertIn(text, f.read())
        folder = os.path.dirname(program)
        self.assertEqual(len([n for n in os.listdir(folder) if n != "override.cfg"]), 2)
        with open(os.path.join(folder, "override.cfg")) as f:  # nur die Server schreiben ihr Log ungepuffert
            self.assertIn("run/flush_stdout_on_print=true", f.read())

    def test_hanging_processes(self):
        """Wer nie bereit wird oder sich nicht mehr meldet, wird beendet."""
        spec = importlib.util.spec_from_file_location("runden_verwalter", TOOL)
        tool = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(tool)
        tool.log = lambda text: None
        tool.START_TIMEOUT = tool.HANG_SECONDS = 1.0
        tool.STOP_SECONDS = 0.2
        manager = tool.Manager(tool.parse(self.command()[3:]))
        for round_id, reason in (("bad00000", "failed"), ("aaaa0000", "crash")):  # aaaa schreibt seinen Stand nur einmal
            manager.start(round_id)
            until = time.monotonic() + 15
            while round_id in manager.rounds and time.monotonic() < until:
                manager.watch()
                time.sleep(0.05)
            self.assertEqual(manager.ended[round_id]["reason"], reason)

    def test_bad_settings(self):
        for wrong in (["--ports", "80-90"], ["--hoechstens", "9"], ["--adresse", "a b"], ["--dienst", "http://spiel.example"],
                      ["--dienst", "http://127.0.0.1.spiel.example"], ["--programm", "/gibt/es/nicht"]):
            done = subprocess.run(self.command(*wrong), capture_output=True, text=True, timeout=20)
            self.assertEqual(done.returncode, 2, wrong)


if __name__ == "__main__":
    unittest.main()

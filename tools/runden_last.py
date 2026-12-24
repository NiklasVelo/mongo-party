#!/usr/bin/env python3
"""Lastmessung für private Runden: Was kostet ein Serverprozess (CPU, Speicher, Bildzeit)?

  tools/runden_last.py [--minispiele ID,ID] [--runden 1,2] [--bots 12] [--leer 10] [--port 11000]

Startet echte Serverprozesse und je Runde --bots Bots ohne Fenster auf demselben Rechner und misst nur die Server, und zwar während
gespielt wird. Dazu --leer Server ohne Spieler (Grundverbrauch). Die Bots brauchen ein Vielfaches der CPU des Servers: Bei mehreren
Runden begrenzen sie den Rechner, nicht die Server. „Prozent“ heißt Prozent eines Kerns.
Nie auf dem Rechner laufen lassen, auf dem gerade jemand spielt. Umgebung: GODOT = Godot-Programm."""
import argparse
import json
import os
import statistics
import subprocess
import tempfile
import time

GODOT = os.environ.get("GODOT", "godot")
TICKS = os.sysconf("SC_CLK_TCK")
GAMES = "tasten_duell,kartrennen,bodenlava,battle_royale,lasertag,sumo_ring"


def cpu_seconds(pid):
    with open("/proc/%d/stat" % pid) as f:
        fields = f.read().rsplit(")", 1)[1].split()
    return (int(fields[11]) + int(fields[12])) / TICKS


def memory(pid):
    """(RSS, eigener Speicher) in MB; was sich Prozesse teilen (Programmdatei), zählt nur in RSS."""
    values = {}
    with open("/proc/%d/smaps_rollup" % pid) as f:
        for line in f:
            parts = line.split()
            if parts[0].endswith(":") and parts[1].isdigit():
                values[parts[0][:-1]] = int(parts[1]) / 1024
    return values["Rss"], values["Private_Clean"] + values["Private_Dirty"]


class Server:
    def __init__(self, folder, port, *extra):
        self.port, self.status_file = port, os.path.join(folder, "stand%d.json" % port)
        self.log = open(os.path.join(folder, "server%d.log" % port), "w")
        key = os.path.join(folder, "schluessel")
        with open(key, "w") as f:
            f.write("last")
        # Den Konto-Dienst gibt es hier nicht (Port 9): Bots spielen als Gäste
        self.process = subprocess.Popen([GODOT, "--headless", "--path", ".", "--", "--server", "--port", str(port), "--round", "last",
            "--round-status", self.status_file, "--server-key-file", key, "--accounts-url", "http://127.0.0.1:9", "--allow-bots", *extra],
            stdout=self.log, stderr=self.log)
        self.last = None
        self.share, self.longest, self.process_ms, self.physics_ms, self.fps = [], [], [], [], []

    def status(self):
        try:
            with open(self.status_file) as f:
                return json.load(f)
        except (OSError, ValueError):
            return {}

    def sample(self):
        """CPU-Anteil seit dem letzten Mal, nur solange gespielt wird."""
        now, used, status = time.monotonic(), cpu_seconds(self.process.pid), self.status()
        playing = status.get("phase") == "PLAYING"
        if playing and self.last and self.last[2]:
            self.share.append(100 * (used - self.last[1]) / (now - self.last[0]))
            for name in ("process_ms", "physics_ms", "fps"):
                getattr(self, name).append(status[name])
            self.longest.append(status["longest_ms"])
        self.last = (now, used, playing)


def stop(processes):
    for p in processes:
        p.terminate()
    for p in processes:
        try:
            p.wait(10)
        except subprocess.TimeoutExpired:
            p.kill()
            p.wait()


def play(folder, port, game, rounds, bots, seconds):
    servers = [Server(folder, port + i, "--rounds", "1", "--quick", "--minigame", game, "--mutation", "aus", "--mode", "solo")
               for i in range(rounds)]
    clients = []
    try:
        until = time.monotonic() + 60
        while not all(s.status() for s in servers) and time.monotonic() < until:
            time.sleep(0.2)
        for s in servers:
            for i in range(bots):
                clients.append(subprocess.Popen([GODOT, "--headless", "--max-fps", "30", "--path", ".", "--", "--no-intro", "--join",
                    "127.0.0.1", "--port", str(s.port), "--name", "B%d" % i, "--bot", "--auto-ready", "--auto-start", str(bots)],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
                time.sleep(0.15)
        until = time.monotonic() + seconds + 90
        while time.monotonic() < until and min(len(s.share) for s in servers) < seconds:
            time.sleep(1.0)
            for s in servers:
                s.sample()
        samples = [x for s in servers for x in s.share]
        if not samples:
            print("%-16s %d Runde(n): nicht gespielt" % (game, rounds), flush=True)
            return
        rss, own = zip(*(memory(s.process.pid) for s in servers))
        print("%-16s %d Runde(n) × %d Bots: CPU %5.1f %% (95%%: %5.1f %%)  Bildzeit %5.2f ms, Physik %5.2f ms  %4.1f Bilder/s, längstes %4.0f ms"
              "  Speicher %3.0f MB, eigener %3.0f MB  (%d Messungen, Last %.1f)" % (
              game, rounds, bots, statistics.mean(samples), sorted(samples)[int(len(samples) * 0.95)],
              statistics.mean(x for s in servers for x in s.process_ms), statistics.mean(x for s in servers for x in s.physics_ms),
              statistics.mean(x for s in servers for x in s.fps), max(x for s in servers for x in s.longest),
              max(rss), max(own), len(samples), os.getloadavg()[0]), flush=True)
    finally:
        stop(clients + [s.process for s in servers])


def idle(folder, port, count):
    servers = [Server(folder, port + i) for i in range(count)]
    try:
        time.sleep(15)
        before = [cpu_seconds(s.process.pid) for s in servers]
        time.sleep(20)
        share = [5 * (cpu_seconds(s.process.pid) - b) for s, b in zip(servers, before)]
        rss, own = zip(*(memory(s.process.pid) for s in servers))
        print("%d leere Server: je %.1f %% CPU, %.0f MB Speicher, eigener %.0f MB" % (
              count, statistics.mean(share), statistics.mean(rss), statistics.mean(own)), flush=True)
    finally:
        stop([s.process for s in servers])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--minispiele", default=GAMES)
    parser.add_argument("--runden", default="1")
    parser.add_argument("--bots", type=int, default=12)
    parser.add_argument("--sekunden", type=int, default=25)
    parser.add_argument("--leer", type=int, default=0)
    parser.add_argument("--port", type=int, default=11000)
    o = parser.parse_args()
    with open("/proc/cpuinfo") as f:
        model = next((line.split(":")[1].strip() for line in f if line.startswith("model name")), "?")
    memory_gb = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES") / 2 ** 30
    print("%s: %d Kerne (%s), %.0f GB, Last vorher %.1f" % (os.uname().nodename, os.cpu_count(), model, memory_gb, os.getloadavg()[0]), flush=True)
    with tempfile.TemporaryDirectory() as folder:
        if o.leer:
            idle(folder, o.port, o.leer)
        for count in o.runden.split(","):
            for game in o.minispiele.split(","):
                play(folder, o.port + 100, game, int(count), o.bots, o.sekunden)


if __name__ == "__main__":
    main()

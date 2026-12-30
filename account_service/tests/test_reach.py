"""Erreichbarkeit (reach.py): wohin der Dienst anklopft und wohin nie, was als Antwort gilt."""
import socket
import struct
import threading
import time

import pytest
from test_hosting import Hosted, admin, anna, client, listed, on  # noqa: F401 (Fixtures)
from test_server_id import EVIL, FRIEND, Foreign

from mongo_konten import db, reach

PUBLIC = "8.8.8.8"


@pytest.mark.parametrize("ip, port, ok", [
    (PUBLIC, 7777, True), ("2a01:4f8::1", 7777, True),
    ("127.0.0.1", 7777, False), ("10.1.2.3", 7777, False), ("192.168.1.5", 7777, False), ("172.17.0.1", 7777, False),
    ("169.254.169.254", 7777, False), ("100.64.1.1", 7777, False), ("0.0.0.0", 7777, False), ("224.0.0.1", 7777, False),
    ("255.255.255.255", 7777, False), ("::1", 7777, False), ("fe80::1", 7777, False), ("fd00::1", 7777, False), ("ff02::1", 7777, False),
    ("::ffff:10.0.0.1", 7777, False), ("2002:a00:1::", 7777, False), ("64:ff9b::a00:1", 7777, False), ("2001:0:1::1", 7777, False),
    (PUBLIC, 53, False), (PUBLIC, 1023, False), (PUBLIC, 1024, True), (PUBLIC, 70000, False), ("localhost", 7777, False), ("", 7777, False),
])
def test_where_it_may_knock(ip, port, ok):
    assert reach.allowed(ip, port) is ok


def test_local_only_in_test_mode():
    assert reach.allowed("127.0.0.1", 7777, local=True) and not reach.allowed("10.0.0.1", 7777, local=True)


def wait_for(what):
    end = time.monotonic() + 10
    while not what() and time.monotonic() < end:
        time.sleep(0.01)
    return what()


def test_only_the_address_it_came_from(client, on, anna, clock):  # noqa: F811
    """Der Server kann kein Ziel nennen, egal was er schickt; und je Ziel wird nur selten geklopft."""
    host = Hosted(client, anna, ip=PUBLIC)
    assert wait_for(lambda: client.knocks == [(PUBLIC, 7777)])
    host.announce(local=["1.1.1.1", "10.0.0.1", "169.254.169.254"], address="1.1.1.1", ip="1.1.1.1")
    second = Hosted(client, anna, ip=PUBLIC)  # noch ein Server, dasselbe Ziel
    for _ in range(5):
        second.announce()
    assert wait_for(lambda: listed(client, anna)[0]["reachable"] is True)
    assert client.knocks == [(PUBLIC, 7777)]
    clock.advance(reach.RECHECK_BAD)
    host.announce()
    assert client.knocks == [(PUBLIC, 7777)]  # erreichbar: erst nach RECHECK_GOOD wieder
    clock.advance(reach.RECHECK_GOOD)
    host.announce()
    assert wait_for(lambda: client.knocks == [(PUBLIC, 7777)] * 2)


def test_never_inside_or_for_nameless(client, on, anna):  # noqa: F811
    for ip in ["10.0.0.5", "127.0.0.1", "169.254.169.254"]:
        Hosted(client, anna, ip=ip)
    Foreign(client, "1.1.1.1")  # ohne dauerhaften Schlüssel steht er nicht in der Liste
    time.sleep(0.2)
    assert client.knocks == [] and all(s["reachable"] is None for s in listed(client, anna))


def test_moving_forgets_the_result(client, on, anna, tmp_path):  # noqa: F811
    host = Hosted(client, anna)
    reach.store(tmp_path / "konten.db", FRIEND, 7777, True)
    assert listed(client, anna)[0]["reachable"] is True
    host.ip = EVIL
    host.announce()
    assert listed(client, anna)[0]["reachable"] is None
    reach.store(tmp_path / "konten.db", EVIL, 7777, False)
    reach.store(tmp_path / "konten.db", FRIEND, 7777, True)  # verspätetes Ergebnis der alten Adresse
    assert listed(client, anna)[0]["reachable"] is False


class Enet:
    """Antwortet wie ein ENet-Server. twist verändert die Antwort."""

    def __init__(self, twist=lambda data: data):
        self.got = []
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.bind(("127.0.0.1", 0))
        self.sock.settimeout(5)
        self.port = self.sock.getsockname()[1]
        self.twist = twist
        threading.Thread(target=self.run, daemon=True).start()

    def run(self):
        try:
            while True:
                data, peer = self.sock.recvfrom(4096)
                self.got.append(data)
                if len(data) == 52:
                    ack = struct.pack(">BBHHH", 1, 0xFF, 1, 1, 0)
                    verify = struct.pack(">BBH", 0x83, 0xFF, 1) + struct.pack(">HBB8I", 5, 1, 2, *[0] * 8) + data[44:48]
                    answer = self.twist(struct.pack(">HH", 0x8000, 0) + ack + verify)
                    if answer:
                        self.sock.sendto(answer, peer)
        except OSError:
            pass


def test_knock_and_goodbye():
    server = Enet()
    assert reach.knock("127.0.0.1", server.port) is True
    assert wait_for(lambda: len(server.got) == 2)
    assert server.got[1][:3] == struct.pack(">HB", 5 | 2 << 12, 4)  # sagt für seinen Platz gleich wieder ab


@pytest.mark.parametrize("twist", [lambda d: None, lambda d: d[:-4] + b"\0\0\0\0", lambda d: d[:20], lambda d: b"x", lambda d: b"\xff" * 60,
                                   lambda d: b""], ids=["stumm", "falsche Kennung", "abgeschnitten", "kurz", "Müll", "leer"])
def test_wrong_answers_do_not_count(twist, monkeypatch):
    monkeypatch.setattr(reach, "WAIT", 0.1)
    server = Enet(twist)
    assert reach.knock("127.0.0.1", server.port) is False
    assert len(server.got) <= reach.TRIES


def test_queue_is_bounded(tmp_path, clock, monkeypatch):
    stop = threading.Event()
    monkeypatch.setattr(reach, "knock", lambda ip, port: stop.wait(10))
    monkeypatch.setattr(reach, "store", lambda *a: None)
    r = reach.Reach(tmp_path / "konten.db")
    asked = [r.ask(PUBLIC, 2000 + i) for i in range(reach.MAX_WAITING + 50)]
    stop.set()
    assert sum(asked) == reach.MAX_WAITING and db.now() == clock.t

"""Wie im echten Betrieb (uvicorn): viele Anfragen gleichzeitig, Abhängigkeit und Endpunkt in
verschiedenen Threads. Fing den Fehler „SQLite objects created in a thread …“ ab."""
from concurrent.futures import ThreadPoolExecutor

from conftest import auth


def test_parallel_requests(client, register):
    tokens = [register(name=f"Parallel{i}")["session_token"] for i in range(4)]

    def hit(i: int) -> int:
        return client.get("/v1/me", headers=auth(tokens[i % 4])).status_code

    with ThreadPoolExecutor(max_workers=8) as pool:
        codes = list(pool.map(hit, range(64)))
    assert codes == [200] * 64

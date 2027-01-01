"""FastAPI-App des Konto-Dienstes. Start: uvicorn mongo_konten.app:create_app --factory"""
from __future__ import annotations

import logging
import os

from fastapi import FastAPI

from . import API_VERSION, accounts, api, beats, config, db, errors, hashing, hosting_api, origins, overall, progress, reach, throttle, admin_api

# Festes Testkonto für tools/konten_dev.sh (nur Testmodus mit MONGO_KONTEN_SEED=1): Benutzername tester.
TEST_ACCOUNT_NUMBER = "1000000000000001"
TEST_ACCOUNT_PASSWORD = "testtest"
TEST_ACCOUNT_NAME = "Tester"
TEST_ACCOUNT_USERNAME = "tester"


def _seed_test_account(settings: config.Settings) -> None:
    settings_pepper = config.pepper(settings.db_path)
    conn = db.connect(settings.db_path)
    try:
        made = accounts.make_secrets(TEST_ACCOUNT_PASSWORD, True)
        with db.Tx(conn):
            if accounts.by_number(conn, TEST_ACCOUNT_NUMBER) is None:
                account, _ = accounts.create(conn, TEST_ACCOUNT_NAME, TEST_ACCOUNT_PASSWORD, TEST_ACCOUNT_USERNAME,
                                             settings_pepper, made)
                conn.execute("UPDATE accounts SET number = ? WHERE id = ?", (TEST_ACCOUNT_NUMBER, account["id"]))
    finally:
        conn.close()


def _not_a_beat(record: logging.LogRecord) -> bool:
    """Gelungene Herzschläge nicht ins Zugriffslog: Bei vielen Spielern wären das Hunderte Zeilen je Sekunde, und journald
    verwirft ab einer Grenze alles, auch Fehlermeldungen. args wie in uvicorn: Anschluss, Methode, Pfad, HTTP-Version, Status."""
    args = record.args
    return not (isinstance(args, tuple) and len(args) == 5 and args[2] == "/v1/presence" and args[4] == 200)


def create_app(settings: config.Settings | None = None) -> FastAPI:
    settings = settings or config.load()
    db.migrate(settings.db_path)
    if settings.test_mode and os.environ.get("MONGO_KONTEN_SEED") == "1":
        _seed_test_account(settings)
    app = FastAPI(title="Mongo Party Konto-Dienst", version=API_VERSION, docs_url=None, redoc_url=None, openapi_url=None)
    app.state.settings = settings
    app.state.pepper = config.pepper(settings.db_path)
    app.state.password_queue = hashing.Queue()
    app.state.beats = beats.Beats(settings.db_path)
    app.state.reach = reach.Reach(settings.db_path, local=settings.test_mode)
    app.state.throttle = throttle.Throttle()
    app.state.rules = progress.Rules(settings.assets_dir)
    conn = db.connect(settings.db_path)
    try:
        origins.backfill(conn, app.state.rules)
        with db.Tx(conn):
            overall.rebuild(conn)
    finally:
        conn.close()
    errors.install(app)
    access = logging.getLogger("uvicorn.access")
    if _not_a_beat not in access.filters:
        access.addFilter(_not_a_beat)
    app.include_router(api.beat_router)
    app.include_router(api.router)
    app.include_router(hosting_api.router)
    app.include_router(admin_api.router)

    @app.get(f"/{API_VERSION}/health")
    def health() -> dict:
        return {"ok": True, "api": API_VERSION, "test_mode": settings.test_mode}

    return app

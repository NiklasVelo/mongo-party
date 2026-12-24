"""FastAPI-App des Konto-Dienstes. Start: uvicorn mongo_konten.app:create_app --factory"""
from __future__ import annotations

import os

from fastapi import FastAPI

from . import API_VERSION, accounts, api, config, db, errors, hashing, origins, progress, admin_api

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


def create_app(settings: config.Settings | None = None) -> FastAPI:
    settings = settings or config.load()
    db.migrate(settings.db_path)
    if settings.test_mode and os.environ.get("MONGO_KONTEN_SEED") == "1":
        _seed_test_account(settings)
    app = FastAPI(title="Mongo Party Konto-Dienst", version=API_VERSION, docs_url=None, redoc_url=None, openapi_url=None)
    app.state.settings = settings
    app.state.pepper = config.pepper(settings.db_path)
    app.state.password_queue = hashing.Queue()
    app.state.rules = progress.Rules(settings.assets_dir)
    conn = db.connect(settings.db_path)
    try:
        origins.backfill(conn, app.state.rules)
    finally:
        conn.close()
    errors.install(app)
    app.include_router(api.router)
    app.include_router(admin_api.router)

    @app.get(f"/{API_VERSION}/health")
    def health() -> dict:
        return {"ok": True, "api": API_VERSION, "test_mode": settings.test_mode}

    return app

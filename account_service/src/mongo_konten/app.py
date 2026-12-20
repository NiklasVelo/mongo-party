"""FastAPI-App des Konto-Dienstes. Start: uvicorn mongo_konten.app:create_app --factory"""
from __future__ import annotations

from fastapi import FastAPI

from . import API_VERSION, config


def create_app(settings: config.Settings | None = None) -> FastAPI:
    settings = settings or config.load()
    app = FastAPI(title="Mongo Party Konto-Dienst", version=API_VERSION, docs_url=None, redoc_url=None)
    app.state.settings = settings

    @app.get(f"/{API_VERSION}/health")
    def health() -> dict:
        return {"ok": True, "api": API_VERSION, "test_mode": settings.test_mode}

    return app

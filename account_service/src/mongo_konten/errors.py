"""Einheitliche Fehler: {"error": "<Art, danach richtet sich das Spiel>", "message": "<deutscher Text>",
"message_code": "<fester Code des Textes>", "message_args": [Zahlen darin]}. Die letzten beiden nutzt das Spiel zum
Übersetzen (messages.py); ältere Spiele lesen nur die ersten beiden."""
from __future__ import annotations

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from .messages import Message, text


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: Message, headers: dict | None = None):
        self.status, self.code, self.message, self.headers = status, code, message, headers or {}


def _body(code: str, message: Message) -> dict:
    return {"error": code, "message": message, "message_code": message.code, "message_args": list(message.args)}


def install(app: FastAPI) -> None:
    @app.exception_handler(ApiError)
    async def _api_error(_: Request, exc: ApiError) -> JSONResponse:
        return JSONResponse(_body(exc.code, exc.message), status_code=exc.status, headers=exc.headers)

    @app.exception_handler(RequestValidationError)
    async def _invalid(_: Request, __: RequestValidationError) -> JSONResponse:
        return JSONResponse(_body("invalid", text("invalid")), status_code=422)

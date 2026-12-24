#!/usr/bin/env python3
"""Haben Spiel und Konto-Dienst dieselben Meldungen? (core/account/account_messages.gd und
account_service/src/mongo_konten/messages.py, docs/sprachen.md)"""
import ast, pathlib, re, sys, unittest

sys.dont_write_bytecode = True
import sprachen_lib as lib

SERVICE = lib.ROOT / "account_service/src/mongo_konten"
NOT_FOR_PLAYERS = {"not_found", "no_account", "no_username"} # nur im Admin-Portal


def service_texts():
    for node in ast.parse((SERVICE / "messages.py").read_text(encoding="utf-8")).body:
        if isinstance(node, ast.Assign) and node.targets[0].id == "TEXTS":
            return ast.literal_eval(node.value)


def game_texts():
    tokens = lib.tokenize((lib.ROOT / "core/account/account_messages.gd").read_text(encoding="utf-8"))
    return {t.value: tokens[i + 2].value for i, t in enumerate(tokens[:-2])
            if t.kind == "string" and tokens[i + 1].value == ":" and tokens[i + 2].kind == "string"}


class Texts(unittest.TestCase):
    def test_same_codes_and_texts(self):
        service = {k: v for k, v in service_texts().items() if k not in NOT_FOR_PLAYERS}
        self.assertGreater(len(service), 40)
        self.assertEqual(service, game_texts())

    def test_only_whole_numbers(self):
        for code, text in service_texts().items():
            self.assertEqual(set(lib.placeholders(text)) - {"%d"}, set(), code)

    def test_every_error_has_a_code(self):
        used = set()
        for path in SERVICE.glob("*.py"):
            source = path.read_text(encoding="utf-8")
            used |= set(re.findall(r'\btext\("(\w+)"', source))
            for raw in re.findall(r'ApiError\(\d+, "\w+", (.)', source):
                self.assertNotIn(raw, "\"'f", f"{path.name}: Text ohne Code, siehe messages.py")
        self.assertEqual(used, set(service_texts()))


if __name__ == "__main__":
    unittest.main()

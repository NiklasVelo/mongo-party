#!/usr/bin/env python3
"""Prüft tools/fragen_pruefen.py an kleinen Fragendateien: Was muss rot sein, was ist nur ein Hinweis?"""
import copy, json, pathlib, subprocess, sys, tempfile, unittest

TOOL = pathlib.Path(__file__).resolve().parent / "fragen_pruefen.py"
GERMAN = {"questions": [
    {"id": "a", "type": "choice", "category": "Natur", "difficulty": 1, "question": "Was ist rot?", "correct": "Mohn", "wrong": ["Gras", "Schnee", "Kohle"]},
    {"id": "b", "type": "estimate", "category": "Natur", "difficulty": 2, "question": "Wie hoch?", "answer": 5, "min": 1, "max": 9, "unit": "Meter"}]}
ENGLISH = {"texts": {"Natur": "Nature", "Meter": "meters"}, "entries": {
    "a": {"de": "Was ist rot?", "question": "What is red?", "correct": "Poppy", "wrong": ["Grass", "Snow", "Coal"]},
    "b": {"de": "Wie hoch?", "question": "How high?"}}}


class QuestionTool(unittest.TestCase):
    def check(self, change=None, german=None):
        english = copy.deepcopy(ENGLISH)
        if change:
            change(english)
        with tempfile.TemporaryDirectory() as folder:
            for file, data in (("assets/fragen/wissensabfrage.json", german or GERMAN), ("locale/en/content/wissensabfrage.json", english),
                               ("locale/en/language.json", {"id": "en", "name": "English"})):
                path = pathlib.Path(folder, file)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(json.dumps(data), encoding="utf-8")
            done = subprocess.run([sys.executable, TOOL, pathlib.Path(folder, "assets/fragen/wissensabfrage.json")], capture_output=True, text=True)
        self.assertEqual(done.stderr, "")
        return done.returncode, done.stdout

    def test_good(self):
        code, out = self.check()
        self.assertEqual(code, 0, out)
        self.assertIn("en: 2 von 2 übersetzt, 0 Fehler", out)
        self.assertNotIn("Hinweis", out)

    def test_errors(self):
        for change, message in (
                (lambda d: d["entries"].update(c=d["entries"]["b"]), "gibt es im Deutschen nicht"),
                (lambda d: d["entries"]["a"]["wrong"].pop(), "drei Antworten"),
                (lambda d: d["entries"]["a"].update(correct="snow"), "doppelt"),
                (lambda d: d["entries"]["a"].update(correct=""), "nur zum Teil"),
                (lambda d: d["entries"]["a"].update(correct="x" * 61), "höchstens 60"),
                (lambda d: d["entries"]["b"].update(question="x" * 151), "höchstens 150"),
                (lambda d: d["entries"]["b"].update(correct="5"), "genau die Felder"),
                (lambda d: d["entries"]["a"].update(correct="3,5 apples"), "Dezimalzeichen"),
                (lambda d: d["texts"].update(Natur=" Nature"), "Leerzeichen")):
            code, out = self.check(change)
            self.assertEqual(code, 1, message)
            self.assertIn(message, out)
        self.assertEqual(self.check(lambda d: d["entries"]["a"].update(correct="1,000 apples"))[0], 0)

    def test_notes(self):
        for change, message in (
                (lambda d: d["entries"].pop("a"), "nicht übersetzt: a"),
                (lambda d: d["entries"]["b"].update(question=""), "nicht übersetzt: b"),
                (lambda d: d["texts"].pop("Meter"), "nicht übersetzt: Meter"),
                (lambda d: d["entries"]["a"].update(de="Was war rot?"), "geändert, Übersetzung nachsehen: a")):
            code, out = self.check(change)
            self.assertEqual(code, 0, out)
            self.assertIn(message, out)

    def test_german(self):
        german = copy.deepcopy(GERMAN)
        german["questions"][0]["wrong"] = ["Gras"]
        code, out = self.check(german=german)
        self.assertEqual(code, 1)
        self.assertIn("genau 3 Texte", out)


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Test für tools/sprachen_sammeln.py und tools/sprachen_pruefen.py (docs/sprachen.md)."""
import json, pathlib, subprocess, sys, tempfile, unittest

sys.dont_write_bytecode = True
TOOLS = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(TOOLS))
import sprachen_lib as lib

SCRIPT = '''class_name Beispiel
extends Control
## Kommentar mit "Nicht sammeln eins"
const Helfer := preload("res://ui/helfer.gd")
const NAMES := { # loc
	"key": "Aus der Tabelle",
	"zwei": "Zweite Zeile",
}
const INTERN := ["Interner Name"] # noloc
const OFFEN := ["Vielleicht Text"]

func _ready() -> void:
	var label := Label.new()
	label.text = "Fester Text"
	label.text = "Noch %d übrig" % get_node("Nicht sammeln zwei").get_child_count()
	label.text = "Wahr oder" if data["Nicht sammeln drei"] else \\
			"falsch hier"
	box.add_child(_section("Durch zwei Funktionen"))
	box.add_child(Helfer.title("Aus anderer Datei", 3))
	print("Nicht sammeln vier")
	NetworkManager.log_info("Nicht sammeln fünf %s" % "Nicht sammeln sechs")
	_note("Kein sichtbarer Aufruf")
	button.pressed.connect(func() -> void:
		label.tooltip_text = "In der Funktion"
		value = "Danach Unsicheres")
	label.text = tr("Mit tr %s") % tr("Schloss", "Tür")
	label.text = Loc.n("%d Punkt", "%d Punkte", 3) % 3
	Loc.msg_n("%d Leben", "%d Leben übrig", 2, [2], "Spiel")
	label.text = "%d ms" % 3

func _section(text: String) -> Label:
	return _make(text, 5)

func _make(content: String, size: int) -> Label:
	var label := Label.new()
	label.text = content
	return label

func _note(what: String) -> void:
	names.append(what)
'''
HELPER = 'static func title(content: String, size: int) -> Label:\n\tlabel.text = content\n'
SCENE = '''[node name="A" type="Label"]
text = "Aus der Szene
zweite Zeile mit \\"Zitat\\""

[node name="B" type="Label"]
auto_translate_mode = 2
text = "Nicht sammeln sieben"
'''
INFO = '[resource]\nid = "tor"\ntitle = "Torwand"\ndescription = "Schieß!"\nteam_names = PackedStringArray("Rote", "Blaue")\n'
FILES = {
    "ui/beispiel.gd": SCRIPT, "ui/helfer.gd": HELPER, "ui/a.tscn": SCENE, "minigames/tor/info.tres": INFO,
    "assets/kosmetik/hut.json": '{"name": "Hut", "description": "Ein Hut.", "slot": "hair"}',
    "assets/emotes/winken.json": '{"name": "Winken", "description": "Hallo sagen", "text": "Moin!"}',
    "export_presets.cfg": 'include_filter="assets/x.json, locale/*.json, locale/*.bin"\n',
    "locale/de/language.json": '{"id": "de", "name": "Deutsch", "finished": true}',
    "locale/en/language.json": '{"id": "en", "name": "English", "finished": false}',
}


class Tools(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = pathlib.Path(folder.name)
        for name, content in FILES.items():
            self.write(name, content)

    def write(self, name, content):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content if isinstance(content, str) else json.dumps(content, ensure_ascii=False), encoding="utf-8")

    def read(self, name):
        return json.loads((self.root / name).read_text(encoding="utf-8"))

    def run_tool(self, tool, *args):
        done = subprocess.run([sys.executable, "-B", TOOLS / tool, "--ordner", self.root, *args], capture_output=True, text=True)
        self.assertNotIn("Traceback", done.stderr)
        return done.returncode, done.stdout + done.stderr

    def check(self, content, *args):
        self.write("locale/en/x.json", content)
        return self.run_tool("sprachen_pruefen.py", *args)

    def test_collects_what_players_see(self):
        project = lib.Project(self.root)
        sure = {t.key for t in project.sure()}
        self.assertEqual(sure, {
            "Aus der Tabelle", "Zweite Zeile", "Fester Text", "Noch %d übrig", "Wahr oder", "falsch hier",
            "Durch zwei Funktionen", "Aus anderer Datei", "In der Funktion", "Mit tr %s", "Schloss", "%d Punkt", "%d Leben",
            'Aus der Szene\nzweite Zeile mit "Zitat"', "Torwand", "Schieß!", "Rote", "Blaue", "Hut", "Ein Hut.",
            "Winken", "Hallo sagen", "Moin!"})
        self.assertEqual({t.key for t in project.unsure()}, {"Vielleicht Text", "Kein sichtbarer Aufruf", "Danach Unsicheres"})
        self.assertIn(lib.Text("Schloss", "Tür", None), project.sure())
        self.assertIn(lib.Text("%d Leben", "Spiel", "%d Leben übrig"), project.sure())

    def test_adds_missing_and_keeps_existing(self):
        self.write("locale/en/alt.json", {"Hut": "Hat", "Schloss": "castle", "Weg": "gone"})
        code, out = self.run_tool("sprachen_sammeln.py", "en", "--schreiben")
        self.assertEqual(code, 0, out)
        old = self.read("locale/en/alt.json")
        self.assertEqual(old, {"Hut": "Hat", "Schloss": {"text": "castle", "contexts": {"Tür": ""}}, "Weg": "gone"})
        area = self.read("locale/en/runde.json")
        self.assertEqual(area["%d Punkt"], {"plural": "%d Punkte", "forms": ["", ""]})
        self.assertEqual(area["%d Leben"], {"contexts": {"Spiel": {"plural": "%d Leben übrig", "forms": ["", ""]}}})
        self.assertEqual(self.read("locale/en/kosmetik.json"), {"Ein Hut.": ""})
        before = {p: p.read_text(encoding="utf-8") for p in (self.root / "locale/en").iterdir()}
        code, out = self.run_tool("sprachen_sammeln.py", "en", "--schreiben")
        self.assertIn("0 Texte fehlen", out)
        self.assertEqual(before, {p: p.read_text(encoding="utf-8") for p in (self.root / "locale/en").iterdir()})
        code, out = self.run_tool("sprachen_pruefen.py")
        self.assertEqual(code, 0, out)
        self.assertIn("verwaist: alt.json: 'Weg'", out)
        self.assertNotIn("verwaist: alt.json: 'Hut'", out)

    def test_new_language(self):
        code, out = self.run_tool("sprachen_sammeln.py", "--neu", "fr", "Français")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.read("locale/fr/language.json")["name"], "Français")
        self.assertEqual(self.run_tool("sprachen_pruefen.py")[0], 0)
        self.assertNotEqual(self.run_tool("sprachen_sammeln.py", "--neu", "fr", "Français")[0], 0)
        self.assertNotEqual(self.run_tool("sprachen_sammeln.py", "--neu", "../x", "X")[0], 0)

    def test_missing_is_only_a_note(self):
        code, out = self.check({"Hut": "Hat", "Winken": ""}, "--fehlend")
        self.assertEqual(code, 0, out)
        self.assertIn("1 von 23 Texten übersetzt, 22 fehlen", out)
        self.assertIn("fehlt in emotes: 'Winken'", out)

    def test_errors(self):
        for content, message in (
                ('{"Hut": "Hat",}', "x.json"), ('{"Hut": "Hat", "Hut": "Cap"}', "doppelt"), ('["Hut"]', "beginnen"),
                ({"Noch %d übrig": "left"}, "Platzhalter"), ({"Noch %d übrig": "%s left"}, "Platzhalter"),
                ({"Hut": "Hat {name}"}, "Platzhalter"), ({"Hut": 5}, "Format"), ({"Hut": {"txt": "Hat"}}, "Format"),
                ({"%d Punkt": {"plural": "%d Punkte", "forms": ["%d point"]}}, "2 Mehrzahlformen"),
                ({"%d Punkt": {"plural": "%d Punkte", "forms": ["%d point", ""]}}, "Mehrzahlform fehlt"),
                ({"%d Punkt": {"text": "a", "plural": "%d Punkte", "forms": ["%d point", "%d points"]}}, "Format")):
            code, out = self.check(content)
            self.assertEqual(code, 1, (content, out))
            self.assertIn(message, out)
        self.write("locale/en/y.json", {"Hut": "Cap"})
        self.assertIn("anders übersetzt", self.check({"Hut": "Hat"})[1])

    def test_finished_sentences_from_the_server(self):
        self.write("minigames/tor/tor.gd", '''extends Minigame
func _end() -> void:
	var text := "Alle sind raus!" if done else Loc.msg("Sauber gelöst!")
	rpc_clients(&"_rpc_over", text)
	rpc_clients(&"_rpc_note", "Direkt gesendet")
	rpc_clients(&"_rpc_kind", "kopfschuss", { "key wort": 1 })
	_finish(1, "Über einen Parameter")
	_finish(2, Loc.msg("Auch sauber %s", [names]))
	var data := { "title": "Im Wörterbuch" }
	rpc_clients(&"_rpc_data", data)
	rpc_clients(&"_rpc_word", "Geheimes Wort") # noloc
	NetworkManager.log_info("Nur im Log")
	var other := "Nie verschickt"
func _finish(id: int, text: Variant) -> void:
	rpc_clients(&"_rpc_result", id, text)
''')
        found = [t for _, t in lib.Project(self.root).finished_sentences()]
        self.assertEqual(sorted(found), ["Alle sind raus!", "Direkt gesendet", "Im Wörterbuch", "Über einen Parameter"])
        self.write("locale/en/x.json", {})
        code, out = self.run_tool("sprachen_pruefen.py")
        self.assertEqual(code, 1)
        self.assertIn("tor.gd:5: „Direkt gesendet“ geht fertig an die Clients", out)

    def test_minigames(self):
        for name in ("eins", "zwei"):
            self.write(f"minigames/{name}/{name}.gd", f'''extends Minigame
func _over() -> void:
	_label.text = "Zeit ist um"
	_board.title = "Punkte von {name}"
	_start("Unklarer Satz {name}")
func _problem() -> String: # noloc
	return "Nur für das Log"
func _next() -> void:
	_start("Wieder ein Satz")
''')
        project = lib.Project(self.root)
        areas = {t.key: a for t, a in project.sure().items()}
        self.assertEqual((areas["Zeit ist um"], areas["Punkte von eins"]), ("minispiel_gemeinsam", "minispiel_eins"))
        unsure = {t.key for t in project.unsure()}
        self.assertIn("Wieder ein Satz", unsure)
        self.assertIn("Unklarer Satz zwei", unsure)
        self.assertNotIn("Nur für das Log", unsure)

    def content(self, game, data, *args):
        self.write(f"locale/en/content/{game}.json", data)
        return self.run_tool("sprachen_pruefen.py", *args)

    def test_shared_content(self):
        words = [a + b for a in "abcdefghij" for b in ("ro", "ti", "ma", "le", "su", "no", "ke", "pa", "wi", "da")]
        code, out = self.content("kritzel_raten", {"words": words})
        self.assertEqual(code, 0, out)
        self.assertIn("words 100", out)
        self.assertEqual(self.content("kritzel_raten", {"words": []})[0], 0) # leere Vorlage
        for change, message in ((words[:5], "mindestens 100"), (words + [""], "leerer Eintrag"), (words + ["Aro"], "doppelt"),
                                (words + ["aro"], "doppelt"), (words + ["ice cream "], "Leerzeichen"), (words + ["café"], "nicht tippbar"),
                                (words + ["猫猫"], "fehlen in den Schriften"), (words + [7], "kein Text"), (words + ["x" * 30], "höchstens 18"), ("aro", "Liste")):
            code, out = self.content("kritzel_raten", {"words": change})
            self.assertEqual(code, 1, (change, out))
            self.assertIn(message, out)
        self.assertEqual(self.content("kritzel_raten", {"words": words + ["café"], "letters": "é"})[0], 0)
        self.assertIn("„wörter“ kennt das Spiel nicht", self.content("kritzel_raten", {"words": words, "wörter": []})[1])
        (self.root / "locale/en/content/kritzel_raten.json").unlink()
        prompts = [f"The worst name for pet {n}: ___" for n in range(50)]
        pointen = {"prompts": prompts, "fallbacks": list("abcde"), "bot_answers": list("abcdefgh")}
        self.assertEqual(self.content("pointen_battle", pointen)[0], 0)
        self.assertIn("eine Lücke", self.content("pointen_battle", {**pointen, "prompts": prompts + ["Nothing to fill in"]})[1])
        (self.root / "locale/en/content/pointen_battle.json").unlink()
        files = [{"name": f"file_{n}.txt", "truth": f"Truth {n}", "art": "sock", "bluffs": [f"Bluff {n} {k}" for k in range(5)]} for n in range(40)]
        spares = [f"Spare {n}" for n in range(12)]
        self.assertEqual(self.content("dateinamen_raten", {"files": files, "spares": spares})[0], 0)
        for change, message in ((files[:9], "mindestens 40"), (files + files[:1], "doppelt"), (files + [{**files[0], "name": "x.txt", "bluffs": []}], "mindestens 5"),
                                (files + [{"name": "x.txt"}], "genau die Felder"), (files + ["x.txt"], "genau die Felder"),
                                (files + [{**files[0], "name": "x.txt", "truth": "x" * 61}], "höchstens 60")):
            code, out = self.content("dateinamen_raten", {"files": change, "spares": spares})
            self.assertEqual(code, 1, (message, out))
            self.assertIn(message, out)
        (self.root / "locale/en/content/dateinamen_raten.json").unlink()
        levels = {str(n): [f"{'abcdef'[n - 1]}{a}{b}" for a in "abcdef" for b in "vwxyz"] for n in range(1, 7)}
        self.assertEqual(self.content("spelling_bee", {"words": levels})[0], 0)
        self.assertIn("Stufe 6“ hat 0", self.content("spelling_bee", {"words": {**levels, "6": []}})[1])
        self.assertIn("doppelt", self.content("spelling_bee", {"words": {**levels, "6": levels["6"] + ["aav"]}})[1])
        self.write("locale/en/content/tor.json", {})
        self.assertIn("gehört zu keinem Sprachspiel", self.run_tool("sprachen_pruefen.py")[1])

    def test_own_content(self):
        self.write("assets/fragen/wissensabfrage.json", {"questions": [
            {"id": "a", "type": "choice", "category": "Natur", "difficulty": 1, "question": "Was ist rot?", "correct": "Mohn", "wrong": ["Gras", "Schnee", "Kohle"]},
            {"id": "b", "type": "estimate", "category": "Natur", "difficulty": 1, "question": "Wie hoch?", "answer": 5, "min": 1, "max": 9, "unit": "m"}]})
        self.write("minigames/mongo_date/dates.gd", '''extends RefCounted
const DATES: Array = [ # Kommentar mit "Text"
	{ "id": "x", "name": "Toasti", "title": "ein Toaster", "color": "#ffb35c", "greeting": "Hallo! "
			+ "Ich bin warm.", "questions": [{ "q": "Noch %d Mal?", "a": [["Ja.", 3, "Schön!"], ["Nein.", 0, "Oh."]] }],
		"last": { "q": "Tschüss?", "a": [["Ja.", 3, "Ach."]] }, "farewell": ["Na ja.", "Gut.", "Toll!"],
		"figure": { "parts": [["box", "#b8c2d0", [0.5, -1.6]]], "glow": true } },
]
static func count() -> int:
	return DATES.size()
''')
        self.assertIn("13 Einträge fehlen", self.run_tool("sprachen_inhalte.py", "en", "mongo_date")[1])
        self.assertFalse((self.root / "locale/en/content").exists())
        for game in ("mongo_date", "wissensabfrage"):
            self.run_tool("sprachen_inhalte.py", "en", game, "--schreiben")
        code, out = self.run_tool("sprachen_pruefen.py")
        self.assertEqual(code, 0, out)
        self.assertIn("mongo_date.json: 0 von 13 übersetzt", out)
        self.assertIn("wissensabfrage.json: 0 von 4 übersetzt", out)
        dates = self.read("locale/en/content/mongo_date.json")
        self.assertIn("Hallo! Ich bin warm.", dates["texts"])
        self.assertNotIn("box", dates["texts"])
        quiz = self.read("locale/en/content/wissensabfrage.json")
        self.assertEqual(quiz["entries"]["b"], {"de": "Wie hoch?", "question": ""})
        # Übersetztes bleibt beim Ergänzen stehen
        dates["texts"]["Ja."] = "Yes."
        self.write("locale/en/content/mongo_date.json", dates)
        self.run_tool("sprachen_inhalte.py", "en", "mongo_date", "--schreiben")
        self.assertEqual(self.read("locale/en/content/mongo_date.json"), dates)
        good = {"de": "Was ist rot?", "question": "What is red?", "correct": "Poppy", "wrong": ["Grass", "Snow", "Coal"]}
        for entry, message in (({"wrong": ["Grass", "Snow"]}, "drei Antworten"), ({"wrong": ["Grass", "poppy", "Coal"]}, "Antwort doppelt"),
                               ({"correct": ""}, "nur zum Teil"), ({"question": "赤?"}, "Schriften"), ({"extra": 1}, "genau die Felder")):
            quiz["entries"]["a"] = {**good, **entry}
            code, out = self.content("wissensabfrage", quiz)
            self.assertEqual(code, 1, out)
            self.assertIn(message, out)
        quiz["entries"]["a"] = {**good, "de": "Was war rot?"}
        code, out = self.content("wissensabfrage", quiz)
        self.assertEqual(code, 0, out)
        self.assertIn("1 von 4 übersetzt, 1 verwaist", out)
        for text, message in (("Again?", "Platzhalter"), ("%d " + "x" * 200, "höchstens 150")):
            code, out = self.content("mongo_date", {"texts": {"Noch %d Mal?": text}})
            self.assertEqual(code, 1, out)
            self.assertIn(message, out)

    def test_head_and_export(self):
        self.check({})
        for change, message in (({"id": "fr"}, "Ordner"), ({"name": ""}, "name"), ({"finished": "ja"}, "finished"),
                                ({"content": []}, "kennt das Spiel nicht"), ({"plural_rules": "x"}, "Mehrzahlregel"),
                                ({"decimal": ";"}, "decimal"), ({"fertig": True}, "kennt das Spiel nicht")):
            self.write("locale/en/language.json", {"id": "en", "name": "English", **change})
            code, out = self.run_tool("sprachen_pruefen.py")
            self.assertEqual(code, 1, change)
            self.assertIn(message, out)
        self.write("locale/en/language.json", FILES["locale/en/language.json"])
        self.write("export_presets.cfg", 'include_filter="assets/x.json"\n')
        self.assertIn("include_filter", self.run_tool("sprachen_pruefen.py")[1])
        self.write("export_presets.cfg", 'include_filter="locale/*.json"\n')
        self.assertIn("locale/*.bin", self.run_tool("sprachen_pruefen.py")[1])


if __name__ == "__main__":
    unittest.main()

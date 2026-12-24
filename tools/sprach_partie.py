#!/usr/bin/env python3
"""Wertet eine Partie mit allen Sprachspielen aus (tools/sprach_partie_lauf.sh, tools/sprach_partie_netz_test.gd).

Aufruf: tools/sprach_partie.py ORDNER SERVERSPRACHE MINISPIELE BOTS     (Listen mit Komma; die Bots sind abwechselnd de und en)
ORDNER: server.log, je Bot NAME.log und NAME.texte. Endet mit 1, wenn etwas nicht stimmt.
"""
import json
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
import sprachen_lib as lib  # noqa: E402

# Häufige deutsche Wörter, die es im Englischen nicht gibt („die“, „hat“, „den“, „war“, „in“ also nicht)
GERMAN = set("""der das dem des und oder aber nicht kein keine ist sind bist wird werden wurde haben hast ich du er sie wir ihr
ein eine einen einem einer für mit von vom zum zur auf aus bei nach noch nur schon wenn wer wie wo dein deine mein euch dich dir sich
alle alles jeder jede runde runden punkt punkte spieler platz partie minispiel sekunden zeit wort wörter frage antwort richtig falsch
gewinnt gewinnen gewonnen raus weiter fertig bereit warten wartet zurück ergebnis zwischenstand endstand siegerehrung gleichstand
zeichnet rät tippt tippen anschläge herzen stimme stimmen leertaste maus linksklick rechtsklick springen laufen""".split())
WORDS = re.compile(r"[^\W\d_]+")


def normal(text):
    """Text in einer Zeile, ohne den Umbruch der Anzeige."""
    return re.sub(r"\s+", " ", text).strip()


def german_reason(text, names, pairs):
    """Warum ein Text des englischen Spielers deutsch ist, "" = ist er nicht."""
    text = normal(text)
    if len(text) < 2 or text == "Deutsch": # eine Taste oder ein Buchstabe; der Name der Sprache heißt überall so
        return ""
    if text in pairs:
        return "deutscher Schlüssel"
    for name in names:
        text = re.sub(r"\b%s\b" % re.escape(name), " ", text)
    if re.search("[äöüÄÖÜß„]", text):
        return "deutsches Zeichen"
    found = [w for w in WORDS.findall(text.lower()) if w in GERMAN]
    return "deutsches Wort „%s“" % found[0] if found else ""


def ui_pairs(language):
    """Deutscher Text -> Übersetzung für alle festen Texte, bei denen beide verschieden sind."""
    pairs, english = {}, set()
    for file in (lib.ROOT / "locale" / language).glob("*.json"):
        for key, value in json.loads(file.read_text(encoding="utf-8")).items():
            values = [value] if isinstance(value, str) else \
                ([value["text"]] if "text" in value else []) + value.get("forms", []) + \
                [v for v in value.get("contexts", {}).values() if isinstance(v, str)] if isinstance(value, dict) else []
            english.update(normal(v) for v in values)
            pairs[normal(key)] = values
    return {k: v for k, v in pairs.items() if k not in english and "%" not in k}


def content(minigame, language="en"):
    return json.loads((lib.ROOT / "locale" / language / "content" / (minigame + ".json")).read_text(encoding="utf-8"))


class Party:
    def __init__(self, folder, server_language, bots):
        self.folder, self.server_language, self.bots = Path(folder), server_language, bots
        self.language = {bot: ("de", "en")[i % 2] for i, bot in enumerate(bots)}
        self.server = (self.folder / "server.log").read_text(encoding="utf-8")
        self.log = {b: (self.folder / (b + ".log")).read_text(encoding="utf-8") for b in bots}
        self.rows = {b: [json.loads(line) for line in (self.folder / (b + ".texte")).read_text(encoding="utf-8").splitlines()] for b in bots}
        self.failed = 0

    def check(self, ok, what, details=()):
        print(("ok      " if ok else "FEHLER  ") + what)
        if not ok:
            self.failed += 1
            for line in list(details)[:15]:
                print("          ", line)

    def shown(self, bot, minigame):
        return [normal(text) for phase, game, text in self.rows[bot] if game == minigame and phase in ("PLAYING", "ROUND_RESULTS")]

    # --- Gemeinsamer Inhalt: überall die Serversprache ---------------------------------------------

    def shared(self, minigame, used, known, everywhere=True):
        """used: was der Server gestellt hat; muss aus der Liste stammen und bei jedem zu sehen gewesen sein."""
        foreign = [u for u in used if u not in known]
        self.check(used and not foreign, "%s: %d Aufgaben, alle in der Serversprache (%s)" % (minigame, len(used), self.server_language), foreign)
        for bot in self.bots if everywhere else ():
            shown = "\n".join(self.shown(bot, minigame)).lower()
            missing = [u for u in used if normal(u).lower() not in shown]
            self.check(not missing, "%s: %s (%s) sieht dieselben" % (minigame, bot, self.language[bot]), missing)

    def fast_typers(self):
        self.shared("fast_typers", re.findall("Fast Typers: „(.*)“", self.server), self.known("fast_typers", "texts"))

    def kritzel_raten(self):
        self.shared("kritzel_raten", re.findall("Kritzel-Raten: .* zeichnet „(.*)“", self.server), self.known("kritzel_raten", "words"))

    def spelling_bee(self):
        used = re.findall("Spelling Bee: .* soll „(.*?)“ tippen", self.server)
        if self.server_language == "de":
            known = (lib.ROOT / "assets/woerter/spelling_bee.txt").read_text(encoding="utf-8").splitlines()
        else:
            known = sum(content("spelling_bee", self.server_language)["words"].values(), [])
        self.shared("spelling_bee", used, known, False)
        for bot in self.bots: # gezeigt wird das Wort nur, wenn es jemand richtig tippt oder die Lösung kommt
            shown = set(self.shown(bot, "spelling_bee"))
            hits = [w for w in used if any(w in t for t in shown)]
            self.check(len(hits) * 2 >= len(used), "spelling_bee: %s (%s) sieht %d der %d Wörter" % (bot, self.language[bot], len(hits), len(used)))

    def pointen_battle(self):
        seen = {b: re.findall(r"Pointen-Battle: Anzeige (.*?): (.*)", self.log[b]) for b in self.bots}
        first = seen[self.bots[0]]
        known = [normal(p.replace("___", "…")) for p in self.known("pointen_battle", "prompts")]
        self.check(first and all(normal(p) in known for _, p in first),
                   "pointen_battle: %d Lückentexte, alle in der Serversprache (%s)" % (len(first), self.server_language), first)
        self.check(all(s == first for s in seen.values()), "pointen_battle: alle lesen dieselben")

    def known(self, minigame, field):
        if self.server_language != "de":
            return content(minigame, self.server_language)[field]
        if minigame == "pointen_battle":
            return re.findall(r'^\t"(.*___.*)",?$', (lib.ROOT / "minigames/pointen_battle/rules.gd").read_text(encoding="utf-8"), re.M)
        return [line.strip() for line in (lib.ROOT / "assets/woerter" / (minigame + ".txt")).read_text(encoding="utf-8").splitlines()]

    # --- Eigener Inhalt: jeder liest seine Sprache -------------------------------------------------

    def own(self, minigame, pairs):
        """pairs: [(deutsch, übersetzt)]. Jeder hat Texte seiner Sprache gesehen und keinen der anderen. Liefert je Bot die Nummern."""
        german, english = {normal(g): i for i, (g, _) in enumerate(pairs)}, {normal(e): i for i, (_, e) in enumerate(pairs)}
        result = {}
        for bot in self.bots:
            mine, other = (german, english) if self.language[bot] == "de" else (english, german)
            shown = self.shown(bot, minigame)
            result[bot] = {mine[t] for t in shown if t in mine}
            wrong = [t for t in shown if t in other and t not in mine]
            self.check(result[bot] and not wrong, "%s: %s liest %d Texte auf %s, keinen in der anderen Sprache" % (
                minigame, bot, len(result[bot]), self.language[bot]), wrong)
        return result

    def wissensabfrage(self):
        seen = self.own("wissensabfrage", [(e["de"], e["question"]) for e in content("wissensabfrage")["entries"].values()])
        self.check(len(set(map(frozenset, seen.values()))) == 1, "wissensabfrage: alle bekommen dieselben Fragen")

    def mongo_date(self):
        self.own("mongo_date", list(content("mongo_date")["texts"].items()))

    # --- Reste -------------------------------------------------------------------------------------

    def leftovers(self):
        pairs = ui_pairs("en")
        dates = set(map(normal, content("mongo_date")["texts"].values())) # auch „Das Kapital“ von Karl Marx
        english = {normal(v) for values in pairs.values() for v in values} - set(pairs) - {"English"}
        for bot in self.bots:
            rows = self.rows[bot]
            if self.language[bot] == "en":
                # Was die Bots tippen und was der Server gemeinsam stellt, ist in der Serversprache
                lines = dict.fromkeys((p, g, line) for p, g, t in rows for line in t.splitlines()) # der Chat wächst Zeile für Zeile
                found = ["%s %s: %s  (%s)" % (p, g, normal(t), why) for p, g, t in lines if normal(t) not in dates and (why := german_reason(t, self.bots, pairs))]
                self.check(not found or self.server_language == "de", "%s (en): %d Texte gelesen, kein Deutsch" % (bot, len(rows)), found)
            else:
                found = ["%s %s: %s" % (p, g, normal(t)) for p, g, t in rows if len(normal(t)) > 3 and normal(t) in english]
                self.check(not found, "%s (de): %d Texte gelesen, keine englische Anzeige" % (bot, len(rows)), found)


def main():
    folder, server_language, minigames, bots = sys.argv[1:5]
    party = Party(folder, server_language, bots.split(","))
    party.check("Endstand:" in party.server, "Partie bis zum Endstand gespielt")
    for minigame in minigames.split(","):
        if any(game == minigame for _, game, _ in party.rows[party.bots[0]]):
            getattr(party, minigame)()
        else: # mit Abstimmung kann eines fehlen
            party.check("Abstimmung:" in party.server, minigame + ": nicht gespielt")
    party.leftovers()
    sys.exit(1 if party.failed else 0)


if __name__ == "__main__":
    main()

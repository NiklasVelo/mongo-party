"""Gemeinsames für tools/sprachen_sammeln.py und tools/sprachen_pruefen.py (docs/sprachen.md): findet die
deutschen Texte im Projekt und liest die Sprachdateien in locale/. Nur Python, kein Godot.

Ein Text gilt als sicher sichtbar („sicher“), wenn er
  - in tr(), tr_n(), Loc.t(), Loc.n(), Loc.msg() oder Loc.msg_n() steht,
  - einer Eigenschaft wie .text oder .tooltip_text zugewiesen wird,
  - an eine Funktion geht, die daraus so eine Beschriftung macht (_label("…"), PartyTheme.title("…"); das
    erkennt das Werkzeug selbst am Rumpf der Funktion),
  - in einer Anweisung mit dem Kommentar „# loc“ steht (Tabellen mit Texten; mit Kontext: „# loc: Fach“),
  - in Szenen, info.tres, Kosmetik-, Emote-, Klavier- oder Ladetipp-Dateien an der passenden Stelle steht.
Alles andere, was nach Text aussieht, ist „unsicher“ und wird nur gezählt. „# noloc“ nimmt eine Anweisung aus,
hinter „func …:“ die ganze Funktion.
"""
import collections, json, pathlib, re

ROOT = pathlib.Path(__file__).resolve().parent.parent
ORIGINAL = "de"
HEAD = "language.json"
DEFAULT_PLURAL = "nplurals=2; plural=(n != 1);"
# Eigenschaften, deren Text zu sehen ist, und Methoden, die Text anzeigen (Name: Stelle des Arguments)
PROPERTIES = {"text", "tooltip_text", "placeholder_text", "dialog_text", "ok_button_text", "cancel_button_text",
              "title", "caption", "value_text"} # die letzten drei: Rangliste, Uhr und Balken aus dem HudKit
METHODS = {"add_item": 0, "set_item_text": 1, "append_text": 0, "add_text": 0, "set_text": 0, "add_button": 0,
           "draw_string": 2, "draw_string_outline": 2, "draw_multiline_string": 2}
# Aufrufe, deren Text ausdrücklich übersetzt wird: Stelle von Text, Mehrzahl, Kontext
MARKED = {"tr": (0, None, 1), "atr": (0, None, 1), "tr_n": (0, 1, 3), "atr_n": (0, 1, 3), "Loc.t": (0, None, 1),
          "Loc.n": (0, 1, 3), "Loc.msg": (0, None, 2), "Loc.msg_n": (0, 1, 4)}
# Log und Entwicklerhinweise sieht kein Spieler
SILENT = {"print", "printerr", "prints", "print_debug", "print_rich", "push_warning", "push_error", "assert",
          "log_info", "get_node", "get_node_or_null", "has_node", "load", "preload", "get_value", "set_value",
          "has_flag", "create_from_string", "find_child", "find_children", "set_shader_parameter", "has_method", "has_meta",
          "get_meta", "set_meta", "get_datetime_string_from_system"}
# Inhalte statt Anzeigen: bekommen je Sprache eigene Dateien (Schritte 6 und 7), hier nur gezählt
CONTENT = {"minigames/mongo_date/dates.gd", "minigames/fast_typers/texts.gd", "minigames/pointen_battle/rules.gd"}
# Durchgesehen: Was hier nicht sicher sichtbar ist, sind Fehlertexte fürs Log und Knotennamen
INTERNAL = ("core/emotes/", "core/character/", "core/props/", "core/preview_videos.gd", "core/languages.gd",
            "core/cosmetics/cosmetic", "core/account/account_client.gd", "core/dev_bots.gd", "ui/party_theme.gd", "ui/face_thumbs.gd")
AREAS = {
    "einstellungen": ("ui/settings_panel", "ui/keybind_panel", "core/settings.gd", "core/keybinds.gd"),
    "lobby": ("lobby/", "ui/mode_menu", "ui/net_sync_panel", "core/remote_motion.gd"),
    "serverliste": ("ui/server_", "ui/upnp_switch", "core/server_config.gd", "core/port_forward.gd", "ui/text_prompt", "ui/pad_keyboard", "ui/moderation_panel"),
    "menue": ("ui/main_menu", "ui/account", "ui/wardrobe", "ui/shop", "ui/battle_pass", "ui/hub_bar", "ui/coin",
              "ui/unlock", "ui/cosmetic", "ui/splash", "core/account/", "core/battle_pass/", "core/cosmetics/",
              "core/unlockable.gd", "core/player_profiles.gd", "core/preview_videos.gd"),
}

# key: deutscher Text, context: "" = keiner, plural: deutsche Mehrzahl oder None
Text = collections.namedtuple("Text", "key context plural")
Found = collections.namedtuple("Found", "text area place sure composed")


def area_of(path):
    if path.startswith("minigames/"):
        name = path.split("/")[1]
        return "minispiel_" + ("gemeinsam" if name == "shared" else name)
    for area, starts in AREAS.items():
        if path.startswith(starts):
            return area
    return "runde"


def placeholders(text):
    """Wie Languages.placeholders in core/languages.gd."""
    return re.findall(r"%[-+0-9.*]*[scdoxXfv%]", text) + sorted(re.findall(r"\{[A-Za-z0-9_.]+\}", text))


def has_words(text):
    """Bleibt ohne Platzhalter ein Wort übrig?"""
    rest = re.sub(r"\[/?[a-z_]+[^\]]*\]|\{[^}]*\}|%[-+0-9.*]*[scdoxXfv%]", " ", text)
    return bool(re.search(r"[^\W\d_]{3}", rest)) and "://" not in text


def looks_like_text(text):
    """Für unsichere Fundstellen: Sätze und Namen, keine Kennungen und Pfade."""
    if not has_words(text) or re.fullmatch(r"[\w./\-:*@%#{}]*[/_.][\w./\-:*@%#{}]*", text):
        return False
    return bool(re.search(r"[äöüÄÖÜß]|[^\W\d_]{2,}[ ,.!?…]+[^\W\d_]|^[A-ZÄÖÜ][a-zäöüß]{2,}", text))


# --- GDScript ------------------------------------------------------------------------------------

Token = collections.namedtuple("Token", "kind value line depth")
TOKEN = re.compile(r'''(?P<comment>\#[^\n]*)
    |(?P<string>[&^$%]?r?(?:"""(?:[^"\\]|\\.|"(?!""))*"""|\'\'\'(?:[^'\\]|\\.|'(?!''))*\'\'\'|"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'))
    |(?P<name>[^\W\d]\w*(?:\s*\.\s*[^\W\d]\w*)*)
    |(?P<cont>\\\r?\n)|(?P<newline>\n)|(?P<open>[(\[{])|(?P<close>[)\]}])
    |(?P<number>\d[\w.]*)|(?P<op>:=|==|!=|<=|>=|[-+*/%&|]=|=|->|.)''', re.X | re.S)
ESCAPES = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "'": "'", "\\": "\\", "\n": ""}


def unescape(body):
    return re.sub(r"\\(u[0-9a-fA-F]{4}|.)", lambda m: chr(int(m[1][1:], 16)) if len(m[1]) == 5
                  else ESCAPES.get(m[1], m[1]), body, flags=re.S)


def tokenize(source):
    tokens, depth, line = [], 0, 1
    for m in TOKEN.finditer(source):
        kind, value = m.lastgroup, m.group()
        if kind == "close":
            depth -= 1
        if kind == "string":
            if value[0] in "&^$%":
                kind = "id" # StringName oder Knotenpfad, nie Text
            else:
                raw = value.startswith("r")
                body = value[1:] if raw else value
                body = body[3:-3] if body[:3] in ('"""', "'''") else body[1:-1]
                value = body if raw else unescape(body)
        elif kind == "name":
            value = re.sub(r"\s+", "", value)
        if kind != "cont" and not (kind == "op" and value.isspace()):
            tokens.append(Token(kind, value, line, depth))
        if kind == "open":
            depth += 1
        line += m.group().count("\n")
    return join_strings(tokens)


def join_strings(tokens):
    """„"a" + "b"“ ist ein Text, auch über mehrere Zeilen."""
    result = []
    for t in tokens:
        if t.kind == "string":
            parts = [i for i in range(max(0, len(result) - 8), len(result)) if result[i].kind != "newline"][-2:]
            if len(parts) == 2 and result[parts[1]].value == "+" and result[parts[0]].kind == "string":
                result[parts[0]:] = [result[parts[0]]._replace(value=result[parts[0]].value + t.value)]
                continue
        result.append(t)
    return result


class Script:
    """Eine .gd-Datei: Token, Funktionen, Anweisungen mit „# loc“ und „# noloc“."""

    def __init__(self, path, source):
        self.path = path
        self.tokens = tokenize(source)
        self.class_name = next((self.tokens[i + 1].value for i, t in enumerate(self.tokens[:-1])
                                if t.value == "class_name"), "")
        self.aliases = dict(re.findall(r'^const (\w+) := preload\("res://([^"]+\.gd)"\)', source, re.M))
        self.parents = re.findall(r'\bextends "res://([^"]+\.gd)"', source)  # auch die der inneren Klassen
        self.functions = {}  # Name -> [Parameter, erster Token, letzter Token]
        starts = [i for i, t in enumerate(self.tokens) if t.value == "func" and t.depth == 0
                  and self.tokens[i + 1].kind == "name"]
        for n, i in enumerate(starts):
            args = self.arguments(i + 2)
            names = [next((self.tokens[k].value for k in range(a, b) if self.tokens[k].kind == "name"), "") for a, b in args]
            end = starts[n + 1] if n + 1 < len(starts) else len(self.tokens)
            self.functions[self.tokens[i + 1].value] = [names, i, end]
        self.contexts = {}  # Token-Nummer -> Kontext aus „# loc: Kontext“
        self.marks = {}  # Token-Nummer -> "loc" oder "noloc"
        start = 0
        for i, t in enumerate(self.tokens + [Token("newline", "\n", 0, 0)]):
            if t.kind == "newline" and t.depth == 0:
                for c in self.tokens[start:i]:
                    m = re.match(r"#+\s*(loc|noloc)\b(?::\s*(\w+))?", c.value) if c.kind == "comment" else None
                    if m:
                        self.marks.update(dict.fromkeys(range(start, i), m[1]))
                        self.contexts.update(dict.fromkeys(range(start, i), m[2] or "") if m[1] == "loc" else {})
                start = i + 1
        # „# noloc“ hinter „func …:“ nimmt die ganze Funktion aus
        for _, first, end in self.functions.values():
            if self.marks.get(first) == "noloc":
                self.marks.update(dict.fromkeys(range(first, end), "noloc"))

    def arguments(self, i):
        """Token i ist „(“: [(Anfang, Ende)] der Argumente."""
        depth, result, begin = self.tokens[i].depth, [], i + 1
        for k in range(i + 1, len(self.tokens)):
            t = self.tokens[k]
            if t.kind == "close" and t.depth == depth:
                return result + ([(begin, k)] if any(x.kind not in ("newline", "comment") for x in self.tokens[begin:k]) else [])
            if t.value == "," and t.depth == depth + 1:
                result.append((begin, k))
                begin = k + 1
        return result

    def right_side(self, i):
        """Bereich hinter dem Zuweisungszeichen i bis zum Ende der Anweisung."""
        depth = self.tokens[i].depth
        k = i + 1
        while k < len(self.tokens):
            t = self.tokens[k]
            if t.depth < depth or (t.kind == "newline" and t.depth <= depth) or (t.value in (";", ",") and t.depth <= depth):
                break
            k += 1
        return i + 1, k

    def strings(self, a, b):
        """Texte in einem Bereich, ohne Schlüssel und Zugriffe wie d["name"] und ohne Vergleiche."""
        for k in range(a, b):
            t = self.tokens[k]
            if t.kind != "string":
                continue
            before = self.tokens[k - 1] if k else None
            after = next((x for x in self.tokens[k + 1:k + 4] if x.kind != "newline"), None)
            if after and after.value == ":" and after.depth > 0:
                continue
            if before and before.value == "[" and k > 1 and self.tokens[k - 2].kind in ("name", "close"):
                continue
            if before and before.value == "(" and k > 1 and self.tokens[k - 2].value.split(".")[-1] in ("get", "has", "erase"):
                continue
            if (before and before.value in ("==", "!=", "in", "%", "$")) or (after and after.value in ("==", "!=", "in")):
                continue
            yield k, t


class Project:
    def __init__(self, root=ROOT):
        self.root = pathlib.Path(root)
        self.found = []
        self.literals = set() # alle Texte in Skripten, auch unsichere: dazu ist kein Eintrag verwaist
        self.content = collections.Counter()
        self.scripts = {}
        for folder in ("core", "ui", "lobby", "minigames"):
            for path in sorted((self.root / folder).rglob("*.gd")):
                name = path.relative_to(self.root).as_posix()
                self.scripts[name] = Script(name, path.read_text(encoding="utf-8"))
        self._find_text_functions()
        for script in self.scripts.values():
            self._scan_script(script)
        self._scan_resources()
        self._scan_json()

    def add(self, text, area, place, sure=True, composed=False):
        self.found.append(Found(text, area, place, sure, composed))

    def sure(self):
        """{Text: Bereich} aller sicheren Texte, jeder einmal, in der Reihenfolge der Fundstellen. Was mehrere
        Minispiele benutzen, gehört zu minispiel_gemeinsam: So übersetzt es nur einer."""
        result = {}
        for f in self.found:
            if f.sure:
                area = result.setdefault(f.text, f.area)
                if f.area != area and f.area.startswith("minispiel_") and area.startswith("minispiel_"):
                    result[f.text] = "minispiel_gemeinsam"
        # Die Mehrzahl deckt den einzelnen Text mit ab (Godot führt beides unter demselben Schlüssel)
        for text in [t for t in result if t.plural is not None]:
            result.pop(text._replace(plural=None), None)
        return result

    def unsure(self):
        known = {f.text.key for f in self.found if f.sure}
        result = {}
        for f in self.found:
            if not f.sure and f.text.key not in known:
                result.setdefault(f.text, f)
        return result

    # Welche Parameter landen in einer Beschriftung? So lange wiederholen, bis nichts dazukommt.
    def _find_text_functions(self):
        self.text_params = {}  # (Datei, Funktion) -> {Stelle}
        self.by_name = collections.defaultdict(set)
        self.classes = {s.class_name: p for p, s in self.scripts.items() if s.class_name}
        changed = True
        while changed:
            changed = False
            for script in self.scripts.values():
                for name, (params, a, b) in script.functions.items():
                    known = self.text_params.setdefault((script.path, name), set())
                    for begin, end in self._shown_ranges(script, a, b):
                        for k in range(begin, end):
                            t = script.tokens[k]
                            after = script.tokens[k + 1] if k + 1 < len(script.tokens) else t
                            if t.kind == "name" and t.value in params and after.value not in ("(", "["):
                                spot = params.index(t.value)
                                if spot not in known and not self._inside_silent(script, begin, k):
                                    known.add(spot)
                                    self.by_name[name].add(spot)
                                    changed = True

    def _inside_silent(self, script, begin, k):
        """Steckt Token k in einem Aufruf (z. B. get_player_name(id))? Dann ist es selbst kein Text."""
        depth = script.tokens[k].depth
        for i in range(k - 1, begin - 1, -1):
            t = script.tokens[i]
            if t.kind == "open" and t.depth < depth:
                if t.value == "(" and i > begin and script.tokens[i - 1].kind == "name" \
                        and script.tokens[i - 1].value not in ("tr", "Loc.t", "String", "str", "if", "else", "and", "or", "not"):
                    return True
                depth = t.depth
        return False

    def _positions(self, script, call):
        """Stellen der Argumente, die bei diesem Aufruf zu Beschriftungen werden."""
        *owner, name = call.split(".")
        if name in METHODS and owner:
            return {METHODS[name]}
        if not owner or owner == ["self"]:
            if name in METHODS and name.startswith("draw_"):
                return {METHODS[name]}
            return self._own_positions(script, name)
        path = script.aliases.get(owner[-1]) or self.classes.get(owner[-1])
        if path:
            return self.text_params.get((path, name), set())
        return self.by_name.get(name, set()) if owner[-1][0].islower() or owner[-1][0] == "_" else set()

    def _own_positions(self, script, name):
        """Funktion ohne Objekt davor: aus diesem Skript, sonst aus dem, das es erweitert."""
        if (script.path, name) in self.text_params or name in script.functions:
            return self.text_params.get((script.path, name), set())
        parents = [self.scripts[p] for p in script.parents if p in self.scripts]
        return set().union(*(self._own_positions(parent, name) for parent in parents)) if parents else set()

    def _shown_ranges(self, script, a, b):
        for i in range(a, b):
            t = script.tokens[i]
            if t.kind != "name" or i + 1 >= b:
                continue
            after = script.tokens[i + 1]
            if after.value in ("=", "+=") and (t.value.split(".")[-1] in PROPERTIES if "." in t.value
                                               else t.value in ("tooltip_text", "placeholder_text")):
                yield script.right_side(i + 1)
            elif after.value == "(" and (i == 0 or script.tokens[i - 1].value != "func"):
                spots = self._positions(script, t.value)
                if spots:
                    args = script.arguments(i + 1)
                    for spot in tuple(spots): # die Suche ergänzt spots gerade noch
                        if spot < len(args):
                            yield args[spot]
            # Kette wie find(…).text = …: der Name beginnt erst hinter dem Punkt
            if after.value in ("=", "+=") and i and script.tokens[i - 1].value == "." and t.value in PROPERTIES:
                yield script.right_side(i + 1)

    def _scan_script(self, script):
        tokens, area = script.tokens, area_of(script.path)
        skip, sure, composed = set(), set(), set()
        if script.path in CONTENT:
            self.content[script.path] += sum(1 for _, t in script.strings(0, len(tokens)) if looks_like_text(t.value))
            return
        for i, t in enumerate(tokens[:-1]):
            if t.kind != "name" or tokens[i + 1].value != "(":
                continue
            args = script.arguments(i + 1)
            if t.value in MARKED:
                found = [[s for _, s in script.strings(*args[p])] if p is not None and p < len(args) else []
                         for p in MARKED[t.value]]
                skip.update(k for p in MARKED[t.value] if p is not None and p < len(args) for k in range(*args[p]))
                for text in found[0]: # mehrere bei „a if x else b“
                    self.add(Text(text.value, found[2][0].value if found[2] else "",
                                  found[1][0].value if found[1] else None), area, f"{script.path}:{t.line}")
                    self.literals.add(text.value)
            elif t.value.split(".")[-1] in SILENT and args:
                skip.update(range(args[0][0], args[-1][1]))
        for a, b in self._shown_ranges(script, 0, len(tokens)):
            for k, _ in script.strings(a, b):
                sure.add(k)
                if any(tokens[x].value in ("%", "+", "+=") for x in (k - 1, k + 1) if a <= x < b):
                    composed.add(k)
        for k, t in script.strings(0, len(tokens)):
            self.literals.add(t.value)
            mark = script.marks.get(k)
            if k in skip or mark == "noloc" or not has_words(t.value):
                continue
            place = f"{script.path}:{t.line}"
            if k in sure or (mark == "loc" and (looks_like_text(t.value) or t.value.isupper())):
                self.add(Text(t.value, script.contexts.get(k, ""), None), area, place, True, k in composed)
            elif looks_like_text(t.value) and not script.path.startswith(INTERNAL) and not self._is_node_name(script, k):
                self.add(Text(t.value, "", None), area, place, False)

    # --- Servernachrichten: fertige Sätze in RPCs -------------------------------------------------

    def finished_sentences(self):
        """[(Stelle, Text)]: deutsche Texte, die ein RPC verschickt, ohne dass sie in Loc.msg() stehen. Verfolgt
        auch Variablen derselben Funktion und Parameter, die in einem RPC landen (_end_duel(…, text)), aber keine
        Eigenschaften wie _last_result und nicht den Zustand des GameManager."""
        self.sent_params, self.sent_by_name = {}, collections.defaultdict(set)
        changed = True
        while changed:
            changed = False
            for script in self.scripts.values():
                for name, (params, a, b) in script.functions.items():
                    known = self.sent_params.setdefault((script.path, name), set())
                    for begin, end in self._sent_ranges(script, a, b):
                        for k in range(begin, end):
                            t = script.tokens[k]
                            if t.kind == "name" and t.value in params and params.index(t.value) not in known \
                                    and script.tokens[k + 1].value not in ("(", "[") and not self._inside_silent(script, begin, k):
                                known.add(params.index(t.value))
                                self.sent_by_name[name].add(params.index(t.value))
                                changed = True
        result = {}
        for script in self.scripts.values():
            if script.path in CONTENT:
                continue
            for name, (_, a, b) in script.functions.items():
                for begin, end in self._sent_ranges(script, a, b):
                    for k, t in script.strings(begin, end):
                        if looks_like_text(t.value) and script.marks.get(k) != "noloc" and not self._inside_call(script, begin, k, "Loc."):
                            result[f"{script.path}:{t.line}", t.value] = None
        return list(result)

    def _inside_call(self, script, begin, k, prefix):
        depth = script.tokens[k].depth
        for i in range(k - 1, begin - 1, -1):
            t = script.tokens[i]
            if t.kind == "open" and t.depth < depth:
                if t.value == "(" and script.tokens[i - 1].kind == "name" and script.tokens[i - 1].value.startswith(prefix):
                    return True
                depth = t.depth
        return False

    def _sent_ranges(self, script, a, b):
        tokens, variables = script.tokens, set()
        for i in range(a, b - 1):
            t = tokens[i]
            if t.kind != "name" or tokens[i + 1].value != "(" or tokens[i - 1].value == "func":
                continue
            *owner, name = t.value.split(".")
            args = script.arguments(i + 1)
            if name not in ("rpc_clients", "rpc_all", "rpc_id", "rpc", "rpc_server"):
                spots = self.sent_params.get((script.path, name), set()) if not owner else \
                    self.sent_by_name.get(name, set()) if owner[-1].startswith("_") else set()
                args = [args[s] for s in spots if s < len(args)]
            for begin, end in args:
                yield begin, end
                if end - begin == 1 and tokens[begin].kind == "name":
                    variables.add(tokens[begin].value)
        for i in range(a, b - 1):
            t = tokens[i]
            if t.kind == "name" and t.value in variables and tokens[i + 1].value in ("=", ":=", "+="):
                yield script.right_side(i + 1)

    @staticmethod
    def _is_node_name(script, k):
        """x.name = "Knoten" ist nie zu sehen."""
        return k > 1 and script.tokens[k - 1].value == "=" and script.tokens[k - 2].value.split(".")[-1] == "name"

    def _scan_resources(self):
        value = re.compile(r'^(\w+) = (?:Packed\w+Array\()?((?:(?:, )?"(?:[^"\\]|\\.)*")+)', re.M)
        fields = {"title", "description", "controls", "record_unit", "board_title", "team_names"}
        paths = [p for f in ("core", "ui", "lobby", "minigames") for p in sorted((self.root / f).rglob("*.tscn"))]
        heroes = sorted((self.root / "minigames").glob("*/heroes/*.tres")) # Mongo Fighters
        for path in paths + sorted((self.root / "minigames").glob("*/info.tres")) + heroes:
            name = path.relative_to(self.root).as_posix()
            info = path.name == "info.tres"
            for block in re.split(r"^(?=\[)", path.read_text(encoding="utf-8"), flags=re.M):
                if "\nauto_translate_mode = 2" in block:
                    continue
                if path in heroes and re.match(r'\[sub_resource .*id="(Light|Heavy)"', block):
                    continue # nur der Name des Spezialangriffs ist zu sehen
                for field, body in value.findall(block):
                    if field in (fields if info else {"title", "role", "description"} if path in heroes else PROPERTIES):
                        for part in re.findall(r'"((?:[^"\\]|\\.)*)"', body):
                            if has_words(unescape(part)):
                                self.add(Text(unescape(part), "Einheit" if field == "record_unit" else "", None), "modi" if info else area_of(name), name)

    def _scan_json(self):
        for pattern, area, fields in (("assets/kosmetik/*.json", "kosmetik", ("name", "description")),
                                      ("assets/emotes/*.json", "emotes", ("name", "description", "text")),
                                      ("assets/klavier/*/*.json", "klavier", ("titel",))):
            for path in sorted(self.root.glob(pattern)):
                data = json.loads(path.read_text(encoding="utf-8"))
                for field in fields:
                    text = data.get(field) if isinstance(data, dict) else None
                    if isinstance(text, str) and has_words(text):
                        self.add(Text(text, "", None), area, path.relative_to(self.root).as_posix())
        tips = self.root / "assets/ladeclips/tipps.json"
        if tips.exists():
            data = json.loads(tips.read_text(encoding="utf-8"))
            for text in [*data.get("modi", {}).values(), *data.get("teams", {}).values(), *data.get("mutationen", {}).values()]:
                self.add(Text(text, "", None), "ladetipps", "assets/ladeclips/tipps.json")
        questions = self.root / "assets/fragen/wissensabfrage.json"
        if questions.exists():
            self.content["assets/fragen/wissensabfrage.json"] = len(json.loads(questions.read_text(encoding="utf-8"))["questions"])
        for path in sorted((self.root / "assets/woerter").glob("*.txt")):
            self.content[path.relative_to(self.root).as_posix()] = sum(
                1 for line in path.read_text(encoding="utf-8").splitlines() if line.strip() and not line.startswith("#"))


# --- Sprachdateien -------------------------------------------------------------------------------

def read_json(path):
    """Wörterbuch aus einer JSON-Datei; doppelte Schlüssel und alles Kaputte sind ein ValueError."""
    def pairs(items):
        twice = [k for k, n in collections.Counter(k for k, _ in items).items() if n > 1]
        if twice:
            raise ValueError(f"Schlüssel doppelt: „{twice[0]}“")
        return dict(items)
    data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=pairs)
    if not isinstance(data, dict):
        raise ValueError("muss mit { beginnen")
    return data


def write_json(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")


def language_folders(root=ROOT):
    return sorted(p for p in (pathlib.Path(root) / "locale").iterdir() if p.is_dir())


def text_files(folder):
    return sorted(p for p in folder.glob("*.json") if p.name != HEAD)


def plural_forms(rules):
    m = re.fullmatch(r"\s*nplurals\s*=\s*([1-6])\s*;\s*plural\s*=[n0-9\s()%!=<>&|?:]+;?\s*", rules) if isinstance(rules, str) else None
    return int(m[1]) if m else 0


def entries(data):
    """Zerlegt eine Sprachdatei: (Text, Übersetzung). Die Übersetzung ist ein Text oder die Liste der Formen;
    was nicht zum Format passt, kommt als (Schlüssel, None)."""
    def walk(key, context, value):
        if isinstance(value, str):
            yield Text(key, context, None), value
        elif not isinstance(value, dict) or not value or set(value) - {"text", "plural", "forms", "contexts"} \
                or ("plural" in value) != ("forms" in value) or ("text" in value and "forms" in value) or (context and "contexts" in value):
            yield Text(key, context, None), None
        else:
            if "text" in value:
                yield Text(key, context, None), value["text"] if isinstance(value["text"], str) else None
            if "forms" in value:
                forms = value["forms"]
                good = isinstance(value["plural"], str) and isinstance(forms, list) and all(isinstance(f, str) for f in forms)
                yield Text(key, context, value["plural"] if good else None), forms if good else None
            contexts = value.get("contexts", {})
            if not isinstance(contexts, dict):
                yield Text(key, context, None), None
            else:
                for name, inner in contexts.items():
                    yield from walk(key, name, inner)
    for key, value in data.items():
        yield from walk(key, "", value)


def insert(data, text, forms):
    """Leeren Eintrag ergänzen, ohne Vorhandenes zu ändern."""
    if text.context:
        entry = as_object(data, text.key)
        insert_plain(entry.setdefault("contexts", {}), text.context, text.plural, forms)
    else:
        insert_plain(data, text.key, text.plural, forms)


def as_object(data, key):
    if isinstance(data.get(key), str):
        data[key] = {"text": data[key]}
    return data.setdefault(key, {})


def insert_plain(data, key, plural, forms):
    if plural is not None:
        entry = as_object(data, key)
        if entry.get("text"):
            print(f"„{key}“ ist schon einzeln übersetzt und jetzt auch Mehrzahl: bitte von Hand ändern")
        elif "forms" not in entry:
            entry.pop("text", None)
            entry.update({"plural": plural, "forms": [""] * forms})
    elif key not in data:
        data[key] = ""
    elif isinstance(data[key], dict):
        if "forms" not in data[key]:
            data[key].setdefault("text", "")

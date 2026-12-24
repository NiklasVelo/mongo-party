class_name Loc
extends RefCounted
## Kleine Helfer für übersetzte Texte (docs/sprachen.md). In Knoten reicht oft gar nichts davon: Ein fester
## deutscher Text in Label, Button … wird von Godot selbst übersetzt.
##
##   Loc.t("Bereit")                        übersetzen, auch in statischen Funktionen
##   Loc.t("Bank", "Möbel")                 mit Kontext (gleiches Wort, andere Bedeutung)
##   Loc.n("%d Punkt", "%d Punkte", 3) % 3  Mehrzahl
##   Loc.decimal("%.1f" % 1.5)              „1,5“ oder „1.5“
##   Loc.raw(label)                         Spielernamen, Chat, Getipptes: nie übersetzen
##   Loc.msg("%s ist raus", [name])         Server: Schlüssel und Argumente statt eines fertigen Satzes ...
##   Loc.render(message)                    ... jeder Client macht daraus den Satz in seiner Sprache
##   Loc.german(message)                    derselbe Satz deutsch, fürs Log


static func t(text: String, context := "") -> String:
	return TranslationServer.translate(text, context)


## Wählt nur die Form aus, die Zahl setzt der Aufrufer ein.
static func n(singular: String, plural: String, count: int, context := "") -> String:
	return TranslationServer.translate_plural(singular, plural, count, context)


## Zeigt den Text dieses Knotens (und seiner Kinder) immer genau so, wie er dasteht. Für alles, was von
## Spielern kommt: Hieße einer „Fertig“, stünde sonst bei englischer Anzeige „Done“ da.
static func raw(node: Node) -> void:
	node.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED


## Zahl mit Punkt („1.5“, aus "%.1f" % x) mit dem Dezimalzeichen der eigenen Sprache.
static func decimal(number: String) -> String:
	return number.replace(".", Languages.decimal_sign())


# --- Nachrichten vom Server -----------------------------------------------------
# Nur einfache Werte, gehen also direkt durch jeden RPC und in den Zustand:
#   { "k": Schlüssel, "a": Argumente, "c": Kontext, "p": Mehrzahl, "n": Anzahl }   (nur "k" muss sein)
#   { "l": Teile, "s": Trenner }                                                   (Aufzählung, Loc.list)
# Argumente sind eine Liste (für %s, %d) oder ein Wörterbuch (für {name}). Texte darin bleiben, wie sie
# sind, also auch Spielernamen. Soll ein Argument selbst übersetzt werden (z. B. der Titel eines
# Minispiels), ist es wieder eine Nachricht: Loc.msg("Weiter mit %s", [Loc.msg(info.title)])
#
# render() traut dem Netz nicht: Was nicht passt, wird zu „?“, zu Langes wird gekürzt, nichts bricht ab.

## Länger wird kein Satz und kein einzelner Text darin (Zeichen); mehr verschachtelt oder aufgezählt wird nicht.
const MAX_TEXT := 600
const MAX_ARGUMENT := 200
const MAX_DEPTH := 5
const MAX_ITEMS := 64

static var _placeholder: RegEx = null


static func msg(text: String, args: Variant = null, context := "") -> Dictionary:
	var result := { "k": text }
	if args != null:
		result["a"] = args
	if context != "":
		result["c"] = context
	return result


## Wie msg, aber mit Mehrzahl. Ohne args wird count selbst eingesetzt.
static func msg_n(singular: String, plural: String, count: int, args: Variant = null, context := "") -> Dictionary:
	var result := msg(singular, [count] if args == null else args, context)
	result["p"] = plural
	result["n"] = count
	return result


## Aufzählung, z. B. Loc.list(["Anna", "Ben"], " & "). Teile sind Texte (bleiben, wie sie sind) oder Nachrichten.
static func list(parts: Array, separator := ", ") -> Dictionary:
	return { "l": parts, "s": separator }


## Satz in der Sprache dieses Rechners. Ein fertiger Text oder eine Zahl kommt unverändert zurück.
static func render(message: Variant) -> String:
	return _render(message, true, 0)


## Derselbe Satz immer deutsch: für das Log und für Schlüssel (Rekorde), die überall gleich sein müssen.
static func german(message: Variant) -> String:
	return _render(message, false, 0)


static func _render(message: Variant, translated: bool, depth: int) -> String:
	if message is String or message is StringName:
		return _clean(String(message), MAX_TEXT, true) if depth == 0 else _clean(String(message), MAX_ARGUMENT)
	if message is int or message is float:
		return str(message)
	if not message is Dictionary or depth > MAX_DEPTH:
		return ""
	if message.get("l") is Array:
		var parts: Array = message["l"].slice(0, MAX_ITEMS)
		return _shorten(_clean(str(message.get("s", ", ")), 10, true).join(parts.map(
				func(part: Variant) -> String: return _render(part, translated, depth + 1))), MAX_TEXT)
	if not message.get("k") is String or message["k"] == "":
		return ""
	var text: String = message["k"].left(MAX_TEXT)
	var context: String = message["c"] if message.get("c") is String else ""
	if message.get("p") is String:
		var count := absi(_number(message.get("n"), 0))
		var plural: String = message["p"].left(MAX_TEXT)
		if translated:
			text = n(text, plural, count, context)
		elif count != 1:
			text = plural
	elif translated:
		text = t(text, context)
	var args: Variant = message.get("a")
	if args is Array or args is Dictionary:
		text = _fill(text, args, translated, depth)
	return _shorten(text, MAX_TEXT)


## Setzt die Argumente in einem Durchgang ein. Ein Name wie „%s“ oder „{name}“ wird deshalb nie selbst zum
## Platzhalter, und anders als beim Operator % ist eine falsche Anzahl oder Art kein Fehler.
static func _fill(text: String, args: Variant, translated: bool, depth: int) -> String:
	if _placeholder == null:
		_placeholder = RegEx.create_from_string("%([-+0]*[0-9]{0,2}(?:\\.[0-9])?)([sdfxX%])|\\{([A-Za-z0-9_.]+)\\}")
	var result := ""
	var at := 0
	var next := 0
	for found in _placeholder.search_all(text):
		var kind := found.get_string(2)
		var value := found.get_string()
		if kind == "%" and args is Array:
			value = "%"
		elif kind != "" and args is Array:
			value = _format("%" + found.get_string(1) + kind, args[next], translated, depth) if next < args.size() else "?"
			next += 1
		elif kind == "" and args is Dictionary and args.has(found.get_string(3)):
			value = _render(args[found.get_string(3)], translated, depth + 1)
		result += text.substr(at, found.get_start() - at) + value
		at = found.get_end()
	return result + text.substr(at)


static func _format(placeholder: String, value: Variant, translated: bool, depth: int) -> String:
	if placeholder.ends_with("s"):
		return placeholder % _render(value, translated, depth + 1)
	if not (value is int or value is float) or not is_finite(value):
		return "?"
	return placeholder % value


static func _number(value: Variant, fallback: int) -> int:
	return int(value) if (value is int or value is float) and is_finite(value) else fallback


## Eingesetzter Text: nicht zu lang und ohne Steuerzeichen, auf Wunsch mit Zeilenumbrüchen.
static func _clean(text: String, length: int, keep_breaks := false) -> String:
	text = _shorten(text, length)
	for i in text.length():
		if text.unicode_at(i) < 32 and not (keep_breaks and text[i] == "\n"):
			text[i] = " "
	return text


static func _shorten(text: String, length: int) -> String:
	return text if text.length() <= length else text.left(length - 1) + "…"

class_name Loc
extends RefCounted
## Kleine Helfer für übersetzte Texte (docs/sprachen.md). In Knoten reicht oft gar nichts davon: Ein fester
## deutscher Text in Label, Button … wird von Godot selbst übersetzt.
##
##   Loc.t("Bereit")                        übersetzen, auch in statischen Funktionen
##   Loc.t("Bank", "Möbel")                 mit Kontext (gleiches Wort, andere Bedeutung)
##   Loc.n("%d Punkt", "%d Punkte", 3) % 3  Mehrzahl
##   Loc.raw(label)                         Spielernamen, Chat, Getipptes: nie übersetzen
##   Loc.msg("%s ist raus", [name])         Server: Schlüssel und Argumente statt eines fertigen Satzes ...
##   Loc.render(message)                    ... jeder Client macht daraus den Satz in seiner Sprache


static func t(text: String, context := "") -> String:
	return TranslationServer.translate(text, context)


## Wählt nur die Form aus, die Zahl setzt der Aufrufer ein.
static func n(singular: String, plural: String, count: int, context := "") -> String:
	return TranslationServer.translate_plural(singular, plural, count, context)


## Zeigt den Text dieses Knotens (und seiner Kinder) immer genau so, wie er dasteht. Für alles, was von
## Spielern kommt: Hieße einer „Fertig“, stünde sonst bei englischer Anzeige „Done“ da.
static func raw(node: Node) -> void:
	node.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED


# --- Nachrichten vom Server -----------------------------------------------------
# Nur einfache Werte, gehen also direkt durch jeden RPC und in den Zustand:
#   { "k": Schlüssel, "a": Argumente, "c": Kontext, "p": Mehrzahl, "n": Anzahl }   (nur "k" muss sein)
# Argumente sind eine Liste (für %s, %d) oder ein Wörterbuch (für {name}). Texte darin bleiben, wie sie
# sind, also auch Spielernamen. Soll ein Argument selbst übersetzt werden (z. B. der Titel eines
# Minispiels), ist es wieder eine Nachricht: Loc.msg("Weiter mit %s", [Loc.msg(info.title)])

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


## Satz aus einer Nachricht. Alles andere (Spielername, noch nicht umgestellter Satz, Zahl) kommt
## unverändert als Text zurück.
static func render(message: Variant) -> String:
	if not message is Dictionary or not message.get("k") is String:
		return str(message)
	var context := str(message.get("c", ""))
	var text := n(message["k"], str(message["p"]), int(message.get("n", 0)), context) if message.has("p") \
			else t(message["k"], context)
	var args: Variant = message.get("a")
	if args is Array:
		return text % args.map(_argument)
	if args is Dictionary:
		var values := {}
		for name: Variant in args:
			values[name] = _argument(args[name])
		return text.format(values)
	return text


## Zahlen bleiben Zahlen, sonst ginge %d nicht.
static func _argument(value: Variant) -> Variant:
	return render(value) if value is Dictionary else value

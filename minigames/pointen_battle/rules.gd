extends RefCounted
## Regeln und Texte von Pointen-Battle, ohne Szene (testbar mit tools/pointen_battle_test.tscn).
##
## Jede Runde bekommt jeder Spieler zwei Lückentexte. Jeder Lückentext geht an genau zwei Spieler
## (Ring: Platz k und k+1 der gemischten Reihenfolge), ihre beiden Pointen treten danach im Duell
## gegeneinander an, und alle anderen stimmen ab.
##
## Neue Lückentexte: einfach in PROMPTS ergänzen. Immer jugendfrei (albern, nie anzüglich oder
## gemein), die Lücke als „___“, höchstens PROMPT_MAX Zeichen. Der Test prüft das.
## Hier stehen die deutschen Texte. Andere Sprachen haben eigene in locale/<Kennung>/content/pointen_battle.json,
## gelesen über prompts(), fallbacks() und bot_answers() (docs/sprachen.md).

const CONTENT := "pointen_battle"

const BLANK := "___"
const PROMPT_MAX := 110
## So lang darf eine Pointe sein (Zeichen).
const ANSWER_MAX := 60
## Mutation „Kurz und knapp“: höchstens so viele Wörter.
const SHORT_WORDS := 3
## Punkte je Stimme; in der zweiten Runde zählt alles doppelt.
const VOTE_POINTS := 100
## Bonus, wenn eine Pointe alle Stimmen holt.
const SWEEP_BONUS := 100
## Bis so viele Spieler gibt es zwei Runden, darüber eine (sonst dauert es zu lange).
const TWO_ROUNDS_UP_TO := 6

const PROMPTS: Array[String] = [
	"Das Schlimmste, was man beim ersten Date sagen kann: ___",
	"Der schlechteste Name für ein Haustier: ___",
	"Was Tung Tung Tung Sahur heimlich nachts macht: ___",
	"Die neue Zutat, die keine Pizza braucht: ___",
	"Der ehrlichste Werbespruch für Kartoffeln: ___",
	"Was der Toaster beim Date wirklich denkt: ___",
	"Das Kleingedruckte im Vertrag eines Zauberers: ___",
	"Ein Superheld mit der nutzlosesten Kraft: ___",
	"Die Lava wäre weniger heiß, wenn ___",
	"Was man nie in eine Glückskeks-Botschaft schreiben sollte: ___",
	"Der Grund, warum der Pinguin keinen Führerschein hat: ___",
	"Der langweiligste Freizeitpark der Welt heißt ___",
	"Das Erste, was ein Roboter mit freiem Willen tun würde: ___",
	"Das unpassendste Geschenk zum Muttertag: ___",
	"Die Taube mit Lebenskrise sucht in Wahrheit nur ___",
	"Ein Schulfach, das es unbedingt geben sollte: ___",
	"Was man beim Bewerbungsgespräch lieber nicht als Stärke nennt: ___",
	"Der geheime Plan der Gartenzwerge: ___",
	"Eine neue olympische Disziplin: ___",
	"Das wirklich letzte Wort eines Piraten: ___",
	"Das Rezept für den perfekten Montag: ___",
	"Was Oma Gertrud im Keller versteckt: ___",
	"Das schlechteste Motto für eine Geburtstagsparty: ___",
	"Die Rache des Kaktus sieht so aus: ___",
	"Der Titel des langweiligsten Films aller Zeiten: ___",
	"Was im Handbuch einer Zeitmaschine als Warnung steht: ___",
	"Eine Eissorte, die niemand bestellt: ___",
	"Der Mond geht nie zum Friseur, weil ___",
	"Das peinlichste Lied, das man laut mitsingen kann: ___",
	"Die schlimmste Aufgabe in einem Escape-Room: ___",
	"Das Lieblingshobby eines Kühlschranks: ___",
	"Was Aliens als Erstes an der Erde kritisieren würden: ___",
	"Ein guter Grund, die Hausaufgaben nicht gemacht zu haben: ___",
	"Der Beipackzettel einer Banane warnt vor ___",
	"Das Motto einer Schnecke im Straßenverkehr: ___",
	"Was der Leuchtturm sich zum Geburtstag wünscht: ___",
	"Die geheime Zutat in Opas Kartoffelsalat: ___",
	"Der dümmste Weg, reich zu werden: ___",
	"Eine Ausrede, warum man zu spät zum Minispiel kommt: ___",
	"Das neue Emote, das sich keiner traut: ___",
	"Das Schild an der Tür zum Hausmeister-Keller: ___",
	"Eine App, die die Welt wirklich nicht braucht: ___",
	"Was Dinosaurier ausgerottet hat (die echte Wahrheit): ___",
	"Das Lieblingswort eines Papageien, der zu viel gehört hat: ___",
	"Der schlechteste Tipp für eine Weltraummission: ___",
	"Das letzte Kapitel im Kochbuch für Anfänger heißt ___",
	"Die erste Regel im Club der Socken ohne Partner: ___",
	"Ein Wetterbericht, der niemandem hilft: ___",
	"Das wahre Geheimnis hinter dem Bermuda-Dreieck: ___",
	"Was Hunde über uns in ihren Gruppenchat schreiben: ___",
	"Der beste Grund, ein Einhorn nicht zu reiten: ___",
	"Die Durchsage im Flugzeug, die keiner hören will: ___",
	"Das neue Werkzeug im Baumarkt: der elektrische ___",
	"Ein Ritter verliert das Turnier, weil ___",
	"Die schlimmste Antwort auf „Ich liebe dich“: ___",
	"Das hat der Sumo-Ringer heute zum Frühstück: ___",
	"Die heimliche Superkraft von Lehrern: ___",
	"Ein Märchen, das nie verfilmt wird: Rotkäppchen und ___",
	"Das unnötigste Zubehör für ein Kart: ___",
	"Die Prophezeiung im Glückskeks lautet: ___",
	"Das Kuscheltier, das nachts Wache hält, heißt ___",
	"Die unbeliebteste Pommes-Soße: ___",
	"Was der Zombie eigentlich sagen will: ___",
	"Die erste Erfindung eines Hamsters mit Doktortitel: ___",
	"Ein Gesellschaftsspiel, das garantiert Streit bringt: ___",
	"Die Ansage des Busfahrers, die alle verwirrt: ___",
	"Was man bei einer Schatzsuche lieber nicht findet: ___",
	"Ein schlechter Name für ein Kreuzfahrtschiff: ___",
	"Die Kritik eines Restaurant-Testers über Mamas Kochen: ___",
	"Das hat der Weihnachtsmann im Januar zu tun: ___",
	"Ein Fehler, den man nur einmal im Leben macht: ___",
	"Der beste Spruch, um ein Schneeballduell zu beenden: ___",
]

## Ersatzpointen, wenn jemand nichts schreibt. Bringen nie Punkte.
const FALLBACKS: Array[String] = [
	"Ähm … Kartoffel?",
	"Mir fällt grad nix ein",
	"(schweigt peinlich)",
	"Tung Tung Tung",
	"Kann ich einen Joker nehmen?",
	"Ich war kurz Brot holen",
	"Blubb",
	"Frag meinen Anwalt",
]

## Pointen der Testbots (--bot). Kurz, damit sie auch zur Mutation passen.
const BOT_ANSWERS: Array[String] = [
	"Ein nasser Socken", "Oma auf Rollschuhen", "Pinguine im Mantel", "Zu viel Ketchup",
	"Ein beleidigter Toaster", "Laute Blockflöte", "Der Mond persönlich", "Kartoffelpüree",
	"Ein Eimer Glitzer", "Hausaufgaben", "Ein singender Kaktus", "Lauwarmes Wasser",
	"Montagmorgen", "Ein verwirrter Hamster", "Tung Tung Tung", "Gummistiefel aus Käse",
	"Staubsauger mit Gefühlen", "Zahnpasta mit Gurke", "Taube im Anzug", "Kein WLAN",
]


## Lückentexte dieser Serversprache. Über das Netz geht nur der Platz in dieser Liste.
static func prompts(language: String) -> Array:
	return _texts(language, "prompts", PROMPTS)


static func fallbacks(language: String) -> Array:
	return _texts(language, "fallbacks", FALLBACKS)


static func bot_answers(language: String) -> Array:
	return _texts(language, "bot_answers", BOT_ANSWERS)


static func _texts(language: String, field: String, german: Array[String]) -> Array:
	var found: Variant = LanguageContent.read(language, CONTENT).get(field)
	return found if found is Array and not found.is_empty() else german


## Runden je nach Spielerzahl.
static func round_count(player_count: int) -> int:
	return 2 if player_count <= TWO_ROUNDS_UP_TO else 1


## Faktor für alle Punkte einer Runde (erste Runde 1, zweite 2).
static func round_factor(round_index: int) -> int:
	return round_index + 1


## Duelle einer Runde: [{ "prompt", "a", "b" }], je ein Duell pro Spieler, jeder schreibt genau
## zwei Pointen und trifft auf zwei verschiedene Gegner (ab drei Spielern). "prompt" ist der Platz des
## Lückentextes in prompts(language), prompt_count deren Anzahl. used: schon benutzte Plätze derselben
## Sprache, kommen nicht noch einmal und werden ergänzt.
static func make_duels(ids: Array[int], rng: RandomNumberGenerator, used: Array, prompt_count: int) -> Array:
	var order: Array[int] = ids.duplicate()
	order.sort()
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := order[i]
		order[i] = order[j]
		order[j] = tmp
	var free: Array[int] = []
	for i in prompt_count:
		if not used.has(i):
			free.append(i)
	var duels: Array = []
	for k in order.size():
		if free.is_empty(): # nur denkbar, wenn alle Texte verbraucht sind
			for i in prompt_count:
				free.append(i)
		var pick: int = free.pop_at(rng.randi_range(0, free.size() - 1))
		used.append(pick)
		duels.append({ "prompt": pick, "a": order[k], "b": order[(k + 1) % order.size()] })
	return duels


## Säubert eine eingetippte Pointe: eine Zeile, keine doppelten Leerzeichen, nicht zu lang,
## in der Mutation „Kurz und knapp“ höchstens SHORT_WORDS Wörter.
static func clean_answer(text: String, short := false) -> String:
	var out := ""
	for c in text:
		var code := c.unicode_at(0)
		out += " " if code < 32 or code == 127 else c
	var words := out.split(" ", false)
	if short and words.size() > SHORT_WORDS:
		words = words.slice(0, SHORT_WORDS)
	return " ".join(words).left(ANSWER_MAX).strip_edges()


## Gleiche Pointe auf beiden Seiten (ohne Groß/klein und Satzzeichen am Ende)?
static func same_answer(a: String, b: String) -> bool:
	return _plain(a) != "" and _plain(a) == _plain(b)


static func _plain(text: String) -> String:
	return text.to_lower().strip_edges().rstrip(".!?…,;: ")


## Punkte eines Duells: [Punkte a, Punkte b, Abräumer-Seite (0/1, -1 = keiner)].
## Ersatzpointen (auto_a/auto_b) bringen nichts, gleiche Pointen auch nicht.
static func score_duel(votes_a: int, votes_b: int, round_index: int, auto_a := false, auto_b := false,
		same := false) -> Array:
	if same:
		return [0, 0, -1]
	var factor := round_factor(round_index)
	var points := [votes_a * VOTE_POINTS * factor, votes_b * VOTE_POINTS * factor]
	var sweep := -1
	if votes_a > 0 and votes_b == 0:
		sweep = 0
	elif votes_b > 0 and votes_a == 0:
		sweep = 1
	if sweep >= 0:
		points[sweep] += SWEEP_BONUS * factor
	if auto_a:
		points[0] = 0
	if auto_b:
		points[1] = 0
	if (sweep == 0 and auto_a) or (sweep == 1 and auto_b):
		sweep = -1
	return [points[0], points[1], sweep]

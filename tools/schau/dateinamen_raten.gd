extends RefCounted
## Besondere Lagen von Dateinamen-Raten für tools/modus_schau.tscn, z. B.:
##   … -- --modus dateinamen_raten --spieler 6 --ohne-bot --lagen tippen,abstimmen,aufloesung,offen,endstand --zeiten 1.5
## tippen: neue Datei, einige sind schon fertig. abstimmen: alle Karten liegen da. aufloesung: die Wahrheit ist grün. offen: Die Datei hat
## sich geöffnet. bild: ebenso, mit einem Motiv fürs Menübild. endstand: Schlussbild. Mit _lang dahinter (abstimmen_lang) sind alle Texte so lang wie erlaubt.

const Rules := preload("res://minigames/dateinamen_raten/rules.gd")
const LONG := ["Erstaunlich viele Bedienungsanleitungen für Regenschirme", "Vierzig handgeschriebene Entschuldigungen eines Postboten",
	"Der vollständige Fahrplan einer stillgelegten Seilbahn", "Eine missglückte Übersetzung sämtlicher Speisekarten",
	"Drei verschwommene Beweisfotos vom angeblichen Kellermonster", "Sprachnachrichten der Nachbarin über geparkte Fahrräder",
	"Geheime Aufzeichnungen über das Paarungsverhalten von Socken", "Lauter Kündigungsschreiben an verschiedene Zimmerpflanzen",
	"Mehrere Rezepte, in denen nur Leitungswasser vorkommt", "Beschwerdebriefe wegen zu leiser Kirchenglocken im Ort",
	"Ein sorgfältig nummeriertes Verzeichnis aller Fensterbretter", "Die gesammelten Ausreden eines notorischen Frühstücksdiebs"]


static func lage(game: Minigame, name: String) -> void:
	var long := name.ends_with("_lang")
	name = name.trim_suffix("_lang")
	game._rng.seed = 11
	game._used.clear()
	var files := Rules.files(game._language)
	if long: # die Datei mit dem längsten Namen
		var best := 0
		for i in files.size():
			if (files[i]["name"] as String).length() > (files[best]["name"] as String).length():
				best = i
		for i in files.size():
			if i != best:
				game._used.append(i)
	if name == "bild":
		for i in files.size():
			if files[i]["art"] != "cool_cactus":
				game._used.append(i)
	game._begin_round(2 if name == "endstand" else 0)
	var file: Dictionary = game._file()
	var others: Array = game.players.filter(func(id: int) -> bool: return id != game.local_id())
	var bluff := func(i: int) -> String:
		if long:
			return LONG[i]
		return file["bluffs"][i] if i < file["bluffs"].size() else Rules.spares(game._language)[i - file["bluffs"].size()]
	if name == "tippen":
		for i in others.size() / 2:
			game._server_answer(others[i], game._round, bluff.call(i + 1))
		return
	for i in game.players.size():
		game._server_answer(game.players[i], game._round, bluff.call(i))
	game._start_vote()
	if name == "abstimmen":
		return
	var truth := 0
	for i in game._options.size():
		if game._options[i]["truth"]:
			truth = i
	for i in game.players.size():
		var pick: int = truth if i % 3 == 0 else (truth + 1 + i / 2) % game._options.size()
		if pick == Rules.own_option(game._options, game.players[i]):
			pick = truth
		game._server_vote(game.players[i], game._round, pick)
	for i in game.players.size(): # Punkte aus früheren Runden
		game._points[game.players[i]] = [300, 200, 500, 0, 400, 100][i % 6]
	game._server_reveal()
	match name:
		"aufloesung":
			game._reveal_tick(game._truth_at(game._votes.size()))
		"offen", "bild":
			game._reveal_tick(game._truth_at(game._votes.size()))
			game._reveal_tick(game.OPEN_AFTER)
		"endstand":
			game._server_end()

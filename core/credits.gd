extends RefCounted
## Credits und Lizenzen, die einzige Quelle für beides: das Fenster (ui/credits_panel.gd) und die Datei
## CREDITS-UND-LIZENZEN.txt neben dem Spiel (tools/credits_schreiben.gd, ruft tools/release.sh auf).
## Neuer Eintrag: eine Zeile in ENTRIES, Übersetzung in locale/<Sprache>/credits.json.
## Verlangt eine Lizenz ihren vollen Text, dazu ein Abschnitt in license_texts().

const FILE_NAME := "CREDITS-UND-LIZENZEN.txt"

## [Überschrift, Text]. Belege: assets/musik/QUELLE.txt, assets/sounds/QUELLEN.md, docs/klavier.md,
## assets/klavier/<id>/noten.json, assets/fonts/ (die Angaben der Schrift stehen in der Schriftdatei selbst).
const ENTRIES := [ # loc
	["Einsatz von KI", "Einige Elemente im Spiel können mit KI erzeugt sein."],
	["Musik von Josh", "Josh (devjosh8) hat eigens für Mongo Party komponiert: die Musik in Kartrennen und Seifenkistenrennen, in Jump and Run und Bodenlava, in Schleuder Mongos, Sumo-Ring, Showdown und Lasertag, das Streichquartett in „Leck im U-Boot“ und den Sieg-Sound nach jeder Runde"],
	["Stimme in Spelling Bee", "Künstlich erzeugt: Eine Computerstimme liest die Wörter vor.\nErzeugt mit Supertonic 3 (Stimme M1), Copyright © 2026 Supertone Inc.\nModell unter der Lizenz BigScience Open RAIL-M: huggingface.co/supertone-oss-archive/supertonic-3"],
	["Klavier in der Einleitung", "Klang „Salamander Grand Piano V3“ von Alexander Holm, daraus gerendert\narchive.org/details/SalamanderGrandPianoV3\nLizenz CC BY 3.0: creativecommons.org/licenses/by/3.0"],
	["Jubel", "„Strong cheering - I“ aus „Free Crowd Cheering Sounds“ von Gregor Quendel (www.gregorquendel.com), gekürzt\nopengameart.org/content/free-crowd-cheering-sounds\nLizenz CC BY 4.0: creativecommons.org/licenses/by/4.0"],
	["Quietschende Reifen", "„Car tire squeal skid loop“ von Tom Haigh (audible-edge), Schleife von qubodup, Pegel angepasst\nopengameart.org/content/car-tire-squeal-skid-loop\nLizenz CC BY 3.0: creativecommons.org/licenses/by/3.0"],
	["Zwei Bagatellen in Klavier-Hero", "Ludwig van Beethoven, Bagatellen op. 126 Nr. 4 und 5. Notendaten von Werner Goebl (Universität für Musik und darstellende Kunst Wien) für das TROMPA-Projekt\nGeändert: Nr. 4 gekürzt, Nr. 5 ohne Wiederholungen, beide in Spielnoten und berechneten Klavierton umgesetzt\ngithub.com/trompamusic-encodings/Beethoven_Op126_BreitkopfHaertel\nLizenz CC BY 4.0: creativecommons.org/licenses/by/4.0"],
	["9. Sinfonie in Klavier-Hero", "Ludwig van Beethoven, 1. Satz, Takt 1 bis 67. Notendaten aus dem S3-Datensatz, Copyright (c) 2024 Chia\nGeändert: gekürzt, Schlussakkord ergänzt, in Spielnoten und berechneten Klavierton umgesetzt\ngithub.com/iis-mctl/mctl-symphony-dataset\nMIT-Lizenz, voller Text unter „Lizenztexte“"],
	["Schrift „Luckiest Guy“", "Copyright (c) 2010 by Brian J. Bonislawsky DBA Astigmatic (AOETI)\nApache License 2.0, voller Text unter „Lizenztexte“: www.apache.org/licenses/LICENSE-2.0"],
	["Godot Engine", "Mongo Party läuft mit der Godot Engine: godotengine.org\nCopyright (c) 2014-present Godot Engine contributors, Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur\nMIT-Lizenz. Ihr voller Text und alle Bibliotheken in der Engine stehen unter „Lizenztexte“"],
]
const LIBRARIES := "Bibliotheken in der Godot Engine" # loc


## Die vollen Lizenztexte als [Überschrift, Text]. Sie bleiben im Wortlaut (nie übersetzen). Godot bringt seine
## eigenen Angaben (COPYRIGHT.txt) mit; so passen sie immer genau zur Version, mit der das Spiel gebaut ist.
static func license_texts() -> Array:
	var texts := Engine.get_license_info()
	var result := [
		["Godot Engine", Engine.get_license_text().strip_edges()],
		# „Expat“ ist der Name für den Wortlaut der MIT-Lizenz
		["S3: A symbolic music dataset", "MIT License\n\nCopyright (c) 2024 Chia\n\n" + str(texts["Expat"]).strip_edges()],
		["Luckiest Guy", "Copyright (c) 2010 by Brian J. Bonislawsky DBA Astigmatic (AOETI). All rights reserved. Available under the Apache 2.0 licence.\nLicense: Apache-2.0"],
		[LIBRARIES, _libraries()],
	]
	for id: String in texts:
		result.append([id, str(texts[id]).strip_edges()])
	return result


static func _libraries() -> String:
	var blocks := PackedStringArray()
	for component: Dictionary in Engine.get_copyright_info():
		var lines := PackedStringArray([component["name"]])
		for part: Dictionary in component["parts"]:
			for holder: String in part["copyright"]:
				lines.append("Copyright (c) " + holder)
			lines.append("License: " + part["license"])
		blocks.append("\n".join(lines))
	return "\n\n".join(blocks)


## Inhalt der Datei neben dem Spiel: deutsch, wie im Fenster, danach die Lizenztexte.
static func file_text() -> String:
	var out := "MONGO PARTY: CREDITS UND LIZENZEN\n"
	for entry: Array in ENTRIES:
		out += "\n%s\n%s\n" % entry
	out += "\n\nLIZENZTEXTE\n"
	for entry: Array in license_texts():
		out += "\n%s\n%s\n\n%s\n" % ["=".repeat(80), entry[0], entry[1]]
	return out

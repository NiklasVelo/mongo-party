extends RefCounted
## Die deutschen Dateien von Dateinamen-Raten. Alles hier ist frei erfunden: Das Spiel liest nie echte Dateien,
## Ordner oder Namen von einem Rechner. Andere Sprachen haben eigene in locale/<Kennung>/content/dateinamen_raten.json.
##
## Neue Datei: einfach ergänzen.
##   name    Dateiname, höchstens 40 Zeichen; die Endung bestimmt Symbol und Fenster (desktop_art.gd, kind_of)
##   truth   was wirklich dahintersteckt, höchstens 60 Zeichen
##   art     Motiv im geöffneten Fenster (desktop_art.gd, MOTIFS)
##   bluffs  mindestens fünf falsche Erklärungen, im selben Ton wie truth: Man darf die Wahrheit nicht am Stil erkennen
## Keine echten Personen, Marken oder fremden Werke, jugendfrei und nie gemein. Großer Anfangsbuchstabe, kein Punkt am
## Ende. tools/dateinamen_raten_test.tscn prüft das.

const FILES: Array[Dictionary] = [
	{ "name": "endgueltig_final_WIRKLICH_v7.png", "truth": "Ein Strichmännchen mit sechs Fingern", "art": "gnome", "bluffs": [
		"Das Logo für eine Firma, die es nie gab", "Eine Einladung mit falschem Datum", "Ein komplett weißes Bild",
		"Der Bauplan für ein Vogelhaus ohne Eingang", "Ein Pinguin, der eigentlich ein Pferd werden sollte"] },
	{ "name": "nicht_oeffnen.txt", "truth": "Nur der Satz „Ich hab's dir doch gesagt“", "art": "ghost", "bluffs": [
		"Eine Liste aller heimlich gegessenen Kekse", "Das Passwort für einen Rechner von früher", "Ein Gedicht über einen Drucker",
		"Der Plan für eine Überraschungsparty von letztem Jahr", "Vierzig Seiten Beschwerden über Rosinen"] },
	{ "name": "oma_beatbox_remix.mp3", "truth": "Eine Waschmaschine im Schleudergang", "art": "sock", "bluffs": [
		"Drei Minuten Räuspern mit Echo", "Oma schimpft im Takt mit dem Backofen", "Ein Staubsauger spielt Techno",
		"Eine Sprachnachricht, aus Versehen rückwärts", "Schnarchen, unterlegt mit Panflöte"] },
	{ "name": "IMG_0001_verwackelt.jpg", "truth": "Der eigene Daumen, aber sehr stolz", "art": "potato", "bluffs": [
		"Ein Ufo, das sich als Straßenlaterne entpuppte", "Das Mittagessen, kurz bevor es herunterfiel", "Eine Taube beim Bankraub",
		"Die Zimmerdecke um drei Uhr nachts", "Ein Gruppenfoto ohne Gruppe"] },
	{ "name": "steuer_2019_bitte_nicht_fragen.zip", "truth": "Vierhundert Fotos von einer einzigen Kartoffel", "art": "potato", "bluffs": [
		"Ein leerer Ordner und ein schlechtes Gewissen", "Kassenbons für insgesamt neun Gartenzwerge", "Ein Entschuldigungsbrief ans Finanzamt",
		"Lauter Quittungen für Kaugummi", "Ein zweites ZIP mit demselben Namen"] },
	{ "name": "geheimrezept.docx", "truth": "Toastbrot, Schritt eins: Brot, Schritt zwei: Toaster", "art": "toaster", "bluffs": [
		"Suppe aus allem, was im Kühlschrank wegmuss", "Eine Anleitung für Wasser mit Geschmack", "Pudding, der angeblich unsichtbar macht",
		"Omas Soße, aber die wichtigste Zutat fehlt", "Pfannkuchen für genau 312 Personen"] },
	{ "name": "bewerbung_astronaut_final2.pdf", "truth": "Ein Lebenslauf mit dem Hobby „nach oben gucken“", "art": "cloud", "bluffs": [
		"Ein Selbstporträt mit Salatschüssel als Helm", "Die Absage vom Mond, handschriftlich", "Eine Packliste, auf der nur Socken stehen",
		"Ein Attest gegen Höhenangst", "Zehn Seiten, warum Schwerkraft überschätzt wird"] },
	{ "name": "katze_vs_gurke_ungeschnitten.mp4", "truth": "Vier Stunden lang passiert absolut nichts", "art": "cat", "bluffs": [
		"Die Gurke gewinnt nach Punkten", "Die Katze frisst die Kamera", "Beide schlafen nach zehn Sekunden ein",
		"Eine Ente kommt herein und klärt die Lage", "Man hört nur jemanden im Hintergrund lachen"] },
	{ "name": "passwoerter_NEU_neu.txt", "truth": "Zwölfmal dasselbe Passwort, nur jedes Mal wütender", "art": "gnome", "bluffs": [
		"Die Namen aller Zimmerpflanzen", "Eine einzige Zeile: „Steht auf dem Zettel“", "Lauter Sternchen, sauber sortiert",
		"Die Lieblingszahlen eines Papageis", "Ein Kreuzworträtsel ohne Lösung"] },
	{ "name": "plan_weltherrschaft_entwurf.pptx", "truth": "Folie eins: „Ausschlafen“, danach kommt nichts mehr", "art": "duck", "bluffs": [
		"Eine Weltkarte, auf der nur Bäckereien markiert sind", "Ein Organigramm aus lauter Enten", "Drei Folien Animationen und kein Inhalt",
		"Ein Zeitplan, der gestern endete", "Der Vorschlag, alle Montage abzuschaffen"] },
	{ "name": "mitternachtssnack_protokoll.csv", "truth": "Uhrzeit, Käsesorte und Grad der Reue", "art": "pizza", "bluffs": [
		"Eine Kurve, die um 23:58 Uhr steil ansteigt", "Zeugenaussagen des Kühlschranks", "Alle Lieferzeiten der letzten drei Jahre",
		"Ein Punktesystem für kalte Nudeln", "Eine Liste, wer die letzte Pizza hatte"] },
	{ "name": "hochzeitsrede_onkel_ENTSCHAERFT.docx", "truth": "Alles ist geschwärzt außer „Guten Appetit“", "art": "cake", "bluffs": [
		"Ein vierseitiger Witz ohne Pointe", "Eine Rede über Rasenmäher", "Die Worte „Lieber nicht“ in großer Schrift",
		"Ein Lied auf die Schwiegermutter mit elf Strophen", "Lob für das Büfett, sonst nichts"] },
	{ "name": "pinguin_erklaert_aktien.mp4", "truth": "Ein Pinguin fällt um, der Kurs auch", "art": "penguin", "bluffs": [
		"Ein Mann im Kostüm verliert den Faden", "Zwei Stunden Watscheln mit Laserpointer", "Der Pinguin empfiehlt ausschließlich Fisch",
		"Eine Doku, in der niemand etwas erklärt", "Ein Puppenspiel über Sparbücher"] },
	{ "name": "mein_erster_song_NICHT_LACHEN.mp3", "truth": "Zwei Minuten Blockflöte und ein Hustenanfall", "art": "duck", "bluffs": [
		"Ein Liebeslied an einen Toaster", "Rap über das Einräumen der Spülmaschine", "Nur der Countdown, dann bricht es ab",
		"Eine Ballade mit genau einem Wort", "Triangel-Solo mit Publikum, das geht"] },
	{ "name": "backup_vom_backup_vom_backup.zip", "truth": "Eine Verknüpfung zu sich selbst", "art": "cloud", "bluffs": [
		"Drei Urlaubsfotos, jeweils neunmal", "Nur eine Datei namens „ups“", "Das Original, das alle seit Jahren suchen",
		"Ein Bildschirmfoto von einer Fehlermeldung", "Eine Sicherung aus der Zukunft"] },
	{ "name": "unsichtbarer_freund.png", "truth": "Ein leerer Stuhl mit Namensschild", "art": "ghost", "bluffs": [
		"Ein Familienfoto mit auffällig viel Platz", "Ein durchsichtiges Bild mit Rahmen", "Fußabdrücke im Mehl",
		"Ein Hut, der in der Luft hängt", "Nebel, aber freundlicher Nebel"] },
	{ "name": "diaet_tag_1.xlsx", "truth": "Endet mittags mit dem Eintrag „Torte zählt nicht“", "art": "cake", "bluffs": [
		"Tausend Zeilen über einen einzigen Apfel", "Ein Kuchendiagramm aus echtem Kuchen", "Die Kalorien von Leitungswasser",
		"Eine Tabelle, die nur nachts größer wird", "Ausreden, alphabetisch sortiert"] },
	{ "name": "zimmer_aufgeraeumt_beweis.jpg", "truth": "Dasselbe Chaos, aber mit Decke darüber", "art": "sock", "bluffs": [
		"Ein Foto aus einem Möbelkatalog", "Das Zimmer der Nachbarn", "Nur die eine saubere Ecke, sehr nah",
		"Ein Bild von 1998", "Die geschlossene Zimmertür von außen"] },
	{ "name": "liebesbrief_an_den_drucker.txt", "truth": "Ein Heiratsantrag unter der Bedingung, dass er druckt", "art": "ghost", "bluffs": [
		"Ein Abschied in sieben Zeilen", "Die Bitte, wenigstens einmal Farbe zu versuchen", "Nur Drohungen, aber höflich formuliert",
		"Ein Gedicht, das sich auf „Papierstau“ reimt", "Eine Entschuldigung für den Tritt von neulich"] },
	{ "name": "tarnung_test_03.jpg", "truth": "Ein Kaktus mit Sonnenbrille und Schal", "art": "cool_cactus", "bluffs": [
		"Ein Busch, der zurückschaut", "Jemand steht sehr still neben einer Lampe", "Ein Chamäleon auf einer Pizza",
		"Eine Hecke mit Turnschuhen", "Ein Mülleimer mit Schnurrbart"] },
	{ "name": "wichtig!!!.txt", "truth": "„Milch kaufen“, geschrieben vor sechs Jahren", "art": "mug", "bluffs": [
		"Eine Erinnerung, sich an etwas zu erinnern", "Drei weitere Ausrufezeichen", "Die Telefonnummer eines Zauberers",
		"Der Hinweis, dass alles andere unwichtig ist", "Eine Wegbeschreibung zum eigenen Schreibtisch"] },
	{ "name": "ente_quietscht_10_stunden.mp3", "truth": "Nach drei Sekunden ist die Batterie leer", "art": "duck", "bluffs": [
		"Zehn Stunden Stille und am Ende ein Quietschen", "Eine Tür, die sich für eine Ente hält", "Die Ente bekommt ein Schlagzeugsolo",
		"Entspannungsmusik für Badewannen", "Zwei Enten streiten um das Mikrofon"] },
	{ "name": "gruselgeschichte_echt_passiert.docx", "truth": "Das WLAN war weg, und zwar einen ganzen Abend", "art": "ghost", "bluffs": [
		"Ein Geist, der nur Komplimente macht", "Die Nacht, in der die Chips alle waren", "Jemand hat im Aufzug ein Gespräch angefangen",
		"Eine Hand unterm Bett, es war die eigene", "Der Wecker klingelt, aber es ist Sonntag"] },
	{ "name": "lagerfeuer_gitarre_LIVE.mp4", "truth": "Die Gitarre brennt, das Lagerfeuer nicht", "art": "chicken", "bluffs": [
		"Ein Marshmallow fällt in Zeitlupe", "Alle kennen nur den Refrain", "Zwanzig Minuten Gitarre stimmen",
		"Es regnet, aber keiner gibt es zu", "Ein Waschbär übernimmt die zweite Stimme"] },
	{ "name": "erfindung_nr_48_streng_geheim.pdf", "truth": "Ein Löffel mit Rückspiegel", "art": "spoon", "bluffs": [
		"Socken, die sich gegenseitig suchen", "Ein Regenschirm für drinnen", "Ein Wecker, der sich entschuldigt",
		"Butter mit eingebautem Messer", "Ein Fahrrad, das nur rückwärts bremst"] },
	{ "name": "selfie_mit_huhn.jpg", "truth": "Nur das Huhn ist scharf zu sehen", "art": "chicken", "bluffs": [
		"Das Huhn hat das Foto selbst gemacht", "Ein Selfie mit leerem Teller", "Das Huhn trägt die bessere Frisur",
		"Eine Umarmung, der nur einer zugestimmt hat", "Zwei Hühner und ein verwirrter Bauer"] },
	{ "name": "einkaufsliste_ausfuehrlich.pdf", "truth": "Neunzig Seiten, auf jeder steht „Käse“", "art": "pizza", "bluffs": [
		"Eine Landkarte vom Supermarkt mit Fluchtwegen", "Ein Aufsatz über reife Bananen", "Nur Dinge, die es nicht gibt",
		"Eine Liste für eine sehr hungrige Giraffe", "Lauter Sachen, die schon im Schrank stehen"] },
	{ "name": "virus_scanner_gratis.exe", "truth": "Ein Programm, das bei jedem Klick laut niest", "art": "mug", "bluffs": [
		"Eine Uhr, die rückwärts läuft", "Ein Fenster, das nur „Gesundheit!“ sagt", "Es malt allen Ordnern Schnurrbärte",
		"Ein Tetraeder, der sich dreht, sonst nichts", "Es versteckt den Papierkorb und kichert"] },
	{ "name": "urlaub_tag1_bis_tag14.zip", "truth": "Vierzehn Fotos vom selben Frühstücksei", "art": "chicken", "bluffs": [
		"Ein Sandkorn in hoher Auflösung", "Nur Bilder vom Stau", "Lauter Sonnenuntergänge mit Daumen davor",
		"Das Hotelzimmer aus allen vier Ecken", "Ein Tagebuch, das am zweiten Tag aufhört"] },
	{ "name": "tanzkurs_lektion_1.gif", "truth": "Ein Kaktus wackelt genau einmal", "art": "cactus", "bluffs": [
		"Jemand rutscht in Endlosschleife aus", "Zwei linke Füße mit Pfeilen", "Eine Socke tanzt allein in der Trommel",
		"Ein Stuhl, der besser tanzt als der Lehrer", "Ein Moonwalk gegen die Wand"] },
	{ "name": "mathe_loesung_garantiert_richtig.png", "truth": "Ein sehr überzeugtes Fragezeichen", "art": "potato", "bluffs": [
		"Eine Zeichnung des Lehrers als Drache", "Die Zahl Sieben, dreimal unterstrichen", "Eine Rechnung, die in einem Rezept endet",
		"Das Wort „ungefähr“ in Schönschrift", "Der Lösungsweg eines anderen Fachs"] },
	{ "name": "drohnenflug_ueber_die_stadt.mp4", "truth": "Neun Sekunden Flug, dann eine Stunde Baumkrone", "art": "cloud", "bluffs": [
		"Eine Krähe übernimmt die Regie", "Nur der eigene Garten, aber dramatisch", "Der Pilot sucht laut fluchend die Fernbedienung",
		"Man sieht ausschließlich Wolken", "Eine Landung im Nudelsalat der Nachbarn"] },
	{ "name": "kuendigung_vielleicht.docx", "truth": "Acht Entwürfe und zum Schluss eine Urlaubsanfrage", "art": "brief", "bluffs": [
		"Ein Brief an die eigene Mikrowelle", "Nur die Anrede, seit vier Jahren", "Die Kündigung eines Sportstudios von 2011",
		"Ein Lob an die Kaffeemaschine", "Eine Bitte um einen Stuhl, der nicht quietscht"] },
	{ "name": "gespenst_im_flur_KEIN_FAKE.mp4", "truth": "Ein Bademantel auf einem Saugroboter", "art": "ghost", "bluffs": [
		"Eine Gardine bei offenem Fenster", "Der kleine Bruder mit Bettlaken", "Ein Luftballon vom letzten Geburtstag",
		"Das Gespenst fragt nach dem WLAN-Passwort", "Die Kamera filmt aus Versehen den Boden"] },
	{ "name": "weihnachtsgeschenke_2031.txt", "truth": "Für alle Socken, für sich selbst ein Hubschrauber", "art": "sock", "bluffs": [
		"Eine Wunschliste an den Osterhasen", "Lauter Gutscheine, die schon abgelaufen sind", "Nur der Satz „Dieses Jahr wirklich früher“",
		"Namen von Leuten, die Kerzen bekommen", "Eine Rangliste der schönsten Schleifen"] },
	{ "name": "entspannungsmusik_wald.wav", "truth": "Eine Motorsäge und dazu ein beleidigter Specht", "art": "chicken", "bluffs": [
		"Jemand isst direkt am Mikrofon Knäckebrot", "Ein Bach, der eindeutig ein Wasserhahn ist", "Vogelstimmen, von einem Mann nachgemacht",
		"Eine Mücke in bester Tonqualität", "Der Förster telefoniert mit seiner Mutter"] },
	{ "name": "fehler_404_mittagessen.log", "truth": "Der Lieferdienst hat bei den Nachbarn geklingelt", "art": "pizza", "bluffs": [
		"Der Kühlschrank meldet Selbstmitleid", "Das Tagebuch einer Mikrowelle", "Ein Nudelsieb hat die Verbindung verloren",
		"Dreißig Einträge, alle lauten „Hunger“", "Jemand hat die falsche Suppe aufgewärmt"] },
	{ "name": "bauanleitung_regal.pdf", "truth": "Schritt vier fehlt, und das Ergebnis ist ein Boot", "art": "fish", "bluffs": [
		"Nur Bilder, und alle stehen auf dem Kopf", "Eine Schraube, von allen Seiten gezeichnet", "Ein Regal für genau ein Buch",
		"Das Kleingedruckte ist die eigentliche Anleitung", "Eine Übersetzung aus dem Delfinischen"] },
	{ "name": "aquarium_livestream.mp4", "truth": "Der Fisch schaut den ganzen Tag zurück", "art": "fish", "bluffs": [
		"Ein leeres Glas mit Kies", "Eine Katze sitzt davor, man sieht nur sie", "Der Taucher aus Plastik kippt um",
		"Zwei Fische spielen Fangen, sehr langsam", "Ein Bildschirmschoner aus dem Jahr 1997"] },
	{ "name": "verschollen_im_moebelhaus.gpx", "truth": "Vier Stunden im Kreis, immer um dieselbe Lampe", "art": "gnome", "bluffs": [
		"Der direkte Weg zu den Hackbällchen", "Eine Route, die in einem Schrank endet", "Ein Umweg über drei Kinderzimmer",
		"Die Spur eines entlaufenen Einkaufswagens", "Ein Herz, aus Versehen gelaufen"] },
	{ "name": "gartenzwerg_ueberwachung_nacht3.avi", "truth": "Um 4:12 Uhr steht er plötzlich woanders", "art": "gnome", "bluffs": [
		"Der Zwerg gießt heimlich die Blumen", "Ein Igel klaut die Mütze", "Zwei Zwerge tauschen die Plätze",
		"Die Nachbarin winkt acht Minuten lang", "Eine Schnecke gewinnt das Rennen"] },
	{ "name": "stimmuebung_oper.mp3", "truth": "Jemand hat sich den kleinen Zeh gestoßen", "art": "mug", "bluffs": [
		"Tonleitern, bis die Nachbarn klopfen", "Eine Arie über kalten Kaffee", "Gurgeln in drei Sprachen",
		"Ein Hahn bekommt Gesangsunterricht", "Ein hohes C und zerbrechendes Geschirr"] },
	{ "name": "ordner_ohne_boden.rar", "truth": "Drei Millionen Dateien, alle heißen „Neu“", "art": "brief", "bluffs": [
		"Eine Datei, die beim Öffnen gähnt", "Der Papierkorb eines anderen Papierkorbs", "Verlorene Socken in digitaler Form",
		"Alle Fragen, die nie beantwortet wurden", "Ein Bild von einem Loch"] },
	{ "name": "banane_v2_verbessert.obj", "truth": "Dieselbe Banane, nur diesmal gerade", "art": "straight_banana", "bluffs": [
		"Eine Banane mit Griff", "Ein Bumerang, der sich verstellt", "Eine Gurke in Verkleidung",
		"Eine Banane mit Tragflächen", "Ein Mond, der falsch abgespeichert wurde"] },
	{ "name": "testament_goldfisch.txt", "truth": "Das Schloss im Aquarium geht an die Schnecke", "art": "fish", "bluffs": [
		"Er hat vergessen, was er schreiben wollte", "Lauter Luftblasen", "Eine Beschwerde über das Futter am Montag",
		"Der Wunsch nach einem größeren Glas", "Die Katze soll ausdrücklich nichts bekommen"] },
	{ "name": "vertrag_unbedingt_lesen_S1-280.pdf", "truth": "Auf Seite 214 steht ein gutes Suppenrezept", "art": "spoon", "bluffs": [
		"Eine Unterschrift, die wie ein Dino aussieht", "Seite eins in 280 verschiedenen Schriften", "Man hat ein halbes Karussell gekauft",
		"Ein Roman über einen Notar auf Reisen", "Lauter Fußnoten zu einer Fußnote"] },
]

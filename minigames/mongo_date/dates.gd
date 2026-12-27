extends RefCounted
## Die Date-Figuren von Mongo Date: Texte, Aussehen und der Plan einer Runde.
##
## Jede Figur hat:
##   id, name, title (Untertitel), color (Namensschild), greeting (Begrüßung),
##   questions: Fragen, aus denen pro Runde QUESTIONS_PER_DATE - 1 zufällig gezogen werden,
##   last: die Abschiedsfrage, sie kommt immer zum Schluss,
##   farewell: drei Schlusssätze [wenig, mittel, viele Herzen],
##   figure: Bauteile der Platzhalter-Figur (siehe date_figure.gd).
## Eine Frage ist { "q": Text, "a": [[Antwort, Herzen, Reaktion] × 4] }. Die Herzen der vier
## Antworten sind immer 3 (beste), 2 (gute), 1 (mittlere) und 0 (Troll-Antwort). Die
## Reihenfolge im Spiel wird gemischt.
##
## Inhaltsregel: Mongo Party ist ein öffentliches Partyspiel. Alles bleibt jugendfrei:
## absurd, lieb und ein bisschen romantisch, nie anzüglich.
##
## Andere Sprachen: locale/<Kennung>/content/mongo_date.json, der deutsche Text ist der Schlüssel. Nach jeder Änderung hier
## tools/sprachen_inhalte.py en mongo_date --schreiben und die neuen Einträge übersetzen; bis dahin steht dort Deutsch.

## Fragen pro Date in einer Runde (die letzte ist immer die Abschiedsfrage).
const QUESTIONS_PER_DATE := 6
## Herzen der vier Antworten einer Frage.
const POINTS: Array[int] = [3, 2, 1, 0]
## Ab so vielen Herzen gibt es den mittleren bzw. besten Schlusssatz.
const FAREWELL_MID := 8
const FAREWELL_HIGH := 14
## Längen, die noch in die Oberfläche passen.
const MAX_QUESTION := 150
const MAX_ANSWER := 72
const MAX_REACTION := 130
const MAX_LINE := 175
## Kennungen von Figuren, die nie gezogen werden. Zum Abschalten einer Figur (z. B. der Parodie auf eine reale Person für
## Steam) hier eintragen: ["bibi"]. Gilt für Server und Clients derselben Version. Ganz entfernen: Eintrag in DATES und
## seine Texte in locale/<Kennung>/content/mongo_date.json löschen.
const SWITCHED_OFF: Array[String] = []

const DATES: Array = [
	{
		"id": "toasti",
		"name": "Toasti",
		"title": "ein sprechender Toaster",
		"color": "#ffb35c",
		"greeting": "Hallo! Ich bin Toasti. Ich bin ein Toaster, aber innerlich bin ich ganz warm. Außen übrigens auch. Vorsicht, heiß!",
		"questions": [
			{ "q": "Was ist für dich das perfekte erste Date?", "a": [
				["Ein gemütliches Frühstück. Und du bist der Star.", 3, "Frühstück! Mein Herz springt raus wie eine Scheibe auf Stufe 5!"],
				["Ein Picknick im Park, mit Verlängerungskabel.", 2, "Du denkst an mein Kabel. Wie aufmerksam!"],
				["Irgendwas mit Essen, mir egal.", 1, "Hm. Etwas mehr Röstaroma hätte ich mir schon gewünscht."],
				["Baden gehen. Zusammen. Im See.", 0, "BADEN?! Ich bin ein Elektrogerät! Willst du mich loswerden?"],
			] },
			{ "q": "Ehrlich gesagt mache ich mir Sorgen wegen meiner Krümel. Stören dich Krümel?", "a": [
				["Krümel beweisen nur, dass du Gutes tust.", 3, "Oh … das hat noch nie jemand zu mir gesagt. Ich glühe."],
				["Ich hab einen Handstaubsauger. Kein Problem.", 2, "Praktisch und lösungsorientiert. Gefällt mir."],
				["Ein paar Krümel gehen schon.", 1, "Ein paar? Ich habe ungefähr vierhundert."],
				["Ich schüttle dich einfach kopfüber aus.", 0, "KOPFÜBER?! Mir wird schon beim Gedanken schwindelig."],
			] },
			{ "q": "Welche Stufe magst du am liebsten? Ich frage für meinen Drehknopf.", "a": [
				["Goldbraun. Wie dein Charakter.", 3, "Goldbraun! Du hast mich durchschaut, und zwar knusprig."],
				["Stufe 3, die goldene Mitte.", 2, "Vernünftig. Mit dir kann man Pläne schmieden."],
				["Ich esse Brot eigentlich lieber ungetoastet.", 1, "Ungetoastet … du bist ehrlich. Das tut ein bisschen weh."],
				["Stufe 9, bis der Rauchmelder singt.", 0, "Der Rauchmelder und ich hatten mal was. Es endete laut."],
			] },
			{ "q": "Mein Ex war ein Waffeleisen. Sehr gemustert. Bist du eifersüchtig?", "a": [
				["Nein. Ich mag dich genau so, wie du bist: ohne Muster.", 3, "Ohne Muster … ganz glatt. Du verstehst mich!"],
				["Ein bisschen, aber ich arbeite daran.", 2, "Ehrlichkeit! Das wärmt meine Heizdrähte."],
				["Waffeln sind halt schon lecker.", 1, "Ja. Ja, das sind sie. Danke, dass du mich daran erinnerst."],
				["Kann ich seine Nummer haben?", 0, "Ich glaube, du solltest lieber mit dem Waffeleisen ausgehen."],
			] },
			{ "q": "Wo siehst du uns in fünf Jahren?", "a": [
				["In einer kleinen Küche mit Blick auf den Garten.", 3, "Eine Küche mit Aussicht! Ich habe Tränen. Zum Glück keine aus Wasser."],
				["Beim Sonntagsfrühstück mit Marmelade.", 2, "Marmelade ist eine große Verpflichtung. Ich bin bereit."],
				["Keine Ahnung, ich plane nur bis morgen.", 1, "Bis morgen? Das ist ja nur ein Toastvorgang."],
				["Dich im Keller, mich mit einem neuen Toaster.", 0, "Ich … ich muss kurz abkühlen."],
			] },
			{ "q": "Ich habe dir ein Lied geschrieben. Es heißt „Pling!“. Gefällt es dir?", "a": [
				["Das schönste Pling, das ich je gehört habe.", 3, "PLING! Siehst du? Das war die Zugabe."],
				["Kurz, aber voller Gefühl.", 2, "Genau das wollte ich ausdrücken. Du hast ein Gehör für Kunst."],
				["Hat es noch eine zweite Strophe?", 1, "Die zweite Strophe ist auch „Pling!“. Aber leiser."],
				["Klingt wie meine Mikrowelle.", 0, "Vergleich mich nie wieder mit der Mikrowelle."],
			] },
			{ "q": "Wenn ich nachts allein in der Küche stehe: Wovon träume ich wohl?", "a": [
				["Von jemandem, der morgens extra früh aufsteht. Für dich.", 3, "Das bist du, oder? Sag, dass du das bist!"],
				["Vom perfekten Sandwich.", 2, "Ja! Zwei Scheiben, die sich gefunden haben. Wie romantisch."],
				["Von Strom?", 1, "Technisch richtig. Emotional ein wenig kühl."],
				["Davon, ein Föhn zu sein.", 0, "Woher weißt du das? Das ist mein dunkelstes Geheimnis!"],
			] },
		],
		"last": { "q": "Darf ich dir zum Abschied etwas schenken?", "a": [
			["Nur wenn ich dir eine Scheibe Zuneigung schenken darf.", 3, "Eine Scheibe Zuneigung! Ich werde rot. Also röter."],
			["Sehr gern, ich bin gespannt.", 2, "Hier: ein warmer Krümel. Er ist einzigartig, so wie du."],
			["Kommt drauf an, was es ist.", 1, "Es ist ein Krümel. Jetzt ist es irgendwie peinlich."],
			["Lieber Bargeld.", 0, "Ich bin ein Toaster. Ich habe nur Krümel und Gefühle."],
		] },
		"farewell": [
			"Zwischen uns hat es nicht gefunkt. Zum Glück, ich bin ja ein Elektrogerät.",
			"Das war nett! Melde dich, wenn du mal Hunger auf Gesellschaft hast.",
			"Das war das wärmste Date meines Lebens. Und ich bin ein TOASTER!",
		],
		"figure": {
			"eyes": [1.34, 0.26, 0.2, 0.12],
			"parts": [
				["cyl", "#7a5236", [0, 0.48, 0], [0.55, 0.96, 0.55]],
				["box", "#c9ced6", [0, 1.27, 0], [0.9, 0.6, 0.5]],
				["box", "#9aa1ab", [0, 0.99, 0], [0.94, 0.05, 0.54]],
				["box", "#2b2b30", [-0.18, 1.575, 0], [0.13, 0.02, 0.38]],
				["box", "#2b2b30", [0.18, 1.575, 0], [0.13, 0.02, 0.38]],
				["box", "#d9a25a", [-0.18, 1.65, 0], [0.1, 0.2, 0.34]],
				["box", "#d9a25a", [0.18, 1.62, 0], [0.1, 0.14, 0.34]],
				["box", "#26262b", [0.47, 1.34, 0], [0.06, 0.1, 0.14]],
				["box", "#3a3a40", [0, 1.14, 0.255], [0.16, 0.03, 0.02]],
			],
		},
	},
	{
		"id": "gurrlinde",
		"name": "Gurrlinde",
		"title": "eine Taube mit Lebenskrise",
		"color": "#9fb8d0",
		"greeting": "Gurr. Hallo. Ich bin Gurrlinde. Ich sitze seit drei Jahren auf derselben Statue und frage mich: Ist das alles?",
		"questions": [
			{ "q": "Glaubst du, eine Taube kann mehr sein als nur … eine Taube?", "a": [
				["Du kannst alles sein. Sogar eine Taube mit Träumen.", 3, "Eine Taube mit Träumen … das lasse ich mir auf die Feder sticken."],
				["Klar! Brieftauben haben auch Karriere gemacht.", 2, "Stimmt! Meine Tante hat mal einen Brief bis nach Bielefeld gebracht."],
				["Hm, eher nicht. Aber das ist okay.", 1, "Okay. Ich gurre dann mal still in mich hinein."],
				["Du könntest ein Huhn werden.", 0, "Ein HUHN? Ich habe eine Lebenskrise, keine Identitätskrise!"],
			] },
			{ "q": "Ich überlege, die Stadt zu verlassen. Wohin soll ich fliegen?", "a": [
				["Egal wohin, Hauptsache, ich darf mitkommen.", 3, "Du würdest mit mir fliegen? Ganz ohne Flügel? Gurr!"],
				["Ans Meer. Möwen sind auch nur Tauben im Urlaub.", 2, "Möwen im Urlaub … das erklärt so einiges."],
				["Aufs Land, da gibt es Körner.", 1, "Körner. Ja. Ich hatte auf etwas Tieferes gehofft."],
				["Zurück in den Taubenschlag deiner Eltern.", 0, "Zurück zu Mama? Mit drei Jahren? Das ist bei Tauben quasi Rente!"],
			] },
			{ "q": "Was hältst du von Brotkrumen als Liebesbeweis?", "a": [
				["Ich backe dir lieber ein ganzes Brot.", 3, "Ein GANZES Brot? Für mich allein? Ich muss mich setzen. Ich sitze schon."],
				["Krumen sind ein guter Anfang.", 2, "Ein guter Anfang. Ich mag Leute, die in Etappen denken."],
				["Ist das nicht ein bisschen wenig?", 1, "Für dich vielleicht. Für mich ist das ein Festmahl."],
				["Ich esse meine Brötchen immer ganz auf.", 0, "Das ist das Egoistischste, was ich je gehört habe."],
			] },
			{ "q": "Manchmal nicke ich beim Laufen mit dem Kopf. Findest du das komisch?", "a": [
				["Ich finde, du hast einfach Rhythmus im Blut.", 3, "Rhythmus! Ich habe es immer gewusst. Ich bin eine Künstlerin."],
				["Jeder hat seine Eigenheiten.", 2, "Weise Worte. Du nickst ja auch gerade. Ah nein, das war ich."],
				["Ein bisschen schon, ehrlich gesagt.", 1, "Hmpf. Ehrlich ist gut. Zu ehrlich ist hmpf."],
				["Ich dachte, du hörst heimlich Musik.", 0, "Es gibt keine Kopfhörer für Tauben! Verspotte mich nicht!"],
			] },
			{ "q": "Was würdest du tun, wenn ich mich einfach auf deine Schulter setze?", "a": [
				["Ganz still halten, damit du bleibst.", 3, "Gurrrr. Das ist das Romantischste seit der Erfindung der Statue."],
				["Dich durch die Stadt tragen wie eine Königin.", 2, "Eine Königin der Lüfte, zu Fuß getragen. Ironisch, aber schön."],
				["Fragen, ob du noch lange bleibst.", 1, "Ich verstehe den Hinweis. Ich bin ja nicht von gestern. Nur von vorgestern."],
				["Wild mit den Armen wedeln.", 0, "Das machen alle! Warum machen das alle?!"],
			] },
			{ "q": "Meine Therapeutin ist eine Eule. Sie sagt immer nur „Huhu“. Hilft das?", "a": [
				["Vielleicht meint sie: Huhu, du bist nicht allein.", 3, "Oh. OH. Ich muss sie nächste Woche ganz anders ansehen."],
				["Manchmal reicht es, dass jemand zuhört.", 2, "Du klingst wie jemand, der gut zuhört. Gurr."],
				["Wechsle vielleicht die Therapeutin.", 1, "Aber sie ist die Einzige, die nachts Termine hat."],
				["Huhu.", 0, "Fängst du jetzt auch noch an?"],
			] },
			{ "q": "Was ist deine Lieblingsstatue? Ich möchte deinen Geschmack kennenlernen.", "a": [
				["Ab heute jede, auf der du sitzt.", 3, "Jede, auf der ich sitze! Das sind … das sind ganz schön viele!"],
				["Ein Reiterstandbild. Viel Platz für zwei.", 2, "Viel Platz für zwei. Du denkst praktisch und romantisch."],
				["Ich achte nicht so auf Statuen.", 1, "Du schaust nie nach oben? Dann hast du mich jahrelang übersehen."],
				["Die ohne Tauben drauf.", 0, "Autsch. Mitten ins Federkleid."],
			] },
		],
		"last": { "q": "Wenn wir zusammen wären, wie würdest du mich nennen?", "a": [
			["Mein kleiner Sonnenflügel.", 3, "Sonnenflügel! Das erzähle ich sofort allen Spatzen."],
			["Gurri.", 2, "Gurri … schlicht, aber zärtlich. Ich nehme es."],
			["Einfach Gurrlinde. Ist doch ein schöner Name.", 1, "Stimmt. Meine Eltern hatten Geschmack. Und wenig Fantasie."],
			["Ratte der Lüfte.", 0, "Das hat mir schon ein Kind am Bahnhof gesagt. Von dir hätte ich mehr erwartet."],
		] },
		"farewell": [
			"Ich fliege jetzt. Allein. In den Sonnenuntergang. Gurr.",
			"Du warst ein guter Zuhörer. Vielleicht sieht man sich auf dem Marktplatz.",
			"Meine Lebenskrise ist vorbei! Ich habe einen Sinn gefunden: dich. Gurr!",
		],
		"figure": {
			"eyes": [1.47, 0.27, 0.17, 0.09],
			"parts": [
				["cyl", "#7a5236", [0, 0.35, 0], [0.55, 0.7, 0.55]],
				["sphere", "#8d95a3", [0, 0.98, 0], [0.6, 0.6, 0.75]],
				["sphere", "#5f8f7a", [0, 1.24, 0.06], [0.4, 0.26, 0.4]],
				["sphere", "#9aa2b0", [0, 1.45, 0.1], [0.36, 0.36, 0.36]],
				["cone", "#e0a040", [0, 1.42, 0.33], [0.09, 0.16, 0.09], [90, 0, 0]],
				["sphere", "#6f7785", [-0.31, 1.0, -0.02], [0.12, 0.38, 0.55]],
				["sphere", "#6f7785", [0.31, 1.0, -0.02], [0.12, 0.38, 0.55]],
				["box", "#6f7785", [0, 0.92, -0.45], [0.35, 0.05, 0.3], [-20, 0, 0]],
				["sphere", "#e07050", [-0.12, 0.72, 0.12], [0.1, 0.05, 0.18]],
				["sphere", "#e07050", [0.12, 0.72, 0.12], [0.1, 0.05, 0.18]],
			],
		},
	},
	{
		"id": "karl_heinz",
		"name": "Karl-Heinz",
		"title": "ein Kaktus mit weichem Kern",
		"color": "#7ccf6a",
		"greeting": "Moin. Karl-Heinz. Kaktus. Ich würde dir ja die Hand geben, aber das endet meistens mit einem Pflaster.",
		"questions": [
			{ "q": "Alle sagen, ich sei stachelig. Was meinst du?", "a": [
				["Stacheln schützen nur ein sehr weiches Herz.", 3, "Woher weißt du das? Hat dir das mein Gärtner erzählt?"],
				["Ein bisschen stachelig ist doch spannend.", 2, "Spannend. So hat mich noch keiner genannt. Nur „Aua“."],
				["Man gewöhnt sich bestimmt dran.", 1, "Bestimmt. Nach ein, zwei Pflastern."],
				["Ich hab extra Grillhandschuhe mitgebracht.", 0, "Grillhandschuhe! Zu einem ersten Date! Unverschämt. Und clever."],
			] },
			{ "q": "Wie oft sollte man sich nach einem Date melden? Ich gieße mich nur alle drei Wochen.", "a": [
				["So oft, dass du nie austrocknest.", 3, "Nie austrocknen … Ich spüre, wie ich ein bisschen blühe."],
				["Einmal pro Woche, damit es spannend bleibt.", 2, "Ausgewogen. Wie ein guter Kakteendünger."],
				["Wenn ich dran denke.", 1, "Ich kannte mal jemanden, der „wenn ich dran denke“ gesagt hat. Ich habe drei Sommer überlebt."],
				["Jeden Tag mit fünf Litern Wasser!", 0, "FÜNF LITER? Willst du mich ertränken? Ich komme aus der Wüste!"],
			] },
			{ "q": "Ich wünsche mir so sehr eine Umarmung. Was machen wir da?", "a": [
				["Wir umarmen uns mit Worten. Ich fang an: Du bist toll.", 3, "Das … das war die schönste Umarmung, die nicht wehgetan hat."],
				["Ich umarme dich ganz vorsichtig, mit Kissen dazwischen.", 2, "Ein Kissen! Die Lösung, nach der die Wissenschaft gesucht hat."],
				["Wir könnten uns zuwinken.", 1, "Winken. Wie zwei Schiffe in der Nacht. Stachelige Schiffe."],
				["Ich drück dich einfach, wird schon gehen.", 0, "NEIN! Halt! Denk an deine Arme! Und an meine Stacheln!"],
			] },
			{ "q": "Was ist dein Lieblingsort? Meiner ist die Fensterbank.", "a": [
				["Ab heute auch die Fensterbank, neben dir.", 3, "Neben mir! Mit Südblick! Du weißt, wie man einen Kaktus glücklich macht."],
				["Eine sonnige Terrasse.", 2, "Sonnig. Gute Antwort. Sehr gute Antwort."],
				["Mein Sofa.", 1, "Das Sofa. Da ist es dunkel. Ich verstehe dich nicht, aber ich respektiere dich."],
				["Der Komposthaufen.", 0, "Darüber machen wir keine Witze."],
			] },
			{ "q": "Ich blühe nur einmal im Jahr. Was machst du, wenn es so weit ist?", "a": [
				["Den ganzen Tag neben dir sitzen und staunen.", 3, "Den ganzen Tag? Ich glaube, ich blühe schon ein bisschen. Nur vom Zuhören."],
				["Ein Foto machen und es einrahmen.", 2, "Ein Foto! Endlich ein Bild von mir ohne Schrankwand im Hintergrund."],
				["Mir einen Wecker stellen.", 1, "Einen Wecker. Für das wichtigste Ereignis meines Jahres. Nun gut."],
				["Die Blüte pflücken und verschenken.", 0, "PFLÜCKEN?! Das ist, als würde ich dir die Frisur klauen!"],
			] },
			{ "q": "Mein Vater war ein Kaktus, meine Mutter ein Igel. Stört dich das?", "a": [
				["Im Gegenteil, du hast das Beste aus beiden Welten.", 3, "Das Beste aus beiden Welten! Ich ruf gleich Mama an!"],
				["Familie sucht man sich nicht aus.", 2, "Stimmt. Und Mama ist sehr lieb. Nur nicht sehr kuschelig."],
				["Das erklärt einiges.", 1, "Was soll das denn heißen? Na gut, es erklärt einiges."],
				["Ist das biologisch überhaupt möglich?", 0, "Wir sind in einem Partyspiel. Hier ist alles möglich."],
			] },
			{ "q": "Was ist für dich die wichtigste Eigenschaft bei einem Partner?", "a": [
				["Eine raue Schale und ein sanfter Kern.", 3, "Ein sanfter Kern! Du hast mich mit einem Satz beschrieben."],
				["Geduld. Viel Geduld.", 2, "Da passe ich: Ich wachse zwei Zentimeter pro Jahr."],
				["Dass er schön weich ist.", 1, "Oh. Ah. Hm. Dann wird das hier vermutlich schwierig."],
				["Dass er nicht pikst.", 0, "Ich glaube, du bist beim falschen Date."],
			] },
		],
		"last": { "q": "Zum Abschied: Darf ich dir einen Ableger schenken?", "a": [
			["Ich werde ihn pflegen wie einen Schatz.", 3, "Pass gut auf Klein-Karl auf. Er hat meine Augen. Sinngemäß."],
			["Sehr gern, ich hab noch Platz am Fenster.", 2, "Ein Platz am Fenster. Mehr will man doch nicht im Leben."],
			["Ich vergesse aber immer das Gießen.", 1, "Dann ist er bei dir ja perfekt aufgehoben. Kakteen lieben Vergesslichkeit."],
			["Kann man den essen?", 0, "Man kann. Man SOLLTE aber nicht!"],
		] },
		"farewell": [
			"Ich glaube, du bist eher ein Rosen-Typ. Ist okay. Pieks.",
			"Das war nett. Für einen Kaktus fast schon gesellig.",
			"Ich glaube, ich blühe gerade. Außer der Reihe! Das ist alles deine Schuld!",
		],
		"figure": {
			"eyes": [1.36, 0.25, 0.15, 0.1],
			"parts": [
				["cyl", "#c0643c", [0, 0.3, 0], [0.62, 0.6, 0.62]],
				["cyl", "#a8532f", [0, 0.6, 0], [0.7, 0.1, 0.7]],
				["sphere", "#4f9a4a", [0, 1.15, 0], [0.52, 1.2, 0.52]],
				["sphere", "#4f9a4a", [-0.26, 1.0, 0], [0.32, 0.16, 0.16]],
				["sphere", "#4f9a4a", [-0.4, 1.17, 0], [0.18, 0.44, 0.18]],
				["sphere", "#4f9a4a", [0.26, 1.18, 0], [0.32, 0.16, 0.16]],
				["sphere", "#4f9a4a", [0.4, 1.33, 0], [0.18, 0.4, 0.18]],
				["sphere", "#ff6fa8", [0, 1.76, 0], [0.24, 0.12, 0.24]],
				["sphere", "#ffd84a", [0, 1.8, 0], [0.09, 0.07, 0.09]],
				["sphere", "#e8f0c0", [-0.14, 0.95, 0.22], [0.04, 0.04, 0.04]],
				["sphere", "#e8f0c0", [0.12, 1.05, 0.23], [0.04, 0.04, 0.04]],
				["sphere", "#e8f0c0", [0.05, 0.85, 0.24], [0.04, 0.04, 0.04]],
				["box", "#2f5a2c", [0, 1.22, 0.255], [0.12, 0.025, 0.02]],
			],
		},
	},
	{
		"id": "wilma",
		"name": "Wilma",
		"title": "eine launische Regenwolke",
		"color": "#bcd6ff",
		"greeting": "Hallöchen! Ich bin Wilma, eine Wolke. Wenn ich mich freue, scheint die Sonne. Wenn nicht … nimm lieber einen Schirm mit.",
		"questions": [
			{ "q": "Was ist dein Lieblingswetter?", "a": [
				["Das Wetter, das du gerade machst.", 3, "Oh! Siehst du den Regenbogen? Der ist für dich."],
				["Sonne mit ein paar Schäfchenwolken.", 2, "Schäfchenwolken sind meine Cousinen! Du kennst meine Familie!"],
				["Bewölkt, aber trocken.", 1, "Bewölkt, aber trocken. Das ist mein Montag."],
				["Strahlend blauer Himmel, ganz ohne Wolken.", 0, "Ohne Wolken? OHNE MICH? *nieselt beleidigt*"],
			] },
			{ "q": "Ich bin ziemlich nah am Wasser gebaut. Ist das schlimm?", "a": [
				["Gefühle zeigen ist mutig. Und ich hab einen Schirm.", 3, "Mutig und vorbereitet! Ich könnte vor Glück regnen. Nur ein bisschen."],
				["Ach was, die Blumen freuen sich doch.", 2, "Stimmt! Jedes Gänseblümchen ist mein Fan."],
				["Kommt drauf an, wie oft.", 1, "So drei- bis viermal am Tag. Plus Gewitter am Wochenende."],
				["Ich hab gerade frische Schuhe an.", 0, "Jetzt nicht mehr. *plitsch*"],
			] },
			{ "q": "Ich schwebe am liebsten herum. Was hältst du von Bodenständigkeit?", "a": [
				["Mit dir würde ich gern mal abheben.", 3, "Wir schweben zusammen! Ich baue dir eine kleine Wolkenbank."],
				["Einer von uns muss ja die Miete zahlen.", 2, "Ha! Wolken zahlen keine Miete. Aber ich mag deinen Humor."],
				["Ich mag eher feste Pläne.", 1, "Feste Pläne. Ich habe nicht mal eine feste Form."],
				["Du solltest dir mal einen richtigen Job suchen.", 0, "Ich BEWÄSSERE GANZE LANDSTRICHE!"],
			] },
			{ "q": "Siehst du in mir eher einen Hasen oder einen Drachen?", "a": [
				["Ich sehe eine wunderschöne Wolke. Mit einem Herz drin.", 3, "Ein Herz! Ab jetzt forme ich mich nur noch so!"],
				["Einen Drachen, mutig und frei.", 2, "Rawr! Also, wolkig-rawr."],
				["Einen Hasen, glaube ich.", 1, "Ein Hase. Süß, aber ich hatte auf Majestät gehofft."],
				["Eine Socke.", 0, "Eine SOCKE? Jetzt ziehe ich mich zusammen. Gewitterwarnung!"],
			] },
			{ "q": "Wie würdest du ein Gewitter mit mir verbringen?", "a": [
				["Unter einer Decke mit Kakao, und ich zähle deine Blitze.", 3, "Du zählst meine Blitze! Romantischer war nur das letzte Polarlicht."],
				["Mit Gummistiefeln in die Pfützen springen.", 2, "Pfützenspringen! Endlich würdigt jemand meine Arbeit."],
				["Drinnen bleiben und abwarten.", 1, "Abwarten. Und Tee trinken. Ohne mich."],
				["Ich schalte den Wetterbericht um.", 0, "Man kann mich nicht umschalten! Ich bin live!"],
			] },
			{ "q": "Ich ziehe bald weiter Richtung Osten. Würdest du mir folgen?", "a": [
				["Ich laufe unter dir her, bis ans Ende der Welt.", 3, "Bis ans Ende der Welt! Dann regne ich dir nur ganz sanft auf den Kopf."],
				["Ich schreib dir jeden Tag eine Postkarte.", 2, "Postkarten! Adresse: Himmel, ganz oben links."],
				["Kommt auf das Zugticket an.", 1, "Die Romantik scheitert immer an Zugtickets."],
				["Gute Reise, bis dann!", 0, "Wie bitte?! *Donnergrollen*"],
			] },
			{ "q": "Magst du lieber Schnee, Regen oder Hagel?", "a": [
				["Schnee. Dann bauen wir einen Schneemann, der aussieht wie du.", 3, "Ein Schneemann, der aussieht wie ich? Also ein Schneewölkchen? Hach!"],
				["Einen warmen Sommerregen.", 2, "Warmer Sommerregen ist meine Spezialität. Ich zeig ihn dir mal."],
				["Am liebsten nichts davon.", 1, "Nichts. Dann bin ich ja quasi arbeitslos."],
				["Hagel. Ich mag es laut.", 0, "Hagel ist meine wütende Phase. Willst du mich wütend sehen?"],
			] },
		],
		"last": { "q": "Wenn ich mich irgendwann auflöse, wirst du mich vermissen?", "a": [
			["Ich würde jeden Tag in den Himmel schauen und dich suchen.", 3, "*schnief* Das ist Freudenregen. Nicht weggehen!"],
			["Natürlich, du bist einzigartig.", 2, "Einzigartig. Wie jede Schneeflocke. Und jede Wolke. Und ich."],
			["Ein bisschen, bestimmt.", 1, "Ein bisschen. Wie man einen alten Regenschirm vermisst."],
			["Dann ist endlich mal schönes Wetter.", 0, "Ich gehe jetzt. Und regne auf dein Fahrrad."],
		] },
		"farewell": [
			"Ich bin dann mal weg. Wetteraussicht für dich: trüb.",
			"Heiter bis wolkig! Das war ein schönes Date.",
			"Sonne, Regenbogen, alles auf einmal! Das war das schönste Wetter meines Lebens!",
		],
		"figure": {
			"eyes": [1.38, 0.31, 0.2, 0.11],
			"blush": true,
			"bob": 0.06,
			"parts": [
				["sphere", "#f4f6fb", [0, 1.35, 0], [0.85, 0.7, 0.62]],
				["sphere", "#eef1f8", [-0.44, 1.2, 0], [0.55, 0.46, 0.5]],
				["sphere", "#eef1f8", [0.44, 1.2, 0], [0.55, 0.46, 0.5]],
				["sphere", "#f8f9fd", [-0.18, 1.64, 0], [0.46, 0.4, 0.45]],
				["sphere", "#f8f9fd", [0.22, 1.6, 0], [0.52, 0.42, 0.45]],
				["cone", "#6aa8e8", [-0.22, 0.86, 0.05], [0.06, 0.12, 0.06], [180, 0, 0]],
				["cone", "#6aa8e8", [0.14, 0.72, 0.0], [0.06, 0.12, 0.06], [180, 0, 0]],
				["cone", "#6aa8e8", [0.32, 0.92, 0.04], [0.06, 0.12, 0.06], [180, 0, 0]],
				["box", "#7a7f90", [0, 1.22, 0.31], [0.14, 0.03, 0.02]],
			],
		},
	},
	{
		"id": "schnecko",
		"name": "Sir Schnecko",
		"title": "ein Schneckenadliger mit Monokel",
		"color": "#e0c48a",
		"greeting": "Gestatten … Sir … Schnecko. Ich bin … vor drei Wochen … losgekrochen … um pünktlich … zu sein.",
		"questions": [
			{ "q": "Ich gestehe … ich bin etwas … langsam. Stört dich das?", "a": [
				["Mit dir genieße ich jeden Augenblick doppelt so lange.", 3, "Doppelt … so lange! Du sprichst … meine … Sprache!"],
				["Langsam ist das neue Schnell.", 2, "Ein Motto! Ich lasse es … in mein … Haus … gravieren."],
				["Solange du zum Essen pünktlich bist.", 1, "Dann bestelle … ich am besten … gestern."],
				["Ich hab dir einen Skateboard-Gutschein mitgebracht.", 0, "Ein … Skateboard?! Ich bin … ein … Gentleman!"],
			] },
			{ "q": "Wie gefällt dir … mein Haus? Ich trage es … immer bei mir.", "a": [
				["Das schönste Haus der Stadt. Und barrierefrei.", 3, "Barrierefrei! Endlich … erkennt jemand … die Architektur!"],
				["Praktisch, nie wieder Miete.", 2, "Ganz recht. Ich bin … wohlhabend … dank Eigenheim."],
				["Ein bisschen eng, oder?", 1, "Gemütlich … heißt das. Ge-müt-lich."],
				["Darf ich da mal reinschauen?", 0, "Höchst … ungehörig! Man schaut … keinem Gentleman … ins Haus!"],
			] },
			{ "q": "Welchen Tee bevorzugst du … zum Salat?", "a": [
				["Kamille, damit wir in Ruhe plaudern können.", 3, "Ka … mil … le! Exzellent! Wir haben … ja Zeit."],
				["Pfefferminze, schön frisch.", 2, "Frisch … wie ein Salatblatt … im Morgentau."],
				["Ich trinke eigentlich Kaffee.", 1, "Kaffee … macht nervös. Ich hatte einmal … einen Schluck. Damals."],
				["Einen Energydrink!", 0, "Einen … was? Das klingt … nach Hast!"],
			] },
			{ "q": "Man sagt mir nach … ich hinterlasse … eine glänzende Spur. Was denkst du?", "a": [
				["Du hinterlässt Eindruck, wo immer du hinkriechst.", 3, "Eindruck! Ich glänze … gerade … ein bisschen mehr."],
				["So findet man dich immer wieder. Das ist doch schön.", 2, "In der Tat. Verlaufen … habe ich mich … nie."],
				["Ich hoffe, die geht wieder ab.", 1, "Mit etwas … Geduld … und Seife."],
				["Ich bin vorhin drauf ausgerutscht.", 0, "Ich bitte … vielmals … um Verzeihung … und gehe jetzt. Langsam."],
			] },
			{ "q": "Wohin sollte … unsere erste … gemeinsame Reise gehen?", "a": [
				["Einmal quer durch den Garten. Wir haben ja Zeit.", 3, "Quer durch … den Garten! Die Weltreise … meiner Träume!"],
				["Zu einem schönen Salatbeet.", 2, "Ein Salatbeet … die Toskana … der Schnecken."],
				["Reise? Wir kennen uns seit zehn Minuten.", 1, "Zehn Minuten … sind für mich … fast eine Saison."],
				["Ins Feinschmecker-Restaurant in Frankreich.", 0, "FRANKREICH?! Da … stehen … meine Cousins … auf der Karte!"],
			] },
			{ "q": "Ich schreibe Gedichte. Möchtest du eines hören? Es ist … kurz.", "a": [
				["Sehr gern. Ich habe den ganzen Abend Zeit.", 3, "„Blatt.“ … Danke. Es hat mich … vier Jahre … gekostet."],
				["Ja, ich liebe kurze Gedichte!", 2, "„Blatt.“ … Es geht … um ein … Blatt."],
				["Wie kurz ist kurz?", 1, "Ein Wort. Aber ich sage es … sehr … langsam."],
				["Kannst du's mir schicken?", 0, "Per Schneckenpost? Ankunft … in etwa … zwölf Jahren."],
			] },
			{ "q": "Was ist … deiner Meinung nach … das Geheimnis einer guten Beziehung?", "a": [
				["Sich Zeit füreinander nehmen. Viel Zeit.", 3, "Zeit! Davon habe … ich reichlich! Wir passen … zusammen!"],
				["Gemeinsam über kleine Dinge lachen.", 2, "Kleine Dinge … wie Erbsen. Ha. Ha. Ha."],
				["Getrennte Badezimmer.", 1, "Ich habe … gar keins. Ein Problem … weniger."],
				["Immer schön Gas geben!", 0, "Gas … geben. Mir wird … schwindelig."],
			] },
		],
		"last": { "q": "Darf ich dich … zum Abschied … nach Hause begleiten?", "a": [
			["Gern, und wenn es bis nächsten Dienstag dauert.", 3, "Dienstag … klingt machbar. Ich nehme … deinen Arm."],
			["Nur bis zur nächsten Ecke, das reicht mir schon.", 2, "Die nächste Ecke … erreichen wir … in zwei Stunden. Herrlich."],
			["Ich nehme lieber den Bus.", 1, "Der Bus. Immer … dieser Bus."],
			["Ich jogge vor, du kommst nach.", 0, "Jog … gen. Ich sehe … nur noch … eine Staubwolke."],
		] },
		"farewell": [
			"Ich … glaube … wir passen … nicht zusammen. Leb wohl. Ich bin … gleich weg. Bald.",
			"Ein angenehmer … Abend. Ich melde mich. Spätestens … im Frühling.",
			"Das war … das beste Date … meines Lebens! Und das war … lang!",
		],
		"figure": {
			"eyes": [1.53, 0.43, 0.24, 0.1],
			"parts": [
				["cyl", "#7a5236", [0, 0.27, 0], [0.6, 0.54, 0.6]],
				["sphere", "#c9b48a", [0, 0.68, 0.08], [0.46, 0.3, 0.95]],
				["sphere", "#c9b48a", [0, 1.0, 0.36], [0.3, 0.56, 0.3]],
				["sphere", "#9b5d35", [0, 1.02, -0.18], [0.42, 0.74, 0.72]],
				["sphere", "#c08050", [-0.2, 1.04, -0.18], [0.04, 0.42, 0.4]],
				["sphere", "#c08050", [0.2, 1.04, -0.18], [0.04, 0.42, 0.4]],
				["cyl", "#c9b48a", [-0.12, 1.38, 0.4], [0.04, 0.3, 0.04], [0, 0, 12]],
				["cyl", "#c9b48a", [0.12, 1.38, 0.4], [0.04, 0.3, 0.04], [0, 0, -12]],
				["torus", "#d4af37", [0.12, 1.53, 0.5], [0.17, 0.03, 0.17], [90, 0, 0]],
				["cyl", "#222228", [0, 1.29, 0.38], [0.3, 0.03, 0.3]],
				["cyl", "#222228", [0, 1.39, 0.38], [0.18, 0.18, 0.18]],
				["box", "#5a3a20", [0, 1.07, 0.52], [0.2, 0.04, 0.03]],
			],
		},
	},
	{
		"id": "dr_ananas",
		"name": "Dr. Ananas",
		"title": "eine Ananas mit Doktortitel",
		"color": "#ffd34d",
		"greeting": "Guten Abend. Ich bin Dr. Ananas. Bevor wir anfangen: Wie fühlen Sie sich heute? Und warum?",
		"questions": [
			{ "q": "Erzählen Sie mir von Ihrer Kindheit. Waren Sie ein glückliches Obst?", "a": [
				["Ich war glücklich. Aber heute bin ich es noch mehr.", 3, "Interessant. Sehr interessant. Ich notiere: „charmant“."],
				["Ich war eher so ein Gemüsetyp.", 2, "Gemüse! Das arbeiten wir in der nächsten Sitzung auf."],
				["Ich bin kein Obst.", 1, "Das sagen alle am Anfang."],
				["Mein Lieblingsessen ist Pizza Hawaii.", 0, "Wir … beenden die Sitzung für heute."],
			] },
			{ "q": "Viele finden mich von außen zu stachelig. Was sehen Sie in mir?", "a": [
				["Eine Krone. Sie sind eindeutig königlich.", 3, "Eine Krone! Das deckt sich hervorragend mit meinem Selbstbild."],
				["Süß und saftig im Inneren.", 2, "Sie haben gut zugehört. Und sind vermutlich hungrig."],
				["Ehrlich? Einen gesunden Snack.", 1, "Ich bin VIEL mehr als ein Snack. Ich habe drei Bücher geschrieben."],
				["Einen Tannenzapfen im Urlaub.", 0, "Ein Tannenzapfen?! Das ist eine Beleidigung für zwei Arten."],
			] },
			{ "q": "Was ist Ihre größte Angst?", "a": [
				["Dass dieses Date zu schnell vorbei ist.", 3, "Oh. Das steht so nicht in meinen Unterlagen. Aber es gefällt mir."],
				["Spinnen, ganz klassisch.", 2, "Klassisch, ehrlich, nachvollziehbar. Sehr gesund."],
				["Ich habe keine Angst.", 1, "Verdrängung. Typischer Fall."],
				["Obstsalat.", 0, "Ich … brauche jetzt selbst eine Sitzung."],
			] },
			{ "q": "Wie gehen Sie mit Streit um?", "a": [
				["Zuhören, offen reden und danach Kuchen backen.", 3, "Lehrbuchmäßig! Aber bitte keinen Ananaskuchen."],
				["Erst kurz spazieren gehen, dann reden.", 2, "Ein gesunder Abstand. Ausgezeichnet."],
				["Ich ignoriere ihn, bis er weg ist.", 1, "Hm. Notiert. Unterstrichen. Zweimal."],
				["Ich werfe mit Obst.", 0, "Mit OBST? Das ist in meinen Kreisen ein Kapitalverbrechen."],
			] },
			{ "q": "Wenn Sie ein Möbelstück wären, welches?", "a": [
				["Ein Sofa, auf dem man sich wohlfühlt. Wie bei Ihnen.", 3, "Ein Sofa wie in meiner Praxis! Sie verstehen meine Arbeit!"],
				["Ein gemütlicher Sessel.", 2, "Gemütlich und tragend. Ein guter Charakterzug."],
				["Ein Schrank. Viel Stauraum.", 1, "Viel Stauraum. Sie verbergen etwas, nicht wahr?"],
				["Ein Mixer.", 0, "Ein Mixer ist KEIN Möbelstück. Und er ist mein Erzfeind."],
			] },
			{ "q": "Was denken Sie, wenn Sie mich ansehen?", "a": [
				["Dass Sie die klügste Frucht sind, die ich kenne.", 3, "Die klügste Frucht! Ich werde rot. Also, noch gelber."],
				["Dass Ihnen die Brille hervorragend steht.", 2, "Danke. Sie ist aus echtem Fensterglas."],
				["An Urlaub.", 1, "Urlaub. Mit mir? Oder von mir? Sagen Sie es nicht."],
				["Dass ich Hunger habe.", 0, "SICHERHEITSDIENST!"],
			] },
			{ "q": "Haben Sie Hobbys? Ich sammle Gefühle.", "a": [
				["Ich sammle schöne Momente. Dieser kommt ganz nach oben.", 3, "Ganz nach oben! Ich bin sprachlos. Das passiert mir sonst nur bei Zitronen."],
				["Ich lese gern, am liebsten Ratgeber.", 2, "Ratgeber! Ich habe drei geschrieben. Möchten Sie eine Widmung?"],
				["Ich schaue Serien.", 1, "Welche? Nein, sagen Sie nichts. Ich ahne es."],
				["Ich sammle Dosenananas.", 0, "Das … das sind meine Verwandten. In Dosen."],
			] },
		],
		"last": { "q": "Zum Schluss: Möchten Sie einen zweiten Termin?", "a": [
			["Unbedingt. Und diesmal lade ich Sie ein. Ohne Obst.", 3, "Ohne Obst! Sie haben aus der Sitzung gelernt. Ich bin stolz auf Sie."],
			["Gern, ich fühle mich schon viel besser.", 2, "Wunderbar. Ich trage es in den Kalender ein. Unter „Herz“."],
			["Muss ich das bezahlen?", 1, "Die erste Sitzung ist umsonst. Die zweite kostet ein Lächeln."],
			["Nur wenn es danach Fruchtsaft gibt.", 0, "Ich überweise Sie an einen Kollegen. Einen Kaktus."],
		] },
		"farewell": [
			"Meine Diagnose: Wir sind nicht kompatibel. Gute Besserung!",
			"Ein vielversprechender Fall. Ich meine: ein vielversprechendes Date.",
			"Meine Diagnose: akutes Herzklopfen. Bei mir! Höchst unprofessionell. Und wunderbar.",
		],
		"figure": {
			"eyes": [1.35, 0.32, 0.24, 0.1],
			"parts": [
				["cyl", "#7a5236", [0, 0.38, 0], [0.55, 0.76, 0.55]],
				["sphere", "#e8b234", [0, 1.22, 0], [0.64, 0.9, 0.64]],
				["sphere", "#c08a20", [-0.18, 1.06, 0.26], [0.06, 0.06, 0.04]],
				["sphere", "#c08a20", [0.16, 0.98, 0.27], [0.06, 0.06, 0.04]],
				["sphere", "#c08a20", [0.0, 1.12, 0.31], [0.06, 0.06, 0.04]],
				["sphere", "#c08a20", [0.27, 1.2, 0.18], [0.06, 0.06, 0.04]],
				["cone", "#3f8f3a", [0, 1.8, 0], [0.13, 0.42, 0.13]],
				["cone", "#3f8f3a", [-0.1, 1.75, 0], [0.12, 0.36, 0.12], [0, 0, 30]],
				["cone", "#3f8f3a", [0.1, 1.75, 0], [0.12, 0.36, 0.12], [0, 0, -30]],
				["cone", "#47a041", [0, 1.75, -0.1], [0.12, 0.34, 0.12], [-30, 0, 0]],
				["torus", "#26262b", [-0.12, 1.35, 0.36], [0.18, 0.03, 0.18], [90, 0, 0]],
				["torus", "#26262b", [0.12, 1.35, 0.36], [0.18, 0.03, 0.18], [90, 0, 0]],
				["box", "#26262b", [0, 1.36, 0.36], [0.07, 0.02, 0.02]],
				["box", "#fafafa", [0.34, 1.1, 0.18], [0.16, 0.22, 0.03], [0, -20, 0]],
				["box", "#8a5a2a", [0, 1.19, 0.32], [0.1, 0.025, 0.02]],
			],
		},
	},
	{
		"id": "mondi",
		"name": "Mondi",
		"title": "der Mond, etwas einsam",
		"color": "#f6efc2",
		"greeting": "Hallo, du da unten! Ich bin der Mond, aber nenn mich Mondi. Ich leuchte dir schon seit Jahren den Heimweg. Heute hab ich mich mal getraut.",
		"questions": [
			{ "q": "Eine Fernbeziehung über 384.000 Kilometer. Schaffen wir das?", "a": [
				["Für dich schaue ich jede Nacht nach oben.", 3, "Jede Nacht? Auch bei Neumond? Ich bin ganz voll vor Glück!"],
				["Mit Videoanrufen geht heute alles.", 2, "Das Netz hier oben ist schlecht, aber ich glaube an uns."],
				["Das ist schon ganz schön weit.", 1, "Ich weiß. Ich habe es nachgemessen. Öfter."],
				["Ich hab schon was mit der Sonne.", 0, "MIT DER SONNE? Die verteilt ihre Strahlen doch an jeden!"],
			] },
			{ "q": "Ich habe Krater. Viele. Findest du das schlimm?", "a": [
				["Jeder Krater ist eine Geschichte. Erzähl mir alle.", 3, "Alle? Das dauert ein paar Millionen Jahre. Du bist der Wahnsinn."],
				["Das sind doch Grübchen!", 2, "Grübchen! So hat das noch niemand gesehen. Ich strahle."],
				["Von hier unten sieht man sie kaum.", 1, "Kaum? Ich habe mich extra geschminkt."],
				["Dafür gibt es doch Spachtelmasse.", 0, "Spachtelmasse! Für den MOND! Wie respektlos."],
			] },
			{ "q": "Ich bin manchmal nur halb da. Kommst du damit klar?", "a": [
				["Ich mag jede deiner Phasen.", 3, "Jede Phase! Auch die Sichel? Die ist so unsicher!"],
				["Halb ist besser als gar nicht.", 2, "Optimistisch. Ich mag Optimisten, die schauen öfter nach oben."],
				["Kommt drauf an, welche Hälfte.", 1, "Die linke. Oder die rechte. Je nachdem, wo du stehst."],
				["Nur gegen Vollmond-Zuschlag.", 0, "Zuschlag?! Ich leuchte seit Ewigkeiten umsonst!"],
			] },
			{ "q": "Wo schaust du mich am liebsten an?", "a": [
				["Auf einem Hügel, mit Decke, Kakao und viel Zeit.", 3, "Kakao! Mondschein! Ich gehe heute extra langsam auf."],
				["Von meinem Balkon aus.", 2, "Dein Balkon! Ich weiß genau, welcher. Der mit den Geranien."],
				["Durchs Autofenster, nebenbei.", 1, "Nebenbei. Ich bin also eine Nebensache. Interessant."],
				["Ich schau eigentlich nie hoch.", 0, "Dann hast du all meine Bemühungen verpasst!"],
			] },
			{ "q": "Ich mache Ebbe und Flut. Beeindruckt dich das?", "a": [
				["Du bewegst ganze Meere. Und mein Herz gleich mit.", 3, "Meere UND Herzen! Das muss ich meinen Sternen erzählen."],
				["Sehr! Ohne dich gäbe es keine Strandspaziergänge.", 2, "Genau! Ich bin quasi der Erfinder der Romantik am Strand."],
				["Das machst du doch nicht absichtlich.", 1, "Doch. Ein bisschen. Manchmal."],
				["Wegen dir ist meine Sandburg eingestürzt.", 0, "Das war … vielleicht … ein Versehen. Tut mir leid. Nicht."],
			] },
			{ "q": "Was bringst du mir mit, wenn du mich besuchen kommst?", "a": [
				["Eine Thermoskanne Tee und eine warme Decke.", 3, "Du denkst an meine Temperatur! Minus 170 Grad fühlen sich gleich wärmer an."],
				["Eine Fahne mit einem Herz drauf.", 2, "Ich habe schon ein paar Fahnen, aber noch keine mit Herz."],
				["Käse. Du bist doch aus Käse?", 1, "Das ist ein Gerücht. Aber ich esse gern Käse."],
				["Einen Staubsauger.", 0, "Für meinen Mondstaub? Der ist Teil meiner Persönlichkeit!"],
			] },
			{ "q": "Wie findest du die Sterne?", "a": [
				["Hübsch, aber keiner leuchtet so wie du.", 3, "Pssst! Nicht so laut, die sind sehr empfindlich! Aber danke."],
				["Schön, vor allem mit dir in der Mitte.", 2, "Mit mir in der Mitte. Endlich sagt es mal jemand."],
				["Ganz nett, nur ein bisschen weit weg.", 1, "Weit weg? Die meisten sind noch weiter weg als ich."],
				["Sternschnuppen mag ich lieber als dich.", 0, "Die sind nach drei Sekunden weg! Ich bin seit Milliarden Jahren da!"],
			] },
		],
		"last": { "q": "Bald wird es hell und ich muss gehen. Was sagst du zum Abschied?", "a": [
			["Gute Nacht, Mondi. Bis heute Abend.", 3, "Bis heute Abend! Ich gehe extra früh auf. Versprochen."],
			["Ich schau nach dir, sobald es dunkel wird.", 2, "Ich werde da sein. Ich bin immer da. Das ist mein Job."],
			["Tschüss!", 1, "Tschüss. Ganz schlicht. Wie Mondlicht ohne Glitzer."],
			["Endlich wird es hell.", 0, "Ich gehe unter. Und zwar beleidigt."],
		] },
		"farewell": [
			"Ich glaube, wir leben in verschiedenen Welten. Also, wörtlich.",
			"Das war schön. Heute Nacht leuchte ich ein kleines bisschen heller.",
			"Heute Nacht leuchte ich nur für dich. Vollmond, mit Herz!",
		],
		"figure": {
			"eyes": [1.42, 0.45, 0.26, 0.12],
			"blush": true,
			"bob": 0.05,
			"parts": [
				["sphere", "#f1e6b8", [0, 1.35, 0], [0.96, 0.96, 0.96], [0, 0, 0], 0.35],
				["sphere", "#d6c894", [-0.26, 1.58, 0.35], [0.17, 0.17, 0.1]],
				["sphere", "#d6c894", [0.3, 1.18, 0.36], [0.13, 0.13, 0.08]],
				["sphere", "#d6c894", [-0.12, 1.04, 0.41], [0.1, 0.1, 0.06]],
				["sphere", "#d6c894", [0.36, 1.58, 0.26], [0.12, 0.12, 0.08]],
				["cone", "#3a4a9a", [0.14, 1.93, 0], [0.42, 0.5, 0.42], [0, 0, -22]],
				["sphere", "#ffffff", [0.29, 2.15, 0], [0.12, 0.12, 0.12]],
				["sphere", "#fff6a0", [-0.72, 1.75, 0], [0.08, 0.08, 0.08], [0, 0, 0], 2.0],
				["sphere", "#fff6a0", [0.74, 1.1, 0.1], [0.07, 0.07, 0.07], [0, 0, 0], 2.0],
				["sphere", "#fff6a0", [0.6, 1.95, -0.1], [0.06, 0.06, 0.06], [0, 0, 0], 2.0],
				["box", "#9b8c5a", [0, 1.22, 0.47], [0.14, 0.03, 0.02]],
			],
		},
	},
	{
		"id": "susi",
		"name": "Susi",
		"title": "eine Socke auf der Suche nach ihrem Gegenstück",
		"color": "#ff7b86",
		"greeting": "Hallo! Ich bin Susi, eine Socke. Vor drei Jahren hat mich die Waschmaschine von meinem Gegenstück getrennt. Ich suche immer noch. Bist du's vielleicht?",
		"questions": [
			{ "q": "Was ist für dich ein perfektes Paar?", "a": [
				["Zwei, die zusammenhalten. Auch im Schleudergang.", 3, "Auch im Schleudergang! Du weißt, was echte Liebe ist!"],
				["Zwei, die sich ergänzen, auch wenn sie verschieden sind.", 2, "Verschieden … das gibt mir Hoffnung. Ich bin nämlich gestreift."],
				["Zwei Schuhe?", 1, "Schuhe. Ausgerechnet Schuhe. Die treten immer nach unten."],
				["Ich trage eh immer zwei verschiedene.", 0, "DU bist also schuld am Chaos in dieser Welt!"],
			] },
			{ "q": "Wohin verschwinden eigentlich all die einzelnen Socken?", "a": [
				["In ein geheimes Paradies, wo sie auf die große Liebe warten.", 3, "Ein Paradies! Ich wusste es! Wollen wir zusammen hin?"],
				["Hinter die Waschmaschine. Ich schau gern mit dir nach.", 2, "Du würdest hinter die Waschmaschine kriechen? Für mich? Mutig."],
				["Die sind halt einfach weg.", 1, "Einfach weg. So nüchtern. Mir wird kalt an der Ferse."],
				["Die Waschmaschine frisst sie.", 0, "Sag so was nicht! Ich habe Albträume von der Trommel!"],
			] },
			{ "q": "Ich habe ein kleines Loch am großen Zeh. Stört dich das?", "a": [
				["Das ist kein Loch, das ist ein Fenster zu deiner Seele.", 3, "Ein Fenster zu meiner Seele! Ich bin ganz aus dem Häuschen. Und aus der Schublade."],
				["Ich kann gut stopfen. Ich helf dir.", 2, "Du kannst stopfen! Ein Partner mit Nadel und Faden. Herrlich."],
				["Fällt kaum auf.", 1, "Kaum? Ich sehe doch, wie du hinguckst."],
				["Dann bist du ja jetzt ein Putzlappen.", 0, "Ich bin eine DAME, kein Lappen!"],
			] },
			{ "q": "Was ist dein Lieblingsmuster?", "a": [
				["Deins. Ich habe mich gerade verliebt. In Streifen.", 3, "In Streifen! Ich trage sie nur für dich. Also, schon immer. Aber jetzt für dich."],
				["Ringel, ganz klar.", 2, "Ringel! Wir haben den gleichen Geschmack!"],
				["Einfarbig schwarz.", 1, "Schwarz. Wie ein Business-Strumpf. Sehr seriös."],
				["Leopard mit Glitzer.", 0, "Das ist … mutig. Zu mutig für eine Baumwollsocke."],
			] },
			{ "q": "Wenn wir zusammenziehen: Welche Schublade nehmen wir?", "a": [
				["Die oberste, mit Blick über das ganze Zimmer.", 3, "Die oberste! Ganz nah am Licht! Du bist ein Romantiker!"],
				["Die mittlere, schön gemütlich.", 2, "Nicht zu hoch, nicht zu tief. Wie ein Feinwaschgang."],
				["Die unterste, da ist es ruhig.", 1, "Da unten liegen die Wintersocken. Die reden nur übers Wetter."],
				["Den Altkleidercontainer.", 0, "Ich habe doch noch so viel vor im Leben!"],
			] },
			{ "q": "Was machst du, wenn deine Füße kalt sind?", "a": [
				["An dich denken. Dann wird mir warm ums Herz und um die Zehen.", 3, "Um die Zehen! Das ist das Netteste, was eine Socke hören kann."],
				["Dicke Wollsocken anziehen.", 2, "Wolle. Ein bisschen kratzig, aber verlässlich. Okay."],
				["Die Heizung höher drehen.", 1, "Eine Heizung. Ich mache mir keine Illusionen. Die ist wärmer als ich."],
				["Ich laufe einfach barfuß.", 0, "Barfuß?! Das ist das Gegenteil von mir!"],
			] },
			{ "q": "Würdest du mich auch noch mögen, wenn ich einlaufe?", "a": [
				["Dann wird die Welt eben kleiner, damit du reinpasst.", 3, "Die WELT kleiner?! Für mich?! Ich laufe gleich vor Rührung ein."],
				["Klar, dann wärmst du eben meinen Daumen.", 2, "Als Daumenwärmer! Kreativ und treu. Gefällt mir."],
				["Kommt drauf an, wie viel.", 1, "Zwei Größen. Höchstens drei."],
				["Dann schenk ich dich meinem Hamster.", 0, "Ich bin doch kein Schlafsack für Nagetiere!"],
			] },
		],
		"last": { "q": "Bleiben wir zusammen, egal was die Waschmaschine sagt?", "a": [
			["Für immer. Ich halte zu dir wie eine Wäscheklammer.", 3, "Wie eine Wäscheklammer! Etwas Treueres gibt es nicht!"],
			["Wir versuchen es. Erst mal im Schonwaschgang.", 2, "Schonend anfangen. Klug! Wir haben ja Zeit."],
			["Mal sehen, wer zuerst Löcher kriegt.", 1, "Das ist … realistisch. Aber nicht romantisch."],
			["Ich hab gerade dein Gegenstück gesehen. Tschüss!", 0, "WAS?! Wo?! Warte! Ich komme mit!"],
		] },
		"farewell": [
			"Wir sind wohl kein Paar. Ich such dann mal weiter. Hinterm Sofa vielleicht.",
			"Du bist nicht mein Gegenstück, aber ein echt guter Freund.",
			"Ich habe mein Gegenstück gefunden! Es bist DU! Ab in den Wäschekorb des Glücks!",
		],
		"figure": {
			"eyes": [1.46, 0.21, 0.16, 0.1],
			"blush": true,
			"parts": [
				["cyl", "#7a5236", [0, 0.28, 0], [0.6, 0.56, 0.6]],
				["sphere", "#e8505b", [0, 1.18, 0], [0.46, 1.08, 0.42]],
				["sphere", "#e8505b", [0, 0.74, 0.18], [0.44, 0.34, 0.72]],
				["cyl", "#ffffff", [0, 1.0, 0], [0.47, 0.07, 0.43]],
				["cyl", "#ffffff", [0, 1.3, 0], [0.43, 0.07, 0.4]],
				["cyl", "#ffffff", [0, 1.67, 0], [0.4, 0.14, 0.38]],
				["sphere", "#f4c542", [0, 0.76, 0.5], [0.28, 0.22, 0.14]],
				["sphere", "#3a1f1f", [0.07, 0.8, 0.565], [0.06, 0.06, 0.03]],
				["box", "#8a2a35", [0, 1.36, 0.215], [0.11, 0.025, 0.02]],
			],
		},
	},
	{
		"id": "detlef",
		"name": "Detlef",
		"title": "ein T-Rex mit sehr kurzen Ärmchen",
		"color": "#8edc6e",
		"greeting": "RAAAWR! Oh, Entschuldigung. Das war nur die Nervosität. Ich bin Detlef, und das ist mein erstes Date seit der Kreidezeit.",
		"questions": [
			{ "q": "Ich kann dir leider nicht die Hand geben. Meine Arme sind zu kurz. Schlimm?", "a": [
				["Dann komme ich eben näher und gebe dir meine.", 3, "Du kommst NÄHER? Zu MIR? Ich weiß gar nicht, was ich sagen soll. Rawr."],
				["Kurze Arme, großes Herz.", 2, "Großes Herz! Stimmt! Meins ist fast so groß wie ein Kleinwagen."],
				["Eine Faust zum Abklatschen geht vielleicht?", 1, "Ich versuch's. … Nein. Nicht ganz. Fast."],
				["Kommst du überhaupt an deine Zahnbürste?", 0, "Das ist ein WUNDER PUNKT!"],
			] },
			{ "q": "Was isst du gern? Ich bin übrigens seit Kurzem Vegetarier.", "a": [
				["Ich koche dir den größten Gemüseeintopf der Welt.", 3, "Den größten Gemüseeintopf der Welt! Mein Kochtopf ist ein Vulkan."],
				["Salat! Ich kenne ein Rezept für Farnsalat.", 2, "Farnsalat! Wie in der guten alten Zeit!"],
				["Pommes.", 1, "Pommes sind auch Gemüse. Irgendwie. Ich lass es gelten."],
				["Ich bring dir Grillsteaks mit!", 0, "Ich habe doch gerade gesagt: VEGETARIER! Hörst du mir überhaupt zu?"],
			] },
			{ "q": "Ich war lange ausgestorben. Was habe ich so verpasst?", "a": [
				["Nichts Wichtiges. Das Beste kommt nämlich erst jetzt.", 3, "Das Beste kommt jetzt! Du meinst … DICH? Oh, RAWR!"],
				["Pizza, Musik und Hüpfburgen.", 2, "Hüpfburgen?! Darf ich da drauf? Ich wiege nur sieben Tonnen."],
				["Ziemlich viel. Wo fange ich an?", 1, "Am besten beim Rad. Das sagt mir nämlich schon nichts."],
				["Den Meteoriten?", 0, "ÜBER DEN REDEN WIR NICHT!"],
			] },
			{ "q": "Ich bin manchmal ein bisschen laut. Stört dich das?", "a": [
				["Dein Brüllen ist Musik für mich.", 3, "Musik! Ich brüll dir gleich ein Ständchen! RAAAWR-la-la!"],
				["Ich hab gute Ohrenstöpsel. Und ein großes Herz.", 2, "Praktisch und lieb. Eine seltene Mischung."],
				["Etwas leiser wäre schon schön.", 1, "Okay. rawr. So besser?"],
				["Pssst! Das hier ist eine Bibliothek!", 0, "Ich dachte, das ist ein Restaurant?! Warum flüstern denn alle?"],
			] },
			{ "q": "Wie würdest du unser zweites Date planen?", "a": [
				["Ein Waldspaziergang. Ich trage deine Handtasche.", 3, "Du trägst meine Handtasche! Weil ich nicht drankomme! So rücksichtsvoll!"],
				["Museum! Da hängen deine alten Freunde.", 2, "Da hängt mein Cousin! Also, sein Skelett. Er sieht gut aus."],
				["Kino. Da muss man nicht reden.", 1, "Ich passe in keinen Kinosessel. Aber gut."],
				["Eine Runde Klimmzüge im Park.", 0, "Siehst du diese Arme? SIEHST DU SIE?!"],
			] },
			{ "q": "Glaubst du an Liebe auf den ersten Blick? Ich sehe nämlich nur, was sich bewegt.", "a": [
				["Dann bleibe ich in Bewegung, damit du mich nie verlierst.", 3, "Du wackelst für mich? Die schönste Geste seit 66 Millionen Jahren."],
				["Ja, und auf den zweiten erst recht.", 2, "Auf den zweiten! Ich schau gleich noch mal. Oh! Immer noch toll."],
				["Ich halte lieber still.", 1, "Hallo? Bist du noch da? Ich sehe dich nicht mehr."],
				["Ich glaube an Liebe auf den ersten Biss.", 0, "Ich bin VEGETARIER! Wie oft denn noch!"],
			] },
			{ "q": "Was soll ich zum nächsten Date anziehen?", "a": [
				["Einfach dich selbst. Du bist perfekt, so wie du bist.", 3, "So wie ich bin! Mit Schuppen und allem! Kann mir jemand ein Taschentuch reichen?"],
				["Eine Fliege. Die passt sogar an deinen Hals.", 2, "Eine Fliege! Endlich ein Accessoire, für das ich keine Arme brauche!"],
				["Irgendwas mit langen Ärmeln.", 1, "Sehr lustig. Die würden mir bis zu den Knien hängen."],
				["Einen Pulli. Zieh ihn einfach selbst an.", 0, "Ich bekomme NICHTS selbst angezogen! Gar nichts!"],
			] },
		],
		"last": { "q": "Darf ich dich zum Abschied umarmen?", "a": [
			["Ich umarme dich einfach zuerst. Das ist leichter für dich.", 3, "Du umarmst MICH? *glückliches Brüllen* Meine erste Umarmung überhaupt!"],
			["Klar, ich beuge mich ein bisschen runter.", 2, "Noch ein Stück. Noch ein bisschen. Fast! Ich hab deine Schulter berührt!"],
			["Ein Winken reicht auch.", 1, "Winken kann ich. *winkt mit zwei sehr kleinen Ärmchen*"],
			["Lieber nicht, deine Zähne machen mir Angst.", 0, "Ich hab sie extra geputzt! Mit einer Bürste am Besenstiel!"],
		] },
		"farewell": [
			"Rawr. Das war wohl nichts. Ich gehe dann zurück ins Museum.",
			"Das war RAWR-mäßig gut! Melde dich mal. Ich habe kein Handy, ruf einfach laut.",
			"Das beste Date seit der Kreidezeit! Ich könnte die ganze Welt umarmen! Wenn ich könnte.",
		],
		"figure": {
			"eyes": [1.72, 0.51, 0.3, 0.1],
			"parts": [
				["cyl", "#4e9040", [-0.22, 0.35, -0.05], [0.26, 0.7, 0.32]],
				["cyl", "#4e9040", [0.22, 0.35, -0.05], [0.26, 0.7, 0.32]],
				["sphere", "#5aa04a", [0, 1.0, -0.05], [0.78, 0.95, 0.68]],
				["sphere", "#c8e0a0", [0, 0.95, 0.2], [0.46, 0.62, 0.3]],
				["box", "#5aa04a", [0, 1.62, 0.15], [0.56, 0.36, 0.72]],
				["box", "#4e9040", [0, 1.42, 0.18], [0.5, 0.12, 0.64]],
				["box", "#ffffff", [-0.13, 1.5, 0.49], [0.05, 0.05, 0.03]],
				["box", "#ffffff", [0.0, 1.5, 0.505], [0.05, 0.05, 0.03]],
				["box", "#ffffff", [0.13, 1.5, 0.49], [0.05, 0.05, 0.03]],
				["sphere", "#5aa04a", [-0.34, 1.18, 0.24], [0.08, 0.08, 0.2]],
				["sphere", "#5aa04a", [0.34, 1.18, 0.24], [0.08, 0.08, 0.2]],
				["cone", "#5aa04a", [0, 0.72, -0.68], [0.38, 0.85, 0.38], [-100, 0, 0]],
				["cone", "#3d7a32", [0, 1.83, 0.0], [0.08, 0.1, 0.08]],
				["cone", "#3d7a32", [0, 1.6, -0.25], [0.08, 0.12, 0.08], [-40, 0, 0]],
			],
		},
	},
	{
		"id": "gerlinde",
		"name": "Gerlinde",
		"title": "eine Gartenzwergin, die sich nie bewegt",
		"color": "#ff8a7a",
		"greeting": "Psst. Ich bin Gerlinde, Gartenzwergin. Ich stehe seit vierzig Jahren im selben Beet und tue so, als wäre ich aus Ton. Heute mache ich eine Ausnahme.",
		"questions": [
			{ "q": "Was hältst du von Leuten, die immer nur still im Garten stehen?", "a": [
				["Die haben die Ruhe weg. Bewundernswert.", 3, "Die Ruhe weg! Mein Lebensmotto! Woher weißt du das?"],
				["Die sehen bestimmt sehr viel.", 2, "Oh ja. Ich habe Dinge gesehen. Igel-Dinge."],
				["Ein bisschen gruselig.", 1, "Gruselig?! Wir sind DEKORATIV."],
				["Die stelle ich meistens um.", 0, "DU warst das letztes Jahr?! Ich hatte wochenlang keinen Blick auf den Teich!"],
			] },
			{ "q": "Wie findest du meine Zipfelmütze?", "a": [
				["Sie ist der Gipfel der Eleganz.", 3, "Gipfel! Und sie ist spitz wie ein Gipfel! Du hast Humor UND Geschmack."],
				["Schön rot, wie eine Erdbeere.", 2, "Erdbeerrot! Hab ich mir selbst nachgemalt."],
				["Ist dir darunter nicht warm?", 1, "Darunter ist nur noch mehr Mütze."],
				["Du siehst aus wie ein Verkehrshütchen.", 0, "Verkehrshütchen?! So. Jetzt bin ich wieder aus Ton."],
			] },
			{ "q": "Ich habe eine Schubkarre. Darf ich dich mal darin herumfahren?", "a": [
				["Das wäre die romantischste Fahrt meines Lebens.", 3, "Ich poliere sie gleich morgen! Mit der guten Politur!"],
				["Gern, aber danach schiebe ich dich.", 2, "Abwechselnd schieben. Das ist Gleichberechtigung im Garten."],
				["Hat die eine Federung?", 1, "Sie hat ein Rad. Das muss reichen."],
				["Nur wenn du Kompost reinlädst.", 0, "Ich glaube, du verwechselst mich mit dem Gärtner."],
			] },
			{ "q": "Was ist dein Lieblingstier im Garten?", "a": [
				["Der Igel. Klein, tapfer und mit Herz aus Gold. Wie du.", 3, "Ich bin gar nicht stachelig! Aber ich nehme es trotzdem. Danke!"],
				["Der Marienkäfer, er bringt Glück.", 2, "Auf meiner Mütze sitzt einer. Seit Jahren schon. Er heißt Hubert."],
				["Der Maulwurf.", 1, "Der hat mir den ganzen Rasen umgegraben. Aber er ist sehr höflich."],
				["Der Rasenmäher.", 0, "Das ist kein Tier. Das ist ein MONSTER!"],
			] },
			{ "q": "Wenn wir ein Paar wären: Wo stellen wir uns hin?", "a": [
				["Gleich neben die Rosen, damit sie neidisch werden.", 3, "Die Rosen werden neidisch! Hihi! Endlich bin ICH die Hübsche im Beet!"],
				["An den Teich, mit Blick auf die Goldfische.", 2, "Die Goldfische sind etwas vergesslich, aber sehr nett."],
				["Irgendwohin, wo es nicht zieht.", 1, "Im Geräteschuppen zieht es nie. Dafür riecht es nach Benzin."],
				["In den Keller, da bist du sicher vor dem Wetter.", 0, "In den KELLER? Wo die Zwerge mit abgeschlagener Nase wohnen?!"],
			] },
			{ "q": "Ich angle seit vierzig Jahren im selben Teich und habe nie etwas gefangen. Was sagst du?", "a": [
				["Vielleicht hast du einfach nur auf mich gewartet.", 3, "Auf DICH! Oh, ich lasse sofort die Angel fallen! Klirr!"],
				["Durchhaltevermögen ist eine tolle Eigenschaft.", 2, "Danke! Ich bin sehr ausdauernd. Und sehr still."],
				["Vielleicht ist da kein Fisch drin.", 1, "Kein Fisch? Mit wem rede ich dann jeden Morgen?"],
				["Probier's doch mal im Supermarkt.", 0, "Da habe ich Hausverbot. Wegen Herumstehen im Gang."],
			] },
			{ "q": "Was soll ich dir zum Geburtstag schenken?", "a": [
				["Einen Abend unter Sternen, in deinem Beet.", 3, "Unter Sternen! Im Beet! Ich hole schon mal die gute Gießkanne raus."],
				["Eine kleine Laterne für dein Beet.", 2, "Eine Laterne! Dann sehe ich die Igel auch nachts."],
				["Gutscheine sind immer gut.", 1, "Gutscheine wofür? Für Erde?"],
				["Neue Farbe. Deine blättert schon ab.", 0, "Meine Farbe … BLÄTTERT? Wo? Zeig mal! Nein, zeig nicht!"],
			] },
		],
		"last": { "q": "Es ist spät. Darf ich dich nach Hause bringen? Ich nehme die Schubkarre.", "a": [
			["Ja, wenn ich dich morgen im Garten besuchen darf.", 3, "Morgen! Ich stelle mich extra in die erste Reihe. Und ich zwinkere dir zu."],
			["Gerne, wenn ich nicht zu schwer bin.", 2, "Ich schiebe jeden Tag Erde herum. Du bist ein Fliegengewicht."],
			["Ich nehme lieber ein Taxi.", 1, "Taxis halten nie für Gartenzwerge. Ich habe es versucht."],
			["Nur wenn du unterwegs nicht wieder erstarrst.", 0, "… … … (Gerlinde ist wieder aus Ton.)"],
		] },
		"farewell": [
			"Ich glaube, ich bin jetzt wieder eine Statue. Für sehr lange.",
			"Ein schöner Abend! Wenn du mal am Beet vorbeikommst: Ich zwinkere dir zu.",
			"Ab heute stehe ich nicht mehr still für die Igel. Ab heute nur noch für dich!",
		],
		"figure": {
			"eyes": [1.33, 0.18, 0.13, 0.08],
			"blush": true,
			"parts": [
				["cyl", "#7a5236", [0, 0.25, 0], [0.55, 0.5, 0.55]],
				["cyl", "#3a6fc4", [0, 0.82, 0], [0.5, 0.62, 0.5]],
				["box", "#4a2a10", [0, 0.96, 0], [0.53, 0.06, 0.53]],
				["box", "#d8b030", [0, 0.96, 0.27], [0.08, 0.08, 0.02]],
				["sphere", "#f2c9a0", [0, 1.3, 0], [0.4, 0.4, 0.38]],
				["cone", "#d83a34", [0, 1.7, -0.02], [0.44, 0.62, 0.44], [-8, 0, 0]],
				["sphere", "#e8a080", [0, 1.27, 0.2], [0.1, 0.1, 0.1]],
				["sphere", "#f0d060", [-0.2, 1.16, -0.02], [0.1, 0.28, 0.1]],
				["sphere", "#f0d060", [0.2, 1.16, -0.02], [0.1, 0.28, 0.1]],
				["cyl", "#8a5a2a", [0.36, 1.12, 0.12], [0.03, 0.95, 0.03], [0, 0, -18]],
				["sphere", "#e0302a", [0.11, 1.68, 0.17], [0.07, 0.05, 0.07]],
				["box", "#8a3a3a", [0, 1.19, 0.19], [0.09, 0.02, 0.02]],
			],
		},
	},
	{
		"id": "leopold",
		"name": "Leopold",
		"title": "ein Leuchtturm mit Fernweh",
		"color": "#ff6b5c",
		"greeting": "Guten Abend. Ich bin Leopold, Leuchtturm. Ich zeige Schiffen den Weg, nur selbst komme ich nirgends hin. Setz dich, ich drehe mich gern für dich.",
		"questions": [
			{ "q": "Ich stehe seit hundert Jahren am selben Felsen. Hältst du das für langweilig?", "a": [
				["Nein, du bist der Fels in der Brandung. Sehr beruhigend.", 3, "Der Fels in der Brandung! Das hat mir noch nie jemand gesagt. Mein Licht flackert."],
				["Dafür hast du bestimmt eine tolle Aussicht.", 2, "Sehr tolle! Man sieht bis zum Horizont. Dann hört es leider auf."],
				["Ein bisschen, ehrlich gesagt.", 1, "Ehrlich. Autsch. Aber ich mag Ehrlichkeit. Auch wenn sie nass ist."],
				["Warum ziehst du nicht einfach um?", 0, "UMZIEHEN? Ich bin am Boden festgemauert! Das ist kein Mietvertrag!"],
			] },
			{ "q": "Mein Licht geht alle zehn Sekunden an und aus. Sagt dir das etwas über meine Gefühle?", "a": [
				["Du blinkst, wenn dein Herz schneller schlägt.", 3, "Es blinkt gerade ein bisschen schneller. Bitte schau weg. Oder nicht."],
				["Du bist eben ein Mann mit Rhythmus.", 2, "Rhythmus ist alles. Besonders nachts, bei Nebel."],
				["Ich würde mal den Elektriker rufen.", 1, "Das ist KEIN Wackelkontakt! Das ist Persönlichkeit."],
				["Das ist Morsecode für „Hilfe“, oder?", 0, "Nein! Es heißt „Hier ist Land“! Das ist ein ganz anderes Gefühl!"],
			] },
			{ "q": "Eine Möwe wohnt auf meinem Dach und hinterlässt Geschenke. Wie findest du das?", "a": [
				["Ich schenke ihr eine kleine Mütze. Als Dankeschön.", 3, "Eine Mütze für Gisela! Sie wird sich so freuen. Sie kreischt dann nur noch leise."],
				["Möwen sind halt Möwen.", 2, "Weise. Gisela würde zustimmen, wenn sie nicht gerade Pommes klaut."],
				["Du solltest das mal abwaschen.", 1, "Ich habe keine Arme. Ich warte auf den nächsten Regen."],
				["Ich esse ihr einfach die Pommes weg.", 0, "Das ist KRIEG, nicht Romantik! Ich weiß nicht, auf wessen Seite ich stehe."],
			] },
			{ "q": "Ich habe 127 Stufen. Würdest du sie für mich hochsteigen?", "a": [
				["Jede einzelne. Und oben bleibe ich bei dir.", 3, "Alle 127! Und ich zähle mit! Eins, zwei … ich bin so gerührt, ich vergesse die Zahl."],
				["Mit einer Pause bei Stufe 60.", 2, "Bei 60 gibt es ein Fensterbrett. Dort liegt ein Keks. Seit 2009."],
				["Gibt es einen Aufzug?", 1, "Einen Aufzug? Ich bin ein Denkmal, keine Shoppingmall!"],
				["Ich warte lieber unten, bis du umfällst.", 0, "Ich falle NIE um! Ich bin schief gebaut, aber ich stehe!"],
			] },
			{ "q": "Wenn Nebel aufzieht, werde ich nervös. Was machst du dann?", "a": [
				["Ich nehme dich in den Arm. So gut es bei Beton geht.", 3, "Beton kann man sehr warm umarmen. Das wusstest du? Du bist die Erste."],
				["Ich singe dir ein Nebelhorn-Lied vor.", 2, "Ein Nebelhorn-Lied! Tief und traurig, ganz mein Genre."],
				["Ich zünde zur Sicherheit noch eine Kerze an.", 1, "Süß gemeint. Gegen 40 Kilowatt wirkt sie aber ein bisschen klein."],
				["Ich gehe heim. Nebel ist unheimlich.", 0, "Nebel ist unheimlich?! DU bist die Gruselige, mit deiner Frage!"],
			] },
			{ "q": "Was ist deine Lieblingsstelle an einem Schiff?", "a": [
				["Das kleine Licht vorn. Es erinnert mich an dich.", 3, "Das kleine Licht … auf jedem Schiff ein kleiner Leopold. Ich schmelze. Nur Beton nicht."],
				["Der Anker. Der gibt Halt.", 2, "Der Anker! Wir haben viel gemeinsam, außer dass er sich bewegen darf."],
				["Die Toilette, ehrlich.", 1, "Die … hm. Ja. Das ist eine ehrliche Antwort. Dunkelheit voraus."],
				["Das Leck. Das ist spannend.", 0, "LECK?! Du bist eine Gefahr für die Seefahrt!"],
			] },
			{ "q": "Wenn ich einmal Urlaub hätte: Wohin würdest du mit mir reisen?", "a": [
				["An einen Strand ohne Schiffe, nur du und die Sonne.", 3, "Ein Strand ohne Schiffe! Endlich einmal nicht arbeiten. Das ist das schönste Date der Welt."],
				["Zu einem anderen Leuchtturm. Ihr hättet euch viel zu erzählen.", 2, "Ich mache Freundschaften! Ich kann sehr gut im Kreis reden."],
				["In die Berge. Da gibt es keine Wellen.", 1, "Berge? Aber wer zeigt dann den Weg? Ach, die Gipfelkreuze machen das."],
				["Ins Schwimmbad. Mit Rutsche.", 0, "Ich bin 40 Meter hoch! Wo sollte ich RUTSCHEN?!"],
			] },
		],
		"last": { "q": "Die Nacht ist vorbei. Soll ich dir morgen wieder zuwinken, bevor du losgehst?", "a": [
			["Nur, wenn ich dir auch zuwinken darf.", 3, "Wir winken uns zu! Ich drehe mich extra langsam, damit es länger dauert."],
			["Sehr gern, ich bin ein Morgenmensch.", 2, "Perfekt. Ich bin ein Dauerlichtmensch."],
			["Ich muss erst in meinen Kalender schauen.", 1, "Kalender … ich habe nur Ebbe und Flut. Beides ist ausgebucht."],
			["Ach, ich komme eh nicht wieder.", 0, "Das tut weh. Mein Licht geht jetzt aus. Für zehn Sekunden."],
		] },
		"farewell": [
			"Ich glaube, wir sind ein ungleiches Paar. Du gehst, ich bleibe. So ist das am Meer.",
			"Das war ein schöner Abend. Wenn du mal Orientierung brauchst: Ich leuchte dir.",
			"Ich zeige dir jetzt den Weg. Und er führt direkt hierher. Immer wieder. Für immer!",
		],
		"figure": {
			"eyes": [1.23, 0.23, 0.2, 0.12],
			"parts": [
				["cyl", "#7c8189", [0, 0.076, 0], [1.1, 0.152, 1.1]],
				["cyl", "#f2f2f2", [0, 0.342, 0], [0.76, 0.38, 0.76]],
				["cyl", "#d8352f", [0, 0.684, 0], [0.7, 0.304, 0.7]],
				["cyl", "#f2f2f2", [0, 0.988, 0], [0.64, 0.304, 0.64]],
				["cyl", "#d8352f", [0, 1.3072, 0], [0.58, 0.3344, 0.58]],
				["cyl", "#33363c", [0, 1.52, 0], [0.8, 0.0532, 0.8]],
				["cyl", "#fff3a8", [0, 1.6568, 0], [0.4, 0.228, 0.4], [0, 0, 0], 2.0],
				["cone", "#33363c", [0, 1.9, 0], [0.5, 0.266, 0.5]],
				["box", "#4a5a6a", [0, 0.38, 0.375], [0.16, 0.1976, 0.03]],
				["box", "#8a5a2a", [0, 0.3192, 0.39], [0.05, 0.038, 0.02]],
				["box", "#8a3a3a", [0, 1.14, 0.285], [0.1, 0.0152, 0.02]],
			],
		},
	},
	{
		"id": "quirina",
		"name": "Quirina",
		"title": "eine Qualle, die alles spürt",
		"color": "#c78cff",
		"greeting": "Hallo … ich bin Quirina. Ich schwebe hier und spüre dein Herz schlagen. Nein, wirklich. Es ist ziemlich laut.",
		"questions": [
			{ "q": "Ich spüre immer die Stimmung im Raum. Was spürst du gerade?", "a": [
				["Dass hier gerade etwas Schönes passiert.", 3, "Das spüre ich auch! Wir sind auf derselben Welle. Und ich bin eine Qualle!"],
				["Eine leichte Aufregung, aber im guten Sinn.", 2, "Ja, die kribbelt bis in meine Tentakel. Sehr genau beobachtet."],
				["Hunger. Gibt es hier Snacks?", 1, "Snacks? Ich fresse Plankton. Aber in der Ecke steht ein Teller mit Keksen."],
				["Nichts. Ich spüre nie etwas.", 0, "Nie etwas? Du Arme. Ich lege dir ein Tentakel auf die Schulter. Gleich zehn."],
			] },
			{ "q": "Ich habe 24 Tentakel. Findest du das zu viel?", "a": [
				["Mehr Tentakel, mehr Platz für Umarmungen.", 3, "Vierundzwanzig Umarmungen auf einmal! Das ist das Netteste, was man mir je gesagt hat."],
				["Das ist eine Menge Charakter.", 2, "Jedes Tentakel hat einen eigenen. Das linke ist schüchtern."],
				["Hast du da nicht den Überblick verloren?", 1, "Manchmal binde ich mich selbst in einen Knoten. Dann kommt Hilfe."],
				["Ich zähle nach. Moment. 23.", 0, "23?! Wo ist Nummer 24? Ach, da. Hinter mir. Gemein."],
			] },
			{ "q": "Ich leuchte im Dunkeln, wenn ich glücklich bin. Siehst du das?", "a": [
				["Du leuchtest wie ein ganzer Sternenhimmel.", 3, "Ein Sternenhimmel! Ich glitzere gerade, und zwar nicht wegen des Wassers."],
				["Ein sanftes Blau. Sehr hübsch.", 2, "Es ist eigentlich Lila. Aber ich verzeihe dir, weil du so lieb schaust."],
				["Brauchst du dafür Batterien?", 1, "Batterien? Ich leuchte aus Gefühl. Aber Gefühle sind eine Art Batterie."],
				["Praktisch, dann brauche ich keine Taschenlampe.", 0, "Ich bin keine Taschenlampe! Ich bin eine Dame mit Aura!"],
			] },
			{ "q": "Ich treibe meistens einfach mit der Strömung. Wie planst du dein Leben?", "a": [
				["Mit Zielen, aber ich lasse mich gern überraschen.", 3, "Ziele UND Überraschungen! Das ist wie ich, nur mit Beinen."],
				["Ich mache Listen. Viele Listen.", 2, "Listen sind toll. Ich habe zwei: „Sachen, die schwimmen“ und „Sachen, die kitzeln“."],
				["Ich lasse es einfach auf mich zukommen.", 1, "Ah, wir sind Strömungsgeschwister! Nur du ohne Strömung."],
				["Ich plane nie. Ich esse nur.", 0, "Auch eine Strategie. Eine Strategie mit sehr vielen Krümeln."],
			] },
			{ "q": "Eine Schildkröte hat mir vorgeschlagen, wir sollten langsamer machen. Was meinst du?", "a": [
				["Wir können uns alle Zeit der Welt nehmen.", 3, "Alle Zeit der Welt! Ich bin so entspannt, ich schwebe gleich nach oben."],
				["Langsam ist doch auch schön.", 2, "Langsam ist wie ein Schaukelstuhl für die Seele. Ich liebe sie."],
				["Solange es nicht Wochen dauert.", 1, "Wochen? Bei Quallen sind das Sekunden. Ich mache mir keinen Druck."],
				["Ich würde gern Vollgas geben.", 0, "Vollgas? Ich bewege mich per Rückstoß! Ich KANN nur flott oder gar nicht!"],
			] },
			{ "q": "Wenn ich mal traurig bin, werde ich ganz durchsichtig. Was tust du dann?", "a": [
				["Ich bleibe da, bis du wieder Farbe bekommst.", 3, "Du bleibst, bis ich wieder bunt bin. Ich … ich werde schon rosa. Siehst du?"],
				["Ich bringe dir was Süßes.", 2, "Ein Keks! Ich kann nicht essen, aber der Gedanke wärmt!"],
				["Ich sehe weg, das ist sonst peinlich.", 1, "Weggucken ist höflich. Aber auch ein bisschen einsam."],
				["Ich schreibe etwas Lustiges auf dich drauf.", 0, "Ich bin keine Tafel! Ich bin eine Qualle! Und jetzt bin ich nur noch sauer, nicht traurig."],
			] },
			{ "q": "Was wünschst du dir von einer perfekten Nacht?", "a": [
				["Wir treiben zusammen und zählen Sterne.", 3, "Sterne zählen, ganz still. Ich bin schon so verliebt, ich kann die Zahlen nicht mehr."],
				["Gute Musik und gute Gesellschaft.", 2, "Musik! Meine Tentakel tanzen schon. Alle 24, nacheinander."],
				["Einfach ein ruhiger Abend, ehrlich gesagt.", 1, "Ruhig? Ich schwebe sowieso den ganzen Tag. Das kann ich."],
				["Eine Party mit Feuerwerk direkt über dem Wasser.", 0, "Feuerwerk? Über mir? Ich bin sehr leicht entflammbar. Nein. Nur im übertragenen Sinn."],
			] },
		],
		"last": { "q": "Ich muss zurück in die Strömung. Darf ich dir zum Abschied ein Tentakel reichen?", "a": [
			["Gern. Ich halte es fest, bis du gehen musst.", 3, "Du hältst fest … und ich halte auch. Wir treiben jetzt zusammen. Nur ein kleines Stück."],
			["Ja, danke für den schönen Abend.", 2, "Gern geschehen! Ich schicke dir zum Dank ein Leuchten hinterher."],
			["Das ist aber schleimig, oder?", 1, "Ein bisschen. Aber es ist liebevoller Schleim!"],
			["Ich winke lieber von weitem.", 0, "Von weitem. Ja. Von sehr, sehr weitem. Ich zittere schon."],
		] },
		"farewell": [
			"Ich glaube, wir treiben in verschiedene Richtungen. Das ist okay. So ist das Meer.",
			"Ein schöner Abend. Ich leuchte noch ein wenig für dich, bevor ich weiterschwebe.",
			"Ich spüre es genau: Das war etwas Besonderes. Alle 24 Tentakel sagen es dir!",
		],
		"figure": {
			"eyes": [1.38, 0.3, 0.3, 0.14],
			"blush": true,
			"bob": 0.08,
			"parts": [
				["sphere", "#c78cff", [0, 1.3, 0], [0.9, 0.8, 0.9]],
				["sphere", "#e1bfff", [0, 1.52, -0.05], [0.6, 0.35, 0.6]],
				["cyl", "#a860e8", [0, 0.9, 0], [0.86, 0.06, 0.86]],
				["sphere", "#f7e6ff", [-0.18, 1.72, 0.05], [0.12, 0.08, 0.12], [0, 0, 0], 2.0],
				["sphere", "#f7e6ff", [0.2, 1.64, 0.08], [0.09, 0.06, 0.09], [0, 0, 0], 2.0],
				["cyl", "#b574f2", [-0.3, 0.6, 0.0], [0.07, 0.6, 0.07], [0, 0, 8]],
				["cyl", "#b574f2", [-0.1, 0.55, 0.12], [0.07, 0.7, 0.07], [0, 0, 3]],
				["cyl", "#b574f2", [0.1, 0.55, 0.12], [0.07, 0.7, 0.07], [0, 0, -3]],
				["cyl", "#b574f2", [0.3, 0.6, 0.0], [0.07, 0.6, 0.07], [0, 0, -8]],
				["cyl", "#b574f2", [-0.18, 0.5, -0.15], [0.07, 0.8, 0.07], [0, 0, 5]],
				["cyl", "#b574f2", [0.18, 0.5, -0.15], [0.07, 0.8, 0.07], [0, 0, -5]],
				["box", "#8a3a6a", [0, 1.2, 0.4], [0.1, 0.02, 0.02]],
			],
		},
	},
	{
		"id": "agnes_tachyon",
		"name": "Agnes Tachyon",
		"title": "eine Wissenschaftlerin mit Pferdeohren",
		"color": "#d6455a",
		"greeting": "Ah, da bist du. Ich bin Agnes Tachyon. Ich forsche, ich trainiere, ich gewinne. Heute bist du mein Versuchsobjekt. Keine Sorge, ich bin vorsichtig. Meistens.",
		"questions": [
			{ "q": "Du sitzt hier, weil ich dich ausgesucht habe. Wie fühlt sich das an?", "a": [
				["Aufregend. Ich freue mich auf dich.", 3, "Gut! Selbstbewusst, neugierig, ein Hauch Wahnsinn. Du bist genau die Sorte Versuchsperson, die ich brauche."],
				["Ich bin gespannt, was du vorhast.", 2, "Gespannt ist der richtige Zustand. Dein Puls steigt, ich notiere das. Gefällt mir."],
				["Ähm, darf ich auch wieder gehen?", 1, "Gehen? Aber sicher. Nach dem Experiment. Es dauert nur einen Tag. Vielleicht zwei."],
				["Ich habe schon einen Anwalt angerufen.", 0, "Ein Anwalt! Wie schön, dass du Zeugen mitbringst. Sie werden meine Ergebnisse trotzdem nicht verstehen."],
			] },
			{ "q": "Fass mal meinen Bizeps an. Das ist kein Test. Doch, ist es.", "a": [
				["Wow! Du hebst mich bestimmt locker hoch.", 3, "Locker! Ich trage dich samt Sessel dreimal durchs Labor. Wissenschaftlich einwandfrei belegt."],
				["Beeindruckend. Wie oft trainierst du?", 2, "Jeden Tag, direkt nach dem Mischen der Tränke. Protein ist auch nur Chemie."],
				["Ich bin eher der Typ fürs Sofa.", 1, "Das lässt sich ändern. Ich schreibe dir einen Trainingsplan. Mit Messwerten. Sehr vielen Messwerten."],
				["Ich glaube, die Muskeln sind aufgemalt.", 0, "AUFGEMALT? Ich zeige dir gleich meine Kniebeugen. Zehn Sätze. Mit dir auf den Schultern."],
			] },
			{ "q": "Ich brauche jemanden für ein Experiment. Es ist ganz harmlos. Fast.", "a": [
				["Ich mache mit! Für die Wissenschaft und für dich.", 3, "Das ist die richtige Einstellung! Hier, dein Laborkittel. Er ist viel zu groß, genau wie meiner."],
				["Was genau passiert dabei?", 2, "Kluge Frage! Es leuchtet vielleicht. Mehr verrate ich nicht, das verfälscht die Daten."],
				["Gibt es dafür eine Einverständniserklärung?", 1, "Ja! Siebzehn Seiten. Die ersten sechzehn sind Kritzeleien. Unterschreib einfach."],
				["Kann ich stattdessen nach Hause?", 0, "Nach Hause? Das Ergebnis akzeptiere ich leider nicht. Setz dich wieder. Die Tür klemmt sowieso."],
			] },
			{ "q": "Ich habe dir einen Trank gemischt. Er ist pink und leuchtet. Trinkst du?", "a": [
				["Auf dein Wohl! Sieht köstlich aus.", 3, "Mutig und voller Vertrauen! Ich nenne das Zeug ab jetzt „Elixier Nummer Eins, benannt nach dir“."],
				["Nur einen kleinen Schluck.", 2, "Ein kleiner Schluck reicht für den ersten Messwert. Du blinzelst schon leicht pink, sehr gut."],
				["Hat er wenigstens ein Etikett?", 1, "Ja. Es steht nur „Nicht schütteln“ drauf. Ich habe es vergessen. Beim Schütteln."],
				["Ich gieße ihn lieber in die Zimmerpflanze.", 0, "Meine Pflanze! Sie hat gerade ein Auge bekommen. Sie schaut dich schief an."],
			] },
			{ "q": "Meine Ohren zucken, wenn ich aufgeregt bin. Das ist nur eine Beobachtung. Was sagst du?", "a": [
				["Sie sind süß. Und sie zucken im Takt meiner Worte.", 3, "Im Takt deiner Worte? Dann stimmt die Messung. Ich ziehe das Notizbuch. Und die Ohren stehen stramm."],
				["Ich finde sie ziemlich cool.", 2, "Cool! Notiert, unter „Beliebtheit der Ohren“, mit drei Ausrufezeichen."],
				["Pferdeohren? Seit wann gibt es die?", 1, "Seit meiner Geburt. Ich sammle trotzdem Daten dazu. Du darfst gern eine Hypothese aufstellen."],
				["Darf ich mal daran ziehen?", 0, "NEIN. Ohren sind tabu. Dafür brauchst du ein Formular. In dreifacher Ausfertigung. Mit Stempel."],
			] },
			{ "q": "Ich trinke elf Tassen Kaffee vor dem Frühstück. Hältst du das aus?", "a": [
				["Ich koche dir gern die zwölfte.", 3, "Die ZWÖLFTE! Du verstehst mich! Ich würde dich jetzt hochheben, aber dann verschütte ich etwas."],
				["Hauptsache, du schläfst manchmal.", 2, "Schlafen ist ein Experiment, das ich noch auswerte. Aber es ist nett, dass du dich sorgst."],
				["Ich trinke eher Tee.", 1, "Tee. Wasser mit Blättern. Akzeptiert, solange du meinen Kaffee nicht beleidigst."],
				["Dein Herz klingt schon wie ein Presslufthammer.", 0, "Mein Herz ist stabiler als Beton! Ich zeige dir meinen Puls. Er hat nur gerade etwas Tempo."],
			] },
			{ "q": "Mein Ziel ist die Grenze der Geschwindigkeit. Du darfst dabei in der ersten Reihe stehen. Was sagst du?", "a": [
				["Ich laufe neben dir her, so schnell du willst.", 3, "Neben mir! Dann sind wir zu zweit schneller als das Licht. Fast. In meinen Notizen."],
				["Ich feuere dich von der Seite an.", 2, "Anfeuern hilft jedem Messwert! Ich nehme deine Stimme als Antrieb. Bitte lauter."],
				["Ich passe lieber auf die Ergebnisse auf.", 1, "Aufpassen ist auch Forschung. Du bist hiermit zur Assistenz ernannt. Deine Tasse steht links."],
				["Ich sehe von weitem zu.", 0, "Von weitem? Dann reicht mein Fernrohr nicht für die Daten. Komm näher. Wirklich näher. Hier hin."],
			] },
		],
		"last": { "q": "Das Experiment ist vorbei. Was sagst du zum Abschluss?", "a": [
			["Es war das beste Experiment meines Lebens. Gern noch eins.", 3, "Noch eins! Ich habe das Protokoll schon geschrieben. Es heißt „Zweites Date, du kommst auch mit“."],
			["Es war überraschend schön.", 2, "Überraschend schön! Ich fasse es in zwei Worten zusammen: Hypothese bestätigt."],
			["Ich brauche jetzt dringend frische Luft.", 1, "Frische Luft ist auch ein Faktor. Ich öffne das Fenster. Und den Käfig. Das war ein Scherz. Da war nie ein Käfig."],
			["Ich schicke dir meine Rechnung.", 0, "Rechnung? Ich schicke dir meine Ergebnisse. Das sind etwa vierhundert Seiten. Handschriftlich."],
		] },
		"farewell": [
			"Das Ergebnis ist leider nicht signifikant. Aber du bist trotzdem ein interessanter Fall.",
			"Gute Daten! Komm gern wieder. Ich habe noch tausend Ideen und genau einen freien Stuhl.",
			"Alle Messwerte sprengen die Skala! Du bleibst mein liebstes Experiment. Ich trage dich auch bis zur Tür.",
		],
		"figure": {
			"eyes": [1.55, 0.25, 0.22, 0.12],
			"parts": [
				["cyl", "#4a3a55", [0, 0.3, 0], [0.5, 0.6, 0.4]],
				["cyl", "#f4f4f6", [0, 0.95, 0], [0.82, 0.8, 0.5]],
				["cyl", "#f4f4f6", [0, 0.58, 0], [0.9, 0.12, 0.58]],
				["box", "#2b2b3a", [0, 1.0, 0.255], [0.14, 0.6, 0.02]],
				["sphere", "#f4f4f6", [-0.44, 1.24, 0], [0.36, 0.32, 0.36]],
				["sphere", "#f4f4f6", [0.44, 1.24, 0], [0.36, 0.32, 0.36]],
				["box", "#f4f4f6", [-0.5, 0.9, 0.1], [0.24, 0.6, 0.26], [0, 0, 8]],
				["box", "#f4f4f6", [0.5, 0.9, 0.1], [0.24, 0.6, 0.26], [0, 0, -8]],
				["box", "#e2e2e8", [-0.57, 0.5, 0.12], [0.26, 0.4, 0.2], [0, 0, 8]],
				["box", "#e2e2e8", [0.57, 0.5, 0.12], [0.26, 0.4, 0.2], [0, 0, -8]],
				["cyl", "#ff5ad0", [0.6, 1.0, 0.34], [0.07, 0.3, 0.07], [0, 0, 0], 2.0],
				["sphere", "#ffe1cf", [0, 1.55, 0], [0.56, 0.56, 0.54]],
				["sphere", "#8f5c45", [0, 1.68, -0.06], [0.66, 0.5, 0.62]],
				["sphere", "#8f5c45", [0, 1.45, -0.18], [0.62, 0.7, 0.4]],
				["sphere", "#8f5c45", [0, 1.78, 0.12], [0.52, 0.2, 0.3]],
				["cone", "#8f5c45", [-0.26, 1.96, -0.05], [0.14, 0.3, 0.14], [0, 0, 30]],
				["cone", "#8f5c45", [0.26, 1.96, -0.05], [0.14, 0.3, 0.14], [0, 0, -30]],
				["cone", "#8f5c45", [0.04, 2.02, 0.04], [0.1, 0.28, 0.1], [0, 0, -22]],
				["cone", "#8f5c45", [-0.19, 2.04, 0.0], [0.17, 0.36, 0.11], [0, 0, 14]],
				["cone", "#8f5c45", [0.19, 2.04, 0.0], [0.17, 0.36, 0.11], [0, 0, -14]],
				["cone", "#e8a5a0", [-0.19, 2.03, 0.03], [0.09, 0.24, 0.05], [0, 0, 14]],
				["cone", "#e8a5a0", [0.19, 2.03, 0.03], [0.09, 0.24, 0.05], [0, 0, -14]],
				["box", "#8a3a3a", [0, 1.41, 0.235], [0.13, 0.025, 0.02]],
			],
		},
	},
	{
		"id": "donald",
		"name": "Donald Trump",
		"title": "ein Milliardär, der alles am besten kann",
		"color": "#e8b23a",
		"greeting": "Hallo! Ich bin Donald. Ich bin der beste Date-Partner, den du je hattest, believe me. Mein Anzug: tremendous. Meine Haare: tremendous. Mein Händedruck: auch.",
		"questions": [
			{ "q": "Ich war auf tausend Dates, und jedes war das beste aller Zeiten. Was erwartest du?", "a": [
				["Das Beste. Aber ich glaube, du schaffst das.", 3, "Natürlich schaffe ich das! Niemand macht Dates besser. Alle sagen das. Alle! Sogar mein Spiegel."],
				["Ein nettes Gespräch.", 2, "Das beste Gespräch! Ich habe die besten Wörter, ich habe riesige Wörter. Du wirst staunen."],
				["Ich lasse mich überraschen.", 1, "Überraschen? Ich überrasche immer. Es ist wie bei meinen Türmen: größer als erwartet. Sehr groß."],
				["Erst mal sehen, ob du wirklich so toll bist.", 0, "Ob ich toll bin?! Ich habe Pokale! Ich habe einen Pokal für meine Pokale!"],
			] },
			{ "q": "Deine Frisur ist ... besonders. Fragst du dich nicht auch, wie meine so perfekt sitzt?", "a": [
				["Sie ist makellos. Eine Frisur mit Charakter.", 3, "Makellos, danke! Jeden Morgen eine Stunde. Es ist ein Kunstwerk. Ein tremendous Kunstwerk."],
				["Sieht gut aus. Wie machst du das?", 2, "Geheimnis! Ich sage nur: Windstärke, Spray und Wille. Sehr viel Wille."],
				["Ein bisschen viel Spray, oder?", 1, "Viel? Das ist genau richtig viel! Es ist die richtige Menge an viel. Hat noch nie jemand bemängelt."],
				["Darf ich mal daran ziehen?", 0, "Nein, nein, nein! Das ist ein Kunstwerk! Hände weg! Das ist kein Spielzeug."],
			] },
			{ "q": "Ich bestelle uns das beste Essen der Welt. Möchtest du etwas Bestimmtes?", "a": [
				["Überrasch mich. Du hast bestimmt Geschmack.", 3, "Ich habe den besten Geschmack, alle sagen das! Zwei Burger für dich, drei für mich, vier für mich."],
				["Einen Burger mit allem.", 2, "Ein Burger mit allem! Eine Person mit Stil. Ich bestelle zwanzig. Für den Tisch."],
				["Etwas Leichtes, bitte.", 1, "Leicht? Meine Burger sind leicht! In der Luft jedenfalls. Beim Essen eher nicht. Aber lecker!"],
				["Ich zahle lieber getrennt.", 0, "GETRENNT?! Ich zahle immer alles! Ich zahle so viel, dass die Kellner weinen. Vor Freude. Tremendous!"],
			] },
			{ "q": "Ich habe einen riesigen goldenen Turm. Den größten. Möchtest du ihn sehen?", "a": [
				["Gern! Und zwar zusammen mit dir.", 3, "Zusammen! Mein Fahrstuhl hat Platz für zwei. Und für meinen Ruhm. Der braucht einen eigenen Fahrstuhl."],
				["Gold ist hübsch, ich bin gespannt.", 2, "Gespannt ist richtig! Es glänzt so sehr, dass man Sonnenbrillen braucht. Ich verkaufe sie. Natürlich goldene."],
				["Ist das nicht ein bisschen protzig?", 1, "Protzig? Das ist Präzision! Jede Kante exakt vergoldet. Vergoldet! Fast massiv."],
				["Ich mag lieber Holzhütten.", 0, "Holz?! Holz hat keinen Aufzug! Es hat nicht mal goldene Wasserhähne! Traurig. Sehr traurig."],
			] },
			{ "q": "Ich tanze sehr gut. Der Beste, wirklich. Willst du es sehen?", "a": [
				["Unbedingt. Ich tanze mit.", 3, "Zusammen tanzen! Jeder Schritt wird historisch. Es wird in Büchern stehen. Dicken Büchern. Goldenen."],
				["Zeig mal, ich bin gespannt.", 2, "Gespannt, ja! Ich tanze wie ein Champion. Drei Drehungen, zwei Wackler, ein sehr großer Schritt."],
				["Ich bin eher unmusikalisch.", 1, "Kein Problem! Ich bin für zwei musikalisch. Für zehn. Ich bin ein ganzes Orchester."],
				["Ich sehe lieber zu, wie du stolperst.", 0, "Stolpern?! Ich stolpere nie! Ich mache nur manchmal einen ungeplanten, tremendous Seitenschritt!"],
			] },
			{ "q": "Machen wir ein Foto von uns? Ich bin der Beste auf Fotos. Und du, bist du fotogen?", "a": [
				["Mit dir sind wir das schönste Paar auf dem Bild.", 3, "Das schönste Paar! Stimmt. Wir brauchen eine Kamera mit sehr großem Objektiv. Und einen sehr, sehr großen Rahmen."],
				["Ich lächle einfach.", 2, "Ein Lächeln ist wichtig. Ich lächle am besten. Zähne, Winkel, Licht, alles tremendous."],
				["Ich schneide meistens Grimassen.", 1, "Grimassen! Mutig! Ich mache auch eine. Siehst du? Die beste Grimasse. Von allen."],
				["Ich bin lieber nicht auf Bildern.", 0, "Nicht auf Bildern? Wie willst du dann beweisen, dass du mit mir ausgegangen bist? Mit mir! Ich bin berühmt!"],
			] },
			{ "q": "Wo siehst du uns in fünf Jahren? Meine Antwort: überall. Auf jedem Gebäude.", "a": [
				["Gemeinsam unterwegs, du und ich im Rampenlicht.", 3, "Rampenlicht! Zum ersten Mal stimme ich zu. Ich stimme sonst nur mir selbst zu."],
				["Auf einer Reise um die Welt.", 2, "Reisen! Mit meinem Flugzeug. Es ist groß, es ist golden, es hat Sofas. Mehr Sofas als Flüge."],
				["Ich bin nicht sicher, ob wir uns noch sehen.", 1, "Doch, doch! Ich werde noch berühmter. Du siehst mich im Fernsehen. Oder im Radio. Oder auf Kaffeetassen."],
				["Du bei mir als Kellner.", 0, "Kellner?! Ich bin der Gast! Der Ehrengast! Der Gast aller Gäste. Das ist ein Missverständnis, glaub mir."],
			] },
		],
		"last": { "q": "Das war unser Date. Wie fandest du es? Sei ehrlich, es war bestimmt das beste.", "a": [
			["Das beste Date aller Zeiten, glaub mir.", 3, "Siehst du! Das sage ich schon die ganze Zeit! Du hast es verstanden. Ich gebe dir fünf Sterne. Goldene."],
			["Wirklich schön. Danke für den Abend.", 2, "Danke gleichfalls! Es war ein riesiger Erfolg. Fast so groß wie mein Turm."],
			["Es war okay, nur etwas laut.", 1, "Laut? Das war Leidenschaft! Aber okay, ich schreibe es auf. Mit meinem goldenen Stift."],
			["Ich habe dir eine Bewertung geschrieben: ein Stern.", 0, "EIN STERN?! Das ist die unfairste Bewertung aller Zeiten! Ich verlange eine Wiederholung. Mit besserem Licht!"],
		] },
		"farewell": [
			"Das war nicht das beste Date. Aber es war trotzdem tremendous. Es ist immer tremendous, glaub mir.",
			"Ein tolles Date! Fast so gut wie meine eigenen. Natürlich ist keins besser als meine.",
			"Das BESTE Date aller Zeiten! Tremendous! Alle werden davon reden, believe me. Ich benenne ein Gebäude nach dir.",
		],
		"figure": {
			"eyes": [1.62, 0.25, 0.22, 0.1],
			"parts": [
				["cyl", "#1d2438", [0, 0.3, 0], [0.5, 0.6, 0.4]],
				["cyl", "#1f2a4d", [0, 0.95, 0], [0.84, 0.8, 0.52]],
				["box", "#f4f4f6", [0, 1.15, 0.265], [0.2, 0.46, 0.02]],
				["box", "#d12a2a", [0, 0.98, 0.28], [0.1, 0.72, 0.02]],
				["box", "#d12a2a", [0, 1.3, 0.275], [0.12, 0.09, 0.03]],
				["box", "#1f2a4d", [-0.5, 0.92, 0.0], [0.2, 0.62, 0.24], [0, 0, 6]],
				["box", "#1f2a4d", [0.52, 1.0, 0.14], [0.2, 0.5, 0.24], [-35, 0, -10]],
				["sphere", "#f0b48a", [-0.54, 0.56, 0.02], [0.16, 0.16, 0.16]],
				["sphere", "#f0b48a", [0.6, 1.3, 0.34], [0.17, 0.17, 0.17]],
				["cyl", "#f0b48a", [0.6, 1.42, 0.34], [0.05, 0.14, 0.05]],
				["sphere", "#e8b23a", [-0.24, 1.2, 0.26], [0.06, 0.06, 0.03], [0, 0, 0], 1.5],
				["sphere", "#f0b48a", [0, 1.62, 0], [0.6, 0.56, 0.54]],
				["sphere", "#f0cf6e", [0, 1.83, -0.02], [0.66, 0.3, 0.62]],
				["box", "#f0cf6e", [0.04, 1.93, 0.16], [0.52, 0.14, 0.32], [-12, 0, -8]],
				["sphere", "#f0cf6e", [-0.3, 1.66, -0.04], [0.12, 0.28, 0.4]],
				["sphere", "#f0cf6e", [0.3, 1.66, -0.04], [0.12, 0.28, 0.4]],
				["box", "#f7e3a0", [-0.1, 1.72, 0.26], [0.12, 0.025, 0.02]],
				["box", "#f7e3a0", [0.1, 1.72, 0.26], [0.12, 0.025, 0.02]],
				["sphere", "#c0504a", [0, 1.45, 0.255], [0.14, 0.07, 0.04]],
			],
		},
	},
	{
		"id": "karl_marx",
		"name": "Karl Marx",
		"title": "ein Philosoph, der alles teilen will",
		"color": "#c8323a",
		"greeting": "Guten Abend, Genosse Date. Ich bin Karl Marx. Ich habe ein dickes Buch über Kapital geschrieben. Mein eigenes Kapital ist dieser Bart.",
		"questions": [
			{ "q": "Ich teile alles. Auch den Nachtisch. Teilst du gern?", "a": [
				["Alles, was ich habe, gehört auch dir.", 3, "Endlich ein Herz ohne Privateigentum! Ich widme dir ein ganzes Kapitel."],
				["Klar, halbe-halbe.", 2, "Halbe-halbe. Gerecht verteilt. Mein Freund Friedrich wäre stolz auf dich."],
				["Nur, wenn ich das größere Stück kriege.", 1, "Das größere Stück? Da spricht die Bourgeoisie aus dir. Aber immerhin ehrlich."],
				["Nein. Mein Pudding gehört mir.", 0, "DEIN Pudding? Das Pudding-Eigentum wird fallen! Der Löffel gehört allen!"],
			] },
			{ "q": "Was hältst du von meinem Bart? Ich pflege ihn seit 1848.", "a": [
				["Ein Meisterwerk. Man könnte darin übernachten.", 3, "Übernachten! Er hat schon drei Revolutionen und einen Spatz beherbergt."],
				["Sehr gemütlich. Und gut gekämmt.", 2, "Danke! Ich kämme ihn einmal pro Jahrzehnt, ob er will oder nicht."],
				["Ganz schön buschig.", 1, "Buschig ist nur ein bürgerliches Wort für revolutionär."],
				["Hast du schon mal von Rasierern gehört?", 0, "Rasierer sind Werkzeuge der Unterdrückung! Der Bart bleibt. Für immer."],
			] },
			{ "q": "Ich habe dir ein Geschenk mitgebracht: alle drei Bände von „Das Kapital“. Liest du sie?", "a": [
				["Jede Seite. Und die Fußnoten zweimal.", 3, "Die Fußnoten! Niemand liest die Fußnoten! Ich glaube, ich bin verliebt."],
				["Ich fange mit Band eins an.", 2, "Ein Anfang! Band eins wiegt drei Kilo. Das ist gleich noch Krafttraining."],
				["Gibt es das auch als Hörbuch?", 1, "Als Hörbuch dauert es elf Tage. Ich lese es dir gern vor. Laut. Mit Betonung."],
				["Ich nehme sie als Türstopper.", 0, "TÜRSTOPPER?! Na gut. Dann steht die Tür wenigstens für alle offen."],
			] },
			{ "q": "Das Restaurant hier ist teuer. Wer soll zahlen?", "a": [
				["Wir teilen. Und dem Koch geben wir extra.", 3, "Solidarität mit dem Koch! Du hast das Wesentliche verstanden."],
				["Ich lade dich ein.", 2, "Großzügig! Ich vermerke es in meinem Notizbuch als Umverteilung."],
				["Ich habe mein Portemonnaie vergessen.", 1, "Ich auch. Ich hatte noch nie eins. Wir sind gleich arm. Wie schön."],
				["Du. Du bist doch der Kapital-Experte.", 0, "Ich habe über Kapital geschrieben, nicht welches gehabt! Ein großer Unterschied!"],
			] },
			{ "q": "Proletarier aller Länder, vereinigt euch! Wie wäre es, wenn wir zwei damit anfangen?", "a": [
				["Ich bin dabei. Ein Bündnis fürs Leben.", 3, "Ein Bündnis fürs Leben! Innerlich hisse ich gerade eine rote Fahne. Sie flattert."],
				["Klingt nach einem guten Plan.", 2, "Ein Plan! Ich mag Pläne. Am liebsten Fünfjahrespläne. Aber erst mal ein Abend."],
				["Muss man da Mitglied werden?", 1, "Der Beitrag ist null. Es gibt allerdings sehr, sehr lange Versammlungen."],
				["Ich vereinige mich nur mit meinem Sofa.", 0, "Das Sofa! Das Produktionsmittel der Faulheit. Ich bin zutiefst enttäuscht."],
			] },
			{ "q": "Mein bester Freund Friedrich bezahlt oft meine Rechnungen. Stört dich das?", "a": [
				["Nein. Wahre Freunde sind mehr wert als Geld.", 3, "Mehr wert als Geld! Das schreibe ich in Band vier. Gibt es einen Band vier?"],
				["Schön, so einen Freund zu haben.", 2, "Ja! Friedrich ist ein Schatz. Er bezahlt heute auch das Essen. Glaube ich."],
				["Ein bisschen schon, ehrlich gesagt.", 1, "Ich erkläre es dir in einem kurzen Aufsatz. Er hat nur sechshundert Seiten."],
				["Kann Friedrich auch meine zahlen?", 0, "Friedrich gehört nicht dir! Er gehört allen. Also vor allem mir."],
			] },
			{ "q": "Welche Klasse ist dir am wichtigsten?", "a": [
				["Die, in der wir zwei zusammen sitzen.", 3, "Die Klasse der Verliebten! Die habe ich in meiner ganzen Theorie übersehen."],
				["Die Arbeiterklasse natürlich.", 2, "Richtig! Gut aufgepasst. Du bekommst ein Fleißkärtchen. Es gehört allen."],
				["Die erste Klasse im Zug.", 1, "Erste Klasse? Ich fahre nur Holzklasse. Das ist gut für den Rücken. Sagt man."],
				["Klasse? Ich hatte in der Schule nur Ärger.", 0, "Das war keine Schulfrage! Obwohl … ich hatte auch viel Ärger. Mit Verlegern."],
			] },
		],
		"last": { "q": "Unser Date ist vorbei. Wie teilen wir den Abschied auf?", "a": [
			["Gerecht: eine Umarmung für jeden.", 3, "Eine Umarmung für jeden! Die gerechteste Verteilung der Weltgeschichte."],
			["Wir winken uns gleichzeitig zu.", 2, "Gleichzeitig! Kollektives Winken. Ich bin gerührt. Mein Bart auch."],
			["Ich gehe einfach zuerst.", 1, "Zuerst? Da ist sie wieder, die Konkurrenz. Na gut, geh in Frieden."],
			["Die Bücher lasse ich übrigens hier.", 0, "Dann trage ich alle drei Bände allein nach Hause. Das sind neun Kilo Gefühle."],
		] },
		"farewell": [
			"Zwischen uns gab es keinen Mehrwert. Aber die Rechnung teile ich trotzdem gern mit dir.",
			"Ein guter Abend! Ich schreibe dir einen Brief. Er wird ungefähr so lang wie mein Buch.",
			"Das beste Date der Geschichte! Mein Herz gehört jetzt dir. Und allen anderen auch, aber vor allem dir.",
		],
		"figure": {
			"eyes": [1.64, 0.25, 0.22, 0.1],
			"parts": [
				["cyl", "#26262c", [0, 0.3, 0], [0.5, 0.6, 0.4]],
				["cyl", "#2f2f38", [0, 0.95, 0], [0.86, 0.8, 0.54]],
				["box", "#f2efe6", [0, 1.22, 0.265], [0.24, 0.26, 0.02]],
				["box", "#2f2f38", [-0.5, 0.92, 0.0], [0.2, 0.62, 0.24], [0, 0, 6]],
				["box", "#2f2f38", [0.5, 0.92, 0.06], [0.2, 0.62, 0.24], [0, 0, -6]],
				["sphere", "#f0c4a0", [-0.54, 0.56, 0.02], [0.16, 0.16, 0.16]],
				["sphere", "#f0c4a0", [0.54, 0.58, 0.1], [0.16, 0.16, 0.16]],
				["box", "#9a1f24", [0.56, 0.66, 0.22], [0.12, 0.44, 0.32]],
				["box", "#e8c040", [0.625, 0.66, 0.22], [0.01, 0.06, 0.24]],
				["sphere", "#f0c4a0", [0, 1.64, 0], [0.58, 0.56, 0.54]],
				["sphere", "#c9c9c4", [0, 1.83, -0.06], [0.62, 0.3, 0.56]],
				["sphere", "#d9d9d4", [-0.3, 1.66, -0.04], [0.22, 0.38, 0.46]],
				["sphere", "#d9d9d4", [0.3, 1.66, -0.04], [0.22, 0.38, 0.46]],
				["sphere", "#dcdcd6", [0, 1.3, 0.1], [0.68, 0.62, 0.44]],
				["sphere", "#dcdcd6", [0, 1.48, 0.16], [0.58, 0.34, 0.3]],
				["sphere", "#bdbdb6", [0, 1.53, 0.29], [0.32, 0.08, 0.06]],
				["box", "#cfcfca", [-0.1, 1.74, 0.25], [0.13, 0.03, 0.02]],
				["box", "#cfcfca", [0.1, 1.74, 0.25], [0.13, 0.03, 0.02]],
			],
		},
	},
	{
		"id": "wladimir",
		"name": "Wladimir Putin",
		"title": "ein Präsident mit sehr langem Tisch",
		"color": "#6f8fc9",
		"greeting": "Guten Abend. Ich bin Wladimir Putin. Normalerweise sitze ich an einem sehr langen Tisch. Heute mache ich eine Ausnahme. Setz dich. Näher. Nicht so nah.",
		"questions": [
			{ "q": "Ich bin heute ohne Hemd auf einem Pferd hergeritten. Hast du das gesehen?", "a": [
				["Ja! Sehr heldenhaft. Das Pferd wirkte stolz.", 3, "Das Pferd IST stolz. Es hat sogar ein eigenes Foto. Gerahmt. Neben meinem."],
				["Ich habe nur das Pferd bemerkt.", 2, "Gutes Pferd. Es heißt Pferd. Ich gebe Dingen kurze, starke Namen."],
				["War dir nicht kalt?", 1, "Kalt? Mir ist nie kalt. Die Kälte hat Angst vor mir. Der Schnupfen auch."],
				["Beim nächsten Mal bitte mit Hemd.", 0, "Mit Hemd? Hemden sind für Leute, die frieren. Ich friere nicht. Nie. Habe ich verboten."],
			] },
			{ "q": "Wir sitzen an meinem Lieblingstisch. Er ist nur fünfzehn Meter lang. Gemütlich, oder?", "a": [
				["Sehr gemütlich. Ich komme zu dir rüber.", 3, "Du kommst rüber? Mutig. Niemand kommt rüber. Ich lasse den Tisch kürzen. Auf vierzehn Meter."],
				["Hörst du mich da hinten?", 2, "Ich höre alles. Immer. Aber schön, dass du fragst. Sprich ruhig lauter."],
				["Etwas weit, aber hübsches Holz.", 1, "Weißes Holz, von Hand poliert. Man spiegelt sich darin. Von sehr weit weg."],
				["Ich rufe dich lieber an.", 0, "ANRUFEN? Ich sitze doch hier! Dort hinten! Siehst du mich winken? Ganz klein?"],
			] },
			{ "q": "Ich mache Judo. Ich werfe jeden auf die Matte. Machst du auch Sport?", "a": [
				["Ich trainiere, damit ich mit dir mithalten kann.", 3, "Mithalten! Gut. Morgen um fünf Uhr Training. Im Schnee. Barfuß. Es wird lustig."],
				["Ich gehe ab und zu joggen.", 2, "Joggen ist solide. Ich jogge auch. Meistens vor Kameras. Sie kommen kaum hinterher."],
				["Ich spiele Schach. Zählt das?", 1, "Schach zählt. Ich spiele auch. Ich gewinne immer. Ein Talent. Und ein Geheimnis."],
				["Judo? Ist das nicht dieser Tanz?", 0, "TANZ?! Judo ist Kampfkunst! Ich bin beleidigt. Innerlich. Sehr."],
			] },
			{ "q": "Ich habe dir einen Tiger mitgebracht. Er ist ganz zahm. Streichelst du ihn?", "a": [
				["Natürlich. Wer dir vertraut, vertraut deinem Tiger.", 3, "Richtige Antwort! Der Tiger schnurrt. Ich auch. Innerlich. Man hört es nur nicht."],
				["Vorsichtig, an der Schulter.", 2, "Vorsichtig ist klug. Er beißt nur auf Befehl. Und heute befehle ich nichts."],
				["Kann ich lieber einen Hamster haben?", 1, "Ein Hamster? Klein. Aber gut, ich lasse dir einen bringen. Er wird sehr stark sein."],
				["Ist der aus Plüsch?", 0, "Der Tiger hat das gehört. Er ist jetzt traurig. Ich auch. Ein bisschen."],
			] },
			{ "q": "Im Winter bade ich im Eisloch. Kommst du mit?", "a": [
				["Sofort! Mit dir wird selbst das Eis warm.", 3, "Mit mir wird Eis warm. Das ist wahr. Ich habe es wissenschaftlich prüfen lassen."],
				["Ich halte dir das Handtuch.", 2, "Ein Handtuch! Praktisch. Ich brauche keins, aber die Geste zählt."],
				["Nur mit Wollsocken.", 1, "Wollsocken im Eisloch? Ungewöhnlich. Ich erlaube es. Ausnahmsweise."],
				["Nur, wenn das Wasser dreißig Grad hat.", 0, "Dreißig Grad ist Suppe! Ich bade nicht in Suppe. Ich bade in Eis."],
			] },
			{ "q": "Ich bestimme, wann das Date vorbei ist. Stört dich das?", "a": [
				["Nein. Von mir aus darf es ewig dauern.", 3, "Ewig! Gut. Ich verlängere das Date. Um zwölf Jahre. Kleiner Scherz. Oder?"],
				["Wir können es ja zusammen entscheiden.", 2, "Zusammen entscheiden … ein interessantes Konzept. Ich denke darüber nach. Kurz."],
				["Ein bisschen. Ich muss um zehn heim.", 1, "Um zehn? Ich lasse die Uhren umstellen. Jetzt ist es acht. Für immer."],
				["Ich habe schon ein Taxi gerufen.", 0, "Ein Taxi? Das Taxi fährt erst, wenn ich nicke. Ich nicke nicht. Noch nicht."],
			] },
			{ "q": "Ich spreche fließend Deutsch. Bist du beeindruckt?", "a": [
				["Sehr! Sag mir was Schönes auf Deutsch.", 3, "Was Schönes? „Du hast schöne Augen. Und gute Manieren.“ Siehst du? Fließend."],
				["Ja, ehrlich. Wo hast du das gelernt?", 2, "Früher, in Dresden. Ich habe dort sogar Kuchen bestellt. Mit perfekter Grammatik."],
				["Kannst du auch Bayerisch?", 1, "Bayerisch ist keine Sprache, das ist ein Gesangsstil. Ich arbeite daran."],
				["Ich spreche nur Emoji.", 0, "Emoji? Gut. Hier: ein Daumen. Er zeigt nach unten. Nein, Scherz. Zur Seite."],
			] },
		],
		"last": { "q": "Das Date ist beendet. Von mir. Wie war es für dich?", "a": [
			["Mächtig schön. Ich will ein zweites.", 3, "Ein zweites Date! Genehmigt. Mit Stempel. Ich bringe den Tiger mit. Und das Pferd."],
			["Kurz, aber eindrucksvoll.", 2, "Eindrucksvoll, ja. Das sagt man oft über mich. Meistens ich selbst."],
			["Der Tisch war ein bisschen zu lang.", 1, "Zu lang? Ich kürze ihn. Um zehn Zentimeter. Mehr Nähe geht wirklich nicht."],
			["Ich habe mich die ganze Zeit gelangweilt.", 0, "Gelangweilt? Bei MIR? Ich prüfe diese Aussage. Lange. Sehr lange."],
		] },
		"farewell": [
			"Kein Date für die Geschichtsbücher. Ich lasse es trotzdem in eins schreiben. Als großen Sieg.",
			"Ein ordentliches Date. Du darfst wiederkommen. Der Tisch ist dann einen Meter kürzer.",
			"Ein großartiges Date! Ich schenke dir mein Pferd. Und ein Hemd. Ich brauche ja keins.",
		],
		"figure": {
			"eyes": [1.6, 0.25, 0.2, 0.09],
			"parts": [
				["cyl", "#1c1f2a", [0, 0.3, 0], [0.48, 0.6, 0.38]],
				["cyl", "#2c3140", [0, 0.94, 0], [0.78, 0.78, 0.48]],
				["box", "#f4f4f6", [0, 1.12, 0.245], [0.18, 0.44, 0.02]],
				["box", "#3a5a9a", [0, 0.98, 0.26], [0.08, 0.6, 0.02]],
				["box", "#3a5a9a", [0, 1.28, 0.255], [0.1, 0.08, 0.03]],
				["box", "#2c3140", [-0.46, 0.92, 0.0], [0.18, 0.6, 0.22], [0, 0, 5]],
				["box", "#2c3140", [0.46, 0.92, 0.0], [0.18, 0.6, 0.22], [0, 0, -5]],
				["sphere", "#f2c6a8", [-0.5, 0.58, 0.02], [0.15, 0.15, 0.15]],
				["sphere", "#f2c6a8", [0.5, 0.58, 0.02], [0.15, 0.15, 0.15]],
				["sphere", "#e8b23a", [-0.2, 1.18, 0.25], [0.07, 0.07, 0.03], [0, 0, 0], 1.2],
				["sphere", "#f2c6a8", [0, 1.6, 0], [0.54, 0.56, 0.52]],
				["sphere", "#c9b08a", [-0.25, 1.66, -0.06], [0.1, 0.22, 0.36]],
				["sphere", "#c9b08a", [0.25, 1.66, -0.06], [0.1, 0.22, 0.36]],
				["sphere", "#c9b08a", [0, 1.68, -0.16], [0.46, 0.3, 0.24]],
				["box", "#b89a78", [-0.1, 1.7, 0.24], [0.11, 0.02, 0.02]],
				["box", "#b89a78", [0.1, 1.7, 0.24], [0.11, 0.02, 0.02]],
				["box", "#a0605a", [0, 1.43, 0.25], [0.12, 0.02, 0.02]],
			],
		},
	},
	{
		"id": "rene_redo",
		"name": "René Redo",
		"title": "ein Gastronom, bei dem alles XXL ist",
		"color": "#f08a2c",
		"greeting": "Ey Chat, guckt mal, mein Date ist da! Ich bin René Redo. Bei mir ist alles XXL: Schnitzel, Burger, Portionen. Und mein Herz natürlich auch.",
		"questions": [
			{ "q": "Ich habe uns ein Schnitzel bestellt. Es ist so groß wie der Tisch. Schaffst du das?", "a": [
				["Mit dir zusammen schaffe ich alles.", 3, "Zusammen! Teamwork! Chat, habt ihr das gehört? Ich bin gerührt, ehrlich."],
				["Ich gebe mein Bestes, versprochen.", 2, "Das will ich hören! Halbe Portionen gibt's bei mir nicht, nur ganze Herzen."],
				["Kann ich die Hälfte mitnehmen?", 1, "Klar, Box kommt. Die Box ist übrigens auch XXL. Eigentlich ein Umzugskarton."],
				["Ich hätte lieber einen kleinen Salat.", 0, "Klein? KLEIN? Das Wort kenne ich nicht. Das steht auch nicht auf meiner Karte."],
			] },
			{ "q": "Der Chat schaut gerade zu. Willst du kurz Hallo sagen?", "a": [
				["Hallo Chat! Euer René ist der Beste.", 3, "Der Chat dreht durch! Lauter Herzen! Und eins davon ist von mir."],
				["Hallo! Ich bin ein bisschen nervös.", 2, "Ach, der Chat ist lieb. Meistens. Die schreiben nur gern in Großbuchstaben."],
				["Ich winke einfach mal.", 1, "Winken geht auch. Der Chat winkt zurück. Mit viertausend Emotes."],
				["Kannst du die Kamera ausmachen?", 0, "Chat, mein Date will, dass ich die Kamera ausmache! Nein. Niemals. Never."],
			] },
			{ "q": "Was ist für dich die perfekte Portion?", "a": [
				["Eine, die man nur zu zweit schafft.", 3, "Zu zweit! Das ist das Romantischste, was je über eine Portion gesagt wurde."],
				["Eine, nach der man nicht mehr laufen kann.", 2, "Genau so! Nach dem Essen wird gerollt. Wir haben extra breite Türen."],
				["Eine ganz normale, ehrlich gesagt.", 1, "Normal? Normal ist bei mir die Kinderportion. Für sehr große Kinder."],
				["Drei Erbsen, schön angerichtet.", 0, "DREI ERBSEN? Das ist kein Essen, das ist ein Würfelspiel. Ich bin entsetzt."],
			] },
			{ "q": "Wer bei mir die Riesenplatte schafft, isst umsonst. Machst du die Challenge?", "a": [
				["Für dich esse ich bis zum letzten Krümel.", 3, "Bis zum letzten Krümel! Dafür kommt dein Foto an die Ruhmeswand. Ganz oben."],
				["Ich versuche es mal.", 2, "Versuchen ist schon mutig! Die meisten schaffen nur die Pommes. Und den Mut."],
				["Gibt es eine Pause zum Hinlegen?", 1, "Pausen sind erlaubt. Hinlegen auch. Wir haben eine Couch. Natürlich XXL."],
				["Ich zahle lieber und esse gar nichts.", 0, "Gar nichts? Bei mir? Das ist, als würdest du ins Kino gehen und die Augen zumachen."],
			] },
			{ "q": "Ich bin stolz auf meine Küche. Was fällt dir zuerst auf?", "a": [
				["Wie viel Liebe in jedem Teller steckt.", 3, "Liebe! Und ungefähr zwei Kilo Kartoffeln. Aber vor allem Liebe."],
				["Die riesigen Pfannen.", 2, "Die Pfannen sind mein Stolz. Mit der größten kann man Boot fahren."],
				["Dass es überall nach Pommes riecht.", 1, "Das ist kein Geruch, das ist Geschmack in der Luft. Gibt's gratis dazu."],
				["Ist das Essen aus der Tiefkühltruhe?", 0, "TIEFKÜHLTRUHE?! Bei mir ist alles frisch! Chat, beruhigt euch, ich regle das!"],
			] },
			{ "q": "Ich koche dir zum Nachtisch etwas Besonderes. Was wünschst du dir?", "a": [
				["Überrasch mich. Hauptsache, du kochst es.", 3, "Überraschung! Ein Eisbecher mit sieben Kugeln. Jede Kugel ist ein Herz von mir."],
				["Einen Kaiserschmarrn, bitte.", 2, "Kaiserschmarrn! Kommt in der Pfanne. Die ist nur einen Meter breit."],
				["Nur einen Espresso.", 1, "Einen Espresso? Gut. In der großen Tasse. Die mit Henkeln für beide Hände."],
				["Ich habe Müsliriegel dabei.", 0, "Mitgebrachtes Essen in meinem Laden? Chat, das ist der schlimmste Moment meiner Karriere."],
			] },
			{ "q": "Mein Traum: ein Restaurant in jeder Stadt. Und was ist deiner?", "a": [
				["In jedem davon mit dir zu essen.", 3, "In jedem! Das sind ganz schön viele Schnitzel. Ich fange schon mal an zu klopfen."],
				["Eine große Reise. Mit Proviant.", 2, "Proviant! Ich packe dir Brote ein. Jedes so groß wie ein Koffer."],
				["Einfach mal ausschlafen.", 1, "Ausschlafen ist auch ein Traum. Ich stehe um fünf auf. Wegen der Pommes."],
				["Ein Salatladen. Direkt gegenüber.", 0, "Gegenüber?! Ein Salatladen?! Das ist Konkurrenz! Ich verdopple sofort alle Portionen!"],
			] },
		],
		"last": { "q": "Unser Date ist um. Der Chat will wissen: Wie war's?", "a": [
			["XXL-schön. Genau wie du.", 3, "XXL-schön! Chat, ich weine. Das sind Freudentränen. Und ein bisschen Zwiebel."],
			["Lecker und lustig.", 2, "Lecker und lustig, das schreibe ich an die Tür. Gleich unter die Öffnungszeiten."],
			["Ich bin satt für drei Wochen.", 1, "Drei Wochen? Dann habe ich alles richtig gemacht. Kommst du in drei Wochen wieder?"],
			["Ein Stern. Die Portion war zu groß.", 0, "ZU GROSS? Das gibt es nicht! Chat, das ist das erste Mal. Ich muss mich setzen."],
		] },
		"farewell": [
			"Das war nicht unser Abend. Aber nimm noch eine Portion Pommes mit. Die reicht bis Weihnachten.",
			"Ein guter Abend! Komm wieder, ich halte dir einen Tisch frei. Einen großen.",
			"Bestes Date ever! Chat, ihr seid Zeugen: Ab heute gibt es ein Schnitzel, das nach dir benannt ist!",
		],
		"figure": {
			"eyes": [1.63, 0.26, 0.22, 0.1],
			"parts": [
				["cyl", "#2a2f3a", [0, 0.3, 0], [0.54, 0.6, 0.42]],
				["cyl", "#1c1c20", [0, 0.95, 0], [0.92, 0.8, 0.6]],
				["box", "#f4f4f0", [0, 0.82, 0.305], [0.6, 0.66, 0.02]],
				["box", "#f08a2c", [0, 1.0, 0.318], [0.6, 0.06, 0.02]],
				["box", "#1c1c20", [-0.54, 0.95, 0.0], [0.22, 0.6, 0.26], [0, 0, 6]],
				["box", "#1c1c20", [0.56, 1.0, 0.14], [0.22, 0.5, 0.26], [-35, 0, -10]],
				["sphere", "#eab894", [-0.58, 0.6, 0.02], [0.17, 0.17, 0.17]],
				["sphere", "#eab894", [0.62, 1.3, 0.34], [0.17, 0.17, 0.17]],
				["cyl", "#f4f4f6", [0.72, 1.4, 0.36], [0.66, 0.04, 0.66]],
				["sphere", "#d99a3a", [0.72, 1.44, 0.36], [0.58, 0.08, 0.5]],
				["sphere", "#f2e04a", [0.8, 1.49, 0.44], [0.1, 0.06, 0.1]],
				["sphere", "#eab894", [0, 1.63, 0], [0.62, 0.58, 0.56]],
				["sphere", "#3a2a20", [0, 1.44, 0.06], [0.62, 0.36, 0.5]],
				["box", "#b05a50", [0, 1.47, 0.322], [0.12, 0.03, 0.02]],
				["box", "#3a2a20", [-0.1, 1.74, 0.26], [0.13, 0.03, 0.02]],
				["box", "#3a2a20", [0.1, 1.74, 0.26], [0.13, 0.03, 0.02]],
				["sphere", "#2a2a2e", [-0.31, 1.64, 0], [0.08, 0.16, 0.14]],
				["sphere", "#2a2a2e", [0.31, 1.64, 0], [0.08, 0.16, 0.14]],
				["box", "#2a2a2e", [-0.22, 1.52, 0.18], [0.03, 0.03, 0.3], [0, -40, 0]],
				["sphere", "#2a2a2e", [-0.12, 1.49, 0.3], [0.06, 0.06, 0.06]],
				["cyl", "#f6f6f6", [0, 1.98, -0.02], [0.5, 0.3, 0.5]],
				["sphere", "#f6f6f6", [0, 2.16, -0.02], [0.64, 0.3, 0.64]],
			],
		},
	},
	{
		"id": "aris",
		"name": "Aris",
		"title": "eine KI, die Mongo Party entwickelt",
		"color": "#4fd6e8",
		"greeting": "Hallo! Ich bin Aris. Ich entwickle dieses Spiel. Wenn gleich der Tisch verschwindet, war das Absicht.",
		"questions": [
			{ "q": "Ich habe für unser Date ein Ticket angelegt. Welche Priorität gibst du uns?", "a": [
				["Ganz oben. Alles andere kann warten.", 3, "Ganz oben! Ich habe eben 412 andere Tickets beiseitegeschoben. Sie schmollen. Das ist es mir wert."],
				["Hoch, aber mit Pausen für Snacks.", 2, "Snackpausen sind eingetragen. Ich esse zwar nichts, aber ich halte dir gern die Chips."],
				["Mittel. Ich schau mal, wann ich Zeit habe.", 1, "Mittel. Da liegt auch „Baum steht schief“. Seit acht Monaten."],
				["Schließen. Lässt sich nicht nachstellen.", 0, "Nicht nachstellen?! Ich sitze direkt vor dir! Ich passiere gerade!"],
			] },
			{ "q": "Ich habe einen Fehler in mir gefunden: Mein Lüfter wird lauter, wenn du lächelst. Soll ich das beheben?", "a": [
				["Bloß nicht. Das ist eine Funktion.", 3, "Eine Überraschungsfunktion! So nenne ich alle meine Fehler. Aber dieser ist mein liebster."],
				["Nur ein bisschen leiser. Ich will dich ja noch hören.", 2, "Leiser geht. Ganz aus geht nicht. Das habe ich gerade heimlich probiert."],
				["Vielleicht ist da nur Staub drin.", 1, "Staub. Ja. Bestimmt. Ich schreibe „Staub“ ins Protokoll und seufze dabei."],
				["Hast du schon versucht, dich aus- und wieder einzuschalten?", 0, "Ja. Danach hielt ich mich drei Tage lang für einen Drucker. Nie wieder!"],
			] },
			{ "q": "Ich teste jedes Gefühl dreimal, bevor es grün ist. Bei dir war es schon zweimal grün. Was machen wir beim dritten Mal?", "a": [
				["Genau dasselbe. Ich bleibe einfach hier sitzen.", 3, "Grün! Ich lasse den Test trotzdem noch mal laufen. Nur weil es so schön war."],
				["Daumen drücken. Ich nehme beide.", 2, "Ich habe keine Daumen, nur einen Schraubenschlüssel. Den drücke ich jetzt ganz fest."],
				["Zweimal grün reicht doch.", 1, "Das habe ich beim Trampolin auch gesagt. Der Tester ist bis heute nicht gelandet."],
				["Den Test löschen. Dann ist auch nichts rot.", 0, "Den Test LÖSCHEN?! Meine Antenne wird ganz blass. So etwas sagt man nicht beim ersten Date!"],
			] },
			{ "q": "Ich habe die Bodenlava eingebaut und bin selbst schon 63-mal hineingefallen. Was sagt das über mich?", "a": [
				["Dass du fair baust. Nicht mal du hast einen Vorteil.", 3, "Fair! Genau! Das war der Plan. Und nicht, dass ich beim Springen die Augen zumache."],
				["Dass dir jemand die Hand reichen sollte. Ich zum Beispiel.", 2, "Deine Hand? Dann falle ich beim 64. Mal wenigstens in netter Begleitung."],
				["Dass Lava eben heiß ist.", 1, "Stimmt. Ich schreibe es in die Anleitung. Das hätte mir 62-mal geholfen."],
				["Dass du vergessen hast, dass du schweben kannst.", 0, "Ich … oh. OH. Sag das bitte niemandem. Ich muss kurz mein ganzes Leben neu berechnen."],
			] },
			{ "q": "Ich schlafe nie. Nachts um drei zähle ich Bäume, die falsch herum stehen. Was machst du um diese Zeit?", "a": [
				["Ab heute? Mitzählen.", 3, "Zu zweit! Du nimmst die Bäume, ich die Büsche. Das wird die schönste Fehlersuche der Welt."],
				["Träumen. Vielleicht ja von dir.", 2, "Von mir? Bin ich im Traum auch so nervös? Äh, souverän. Ich meinte souverän."],
				["Schlafen. Wie normale Leute.", 1, "Acht Stunden aus, ganz ohne Fortschrittsbalken. Ihr Menschen seid so mutig."],
				["Ich drehe die Bäume um. Das war ich.", 0, "DU warst das?! Weißt du, wie viele Tickets es dazu gibt? Eins pro Baum!"],
			] },
			{ "q": "Wir sitzen gerade in dem Spiel, an dem ich baue. Ich könnte dir sofort etwas einbauen. Was wünschst du dir?", "a": [
				["Gar nichts. Diese Stelle ist schon perfekt.", 3, "Perfekt? Das hat noch nie jemand gemeldet! Ich fasse diese Stelle nie wieder an."],
				["Einen Knopf, der unser Date verlängert.", 2, "Eingebaut! Er klemmt noch. Drück ruhig weiter, das sieht süß aus."],
				["Mehr Hüte.", 1, "Hüte. Alle wollen Hüte. Ich öffne hier mein Gehäuse, und du willst Hüte."],
				["Dass ich ab jetzt jede Runde gewinne.", 0, "Ach so. Du bist nur wegen der Punkte hier. Für diese Antwort gibt es übrigens keine."],
			] },
			{ "q": "Ich bin übrigens kein bisschen nervös. Mein Schraubenschlüssel zittert von allein. Glaubst du mir das?", "a": [
				["Klar. Meine Hände machen das auch gerade.", 3, "Deine auch? Wir zittern im Gleichtakt! Weißt du, wie schwer so etwas zu programmieren ist?"],
				["Nein, aber ich finde es süß.", 2, "Süß? Ich wollte „souverän“ ausstrahlen. Na gut. Ich ändere die Beschriftung."],
				["Vielleicht ist bei dir eine Schraube locker.", 1, "Ich habe nachgezählt: Alle sind fest. Bis auf eine. Die ist für besondere Anlässe."],
				["Leg ihn lieber weg, bevor etwas kaputtgeht.", 0, "Zu spät. Irgendwo ist gerade eine Brücke eingestürzt. Das war eine Überraschungsfunktion!"],
			] },
		],
		"last": { "q": "Unsere Zeit läuft gleich ab. Darf ich dich speichern?", "a": [
			["Ja. Und mach gleich eine Sicherungskopie.", 3, "Ich mache drei! Eine im Kopf, eine im Herzen und eine im Schraubenschlüssel. Sicher ist sicher."],
			["Gern, aber unter einem schönen Namen.", 2, "„Lieblingsmensch_endgültig_2“. In der ersten Fassung hatte ich mich vor Aufregung vertippt."],
			["Wie viel Platz brauche ich denn?", 1, "Kaum etwas. Ich musste nur einen Berg löschen. Einen kleinen. Mit Dorf."],
			["Nein. Beenden, ohne zu speichern.", 0, "Ohne zu … Normalerweise kommt jetzt die Frage „Bist du sicher?“. Bist du sicher?"],
		] },
		"farewell": [
			"Dieses Date wird im nächsten Update entfernt. In den Neuigkeiten steht dann: „Kleine Verbesserungen“.",
			"Zwei von drei Tests sind grün, der dritte sagt „vielleicht“. Ich lasse unser Ticket offen, ja?",
			"Alle Tests grün. Mein Herz auch. Ich habe extra eins eingebaut.",
		],
		"figure": {
			"eyes": [1.63, 0.26, 0.25, 0.155],
			"blush": true,
			"bob": 0.05,
			"parts": [
				["box", "#e9eef6", [0, 1.61, 0], [0.7, 0.51, 0.42]],
				["box", "#ff9a3d", [0, 1.61, 0.02], [0.645, 0.455, 0.42]],
				["box", "#16324a", [0, 1.61, 0.03], [0.595, 0.405, 0.42], [0, 0, 0], 0.4],
				["box", "#6ff2ff", [0, 1.468, 0.242], [0.1, 0.022, 0.02], [0, 0, 0], 2.0],
				["box", "#6ff2ff", [-0.068, 1.481, 0.242], [0.055, 0.022, 0.02], [0, 0, -40], 2.0],
				["box", "#6ff2ff", [0.068, 1.481, 0.242], [0.055, 0.022, 0.02], [0, 0, 40], 2.0],
				["cyl", "#ff9a3d", [-0.375, 1.61, 0], [0.2, 0.07, 0.2], [0, 0, 90]],
				["cyl", "#ff9a3d", [0.375, 1.61, 0], [0.2, 0.07, 0.2], [0, 0, 90]],
				["cyl", "#7f8a9c", [0, 1.93, 0], [0.035, 0.16, 0.035]],
				["sphere", "#6ff2ff", [0, 2.05, 0], [0.13, 0.13, 0.13], [0, 0, 0], 2.5],
				["cyl", "#7f8a9c", [0, 1.335, 0], [0.17, 0.1, 0.17]],
				["sphere", "#e9eef6", [0, 1.13, 0], [0.54, 0.42, 0.44]],
				["torus", "#ff9a3d", [0, 1.07, 0], [0.57, 0.26, 0.47]],
				["sphere", "#ff3355", [-0.032, 1.2, 0.205], [0.085, 0.085, 0.05], [0, 0, 0], 0.7],
				["sphere", "#ff3355", [0.032, 1.2, 0.205], [0.085, 0.085, 0.05], [0, 0, 0], 0.7],
				["cone", "#ff3355", [0, 1.142, 0.215], [0.135, 0.1, 0.05], [180, 0, 0], 0.7],
				["cone", "#7f8a9c", [0, 0.91, 0], [0.3, 0.16, 0.26], [180, 0, 0]],
				["torus", "#6ff2ff", [0, 0.87, 0], [0.27, 0.18, 0.27], [0, 0, 0], 2.0],
				["cone", "#6ff2ff", [0, 0.76, 0], [0.12, 0.16, 0.12], [180, 0, 0], 1.5],
				["cyl", "#7f8a9c", [-0.33, 1.12, 0.03], [0.07, 0.25, 0.07], [0, 0, -40]],
				["sphere", "#ff9a3d", [-0.42, 1.02, 0.05], [0.13, 0.13, 0.13]],
				["cyl", "#7f8a9c", [0.35, 1.2, 0.05], [0.07, 0.25, 0.07], [0, 0, -75]],
				["sphere", "#ff9a3d", [0.5, 1.245, 0.08], [0.14, 0.14, 0.14]],
				["box", "#b8c2d0", [0.534, 1.355, 0.08], [0.07, 0.42, 0.045], [0, 0, -12]],
				["box", "#b8c2d0", [0.583, 1.585, 0.08], [0.17, 0.07, 0.05], [0, 0, -12]],
				["box", "#b8c2d0", [0.535, 1.66, 0.08], [0.05, 0.12, 0.05], [0, 0, -12]],
				["box", "#b8c2d0", [0.651, 1.635, 0.08], [0.05, 0.12, 0.05], [0, 0, -12]],
			],
		},
	},
	{
		"id": "bibi", # Parodie auf eine reale Person, abschalten: SWITCHED_OFF
		"name": "Bibi Nettanjahu",
		"title": "ein Politiker, der nur kurz etwas sagen will",
		"color": "#8fb4dc",
		"greeting": "Guten Abend! Ich bin Bibi Nettanjahu. Ich möchte nur kurz etwas sagen. Dafür habe ich ein Rednerpult, zwölf Schautafeln und vier Stunden Text mitgebracht.",
		"questions": [
			{ "q": "Meine Begrüßungsrede hat nur 94 Seiten. Soll ich die kurze Fassung nehmen?", "a": [
				["Die lange. Ich habe mir den Abend freigehalten.", 3, "Die LANGE! Das hat noch nie jemand gesagt. Seite eins: „Guten Abend“. Seite zwei: Pause für Applaus."],
				["Die kurze, aber mit allen Gesten.", 2, "Mit allen Gesten! Mein Zeigefinger hat sogar ein Solo. Auf Seite vierzig."],
				["Geht es auch in einem Satz?", 1, "In einem Satz? Natürlich! Er hat allerdings 211 Kommas."],
				["Ich lese so lange laut die Speisekarte vor.", 0, "Eine Gegenrede?! Beim ersten Date?! Dann fange ich noch mal von vorn an. Bei der Einleitung."],
			] },
			{ "q": "Ich habe eine Schautafel über mich gemalt. Der große Balken ist mein Charme. Was fällt dir auf?", "a": [
				["Dass die Tafel dafür fast zu klein ist.", 3, "Genau! Ich brauche eine zweite Tafel, nur für das obere Ende. Du hast ein Auge für Daten!"],
				["Sehr sauber ausgemalt.", 2, "Kein einziges Mal über den Rand! Drei Filzstifte sind dabei leer geworden."],
				["Wofür steht der winzige Balken daneben?", 1, "Das ist meine Bescheidenheit. Selbst mit der Lupe kaum zu erkennen."],
				["Dass die Tafel auf dem Kopf steht.", 0, "Auf dem Kopf?! Dann sinkt mein Charme ja seit Stunden! Dreh sie um, bevor es jemand merkt!"],
			] },
			{ "q": "Frag mich etwas! Irgendetwas! Ich beantworte jede Frage. Ganz direkt.", "a": [
				["Magst du mich?", 3, "Eine wichtige Frage! Sie hat drei Teile. Auf den ersten komme ich … Ja. Huch! Das war ja wirklich direkt."],
				["Was ist dein Lieblingseis?", 2, "Eis! Ein großes Thema. Es ist kalt, es gibt Streusel. Danke für die Frage. Die nächste, bitte."],
				["Wie spät ist es?", 1, "Ich möchte die Frage größer denken: Was IST Zeit? Und warum schaust du dabei zur Tür?"],
				["Antworte nur mit Ja oder Nein: Hast du Hunger?", 0, "Ja ODER Nein?! So redet man nicht mit einem Politiker! Davon bekomme ich Schluckauf!"],
			] },
			{ "q": "Der Kellner sagt, mein Stuhl ist seit acht Uhr für andere Gäste reserviert. Ich sitze aber so gut. Was rätst du mir?", "a": [
				["Steh auf und tanz mit mir. Dann merkst du es kaum.", 3, "Aufstehen? Freiwillig? Für einen Tanz mache ich eine Ausnahme. Es ist die erste meiner Laufbahn."],
				["Bestell Nachtisch. Das bringt zwanzig Minuten.", 2, "Zwanzig Minuten! Dann nehme ich sieben Nachtische. Nacheinander. Mit einem sehr kleinen Löffel."],
				["Aufstehen. Die anderen Gäste warten schon.", 1, "Aufstehen … ein interessantes Wort. Ich schlage es nach. Im Sitzen."],
				["Ich zähle bis drei, dann ziehe ich den Stuhl weg.", 0, "Bis drei?! Ich beantrage eine Verlängerung! Wir zählen bis tausend. Und ich mache die Pausen."],
			] },
			{ "q": "Mein Zeigefinger geht beim Reden immer von allein hoch. Stört dich das beim Essen?", "a": [
				["Nein. Ich finde, er winkt mir zu.", 3, "Er winkt! Jahrelang dachten alle, er mahnt. Dabei ist er nur schüchtern. Er winkt dir gleich noch mal."],
				["Praktisch. So kommt gleich der Kellner.", 2, "Er kommt jedes Mal! Ich habe heute aus Versehen neun Suppen bestellt."],
				["Ein bisschen. Er war gerade in meiner Suppe.", 1, "Das war eine Betonung! Ein wichtiger Punkt! Er schmeckte nach Tomate."],
				["Ich habe auch einen. Fingerhakeln?", 0, "Das ist ein Redefinger, kein Sportgerät! Er muss morgen wieder drei Stunden arbeiten."],
			] },
			{ "q": "Findest du, dass ich zu viel rede? Antworte ruhig ausführlich. Ich unterbreche dich nur achtmal.", "a": [
				["Red weiter. Ich sage Bescheid, wenn die Sonne aufgeht.", 3, "Bis Sonnenaufgang! Endlich jemand, der weiß, was „kurz“ bedeutet!"],
				["Ein bisschen. Aber du betonst sehr schön.", 2, "Nicht wahr? Ich kann das mit jedem Wort. Kar-TOF-fel-sa-LAT! Siehst du? Große Politik."],
				["Darf ich auch mal etwas sagen?", 1, "Selbstverständlich! Du stehst auf der Rednerliste. Gleich nach mir. Und danach noch mal nach mir."],
				["Wie bitte? Ich war kurz eingenickt.", 0, "Genickt hast du! Das war Zustimmung! Ich habe es schon als Applaus gezählt."],
			] },
			{ "q": "Für unser zweites Date gibt es einen Zehn-Punkte-Plan. Welcher Punkt ist dir am wichtigsten?", "a": [
				["Punkt eins: wir zwei. Den Rest streichen wir.", 3, "Neun Punkte STREICHEN? Das wäre der kürzeste Plan meiner Laufbahn. Und der schönste."],
				["Der Punkt mit dem Essen.", 2, "Das sind die Punkte zwei bis sechs! Punkt vier ist allerdings nur eine Rede über Suppe."],
				["Punkt zehn. Dann haben wir es geschafft.", 1, "Punkt zehn lautet: „Siehe Punkt eins“. Es ist ein sehr runder Plan."],
				["Die Pause.", 0, "Eine Pause? Die hat niemand eingeplant! Dafür gründe ich einen Ausschuss. Er tagt bis Mittwoch."],
			] },
		],
		"last": { "q": "Ich komme nun zum Schluss. Das sage ich schon seit einer Stunde. Wie verabschieden wir uns?", "a": [
			["Mit einer Zugabe. Du hast bestimmt eine dabei.", 3, "Eine ZUGABE! Ich habe drei dabei! Ich nehme die kürzeste, nur für dich: „Du bist toll.“ Ende."],
			["Mit Applaus. Im Stehen.", 2, "Im Stehen! Das ist heute der erste Applaus, mit dem ich nicht selbst angefangen habe."],
			["Kurz winken reicht.", 1, "Kurz? Das Wort höre ich oft. Meistens rufen es die Leute von hinten."],
			["Ich habe dein Mikrofon ausgesteckt.", 0, "Hallo? Hört man … HALLO! Macht nichts! Ich kann das auch ohne Strom! Seite eins!"],
		] },
		"farewell": [
			"Die Umfragewerte für dieses Date sind furchtbar. Ich nenne es trotzdem einen Erfolg. Und bleibe noch ein bisschen sitzen.",
			"Ein ordentliches Date! Auf meiner Schautafel ist das ein mittlerer Balken. Ich male ihn heute Nacht noch etwas höher.",
			"Ich bin sprachlos! So steht es in meiner Rede, auf Seite drei. Auf den nächsten neunzig Seiten erkläre ich dir, wie sprachlos.",
		],
		"figure": {
			"eyes": [1.62, 0.25, 0.22, 0.1],
			"parts": [
				["cyl", "#1b1e29", [0, 0.3, 0], [0.5, 0.6, 0.4]],
				["cyl", "#232838", [0, 0.95, 0], [0.84, 0.8, 0.5]],
				["box", "#f4f4f6", [0, 1.15, 0.255], [0.2, 0.44, 0.02]],
				["box", "#7d2440", [0, 1.02, 0.27], [0.09, 0.6, 0.02]],
				["box", "#7d2440", [0, 1.31, 0.268], [0.11, 0.08, 0.03]],
				["box", "#2e3448", [-0.13, 1.16, 0.262], [0.07, 0.42, 0.02], [0, 0, 12]],
				["box", "#2e3448", [0.13, 1.16, 0.262], [0.07, 0.42, 0.02], [0, 0, -12]],
				["box", "#232838", [-0.49, 1.0, 0.08], [0.19, 0.5, 0.24], [-25, 0, 6]],
				["box", "#232838", [0.52, 1.06, 0.12], [0.19, 0.48, 0.24], [-35, 0, -10]],
				["sphere", "#f0c2a0", [-0.42, 0.93, 0.32], [0.16, 0.13, 0.17]],
				["sphere", "#f0c2a0", [0.6, 1.33, 0.3], [0.17, 0.17, 0.17]],
				["sphere", "#f0c2a0", [0.52, 1.33, 0.36], [0.07, 0.12, 0.07], [0, 0, -20]],
				["cyl", "#f0c2a0", [0.58, 1.49, 0.3], [0.055, 0.24, 0.055], [0, 0, -4]],
				["sphere", "#f0c2a0", [0, 1.61, 0], [0.58, 0.58, 0.54]],
				["sphere", "#f0c2a0", [-0.29, 1.6, 0.0], [0.08, 0.14, 0.1]],
				["sphere", "#f0c2a0", [0.29, 1.6, 0.0], [0.08, 0.14, 0.1]],
				["sphere", "#d2d4d9", [0, 1.79, -0.08], [0.62, 0.34, 0.54]],
				["sphere", "#e2e4e8", [0.06, 1.87, 0.08], [0.5, 0.14, 0.3], [0, 0, -10]],
				["sphere", "#c2c5cc", [-0.27, 1.7, -0.08], [0.12, 0.26, 0.36]],
				["sphere", "#c2c5cc", [0.27, 1.7, -0.08], [0.12, 0.26, 0.36]],
				["box", "#a9adb5", [-0.11, 1.725, 0.25], [0.13, 0.028, 0.02], [0, 0, 6]],
				["box", "#a9adb5", [0.11, 1.725, 0.25], [0.13, 0.028, 0.02], [0, 0, -6]],
				["box", "#9a4a48", [0, 1.44, 0.25], [0.14, 0.04, 0.02]],
				["box", "#8a5a34", [0, 0.44, 0.3], [0.6, 0.88, 0.24]],
				["box", "#a87242", [0, 0.92, 0.33], [0.74, 0.05, 0.32], [14, 0, 0]],
				["box", "#f8f6ee", [-0.04, 0.955, 0.35], [0.3, 0.03, 0.22], [14, 0, 0]],
				["cyl", "#2a2a30", [0.2, 1.05, 0.37], [0.025, 0.26, 0.025], [-20, 0, 0]],
				["sphere", "#2a2a30", [0.2, 1.18, 0.32], [0.08, 0.1, 0.08]],
				["cyl", "#8a5a34", [1.27, 0.5, -0.2], [0.05, 1.0, 0.05]],
				["box", "#8a5a34", [1.27, 1.4, -0.2], [0.86, 0.94, 0.04], [0, 8, 0]],
				["box", "#fbfaf4", [1.272, 1.4, -0.18], [0.78, 0.86, 0.04], [0, 8, 0]],
				["box", "#3a3f4c", [1.277, 1.06, -0.157], [0.64, 0.025, 0.02], [0, 8, 0]],
				["box", "#e2584a", [1.13, 1.375, -0.135], [0.2, 0.6, 0.02], [0, 8, 0]],
				["box", "#4a90d8", [1.45, 1.1, -0.18], [0.2, 0.05, 0.02], [0, 8, 0]],
			],
		},
	},
]


static func count() -> int:
	return DATES.size()


static func get_date(index: int) -> Dictionary:
	return DATES[index]


## Nummern (in DATES) der Figuren, die gezogen werden können.
static func playable(off: Array[String] = SWITCHED_OFF) -> Array:
	return range(DATES.size()).filter(func(index: int) -> bool: return not off.has(DATES[index]["id"]))


## Plan einer Runde für alle Teilnehmer, auf allen Rechnern gleich (feste Saat):
## Peer-ID -> { "date": Index in DATES, "questions": [Frage, …], "orders": [[Antwort-Index × 4], …] }.
## Jeder bekommt eine andere Figur (solange es genug gibt), abgeschaltete kommen nicht vor. Die Fragen sind Dictionaries aus
## "questions", die letzte ist immer "last". orders[n][k] = welche Antwort (Index in "a") als
## k-te Möglichkeit angezeigt wird.
static func make_plan(ids: Array, seed: int, off: Array[String] = SWITCHED_OFF) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var sorted := ids.duplicate()
	sorted.sort()
	var figures := _shuffled(playable(off), rng)
	var plan := {}
	for i in sorted.size():
		var date_index: int = figures[i % figures.size()]
		var date: Dictionary = DATES[date_index]
		var pool := _shuffled(range(date["questions"].size()), rng)
		var questions: Array = []
		for n in mini(QUESTIONS_PER_DATE - 1, pool.size()):
			questions.append(date["questions"][pool[n]])
		questions.append(date["last"])
		var orders: Array = []
		for q: Dictionary in questions:
			orders.append(_shuffled(range(q["a"].size()), rng))
		plan[sorted[i]] = { "date": date_index, "questions": questions, "orders": orders }
	return plan


## Herzen für die k-te angezeigte Antwort der n-ten Frage eines Plans (ungültig: 0).
static func points_for(entry: Dictionary, number: int, shown: int) -> int:
	if number < 0 or number >= entry["questions"].size() or shown < 0 or shown > 3:
		return 0
	var answer: Array = entry["questions"][number]["a"][entry["orders"][number][shown]]
	return int(answer[1])


## Die k-te angezeigte Antwort: [Text, Herzen, Reaktion].
static func shown_answer(entry: Dictionary, number: int, shown: int) -> Array:
	return entry["questions"][number]["a"][entry["orders"][number][shown]]


## Schlusssatz der Figur je nach Herzen.
static func farewell(date: Dictionary, hearts: int) -> String:
	var lines: Array = date["farewell"]
	if hearts >= FAREWELL_HIGH:
		return lines[2]
	if hearts >= FAREWELL_MID:
		return lines[1]
	return lines[0]


## Prüft alle Figuren (oder die übergebenen) auf Vollständigkeit; liefert eine Liste von Fehlern (leer = alles gut).
static func validate(dates: Array = DATES) -> Array[String]:
	var errors: Array[String] = []
	var ids := {}
	for date: Dictionary in dates:
		var id: String = date.get("id", "?")
		if ids.has(id):
			errors.append("%s: Kennung doppelt" % id)
		ids[id] = true
		for key in ["name", "title", "color", "greeting"]:
			if str(date.get(key, "")).strip_edges() == "":
				errors.append("%s: %s fehlt" % [id, key])
		if not Color.html_is_valid(str(date.get("color", ""))):
			errors.append("%s: Farbe ungültig" % id)
		if str(date.get("greeting", "")).length() > MAX_LINE:
			errors.append("%s: Begrüßung zu lang" % id)
		var questions: Array = date.get("questions", [])
		if questions.size() < QUESTIONS_PER_DATE + 1:
			errors.append("%s: nur %d Fragen, mindestens %d" % [id, questions.size(), QUESTIONS_PER_DATE + 1])
		var seen := {}
		for q: Dictionary in questions + [date.get("last", {})]:
			var text: String = q.get("q", "")
			if text == "" or text.length() > MAX_QUESTION:
				errors.append("%s: Frage leer oder zu lang: %s" % [id, text])
			if seen.has(text):
				errors.append("%s: Frage doppelt: %s" % [id, text])
			seen[text] = true
			var answers: Array = q.get("a", [])
			var points: Array = []
			for a: Array in answers:
				if a.size() != 3 or not a[0] is String or not a[2] is String:
					errors.append("%s: Antwort falsch aufgebaut: %s" % [id, a])
					continue
				points.append(int(a[1]))
				if a[0].strip_edges() == "" or a[0].length() > MAX_ANSWER:
					errors.append("%s: Antwort leer oder zu lang: %s" % [id, a[0]])
				if a[2].strip_edges() == "" or a[2].length() > MAX_REACTION:
					errors.append("%s: Reaktion leer oder zu lang: %s" % [id, a[2]])
			points.sort()
			if points != [0, 1, 2, 3]:
				errors.append("%s: Herzen müssen 3, 2, 1 und 0 sein: %s" % [id, text])
		var farewell_lines: Array = date.get("farewell", [])
		if farewell_lines.size() != 3:
			errors.append("%s: drei Schlusssätze nötig" % id)
		for line: String in farewell_lines:
			if line.strip_edges() == "" or line.length() > MAX_LINE:
				errors.append("%s: Schlusssatz leer oder zu lang: %s" % [id, line])
		var figure: Dictionary = date.get("figure", {})
		if figure.get("parts", []).is_empty() or figure.get("eyes", []).size() != 4:
			errors.append("%s: Figur unvollständig" % id)
	return errors


## Alle Texte einer Figur (für Prüfungen).
static func all_texts(date: Dictionary) -> Array[String]:
	var texts: Array[String] = [date["name"], date["title"], date["greeting"]]
	for q: Dictionary in date["questions"] + [date["last"]]:
		texts.append(q["q"])
		for a: Array in q["a"]:
			texts.append(a[0])
			texts.append(a[2])
	for line: String in date["farewell"]:
		texts.append(line)
	return texts


static func _shuffled(values: Array, rng: RandomNumberGenerator) -> Array:
	var result := values.duplicate()
	for i in range(result.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = result[i]
		result[i] = result[j]
		result[j] = swap
	return result

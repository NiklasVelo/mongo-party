extends Node
## Controller im Minispiel: macht aus den Knöpfen und Sticks des Controllers dieselben Aktionen (InputMap) wie Tastatur und
## Maus. Das Minispiel fragt weiter nur seine Aktionen ab und merkt den Unterschied nicht; Hinweise mit Platzhaltern
## (Keybinds.fill) nennen dann von selbst den Knopf statt der Taste.
##
##   const PadPlay := preload("res://minigames/shared/pad_play.gd")
##   PadPlay.make(self)                       # in setup(), vor der Anzeige; dazu die Kennung in MODES
##
## Belegung: linker Stick laufen, rechter Stick umschauen und zielen (als Mausbewegung, wenn das Spiel die Maus fängt),
## A springen, X benutzen, Y nachladen, trommeln oder pfeifen, RT schießen/Aktion, LT zielen, LB sprinten, B ducken, zuschauen LB/RB.
## View (PlayStation: Share/Create) öffnet das Emote-Rad. Welches Gerät gilt, entscheidet MenuPad. Bei offenem Pausenmenü und außerhalb der Runde ist nichts gedrückt.
## Was ohne Controller gedrückt wird, bleibt unberührt.

const MenuPad := preload("res://ui/menu_pad.gd")
const CmdLine := preload("res://core/cmdline.gd")

const BUTTONS := {
	&"jump": JOY_BUTTON_A, &"interact": JOY_BUTTON_X, &"crouch": JOY_BUTTON_B, &"dash": JOY_BUTTON_LEFT_SHOULDER,
	&"reload": JOY_BUTTON_Y, &"drum": JOY_BUTTON_Y, &"whistle": JOY_BUTTON_Y, # nie im selben Modus
	&"spectate_prev": JOY_BUTTON_LEFT_SHOULDER, &"spectate_next": JOY_BUTTON_RIGHT_SHOULDER,
}
const TRIGGERS := { &"primary": JOY_AXIS_TRIGGER_RIGHT, &"aim": JOY_AXIS_TRIGGER_LEFT }
const MOVES := { &"move_left": Vector2.LEFT, &"move_right": Vector2.RIGHT, &"move_forward": Vector2.UP, &"move_back": Vector2.DOWN }
const NAMES := { # loc
	&"move": "linker Stick", &"look": "rechter Stick",
	&"move_left": "Stick links", &"move_right": "Stick rechts", &"move_forward": "Stick hoch", &"move_back": "Stick runter",
	&"jump": "A", &"interact": "X", &"crouch": "B", &"dash": "LB", &"primary": "RT", &"aim": "LT",
	&"reload": "Y", &"drum": "Y", &"whistle": "Y", &"spectate_prev": "LB", &"spectate_next": "RB",
}
## Am PlayStation-Controller (MenuPad.sony) heißen die Knöpfe in allen Hinweisen so, wie sie dort beschriftet sind (im Menü zeichnet
## sie ui/pad_glyph.gd). Das Steuerkreuz steht ausgeschrieben, „Kreuz“ allein ist der Knopf.
const SONY := { # loc
	"A": "Kreuz", "B": "Kreis", "X": "Quadrat", "Y": "Dreieck", "LB": "L1", "RB": "R1", "LT": "L2", "RT": "R2", "View": "Share/Create",
	"Kreuz hoch": "Steuerkreuz hoch", "Kreuz runter": "Steuerkreuz runter", "Kreuz links": "Steuerkreuz links",
	"Kreuz rechts": "Steuerkreuz rechts",
}
## Öffnet das Emote-Rad (ui/emote_wheel.gd). Kein Modus belegt ihn, auch die mit eigener Belegung nicht.
const EMOTE_BUTTON := JOY_BUTTON_BACK
const EMOTE_NAME := "View" # loc
## Texte, die nur für Maus und Tastatur stimmen -> dasselbe für den Controller, siehe text()
const TEXTS := { # loc
	"Rechtsklick laufen/angreifen · Q W E R Fähigkeit (halten = zielen, loslassen = wirken) · S stehen bleiben · Leertaste Kamera · Mausrad zoomen":
		"{move} laufen · {jump} (halten) angreifen · {aim} {spectate_prev} {spectate_next} {primary} Fähigkeit (halten = mit {look} zielen, loslassen = wirken) · {crouch} stehen bleiben · {reload} Kamera · Steuerkreuz hoch/runter zoomen",
	"*Zerstört den gegnerischen Kern!* Rechtsklick läuft und greift an, Q W E R sind Fähigkeiten.":
		"*Zerstört den gegnerischen Kern!* {move} läuft, {jump} greift an, {aim} {spectate_prev} {spectate_next} {primary} sind Fähigkeiten.",
	"Wer nicht wählt, bekommt einen zufälligen Champion.":
		"Steuerkreuz und {jump}: wählen   ·   {spectate_prev}/{spectate_next}: Fähigkeiten ansehen   ·   Wer nicht wählt, bekommt einen zufälligen Champion.",
	"Taste halten: zielen · loslassen: wirken":
		"{look} zielt · loslassen: wirken",
	"%s halten: zielen · loslassen: wirken":
		"%s halten, {look} zielen, loslassen: wirken",
	"Rechtsklick: hierhin laufen":
		"{move}: hierhin laufen",
	"Rechtsklick auf den Gegner: angreifen":
		"{jump} (halten): angreifen",
	"Ein Feuerball fliegt in Mausrichtung und trifft den Ersten.":
		"Ein Feuerball fliegt, wohin du zielst, und trifft den Ersten.",
	"Großer Schaden an einem Gegner nahe der Maus, mehr bei wenig Leben.":
		"Großer Schaden an dem Gegner, auf den du zielst, mehr bei wenig Leben.",
	"Heilt einen Verbündeten nahe der Maus (oder dich selbst).":
		"Heilt den Verbündeten, auf den du zielst (oder dich selbst).",
	"Tab: Inventar":
		"{inventory}: Inventar",
	"Tab: zurück ins Spiel":
		"{crouch}: zurück ins Spiel",
	"Ziehen: umsortieren   ·   Klick: in die Hand   ·   1–5 über einem Gegenstand: auf diesen Platz":
		"Steuerkreuz: Platz wählen   ·   {jump}: in die Hand   ·   {interact}: aufheben und umsortieren   ·   {reload}: ablegen",
	"Tastatur: Pointe tippen + Enter · Maus: lustigere Pointe anklicken":
		"{look} und {primary}: Pointe tippen, später die lustigere wählen · {interact} löscht · {reload} Leerzeichen · {aim} schickt ab",
	"Deine Pointe eintippen + Enter":
		"Deine Pointe eintippen",
	"Pointe %d von %d · Enter schickt sie ab":
		"Pointe %d von %d · {aim} schickt sie ab",
	"Pointe %d von %d · Enter schickt sie ab · höchstens %d Wörter!":
		"Pointe %d von %d · {aim} schickt sie ab · höchstens %d Wörter!",
	"Welche Pointe ist lustiger? Klick sie an!":
		"Welche Pointe ist lustiger? Wähl sie mit {look} und {primary}!",
	"Zeichner: Maus malen · Farben, Stiftgröße, Radierer, Alles löschen · Rater: Wort tippen + Enter":
		"Zeichner: {move} führt den Stift, {aim} halten malt · {spectate_prev}/{spectate_next} Farbe · {look} hoch/runter Stiftgröße · {reload} Radierer · {interact} halten: alles löschen · Rater: Wort mit {look} und {primary} tippen, {aim} schickt ab",
	"Einer zeichnet, *alle anderen raten im Chat*: Wort tippen + Enter. Wer zuerst richtig liegt, gewinnt.":
		"Einer zeichnet, *alle anderen raten im Chat*: Wort tippen, {aim} schickt es ab. Wer zuerst richtig liegt, gewinnt.",
	"Raten: Wort eintippen + Enter":
		"Raten: Wort eintippen",
	"D  F  J  K  oder Pfeiltasten (links, runter, hoch, rechts) – Bild auf/ab: Ton-Versatz (z. B. bei Funkkopfhörern)":
		"{aim}  {spectate_prev}  {spectate_next}  {primary}  oder Steuerkreuz links, runter, {jump}, {crouch} – {look} hoch/runter: Ton-Versatz (z. B. bei Funkkopfhörern)",
	"*Schlag die Taste an, wenn die Note unten ankommt* (D F J K). Serien ohne Fehler zählen mehr.":
		"*Schlag an, wenn die Note unten ankommt* ({aim} {spectate_prev} {spectate_next} {primary}). Serien ohne Fehler zählen mehr.",
	"Finger auf D  F  J  K  oder die Pfeiltasten!":
		"Finger auf {aim}  {spectate_prev}  {spectate_next}  {primary}!",
	"Ton-Versatz: %d ms  (Bild auf/ab)":
		"Ton-Versatz: %d ms  ({look})",
	"Du bist im Schnitt %d ms zu spät: Ton-Versatz mit Bild auf ändern":
		"Du bist im Schnitt %d ms zu spät: Ton-Versatz ändern ({look} hoch)",
	"Du bist im Schnitt %d ms zu früh: Ton-Versatz mit Bild ab ändern":
		"Du bist im Schnitt %d ms zu früh: Ton-Versatz ändern ({look} runter)",
	"Die Leertaste zählt diesmal nicht: Klick die ganze Runde mit der linken Maustaste, so schnell du kannst!":
		"Diesmal zählt ein anderer Knopf! Drück ihn die ganze Runde, so schnell du kannst!",
	"Jede Taste zählt! Hau so schnell du kannst auf der ganzen Tastatur herum.":
		"Jeder Knopf zählt! Drück sie alle, so schnell du kannst.",
	"Drück immer die Taste, die angezeigt wird! Wer sich verdrückt, ist 1,5 Sekunden gesperrt.":
		"Drück immer den Knopf, der angezeigt wird! Wer sich verdrückt, ist 1,5 Sekunden gesperrt.",
	"*Nur {primary} zählt* – ~die Leertaste diesmal nicht~!":
		"*Nur {primary} zählt* – ~{jump} diesmal nicht~!",
	"*Jede Taste zählt* – hau auf die ganze Tastatur!":
		"*Jeder Knopf zählt* – drück sie alle, so schnell du kannst!",
	"*Drück immer die angezeigte Taste!* ~Falsche Taste: 1,5 s gesperrt.~":
		"*Drück immer den angezeigten Knopf!* ~Falscher Knopf: 1,5 s gesperrt.~",
	"{move_forward.1}, {move_left.1}, {move_back.1}, {move_right.1} und {jump}":
		"Steuerkreuz und {jump}",
	"Jede Taste":
		"Jeder Knopf",
	"JEDE TASTE! %d×   –   noch %.1f s":
		"JEDER KNOPF! %d×   –   noch %.1f s",
	"Gleich geht's los: hau dann auf jede Taste, so schnell du kannst!":
		"Gleich geht's los: drück dann jeden Knopf, so schnell du kannst!",
	"Gleich geht's los: drück immer die Taste, die unten erscheint!":
		"Gleich geht's los: drück immer, was unten erscheint (Steuerkreuz und {jump})!",
	"*Merk dir, welche Lampen blinken*, und klick sie in derselben Reihenfolge nach. ~Ein Fehler, und du bist raus.~":
		"*Merk dir, welche Lampen blinken*, und drück sie in derselben Reihenfolge ({look} und {primary}). ~Ein Fehler, und du bist raus.~",
	"Maus: Lampen anklicken":
		"{look}: Lampe wählen · {primary} drückt sie",
	"{primary} halten, *nach hinten ziehen und loslassen*: Alle Pokale mit möglichst wenigen Schüssen holen!":
		"{primary} halten, {look} *nach hinten ziehen und* {primary} *loslassen*: Alle Pokale mit möglichst wenigen Schüssen holen!",
	"{primary} halten und nach hinten ziehen, loslassen: Abschuss · {aim} abbrechen · {move_left}/{move_right} Kamera · Mausrad Zoom · {spectate_prev}/{spectate_next} Bahn wechseln":
		"{primary} halten, {look} nach hinten ziehen, {primary} loslassen: Abschuss · {aim} abbrechen · {move_left}/{move_right} Kamera · Steuerkreuz Zoom · {spectate_prev}/{spectate_next} Bahn wechseln",
	"{primary} gedrückt halten und nach hinten ziehen, loslassen: Abschuss · {aim}: abbrechen · {spectate_prev} / {spectate_next}: andere Bahnen · {move_left} / {move_right}: Kamera · Mausrad: Zoom":
		"{primary} gedrückt halten, {look} nach hinten ziehen, {primary} loslassen: Abschuss · {aim}: abbrechen · {spectate_prev} / {spectate_next}: andere Bahnen · {move_left} / {move_right}: Kamera · Steuerkreuz: Zoom",
	"{spectate_prev} / {spectate_next}: Bahn wechseln · {move_left} / {move_right}: Kamera · Mausrad: Zoom":
		"{spectate_prev} / {spectate_next}: Bahn wechseln · {move_left} / {move_right}: Kamera · Steuerkreuz: Zoom",
	"Klick oder {move_left} / {move_right}":
		"{move_left} / {move_right} tippt auf den Sieger",
	"*Klick die richtige Antwort an* – bei Schätzfragen Regler schieben und einloggen. Solo hast du ~3 Leben~.":
		"*Wähl die richtige Antwort* ({look} und {primary}) – bei Schätzfragen Regler stellen und einloggen. Solo hast du ~3 Leben~.",
	"Maus: Antwort anklicken bzw. Regler schieben und einloggen":
		"{look}: Antwort wählen bzw. Regler stellen · {primary} loggt ein",
	"*Tipp auf die Siegerin* (Tasten 1 bis 5) und schau dem Rennen zu.":
		"*Tipp auf die Siegerin* ({look} und {primary}) und schau dem Rennen zu.",
	"Tasten 1 bis 5 oder Mausklick":
		"{look}: Läuferin wählen · {primary} setzt auf sie",
	"Auf wen setzt du? (Taste 1–5)   %d s":
		"Auf wen setzt du? ({look} und {primary})   %d s",
	"Maus: ein Knopf, kaufen (all in) oder alles verkaufen":
		"{primary}: kaufen (all in) oder alles verkaufen",
	"*Wähl die charmanteste Antwort* mit der Maus. Die meisten Herzen gewinnen.":
		"*Wähl die charmanteste Antwort* mit {look} und {primary}. Die meisten Herzen gewinnen.",
	"Maus: Antwort anklicken":
		"{look}: Antwort wählen · {primary} nimmt sie",
	"Klick die Antwort an, die ihr am besten gefällt.":
		"Wähl mit {look} und {primary} die Antwort, die ihr am besten gefällt.",
	"{jump} abspringen (im Flugzeug: {emote_menu}/1–8 Emote) · {move} lenken/laufen · {crouch} ducken · {primary} schießen/benutzen/zustechen · Granate: {primary.1} halten zeigt die Flugbahn, loslassen wirft · {aim} zielen · {reload} nachladen · {melee} Messer, 1–5/Mausrad Platz · Tab Inventar (ziehen sortiert um) · {interact} aufheben/öffnen, gedrückt halten: wiederbeleben · {drop} ablegen":
		"{jump} abspringen (im Flugzeug: {emote_menu} Emote) · {move} lenken/laufen · {crouch} ducken · {primary} schießen/benutzen/zustechen · Granate: {primary} halten zeigt die Flugbahn, loslassen wirft · {aim} zielen · {reload} nachladen · {melee} Messer, {spectate_prev}/{spectate_next} Platz · {inventory} Inventar (sortieren, ablegen) · {interact} aufheben/öffnen, gedrückt halten: wiederbeleben · {drop} ablegen",
	"Klick oder Taste: weiter":
		"Beliebiger Knopf: weiter",
	"Ein Stich: Jeder legt eine Karte, die stärkste gewinnt ihn. Klick deine Zahl an.":
		"Ein Stich: Jeder legt eine Karte, die stärkste gewinnt ihn. Wähl deine Zahl.",
	"Spielen: Bedienen ist Pflicht, Trumpf (goldener Rand) sticht. Maus auf eine Karte: ihre Regel. Leuchtende Karten gewinnen gerade.":
		"Spielen: Bedienen ist Pflicht, Trumpf (goldener Rand) sticht. Zur gewählten Karte steht die Regel da. Leuchtende Karten gewinnen gerade.",
	"Du bist dran: Klick eine helle Karte an. Graue darfst du gerade nicht spielen.":
		"Du bist dran: Wähl eine helle Karte. Graue darfst du gerade nicht spielen.",
	"Klick eine Karte an. Bedienen ist Pflicht, %s ist Trumpf. Karte mit der Maus berühren: Regel.":
		"Wähl eine Karte. Bedienen ist Pflicht, %s ist Trumpf. Ihre Regel steht daneben.",
	"Maus: Ansage und Karte anklicken":
		"Steuerkreuz: Ansage und Karte wählen · {jump} bestätigt",
	"RATTEN! Klick sie weg!":
		"RATTEN! Verjag sie!",
	"Ratten klauen aus deiner Kasse, und keiner kauft etwas! Klick sie weg.":
		"Ratten klauen aus deiner Kasse, und keiner kauft etwas! Verjag sie.",
	"Ratten kosten nur 3 Taler, und alle 8 Sekunden rennt von selbst ein Rudel zur längsten Schlange. Schnell wegklicken!":
		"Ratten kosten nur 3 Taler, und alle 8 Sekunden rennt von selbst ein Rudel zur längsten Schlange. Schnell verjagen!",
	"{look}: Wurst, Pommes oder Limo ausgeben, Ratten schicken und verjagen · Tastatur: {move_left.1}/{move_back.1}/{move_right.1} ausgeben, {jump} Ratten verjagen, {interact} Ratten schicken":
		"{look} wählt, {primary} drückt: Wurst, Pommes oder Limo ausgeben, Ratten schicken und verjagen",
	"*Bediene deine Kunden schneller als die Konkurrenz!* Klick (oder {move_left.1}/{move_back.1}/{move_right.1}), was der Kunde will, und verjag ~Ratten~ schnell.":
		"*Bediene deine Kunden schneller als die Konkurrenz!* Wähl mit {look} und {primary}, was der Kunde will, und verjag ~Ratten~ schnell.",
	"~Ratten sind billig und rennen von selbst los~ – *schnell wegklicken*.":
		"~Ratten sind billig und rennen von selbst los~ – *schnell verjagen*.",
	"{primary} ziehen: bauen · {aim}: abreißen · Mausrad oder {spectate_prev} / {spectate_next}: Baustoff · {reload}: Probefahrt":
		"{primary} ziehen: bauen · {aim}: abreißen · {spectate_prev} / {spectate_next}: Baustoff · {reload}: Probefahrt",
	"Unten einen Baustoff wählen (Mausrad oder {spectate_prev} / {spectate_next}), dann mit {primary} von Punkt zu Punkt ziehen. {aim} reißt ab.":
		"Unten einen Baustoff wählen ({spectate_prev} / {spectate_next}), dann mit {primary} von Punkt zu Punkt ziehen. {aim} reißt ab.",
}
## Fahren: Der Stick lenkt nur, Gas und Bremse (bzw. Ducken und Bremsen) liegen auf den Triggern.
const DRIVE_TRIGGERS := { &"move_forward": JOY_AXIS_TRIGGER_RIGHT, &"move_back": JOY_AXIS_TRIGGER_LEFT }
const DRIVE_MOVES := { &"move_left": Vector2.LEFT, &"move_right": Vector2.RIGHT }
const SOAPBOX := { # loc
	&"move_left": "Stick links", &"move_right": "Stick rechts", &"move_forward": "RT", &"move_back": "LT", &"jump": "A", &"look_back": "RB",
}
const KART := { # loc
	&"move_left": "Stick links", &"move_right": "Stick rechts", &"move_forward": "RT", &"move_back": "LT", &"look": "rechter Stick",
	&"jump": "A", &"interact": "X", &"look_back": "RB", &"spectate_prev": "LB", &"spectate_next": "RB",
}
const FLIGHT := { # loc
	&"look": "rechter Stick", &"move_left": "Stick links", &"move_right": "Stick rechts", &"move_forward": "Stick hoch", &"move_back": "Stick runter",
	&"primary": "RT", &"reload": "Y", &"look_back": "RB", &"spectate_prev": "LB", &"spectate_next": "RB",
}
## Tasten-Duell liest die Knöpfe selbst (tasten_duell.gd, _press_pad); die Richtungen sind die des Steuerkreuzes.
const DUEL := { # loc
	&"move_forward": "hoch", &"move_left": "links", &"move_back": "runter", &"move_right": "rechts", &"jump": "A", &"primary": "X",
}
const ROCKET := { # loc
	&"move_left": "Stick links", &"move_right": "Stick rechts", &"move_forward": "RT", &"move_back": "LT",
	&"aim": "A", &"dash": "B", &"jump": "Y", &"look_back": "RB",
}
const ROYALE := { # loc
	&"move": "linker Stick", &"look": "rechter Stick",
	&"move_left": "Stick links", &"move_right": "Stick rechts", &"move_forward": "Stick hoch", &"move_back": "Stick runter",
	&"jump": "A", &"interact": "X", &"crouch": "B", &"reload": "Y", &"primary": "RT", &"aim": "LT",
	&"melee": "Kreuz hoch", &"drop": "Kreuz runter", &"map": "Kreuz links", &"inventory": "Kreuz rechts", &"spectate_prev": "LB", &"spectate_next": "RB",
}
## Modi mit eigener Belegung, alle anderen nehmen BUTTONS, TRIGGERS und MOVES.
const BINDINGS := {
	"seifenkiste": { "buttons": { &"jump": JOY_BUTTON_A, &"look_back": JOY_BUTTON_RIGHT_SHOULDER },
			"triggers": DRIVE_TRIGGERS, "moves": DRIVE_MOVES },
	"kartrennen": { "buttons": { &"jump": JOY_BUTTON_A, &"interact": JOY_BUTTON_X, &"look_back": JOY_BUTTON_RIGHT_SHOULDER, # RB erst im Ziel: wechseln
			&"spectate_prev": JOY_BUTTON_LEFT_SHOULDER, &"spectate_next": JOY_BUTTON_RIGHT_SHOULDER },
			"triggers": DRIVE_TRIGGERS, "moves": DRIVE_MOVES },
	"flieger": { "buttons": { &"reload": JOY_BUTTON_Y, &"look_back": JOY_BUTTON_RIGHT_SHOULDER, # RB erst nach dem Absturz: wechseln
			&"spectate_prev": JOY_BUTTON_LEFT_SHOULDER, &"spectate_next": JOY_BUTTON_RIGHT_SHOULDER }, "triggers": TRIGGERS, "moves": MOVES },
	"rocket_mongos": { "buttons": { &"aim": JOY_BUTTON_A, &"dash": JOY_BUTTON_B, &"jump": JOY_BUTTON_Y,
			&"look_back": JOY_BUTTON_RIGHT_SHOULDER }, "triggers": DRIVE_TRIGGERS, "moves": DRIVE_MOVES },
	"liga_der_mongos": { "buttons": { &"moba_attack": JOY_BUTTON_A, &"moba_stop": JOY_BUTTON_B, &"moba_center": JOY_BUTTON_Y, # Sticks: moba_pad.gd
			&"moba_ability_2": JOY_BUTTON_LEFT_SHOULDER, &"moba_ability_3": JOY_BUTTON_RIGHT_SHOULDER,
			&"spectate_prev": JOY_BUTTON_LEFT_SHOULDER, &"spectate_next": JOY_BUTTON_RIGHT_SHOULDER }, # nur wer zuschaut
			"triggers": { &"moba_ability_1": JOY_AXIS_TRIGGER_LEFT, &"moba_ability_4": JOY_AXIS_TRIGGER_RIGHT }, "moves": {}, "look": false },
	"battle_royale": { "buttons": { &"jump": JOY_BUTTON_A, &"interact": JOY_BUTTON_X, &"crouch": JOY_BUTTON_B, # LB/RB: br_combat.gd
			&"reload": JOY_BUTTON_Y, &"melee": JOY_BUTTON_DPAD_UP, &"drop": JOY_BUTTON_DPAD_DOWN, &"map": JOY_BUTTON_DPAD_LEFT,
			&"spectate_prev": JOY_BUTTON_LEFT_SHOULDER, &"spectate_next": JOY_BUTTON_RIGHT_SHOULDER },
			"triggers": TRIGGERS, "moves": MOVES },
}
## Mongo Fighters liest den Controller selbst (mongo_fighters.gd, _joy_state)
const FIGHTERS := { # loc
	&"move": "linker Stick", &"move_left": "Stick links", &"move_right": "Stick rechts",
	&"move_forward": "Stick hoch", &"move_back": "Stick runter", &"jump": "A", &"crouch": "Stick runter",
	&"primary": "X", &"aim": "Y", &"interact": "B", &"dash": "LB", &"spectate_prev": "LB", &"spectate_next": "RB",
}
## Spiele zum Anklicken: Den Fokus bewegt MenuPad, hier geht es nur um die Hinweise.
const CLICKS := { &"look": "Steuerkreuz", &"primary": "A" } # loc
## Spiele mit Bildschirmtastatur (pad_typing.gd); beim Zeichnen führt der linke Stick den Stift.
const TYPING := { # loc
	&"look": "Steuerkreuz", &"move": "linker Stick", &"primary": "A", &"aim": "RT", &"interact": "X", &"reload": "Y",
	&"spectate_prev": "LB", &"spectate_next": "RB",
}
## Minispiele, die sich mit dem Controller spielen lassen. Der Ladescreen braucht die Namen, bevor das Minispiel geladen ist.
const MODES := {
	"showdown": NAMES, "woolblock": NAMES, "uboot_flut": NAMES, "hot_potato": NAMES, "stichfest": NAMES,
	"mongo_kueche": NAMES, "piratenschiffe": NAMES, "kaiju_alarm": NAMES, "runner_sniper": NAMES,
	"tung_sahur": NAMES, "mongo_imbiss": CLICKS, "mongo_taktik": CLICKS,
	"jump_and_run": NAMES, "kissenschlacht": NAMES, "schwerkraft_billard": NAMES, "mongo_mechs": NAMES, "seifenkiste": SOAPBOX, "rocket_mongos": ROCKET, "mongo_fighters": FIGHTERS,
	"battle_royale": ROYALE, "brueckenbauer": NAMES,
	"plattform_fallen": NAMES, "sand_run": NAMES, "bodenlava": NAMES, "sumo_ring": NAMES, "malerei": NAMES,
	"ritterturnier": NAMES, "uboot_sonar": NAMES, "flugabwehr": NAMES, "chaos_minigolf": NAMES, "mongo_date": CLICKS, "mongo_boerse": CLICKS, "pferderennen": CLICKS, "wissensabfrage": CLICKS, "lasertag": NAMES, "scharfschuetzen": NAMES, "verstecken": NAMES, "kartrennen": KART, "flieger": FLIGHT, "mongo_panzer": NAMES, "schleuder_mongos": NAMES, "lampenfieber": CLICKS, "tasten_duell": DUEL, "klavier_hero": NAMES, "pointen_battle": TYPING, "kritzel_raten": TYPING, "liga_der_mongos": NAMES,
}
const DEADZONE := 0.2
const TRIGGER_ON := 0.5
const TRIGGER_OFF := 0.35
## Voll ausgelenkt entspricht der rechte Stick einer Maus, die sich so schnell bewegt (Pixel je Sekunde).
const LOOK_SPEED := Vector2(1000.0, 620.0)

## Der Controller wurde übernommen oder weggelegt: feste Hinweistexte neu füllen.
signal changed

## false: Das Minispiel liest den Controller selbst, hier kommen nur die Namen her.
var drives := true
## Im Spiel ist ein Fenster offen, das die Knöpfe selbst liest (Inventar in Mongo Royale): Nur der linke Stick läuft weiter. Was beim
## Schließen noch gedrückt ist, zählt erst nach dem Loslassen.
var window_open := false
var names: Dictionary = NAMES
var buttons: Dictionary = BUTTONS
var triggers: Dictionary = TRIGGERS
var moves: Dictionary = MOVES
## Rechter Stick als Mausbewegung?
var looks := true

var _shown := false
var _shown_sony := false
var _down: Dictionary = {} # Aktion -> true: von hier gedrückt
var _captured := false # hat das Minispiel die Maus in dieser Runde schon gefangen?
var _spent: Dictionary = {} # Trigger, die schon im Menü gehalten wurden
var _kept: Dictionary = {} # Knöpfe, die schon bei window_open gehalten wurden


## Namen der Knöpfe für die Hinweise dieses Minispiels, leer, wenn gerade Tasten gelten.
static func names_for(mode_id: String) -> Dictionary:
	return _labelled(MODES.get(mode_id, {})) if MenuPad.pad() >= 0 else {}


## Die Namen, wie sie auf dem benutzten Controller stehen, dazu der Knopf fürs Emote-Rad.
static func _labelled(xbox: Dictionary) -> Dictionary:
	var result := {}
	for action: StringName in xbox:
		result[action] = button_name(xbox[action])
	if not result.is_empty():
		result[&"emote_menu"] = button_name(EMOTE_NAME)
	return result


static func button_name(xbox: String) -> String:
	return SONY.get(xbox, xbox) if MenuPad.sony else xbox


## Deutscher Text passend zum Gerät: am Controller der aus TEXTS, sonst unverändert. Danach erst übersetzen und füllen:
## Keybinds.fill(tr(PadPlay.text("…"))). GameHelp, Ladescreen und Steuerungszeile tun das selbst.
static func text(source: String) -> String:
	return TEXTS.get(source, source) if MenuPad.pad() >= 0 else source


## Fertiger Hinweis aufs Emote-Rad: Es geht auch außerhalb der Minispiele auf, wo Keybinds keine Knöpfe nennt.
static func emote_hint(keys: String, pad: String) -> String:
	return Loc.t(pad).replace("{emote_menu}", Loc.t(button_name(EMOTE_NAME))) if MenuPad.pad() >= 0 else Keybinds.fill(Loc.t(keys))


static func make(game: Minigame, p_drives := true) -> Node:
	var node: Node = (load("res://minigames/shared/pad_play.gd") as GDScript).new()
	node.drives = p_drives
	node.names = MODES[game.info.id] if game.info else NAMES # manche Tests bauen ein Minispiel ohne info
	var own: Dictionary = BINDINGS.get(game.info.id, {}) if game.info else {}
	if not own.is_empty():
		node.buttons = own["buttons"]
		node.triggers = own["triggers"]
		node.moves = own["moves"]
		node.looks = own.get("look", true)
	node.name = "PadPlay"
	game.add_child(node)
	return node


## Knöpfe zum Anklicken anbieten: Solange on gilt, wählt das Steuerkreuz darin und A drückt, B tut nichts. Aus, sobald es nichts
## zu wählen gibt, sonst hält die Anzeige den Controller fest. Die Knöpfe vorher mit MenuPad.reach() anmelden.
static func offer(control: Control, on: bool) -> void:
	if on == control.is_in_group(MenuPad.WINDOW):
		return
	if on:
		MenuPad.window(control, func() -> void: pass)
	else:
		control.remove_from_group(MenuPad.WINDOW)


func _ready() -> void:
	process_priority = -800 # nach MenuPad, vor den Minispielen
	if NetworkManager.is_dedicated_server() or CmdLine.has_flag("bot"):
		set_process(false)
		return
	_show_names()


func _exit_tree() -> void:
	_release_all()
	if _shown:
		Keybinds.pad_names = {}


func _process(delta: float) -> void:
	_show_names()
	if not drives:
		return
	var pad := MenuPad.pad()
	var playing := GameManager.phase == GameManager.Phase.PLAYING and not GameManager.local_menu_open and not MenuPad.wheel_open
	if playing and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_captured = true
	elif playing and pad >= 0 and _captured and not window_open: # nach dem Pausenmenü, sonst wartet das Spiel auf einen Mausklick
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if pad < 0 or not playing:
		_release_all()
		for action: StringName in triggers: # im Menü gehalten: zählt erst nach dem Loslassen
			if pad >= 0 and Input.get_joy_axis(pad, triggers[action]) > TRIGGER_OFF:
				_spent[action] = true
		return
	for action: StringName in buttons:
		var button: JoyButton = buttons[action]
		var held := MenuPad.is_down(pad, button)
		if not held:
			_kept.erase(button)
		elif window_open:
			_kept[button] = true
		_set_down(action, held and not _kept.has(button))
	for action: StringName in triggers:
		var value := Input.get_joy_axis(pad, triggers[action])
		if window_open and value > TRIGGER_OFF:
			_spent[action] = true
		if value < TRIGGER_OFF:
			_spent.erase(action)
		_set_down(action, value > (TRIGGER_OFF if _down.has(action) else TRIGGER_ON) and not _spent.has(action))
	var stick := stick_of(pad, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) if not MenuPad.stick_spent() else Vector2.ZERO
	for action: StringName in moves:
		var strength := maxf(0.0, stick.dot(moves[action]))
		if strength > 0.0:
			_down[action] = true
			Input.action_press(action, strength)
		elif _down.erase(action):
			Input.action_release(action)
	if looks and not window_open:
		_look(stick_of(pad, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y), delta)


## Stick ohne tote Zone (auch für Minispiele, die eine Richtung statt einer Mausbewegung brauchen), Länge 0 bis 1.
static func stick_of(pad: int, x: JoyAxis, y: JoyAxis) -> Vector2:
	if MenuPad.wheel_open: # zeigt gerade auf ein Emote
		return Vector2.ZERO
	var raw := Vector2(Input.get_joy_axis(pad, x), Input.get_joy_axis(pad, y))
	return raw.normalized() * clampf(inverse_lerp(DEADZONE, 0.95, raw.length()), 0.0, 1.0)


func _set_down(action: StringName, on: bool) -> void:
	if on == _down.has(action):
		return
	if on:
		_down[action] = true
	else:
		_down.erase(action)
	# Als Ereignis: Manche Minispiele fragen in _unhandled_input, andere über Input; so erfahren es beide
	var event := InputEventAction.new()
	event.action = action
	event.pressed = on
	event.strength = 1.0 if on else 0.0
	Input.parse_input_event(event)


## Rechter Stick: wie eine Mausbewegung, vorsichtig um die Mitte und schnell am Rand.
func _look(stick: Vector2, delta: float) -> void:
	if stick == Vector2.ZERO:
		return
	var motion := InputEventMouseMotion.new()
	motion.device = MenuPad.STICK_MOUSE
	motion.position = get_viewport().get_mouse_position()
	motion.global_position = motion.position
	motion.relative = stick * stick.length() * LOOK_SPEED * delta
	get_viewport().push_input(motion)


func _release_all() -> void:
	for action: StringName in _down.keys():
		if MOVES.has(action):
			_down.erase(action)
			Input.action_release(action)
		else:
			_set_down(action, false)


func _show_names() -> void:
	var on := MenuPad.pad() >= 0
	if on == _shown and (not on or MenuPad.sony == _shown_sony):
		return
	_shown = on
	_shown_sony = MenuPad.sony
	Keybinds.pad_names = _labelled(names) if on else {}
	changed.emit()
	get_parent().propagate_call(&"refill_keys") # Hilfen und Tastenkappen, die nur bei Änderungen neu zeichnen

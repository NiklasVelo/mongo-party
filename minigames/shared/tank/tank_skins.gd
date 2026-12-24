extends RefCounted
## Lackierungen der Panzer-Vorlage (docs/panzer.md, „Lackierungen“): Grundfarbe, Tarnflecken und
## Kettenfarbe. Die Spielerfarbe trägt jeder Panzer zusätzlich als Streifen am Turm, damit man
## ihn erkennt. "player" lackiert den ganzen Panzer in der Spielerfarbe.
##
## Neue Lackierung: einen Eintrag in SKINS ergänzen (Kennung klein, ohne Leerzeichen). Die Flecken
## liegen bei allen Panzern an derselben Stelle (feste Saat je Kennung), also auf jedem Rechner gleich.

const SKINS := { # loc
	"standard": { "name": "Oliv", "base": Color(0.36, 0.42, 0.24), "spots": [], "pattern": "" },
	"wald": { "name": "Wald", "base": Color(0.33, 0.4, 0.22),
			"spots": [Color(0.17, 0.24, 0.12), Color(0.38, 0.29, 0.18), Color(0.1, 0.1, 0.09)], "pattern": "spots" },
	"wueste": { "name": "Wüste", "base": Color(0.78, 0.68, 0.48),
			"spots": [Color(0.62, 0.5, 0.33), Color(0.86, 0.79, 0.6)], "pattern": "spots" },
	"winter": { "name": "Winter", "base": Color(0.88, 0.9, 0.92),
			"spots": [Color(0.55, 0.58, 0.6), Color(0.72, 0.75, 0.78)], "pattern": "spots" },
	"nacht": { "name": "Nacht", "base": Color(0.2, 0.23, 0.3),
			"spots": [Color(0.08, 0.09, 0.12), Color(0.3, 0.34, 0.42)], "pattern": "spots" },
	"tiger": { "name": "Tiger", "base": Color(0.9, 0.52, 0.12),
			"spots": [Color(0.08, 0.07, 0.06)], "pattern": "stripes" },
	"player": { "name": "Spielerfarbe", "base": Color.WHITE, "spots": [], "pattern": "" },
}
## Reihenfolge beim Durchschalten
const IDS: Array[String] = ["standard", "wald", "wueste", "winter", "nacht", "tiger", "player"]


## Gibt es die Lackierung? Unbekannte (z. B. von einer anderen Version) werden zu "standard".
static func sanitize(id: String) -> String:
	return id if SKINS.has(id) else "standard"


## Anzeigename, z. B. für den Hinweis beim Umlackieren.
static func display_name(id: String) -> String:
	return Loc.t(SKINS[sanitize(id)]["name"])


## Nächste Lackierung in der Reihe.
static func next(id: String) -> String:
	return IDS[(IDS.find(sanitize(id)) + 1) % IDS.size()]


## Grundfarbe (bei "player" die Spielerfarbe).
static func base_color(id: String, player_color: Color) -> Color:
	id = sanitize(id)
	return player_color.darkened(0.15) if id == "player" else SKINS[id]["base"]


## Fleckenfarben (bei "player" dunklere Spielerfarbe).
static func spot_colors(id: String, player_color: Color) -> Array:
	id = sanitize(id)
	if id == "player":
		return [player_color.darkened(0.45)]
	return SKINS[id]["spots"]


## Muster: "" (keins), "spots" (Tarnflecken) oder "stripes" (Querstreifen).
static func pattern(id: String) -> String:
	id = sanitize(id)
	return "spots" if id == "player" else SKINS[id]["pattern"]


## Feste Lackierung für einen Spieler (gleich auf allen Rechnern, solange er nichts wählt).
static func default_for(player_id: int) -> String:
	return IDS[posmod(player_id * 7 + 3, IDS.size() - 1)] # ohne "player": den gibt es nur auf Wunsch

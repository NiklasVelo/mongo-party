extends RefCounted
## Fundstücke von Mongo-Taktik: Vor Runde 2 und 3 sucht sich jeder eins von dreien aus, es gilt für
## den Rest der Partie. Die Wirkung steht in taktik_battle.gd (im Kampf) oder taktik_rules.gd
## (sofort: Sparschwein, Kopierer, Klappstuhl). Zahlen hier, damit Text und Wirkung zusammenpassen.

const SLIP_TIME := 1.2
const LIFESTEAL := 0.3
const THORNS := 0.5
const REVIVE := 0.6
const GIANT := 1.8
const PIG_GOLD := 8
const COPY_GOLD := 3
const CANNON_EVERY := 4.0
const CANNON_DAMAGE := 0.1
const HASTE := 1.15
## Klappstuhl: ein Held mehr, dafür haben alle etwas weniger Leben
const CHAIR_HEALTH := 0.88

## Kennung -> [Name, Erklärung, Farbe des Symbols]
const ALL := { # loc
	"banane": ["Bananenschalen", "Zu Beginn des Kampfs rutschen alle Gegner aus: 1,2 Sekunden betäubt.", Color(0.95, 0.8, 0.15)],
	"zaehne": ["Vampirzähne", "Deine Helden heilen sich um 30 % ihres Angriffsschadens.", Color(0.7, 0.1, 0.25)],
	"kaktus": ["Kaktusweste", "Wer deine Helden angreift, bekommt 50 % des Schadens selbst ab.", Color(0.2, 0.6, 0.3)],
	"stehauf": ["Stehaufmongo", "Der erste Held, der umfällt, steht mit 60 % Leben wieder auf.", Color(0.95, 0.5, 0.2)],
	"kuchen": ["Riesenkuchen", "Dein stärkster Held wird riesig und hat 80 % mehr Leben.", Color(0.85, 0.45, 0.65)],
	"stuhl": ["Klappstuhl", "Ein Held mehr darf aufs Brett. Dafür haben alle 12 % weniger Leben.", Color(0.3, 0.5, 0.85)],
	"schwein": ["Sparschwein", "Sofort 8 Gold extra.", Color(0.95, 0.65, 0.7)],
	"kopierer": ["Kopierer", "Sofort eine Kopie von einem deiner Helden mit einem Stern, gern zum Verschmelzen.", Color(0.5, 0.5, 0.6)],
	"konfetti": ["Konfettikanone", "Alle 4 Sekunden knallt es: Schaden an allen Gegnern.", Color(0.6, 0.35, 0.85)],
	"keks": ["Koffeinkeks", "Deine Helden greifen 15 % schneller an.", Color(0.6, 0.4, 0.22)],
}


static func title(id: String) -> String:
	return Loc.t(ALL[id][0])


static func text(id: String) -> String:
	return Loc.t(ALL[id][1])


static func color(id: String) -> Color:
	return ALL[id][2]

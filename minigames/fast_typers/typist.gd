extends RefCounted
## Wie weit ein Spieler mit dem Text ist. Läuft genauso auf dem Server (maßgeblich) wie beim
## Spieler (sofortige Anzeige).
##
## Richtig getippte Zeichen stehen fest. Ab dem ersten Fehler landet alles in `wrong`, bis es
## mit der Rücktaste gelöscht ist.

const BACKSPACE := "\b"
## Was Tastaturen statt des geraden Apostrophs liefern: typografisch (’ ‘ ʼ), Akzente (´ `), Minutenzeichen (′)
const APOSTROPHES := "'’‘ʼ´`′"
## Mehr falsche Zeichen nimmt das Feld nicht an.
const MAX_WRONG := 10

var text := ""
var correct := 0
var wrong := ""


func _init(p_text: String) -> void:
	text = p_text


func is_done() -> bool:
	return correct >= text.length()


func get_progress() -> float:
	return float(correct) / maxi(1, text.length())


## Eine Taste: ein Zeichen oder BACKSPACE. Gibt zurück, ob sich etwas geändert hat.
func press(key: String) -> bool:
	if key == BACKSPACE:
		if wrong == "":
			return false
		wrong = wrong.left(-1)
		return true
	if is_done() or wrong.length() >= MAX_WRONG:
		return false
	if wrong == "" and _fits(key, text[correct]):
		correct += 1
	else:
		wrong += key
	return true


static func _fits(key: String, wanted: String) -> bool:
	return key == wanted or (wanted == "'" and key != "" and APOSTROPHES.contains(key))

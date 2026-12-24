class_name MutationInfo
extends Resource
## Beschreibung einer Mutation: eine seltene Abwandlung eines Minispiels. Sie steht in der
## info.tres des Minispiels unter "mutations" (docs/framework.md, „Mutationen“).

## Kennung, im selben Minispiel eindeutig, z. B. "zufallstasten".
@export var id := ""
## Anzeigename in der Ansage und im Menü des Spielleiters.
@export var title := ""
## Was anders ist, 1 bis 2 Sätze. Steht in der Ansage, im Ladescreen und im Menü.
@export_multiline var description := ""
## Wahrscheinlichkeit in Prozent, solange der Spielleiter nichts anderes einstellt.
@export_range(0, 100) var chance := 20
## Andere Steuerung im Ladescreen (leer = die des Minispiels).
@export_multiline var controls := ""
## Ersetzt die Mutation die Regeln ganz? Dann steht im Ladescreen nur ihre Beschreibung,
## sonst beide.
@export var replaces_description := false
## Kommt nur vor, wenn so viele Spieler da sind.
@export_range(1, 12) var min_players := 1
## Nur in diesen Serversprachen (Kennungen, z. B. "de" für einen Dialekt). Leer = in allen.
@export var server_languages: PackedStringArray = []


## Kommt sie mit dieser Serversprache vor?
func fits_language(language: String) -> bool:
	return server_languages.is_empty() or server_languages.has(language)

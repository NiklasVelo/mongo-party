extends RefCounted
## Gemeinsamer Teil von Kosmetik (core/cosmetics/cosmetic.gd) und Emotes (core/emotes/emote.gd): alles, was
## man freischalten kann, hat einen Seltenheitsgrad, genau eine Quelle und eine Freischalt-Bedingung.
## Kennungen beider Arten teilen sich die Liste „unlocked“ im Konto und sind deshalb eindeutig
## (kein Emote heißt wie eine Kosmetik, prüfen tools/kosmetik_test.gd und tools/emotes_pruefen.py).
## Anleitung: docs/kosmetik.md („Seltenheitsgrade“, „Quellen“, „Bedingungen“) und docs/emotes.md.

const MinigameRegistry := preload("res://core/minigame_registry.gd")

## Seltenheitsgrade, von häufig nach selten: Grad -> [Name, Farbe]. Jede Datei nennt ihren ("rarity").
const RARITIES := { # loc
	"common": ["Gewöhnlich", Color(0.75, 0.85, 1.0)],
	"rare": ["Selten", Color(0.35, 0.75, 1.0)],
	"epic": ["Episch", Color(0.8, 0.45, 1.0)],
	"legendary": ["Legendär", Color(1.0, 0.7, 0.15)],
}

## Woher es ein Stück gibt, jedes genau eine Quelle ("source"), nie zwei:
##   start   Grundausstattung, hat jeder
##   pass    kann im Battle Pass vorkommen (unlock "pass")
##   shop    nur im Shop gegen Mongo-Münzen (unlock "shop", dazu price)
##   earned  nur durch Minispiele oder Erfolge, nie in Battle Pass oder Shop
##   worn    nur Emotes: gehört zu einem Kosmetikstück (unlock "worn", dazu cosmetic) und geht nur, solange
##           man es trägt; wird nie selbst freigeschaltet (docs/emotes.md, „Emote zu einem Kosmetikstück“)
const SOURCES: Array[String] = ["start", "pass", "shop", "earned", "worn"]

## Freischalt-Bedingungen -> [Text bei 1, Text ab 2 (%d = Anzahl)].
## "start" (von Anfang an), "shop" und "win_minigame" haben eigene Texte in unlock_text().
const UNLOCK_TEXTS := { # loc
	"rounds": ["Spiele eine Runde", "Spiele %d Runden"],
	"wins": ["Gewinne eine Runde", "Gewinne %d Runden"],
	"matches": ["Spiele eine Partie zu Ende", "Spiele %d Partien zu Ende"],
	"match_wins": ["Gewinne eine ganze Partie", "Gewinne %d ganze Partien"],
	"last_places": ["Werde Letzter", "Werde %d-mal Letzter"],
	"win_streak": ["Gewinne eine Runde", "Gewinne %d Runden in Folge"],
	"different_wins": ["Gewinne ein Minispiel", "Gewinne %d verschiedene Minispiele"],
	"team_wins": ["Gewinne eine Runde im Team", "Gewinne %d Runden im Team"],
	"points": ["Sammle einen Punkt", "Sammle %d Punkte"],
	"tung_hits": ["Erwische als Tung Tung Tung Sahur einen Spieler", "Erwische als Tung Tung Tung Sahur %d Spieler"],
	# Nur über den Battle Pass (core/battle_pass/battle_pass.gd, Stufe = count)
	"pass": ["Battle Pass: Stufe 1", "Battle Pass: Stufe %d"],
}

var id := ""
var title := ""
var description := ""
## Seltenheitsgrad, siehe RARITIES
var rarity := "common"
## Quelle, siehe SOURCES
var source := "earned"
var unlock_type := "start"
var unlock_count := 1
var unlock_minigame := ""
## Kennung der Kosmetik, zu der das Emote gehört (nur source "worn")
var unlock_cosmetic := ""
## Preis im Shop in Mongo-Münzen (nur source "shop", unlock "shop").
var price := 0


## Ist es ein Emote (sonst eine Kosmetik)?
func is_emote() -> bool:
	return false


## Liest rarity, source, unlock und price. Liefert "" oder den Grund, warum die Datei nicht taugt.
func read_unlock(data: Dictionary) -> String:
	for key: String in ["rarity", "source"]:
		if not data.get(key) is String:
			return "'%s' fehlt" % key
	if not RARITIES.has(data["rarity"]):
		return "rarity '%s' gibt es nicht" % data["rarity"] # noloc
	if not data["source"] in SOURCES:
		return "source '%s' gibt es nicht" % data["source"] # noloc
	if not data.get("unlock") is Dictionary:
		return "'unlock' fehlt"
	rarity = data["rarity"]
	source = data["source"]
	var unlock: Dictionary = data["unlock"]
	unlock_type = str(unlock.get("type", ""))
	unlock_minigame = str(unlock.get("minigame", ""))
	unlock_count = maxi(1, int(unlock.get("count", 1)))
	price = maxi(0, int(data.get("price", 0)))
	if unlock_type == "win_minigame":
		if MinigameRegistry.get_info(unlock_minigame) == null:
			return "Minispiel '%s' gibt es nicht" % unlock_minigame # noloc
	elif unlock_type == "worn":
		unlock_cosmetic = str(unlock.get("cosmetic", ""))
		if not is_emote() or unlock_cosmetic == "":
			return "'worn' gibt es nur bei Emotes, mit der Kennung einer Kosmetik" # noloc
	elif unlock_type != "start" and unlock_type != "shop" and not UNLOCK_TEXTS.has(unlock_type):
		return "Bedingung '%s' gibt es nicht" % unlock_type # noloc
	if source == "shop" and price <= 0:
		return "Shop-Stück ohne price" # noloc
	for fixed: String in ["start", "pass", "shop", "worn"]:
		if (source == fixed) != (unlock_type == fixed):
			return "source '%s' passt nicht zur Bedingung '%s'" % [source, unlock_type] # noloc
	return ""


## Name des Seltenheitsgrads, z. B. „Episch“.
func rarity_name() -> String:
	return Loc.t(RARITIES[rarity][0])


func rarity_color() -> Color:
	return RARITIES[rarity][1]


## Stufe der Seltenheit: 0 = gewöhnlich, je seltener, desto höher (Reihenfolge in RARITIES).
func rarity_rank() -> int:
	return RARITIES.keys().find(rarity)


## Sortierung für Listen (Spind): seltenste Stufe zuerst, in einer Stufe nach Name (in der eigenen Sprache), zuletzt nach Kennung.
static func rarer_first(a: Variant, b: Variant) -> bool: # zwei Unlockable (Kosmetik oder Emote)
	var rank_a: int = a.rarity_rank()
	var rank_b: int = b.rarity_rank()
	if rank_a != rank_b:
		return rank_a > rank_b
	var by_title: int = Loc.t(a.title).naturalnocasecmp_to(Loc.t(b.title))
	return by_title < 0 if by_title != 0 else a.id < b.id


## Bedingung als Satz, z. B. „Gewinne 5 Runden“.
func unlock_text() -> String:
	if unlock_type == "start":
		return Loc.t("Von Anfang an dabei")
	if unlock_type == "shop":
		return Loc.n("Im Shop für %d Mongo-Münzen", "Im Shop für %d Mongo-Münzen", price) % price
	if unlock_type == "worn":
		return Loc.t("Gehört zu einem Kosmetikstück")
	if unlock_type == "win_minigame":
		var info := MinigameRegistry.get_info(unlock_minigame)
		var game := Loc.t(info.title) if info else unlock_minigame
		return Loc.t("Gewinne „%s“") % game if unlock_count == 1 else Loc.t("Gewinne „%s“ %d-mal") % [game, unlock_count]
	var texts: Array = UNLOCK_TEXTS[unlock_type]
	return Loc.t(texts[0]) if unlock_count == 1 else Loc.t(texts[1]) % unlock_count

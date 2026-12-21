extends RefCounted
## Eine Kosmetik (Hut, Haare, Maske, Bart, Kleidung, Schuhe, Auto, Flugzeug), gelesen aus assets/kosmetik/<id>.json.
## Anleitung und Dateiformat: docs/kosmetik.md

const MinigameRegistry := preload("res://core/minigame_registry.gd")

## Plätze, je Platz trägt man höchstens ein Stück. Am Kopf, dazu BODY_SLOT (Kleidung am Rumpf, z. B.
## eine Schürze), FEET_SLOT (ein Paar Schuhe an den Beinen) und KART_SLOT, das Auto im Kartrennen (gezeigt von minigames/kartrennen/kart.gd;
## leer = Standard-Kart) und PLANE_SLOT, das Flugzeug im Minispiel Flieger (gezeigt von
## minigames/flieger/biplane.gd; leer = Standard-Doppeldecker).
const SLOTS: Array[String] = ["hair", "face", "beard", BODY_SLOT, FEET_SLOT, KART_SLOT, PLANE_SLOT]
const SLOT_NAMES := { "hair": "Haare & Hüte", "face": "Gesicht", "beard": "Bärte", BODY_SLOT: "Kleidung", FEET_SLOT: "Schuhe",
	KART_SLOT: "Autos", PLANE_SLOT: "Flieger" }
const KART_SLOT := "kart"
const PLANE_SLOT := "plane"
## Fahrzeuge: nicht am Körper, sondern als eigenes Modell; Teile dürfen die Spielerfarbe haben.
const VEHICLE_SLOTS: Array[String] = [KART_SLOT, PLANE_SLOT]
const FEET_SLOT := "feet"
## Kleidung: hängt am Rumpf (Model/Torso), Ursprung ist die Rumpfmitte.
const BODY_SLOT := "body"
## Höchste Absatzhöhe (m), siehe lift
const MAX_LIFT := 0.15
const MAX_ID_LENGTH := 32

## Seltenheitsgrade, von häufig nach selten: Grad -> [Name, Farbe]. Jede Datei nennt ihren ("rarity").
const RARITIES := {
	"common": ["Gewöhnlich", Color(0.75, 0.85, 1.0)],
	"rare": ["Selten", Color(0.35, 0.75, 1.0)],
	"epic": ["Episch", Color(0.8, 0.45, 1.0)],
	"legendary": ["Legendär", Color(1.0, 0.7, 0.15)],
}

## Woher es ein Stück gibt, jedes genau eine Quelle ("source"), nie zwei:
##   start   Grundausstattung, hat jeder
##   pass    kann im Battle Pass vorkommen (unlock "pass")
##   shop    kann im Shop vorkommen, nie im Battle Pass. Einen Shop gibt es noch nicht; bis dahin
##           schaltet der Erfolg in "unlock" das Stück frei, sonst käme niemand daran.
##   earned  nur durch Minispiele oder Erfolge, nie in Battle Pass oder Shop
const SOURCES: Array[String] = ["start", "pass", "shop", "earned"]

## Freischalt-Bedingungen -> [Text bei 1, Text ab 2 (%d = Anzahl)].
## "start" (von Anfang an) und "win_minigame" haben eigene Texte in unlock_text().
const UNLOCK_TEXTS := {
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
var slot := ""
## Seltenheitsgrad, siehe RARITIES
var rarity := "common"
## Quelle, siehe SOURCES
var source := "earned"
var unlock_type := "start"
var unlock_count := 1
var unlock_minigame := ""
## Preis im Shop in Mongo-Münzen (nur source "shop", unlock "shop").
var price := 0
## Bleibt auch unter der Siegerkrone sichtbar (Haare ja, Hüte nein).
var with_crown := false
## Maske über den ganzen Kopf: Haare, Hüte und Bärte sind darunter nicht zu sehen.
var full_head := false
## Nur Schuhe: Absatzhöhe in Metern. Die Beine werden so viel kürzer, die Figur bleibt gleich groß.
var lift := 0.0
## Bauteile, siehe cosmetic_mesh.gd
var parts: Array = []
var groups: Array = []
## Nur Autos: Größe und Farben der Räder, siehe kart.gd
var wheels: Dictionary = {}
## Nur Autos: Abgase { "pos": [[x, y, z], ...], "strength", "color" }, siehe kart.gd
var exhaust: Dictionary = {}
## Nur Flugzeuge: Propellerscheibe { "pos": [x, y, z], "size" }, siehe biplane.gd
var propeller: Dictionary = {}


## Übernimmt die JSON-Daten. Liefert "" oder den Grund, warum die Datei nicht taugt.
## Die ausführliche Prüfung aller Felder macht tools/kosmetik_pruefen.py.
func read(new_id: String, data: Variant) -> String:
	if not data is Dictionary:
		return "kein gültiges JSON"
	if new_id == "" or new_id.length() > MAX_ID_LENGTH:
		return "Dateiname leer oder zu lang"
	for key: String in ["name", "description", "slot", "rarity", "source"]:
		if not data.get(key) is String:
			return "'%s' fehlt" % key
	if not data["slot"] in SLOTS:
		return "slot '%s' gibt es nicht" % data["slot"]
	if not RARITIES.has(data["rarity"]):
		return "rarity '%s' gibt es nicht" % data["rarity"]
	if not data["source"] in SOURCES:
		return "source '%s' gibt es nicht" % data["source"]
	if not data.get("unlock") is Dictionary:
		return "'unlock' fehlt"
	if not data.get("parts", []) is Array or not data.get("groups", []) is Array:
		return "'parts' und 'groups' müssen Listen sein"
	if not data.get("wheels", {}) is Dictionary:
		return "'wheels' muss in { } stehen"
	if not data.get("exhaust", {}) is Dictionary:
		return "'exhaust' muss in { } stehen"
	if not data.get("propeller", {}) is Dictionary:
		return "'propeller' muss in { } stehen"
	id = new_id
	title = data["name"]
	description = data["description"]
	slot = data["slot"]
	rarity = data["rarity"]
	source = data["source"]
	with_crown = data.get("with_crown", false) == true
	full_head = data.get("full_head", false) == true
	parts = data.get("parts", [])
	groups = data.get("groups", [])
	wheels = data.get("wheels", {})
	exhaust = data.get("exhaust", {})
	propeller = data.get("propeller", {})
	var raw_lift: Variant = data.get("lift", 0.0)
	if slot == FEET_SLOT and (raw_lift is float or raw_lift is int):
		lift = clampf(float(raw_lift), 0.0, MAX_LIFT)
	if parts.is_empty() and groups.is_empty():
		return "keine Bauteile"
	var unlock: Dictionary = data["unlock"]
	unlock_type = str(unlock.get("type", ""))
	unlock_minigame = str(unlock.get("minigame", ""))
	unlock_count = maxi(1, int(unlock.get("count", 1)))
	price = maxi(0, int(data.get("price", 0)))
	if unlock_type == "win_minigame":
		if MinigameRegistry.get_info(unlock_minigame) == null:
			return "Minispiel '%s' gibt es nicht" % unlock_minigame
	elif unlock_type != "start" and unlock_type != "shop" and not UNLOCK_TEXTS.has(unlock_type):
		return "Bedingung '%s' gibt es nicht" % unlock_type
	if source == "shop" and price <= 0:
		return "Shop-Stück ohne price"
	for fixed: String in ["start", "pass", "shop"]:
		if (source == fixed) != (unlock_type == fixed):
			return "source '%s' passt nicht zur Bedingung '%s'" % [source, unlock_type]
	return ""


## Name des Seltenheitsgrads, z. B. „Episch“.
func rarity_name() -> String:
	return RARITIES[rarity][0]


func rarity_color() -> Color:
	return RARITIES[rarity][1]


## Bedingung als Satz, z. B. „Gewinne 5 Runden“.
func unlock_text() -> String:
	if unlock_type == "start":
		return "Von Anfang an dabei"
	if unlock_type == "shop":
		return "Im Shop für %d Mongo-Münzen" % price
	if unlock_type == "win_minigame":
		var info := MinigameRegistry.get_info(unlock_minigame)
		var text := "Gewinne „%s“" % (info.title if info else unlock_minigame)
		return text if unlock_count == 1 else "%s %d-mal" % [text, unlock_count]
	var texts: Array = UNLOCK_TEXTS[unlock_type]
	return texts[0] if unlock_count == 1 else texts[1] % unlock_count

extends Node
## Test der Gesichter neben den Namen (ui/face_thumbs.gd: Ranglisten, Abstimmung, Auslosung, Kopfreihe), als Szene:
##   godot --headless --path . res://tools/gesichter_test.tscn
## Mit jeder Kosmetik am Kopf und mit jedem Hut samt den längsten Bärten: Der Kopf ist ganz im Bild und groß genug, und
## nur sehr lange oder breite Haare stehen über. Bilder zum Ansehen: tools/kosmetik_schau.gd. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const FaceThumbs := preload("res://ui/face_thumbs.gd")
## So viel der Bildbreite nimmt der Kopf mindestens ein
const MIN_HEAD := 0.4
const LONG_BEARDS: Array[String] = ["", "rauschebart", "wikingerbart", "bienenbart"]
## Dürfen allein getragen überstehen (breiter und länger als FaceThumbs.MAX_VIEW)
const TOO_BIG: Array[String] = ["miku_twintails", "femme_soule"]

var _failed := 0
var _checks := 0


func _ready() -> void:
	_test({})
	for cosmetic in CosmeticRegistry.all():
		if cosmetic.slot in ["face", "beard"]:
			_test({ cosmetic.slot: cosmetic.id })
		elif cosmetic.slot == "hair":
			for beard in LONG_BEARDS:
				_test({ "hair": cosmetic.id, "beard": beard } if beard != "" else { "hair": cosmetic.id })
	_test_fade()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _test(worn: Dictionary) -> void:
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	var head: Node3D = figure.get_node("Model/Head")
	head.add_child(CosmeticMesh.make_node(worn)) # set_cosmetics tut ohne Grafik nichts
	var view := Transform3D(Basis.looking_at(-FaceThumbs.EYE), head.global_position + FaceThumbs.EYE)
	var bare := FaceThumbs.bounds(head, view, false)
	var all := FaceThumbs.bounds(head, view)
	var frame := FaceThumbs.frame_for(bare, all)
	var what := "+".join(worn.values()) if not worn.is_empty() else "ohne"
	_check(frame.encloses(bare), "%s: Kopf nicht ganz im Bild (%s, Ausschnitt %s)" % [what, bare, frame])
	_check(bare.size.x / frame.size.x >= MIN_HEAD, "%s: Kopf nur %.2f der Bildbreite" % [what, bare.size.x / frame.size.x])
	if worn.size() < 2 and not what in TOO_BIG:
		_check(frame.encloses(all), "%s: steht über (%s, Ausschnitt %s)" % [what, all, frame])
	figure.free()


## Nur der Rand, an dem etwas übersteht, blendet aus.
func _test_fade() -> void:
	var image := Image.create(FaceThumbs.PIXELS, FaceThumbs.PIXELS, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	FaceThumbs._fade_edges(image, Rect2(0, 0, 1, 1), Rect2(0.1, -0.5, 0.8, 1.4))
	var middle := FaceThumbs.PIXELS / 2
	var last := FaceThumbs.PIXELS - 1
	_check(image.get_pixel(middle, last).a < 0.05, "Unten steht etwas über, blendet aber nicht aus")
	for at: Vector2i in [Vector2i(middle, 0), Vector2i(0, middle), Vector2i(last, middle), Vector2i(middle, middle)]:
		_check(image.get_pixelv(at).a == 1.0, "Blendet bei %s aus, obwohl dort nichts übersteht" % at)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", message)

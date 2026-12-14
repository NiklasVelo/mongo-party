extends Node
## Zweiter Schritt der Lade-Clips: macht aus den Rohbildern von tools/lade_clip.gd einen Film.
## Läuft im Movie-Maker-Modus von Godot (--write-movie DATEI.ogv --fixed-fps N); jedes Bild des Films
## zeigt das Rohbild, das zu dieser Zeit aufgenommen wurde. So hat der Film gleichmäßige Zeit, auch
## wenn die Software-Grafik ungleichmäßig schnell gezeichnet hat. Aufruf über tools/lade_clips.sh:
## Es kopiert dieses Skript in ein Wegwerf-Projekt, dessen project.godot die Einstellungen des Films
## (Qualität, Schlüsselbilder, Ton) enthält; der Movie-Maker liest sie vor dem ersten Skript.
##
##   --rohbilder ORDNER   bild_0000.png … und zeiten.txt
##   --dauer S            Länge des Films (Standard: alles)


var _times: PackedInt64Array = []
var _rect := TextureRect.new()
var _dir := ""
var _shown := -1
var _now := 0.0


func _ready() -> void:
	_dir = _arg("rohbilder", "")
	for line in FileAccess.get_file_as_string(_dir + "/zeiten.txt").split("\n", false):
		_times.append(line.to_int())
	if _times.is_empty():
		printerr("Keine Rohbilder in ", _dir)
		get_tree().quit(1)
		return
	var layer := CanvasLayer.new()
	add_child(layer)
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_rect)
	_show(0)


func _process(delta: float) -> void:
	# Im Movie-Maker-Modus ist delta genau 1 / --fixed-fps, egal wie lange ein Bild dauert
	var limit := _arg("dauer", "0").to_float() * 1000.0
	if _now > _times[-1] or (limit > 0.0 and _now >= limit):
		get_tree().quit()
		return
	var index := _shown
	while index + 1 < _times.size() and _times[index + 1] <= _now:
		index += 1
	_show(index)
	_now += delta * 1000.0


func _show(index: int) -> void:
	if index == _shown:
		return
	_shown = index
	_rect.texture = ImageTexture.create_from_image(Image.load_from_file("%s/bild_%04d.png" % [_dir, index]))



## Ohne Projekt-Autoloads: --name WERT aus den Argumenten nach „--“.
func _arg(key: String, default: String) -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--" + key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else default

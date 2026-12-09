extends RefCounted
## Liest Kommandozeilen-Argumente der Form "--key wert" oder "--flag".
## Berücksichtigt sowohl normale Argumente als auch alles nach "--".
## Einbinden per: const CmdLine := preload("res://core/cmdline.gd")

static var _args: Dictionary = {}
static var _parsed := false


static func get_args() -> Dictionary:
	if not _parsed:
		_parsed = true
		var raw: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
		var i := 0
		while i < raw.size():
			var arg: String = raw[i]
			if arg.begins_with("--"):
				var key := arg.substr(2)
				var value := ""
				if "=" in key:
					value = key.get_slice("=", 1)
					key = key.get_slice("=", 0)
				elif i + 1 < raw.size() and not raw[i + 1].begins_with("--"):
					value = raw[i + 1]
					i += 1
				_args[key] = value
			i += 1
	return _args


static func has_flag(key: String) -> bool:
	return get_args().has(key)


## Wert eines Arguments; leerer Wert oder fehlendes Argument -> default.
static func get_value(key: String, default: String = "") -> String:
	var value: String = get_args().get(key, "")
	return value if value != "" else default

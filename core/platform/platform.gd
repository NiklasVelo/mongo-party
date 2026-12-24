class_name Platform
extends RefCounted
## Zwischenschicht zur Plattform (docs/framework.md, „Plattform“): Das Spiel fragt nur hier und kennt keine
## Plattform mit Namen. Ohne Plattform antwortet PlatformBackend, jedes Fenster muss damit funktionieren.

## Merkmal des Export-Presets (custom_features) -> Skript, das PlatformBackend erbt. Als Pfad statt preload:
## Fehlt die Datei oder eine Erweiterung, läuft das Spiel ohne Plattform weiter.
const BACKENDS: Dictionary[String, String] = {}

static var _backend: PlatformBackend


static func backend() -> PlatformBackend:
	if _backend == null:
		_backend = _choose(BACKENDS)
	return _backend


static func _choose(backends: Dictionary) -> PlatformBackend:
	for feature: String in backends:
		if not OS.has_feature(feature):
			continue
		var path: String = backends[feature]
		var script: GDScript = load(path) as GDScript if ResourceLoader.exists(path) else null
		var made: Variant = script.new() if script != null and script.can_instantiate() else null
		if made is PlatformBackend:
			return made
		push_warning("Plattform „%s“ nicht geladen, das Spiel läuft ohne sie." % feature)
	return PlatformBackend.new()


static func id() -> String:
	return backend().id()


static func language() -> String:
	return backend().language()


static func device_name() -> String:
	return backend().device_name()


static func player_name() -> String:
	return backend().player_name()


static func can_login() -> bool:
	return backend().can_login()


static func login_proof() -> String:
	return await backend().login_proof()

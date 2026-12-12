extends RefCounted
## Feste Spieler-ID (UID) dieses Rechners, ohne Konto. Beim ersten Start entsteht ein
## Schlüsselpaar in user://spieler_schluessel.pem; die UID ist der Hash des öffentlichen
## Schlüssels. Zur Anmeldung schickt der Server eine Zufallszahl, der Client unterschreibt sie.
##
## Der private Schlüssel verlässt den Rechner nie: nicht ins Netz, nicht ins Log. Die UID selbst
## ist kein Geheimnis, ohne den Schlüssel nützt sie niemandem.

const PATH := "user://spieler_schluessel.pem"
const UID_LENGTH := 32
const NONCE_SIZE := 32
const KEY_BITS := 2048
## Länge eines öffentlichen RSA-Schlüssels mit 2048 Bit (DER); andere Arten nimmt der Server nicht.
const PUBLIC_KEY_SIZE := 294
const PEM_HEADER := "-----BEGIN PUBLIC KEY-----"
const MAX_PEM_LENGTH := 1000
## Steht vor der Zufallszahl: Was hier unterschrieben wird, taugt für nichts anderes.
const SIGN_PREFIX := "MongoParty-Anmeldung-1\n"

## "" = keine (Schlüssel nicht lesbar oder nicht speicherbar), dann spielt man als Gast.
var uid := ""
var public_key := ""
var _key: CryptoKey = null


## file_path "" = Gast.
func _init(file_path: String = PATH) -> void:
	if file_path == "":
		return
	_key = _load(file_path) if FileAccess.file_exists(file_path) else _create(file_path)
	if _key:
		public_key = _key.save_to_string(true)
		uid = uid_of(public_key)


func is_guest() -> bool:
	return uid == ""


## Antwort auf die Zufallszahl des Servers; leer, wenn sie nicht die erwartete Form hat.
func sign_challenge(nonce: PackedByteArray) -> PackedByteArray:
	if _key == null or nonce.size() != NONCE_SIZE:
		return PackedByteArray()
	return Crypto.new().sign(HashingContext.HASH_SHA256, _digest(nonce), _key)


# --- Server ------------------------------------------------------------------------------

static func make_challenge() -> PackedByteArray:
	return Crypto.new().generate_random_bytes(NONCE_SIZE)


## Liefert die UID, wenn die Unterschrift zu Schlüssel und Zufallszahl passt, sonst "".
static func verify(pem: String, nonce: PackedByteArray, signature: PackedByteArray) -> String:
	if nonce.size() != NONCE_SIZE or signature.size() != KEY_BITS / 8:
		return ""
	var key := _parse_public(pem)
	if key == null or not Crypto.new().verify(HashingContext.HASH_SHA256, _digest(nonce), signature, key):
		return ""
	return uid_of(key.save_to_string(true))


## UID zu einem öffentlichen Schlüssel oder "".
static func uid_of(pem: String) -> String:
	var key := _parse_public(pem)
	return _sha256(_der(key)).hex_encode().left(UID_LENGTH) if key else ""


static func is_uid(text: Variant) -> bool:
	if not text is String or text.length() != UID_LENGTH:
		return false
	for c: String in text:
		if not c in "0123456789abcdef":
			return false
	return true


static func _parse_public(pem: String) -> CryptoKey:
	if pem.length() > MAX_PEM_LENGTH or not pem.begins_with(PEM_HEADER):
		return null
	var key := CryptoKey.new()
	if key.load_from_string(pem, true) != OK or _der(key).size() != PUBLIC_KEY_SIZE:
		return null
	return key


static func _der(key: CryptoKey) -> PackedByteArray:
	var body := ""
	for line in key.save_to_string(true).split("\n", false):
		if not line.begins_with("-----"):
			body += line.strip_edges()
	return Marshalls.base64_to_raw(body)


static func _digest(nonce: PackedByteArray) -> PackedByteArray:
	return _sha256(SIGN_PREFIX.to_utf8_buffer() + nonce)


static func _sha256(data: PackedByteArray) -> PackedByteArray:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(data)
	return hashing.finish()


# --- Datei -------------------------------------------------------------------------------

static func _load(path: String) -> CryptoKey:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("Spieler-Schlüssel nicht lesbar, du spielst als Gast: " + path)
		return null
	var text := file.get_as_text()
	file.close()
	var key := CryptoKey.new()
	if text.begins_with("-----BEGIN") and key.load_from_string(text, false) == OK \
			and not key.is_public_only() and _der(key).size() == PUBLIC_KEY_SIZE:
		return key
	# Kaputte Datei zur Seite legen; die neue UID kann der Server auf die alte umstellen.
	push_warning("Spieler-Schlüssel ist beschädigt und wird neu angelegt: " + path)
	if DirAccess.rename_absolute(path, path + ".kaputt") != OK:
		return null
	return _create(path)


## Erst daneben schreiben, dann umbenennen. Nur für den eigenen Benutzer lesbar.
static func _create(path: String) -> CryptoKey:
	var key := Crypto.new().generate_rsa(KEY_BITS)
	var temp := path + ".neu"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Spieler-Schlüssel kann nicht gespeichert werden, du spielst als Gast: " + path)
		return null
	if OS.get_name() != "Windows":
		FileAccess.set_unix_permissions(temp, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	var ok := file.store_string(key.save_to_string(false))
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(temp, path) != OK:
		push_warning("Spieler-Schlüssel kann nicht gespeichert werden, du spielst als Gast: " + path)
		return null
	return key

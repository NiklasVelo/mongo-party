class_name PlatformBackend
extends RefCounted
## Was das Spiel von der Plattform wissen will, auf der es läuft. Diese Klasse ist die Fassung ohne Plattform
## (Download, Editor, Server): Alles hier funktioniert ohne fremde Dienste. Eine Plattform erbt davon und
## überschreibt nur, was sie anders macht. Zugriff immer über Platform, nie direkt.


## Kurze Kennung, "" = keine Plattform.
func id() -> String:
	return ""


## Sprache der Plattform bzw. des Systems, z. B. "de_DE" (Vorgabe, solange der Spieler keine gewählt hat).
func language() -> String:
	return OS.get_locale()


## Kurzer Gerätehinweis für die Sitzungen beim Konto-Dienst.
func device_name() -> String:
	return OS.get_name()


## Name des Spielers auf der Plattform, "" = keiner. Nur ein Vorschlag: ungeprüft und nicht eindeutig.
func player_name() -> String:
	return ""


## Kann sich der Spieler über die Plattform anmelden (login_proof)?
func can_login() -> bool:
	return false


## Einmaliger Nachweis für den Konto-Dienst, wer angemeldet ist; "" = keiner. Immer mit await aufrufen.
## Den Nachweis prüft der Dienst bei der Plattform, eine bloße Kennung vom Client zählt dort nie.
func login_proof() -> String:
	return ""

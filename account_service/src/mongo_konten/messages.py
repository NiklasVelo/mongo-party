"""Alle Texte, die der Dienst ans Spiel schickt, je mit einem festen Code. Das Spiel zeigt zum Code seinen eigenen,
übersetzbaren Text (core/account/account_messages.gd, gleiche Codes, gleiche deutsche Texte); kennt es den Code nicht,
nimmt es den deutschen Satz von hier. tools/konto_texte_test.py vergleicht beide Listen.

Einen Code nie umbenennen und seine Platzhalter nie ändern: Ältere Spiele kennen ihn. Neuer Sinn = neuer Code."""
from __future__ import annotations

TEXTS = {
    "invalid": "Ungültige Anfrage.",
    "not_found": "Nicht gefunden.",
    "no_account": "Kein Konto mit dieser Kennung.",
    "unknown_account": "Konto unbekannt.",
    "unknown_count": "Unbekannter Zähler.",
    "progress_too_big": "Fortschritt zu groß.",
    # Anmelden, Konto
    "not_logged_in": "Bitte neu anmelden.",
    "wrong_login": "Benutzername oder Passwort falsch.",
    "wrong_login_number": "Kontonummer oder Passwort falsch.",
    "wrong_recovery": "Benutzername oder Code falsch.",
    "wrong_password": "Das Passwort stimmt nicht.",
    "wrong_old_password": "Das bisherige Passwort stimmt nicht.",
    "must_change_pw": "Bitte zuerst ein eigenes Passwort festlegen.",
    "update_required": "Bitte das Spiel aktualisieren: Konten brauchen jetzt einen Benutzernamen.",
    "number_login_ended": "Melde dich mit deinem Benutzernamen an. Benutzernamen vergessen? "
                          "Nutze „Passwort vergessen“ mit deinem Wiederherstellungscode.",
    "no_number": "Konnte keine Kontonummer erzeugen. Bitte noch einmal versuchen.",
    "register_limit": "Von diesem Anschluss wurden heute schon zu viele Konten angelegt. Morgen wieder oder beim Admin melden.",
    "busy": "Gerade ist viel los. Bitte in ein paar Sekunden noch einmal versuchen.",
    "slow_down": "Zu viele Fehlversuche. Bitte %d s warten.",
    "recover_paused": "Für dieses Konto gab es zu viele falsche Codes. Die Wiederherstellung "
                      "ist für einen Tag pausiert; mit dem Passwort anmelden geht weiter.",
    "password_short": "Das Passwort braucht mindestens %d Zeichen.",
    "password_long": "Das Passwort darf höchstens %d Zeichen haben.",
    "name_short": "Der Name braucht mindestens %d Zeichen.",
    "name_long": "Der Name darf höchstens %d Zeichen haben.",
    "name_taken": "Dieser Name ist schon vergeben.",
    "name_cooldown": "Den Namen kannst du in %d Tag(en) wieder ändern.",
    "username_short": "Der Benutzername braucht mindestens %d Zeichen.",
    "username_long": "Der Benutzername darf höchstens %d Zeichen haben.",
    "username_chars": "Im Benutzernamen gehen nur Buchstaben a–z, Ziffern und _ . - (keine Umlaute, keine Leerzeichen).",
    "username_start": "Der Benutzername muss mit einem Buchstaben oder einer Ziffer beginnen.",
    "username_marks": "Im Benutzernamen dürfen _ . - nicht direkt hintereinander stehen.",
    "username_digits": "Der Benutzername darf nicht nur aus Ziffern bestehen.",
    "username_reserved": "Dieser Benutzername ist reserviert.",
    "username_taken": "Dieser Benutzername ist schon vergeben.",
    "username_set": "Du hast schon einen Benutzernamen. Ändern kann ihn nur der Admin.",
    "no_password": "Dieses Konto hat kein Passwort.",
    "reauth_required": "Bitte melde dich zur Sicherheit neu an und versuche es dann noch einmal.",
    "identity_taken": "Diese Anmeldung gehört schon zu einem anderen Konto.",
    "already_linked": "Dein Konto ist dort schon mit einer anderen Anmeldung verknüpft.",
    "no_username": "Dieses Konto hat keinen Benutzernamen. Bitte zuerst einen vergeben.",
    # Beitreten, Server
    "bad_server": "Ungültige Server-Adresse.",
    "no_address": "Mindestens eine Adresse angeben, z. B. halluzinator.de:7777",
    "already_playing": "Dieses Konto spielt schon.",
    "already_playing_until": "Dieses Konto spielt schon (in einem anderen Fenster oder auf einem anderen PC). "
                             "Nach einem Absturz geht es in spätestens %d s wieder.",
    "ticket_expired": "Anmeldung abgelaufen. Bitte noch einmal beitreten.",
    "ticket_other_server": "Dieses Ticket gilt für einen anderen Server.",
    "unknown_server": "Dieser Server ist beim Konto-Dienst nicht angemeldet.",
    "account_inactive": "Konto nicht aktiv.",
    "bad_server_key": "Unbekannter Server-Schlüssel.",
    "not_official": "Nur offizielle Server dürfen Ergebnisse melden.",
    # Private Runden
    "rounds_offline": "Private Runden sind gerade nicht erreichbar. Versuch es später noch einmal.",
    "rounds_full": "Gerade laufen zu viele private Runden. Versuch es in ein paar Minuten noch einmal.",
    "too_many_rounds": "Du hast schon %d private Runden offen. Sie schließen von selbst, sobald niemand mehr darin ist.",
    "rounds_slow_down": "Du hast in der letzten Stunde schon sehr viele Runden erstellt. Bitte später noch einmal.",
    "round_unknown": "Diesen Code gibt es nicht. Bitte prüfen und noch einmal eingeben.",
    "round_ended": "Diese Runde ist schon beendet.",
    "round_failed": "Die Runde konnte nicht gestartet werden. Bitte erstelle eine neue.",
    "round_full": "Diese Runde ist voll (höchstens %d Spieler).",
    # Serverliste, selbst betriebene Server
    "server_list_off": "Die Serverliste ist gerade ausgeschaltet.",
    "no_such_server": "Diesen Server gibt es nicht.",
    "server_offline": "Dieser Server läuft gerade nicht.",
    "server_title_short": "Der Servername braucht mindestens %d Buchstaben oder Ziffern.",
    "too_many_servers": "Du hast schon %d Server angelegt. Lösche erst einen davon.",
    "server_banned": "Du bist auf diesem Server gesperrt.",
    "server_password_needed": "Dieser Server hat ein Passwort.",
    "server_password_wrong": "Das Server-Passwort stimmt nicht.",
    "invite_required": "Auf diesen Server kommst du nur mit einem Einladungscode.",
    "invite_unknown": "Dieser Einladungscode gilt nicht oder nicht mehr.",
    "server_hidden": "Dieser Server wurde ausgeblendet und lässt sich nicht löschen. Melde dich beim Admin.",
    "too_many_invites": "Es gibt schon %d gültige Einladungen. Widerrufe erst eine davon.",
    "too_many_bans": "Auf diesem Server sind schon %d Spieler gesperrt.",
    "own_server": "Das geht bei deinem eigenen Server nicht.",
    "report_limit": "Du hast heute schon viele Server gemeldet. Morgen geht es wieder.",
    "too_many_requests": "Zu viele Anfragen. Bitte einen Moment warten.",
    # Shop
    "not_in_shop": "Dieses Stück gibt es nicht im Shop.",
    "not_today": "Das gibt es heute nicht im Shop. Schau morgen wieder rein!",
    "price_changed": "Der Preis hat sich geändert: jetzt %d Münzen.",
    "already_owned": "Das hast du schon.",
    "not_enough_coins": "Dafür fehlen dir noch %d Münzen.",
}


class Message(str):
    """Fertiger deutscher Satz (überall als Text benutzbar), der Code und Argumente noch kennt."""

    code: str
    args: tuple


def text(code: str, *args: int) -> Message:
    result = Message(TEXTS[code] % args if args else TEXTS[code])
    result.code, result.args = code, args
    return result

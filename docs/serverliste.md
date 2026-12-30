# Serverliste und selbst betriebene Server

Spieler können eigene Minispiel-Server betreiben, mit eigenem Namen, Zugang und Sperrliste. Sie stehen in einer Liste im Spiel. **Ab Werk
ist sie aus**, dann ist im Spiel nichts davon zu sehen. Münzen, Fortschritt, Battle Pass und Rekorde zählen weiter nur auf unseren Servern:
Ein selbst betriebener ist beim Dienst immer `official = 0` (docs/plan-konten.md, „Server-ID“).

## Ein- und ausschalten

Auf dem Server des Konto-Dienstes, wirkt sofort und ohne Neustart:

```
mongo-konten serverliste            # Schalter, alle Server, Meldungen
mongo-konten serverliste an | aus
mongo-konten server-ausblenden SERVER-ID | server-einblenden SERVER-ID
mongo-konten server-entfernen NAME  # NAME aus server-liste; ganz weg samt Schlüssel
```

Dasselbe für das Admin-Portal: `GET /admin/v1/servers`, `POST /admin/v1/server-list {enabled}`, `POST /admin/v1/servers/ID/hide | show | reports-clear`.

**Aus** heißt: keine Liste, keine neuen Server, keine Einladungen, keine Meldungen. Laufende Server bleiben über ihre Adresse erreichbar, Passwort
und Sperren gelten dort weiter.

## Wer entscheidet was

| | |
|---|---|
| Besitzer (sein Konto) | Name, Zugang, Passwort, Gäste, Einladungen, Sperren, Schlüssel; höchstens 3 Server |
| Server (sein Schlüssel) | meldet alle 30 s, dass er läuft: Version, Sprache, Spielerzahl. Darf Spieler bei sich sperren, sonst nichts |
| Konto-Dienst | Adresse (sieht er selbst), Erreichbarkeit (klopft an), ob jemand hinein darf |
| wir | Schalter, Ausblenden; ein gesperrtes Konto verliert auch seine Server |

- **Schlüssel:** gehört einem Konto, gilt bis er erneuert oder widerrufen wird, liegt beim Dienst nur als SHA-256. Er beginnt mit `mongo-server-`.
  Daran erkennt der Dienst auch einen ungültigen und lehnt ihn ab: Sonst liefe der Server als namenloser weiter, ohne Passwort und Sperren.
- **Zugang** prüft der Dienst, bevor er das Beitritts-Ticket ausstellt (`hosting.needs_password`, `api.join_ticket`), egal ob jemand über Liste,
  Code oder Adresse kommt, und auch bei alten Spielen. Passwort und Code gehen nur per HTTPS an den Dienst, nie an den Spielserver.
  - `public`: jeder mit Konto.
  - `password`: steht mit Schloss in der Liste. Nur als argon2-Hash gespeichert, Bremse je Konto und Server (5 frei) und je Anschluss (30 frei).
  - `invite`: steht nicht in der Liste. Codes mit 10 Zeichen, laufen ab (1 Stunde bis 30 Tage) und lassen sich widerrufen. Sie ersetzen
    auch ein Passwort. Bremse gegen Raten wie bei privaten Runden.
  - Der Besitzer kommt immer hinein. „Nur Freunde“ gibt es noch nicht.
- **Gäste** ohne Konto lässt der Server nur herein, wenn der Besitzer es erlaubt (ab Werk nein) und der Zugang `public` ist: Ein Gast zeigt weder
  Passwort noch Einladung und lässt sich nicht sperren.
- **Sperren** gelten je Server nach Spieler-ID, geprüft beim Ausstellen und noch einmal beim Einlösen des Tickets.

## Liste

Es steht nur drin, wer sich in den letzten 100 s gemeldet hat, nicht ausgeblendet und nicht „nur Einladung“ ist. Die Adresse steht nicht dabei,
die gibt es erst mit dem Ticket. Höchstens 300 Einträge, Erreichbare und Belebte zuerst.

Alles vom Server oder Besitzer gilt als nicht vertrauenswürdig: Der Name hat höchstens 32 Zeichen, ohne Steuer- und unsichtbare Zeichen, ohne
eckige Klammern (BBCode); Version und Sprache nur aus festen Zeichen, Spielerzahl 0 bis 12. Das Spiel zeigt sie in einfachen Labels.
Drosseln stehen in `throttle.py` (je Minute 120 Meldungen je Anschluss, 40 Listen und 30 Änderungen je Konto).

**Erreichbarkeit** (`reach.py`): Der Dienst schickt ein kleines UDP-Paket an genau die Adresse, von der sich der Server per HTTPS gemeldet hat,
nie an eine genannte. Nur öffentliche Adressen, Ports ab 1024, je Ziel höchstens einmal je Minute. Der Spielserver merkt davon nichts.

## Im Spiel

| Was | Wo |
|---|---|
| Knopf im Hauptmenü (nur wenn eingeschaltet), Liste, Beitreten, Melden | `ui/main_menu.gd`, `ui/server_list_panel.gd`, `ui/server_report_panel.gd` |
| „Mein Server“: anlegen, einstellen, hier starten, Einladungen, Gesperrte, Schlüssel | `ui/server_own_page.gd`, `ui/server_own_windows.gd` |
| Passwort- und Codefeld mit Bildschirmtastatur für den Controller | `ui/text_prompt.gd`, `ui/pad_keyboard.gd` |
| Rauswerfen und Sperren (Lobby, im Spiel über die Einstellungen) | `ui/moderation_panel.gd`, `NetworkManager.request_remove_player` |
| Aufrufe an den Dienst, Server-Schlüssel | `core/account/account_client.gd` |

- **Starten:** „Hier starten“ hostet auf diesem PC (Host-Modus), solange das Spiel offen ist. Dauerhaft auf einem anderen Rechner: Schlüssel in eine Datei,
  dann `--headless -- --server --port 7777 --server-key-file DATEI`. Am Anfang `mongo-server-` erkennt das Spiel, dass es keiner von unseren ist.
- **Ohne Bestätigung kommt niemand herein:** Nimmt der Dienst den Schlüssel nicht an oder ist er älter und kennt keine Passwörter, lehnt der Server alle ab.
  Antwortet der Dienst nur kurz nicht, gilt seine letzte Antwort weiter.
- **Rauswerfen** darf nur der Besitzer; wer das ist, sagt der Dienst beim Einlösen des Tickets. Rausgeworfene kommen 5 Minuten nicht wieder herein
  (merkt sich der Server bis zum Neustart), Gäste sofort.
- Der Schlüssel liegt auf dem PC in `user://server_schluessel.json`, nur für den Benutzer des Rechners, wie die Anmeldung in `konto.json`.
- „Hosten“ im Hauptmenü und Server ohne Schlüssel sind wie immer: ohne Namen, nicht in der Liste, Gäste erlaubt.

Noch nicht dabei: „Nur Freunde“, eigene Rekordliste je Server, Serverpaket, automatische Portfreigabe.

## Prüfen

- Dienst: `account_service/tests/test_hosting.py`, `tests/test_reach.py`. Neue Endpunkte für Server gehören in `test_foreign_server_counts_nothing`.
- Spiel: `tools/serverliste_test.tscn`, mit dem Controller `tools/menue_controller_test.tscn`, echtes Netz mit echtem Dienst `tools/serverliste_lauf.sh`.
- Bilder: `godot --path . res://tools/ui_schau.tscn -- --nur server --lang en --bilder ORDNER`.

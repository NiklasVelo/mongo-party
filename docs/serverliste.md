# Serverliste und selbst betriebene Server

Spieler können eigene Minispiel-Server betreiben, mit eigenem Namen, Zugang und Sperrliste. Sie stehen in einer Liste im Spiel. **Ab Werk
ist sie aus**, dann ist im Spiel nichts davon zu sehen. Münzen, Fortschritt, Battle Pass und zentrale Rekorde zählen weiter nur auf unseren Servern:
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
| Server (sein Schlüssel) | meldet alle 30 s, dass er läuft: Version, Sprache, Spielerzahl, Plätze (Migration 018). Darf Spieler bei sich sperren und beim Start seinen eigenen Namen, Zugang, sein Passwort und Gäste setzen (Einstellungsdatei, `PUT /v1/server/settings`), sonst nichts |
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
| Rekordliste des Servers (Lobby) | `ui/server_records_panel.gd`, `core/server_records.gd` |
| Aufrufe an den Dienst, Server-Schlüssel | `core/account/account_client.gd` |

- **Starten:** „Hier starten“ hostet auf diesem PC (Host-Modus), solange das Spiel offen ist. Dauerhaft auf einem anderen Rechner: Schlüssel in eine Datei,
  dann `--headless -- --server --port 7777 --server-key-file DATEI`. Am Anfang `mongo-server-` erkennt das Spiel, dass es keiner von unseren ist.
- **Einstellungsdatei** (`--server-config`, `core/server_config.gd`, Anleitung [`server-hosten.md`](server-hosten.md)): Was dort zu Name, Zugang, Passwort
  oder Gästen steht, geht einmal je Start an den Dienst, **vor** der ersten Meldung. Lehnt er es ab, beendet sich der Server; ist er nicht erreichbar oder zu
  alt, kommt niemand herein. So läuft nie ein Server mit offenerem Zugang, als in der Datei steht. Meldungen nennen nur die Zeile, nie den Inhalt.
- **Ohne Bestätigung kommt niemand herein:** Nimmt der Dienst den Schlüssel nicht an oder ist er älter und kennt keine Passwörter, lehnt der Server alle ab.
  Antwortet der Dienst nur kurz nicht, gilt seine letzte Antwort weiter.
- **Rauswerfen** darf nur der Besitzer; wer das ist, sagt der Dienst beim Einlösen des Tickets. Rausgeworfene kommen 5 Minuten nicht wieder herein
  (merkt sich der Server bis zum Neustart), Gäste sofort.
- Der Schlüssel liegt auf dem PC in `user://server_schluessel.json`, nur für den Benutzer des Rechners, wie die Anmeldung in `konto.json`.
- „Hosten“ im Hauptmenü und Server ohne Schlüssel sind wie immer: ohne Namen, nicht in der Liste, Gäste erlaubt.

## Portfreigabe per UPnP

`core/port_forward.gd` (Knoten `NetworkManager/PortForward`), ab Werk aus. Einschalten: Schalter im Hauptmenü und unter „Mein Server“ (`ui/upnp_switch.gd`,
`Settings.upnp`) bzw. `upnp = on` in der Einstellungsdatei. Freigegeben wird nur der eine UDP-Port auf diesen Rechner.

- Eigener Thread: Der Router antwortet erst nach Sekunden oder gar nicht, der Server startet sofort.
- Frist eine Stunde, zur Hälfte erneuert. Beenden gibt die Freigabe zurück, nach einem Absturz läuft sie aus. Router ohne Fristen: dauerhaft, die Meldung sagt es.
- Belegt ein anderes Gerät den Port, bleibt dessen Freigabe unangetastet, auch wenn es ihn erst nach Ablauf unserer Frist bekommen hat. Das hängt daran,
  dass der Router den Konflikt meldet, wie UPnP es verlangt: Nachsehen, wem ein Port gehört, kann Godot nicht.
- Der Router ist fremde Eingabe: Seine Steueradresse muss im Heimnetz liegen, eine unsinnige Internet-Adresse wird verworfen. Zögert ein Gerät seine Antwort
  endlos hinaus, bricht Godot nicht ab; das Spiel bleibt bedienbar, und beim Beenden wartet es höchstens 10 s.
- Die Internet-Adresse des Routers steht nur im Log eines eigenen Servers, nie im Bild (Streams). Ist sie nicht öffentlich (DS-Lite, CGNAT), sagt die
  Meldung, dass eine Freigabe nicht hilft.
- Die Erreichbarkeit prüft der Dienst höchstens einmal je Minute, sie kann nach dem Freigeben also kurz noch „nicht erreichbar“ zeigen.
- Tests nehmen einen nachgestellten Router (`make_router`), nie das echte Netz.

## Serverpaket

`server_paket/` (Vorlage der Einstellungen, Startskripte, `override.cfg`) und `tools/server_paket.sh` (baut die Zips für Linux und Windows, braucht die
Exportvorlagen, lädt nichts hoch). Es ist dasselbe Spiel mit den Export-Presets „Linux Server“ und „Windows Server“: Merkmal `dedicated_server`, also immer ohne
Fenster, ohne die Clips des Ladescreens. Was ins Zip kommt, steht einzeln in `tools/server_paket_packen.py`; Schlüssel oder Passwörter darin brechen den Bau ab.

Godot kennt kein Signal zum Beenden (Strg+C und systemd beenden es sofort, die Portfreigabe bliebe stehen). Deshalb `--stop-file DATEI`: Erscheint sie, verabschiedet
der Server die Spieler, nimmt sich aus der Liste, gibt den Port zurück und endet. Die Startskripte legen sie an.

## Eigene Rekordliste

Jeder Server der Serverliste führt seine eigenen Rekorde und Bestenlisten (`core/server_records.gd`, gerechnet und gespeichert mit
`core/highscores.gd` wie die zentralen). Der Konto-Dienst bekommt davon nichts und braucht dafür auch nichts.

- **Datei** auf dem Rechner, auf dem der Server läuft: `user://rekorde_server_<Server-ID>.json`, der volle Pfad steht im Log. Sie übersteht Neustart,
  Update und einen neuen Schlüssel. Wer seinen Server im Spiel löscht, löscht damit auch die Datei auf diesem PC. Ein Umzug ist eine Kopie der Datei.
- **Anzeige:** Ladescreen und Ergebnis zeigen auf solchen Servern nur diese Liste, darüber steht „Rekorde auf „NAME““. Den Namen nennt der Konto-Dienst
  mit dem Beitritts-Ticket (`title`), nicht der Server. Nennt ein älterer Dienst keinen, steht dort „Rekorde dieses Servers“.
- **Ganze Liste:** in der Lobby „Rekorde dieses Servers …“ (`ui/server_records_panel.gd`), für alle, höchstens 300 Einträge.
- **Löschen** darf nur der Besitzer, dort einzeln oder alles, jeweils mit Rückfrage. Der Server prüft das bei jeder Anfrage. Steht jemand
  als Rekord und in der Bestenliste, sind das zwei Einträge. Ohne Spiel: Server beenden, Datei löschen.
- **Nicht vertrauenswürdig:** Was ein fremder Server schickt, geht beim Spieler durch `ServerRecords.clean_…`: Namen höchstens 40 Zeichen (Teams 160), ohne Steuer-
  und unsichtbare Zeichen und ohne eckige Klammern, Werte über 0 bis 10⁹, Datum nur als Datum, höchstens 10 Plätze je Bestenliste, nur
  Minispiele, die es gibt. Angezeigt wird alles in einfachen Labels.
- Einträge hängen am Namen, nicht am Konto: Der Server braucht so keine Kennungen aufzuheben, und Gäste stehen mit in der Liste.
- Unsere Server und Server ohne Schlüssel („Hosten“ im Hauptmenü) sind wie bisher: die einen melden zentral, die anderen zeigen die zentralen Rekorde nur an.

Noch nicht dabei: „Nur Freunde“. Die Serverpakete hängen noch an keinem Release.

## Prüfen

- Dienst: `account_service/tests/test_hosting.py`, `tests/test_reach.py`. Neue Endpunkte für Server gehören in `test_foreign_server_counts_nothing`.
- Spiel: `tools/serverliste_test.tscn`, mit dem Controller `tools/menue_controller_test.tscn`, echtes Netz mit echtem Dienst `tools/serverliste_lauf.sh`.
- Rekordliste: `tools/server_rekorde_test.tscn` (mit Gegenprobe: dieselbe Runde auf einem offiziellen Server), echtes Netz mit Neustart `tools/server_rekorde_lauf.sh`.
- Serverpaket: `tools/server_paket_test.tscn` (Einstellungsdatei, Portfreigabe), `tools/server_paket_zip_test.py` (Inhalt der Zips), wirklich gestartet mit
  echtem Dienst `tools/server_paket_lauf.sh` (ohne Exportvorlagen).
- Bilder: `godot --path . res://tools/ui_schau.tscn -- --nur server --lang en --bilder ORDNER`.

# Einen eigenen Mongo-Party-Server betreiben

English: [`server-hosting.en.md`](server-hosting.en.md)

Auf einem eigenen Server spielst du mit deinen Freunden, wann du willst. Vorwissen brauchst du keins, nur etwa eine halbe Stunde Zeit.
Gut zu wissen: Runden auf eigenen Servern zählen nicht für Münzen, Battle Pass, Fortschritt und die zentralen Rekorde.

## Welcher Weg passt?

| Du willst … | Dann |
|---|---|
| ab und zu mit Freunden spielen | **im Spiel hosten**: im Hauptmenü auf „Hosten (lokal testen)“. Der Server läuft, solange dein Spiel offen ist. |
| einen Server, der ohne dein Spiel läuft, auch auf einem anderen Rechner | das **Serverpaket**, ab Schritt 1 |

In beiden Fällen müssen deine Freunde dich über das Internet erreichen: [Port freigeben](#4-port-freigeben). Im selben Heimnetz braucht ihr das nicht.

**Vorher überlegen:** Wer beitritt, erfährt die Internet-Adresse des Servers. Steht er bei dir zu Hause, ist das deine. Gib sie nur Leuten, denen
du vertraust, oder miete einen kleinen Server.

## 1. Paket holen

Das Paket gibt es für Windows (`MongoParty-Server-…-windows.zip`) und Linux (`MongoParty-Server-…-linux.zip`), jeweils für 64-Bit-PCs (x86_64).

> **Stand jetzt:** Die Pakete liegen noch nicht bei den Releases auf GitHub. Du bekommst sie von uns oder baust sie selbst
> ([unten](#paket-selbst-bauen)).

**Die Version muss genau zu der deiner Mitspieler passen.** Sie steht im Namen des Pakets und im Spiel unten rechts im Hauptmenü.

Entpacke die Zip-Datei in einen eigenen Ordner. Nicht direkt in der Zip-Datei starten und unter Windows nicht nach `C:\Programme`, dort darf das
Paket nicht schreiben.

## 2. Starten

- **Windows:** Doppelklick auf `start-server.bat`. Fragt die Windows-Firewall, erlaube den Zugriff. Warnt Windows vor einem unbekannten
  Programm, liegt das daran, dass es nicht signiert ist.
- **Linux:** im Ordner des Pakets `./start-server.sh`

Beim ersten Start entsteht `server-settings.cfg`, das ist deine Einstellungsdatei. Der Server läuft, wenn da steht:

```
[Server] Dedizierter Server läuft auf Port 7777 (max. 12 Spieler, Version …)
```

**Ausprobieren:** Starte das Spiel auf demselben Rechner, trag `127.0.0.1` und Port `7777` ein und klick auf „Beitreten“.

**Beenden:** Windows: Doppelklick auf `stop-server.bat`. Linux: `Strg+C`. So verabschiedet sich der Server und gibt den Port im Router zurück.
Schließt du nur das Fenster, bleibt eine automatische Portfreigabe noch bis zu einer Stunde bestehen.

## 3. Einstellen

Öffne `server-settings.cfg` mit einem Texteditor (Windows: Rechtsklick, „Öffnen mit“, „Editor“). In jeder Zeile steht `name = wert`. Danach den Server neu starten.

| Einstellung | Bedeutung |
|---|---|
| `port` | Port (UDP), 1024 bis 65535, normal 7777 |
| `max_players` | höchstens so viele Spieler, 2 bis 12 |
| `upnp` | `on`: den Port automatisch im Router freigeben. Ab Werk `off` |
| `language` | Serversprache für Spiele mit Wörtern: `de` oder `en` |
| `key_file` | Datei mit deinem Schlüssel, siehe Schritt 5 |
| `name`, `access`, `password`, `guests` | nur mit Schlüssel, siehe Schritt 5 |

Stimmt etwas nicht, startet der Server nicht und nennt die Zeile.

## 4. Port freigeben

Dein Router lässt von außen erst einmal niemanden herein. Er braucht eine Freigabe für **Port 7777, Protokoll UDP**, auf den Rechner mit dem Server.

**Automatisch (UPnP):** Setz `upnp = on` in der Einstellungsdatei. Hostest du im Spiel, schalte im Hauptmenü „Beim Hosten Port im Router freigeben (UPnP)“ ein.
Nach ein paar Sekunden steht im Log des Servers bzw. in der Lobby, ob es geklappt hat. Viele Router haben UPnP ausgeschaltet; bei der FRITZ!Box heißt es
„Selbstständige Portfreigaben“ und gilt je Gerät. Mit UPnP kann jedes Programm auf dem Gerät Ports öffnen. Wer das nicht will, macht es von Hand.

**Von Hand:**
1. Öffne die Einstellungen deines Routers im Browser. Die Adresse steht oft auf seiner Unterseite, z. B. `192.168.178.1` oder `192.168.1.1`.
2. Such „Portfreigabe“, „Portweiterleitung“ oder „Port Forwarding“.
3. Leg eine neue Freigabe an: Protokoll **UDP**, Port außen und innen **7777**, Ziel ist der Rechner mit dem Server.

**Gemieteter Server:** Einen Router gibt es dort nicht. Öffne den Port in der Firewall, unter Linux z. B. `sudo ufw allow 7777/udp`, und falls es eine gibt,
auch in der Firewall des Anbieters.

**Geht es trotzdem nicht?** Manche Anschlüsse (oft Glasfaser, Kabel und Mobilfunk) haben keine eigene öffentliche IPv4-Adresse, das heißt dann „DS-Lite“ oder „CGNAT“.
So prüfst du es: Vergleiche die Internet-Adresse, die dein Router anzeigt, mit der, die eine Seite für „Wie ist meine IP“ nennt. Sind die IPv4-Adressen verschieden, hilft keine Portfreigabe.
Frag deinen Anbieter nach einer eigenen IPv4-Adresse, miete einen Server oder nimm im Hauptmenü „Private Runde …“, falls der Knopf zu sehen ist: Die läuft auf unserem Server.

Deine Freunde tragen im Hauptmenü deine **Internet-Adresse** und den Port ein. Bei den meisten Anschlüssen zu Hause ändert sich die Adresse ab und zu.

## 5. Name, Zugang und Schlüssel

Ohne Schlüssel hat dein Server keinen Namen, steht in keiner Liste, und jeder mit der Adresse kommt herein. Mit Schlüssel gehört er deinem Konto:
Du bestimmst, wer herein darf, und kannst Spieler rauswerfen und sperren.

> Das geht nur, wenn im Hauptmenü der Knopf **„Serverliste …“** zu sehen ist. Fehlt er, ist die Serverliste noch nicht eingeschaltet. Dann lass
> `key_file`, `name`, `access`, `password` und `guests` leer.

1. Im Spiel: „Serverliste …“, Reiter „Mein Server“, Namen eintragen, „Server anlegen“.
2. „Schlüssel …“, dann „Schlüssel kopieren“.
3. Leg im Ordner des Pakets eine Textdatei `server-key.txt` an, füg den Schlüssel ein und speichere. Sonst darf nichts darin stehen.
4. In `server-settings.cfg`: `key_file = server-key.txt`, dann den Server neu starten.

**Der Schlüssel ist geheim.** Wer ihn hat, kann sich als dein Server ausgeben. Ist er in falsche Hände geraten: im selben Fenster „Erneuern“ und den neuen eintragen.

### Zugang wählen

| `access` | Wer kommt herein? |
|---|---|
| `public` | jeder mit Konto, der Server steht in der Liste. Mit `guests = on` auch Spieler ohne Konto; die lassen sich nicht sperren |
| `password` | nur mit Passwort oder Einladungscode, in der Liste mit Schloss |
| `invite` | nur mit Einladungscode, steht nicht in der Liste. Codes machst du im Spiel unter „Mein Server“, „Einladungen …“ |

Du selbst kommst mit deinem Konto immer herein. Lässt du `name`, `access`, `password` und `guests` leer, gilt, was du im Spiel unter „Mein Server“ einstellst. Steht etwas in der Datei, gilt
das ab jedem Start. Das Passwort steht lesbar in der Datei, nimm also keines, das du woanders benutzt. Ins Log schreibt der Server weder Passwort noch Schlüssel.

„Mein Server“ zeigt auch, ob dein Server **von außen erreichbar** ist. Das prüft unser Dienst höchstens einmal je Minute, kurz nach dem Start kann die Anzeige also noch hinterherhinken.

## 6. Aktualisieren

Kommt eine neue Version des Spiels, braucht auch dein Server sie, sonst kann niemand beitreten.

1. Server beenden.
2. Neues Paket in einen neuen Ordner entpacken.
3. `server-settings.cfg` und `server-key.txt` aus dem alten Ordner hineinkopieren.
4. Neuen Server starten. Läuft alles, kannst du den alten Ordner löschen.

Rekorde bleiben erhalten, sie liegen nicht im Ordner des Pakets.

## 7. Rekorde sichern

Ein Server mit Schlüssel führt eine eigene Rekordliste. Sie liegt in einer Datei `rekorde_server_….json` auf dem Rechner mit dem Server:

- Windows: `%APPDATA%\Godot\app_userdata\Mongo Party` (so in die Adresszeile des Explorers eintippen)
- Linux: `~/.local/share/godot/app_userdata/Mongo Party`

Den genauen Pfad nennt das Log in der Zeile „Eigene Rekordliste dieses Servers“. **Sichern:** Datei kopieren. **Zurückholen oder umziehen:** Server beenden,
Datei auf dem (neuen) Rechner in denselben Ordner legen, Server starten.

## 8. Dauerhaft betreiben (Linux)

Damit der Server nach einem Neustart des Rechners von selbst läuft, z. B. mit dem Paket in `/opt/mongo-server` und einem eigenen Benutzer:

```bash
sudo useradd --system --create-home --home-dir /var/lib/mongo-server mongoserver
sudo chown -R mongoserver /opt/mongo-server
```

`/etc/systemd/system/mongo-server.service`:

```ini
[Unit]
Description=Mongo Party Server
Wants=network-online.target
After=network-online.target

[Service]
User=mongoserver
ExecStart=/opt/mongo-server/start-server.sh
KillMode=mixed
TimeoutStopSec=25
Restart=on-failure
RestartSec=10
RestartPreventExitStatus=1

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now mongo-server
journalctl -u mongo-server -f      # Log ansehen, Ende mit Strg+C
```

## Häufige Fehler

| Meldung oder Problem | Lösung |
|---|---|
| „Zeile …“ beim Start | In dieser Zeile von `server-settings.cfg` stimmt etwas nicht, die Meldung sagt, was. |
| „Server konnte nicht gestartet werden (Port … belegt?)“ | Läuft schon ein Server oder hostest du gerade im Spiel? Beenden oder einen anderen `port` nehmen. |
| „Andere Spielversion“ beim Beitreten | Server und Spiel brauchen dieselbe Version, siehe [Aktualisieren](#6-aktualisieren). |
| Zeitüberschreitung beim Beitreten | Port nicht freigegeben, falsche Adresse oder Firewall. Klappt es mit `127.0.0.1` auf dem Server-Rechner selbst, liegt es an [Schritt 4](#4-port-freigeben). |
| Freunde kommen herein, du selbst über deine Internet-Adresse nicht | Manche Router können das nicht. Nimm `127.0.0.1` oder die Adresse des Rechners im Heimnetz. |
| „Kein Router mit UPnP gefunden“ | UPnP im Router einschalten oder den Port von Hand freigeben. |
| „Port … ist im Router schon für ein anderes Gerät freigegeben“ | Alte Freigabe im Router löschen oder anderen `port` nehmen. |
| „Dein Router hat keine eigene öffentliche IPv4-Adresse“ | Siehe „Geht es trotzdem nicht?“ in [Schritt 4](#4-port-freigeben). |
| „Der Konto-Dienst nimmt den Schlüssel nicht an“ | Er wurde erneuert oder widerrufen. Neuen Schlüssel aus dem Spiel in `server-key.txt` einfügen. |
| „Konto-Dienst nicht erreichbar“ | Der Server versucht es alle 30 Sekunden wieder. Bis dahin kommt niemand herein. Hat der Rechner Internet? |
| „Der Server ist voll“ | `max_players` erhöhen, mehr als 12 gehen nicht. |

## Paket selbst bauen

Für alle, die mit dem Quelltext umgehen können: Godot 4.7.2 mit seinen Exportvorlagen, dann das Release auschecken, mit dem deine Mitspieler spielen (das Tag heißt wie die Version, z. B. `v3.7.0`), und

```bash
tools/server_paket.sh          # Pakete liegen danach in build/server/out
```

Ein selbst gebautes Paket ohne Release-Tag trägt eine Entwicklerversion wie `3.7.0-dev` und spielt nur mit genau so gebauten Spielen zusammen. Wie der
Server innen arbeitet, steht in [`serverliste.md`](serverliste.md).

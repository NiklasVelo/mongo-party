# Private Runden

Ein Spieler erstellt im Hauptmenü eine private Runde und bekommt einen Einladungscode (`K7MQ-4XPT`), andere kommen mit
dem Code dazu. Jede Runde ist ein eigener Serverprozess mit eigenem Port und wie immer höchstens 12 Spielern. Der öffentliche
Server läuft unabhängig davon weiter.

Das Ganze ist **aus, bis jemand den Rundenverwalter startet**. Ohne ihn zeigt das Menü keinen Knopf und alles ist wie vorher.

## Wer macht was

| Teil | Aufgabe |
|---|---|
| Konto-Dienst (`account_service/src/mongo_konten/rounds.py`) | vergibt Codes, prüft den Beitritt, gibt Adresse und Ticket heraus |
| Rundenverwalter (`tools/runden_verwalter.py`) | läuft auf dem Spielserver, startet je Bestellung einen Serverprozess, überwacht und beendet ihn |
| Serverprozess (`core/round_server.gd`, Server mit `--round`) | das normale Spiel als Server; schreibt seinen Stand in eine Datei, endet leer von selbst |
| Spiel (`ui/private_round_panel.gd`) | Fenster „Private Runde“, Code in der Lobby |

1. `POST /v1/rounds`: Der Spieler bestellt eine Runde und bekommt sofort den Code.
2. `POST /v1/server/rounds`: Der Verwalter meldet jede Sekunde alle seine Runden und bekommt die Bestellungen. Er baut nur
   ausgehende Verbindungen auf und braucht selbst keinen offenen Port.
3. `POST /v1/rounds/join`: Mit dem Code gibt es, sobald der Prozess läuft (gut zwei Sekunden), Adresse, Port und ein Einmal-Ticket.
4. Der Serverprozess löst das Ticket beim Dienst ein, mit seiner Kennung (`--round`). Danach läuft alles wie auf dem öffentlichen Server,
   auch Fortschritt und Rekorde.

**Code:** 8 Zeichen aus 24 (keine Vokale, nichts Verwechselbares), rund 110 Milliarden Möglichkeiten, aus dem Zufallsgenerator
des Betriebssystems. `8`, `5`, `2` … werden beim Eingeben als `B`, `S`, `Z` gelesen. Nach 8 falschen Codes je Konto oder 30 je Anschluss
wird die Wartezeit immer länger (bis 15 Minuten). Der Code geht nur per HTTPS an den Dienst, nie über die Spielverbindung.

**Ohne Code kein Zutritt:** Ein Ticket gilt nur für die Runde, für die es ausgestellt ist. Wer einen Port errät, kommt weder ohne Ticket noch
mit dem einer anderen Runde oder des öffentlichen Servers hinein.

**Grenzen:** höchstens `--hoechstens` Runden gleichzeitig, je Konto 2 offene und 12 in der Stunde.

## Einrichten (Josh)

Reihenfolge: erst den Konto-Dienst ausrollen (Migration 015), dann das Spiel-Release, zuletzt den Verwalter.

1. Schlüssel anlegen, wo der Konto-Dienst läuft. Die Adresse hier ist nur ein Name, die Runden haben eigene Ports:
   ```bash
   cd ~/mongo-konten/app/account_service && .venv/bin/mongo-konten server-neu runden halluzinator.de:7801
   ```
2. Auf dem Spielserver Verwalter und Schlüssel ablegen:
   ```bash
   curl -fsSLO https://raw.githubusercontent.com/devjosh8/mongo-party/dev/tools/runden_verwalter.py
   sudo install -D -m 755 runden_verwalter.py /usr/local/lib/mongo-party/runden_verwalter.py
   sudo install -D -m 600 -o mongoparty /dev/null /etc/mongo-party/runden.key
   sudoedit /etc/mongo-party/runden.key        # Schlüssel aus Schritt 1 einfügen
   ```
3. `/etc/systemd/system/mongo-party-runden.service`:
   ```ini
   [Unit]
   Description=Mongo Party: private Runden
   Wants=network-online.target
   After=network-online.target

   [Service]
   ExecStart=/usr/bin/python3 -I /usr/local/lib/mongo-party/runden_verwalter.py \
       --schluessel-datei /etc/mongo-party/runden.key --adresse halluzinator.de \
       --ports 7801-7820 --hoechstens 4
   Restart=always
   RestartSec=3
   TimeoutStopSec=30
   KillMode=mixed
   User=mongoparty
   StateDirectory=mongo-party-runden
   NoNewPrivileges=yes
   PrivateTmp=yes
   ProtectSystem=strict
   ProtectHome=yes

   [Install]
   WantedBy=multi-user.target
   ```
4. Ports öffnen und starten:
   ```bash
   sudo ufw allow 7801:7820/udp
   sudo systemctl daemon-reload && sudo systemctl enable --now mongo-party-runden
   journalctl -u mongo-party-runden -f        # „Verwalter bereit: …“
   ```
5. Prüfen: Im Hauptmenü steht jetzt „Private Runde …“. `mongo-konten runden` zeigt alle laufenden Runden (ohne Codes).

**Abschalten:** `sudo systemctl disable --now mongo-party-runden`. Der Knopf verschwindet, laufende private Runden enden.

**Updates:** `mongo-party-update` bleibt, wie es ist. Der Verwalter nimmt für jede neue Runde das gerade installierte Spiel; laufende Runden behalten
ihre Fassung (er legt sich je Fassung eine Kopie an). Wer schon aktualisiert hat, kommt in eine alte Runde nicht mehr hinein und sieht die
übliche Meldung zur Spielversion.

## Einstellungen des Verwalters

| Schalter | Umgebung | Standard | Bedeutung |
|---|---|---|---|
| `--schluessel-datei` | `MONGO_RUNDEN_SCHLUESSEL` | – | Schlüssel eines offiziellen Servers |
| `--adresse` | `MONGO_RUNDEN_ADRESSE` | – | öffentlicher Name dieses Rechners, ohne Port |
| `--ports` | `MONGO_RUNDEN_PORTS` | `7801-7820` | UDP-Ports; ein belegter wird übersprungen |
| `--hoechstens` | `MONGO_RUNDEN_HOECHSTENS` | 10 | feste Obergrenze gleichzeitiger Runden |
| `--dienst` | `MONGO_RUNDEN_DIENST` | `https://konten.halluzinator.de` | Konto-Dienst |
| `--programm` | `MONGO_RUNDEN_PROGRAMM` | `/opt/mongo-party/MongoParty.x86_64` | das Spiel, oder zum Entwickeln `"godot --path ORDNER"` |
| `--daten` | `MONGO_RUNDEN_DATEN` | `/var/lib/mongo-party-runden` | Logs und Daten, ein Ordner je Port |
| `--warten`, `--leer` | | 180, 60 | Sekunden, bis eine nie betretene bzw. verlassene Runde schließt |
| `--hoechstdauer` | | 12 | Stunden, nach denen eine Runde auf jeden Fall endet |

Mehrere Spielserver gehen auch: je einer mit eigenem Schlüssel und eigenem Verwalter. Der Dienst nimmt den mit den meisten freien Plätzen.

## Wenn etwas schiefgeht

| Fall | Was passiert |
|---|---|
| Serverprozess stürzt ab | Port und Platz sind sofort frei, der Code meldet „beendet“, andere Runden merken nichts. Log: `<Daten>/runde-<Port>/server.log` |
| Prozess startet nicht (45 s) oder hängt (60 s ohne Lebenszeichen) | der Verwalter beendet ihn, der Spieler bekommt eine Meldung |
| Verwalter stirbt, auch mit `kill -9` | Linux beendet alle seine Serverprozesse mit; nach dem Neustart gelten die alten Runden als beendet |
| Konto-Dienst weg | laufende Runden gehen weiter, neue und Beitritte gehen nicht; Ergebnisse werden nachgereicht |
| Runde endet, bevor alle Ergebnisse beim Dienst sind | sie liegen im Ordner des Ports; die nächste Runde nimmt diesen Port zuerst und reicht sie nach |

Die Server schreiben jede Zeile sofort in `server.log`, auch vor einem Absturz: Der Verwalter legt dafür neben seine Kopie des Programms eine
`override.cfg` (`application/run/flush_stdout_on_print`), die Godot beim Start liest. Fürs Spiel der Spieler gilt das nicht, es puffert sein Log weiter.
Eine Ausnahme sind Verwalter, deren `--programm` aus mehreren Wörtern besteht (Entwicklung): Dort gilt, was das Programm selbst tut.

## Wie viele Runden gehen?

Gemessen am 24.12.2026 mit `tools/runden_last.py` (12 Bots, Godot-Editor-Fassung) auf einem geteilten Server mit 16 virtuellen Kernen, auf dem
nebenher andere Arbeit lief. Die Zahlen sind also grob; vor dem Start auf dem echten Rechner wiederholen, wenn dort niemand spielt.

| Serverprozess | Wert |
|---|---|
| CPU, während 12 Spieler spielen (6 Minispiele) | 7 bis 19 % eines Kerns, 95 % der Messungen höchstens 20 % |
| CPU, leer | rund 3 % eines Kerns |
| Speicher | 160 bis 200 MB, davon 90 bis 130 MB nur für diesen Prozess |
| Bildrate | immer 60 je Sekunde, Rechenzeit je Bild bis etwa 8 ms, längstes Bild 35 ms |

Drei Runden nebeneinander kosteten je Runde gleich viel wie eine. Faustregel mit halber Reserve: **zwei bis drei Runden je Kern und 200 MB je
Runde**, bei 4 Kernen und 4 GB also rund 10. Mehr als drei gleichzeitige Runden sind hochgerechnet, nicht gemessen. Für den Anfang reichen 4.

Der Konto-Dienst (`tools/konten_last.py`, ohne HTTPS, 16 gleichzeitige Spieler, dazu 16, die sich zugleich anmelden) auf demselben Server bei Last 14
bis 24, mehrere Läufe. Vorher rechnete er Passwörter unter der Schreibsperre der Datenbank, jetzt außerhalb (`account_service/README.md`, „Passwörter und Last“):

| je Sekunde | vorher | jetzt | vorher, nur 4 Kerne | jetzt, nur 4 Kerne |
|---|---|---|---|---|
| Anmeldungen mit Passwort | 7 bis 10 | 26 bis 28 | 7 bis 8 | 12 |
| neue Konten | 3 bis 6, dazu Serverfehler | 12 bis 14 | 4, dazu Serverfehler | 7 |
| Herzschläge, während sich andere anmelden | 4 bis 7 | 44 bis 177 | 4 bis 5 | 230 |
| Herzschläge allein | 224 bis 273 | 241 bis 260 | 284 bis 307 | 316 |

Die Herzschläge begrenzten danach den Dienst: Jeder Spieler schickt alle 3 Sekunden einen. Am 25.12.2026 bekamen sie einen eigenen, billigen Weg
(`account_service/README.md`, „Herzschläge“). Je drei Läufe abwechselnd auf demselben Server, bei Last 30 bis 37 auf 16 Kernen:

| Herzschläge je Sekunde | vorher | jetzt |
|---|---|---|
| allein, 16 Spieler ohne Pause | 149 bis 193 | 585 bis 648 |
| während sich andere anmelden | 59 bis 127 | 405 bis 475 |

Im echten Takt (`tools/konten_last.py --spieler`) brach der alte Stand bei Last 34 bis 61 schon mit 450 Spielern ein. Der neue hielt 1800 Spieler in allen drei Läufen und 2400 in zweien ohne Stau (95 % der Antworten unter 0,5 s). Nötig sind für
1200 Spieler 400 Herzschläge je Sekunde. Beitritte und Anmeldungen sind nicht schneller geworden.

## Entwickeln und testen

- `tools/private_runde_lauf.sh ORDNER` spielt alles mit echtem Dienst, Verwalter und Clients durch (langer Lauf). Mit
  `SPIEL=/pfad/MongoParty.x86_64` davor laufen Server und Clients mit dem fertig exportierten Spiel.
- `tools/runden_verwalter_test.py`, `tools/private_runde_test.tscn` und `account_service/tests/test_rounds.py` prüfen die Teile einzeln.
- Clients per Kommandozeile: `--create-round` erstellt eine Runde (der Code steht im Log), `--join-round CODE` tritt bei.
- `tools/last_lauf.sh ORDNER` misst Runden und Konto-Dienst. Nie auf dem Rechner, auf dem gerade gespielt wird.

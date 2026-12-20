# Plan: Konten statt Spieler-ID (Umbau)

> **Stand:** Architektur-Skizze, mit Josh abgestimmt (2026-12-20). **Noch nichts umgesetzt.**
> Agents arbeiten die Aufgaben unten in Reihenfolge ab, haken sie ab (`[x]`) und notieren Annahmen.
> Was hier nicht entschieden ist, steht unter „Offene Punkte“: erst nachfragen, dann bauen.

## Ziel in drei Sätzen

Jeder Spieler braucht ein **Konto**: eine zufällige **16-stellige Kontonummer** (wird generiert) und ein
**Passwort**. Konten und der gesamte Fortschritt liegen **zentral in einem Konto-Dienst** auf Joshs
Server (halluzinator.de-Maschine), nicht mehr je Spielserver und nicht mehr auf dem PC. Spielserver
und Hosts prüfen nur noch Tickets beim Dienst; **nur offizielle Server** melden Rundenergebnisse, den
Fortschritt daraus rechnet der Dienst.

## Entscheidungen (fest)

| Thema | Entscheidung |
|---|---|
| Wo leben Konten | Zentraler **Konto-Dienst** (HTTPS-API) auf Joshs Server. Spielserver (VPS, eigene Server, Host-Modus) fragen nur dort nach. |
| Passwort-Transport | Passwort geht **nur per HTTPS** an den Dienst, nie über ENet. Das Spiel bekommt Tokens. |
| Alter Fortschritt | **Alle fangen neu an.** Keine Übernahme aus `spieler.json`, `kosmetik.json` oder UIDs. |
| Angemeldet bleiben | Sitzungs-Token auf dem PC, **90 Tage** (verlängert sich bei Nutzung). Passwort vergessen: **Reset nur durch den Admin**. |
| Ohne Konto spielen | **Niemand**, außer Testbots (`--bot`). Auch der Host-Modus braucht Konto und Internet. |
| Fortschritt | **Zentral im Konto-Dienst** (Kosmetik, Erfolge/Zähler, Battle Pass, Münzen, Getragenes). Server lesen beim Beitreten; offizielle Server melden Rundenergebnisse, der Dienst rechnet. |
| Wer meldet Ergebnisse | **Nur offizielle Server** mit Server-Schlüssel (vom Admin eingetragen). Runden im Host-Modus oder auf fremden Servern zählen **nicht**. |
| Anzeigename | Fest je Konto, frei wählbar, **eindeutig** (ohne Groß/Klein), änderbar **1× pro Woche**. Ersetzt das Namensfeld beim Beitreten. |
| Technik Dienst | **Python FastAPI + SQLite + argon2id**, `systemd --user`, hinter dem vorhandenen System-Caddy (wie das Portal). |
| Spam-Schutz | **Rate-Limit je IP: 3 Konten pro Tag**, Passwort mindestens 8 Zeichen. Dazu Login-Bremse (siehe Sicherheit). |

## Überblick

```
 Spiel-Client (Godot)                Konto-Dienst (FastAPI, SQLite)          Spielserver (Godot, ENet 7777)
 ───────────────────                 ───────────────────────────────          ─────────────────────────────
 1. Registrieren/Login  ──HTTPS──▶   /v1/register, /v1/login
                         ◀──────     Sitzungs-Token (90 Tage)
 2. Hauptmenü: Profil,  ──HTTPS──▶   /v1/me, /v1/me/equipped,
    Garderobe, Pass,                 /v1/shop, /v1/shop/buy, /v1/pass
    Shop (ohne Server!)
 3. Beitreten:          ──HTTPS──▶   /v1/join-ticket
                         ◀──────     Ticket (60 s, einmalig)
    ENet-Verbindung     ──────────────────────────────────────────────────▶  Versionsprüfung,
    + Ticket statt RSA-Unterschrift                                           dann Ticket einlösen:
                                     /v1/tickets/redeem  ◀──HTTPS──────────   (jeder Server/Host)
                                     Konto, Name, Fortschritt ──────────────▶
 4. Nach jeder Runde                 /v1/server/results  ◀──HTTPS──────────   nur offizielle Server
                                     Dienst rechnet EP, Zähler,               melden nur Ergebnisse
                                     Freischaltungen, Münzen                  (Host: nichts melden)
```

**Grundsatz: Der Konto-Dienst ist die einzige Autorität** über Konto, Besitz, Battle Pass, Münzen,
Shop, Getragenes und Rekorde. Er funktioniert **ohne laufenden Spielserver** (Hauptmenü: Garderobe,
Pass ansehen, im Shop kaufen). Spielserver rechnen **nichts** mehr am Fortschritt; offizielle Server
melden nur, *was in der Runde passiert ist*. So gibt es keine Schreibkonflikte zwischen Shop-Käufen im
Menü und Runden auf dem Server.

Die ENet-Verbindung bleibt **unverschlüsselt**. Darüber läuft nur das Ticket: einmal gültig, 60 s,
wertlos nach dem Einlösen. Passwort und Sitzungs-Token gehen nie über ENet.

## Repo-Aufbau (Monorepo)

Alles bleibt in **einem Repo** (`devjosh8/mongo-party`). Das Godot-Projekt bleibt **im Wurzelordner**
(kein Umzug nach `game/`): Sonst brechen offene Branches und Pull Requests von Mitwirkenden, alle
`tools/*.sh`, die Workflows, `export_presets.cfg` und die Pfade in der Doku, ohne dass es etwas bringt.

```
mongo-party/
├── project.godot, core/, ui/, minigames/, lobby/ …   Spiel wie bisher
├── assets/kosmetik/*.json, assets/battle_pass.json    gemeinsame Daten: Spiel UND Dienst lesen sie
├── account_service/                                   Konto-Dienst (Python)
│   ├── .gdignore                                      Godot ignoriert den Ordner (kein Import, kein Export)
│   ├── pyproject.toml, uv.lock
│   ├── src/mongo_konten/  (app, db, auth, tickets, rules/, shop, records, admin)
│   ├── migrations/
│   ├── tests/
│   └── deploy/ (systemd-Units, Caddy-Schnipsel, Sicherungs-Timer als Vorlagen)
├── tools/                                             Spiel-Werkzeuge wie bisher
└── docs/                                              inkl. dieses Plans
```

- `account_service/.gdignore` ist Pflicht, sonst scannt Godot `.venv/` und `__pycache__/` (langsam) und
  nimmt Dateien in den Export mit. `.gitignore` um `account_service/.venv/` ergänzen.
- **Workflows:** `release.yml` und `experimental.yml` bekommen `account_service/**` in `paths-ignore`
  (sonst baut eine reine Dienst-Änderung auf `main` ein Spiel-Release). `pruefung.yml` bekommt einen Job
  `uv run pytest` für `account_service/` (nur wenn sich `account_service/**` oder `assets/**` ändert).
- **Ausrollen:** Der Dienst läuft auf dem Server aus einem eigenen Checkout des **Release-Tags**
  (`~/mongo-konten/app`), nicht aus einem Arbeitsordner. `tools/server_update.sh` aktualisiert Spielserver
  und Dienst zusammen, damit beide dieselben `assets/` kennen.

## Konto-Dienst

### Ort und Betrieb

- Code im Spiel-Repo unter **`account_service/`** (Monorepo, siehe „Repo-Aufbau“). Keine Geheimnisse im Repo.
- Läuft auf Joshs Server als `systemd --user`-Dienst `mongo-konten.service`, lauscht nur auf `127.0.0.1:<port>`.
- Öffentlich über Caddy: **`konten.halluzinator.de`**, automatisches TLS.
  Vorher DNS-A-Eintrag prüfen (`dig +short A konten.halluzinator.de @1.1.1.1`).
- Daten: `~/.local/share/mongo-konten/konten.db` (SQLite, WAL). **Tägliche Sicherung** (`sqlite3 .backup`,
  14 Stände) per `systemd --user`-Timer.
- Das Spiel kennt die Adresse über eine Konstante plus Kommandozeile `--accounts-url URL` (für Tests lokal
  `http://127.0.0.1:<port>`; im Release nur `https://` erlaubt).

### Datenmodell (SQLite)

```
accounts      id INTEGER PK, number TEXT UNIQUE (16 Ziffern), pw_hash TEXT (argon2id),
              display_name TEXT, name_key TEXT UNIQUE (kleingeschrieben, für Eindeutigkeit),
              name_changed_at, created_at, last_login_at, status ('active'|'banned'),
              must_change_pw INTEGER (nach Admin-Reset)
sessions      id PK, account_id FK, token_hash TEXT UNIQUE (SHA-256), created_at, expires_at,
              last_used_at, device TEXT (kurzer Hinweis, z. B. "Windows")
join_tickets  ticket_hash PK, account_id FK, expires_at, used_at, redeemed_by TEXT
servers       id PK, name TEXT, key_hash TEXT UNIQUE, official INTEGER, created_at, last_seen_at
progress      account_id PK FK, data TEXT (JSON, Aufbau wie heute CosmeticStats inkl. "pass"), updated_at
results       id PK, server_id FK, round_key TEXT, account_id FK, payload TEXT, applied_at
              UNIQUE(server_id, round_key, account_id)   (jede Runde zählt genau einmal)
coin_ledger   id PK, account_id FK, delta INTEGER, reason ('pass'|'shop'|'admin'|'refund'), ref, at
purchases     id PK, account_id FK, item TEXT, price INTEGER, currency ('coins'|später 'eur'), at, refunded_at
records       board TEXT, account_id FK, value, meta TEXT, at   (Aufbau wie core/highscores.gd)
register_log  ip TEXT, created_at                 (Rate-Limit Registrierung)
login_fail    key TEXT (Konto bzw. IP), count, window_start   (Login-Bremse)
audit         id, at, actor ('admin'|server-id|account-id), action, detail
```

- **Kontonummer:** 16 Ziffern aus `secrets` (CSPRNG), erste Ziffer 1–9, bei Kollision neu würfeln.
  Anzeige in Vierergruppen (`4821 0937 5512 6604`), Eingabe mit oder ohne Leerzeichen.
  Sie ist **kein Geheimnis** (wie ein Benutzername). Andere Spieler sehen sie nie, nur den Anzeigenamen.
- **Passwort:** argon2id (`argon2-cffi`, Standardparameter), 8–128 Zeichen, nie geloggt.
- **Tokens:** 32 Byte Zufall, base64url. In der DB nur der SHA-256-Hash.

### API (v1, JSON)

Client (mit `Authorization: Bearer <Sitzungs-Token>`, außer Register/Login):

| Methode | Pfad | Zweck |
|---|---|---|
| POST | `/v1/register` | `{password, display_name}` → `{account_number, session_token, expires_at}` |
| POST | `/v1/login` | `{account_number, password}` → `{session_token, expires_at, must_change_pw}` |
| POST | `/v1/logout` | aktuelle Sitzung beenden |
| POST | `/v1/password` | `{old, new}`; beendet alle anderen Sitzungen |
| GET | `/v1/me` | Kontonummer, Name, Fortschritt (`progress.data`) fürs Hauptmenü |
| PUT | `/v1/me/name` | Anzeigenamen ändern (eindeutig, 1× pro 7 Tage) |
| PUT | `/v1/me/equipped` | Getragenes ändern; der Dienst nimmt nur Kennungen aus `unlocked` bzw. Startstücke |
| GET | `/v1/pass` | Stufe, EP, Münzen, Belohnungen je Stufe (fürs Battle-Pass-Fenster) |
| GET | `/v1/shop` | Angebot: Stücke mit `source: shop` und Preis, „schon im Besitz“ markiert |
| POST | `/v1/shop/buy` | `{item, price}` → neuer Münzstand; Preis muss zum Angebot passen (gegen veraltete Anzeige) |
| GET | `/v1/records` | Rekorde (öffentlich lesbar) |
| POST | `/v1/join-ticket` | `{server: "host:port"}` → `{ticket, expires_in: 60}`; abgelehnt, wenn eine andere Sitzung anwesend ist |
| POST | `/v1/presence` | Herzschlag des Clients alle 30 s, solange er mit einem Server verbunden ist; `{server}` oder `null` beim Trennen |

Spielserver:

| Methode | Pfad | Wer | Zweck |
|---|---|---|---|
| POST | `/v1/tickets/redeem` | jeder Server/Host | `{ticket, server}` → `{account_number, display_name, equipped, unlocked, official_server}`; Ticket danach verbraucht |
| POST | `/v1/server/results` | nur `X-Server-Key` eines offiziellen Servers | Rundenergebnis (siehe unten) → je Spieler `fresh` (neu Freigeschaltetes, neue Pass-Stufen) |
| POST | `/v1/server/events` | nur offizielle Server | Einzelzähler während der Runde, z. B. `tung_hits` |
| POST | `/v1/server/records` | nur offizielle Server | Rekord-Meldungen (`report_record` / `report_board`) |
| GET | `/v1/server/worn/{account_number}` | jeder Server/Host | aktuelles Getragenes (wenn jemand im Menü umzieht, während er verbunden ist) |

**Rundenergebnis** (`/v1/server/results`):
`{round_key, minigame, team_round, seconds, match_end, players: [{account_number, place, points, won, last}]}`.
`round_key` ist eindeutig je Runde (Server-Startzeit + Rundennummer). Der Dienst wendet es genau einmal an
(Tabelle `results`); ein erneutes Senden nach Netzfehler schadet also nicht.

Allgemein: `/v1/health`; Fehler als `{error: "<code>", message: "<deutscher Text fürs Spiel>"}`;
Größenlimit der Fortschritts-JSON (z. B. 64 KB); strikte Schema-Prüfung mit Pydantic.

**Wer rechnet Freischaltungen?** Der **Dienst**. Die Regeln aus `core/cosmetics/cosmetic_stats.gd`
(~220 Zeilen) und `core/battle_pass/battle_pass.gd` (~180 Zeilen) werden nach Python portiert
(`account_service/rules/`). Danach rechnet GDScript nichts mehr am Fortschritt, der Client zeigt nur an.
Damit Python und Spiel dieselben Daten kennen:
- Der Dienst liest **dieselben Dateien** aus dem Repo: `assets/kosmetik/*.json` (Bedingungen, Quelle,
  Preis) und eine neue `assets/battle_pass.json` (Stufen, EP-Werte, Belohnungen; heute Konstanten in
  `battle_pass.gd`, werden dorthin verschoben, GDScript liest sie für die Anzeige).
- Der Dienst wird **mit jedem Release** aus demselben Commit aktualisiert (`tools/server_update.sh` um
  den Dienst erweitern). Kennt er eine Kennung nicht, ignoriert er sie statt zu fehlen.
- Gleiche Testfälle für beide Seiten: `account_service/tests/test_rules.py` übernimmt die Fälle aus
  `tools/kosmetik_test.gd` und `tools/battle_pass_test.gd`.

### Shop

- Angebot = alle Stücke mit `"source": "shop"`. Neues Feld **`price`** (Mongo-Münzen) in der Kosmetik-JSON,
  Pflicht für `shop`; `kosmetik_pruefen.py` prüft es. Richtwerte nach `rarity` (Vorschlag: gewöhnlich 150,
  selten 300, episch 600, legendär 1200).
- Kauf: Münzen abziehen (`coin_ledger`), Stück nach `unlocked`, in **einer** SQLite-Transaktion. Doppelter
  Kauf wird abgelehnt.
- Das bisherige Ersatz-`unlock` von Shop-Stücken (z. B. „15 Runden“) fällt dann weg: Shop-Stücke gibt es
  nur noch im Shop.
- Shop-Fenster im Hauptmenü (`ui/shop_panel.gd`), Aufbau wie die Garderobe (Karten mit Preis, Anprobe).
- Später Echtgeld (`docs/monetizing-plan.md`): Münzpakete oder Stücke über einen Zahlungsanbieter,
  Webhook an denselben Dienst, schreibt in `coin_ledger` / `purchases`.

### Sicherheit

- Registrierung: höchstens **3 Konten pro IP und Tag** (Caddy reicht die echte IP per `X-Forwarded-For`
  durch; der Dienst vertraut dem Header nur von `127.0.0.1`).
- Login-Bremse: nach 5 Fehlversuchen je Kontonummer und je IP wachsende Wartezeit (bis 15 min),
  Antwort immer gleich („Kontonummer oder Passwort falsch“).
- Tickets: einmalig, 60 s, an die Zieladresse gebunden (`server`). Ein Ticket verrät nur Name und
  Fortschritt, keine Zugangsdaten.
- Server-Schlüssel: 32 Byte, nur der Hash in der DB; liegt auf dem offiziellen Server in einer Datei
  (`--server-key-file PFAD`, Rechte 600), nie im Repo, nie im Log.
- Caddy-Access-Logs: keine Tokens im Pfad (alles im Header oder Body).
- Gesperrte Konten (`banned`): Login und Ticket schlagen fehl, laufende Sitzungen werden beendet.

### Admin-Werkzeug

`account_service/admin.py` (CLI, auf dem Server, direkt auf der DB), ersetzt `tools/server_spieler.sh`:

```
mongo-konten liste [SUCHE]                    # Nummer, Name, letzter Login
mongo-konten passwort-reset NUMMER            # neues Zufallspasswort ausgeben, must_change_pw=1, Sitzungen weg
mongo-konten sperren|entsperren NUMMER
mongo-konten freischalten NUMMER KENNUNG...   # Kosmetik von Hand
mongo-konten name NUMMER NEUER_NAME           # Name erzwingen (ohne Wochensperre)
mongo-konten server-neu NAME                  # offiziellen Server anlegen, Schlüssel einmal ausgeben
mongo-konten server-entfernen NAME
```

Passwort-Reset-Ablauf: Spieler meldet sich bei Josh (Discord) mit Anzeigename → Admin sucht das Konto,
setzt zurück, schickt das Einmal-Passwort → Spieler muss beim nächsten Login ein neues wählen.

## Spiel (Godot)

### Neuer Autoload `Account` (`core/account/account_client.gd`)

- Hält Sitzungs-Token, Kontonummer, Anzeigenamen, zuletzt geladenen Fortschritt.
- Speichert in `user://konto.json` (Kontonummer, Token, Ablauf), Rechte wie heute beim Schlüssel (nur
  der eigene Benutzer). Abmelden löscht die Datei.
- `HTTPRequest` mit TLS; Fehler werden zu kurzen deutschen Meldungen.
- Signale: `logged_in`, `logged_out`, `progress_changed`.

### Ablauf und Oberfläche

1. **Start:** gültiges Token → direkt ins Hauptmenü (im Hintergrund `/v1/me`). Sonst **Anmeldefenster**
   (`ui/account_panel.gd`) mit zwei Reitern:
   - *Anmelden:* Kontonummer, Passwort, „Angemeldet bleiben“ ist immer an (90 Tage).
   - *Registrieren:* Anzeigename, Passwort ×2. Danach großes Fenster mit der **Kontonummer**, Knopf
     „Kopieren“ und Hinweis „Notieren! Ohne Nummer kommst du nicht mehr in dein Konto.“ Erst nach
     Bestätigung weiter.
   - Nach Admin-Reset (`must_change_pw`): Pflichtfenster „Neues Passwort“.
2. **Hauptmenü:** Anzeigename statt Namensfeld; Kontonummer und „Abmelden“ im Einstellungs- oder
   Kosmetikfenster; Name ändern dort.
3. **Garderobe/Battle Pass im Menü:** lesen aus `/v1/me`, Anziehen über `/v1/me/equipped`. Kein lokaler
   Spiegel mehr außer einem Cache für schnellen Start (`user://kosmetik_server.json` wird ersetzt).
4. **Beitreten:** vorher `/v1/join-ticket` holen, dann wie heute verbinden. Nach der Versionsprüfung
   schickt der Client das **Ticket** statt Name + Unterschrift (`_rpc_register(ticket)`).
   Ist der Konto-Dienst nicht erreichbar: Meldung „Anmeldedienst nicht erreichbar“, kein Beitreten.

### Spielserver (`core/network_manager.gd`, `core/player_profiles.gd`)

- `_rpc_challenge`/RSA-Anmeldung entfällt. Server löst das Ticket über `/v1/tickets/redeem` ein
  (asynchron; bis dahin ist der Spieler „wird angemeldet“). Fehlschlag → Verbindung mit Grund trennen.
- `get_uid(peer_id)` wird zu `get_account(peer_id)` (Kontonummer). Im Spiel gilt weiter `peer_id`.
- Der Anzeigename kommt **vom Dienst**, nicht vom Client.
- **Eine Verbindung je Konto:** ein zweiter Beitritt wird abgelehnt (siehe „Weitere Entscheidungen“).
- `PlayerStore` (`spieler.json`) und das Zählen in `PlayerProfiles` werden ersetzt durch
  `AccountReporter` (`core/account/account_reporter.gd`):
  - beim Beitreten Getragenes/Freigeschaltetes aus dem Ticket übernehmen (nur zum Anzeigen und Prüfen),
  - nach jeder gewerteten Runde das **Rundenergebnis** an `/v1/server/results` schicken (nur wenn offizieller
    Server, also `--server-key-file` gesetzt und vom Dienst bestätigt); die Antwort `fresh` an die Spieler
    weitergeben (Meldung „Neu freigeschaltet“ wie heute),
  - Sendefehler (Dienst weg): in einer Warteschlange halten (auch auf Platte, `user://ausstehend.json`) und
    erneut senden; `round_key` verhindert Doppelzählung; nie das Spiel blockieren.
- Zieht ein Spieler im Hauptmenü um, während er verbunden ist: Client sagt dem Server „neu laden“, Server holt
  `/v1/server/worn/…` und verteilt es an alle.
- **Host-Modus und nicht offizielle Server:** lesen Fortschritt (Getragenes wird angezeigt), zählen nichts.
  Hinweis in der Lobby: „Inoffizieller Server: Runden zählen nicht für Fortschritt.“
- **Rekorde** (`core/highscores.gd`): zentral über den Dienst (siehe „Weitere Entscheidungen“).

### Testbots und Tests

- `--bot` bleibt ohne Konto (Gast, trägt nur Startstücke, wird nicht gespeichert). Nur der Server
  erlaubt Gäste, und nur, wenn er mit `--allow-bots` (Testläufe) gestartet ist.
- Für Netztests: `--accounts-url http://127.0.0.1:PORT` und ein Testmodus des Dienstes
  (`MONGO_KONTEN_TEST=1`: frische Temp-DB, Rate-Limits aus). `tools/test_run.sh` startet ihn mit.
- `--with-uid` wird zu `--test-account` (legt im Testdienst ein Konto an).
- Dienst: `pytest` in `account_service/tests/` (Register, Login, Bremse, Tickets, Regeln, Einmal-Anwendung, Shop, Rechte).

## Was wegfällt

`core/player_identity.gd`, `spieler_schluessel.pem`, Challenge/Unterschrift in `network_manager.gd`,
`core/player_store.gd` (`spieler.json`, Aliase, Übernahme-Fenster), Zähl-Logik in `CosmeticStats`/`BattlePass`
(bleibt nur als Anzeige-Hilfe), `rekorde.json`, `_rpc_import`/`send_import`,
`user://kosmetik.json`-Übernahme, `tools/server_spieler.sh`, `core/player_admin.gd`,
`tools/spieler_test.tscn` und `tools/spieler_lauf.sh` (durch neue Tests ersetzt).
Doku: Abschnitt „Spieler-ID und Fortschritt auf dem Server“ in `docs/kosmetik.md` neu schreiben,
Spickzettel in `AGENTS.md` anpassen, `docs/entwicklung.md` (neue Kommandozeilen).

## Release

**Major-Version (3.0.0):** Bruch, alle fangen neu an, alte Clients können nicht mehr beitreten.
Vorher auf `dev` `config/version="3.0.0-dev"`. Der Konto-Dienst muss **vor** dem Release laufen
und der offizielle Server seinen Schlüssel haben. Patchnotes ohne Minispiel-Namen, mit Hinweis
„Ab jetzt braucht jeder ein Konto. Bisheriger Fortschritt wird zurückgesetzt.“

## Aufgaben (Reihenfolge)

- [ ] 0. Repo vorbereiten: `account_service/` mit `.gdignore`, `.gitignore`, `paths-ignore` in den
      Release-Workflows, pytest-Job in `pruefung.yml`, `tools/konten_dev.sh`.
- [ ] 1. `account_service/`: Gerüst (FastAPI, SQLite-Schema mit Migrationen, Konfiguration per Umgebung),
      Register/Login/Logout/Passwort/`me`/Name, argon2id, Rate-Limit, Login-Bremse, pytest.
- [ ] 2. Tickets (`join-ticket`, `redeem`), Server-Schlüssel, Anwesenheit, pytest.
- [ ] 2b. Regeln nach Python: `assets/battle_pass.json` herauslösen, `rules/` (Zähler, Bedingungen, EP,
      Stufen, Münzen), `/v1/server/results` + `events` mit Einmal-Anwendung, `/v1/me`, `/v1/pass`, pytest mit
      den Fällen aus `kosmetik_test.gd`/`battle_pass_test.gd`.
- [ ] 2c. Shop: `price` in Kosmetik-JSON + `kosmetik_pruefen.py`, `/v1/shop`, `/v1/shop/buy`, Münz-Buchungen, pytest.
- [ ] 3. Admin-CLI (`mongo-konten …`), pytest für Reset/Sperren/Server anlegen.
- [ ] 4. Betrieb: `systemd --user`-Dienst, Caddy-Eintrag `konten.halluzinator.de`, DNS prüfen,
      Sicherungs-Timer. Erst nach OK von Josh (Caddy/DNS sind Systemänderungen).
- [ ] 5. Godot: Autoload `Account` (HTTP, Token-Datei, `--accounts-url`), Anmelde-/Registrier-Fenster,
      Kontonummer-Anzeige, Passwortwechsel-Pflicht. Screenshots aller Fenster.
- [ ] 6. Godot: Beitreten mit Ticket; Server löst ein; Anzeigename vom Dienst; eine Verbindung je Konto.
- [ ] 7. Godot: `AccountReporter` statt `PlayerStore`/Zählen; Melden nur als offizieller Server; Warteschlange
      bei Ausfall; Hinweis „inoffizieller Server“; Garderobe und Battle Pass im Menü über die API.
- [ ] 7a. Godot: Shop-Fenster im Hauptmenü (Karten, Preis, Anprobe, Kaufen, Münzstand). Screenshots.
- [ ] 7b. Rekorde zentral (API + `core/highscores.gd` umstellen), Anwesenheit/Herzschlag, Konto löschen im Spiel.
- [ ] 8. Testbots/Testmodus (`--allow-bots`, `--test-account`, Testdienst in `tools/test_run.sh`).
- [ ] 9. Altes System entfernen (Liste „Was wegfällt“), Doku anpassen.
- [ ] 10. Version 3.0.0-dev, Patchnotes, Release nur auf ausdrücklichen Wunsch von Josh.

## Weitere Entscheidungen (2026-12-20)

| Thema | Entscheidung |
|---|---|
| Rekorde | **Zentral im Konto-Dienst**, nur offizielle Server melden (Aufgabe 7b). |
| Adresse | **`konten.halluzinator.de`** |
| Zweites Fenster | Ein zweiter Beitritt mit demselben Konto (auf irgendeinem Server) wird **abgelehnt**: „Dieses Konto spielt schon.“ Die erste Verbindung bleibt. |
| Anzeigename | **3–32 Zeichen, alles erlaubt, keine Sperrliste.** Technisch nur: Leerzeichen am Rand abschneiden, Steuerzeichen/Zeilenumbrüche entfernen (sonst kaputte Anzeige), eindeutig ohne Groß/Klein. |
| Konto löschen | **Selbst im Spiel** (Einstellungen → „Konto löschen“, Passwort erneut eingeben, Bestätigung). Endgültig. **Zurücksetzen** (Fortschritt oder Passwort) **nur der Admin**. |
| Offizieller Server | **Dieser Server** (Joshs VPS, auf dem auch der Konto-Dienst läuft). Der Spielserver spricht den Dienst über `http://127.0.0.1:<port>` an. |

### Ergänzungen dazu

- **Rekorde-API:** `POST /v1/server/records` (nur offizielle Server; Liste/Bestwert wie in
  `core/highscores.gd`), `GET /v1/records` (öffentlich lesbar). Einträge hängen an der Kontonummer, angezeigt
  wird der aktuelle Anzeigename. `core/highscores.gd` liest/schreibt dann über den Dienst, `rekorde.json` fällt weg.
- **Eine Verbindung je Konto:** Anwesenheit per **Client-Herzschlag** (siehe Bedenken Nr. 4): je Konto
  Sitzung, Server, letzter Herzschlag. Ohne Herzschlag verfällt sie nach 90 s (Absturz).
- **Konto löschen:** `DELETE /v1/me` mit `{password}`. Löscht Konto, Sitzungen, Fortschritt; Rekorde bleiben
  als „gelöschter Spieler“ stehen (Annahme). Kontonummer wird nie neu vergeben, der Name ist sofort wieder frei.
- **Admin zurücksetzen:** `mongo-konten fortschritt-reset NUMMER` zusätzlich zu `passwort-reset`.

## Bedenken und Gegenmaßnahmen

Bei der Durchsicht gefunden. „Fest“ = direkt so umsetzen; „Josh fragen“ = Entscheidung nötig.

1. **Ausfall = niemand spielt.** Ohne Dienst kein Login, kein Beitreten, auch kein Host-Modus. Dienst und
   offizieller Server laufen auf derselben Maschine: fällt sie aus, ist alles weg. *Fest:* Health-Check im
   Portal-Monitoring, Neustart per systemd (`Restart=always`), Dienst klein und ohne fremde Abhängigkeiten
   zur Laufzeit. Sitzungen bleiben gültig, ein kurzer Ausfall wirft niemanden aus laufenden Runden.
2. **Sicherung auf derselben Platte ist keine Sicherung.** *Fest:* tägliche Sicherung zusätzlich **weg von
   der Maschine** kopieren (Ziel klären, *Josh fragen*: Heimserver, Cloud-Speicher …).
3. **Ticket-Weiterleitung durch einen bösen Host.** Ein fremder Host bekommt das Ticket eines Spielers und
   könnte es beim offiziellen Server einlösen. *Fest:* Das Ticket ist an die Adresse gebunden, die der
   Spieler eingetippt hat; der offizielle Server kennt seine Namen (`--public-address`, z. B.
   `halluzinator.de:7777`) und lehnt Tickets für andere Adressen ab. Inoffizielle Server dürfen
   ohnehin nichts schreiben.
4. **Anwesenheit per Server-Herzschlag ist angreifbar.** Ein böser Host könnte für ein Konto weiter
   „ist bei mir“ melden und es so überall aussperren. *Fest:* Anwesenheit kommt vom **Client** (Herzschlag
   mit Sitzungs-Token alle 30 s, solange er verbunden ist), nicht vom Server. `join-ticket` lehnt ab, wenn
   eine **andere Sitzung** frisch anwesend ist. Gleiche Sitzung (Neuverbinden nach Abbruch) ist erlaubt.
   `/v1/server/presence` entfällt.
5. **Login-Bremse als Aussperr-Werkzeug.** Wer eine Kontonummer kennt, könnte durch Fehlversuche den
   Besitzer aussperren. *Fest:* Bremse je **IP + Konto** (nicht je Konto allein) und global je IP; nie
   ganz sperren, nur verlangsamen.
6. **3 Konten pro IP und Tag vs. LAN-Party.** Fünf Freunde an einem Router teilen eine IP; der vierte kann
   sich nicht registrieren. *Josh fragen:* Grenze höher (Vorschlag 10/Tag) oder Admin-Befehl
   `mongo-konten registrierung-frei IP` für einen Tag.
7. **Passwort-Reset über Discord ist Social Engineering.** Jeder kann behaupten, „Max“ zu sein.
   *Josh fragen:* reicht Vertrauen unter Freunden, oder Nachweis (z. B. Kontonummer nennen und zuletzt
   getragene Kosmetik)?
8. **Regeln doppelt (Python + Anzeige in GDScript).** GDScript behält nur Anzeige-Texte und -Rechnung
   (z. B. „noch 3 Runden“), Zählen nur im Dienst. Neue Bedingungsarten (`unlock.type`) müssen ab dann
   **im Dienst** dazukommen; `docs/kosmetik.md` sagt das. Unbekannte `type` meldet `kosmetik_pruefen.py`.
9. **Rekorde werden asynchron.** `core/highscores.gd` liefert heute sofort Ergebnis (`submit`,
   `get_record` für Anzeigen im Spiel). *Fest:* Server lädt beim Start alle Rekorde in einen Cache,
   `submit` rechnet lokal gegen den Cache (sofortige Anzeige „Neuer Rekord!“) und meldet asynchron; der
   Dienst entscheidet endgültig. Inoffizielle Server zeigen Rekorde nur an.
10. **Entwickeln und Testen brauchen den Dienst.** Jeder Start des Spiels braucht Login. *Fest:*
    `tools/konten_dev.sh` startet den Dienst lokal im Testmodus mit festem Testkonto; `--accounts-url` und
    `--test-account` in allen `tools/*_lauf.sh`. Experimentelle Builds (`experimental.yml`) sprechen mit dem
    echten Dienst, dürfen aber nur lesen, wenn ihr Server nicht offiziell ist.
11. **Gleiche Daten, verschiedene Stände.** Kennt der Dienst ein neues Stück noch nicht (Spiel schon
    aktualisiert, Dienst nicht), ignoriert er es; deshalb Dienst **zuerst** ausrollen, dann Spiel-Release.
    In `docs/release.md` als Schritt aufnehmen.
12. **Datenschutz (wenn Fremde mitspielen).** Gespeichert werden IPs (Rate-Limit) und Login-Zeiten.
    *Fest:* `register_log`/`login_fail` nach 7 Tagen löschen, keine IPs in `audit`. Datenschutzhinweis im
    Anmeldefenster spätestens bei Echtgeld (`docs/monetizing-plan.md`).
13. **Kontonummer vergessen.** Ohne Nummer kein Login; Admin findet das Konto über den Anzeigenamen.
    Im Spiel bleibt die Nummer nach dem Login immer sichtbar (Einstellungen), plus „Kopieren“.

## Aufwand (Schätzung)

| Teil | Umfang |
|---|---|
| Dienst: Konten, Sitzungen, Tickets, Anwesenheit, Admin-CLI | ~900 Zeilen Python + ~500 Tests |
| Dienst: Regeln portiert, Ergebnisse, Pass, Rekorde | ~700 Zeilen + ~400 Tests |
| Dienst: Shop + Münzbuch | ~250 Zeilen + Tests |
| Betrieb: systemd, Caddy, DNS, Sicherung, Update-Skript | klein, braucht Joshs OK |
| Godot: Konto-Autoload, Anmelde-/Registrier-/Kontofenster | ~700 Zeilen |
| Godot: Ticket-Join, Reporter, Garderobe/Pass über API, Rekorde | ~800 Zeilen geändert, ~1000 entfernt |
| Godot: Shop-Fenster | ~400 Zeilen |
| Testinfrastruktur (Testdienst in Botläufen) und Doku | mittel |

Insgesamt grob **4.000–5.000 Zeilen** neu oder geändert. Als Agent-Arbeit etwa **8–10 Arbeitsblöcke**
(je ein Aufgabenpunkt mit Screenshots), für einen Menschen eher **2–4 Wochen**. Größte Risiken: Regeln
in Python und GDScript auseinanderlaufen lassen (deshalb gemeinsame Daten-JSONs und gleiche Testfälle),
asynchrone HTTP-Aufrufe im Server-Ablauf, Botläufe brauchen künftig den Testdienst.

## Offene Punkte

- Bedenken Nr. 2 (Ziel der Sicherung), Nr. 6 (Registrier-Grenze), Nr. 7 (Nachweis beim Reset).
- Shop-Preise (Vorschlag oben) und ob der Shop **alle** Shop-Stücke zeigt oder ein wechselndes Angebot.

Kleinere Annahmen stehen im Text (Rekorde gelöschter Konten, 90-s-Herzschlag, Namenstechnik).

# Konzept: Login mit Benutzername + Passwort, Kontonummer wird Wiederherstellungscode

Stand 2026-12-21 (Aris-Auftrag #2642). **Entschieden (Niklas, 21.12.): alle Empfehlungen 1a–5a.**
Umsetzung: Aris-Auftrag #2644 (Stand der Umsetzung in Abschnitt 12). Grundlage ist das Kontosystem
von 3.0 (`docs/plan-konten.md`, `account_service/`, `core/account/`, `ui/account_panel.gd`,
`ui/account_settings_panel.gd`). Offene Entscheidungen stehen am Ende.

Wunsch (Niklas): Die Kontonummer muss man sich heute merken, das stört. Künftig meldet man sich mit
**Benutzername + Passwort** an. Beim Anlegen entsteht ein **Wiederherstellungscode**, den man speichern kann,
aber nicht muss (wer ihn nicht speichert und das Passwort vergisst, ist selbst schuld). Bei bestehenden Konten
wird die **bisherige Kontonummer zum Wiederherstellungscode**.

## 1. Ist-Stand (3.0)

| Teil | Heute |
|---|---|
| Anmelden | `POST /v1/login {account_number, password}`. Nummer = 16 Ziffern (CSPRNG, erste 1–9), Eingabe mit Leerzeichen/Bindestrichen erlaubt (`security.normalize_number`). |
| Registrieren | `POST /v1/register {display_name, password}` → Konto + Sitzung, danach Pflichtseite „Notiere dir die Nummer“ (`Page.NUMBER`). |
| Passwort | argon2id (`argon2-cffi`, Standardparameter), 8–128 Zeichen. Unbekannte Nummer prüft gegen einen Dummy-Hash (gleiche Antwortzeit). |
| Passwort vergessen | Nur der Admin: `mongo-konten passwort-reset NUMMER` → Einmalpasswort, `must_change_pw = 1`. |
| Anzeigename | 3–16 Zeichen, alles erlaubt außer Steuerzeichen, **schon heute eindeutig** (`name_key` = NFKC + casefold, `UNIQUE`), 1× pro Woche änderbar, beim Löschen sofort frei. |
| Login-Bremse | `limits.py`: je IP+Konto ab 5, je IP ab 30 Fehlversuchen wachsende Wartezeit (2 s … 15 min), nie Sperre, Zähler verfällt nach 24 h. Register: 10 je IP und Tag. Testmodus: aus. |
| Sitzung | Token (SHA-256 in `sessions`), 90 Tage, verlängert sich bei Nutzung. Liegt mit Nummer und Name in `user://konto.json`. |
| Datenbank | SQLite, Migrationen `account_service/migrations/NNN_*.sql`, `PRAGMA user_version`; letzte ist `007`. `accounts.number TEXT NOT NULL UNIQUE`, im Klartext. |

**Wichtig für dieses Konzept: Die Kontonummer ist heute bewusst kein Geheimnis** („wie ein Benutzername“,
`docs/plan-konten.md`). Sie ist an vielen Stellen sichtbar:

1. `POST /v1/tickets/redeem` liefert sie **jedem Host**, auch inoffiziellen (Host-Modus bei Freunden). Der
   Server führt Spieler darunter (`NetworkManager._accounts`, `get_account()`).
2. Offizielle Server schicken sie in `/v1/server/results`, `/v1/server/events`, `/v1/server/records`
   (`progress._accounts`, `records._holder`).
3. `GET /v1/server/worn/{number}` und die Admin-API (`/admin/v1/accounts/{number}/…`) tragen sie **im
   URL-Pfad**, damit steht sie im Caddy-Zugriffslog (der filtert nur Query-String und Header).
4. Lokal: `user://konto.json` und der Dateiname des Kosmetik-Caches `user://kosmetik_konto_<nummer>.json`.
5. Einstellungen → Konto zeigt sie dauerhaft mit „Kopieren“, die tägliche Sicherung enthält sie im Klartext.

Ein Wiederherstellungscode erlaubt dagegen, **ohne Passwort** ein neues Passwort zu setzen. Er muss also
geheim sein. Daraus folgt der größte Umbau dieses Konzepts: **Die Kontonummer darf nicht länger die
Kennung sein, unter der Server und Dienst Spieler führen.** Dafür kommt eine neue öffentliche Spieler-ID.

## 2. Zielbild

- **Anmelden:** Benutzername + Passwort. Passwortmanager speichern den Benutzernamen ganz normal
  (Auto-Type `{USERNAME}{TAB}{PASSWORD}{ENTER}` bleibt, Fokus startet im Benutzernamen).
- **Registrieren:** Benutzername, Anzeigename (vorausgefüllt mit dem Benutzernamen, änderbar), Passwort ×2.
  Danach **einmal** die Seite „Dein Wiederherstellungscode“: Code groß, „Kopieren“, „Als Datei speichern“,
  Hinweis „Ohne Code und Passwort kommst du nicht mehr in dein Konto“, Knopf **„Weiter“ sofort aktiv**
  (kein Pflicht-Häkchen mehr, Speichern ist freiwillig).
- **Passwort vergessen:** im Anmeldefenster Link „Passwort vergessen?“ → Benutzername + Code + neues
  Passwort ×2 → angemeldet, alle anderen Sitzungen beendet, neuer Code wird einmal angezeigt (Abschnitt 5).
- **Einstellungen → Konto:** Benutzername (nur lesen), Anzeigename ändern, Passwort ändern,
  „Neuen Wiederherstellungscode erzeugen“ (Passwort nötig, alter Code wird sofort ungültig), Stand
  „Code erzeugt am …“. Der Code selbst lässt sich **nicht** erneut anzeigen (er liegt nur als Hash vor).
- **Öffentliche Spieler-ID** (`player_id`, zufällig, 16 Hex-Zeichen): Kennung für Server, Ergebnisse,
  Rekorde, `worn`, Admin-URLs und lokale Cache-Dateien. Sie ist kein Geheimnis und erlaubt nichts.
- Admin-Reset über `mongo-konten passwort-reset` bleibt als Notweg (jetzt über Benutzername oder Spieler-ID).

## 3. Regeln für Benutzernamen

| Regel | Vorschlag | Begründung |
|---|---|---|
| Länge | **3–20 Zeichen** | Etwas länger als der Anzeigename (16), weil `_` und Ziffern oft angehängt werden. |
| Zeichen | **`a–z A–Z 0–9 _ . -`**, beginnt mit Buchstabe oder Ziffer, keine zwei Satzzeichen hintereinander | Tippbar auf jeder Tastatur, keine Verwechslung (Homoglyphen, Leerzeichen, Emoji). Umlaute bewusst nicht: Passwortmanager und Auto-Type unter Windows/Linux sind damit unzuverlässig. |
| Groß/Klein | **gespeichert wie eingegeben, verglichen ohne Groß/Klein** (`username_key = lower()`; reines ASCII, daher kein NFKC nötig) | `Max` und `max` sind derselbe Benutzer; Login klappt mit jeder Schreibweise. |
| Eindeutigkeit | `username_key UNIQUE` | Wie beim Anzeigenamen. |
| Reservierte Namen | Liste in `security.py`: `admin`, `administrator`, `root`, `system`, `server`, `support`, `mod`, `moderator`, `mongo`, `mongoparty`, `mongo-party`, `konto`, `konten`, `gast`, `guest`, `bot`, `test`, `null`, `none`, `gelöscht`-Varianten (`geloescht`, `deleted`) | Verhindert Verwechslung mit Systemmeldungen und Admins. Der Admin kann trotzdem vergeben (`mongo-konten benutzername NR NAME`). |
| Änderbar? | **Nicht selbst**, nur der Admin | Ein fester Login-Name ist das, was man sich merkt; Passwortmanager-Einträge brechen nicht. |
| Löschen | Beim Löschen des Kontos wird der Benutzername **nicht** sofort frei, sondern erst nach 30 Tagen (`username_key` bleibt, Konto `deleted`) | Sonst könnte jemand direkt den Login-Namen eines gerade Gelöschten übernehmen und von Freunden für ihn gehalten werden. (Der Anzeigename wird wie heute sofort frei.) |
| Verhältnis zum Anzeigenamen | **Getrennt.** Benutzername ist privat (sieht nur man selbst und der Admin), Anzeigename sehen alle und bleibt frei wählbar (Regeln wie heute). Beim Registrieren ist der Anzeigename mit dem Benutzernamen vorbelegt. | Andere Spieler erfahren den Login-Namen nicht (halbes Geheimnis mehr); wer den Anzeigenamen ändert, muss sich keinen neuen Login merken. |

Alternative „ein Name für beides“ steht als Entscheidungsfrage 1 am Ende.

## 4. Migration bestehender Konten

### 4.1 Grundsatz

- Für jedes Konto wird beim Einspielen der Migration **`recovery_hash = argon2id(kontonummer)`** gesetzt.
  Die Kontonummer **ist** damit der Wiederherstellungscode; sie gilt mit und ohne Leerzeichen wie heute.
- Jedes Konto bekommt eine neue `player_id`.
- Der Benutzername ist bei Altkonten zunächst leer (`username IS NULL`).

### 4.2 Wie Altkonten einen Benutzernamen bekommen

Sitzungen halten 90 Tage, die meisten Spieler sehen also **kein** Anmeldefenster. Deshalb hängt die Wahl
nicht am Login, sondern an `/v1/me`:

1. `/v1/me` (und Login) liefern `needs_username: true`, solange `username IS NULL`.
2. Das Spiel zeigt dann wie heute beim Pflicht-Passwortwechsel ein **Pflichtfenster** vor dem Hauptmenü:
   „Ab jetzt meldest du dich mit Benutzername + Passwort an. Wähle deinen Benutzernamen.“
   - Feld vorbelegt mit einem **Vorschlag** aus dem Anzeigenamen (Umlaute → ae/oe/ue/ss, unerlaubte
     Zeichen weg, auf 20 kürzen; ist er belegt oder zu kurz, Ziffern anhängen). Der Dienst liefert den
     Vorschlag (`GET /v1/me/username-suggestion`), damit die Regeln nur an einer Stelle stehen.
   - Darunter: „Dein Wiederherstellungscode ist deine bisherige Kontonummer: **1234 5678 9012 3456**
     [Kopieren] [Als Datei speichern]“. Der Client kennt die Nummer noch aus `user://konto.json` oder aus
     der eben eingetippten Anmeldung; einmal zeigen, danach aus `konto.json` löschen.
   - Optional: „Lieber einen neuen Code erzeugen“ (Abschnitt 5, empfohlen für Vorsichtige).
3. `POST /v1/me/username {username}` setzt den Namen genau einmal (danach 409 `username_set`).

### 4.3 Übergangsphase

| Phase | Dauer | Verhalten |
|---|---|---|
| **A: Doppelbetrieb** | ab Dienst-Update bis Ende der Übergangsfrist (Vorschlag **8 Wochen**) | `/v1/login` nimmt `username` **oder** `account_number` (+ Passwort). Altkonten ohne Benutzernamen melden sich mit Nummer an und landen im Pflichtfenster. Das Anmeldefenster hat ein Feld „Benutzername (oder alte Kontonummer)“; besteht die Eingabe nur aus Ziffern/Leerzeichen, schickt der Client `account_number`. |
| **B: Nur Benutzername** | danach | `account_number` im Login wird abgelehnt: „Melde dich mit Benutzername an. Benutzername vergessen? Nutze ‚Passwort vergessen‘ mit deinem Code.“ Wer immer noch keinen Benutzernamen hat, kommt über **Wiederherstellung** rein (Code + neues Passwort) und wählt dann den Namen. Der Wiederherstellungs-Endpunkt nimmt deshalb dauerhaft auch **Code allein** an, wenn das Konto noch keinen Benutzernamen hat (Abschnitt 5.2). |
| **C: Aufräumen** | nach Phase B, frühestens wenn die Sicherungen aus Phase A abgelaufen sind | Klartext-Spalte `number` entfernen (Abschnitt 7). |

Alte Spielstände (3.0-Clients) aktualisiert der Launcher sofort; trotzdem bleibt der Dienst in Phase A zu
3.0 kompatibel (Abschnitt 8.3).

### 4.4 Konflikte bei gleichen Namen

- Anzeigenamen sind heute schon eindeutig (casefold). Ein Konflikt entsteht nur durch die strengeren
  Benutzernamen-Regeln (`Jörg` und `Joerg` → beide wollen `joerg`) oder dadurch, dass ein **neues** Konto
  den Namen eines Altkontos wegschnappt, bevor dessen Besitzer migriert.
- **Namensschutz in Phase A:** Bei der Migration wird für jedes Altkonto, dessen Anzeigename die
  Benutzernamen-Regeln schon erfüllt (z. B. `Max_99`), dieser Name als `username_reserved_key` eingetragen.
  Er ist bis Ende von Phase A nur für dieses Konto wählbar; der Vorschlag im Pflichtfenster ist genau er.
  Weil Anzeigenamen eindeutig sind, sind diese Reservierungen kollisionsfrei.
- Alle anderen (Umlaute, Leerzeichen, Emoji im Namen): Vorschlag nach 4.2, wer zuerst kommt, bekommt ihn;
  der zweite sieht „belegt“ und einen Vorschlag mit Ziffer.
- Neue Registrierungen in Phase A sehen reservierte Namen als „belegt“.

## 5. Wiederherstellung

### 5.1 Ablauf

`POST /v1/recover {username, code, new_password, device}`:

1. Konto über `username_key` suchen (unbekannt → Dummy-Hash prüfen, gleiche Antwort und Zeit).
2. `verify_password(recovery_hash, normalize_code(code))`.
3. Passwort setzen (Regeln wie immer), `must_change_pw = 0`, **alle Sitzungen beenden**, neue Sitzung für
   dieses Gerät, `db.audit(..., "recover")` (ohne Code).
4. **Neuen Code erzeugen** (empfohlen, Entscheidungsfrage 3), Hash speichern, Klartext **einmal** in der
   Antwort (`recovery_code`). Das Spiel zeigt dieselbe Seite wie nach der Registrierung.

### 5.2 Ohne Benutzernamen

Konten, die nie migriert haben, haben keinen Benutzernamen. Dann darf `username` leer sein und der Code
allein identifiziert das Konto. Weil gesalzene Hashes keine Suche erlauben, braucht es dafür eine
**Suchspalte**: `recovery_lookup = HMAC-SHA256(pepper, code)` (Pepper aus der Dienst-Umgebung, nicht in der DB).
Gilt nur, solange `username IS NULL`; beim Setzen des Benutzernamens wird `recovery_lookup` gelöscht.
(Einfachere Alternative ohne Pepper: in Phase B solche Konten nur über den Admin wiederherstellen.)

### 5.3 Neuen Code erzeugen

`POST /v1/me/recovery-code {password}` → neuer Code (Klartext einmal), alter sofort ungültig. Einstellungen
und das Migrations-Pflichtfenster bieten das an.

### 5.4 Format neuer Codes

Neue Codes: **16 Zeichen Crockford-Base32 in 4er-Gruppen** (`K7QX-9M2D-HT4R-0BWE`, 80 Bit). Eingabe:
Leerzeichen/Bindestriche weg, Großschreibung, `O→0`, `I/L→1`. Alte Codes (16 Ziffern, ~53 Bit) bleiben
gültig; `normalize_code` erkennt beide Formen (reine Ziffern = altes Format). Ziffern allein wären bei
weiteren 16 Stellen ebenfalls ausreichend, Base32 gibt aber mehr Sicherheit bei gleicher Länge.

## 6. Sicherheit

- **Code wie ein Passwort behandeln:** nur `argon2id`-Hash in `accounts.recovery_hash`, nie Klartext in DB,
  Audit, Logs oder Antworten (außer der einen Antwort, die ihn erzeugt). `security.hash_password` und
  `verify_password` (mit Dummy-Hash) werden wiederverwendet.
- **Brute-Force-Schutz:** `limits.py` bekommt eine zweite Bremse für `/v1/recover` mit eigenen Schlüsseln in
  `login_fail`: `rec:ip:<IP>|user:<key>` (frei: 3), `rec:ip:<IP>` (frei: 10), Wartezeit verdoppelt sich bis
  **1 h**. Zusätzlich **je Konto über alle IPs**: nach 20 Fehlversuchen in 24 h ist die Wiederherstellung
  dieses Kontos 24 h pausiert (Login mit Passwort geht weiter, also kein Aussperren des Besitzers).
  Bei 53 Bit (alte Codes) und diesen Grenzen ist Raten aussichtslos.
- **Login-Bremse:** Schlüssel wechseln von `acct:<nummer>` auf `user:<username_key>` (in Phase A beide).
- **Antworten verraten nichts:** „Benutzername oder Passwort falsch“ / „Benutzername oder Code falsch“.
  Registrierung und `POST /v1/me/username` müssen „belegt“ sagen; das verrät Benutzernamen, ist aber bei
  jedem Benutzernamen-System so und durch das Register-Limit gebremst.
- **Altnummern sind bereits halb öffentlich** (Abschnitt 1: Hosts, Server-Meldungen, Caddy-Log, Sicherungen,
  lokale Dateinamen). Gegenmaßnahmen:
  1. Wiederherstellung verlangt **Benutzername + Code** (Ausnahme 5.2). Ein Host kennt zwar Nummer und
     Anzeigenamen, aber nicht den privaten Benutzernamen.
  2. Ab dem Dienst-Update gibt der Dienst die Nummer **nirgends mehr** an Server oder in URLs heraus.
  3. Benachrichtigung „Erzeuge dir am besten einen neuen Code“ im Pflichtfenster und in den Patchnotes.
  4. Caddy-Logs der Pfade mit Nummer (`/v1/server/worn/…`, `/admin/v1/accounts/…`) nach dem Update löschen;
     Sicherungen mit Klartext-Nummern laufen mit ihrer normalen Aufbewahrung aus.
  Entscheidungsfrage 2 klärt, ob das reicht.
- **Rate-Limits im Testmodus** bleiben aus (wie heute), die Tests schalten sie gezielt an.
- **Admin-Reset** bleibt, braucht aber eine Prüfung der Identität (wie bisher Vertrauen unter Freunden).

## 7. Datenbank-Migration und Rückweg

### 7.1 Neue Spalten (Migration `008_benutzername.sql`)

```sql
ALTER TABLE accounts ADD COLUMN username TEXT;                -- wie eingegeben, NULL = noch nicht gewählt
ALTER TABLE accounts ADD COLUMN username_key TEXT;            -- lower(username)
ALTER TABLE accounts ADD COLUMN username_reserved_key TEXT;   -- Namensschutz Phase A
ALTER TABLE accounts ADD COLUMN username_freed_at INTEGER;    -- gelöschtes Konto: Name ab dann frei
ALTER TABLE accounts ADD COLUMN recovery_hash TEXT;           -- argon2id des Codes
ALTER TABLE accounts ADD COLUMN recovery_lookup TEXT;         -- HMAC, nur solange username NULL (5.2)
ALTER TABLE accounts ADD COLUMN recovery_set_at INTEGER;
ALTER TABLE accounts ADD COLUMN player_id TEXT;
CREATE UNIQUE INDEX accounts_username ON accounts(username_key);
CREATE UNIQUE INDEX accounts_username_reserved ON accounts(username_reserved_key);
CREATE UNIQUE INDEX accounts_recovery_lookup ON accounts(recovery_lookup);
CREATE UNIQUE INDEX accounts_player_id ON accounts(player_id);
```

(`ALTER TABLE ADD COLUMN` kann in SQLite kein `UNIQUE`, deshalb eigene Indizes; mehrere `NULL` sind erlaubt.)
`username_reserved_key` wird in SQL gefüllt (`lower(display_name)` wo `display_name GLOB` die Regel erfüllt;
die genaue Prüfung macht der Python-Schritt unten und löscht Ungültiges).

### 7.2 Python-Schritt (Hashes kann SQL nicht)

`db.migrate` spielt heute nur `.sql` ein. Neu: nach den SQL-Dateien ein **idempotenter Python-Schritt**
`migrations/backfill.py` (oder Funktion in `db.py`), der bei jedem Start läuft:
`recovery_hash`, `recovery_lookup` und `player_id` für alle Zeilen setzen, bei denen sie `NULL` sind,
in Blöcken zu 100 je Transaktion. argon2 braucht ~50 ms je Hash: 1.000 Konten ≈ 1 min, einmalig beim
ersten Start. Der Dienst nimmt in der Zeit noch keine Anfragen an (läuft vor `uvicorn`, `deploy.sh`
wartet auf den Health-Check). Für gelöschte Konten (`number` als Grabstein) wird kein Code gesetzt.

### 7.3 Klartextnummer entfernen (Phase C, Migration `009_nummer_weg.sql`)

`number` ist `NOT NULL UNIQUE`; SQLite kann solche Spalten nicht per `DROP COLUMN` entfernen. Weg:
Tabelle nach dem SQLite-12-Schritte-Verfahren neu bauen (`accounts_new` ohne `number`, Daten kopieren,
umbenennen). Das braucht `PRAGMA foreign_keys = OFF` **außerhalb** einer Transaktion; `db.migrate` muss dafür
einen Schalter bekommen (z. B. Kopfzeile `-- foreign_keys: off`). Danach `PRAGMA foreign_key_check`.
Alternative ohne Umbau: `UPDATE accounts SET number = 'weg:' || id` (Spalte bleibt als bedeutungsloser
Platzhalter). Empfehlung: Umbau, er ist einmalig und testbar.

### 7.4 Rückweg

- **Phase A ist voll rückwärtskompatibel:** Die neuen Spalten stören den alten Code nicht, `number` bleibt.
  Zurück auf den alten Dienst = alten Stand ausrollen; `PRAGMA user_version` steht dann auf 8, der alte
  Code spielt keine Migration und ignoriert die Spalten. Benutzernamen gehen dabei nicht verloren.
- Vor dem Update: Sicherung (`mongo-konten sichern`) wie bei jedem Deploy, zusätzlich Kopie aufheben.
- **Phase C ist der Punkt ohne Rückkehr** (Klartext weg). Deshalb erst, wenn Phase B ohne Probleme lief.
  Notfalls lässt sich aus der Sicherung vor Phase C die Spalte zurückspielen.

## 8. Änderungen an Endpunkten und Oberfläche

### 8.1 Dienst (`account_service`)

| Endpunkt | Änderung |
|---|---|
| `POST /v1/register` | + `username` (Pflicht); Antwort + `username`, `player_id`, `recovery_code` (einmal). Kein `account_number` mehr (neue Konten bekommen intern trotzdem eine Nummer, bis Phase C). |
| `POST /v1/login` | `username` **oder** (Phase A) `account_number`. Antwort ohne `account_number`, mit `username`, `player_id`, `needs_username`. |
| `POST /v1/recover` | **neu** (5.1). |
| `POST /v1/me/recovery-code` | **neu** (5.3). |
| `POST /v1/me/username`, `GET /v1/me/username-suggestion` | **neu** (4.2). |
| `GET /v1/me` | + `username`, `player_id`, `needs_username`, `recovery_set_at`; ohne `account_number`. |
| `POST /v1/tickets/redeem` | liefert `player_id` statt Nummer (siehe 8.3). |
| `/v1/server/results`, `/events`, `/records` | Spieler über `player_id` (Feld `player_id`; in Phase A auch `account_number` mit einer `player_id` darin, 8.3). |
| `GET /v1/server/worn/{player_id}` | Pfad mit Spieler-ID statt Nummer. |
| Admin-API und CLI | Konten über Benutzername oder Spieler-ID (`/admin/v1/accounts/{player_id}`), Liste zeigt Benutzername; neuer Befehl `benutzername NR NAME`. `passwort-reset` bleibt. |

Code: `security.py` (`username_problem`, `username_key`, `RESERVED`, `new_recovery_code`, `normalize_code`,
`new_player_id`), `accounts.py` (`create`, `login`, `recover`, `set_username`, `new_recovery_code`,
`public`), `limits.py` (Recover-Bremse, Schlüssel `user:`), `progress.py`/`records.py`/`joining.py`
(Lookup über `player_id`), `admin*.py`.

### 8.2 Spiel (Godot)

- `core/account/account_client.gd`: `account_number*` → `username`, `player_id`; `login(user, pw)`,
  neu `recover()`, `set_username()`, `new_recovery_code()`; `konto.json` speichert Benutzername statt
  Nummer (die alte Nummer bleibt nur bis zum Pflichtfenster drin). `needs_username` wie `must_change_pw`.
- `ui/account_panel.gd`: Seiten `LOGIN` (Benutzername, in Phase A „oder alte Kontonummer“),
  `REGISTER` (+ Benutzername), `RECOVERY_CODE` (ersetzt `NUMBER`, „Weiter“ ohne Häkchen,
  „Als Datei speichern“ über `FileDialog`), neu `RECOVER` und `CHOOSE_USERNAME`. Fensterlogik und
  Passwortmanager-Hinweis bleiben.
- `ui/account_settings_panel.gd`: Abschnitt „Kontonummer“ → „Benutzername“ + „Wiederherstellungscode
  (erzeugt am …) [Neuen erzeugen]“.
- `core/network_manager.gd`, `core/player_profiles.gd`, `core/game_manager.gd`: `_accounts`/`get_account`
  führen `player_id`; Meldungen schicken `player_id`.
- `core/cosmetics/cosmetic_progress.gd`: Cache-Datei `kosmetik_konto_<player_id>.json`; beim ersten Start
  alte `kosmetik_konto_<nummer>.json` umbenennen bzw. löschen (Nummer soll nicht im Dateinamen bleiben).
- Werkzeuge: `tools/konten_dev.sh` (Testkonto mit Benutzername `tester`), `--test-account`,
  `tools/tung_sahur_test.gd`, `tools/emote_freischalten_test.gd`.
- Doku: `docs/plan-konten.md` (Verweis hierher), `docs/framework.md`, `README.md`; Patchnotes allgemein
  („Anmelden jetzt mit Benutzername“).

### 8.3 Reihenfolge und Verträglichkeit mit 3.0

Wie immer: **Dienst zuerst, dann Spiel-Release** (`docs/release.md`). Damit 3.0-Spielserver und -Clients in
der Zwischenzeit laufen:

- `redeem` liefert das Feld `account_number` weiter, **aber mit der `player_id` als Inhalt** (plus neues Feld
  `player_id`). Der 3.0-Server behandelt den Wert ohnehin nur als undurchsichtige Kennung und schickt ihn in
  Ergebnissen zurück; der Dienst löst `account_number` dort zuerst als `player_id` auf, in Phase A
  hilfsweise als Nummer. So verlässt die Nummer den Dienst ab dem Update nicht mehr.
- 3.0-Clients registrieren ohne Benutzernamen: der Dienst nimmt das in Phase A an (Konto mit
  `needs_username`) und liefert die Nummer wie gehabt; nach dem Spiel-Update kommt das Pflichtfenster.

## 9. Testplan

**Dienst (pytest, `account_service/tests/`, neue Datei `test_username.py`, Anpassung `test_accounts.py`,
`test_joining.py`, `test_progress.py`, `test_records.py`, `test_admin_api.py`):**

1. Registrieren mit Benutzername: Regeln (Länge, Zeichen, reserviert, Groß/Klein-Dubletten), Code im
   Format, nur Hash in der DB (DB-Datei nach Klartext durchsuchen, wie `test_password_is_hashed`).
2. Login mit beliebiger Schreibweise; gleiche Fehlermeldung für unbekannten Namen und falsches Passwort.
3. Recover: richtiger Code → neues Passwort, alte Sitzungen weg, neuer Code, alter Code danach ungültig;
   falscher Code → Bremse (frei 3/10, Verdopplung, Max 1 h), Konto-Pause nach 20, Passwort-Login dabei weiter möglich.
4. Migration: DB im 3.0-Stand (Migration 007 + Testkonten) anlegen, Migrationen + Backfill laufen lassen →
   Nummer funktioniert als Code (mit/ohne Leerzeichen), `player_id` gesetzt, Reservierungen korrekt,
   Backfill zweimal laufen lassen ändert nichts.
5. Phase A: Login mit Nummer, `needs_username`, `set_username` genau einmal, Reservierung schützt vor
   Fremdregistrierung, Konflikt `Jörg`/`Joerg` mit Vorschlag.
6. Phase B: Login mit Nummer abgelehnt, Recover mit Code allein nur ohne Benutzernamen (`recovery_lookup`).
7. 3.0-Verträglichkeit: `redeem` liefert keine 16-stellige Nummer mehr; Ergebnisse mit `player_id` im Feld
   `account_number` zählen; `worn/{player_id}`.
8. Phase C: Tabellen-Umbau auf einer Kopie, `foreign_key_check` leer, Fortschritt/Rekorde/Käufe unverändert.
9. Kein Klartext-Code in `audit`, in Fehlermeldungen oder in Antworten außer der erzeugenden.

**Spiel:** `tools/tests.sh` (Standardlauf); ein Botlauf mit `tools/konten_dev.sh` und `--test-account`;
von Hand bzw. per Screenshot-Kontaktbogen die Fenster Anmelden, Registrieren, Code-Seite,
Passwort vergessen, Benutzername wählen, Einstellungen. Passwortmanager-Auto-Type einmal auf Windows prüfen.

**Probe-Migration:** vor dem echten Update eine Kopie der Produktions-Sicherung lokal migrieren
(Dauer des Backfills messen, Stichproben-Login).

## 10. Aufwand (Schätzung)

| Teilschritt | Umfang | Agent-Blöcke |
|---|---|---|
| 1. Dienst: Spalten, Backfill, Benutzernamen-Regeln, Register/Login/Me | ~250 Zeilen + ~200 Tests | 1 |
| 2. Dienst: Recover, neuer Code, Bremse, `recovery_lookup` | ~150 Zeilen + ~150 Tests | 0,5 |
| 3. Dienst: `player_id` statt Nummer in Server-Endpunkten, Records, Admin-API/CLI, 3.0-Verträglichkeit | ~150 Zeilen + ~150 Tests | 1 |
| 4. Spiel: Account-Autoload, Anmeldefenster (5 Seiten), Einstellungen | ~400 Zeilen | 1 |
| 5. Spiel: Server-Seite auf `player_id`, Cache-Dateien, Testwerkzeuge | ~100 Zeilen | 0,5 |
| 6. Doku, Patchnotes, Probe-Migration, Deploy (Dienst zuerst) | klein | 0,5 |
| 7. Phase C nach der Übergangsfrist: Tabellen-Umbau, Phase-A-Pfade entfernen | ~100 Zeilen + Tests | 0,5 |

Gesamt grob **1.100–1.400 Zeilen**, etwa **4–5 Agent-Blöcke** (ohne Phase C 4). Größte Risiken: die
Umstellung der Kennung Nummer → `player_id` quer durch Server, Ergebnisse und Rekorde (deshalb 3.0-verträglich
und mit Tests je Endpunkt), und der Backfill auf der echten DB (vorher an einer Kopie messen).

## 11. Offene Entscheidungsfragen für Niklas

1. **Benutzername und Anzeigename: getrennt oder einer?**
   - a) **Getrennt** (privater, fester Benutzername nach Abschnitt 3; Anzeigename frei wie heute). ← *Empfehlung*
   - b) **Einer für beides:** Login mit dem (schon eindeutigen) Anzeigenamen. Keine Namenswahl bei der
     Migration nötig, aber Umlaute/Emoji im Login, und jede Namensänderung ändert den Login; alle Mitspieler
     kennen den Login-Namen.
   - c) Getrennt, aber der Benutzername wird bei der Migration **automatisch** aus dem Anzeigenamen gesetzt
     (nur Konflikte/ungültige Namen müssen wählen). Weniger Klicks, aber Spieler wissen evtl. nicht, wie
     ihr Login-Name lautet.

2. **Wie weit gilt die alte Kontonummer als Code?** Sie war in 3.0 halb öffentlich (Hosts, Logs, Sicherungen).
   - a) **Gilt unbegrenzt weiter**, aber nur zusammen mit dem Benutzernamen; im Pflichtfenster und in den
     Patchnotes wird „neuen Code erzeugen“ empfohlen. ← *Empfehlung* (entspricht deinem Wunsch; das Risiko ist
     unter Freunden mit unverändertem Spiel klein)
   - b) Gilt nur bis Ende der Übergangsfrist, danach braucht jeder einen neu erzeugten Code.
   - c) Gilt gar nicht: Jedes Altkonto bekommt beim Benutzernamen-Wählen sofort einen neuen Code angezeigt.

3. **Nach einer Wiederherstellung: neuer Code?**
   - a) **Ja, immer**: alter Code ungültig, neuer wird einmal angezeigt (wieder optional zu speichern). ← *Empfehlung*
   - b) Nein, der Code bleibt derselbe (bequemer, aber ein einmal gesehener Code bleibt ewig gültig).
   - c) Der Spieler entscheidet per Häkchen „Neuen Code erzeugen“.

4. **Übergangsphase für den Login mit Kontonummer**
   - a) **8 Wochen**, danach nur noch Benutzername (Altkonten ohne Namen kommen über den Code rein). ← *Empfehlung*
   - b) Bis zum nächsten Major-Release (4.0).
   - c) Kein Ende: Nummer + Passwort bleibt als zweiter Login-Weg dauerhaft.

5. **Darf man den Benutzernamen selbst ändern?**
   - a) **Nein, nur der Admin.** ← *Empfehlung* (fester Login, keine Verwirrung im Passwortmanager)
   - b) Ja, wie den Anzeigenamen 1× pro Woche (Passwort nötig).
   - c) Ja, aber nur einmal in den ersten 30 Tagen nach Wahl (für Tippfehler).

Nebenbei zu beachten: Der Konto-Dienst läuft auf Joshs VPS; das Dienst-Update (Phase A) und später Phase C
brauchen dort wie bisher ein Deploy, und der Plan sollte mit Josh abgestimmt werden.

## 12. Stand der Umsetzung (Aris-Auftrag #2644, Branch `aris/2644-login`)

Entscheidungen 1a–5a umgesetzt (Phase A und alles für Phase B; Phase C fehlt noch).

**Dienst (`account_service`):**
- Migration `008_benutzername.sql` (Spalten und Indizes wie 7.1) und Python-Schritt `backfill.py`, den
  `db.migrate` nach den SQL-Dateien bei jedem Start aufruft (idempotent, Blöcke zu 100): Spieler-ID für alle,
  `recovery_hash = argon2id(Nummer)` + `recovery_lookup` für nicht gelöschte Konten, Namensschutz
  (`username_reserved_key`) für Anzeigenamen, die schon gültige Benutzernamen sind.
- Übergangsfrist über `MONGO_KONTEN_NUMMER_LOGIN_BIS=JJJJ-MM-TT` (ungesetzt = Phase A ohne Ende). Danach
  (Phase B): Login mit Nummer → 401 `number_login_ended`, Registrieren ohne Benutzernamen → 422
  `update_required`, Namensschutz aus, Server-Kennungen nur noch als Spieler-ID.
- Pepper für `recovery_lookup`: Datei `konten.pepper` neben der DB (Rechte 600, beim ersten Start erzeugt)
  oder `MONGO_KONTEN_PEPPER_FILE`. Geht sie verloren, klappt nur „Code allein“ (Konten ohne Benutzernamen)
  nicht mehr; Admin-Reset bleibt.
- Benutzernamen-Regeln wie Abschnitt 3, zusätzlich **nicht nur Ziffern** (damit „nur Ziffern“ im Login
  eindeutig die alte Nummer ist). Reservierte Namen werden ohne `_ . -` verglichen (`ad_min` = `admin`).
- Antworten an den Kontoinhaber (`/register`, `/login`, `/me`) enthalten `account_number` nur noch, solange
  das Konto keinen Benutzernamen hat (3.0-Spiele brauchen sie, das neue Spiel zeigt sie im Pflichtfenster).
- `/tickets/redeem` liefert `player_id` und dieselbe ID im Feld `account_number` (3.0-Server).
  `/server/results`, `/server/events`, `/server/records` nehmen `player_id` oder `account_number` (beides als
  Spieler-ID; in Phase A hilfsweise alte Nummer). `GET /server/worn/{player_id}`.
- Admin-API und CLI nehmen Spieler-ID, Benutzername oder Nummer; neuer CLI-Befehl `benutzername KONTO NAME`
  und `POST /admin/v1/accounts/{ident}/username`. Die Übersicht liefert weiter `number` (das Admin-Portal baut
  damit seine URLs), dazu `player_id` und `username`. Audit-Einträge nennen die Spieler-ID statt der Nummer.
- Bremse für `/v1/recover` wie Abschnitt 6 (3 je IP+Name, 10 je IP, bis 1 h, je Konto 20 in 24 h → 24 h Pause;
  Passwort-Login bleibt). Ein zu kurzes neues Passwort kostet keinen Fehlversuch.
- Gelöschte Konten: Benutzername 30 Tage belegt (`username_freed_at`), Code und Reservierung weg.
- Tests: `tests/test_username.py` (Regeln, Registrieren/Anmelden, Wiederherstellung samt Bremse, Altkonten,
  Migration einer 3.0-DB mit Backfill und Idempotenz, Phase B, Spieler-ID statt Nummer).

**Spiel:**
- `core/account/account_client.gd`: `username`, `player_id`, `needs_username`, `recovery_set_at`,
  `last_recovery_code`; `login()` erkennt eine alte Nummer an „nur Ziffern“; neu `recover()`,
  `set_username()`, `username_suggestion()`, `new_recovery_code()`, `account_key()`. `konto.json` speichert
  die alte Nummer nur bis zur Wahl des Benutzernamens. Der Kosmetik-Cache zieht von
  `kosmetik_konto_<nummer>.json` auf `kosmetik_konto_<player_id>.json` um.
- `ui/account_panel.gd`: Seiten Anmelden (Benutzername oder alte Nummer, „Passwort vergessen?“),
  Neues Konto (Benutzername + Anzeigename, vorbelegt), Code-Seite („Weiter“ sofort aktiv, Kopieren, Als Datei
  speichern), Passwort vergessen, Pflichtfenster Benutzername wählen (Vorschlag vom Dienst, alte Nummer als
  Code, „lieber neuen Code erzeugen“), neues Passwort nach Admin-Reset.
- `ui/account_settings_panel.gd`: Benutzername (nur lesen), Code „erzeugt am …“ + „Neuen Code erzeugen“.
- Spielserver: nimmt beim Einlösen `player_id` (Fallback `account_number`) und meldet sie wie bisher im Feld
  `account_number`; sonst unverändert (die Kennung war dort schon undurchsichtig).
- Test: `tools/konto_login_test.tscn` (offline im Standardlauf; mit `MONGO_KONTEN_URL=…` zusätzlich der
  ganze Ablauf gegen einen laufenden Testdienst).

**Reihenfolge beim Ausrollen (wichtig):** erst den Dienst (mit Josh), dann das Spiel. Ein neues Spiel gegen
den alten Dienst kann sich nicht anmelden (der alte Dienst kennt `username` nicht).

**Offen:** Phase C (Abschnitt 7.3: Spalte `number` entfernen, dazu `results.payload` alter Runden mit
Nummern bereinigen, Phase-A-Pfade raus), Admin-Portal auf `player_id`-URLs umstellen, Caddy-Logs mit
Nummern nach dem Update löschen (6.), Patchnotes, Probe-Migration einer Kopie der echten DB (Dauer messen),
Passwortmanager-Auto-Type einmal unter Windows prüfen.

# Plan: Bezahlte Kosmetik (Monetarisierung)

> **NICHT STARTEN.** Dieser Plan ist nur eine Skizze. Niemand setzt ihn um, auch keine anderen
> Entwickler und keine KI-Agenten, **außer der Nutzer (Josh) verlangt es ausdrücklich**.
> Auch keine Vorarbeiten „nebenbei“ (Konten, Lizenz, Repo-Sichtbarkeit, Zahlungsanbieter).
>
> **Hinweis:** Die genaue Ausarbeitung steht noch aus. Anbieter, Preise, Datenformate und die
> Reihenfolge der Schritte sind Vorschläge und noch nicht entschieden.

## Ziel

Spieler können Kosmetik kaufen (z. B. einen Saison-Pass mit Hüten, Haaren, Masken, Bärten,
Autos, Emotes). Die Käufe hängen an einem **Konto**, nicht mehr nur am Rechner.

Grundsätze:

- **Nur Kosmetik.** Nichts Gekauftes bringt einen Vorteil im Spiel (keine Punkte, kein Tempo,
  keine besseren Startplätze, keine Hinweise). Ein gekauftes Stück darf die Sicht oder die
  Trefferfläche nicht verändern.
- **Keine Zufallskäufe** (keine Lootboxen); man weiß immer, was man bekommt.
- Alles, was es heute per Erfolg gibt, bleibt per Erfolg erreichbar.
- Der Server bleibt autoritativ: Nur er entscheidet, wer was besitzt.

## 1. Konten

Heute: feste Spieler-ID (UID) pro Rechner aus einem Schlüsselpaar (`core/player_identity.gd`),
Fortschritt pro Server in `user://spieler.json` (`core/player_store.gd`, `docs/kosmetik.md`).

Neu:

- Ein **zentraler Kontodienst** (kleines Backend, z. B. auf dem VPS, mit HTTPS und Datenbank).
- Anmeldung per E-Mail mit Bestätigungscode oder Link (kein eigenes Passwort-System nötig),
  wahlweise später auch per Discord.
- Ein Konto kann **mehrere UIDs** (Rechner) haben. Neuer PC = einloggen und die neue UID
  verknüpfen; das ersetzt das Umstellen per `server_spieler.sh`.
- **Gäste** ohne Konto spielen weiter wie heute; sie können nur nichts kaufen.
- Bestehender Fortschritt (Erfolge, Freischaltungen) wird beim ersten Einloggen übernommen.
- Datenschutz: nur E-Mail, Anzeigename, verknüpfte UIDs und Käufe speichern.
  Datenschutzerklärung und Löschmöglichkeit fürs Konto.

Offen: Bleiben Erfolge pro Server, oder wandern sie auch ins Konto?

## 2. Besitz von Käufen

- Der Kontodienst stellt **signierte Besitznachweise** aus: „Konto K besitzt Stück/Pass P“,
  unterschrieben mit einem eigenen Schlüssel (wie die Release-Signatur des Launchers).
- Der Spielserver prüft nur die Signatur und zeigt dann die Kosmetik allen anderen.
- Ein umgebauter Client kann gekaufte Sachen höchstens bei sich selbst anzeigen, nicht bei
  anderen. Das wird hingenommen.
- Fremde Server (jeder kann einen betreiben) können Kosmetik selbst freischalten. Das lässt
  sich nicht verhindern. Bezahlte Stücke werden aber nur **mit gültigem Nachweis** und am
  besten nur auf dem **offiziellen Server** angezeigt.

## 3. Bezahlung über einen externen Anbieter

- **Merchant of Record** bevorzugt: Paddle oder Lemon Squeezy (kümmern sich um EU-Umsatzsteuer,
  Rechnungen, Erstattungen, Rückbuchungen). Alternative: Stripe direkt (günstiger, aber mehr
  Pflichten selbst).
- Ablauf:
  1. Im Spiel „Kaufen“ → Browser öffnet die Checkout-Seite des Anbieters mit der Konto-ID.
  2. Anbieter meldet den Kauf per **Webhook** an den Kontodienst (Signatur des Webhooks prüfen).
  3. Kontodienst trägt den Kauf ein, der Spieler sieht ihn nach Neuverbindung.
  4. Erstattung oder Rückbuchung per Webhook → Besitz wird wieder entzogen.
- Im Spiel werden **keine Zahlungsdaten** verarbeitet oder gespeichert.
- Rechtliches (vorher prüfen lassen): Gewerbe, Impressum, AGB, Widerrufsrecht bei digitalen
  Inhalten (ausdrückliche Zustimmung zum sofortigen Beginn), Jugendschutz.

## 4. Repo privat und Lizenz

- Im Repo gibt es noch **keine LICENSE-Datei**. Einführen, z. B. „Alle Rechte vorbehalten“
  (proprietär) für Code und Inhalte; Mitwirkende brauchen dann eine klare Regel (z. B. kurze
  Vereinbarung, dass ihre Beiträge verwendet werden dürfen).
- Repo `devjosh8/mongo-party` auf **privat** stellen.
- **Achtung, das bricht heute Verteilung und Updates:**
  - Der Launcher lädt `releases/latest/download/manifest.json` vom öffentlichen Repo.
  - `tools/server_update.sh` und `tools/server_spieler.sh` werden per
    `raw.githubusercontent.com` und Releases geholt.
  - Vorher also einen neuen Weg schaffen: öffentliches Repo nur für Releases (ohne Quellcode)
    oder eigener Download-Server; Launcher und Server-Skripte umstellen und ausliefern,
    **bevor** das Repo privat wird.
- Secrets (Signaturschlüssel, Anbieter-Schlüssel, Webhook-Geheimnisse) nie ins Repo.

## 5. Reihenfolge (Vorschlag)

1. Lizenz klären und eintragen.
2. Neuen Weg für Releases/Updates bauen, Launcher umstellen, dann Repo privat.
3. Kontodienst mit Anmeldung und UID-Verknüpfung (noch ohne Bezahlung).
4. Besitznachweise und Prüfung im Spielserver, Kosmetik-Fenster zeigt „gekauft“.
5. Zahlungsanbieter im Testmodus anbinden, Webhooks, Erstattungen.
6. Rechtstexte, dann erste bezahlte Inhalte (z. B. ein Saison-Pass).

## Offene Fragen

- Welcher Anbieter, welche Preise, Saison-Pass oder Einzelstücke (oder beides)?
- Hat der Pass Stufen, die man durchs Spielen freischaltet (dann ohne Zeitdruck/FOMO)?
- Wo läuft der Kontodienst, wie wird er abgesichert, und wie laufen Backups?
- Was passiert mit Inhalten, wenn ein Saison-Pass endet?
- Wie viel davon dürfen Freunde, die selbst einen Server betreiben?

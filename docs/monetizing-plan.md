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

**Steht fest und ist eigenständig geplant: [`docs/plan-konten.md`](plan-konten.md).** Der Bezahl-Plan baut
darauf auf und baut keine eigenen Konten.

Kurz: zentraler Konto-Dienst auf Joshs Server (`konten.halluzinator.de`, FastAPI + SQLite), Anmeldung mit
16-stelliger Kontonummer und Passwort, keine Gäste (außer Testbots), der gesamte Fortschritt liegt im
Dienst. Der Dienst ist die einzige Autorität über Besitz, Münzen und Shop; Spielserver melden nur
Rundenergebnisse. Dort gibt es schon einen Shop mit **Mongo-Münzen** (`coin_ledger`, `purchases`).

Damit entfallen die früheren Ideen hier (E-Mail-Login, mehrere UIDs je Konto, Gäste, Übernahme alter
Stände, „Erfolge pro Server“).

Für Echtgeld ändert sich am Konto-Plan zusätzlich:
- **Datenschutz:** Zahlungsanbieter brauchen meist eine E-Mail für Belege. Die liegt beim Anbieter, nicht im
  Konto-Dienst; der Dienst speichert nur die Bestell-ID des Anbieters.
- **Konto löschen** mit Käufen: Kaufbelege muss der Anbieter aufbewahren, der Dienst löscht das Konto trotzdem.

## 2. Besitz von Käufen

- Gekauftes steht im Konto-Dienst (`purchases`, Münzen im `coin_ledger`), wie Shop-Käufe mit Münzen.
- Spielserver bekommen Besitz und Getragenes beim Ticket-Einlösen vom Dienst. **Signierte Besitznachweise
  sind nicht mehr nötig**: Jeder Server (auch fremde und Hosts) fragt den Dienst, ein Client kann nichts
  vortäuschen.
- Ein umgebauter Client kann gekaufte Sachen höchstens bei sich selbst anzeigen, nicht bei anderen.

## 3. Bezahlung über einen externen Anbieter

- **Merchant of Record** bevorzugt: Paddle oder Lemon Squeezy (kümmern sich um EU-Umsatzsteuer,
  Rechnungen, Erstattungen, Rückbuchungen). Alternative: Stripe direkt (günstiger, aber mehr
  Pflichten selbst).
- Ablauf:
  1. Im Spiel „Kaufen“ → Konto-Dienst legt eine Bestellung an → Browser öffnet die Checkout-Seite des
     Anbieters mit der Bestell-ID (nie Sitzungs-Token oder Passwort in der URL).
  2. Anbieter meldet den Kauf per **Webhook** an den Konto-Dienst (Signatur des Webhooks prüfen).
  3. Konto-Dienst trägt den Kauf ein (`purchases` bzw. Münzen in `coin_ledger`); sichtbar sofort im Menü.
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

0. Voraussetzung: Konto-Umbau aus `docs/plan-konten.md` ist fertig und veröffentlicht (inkl. Münz-Shop).
1. Lizenz klären und eintragen.
2. Neuen Weg für Releases/Updates bauen, Launcher umstellen, dann Repo privat.
3. Zahlungsanbieter im Testmodus an den Konto-Dienst anbinden (Bestellungen, Webhooks, Erstattungen).
4. Rechtstexte, dann erste bezahlte Inhalte (Münzpakete oder Stücke, z. B. ein Saison-Pass).

## Offene Fragen

- Welcher Anbieter, welche Preise; Echtgeld für Münzpakete, Einzelstücke, Saison-Pass (oder mehreres)?
- Hat der Pass Stufen, die man durchs Spielen freischaltet (dann ohne Zeitdruck/FOMO)?
- Was passiert mit Inhalten, wenn ein Saison-Pass endet?
- Wie viel davon dürfen Freunde, die selbst einen Server betreiben?

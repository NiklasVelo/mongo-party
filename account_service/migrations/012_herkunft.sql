-- Herkunft jeder Freischaltung (origins.py). Was freigeschaltet ist, steht weiter allein in
-- progress.data.unlocked; hier steht nur, woher es kommt. Fehlt eine Zeile, geht dem Spieler nichts verloren.
-- Den Altbestand trägt der Python-Schritt origins.backfill beim Start des Dienstes ein (braucht den Katalog).
CREATE TABLE unlock_origins (
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	item TEXT NOT NULL,
	source TEXT NOT NULL,                     -- start, achievement, pass, coins, admin, legacy (= unbekannt/übernommen)
	ref TEXT NOT NULL DEFAULT '',             -- coins: purchases.id, pass: Stufe
	at INTEGER,                               -- NULL = Zeitpunkt nicht bekannt
	PRIMARY KEY (account_id, item)
);

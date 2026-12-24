-- Nach „Fortschritt zurücksetzen“ darf dasselbe Stück neu gekauft werden. Der alte Kauf bleibt als Nachweis stehen
-- und bekommt reset_at. Eindeutig (Konto, Stück) ist nur noch der gültige Kauf: weder erstattet noch zurückgesetzt.
-- SQLite kann das UNIQUE der Tabelle nicht entfernen, deshalb neu anlegen und jede Zeile samt id übernehmen
-- (unlock_origins.ref zeigt darauf).
CREATE TABLE purchases_new (
	id INTEGER PRIMARY KEY,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	item TEXT NOT NULL,
	price INTEGER NOT NULL,
	currency TEXT NOT NULL DEFAULT 'coins' CHECK (currency IN ('coins', 'eur')),
	at INTEGER NOT NULL,
	refunded_at INTEGER,
	reset_at INTEGER                      -- Fortschritt danach vom Admin zurückgesetzt, Stück damit weg
);

-- Altbestand: Wann zurückgesetzt wurde, steht im Protokoll (vor Migration 008 mit der Kontonummer).
INSERT INTO purchases_new (id, account_id, item, price, currency, at, refunded_at, reset_at)
SELECT p.id, p.account_id, p.item, p.price, p.currency, p.at, p.refunded_at,
	CASE WHEN p.refunded_at IS NULL THEN (
		SELECT MIN(a.at) FROM audit a
		WHERE a.action = 'progress_reset' AND a.detail IN (c.number, c.player_id) AND a.at >= p.at) END
FROM purchases p JOIN accounts c ON c.id = p.account_id;

DROP TABLE purchases;
ALTER TABLE purchases_new RENAME TO purchases;
CREATE UNIQUE INDEX purchases_valid ON purchases(account_id, item) WHERE refunded_at IS NULL AND reset_at IS NULL;
CREATE INDEX purchases_account ON purchases(account_id);

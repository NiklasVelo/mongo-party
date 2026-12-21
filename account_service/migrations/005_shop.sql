-- Etappe 7: Shop. Münzstand bleibt in progress.data.pass.coins (dort zahlt auch der Battle Pass ein);
-- jede Bewegung außerhalb des Passes steht zusätzlich im Münzbuch.
CREATE TABLE coin_ledger (
	id INTEGER PRIMARY KEY,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	delta INTEGER NOT NULL,
	reason TEXT NOT NULL CHECK (reason IN ('shop', 'admin', 'refund')),
	ref TEXT NOT NULL DEFAULT '',
	balance INTEGER NOT NULL,             -- Stand danach
	at INTEGER NOT NULL
);
CREATE INDEX coin_ledger_account ON coin_ledger(account_id, at);

CREATE TABLE purchases (
	id INTEGER PRIMARY KEY,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	item TEXT NOT NULL,
	price INTEGER NOT NULL,
	currency TEXT NOT NULL DEFAULT 'coins' CHECK (currency IN ('coins', 'eur')),
	at INTEGER NOT NULL,
	refunded_at INTEGER,
	UNIQUE (account_id, item)
);

-- Etappe 4: Beitreten mit Konto (Tickets, Anwesenheit, offizielle Server).
CREATE TABLE servers (
	id INTEGER PRIMARY KEY,
	name TEXT NOT NULL UNIQUE,
	key_hash TEXT NOT NULL UNIQUE,            -- SHA-256 des Server-Schlüssels
	addresses TEXT NOT NULL,                  -- JSON-Liste "host:port", für die Tickets gelten
	official INTEGER NOT NULL DEFAULT 1,
	created_at INTEGER NOT NULL,
	last_seen_at INTEGER
);

CREATE TABLE join_tickets (
	ticket_hash TEXT PRIMARY KEY,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	instance TEXT NOT NULL,                   -- Spielfenster, das das Ticket geholt hat
	server_addr TEXT NOT NULL,                -- vom Spieler eingetippte Adresse, normalisiert
	expires_at INTEGER NOT NULL,
	used_at INTEGER,
	redeemed_by TEXT
);
CREATE INDEX join_tickets_expiry ON join_tickets(expires_at);

-- Wer spielt gerade wo (Herzschlag vom Client). Eine Zeile je Konto.
CREATE TABLE presence (
	account_id INTEGER PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
	instance TEXT NOT NULL,
	server_addr TEXT NOT NULL,
	last_beat INTEGER NOT NULL
);

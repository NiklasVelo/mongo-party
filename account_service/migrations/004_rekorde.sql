-- Etappe 6: Ewige Rekorde und Bestenlisten zentral (wie core/highscores.gd, aber je Konto statt je Name).
-- holders: JSON [{"account_id": 12 | null, "name": "..."}]; Gäste (nur Testbots) haben keine account_id.
-- Angezeigt wird der aktuelle Anzeigename des Kontos, bei gelöschten Konten „gelöschter Spieler“.
CREATE TABLE records (
	key TEXT PRIMARY KEY,
	value REAL NOT NULL,
	fastest INTEGER NOT NULL,
	holders TEXT NOT NULL,
	date TEXT NOT NULL,
	server_id INTEGER REFERENCES servers(id) ON DELETE SET NULL,
	at INTEGER NOT NULL
);

-- Bestenliste: je Konto (bzw. Gast-Name) nur der beste Wert. holder = "a:<account_id>" oder "g:<name klein>".
CREATE TABLE board_entries (
	key TEXT NOT NULL,
	holder TEXT NOT NULL,
	account_id INTEGER REFERENCES accounts(id),
	name TEXT NOT NULL,
	value REAL NOT NULL,
	fastest INTEGER NOT NULL,
	date TEXT NOT NULL,
	at INTEGER NOT NULL,
	PRIMARY KEY (key, holder)
);

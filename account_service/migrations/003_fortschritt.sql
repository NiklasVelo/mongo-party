-- Etappe 5: Fortschritt im Dienst (Kosmetik, Zähler, Battle Pass).
-- data: JSON im Aufbau von CosmeticStats.normalize (counts, minigame_wins, streak, unlocked, equipped, pass).
CREATE TABLE progress (
	account_id INTEGER PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
	data TEXT NOT NULL,
	updated_at INTEGER NOT NULL
);

-- Jede gemeldete Runde/Partie/jedes Ereignis zählt je Konto genau einmal (Neusenden nach Netzfehler schadet nicht).
CREATE TABLE results (
	id INTEGER PRIMARY KEY,
	server_id INTEGER NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
	round_key TEXT NOT NULL,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	payload TEXT NOT NULL,
	applied_at INTEGER NOT NULL,
	UNIQUE (server_id, round_key, account_id)
);
CREATE INDEX results_applied ON results(applied_at);

-- Private Runden: Ein Verwalter auf dem Spielserver (tools/runden_verwalter.py) startet je Runde einen eigenen
-- Serverprozess. Der Dienst vergibt die Einladungscodes und sagt dem Verwalter, was zu starten ist.
CREATE TABLE round_hosts (
	server_id INTEGER PRIMARY KEY REFERENCES servers(id) ON DELETE CASCADE,
	address TEXT NOT NULL,                    -- öffentlicher Name ohne Port, z. B. halluzinator.de
	max_rounds INTEGER NOT NULL,
	last_seen_at INTEGER NOT NULL
);

CREATE TABLE rounds (
	id TEXT PRIMARY KEY,                      -- Kennung des Serverprozesses, geht nie an Spieler
	code TEXT NOT NULL UNIQUE,                -- Einladungscode ohne Bindestrich
	server_id INTEGER NOT NULL REFERENCES servers(id) ON DELETE CASCADE,
	owner_id INTEGER REFERENCES accounts(id) ON DELETE SET NULL,
	state TEXT NOT NULL CHECK (state IN ('requested', 'starting', 'open', 'ended')),
	port INTEGER NOT NULL DEFAULT 0,
	players INTEGER NOT NULL DEFAULT 0,
	reason TEXT NOT NULL DEFAULT '',          -- warum beendet: empty, failed, crash, lost, stopped, timeout
	created_at INTEGER NOT NULL,
	ended_at INTEGER
);
CREATE INDEX rounds_server ON rounds(server_id, state);
CREATE INDEX rounds_owner ON rounds(owner_id, created_at);

-- Ticket für eine private Runde: gilt nur bei genau diesem Serverprozess. NULL = wie bisher nach Adresse.
ALTER TABLE join_tickets ADD COLUMN round_id TEXT;

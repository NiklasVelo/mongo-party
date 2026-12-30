-- Serverliste (docs/serverliste.md): Selbst betriebene Server mit dauerhaftem Schlüssel, der einem Konto gehört. Jeder ist
-- auch eine Zeile in servers (official = 0, zählt zentral also nie), hier steht, was der Besitzer eingestellt hat.
-- Nur neue Tabellen: Der ältere Dienst läuft auf dieser Datenbank weiter.

-- Zentrale Schalter. Fehlt server_list, ist die Liste aus.
CREATE TABLE switches (
	name TEXT PRIMARY KEY,
	enabled INTEGER NOT NULL
);

CREATE TABLE hosted (
	server_id INTEGER PRIMARY KEY REFERENCES servers(id) ON DELETE CASCADE,
	owner_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	title TEXT NOT NULL,
	access TEXT NOT NULL CHECK (access IN ('public', 'password', 'invite')),
	pw_hash TEXT,                             -- argon2, nur bei access = 'password'
	guests INTEGER NOT NULL DEFAULT 0,        -- Gäste ohne Konto erlaubt (gilt nur bei access = 'public')
	hidden_at INTEGER,                        -- von uns ausgeblendet
	created_at INTEGER NOT NULL,
	-- vom Server gemeldet (nicht vertrauenswürdig, gesäubert)
	version TEXT NOT NULL DEFAULT '',
	language TEXT NOT NULL DEFAULT '',
	players INTEGER NOT NULL DEFAULT 0,
	-- vom Dienst geprüft (reach.py), NULL = noch nicht
	reachable INTEGER,
	checked_at INTEGER
);
CREATE INDEX hosted_owner ON hosted(owner_id);
-- Der ältere Dienst vergisst fremde Server nach einer Stunde ohne Meldung. Diese gehören jemandem und bleiben:
-- Erst die Zeile hier löschen, dann die in servers.
CREATE TRIGGER hosted_stays BEFORE DELETE ON servers WHEN EXISTS (SELECT 1 FROM hosted WHERE server_id = OLD.id) BEGIN
	SELECT RAISE(IGNORE);
END;

CREATE TABLE server_invites (
	id INTEGER PRIMARY KEY,
	server_id INTEGER NOT NULL REFERENCES hosted(server_id) ON DELETE CASCADE,
	code TEXT NOT NULL UNIQUE,                -- ohne Bindestrich; widerrufen = gelöscht
	created_at INTEGER NOT NULL,
	expires_at INTEGER NOT NULL
);
CREATE INDEX server_invites_server ON server_invites(server_id);

CREATE TABLE server_bans (
	server_id INTEGER NOT NULL REFERENCES hosted(server_id) ON DELETE CASCADE,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	created_at INTEGER NOT NULL,
	PRIMARY KEY (server_id, account_id)
);

-- Je Spieler und Server höchstens eine Meldung (die neueste).
CREATE TABLE server_reports (
	server_id INTEGER NOT NULL REFERENCES hosted(server_id) ON DELETE CASCADE,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	reason TEXT NOT NULL,
	note TEXT NOT NULL DEFAULT '',
	title TEXT NOT NULL,                      -- so hieß der Server da
	created_at INTEGER NOT NULL,
	PRIMARY KEY (server_id, account_id)
);
CREATE INDEX server_reports_account ON server_reports(account_id, created_at);

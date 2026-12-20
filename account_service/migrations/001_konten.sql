-- Etappe 1: Konten, Sitzungen, Schutz vor Missbrauch, Protokoll.
CREATE TABLE accounts (
	id INTEGER PRIMARY KEY,
	number TEXT NOT NULL UNIQUE,              -- 16 Ziffern, wird nie neu vergeben
	pw_hash TEXT,                             -- argon2id; NULL bei gelöschtem Konto
	display_name TEXT,
	name_key TEXT UNIQUE,                     -- casefold(display_name), NULL bei gelöschtem Konto
	name_changed_at INTEGER,                  -- letzte Namensänderung (nicht die Registrierung)
	created_at INTEGER NOT NULL,
	last_login_at INTEGER,
	status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'banned', 'deleted')),
	must_change_pw INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE sessions (
	id INTEGER PRIMARY KEY,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	token_hash TEXT NOT NULL UNIQUE,          -- SHA-256 des Tokens
	created_at INTEGER NOT NULL,
	expires_at INTEGER NOT NULL,
	last_used_at INTEGER NOT NULL,
	device TEXT NOT NULL DEFAULT ''
);
CREATE INDEX sessions_account ON sessions(account_id);

CREATE TABLE register_log (ip TEXT NOT NULL, created_at INTEGER NOT NULL);
CREATE INDEX register_log_ip ON register_log(ip, created_at);

-- Vom Admin freigegebene IPs (z. B. LAN-Party): keine Registrier-Grenze bis until_at.
CREATE TABLE register_allow (ip TEXT PRIMARY KEY, until_at INTEGER NOT NULL);

-- Login-Bremse: key = "ip:<IP>" oder "ip:<IP>|acct:<Nummer>".
CREATE TABLE login_fail (key TEXT PRIMARY KEY, count INTEGER NOT NULL, last_at INTEGER NOT NULL);

CREATE TABLE audit (
	id INTEGER PRIMARY KEY,
	at INTEGER NOT NULL,
	actor TEXT NOT NULL,                      -- 'admin', 'account:<id>', 'server:<id>'
	action TEXT NOT NULL,
	detail TEXT NOT NULL DEFAULT ''           -- nie Passwörter, Tokens oder IPs
);

-- Anmeldung über andere Anbieter: Welche Kennung beim Anbieter gehört zu welchem Konto (identities.py).
-- Eindeutig in beide Richtungen: eine Kennung gehört zu höchstens einem Konto, ein Konto hat je Anbieter
-- höchstens eine Kennung. Konten mit Verknüpfung dürfen ohne Passwort sein (accounts.pw_hash NULL, status active).
CREATE TABLE account_identities (
	provider TEXT NOT NULL,                   -- Anbieter, kurz und klein geschrieben
	subject TEXT NOT NULL,                    -- Kennung beim Anbieter (personenbezogen: nie ins Log oder audit)
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	created_at INTEGER NOT NULL,
	PRIMARY KEY (provider, subject),
	UNIQUE (provider, account_id)
);
CREATE INDEX account_identities_account ON account_identities(account_id);

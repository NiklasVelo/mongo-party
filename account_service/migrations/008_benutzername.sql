-- Login mit Benutzername + Passwort (docs/konzepte/login-benutzername-passwort.md, Phase A).
-- Die Kontonummer bleibt vorerst (Doppelbetrieb) und wird zum Wiederherstellungscode. Hashes, Spieler-ID
-- und Namensschutz setzt der Python-Schritt backfill.py nach den SQL-Migrationen (SQL kann kein argon2).
ALTER TABLE accounts ADD COLUMN username TEXT;                -- wie eingegeben, NULL = noch nicht gewählt
ALTER TABLE accounts ADD COLUMN username_key TEXT;            -- lower(username); bleibt nach dem Löschen 30 Tage
ALTER TABLE accounts ADD COLUMN username_reserved_key TEXT;   -- Namensschutz für Altkonten (Phase A)
ALTER TABLE accounts ADD COLUMN username_freed_at INTEGER;    -- gelöschtes Konto: Benutzername ab dann frei
ALTER TABLE accounts ADD COLUMN recovery_hash TEXT;           -- argon2id des Wiederherstellungscodes
ALTER TABLE accounts ADD COLUMN recovery_lookup TEXT;         -- HMAC des Codes, nur solange username NULL
ALTER TABLE accounts ADD COLUMN recovery_set_at INTEGER;
ALTER TABLE accounts ADD COLUMN player_id TEXT;               -- öffentliche Kennung (16 Hex), kein Geheimnis
CREATE UNIQUE INDEX accounts_username ON accounts(username_key);
CREATE UNIQUE INDEX accounts_username_reserved ON accounts(username_reserved_key);
CREATE UNIQUE INDEX accounts_recovery_lookup ON accounts(recovery_lookup);
CREATE UNIQUE INDEX accounts_player_id ON accounts(player_id);

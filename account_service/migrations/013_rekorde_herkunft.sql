-- Rekorde und Bestenlisten merken sich Server und Spielversion. Altbestand: Server der Bestenlisten und
-- Version sind nicht bekannt (NULL bzw. ''), die Einträge gelten unverändert weiter.
ALTER TABLE board_entries ADD COLUMN server_id INTEGER REFERENCES servers(id) ON DELETE SET NULL;
ALTER TABLE board_entries ADD COLUMN game_version TEXT NOT NULL DEFAULT '';
ALTER TABLE records ADD COLUMN game_version TEXT NOT NULL DEFAULT '';

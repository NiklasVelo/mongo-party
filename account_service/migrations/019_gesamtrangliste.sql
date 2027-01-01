-- Zentrale Gesamtrangliste (overall.py, docs/gesamtrangliste.md). period: 'all', 'w2026-12-28' (Montag der Woche) oder 'm2027-01'.
-- Die ersten beiden Tabellen sind die Quelle und merken sich Server (servers.public_id, bleibt auch nach dem Entfernen des Servers
-- lesbar) und Spielversion, damit sich Falsches gezielt entfernen lässt. '' = unbekannt (Altbestand, ältere Server).
CREATE TABLE overall_rounds (
	period TEXT NOT NULL,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	minigame TEXT NOT NULL,                   -- '' = Altbestand ohne Angabe, gibt keine Punkte
	server TEXT NOT NULL,
	game_version TEXT NOT NULL,
	rounds INTEGER NOT NULL,
	wins INTEGER NOT NULL,
	PRIMARY KEY (period, account_id, minigame, server, game_version)
);

-- Bester Wert je Konto und Liste. list = 'record:<Schlüssel>' oder 'board:<Schlüssel>'; sort: kleiner ist immer besser.
CREATE TABLE overall_values (
	period TEXT NOT NULL,
	list TEXT NOT NULL,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	server TEXT NOT NULL,
	game_version TEXT NOT NULL,
	sort REAL NOT NULL,
	at INTEGER NOT NULL,
	PRIMARY KEY (period, list, account_id, server, game_version)
);
CREATE INDEX overall_values_order ON overall_values(period, list, sort, account_id);
CREATE INDEX overall_values_account ON overall_values(account_id);

-- Daraus berechnet, damit das Abfragen schnell bleibt (overall.rebuild stellt beides jederzeit neu her).
CREATE TABLE overall_places (
	period TEXT NOT NULL,
	list TEXT NOT NULL,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	minigame TEXT NOT NULL,
	points INTEGER NOT NULL,
	PRIMARY KEY (period, list, account_id)
);
CREATE INDEX overall_places_account ON overall_places(period, account_id, minigame, points);

CREATE TABLE overall_scores (
	period TEXT NOT NULL,
	account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
	points INTEGER NOT NULL,
	wins INTEGER NOT NULL,
	rounds INTEGER NOT NULL,
	PRIMARY KEY (period, account_id)
);
CREATE INDEX overall_scores_order ON overall_scores(period, points DESC, account_id);

-- Startstand für „gesamt“: nur, was gespeichert ist. Woche und Monat fangen leer an.
INSERT INTO overall_values (period, list, account_id, server, game_version, sort, at)
SELECT 'all', 'board:' || b.key, b.account_id, COALESCE((SELECT public_id FROM servers WHERE id = b.server_id), ''), b.game_version,
	CASE WHEN b.fastest THEN b.value ELSE -b.value END, b.at
FROM board_entries b JOIN accounts a ON a.id = b.account_id WHERE a.status != 'deleted';

-- Ein Rekord kennt nur seine Halter, alle auf Platz 1.
INSERT OR IGNORE INTO overall_values (period, list, account_id, server, game_version, sort, at)
SELECT 'all', 'record:' || r.key, a.id, COALESCE((SELECT public_id FROM servers WHERE id = r.server_id), ''), r.game_version,
	CASE WHEN r.fastest THEN r.value ELSE -r.value END, r.at
FROM records r JOIN json_each(r.holders) h JOIN accounts a ON a.id = json_extract(h.value, '$.account_id') WHERE a.status != 'deleted';

-- Siege je Minispiel und Zahl der Runden aus den Zählern des Fortschritts.
INSERT INTO overall_rounds (period, account_id, minigame, server, game_version, rounds, wins)
SELECT 'all', p.account_id, w.key, '', '', 0, w.value
FROM progress p JOIN accounts a ON a.id = p.account_id
JOIN json_each(CASE WHEN json_valid(p.data) THEN p.data ELSE '{}' END, '$.minigame_wins') w
WHERE a.status != 'deleted' AND w.type = 'integer' AND w.value > 0 AND w.key != '';

INSERT INTO overall_rounds (period, account_id, minigame, server, game_version, rounds, wins)
SELECT 'all', account_id, '', '', '', rounds, MAX(0, wins - COALESCE((SELECT SUM(o.wins) FROM overall_rounds o
	WHERE o.period = 'all' AND o.account_id = c.account_id), 0))
FROM (SELECT p.account_id, MAX(0, CAST(COALESCE(json_extract(p.data, '$.counts.rounds'), 0) AS INTEGER)) AS rounds,
		MAX(0, CAST(COALESCE(json_extract(p.data, '$.counts.wins'), 0) AS INTEGER)) AS wins
	FROM progress p JOIN accounts a ON a.id = p.account_id WHERE a.status != 'deleted' AND json_valid(p.data)) c
WHERE rounds > 0 OR wins > 0;

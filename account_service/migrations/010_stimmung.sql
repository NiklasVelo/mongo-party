-- Anonyme Statistik je Minispiel: Abstimmung vor der Runde und Daumen danach. Nur Summen, kein Konto,
-- kein Server und kein Bezug zur Runde.
CREATE TABLE minigame_stats (
    minigame   TEXT PRIMARY KEY,
    title      TEXT NOT NULL DEFAULT '',    -- Anzeigename, wie ihn das Spiel zuletzt gemeldet hat
    offered    INTEGER NOT NULL DEFAULT 0,  -- so oft stand es zur Wahl
    won        INTEGER NOT NULL DEFAULT 0,  -- so oft wurde es gewählt
    votes      INTEGER NOT NULL DEFAULT 0,  -- Stimmen dafür
    voters     INTEGER NOT NULL DEFAULT 0,  -- abgegebene Stimmen in diesen Abstimmungen
    thumbs_up  INTEGER NOT NULL DEFAULT 0,
    thumbs_down INTEGER NOT NULL DEFAULT 0
);
-- Zufällige Schlüssel schon gezählter Meldungen (doppeltes Senden zählt nicht doppelt), nach 30 Tagen weg.
CREATE TABLE mood_keys (
    key TEXT PRIMARY KEY,
    at  INTEGER NOT NULL
);

-- Selbst betriebene Server können weniger Plätze anbieten als das Spiel erlaubt (docs/server-hosten.md, max_players).
-- Vom Server gemeldet. Der ältere Dienst kennt die Spalte nicht und läuft auf dieser Datenbank weiter.
ALTER TABLE hosted ADD COLUMN max_players INTEGER NOT NULL DEFAULT 12;

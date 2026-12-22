-- Anwesenheit: Frist je Zeile statt fest 90 s. Neue Spiele melden sich alle 5 s und gelten nach 15 s als weg,
-- Spiele bis 3.2 melden sich alle 30 s und behalten ihre 90 s.
ALTER TABLE presence ADD COLUMN gone_at INTEGER NOT NULL DEFAULT 0;
UPDATE presence SET gone_at = last_beat + 90;

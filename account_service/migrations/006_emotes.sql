-- Emotes werden freischaltbar (Daten-Version 2). Wer schon ein Konto hat, behält alle Emotes von vorher:
-- progress.data mit "version": 1 bekommt sie beim Laden dazu (rules/stats.py, LEGACY_EMOTES). Konten ohne
-- Fortschritt (noch nie gespielt oder umgezogen) bekommen dafür hier einen leeren Stand mit Version 1.
INSERT INTO progress (account_id, data, updated_at)
SELECT id, '{"version":1}', CAST(strftime('%s', 'now') AS INTEGER)
FROM accounts
WHERE id NOT IN (SELECT account_id FROM progress);

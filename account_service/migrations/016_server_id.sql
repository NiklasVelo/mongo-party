-- Beitreten über eine Server-ID (docs/plan-konten.md, „Server-ID“): Jeder Server hat eine öffentliche, zufällige Kennung,
-- jedes Ticket gilt für genau eine. Eigene Server (official = 1) legt nur der Admin an, fremde (official = 0) melden
-- sich selbst an und zählen zentral nie.
ALTER TABLE servers ADD COLUMN public_id TEXT;
-- Nur fremde Server: von wo sie sich melden (nicht, was sie behaupten), Netz davon, Port und Adressen im Heimnetz.
ALTER TABLE servers ADD COLUMN seen_ip TEXT;
ALTER TABLE servers ADD COLUMN seen_net TEXT;
ALTER TABLE servers ADD COLUMN port INTEGER;
ALTER TABLE servers ADD COLUMN local_ips TEXT NOT NULL DEFAULT '[]';
UPDATE servers SET public_id = lower(hex(randomblob(8)));
CREATE UNIQUE INDEX servers_public_id ON servers(public_id);
CREATE INDEX servers_foreign ON servers(port, last_seen_at) WHERE official = 0;
-- Als Trigger, damit auch ein älterer Dienst auf dieser Datenbank Server mit Kennung anlegt.
CREATE TRIGGER servers_new_id AFTER INSERT ON servers WHEN NEW.public_id IS NULL BEGIN
	UPDATE servers SET public_id = lower(hex(randomblob(8))) WHERE id = NEW.id;
END;

-- NULL = Ticket eines alten Spiels für einen Server ohne Kennung (joining.py, open_ticket).
ALTER TABLE join_tickets ADD COLUMN server_id INTEGER REFERENCES servers(id) ON DELETE CASCADE;
-- Offene Tickets (höchstens 60 s alt) kennen ihren Server noch nicht: „Bitte noch einmal beitreten“.
DELETE FROM join_tickets WHERE used_at IS NULL;

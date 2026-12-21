-- Alle Emotes außer den vier Basis-Emotes werden entzogen (Daten-Version 3, rules/stats.py REVOKED_EMOTES). Wer eines davon schon gekauft hat, bekommt die Münzen zurück. Der Kauf
-- wird gelöscht (UNIQUE account_id/item), damit man es neu kaufen kann; das Münzbuch behält die Erstattung.
CREATE TEMP TABLE revoke_refund AS
SELECT account_id, SUM(price) AS total, group_concat(item, ' ') AS items
FROM purchases
WHERE item IN ('demon_shot', 'haufen', 'helikopter', 'kopfstand', 'pissen', 'rauchen', 'salto', 'six_seven', 'umfallen', 'weinen', 'wurm') AND refunded_at IS NULL AND currency = 'coins'
GROUP BY account_id;

UPDATE progress
SET data = json_set(data, '$.pass.coins',
		COALESCE(json_extract(data, '$.pass.coins'), 0) + (SELECT total FROM revoke_refund r WHERE r.account_id = progress.account_id)),
	updated_at = CAST(strftime('%s', 'now') AS INTEGER)
WHERE account_id IN (SELECT account_id FROM revoke_refund);

INSERT INTO coin_ledger (account_id, delta, reason, ref, balance, at)
SELECT r.account_id, r.total, 'refund', r.items, json_extract(p.data, '$.pass.coins'), CAST(strftime('%s', 'now') AS INTEGER)
FROM revoke_refund r JOIN progress p ON p.account_id = r.account_id;

INSERT INTO audit (at, actor, action, detail)
SELECT CAST(strftime('%s', 'now') AS INTEGER), 'migration', 'refund', r.items || ' ' || r.total
FROM revoke_refund r;

DELETE FROM purchases
WHERE item IN ('demon_shot', 'haufen', 'helikopter', 'kopfstand', 'pissen', 'rauchen', 'salto', 'six_seven', 'umfallen', 'weinen', 'wurm') AND refunded_at IS NULL AND currency = 'coins';

DROP TABLE revoke_refund;

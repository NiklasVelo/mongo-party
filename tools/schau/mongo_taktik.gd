extends RefCounted
## Besondere Lagen von „Mongo-Taktik“ für tools/modus_schau.tscn, die Führung für Neulinge im ersten Einkauf, z. B.:
##   … -- --modus mongo_taktik --spieler 4 --probe --ohne-bot --lagen kaufen,ziehen,bereit --zeiten 3
## Alles andere zeigt tools/taktik_schau.tscn.


static func lage(game: Minigame, name: String) -> void:
	await game.get_tree().process_frame
	if name == "kaufen":
		return
	while game._hud.steps.current() == 0 and game._hud.affordable_card():
		game._hud.affordable_card().pressed.emit()
		await game.get_tree().process_frame
	if name == "bereit":
		for uid: int in game._my["units"]:
			game._request(&"_rpc_move", uid, game._my["boost"] if uid == game._unit_at(0) else game.Rules.board_slot(1 + uid % 5, 0))

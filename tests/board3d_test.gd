extends SceneTree
## Test du plateau 3D, sans écran : construit la scène, vérifie que chaque emplacement
## se clique depuis la caméra, joue une partie complète en autoplay et vérifie
## que les pièces 3D suivent l'état du moteur.
## Lancer : godot --headless --script res://tests/board3d_test.gd

var errors: Array[String] = []
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view: Node3D = load("res://scenes/plateau_3d.tscn").instantiate()
	view.autoplay = true
	view.autoplay_delay = 0.0
	root.add_child(view)
	for i in 3:
		await physics_frame
	var b: BoardBuilder = view.builder
	if b.spaces.size() != 22:
		errors.append("%d emplacements construits au lieu de 22" % b.spaces.size())

	# Chaque emplacement doit être cliquable depuis la vue d'ensemble.
	view.rig.go_to("ensemble", true)
	await physics_frame
	for sid in b.spaces:
		var tile: SpaceTile = b.spaces[sid]
		var screen: Vector2 = view.rig.camera.unproject_position(tile.global_position + Vector3(0, 0.45, 0))
		var got: String = view._pick_space(screen)
		if got != sid:
			errors.append("clic sur %s : obtenu « %s »" % [sid, got])

	# Partie complète en autoplay ; on vérifie les pièces à chaque fin de tour.
	var game: Game = null
	var frames := 0

	while frames < 60000:
		await process_frame
		frames += 1
		if game == null:
			game = view.game
			if game != null:
				game.event.connect(func(n: String, _d: Dictionary) -> void:
					if n == "turn_ended" or n == "agents_recalled":
						_check_pieces(view)
						checks += 1)
			continue
		if game.state.phase == "game_over":
			break
	if game == null:
		errors.append("la partie n'a pas démarré")
	elif game.state.phase != "game_over":
		errors.append("partie non terminée après %d images (manche %d)" % [frames, game.state.round_number])
	else:
		await create_timer(1.0).timeout
		_check_pieces(view)
		print("Partie 3D terminée en %d manches, %d images, %d vérifications." % [game.state.round_number, frames, checks])
	view.queue_free()
	if game != null:
		game.dispose()
	if errors.is_empty():
		print("OK : plateau 3D cohérent avec le moteur.")
		quit(0)
	else:
		for e in errors.slice(0, 30):
			printerr(e)
		printerr("ÉCHEC : %d erreur(s)." % errors.size())
		quit(1)


func _check_pieces(view: Node3D) -> void:
	var game: Game = view.game
	var placed := 0
	for sid in game.state.occupied:
		placed += (game.state.occupied[sid] as Array).size()
	if view._agent_pawns.size() != placed:
		errors.append("manche %d : %d Agents affichés pour %d posés" % [game.state.round_number, view._agent_pawns.size(), placed])
	for p in game.state.players:
		var g: Array = view._garrison[p.index]
		var c: Array = view._in_conflict[p.index]
		if g.size() != p.troops_garrison or c.size() != p.troops_conflict:
			errors.append("%s : troupes affichées %d/%d pour %d/%d" % [p.display_name, g.size(), c.size(),
				p.troops_garrison, p.troops_conflict])

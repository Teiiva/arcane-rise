extends SceneTree
## Test automatique du moteur : joue des parties complètes avec des choix au hasard
## et vérifie des invariants à chaque événement.
## Lancer : godot --headless --script res://tests/smoke_test.gd -- [nombre_de_parties]

var errors: Array[String] = []
var game: Game
var customs_seen := {}
var events_seen := {}


func _initialize() -> void:
	_run_all()


func _run_all() -> void:
	var n_games := 40
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		n_games = int(args[0])
	var db := CardDB.load_from()
	if db == null:
		printerr("ÉCHEC : impossible de charger les cartes")
		quit(1)
		return
	_check_db(db)
	var champs_by_camp := {}
	for id in db.champions:
		var camp: String = db.champions[id].camp
		if not champs_by_camp.has(camp):
			champs_by_camp[camp] = []
		champs_by_camp[camp].append(id)
	var camps: Array = champs_by_camp.keys()
	var rounds_total := 0
	for g in n_games:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + g
		var n_players := 2 + (g % 3)
		var shuffled := camps.duplicate()
		for i in range(shuffled.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t = shuffled[i]; shuffled[i] = shuffled[j]; shuffled[j] = t
		var plist: Array = []
		for i in n_players:
			var options: Array = champs_by_camp[shuffled[i]]
			plist.append({"name": "J%d" % (i + 1), "champion": options[rng.randi_range(0, options.size() - 1)]})
		game = Game.new(db)
		var dec: Array[Decider] = []
		for i in n_players:
			dec.append(RandomDecider.new(g * 10 + i))
		var err := game.setup({"players": plist, "seed": g}, dec)
		if err != "":
			errors.append("setup : " + err)
			continue
		game.event.connect(_on_event)
		game.runner.effect_resolved.connect(_on_effect)
		await game.run()
		rounds_total += game.state.round_number
		if game.state.winner < 0:
			errors.append("partie %d : pas de vainqueur" % g)
		var champs := ", ".join(plist.map(func(x): return x.champion))
		print("Partie %2d (%d joueurs : %s) : %d manches, vainqueur %s, PV %s" % [g, n_players, champs,
			game.state.round_number, game.state.players[game.state.winner].display_name,
			str(game.state.players.map(func(q): return q.res.vp))])
		game.dispose()
	print("%d parties, %d manches au total." % [n_games, rounds_total])
	var never: Array = []
	var probe := Game.new(db)
	for id in probe.runner.customs:
		if not customs_seen.has(id):
			never.append(id)
	probe.dispose()
	print("Effets custom jamais déclenchés : %s" % (", ".join(never) if not never.is_empty() else "aucun"))
	print("Événements émis : %s" % ", ".join(events_seen.keys()))
	if errors.is_empty():
		print("OK : aucun invariant violé.")
		quit(0)
	else:
		for e in errors.slice(0, 30):
			printerr(e)
		printerr("ÉCHEC : %d erreur(s)." % errors.size())
		quit(1)


func _check_db(db: CardDB) -> void:
	var ops_known := ["gain", "pay", "draw", "draw_rune", "recruit", "deploy", "retreat", "influence",
		"lose_influence", "trash", "discard", "lose_troop", "control", "if", "pay_then", "choose",
		"each_opponent", "custom"]
	var probe := Game.new(db)
	var stack: Array = [db.raw]
	while not stack.is_empty():
		var x = stack.pop_back()
		if x is Dictionary:
			if x.has("op"):
				if not ops_known.has(x.op):
					errors.append("op inconnue : %s" % x.op)
				if x.op == "custom" and not probe.runner.customs.has(x.id):
					errors.append("effet custom sans gestionnaire : %s" % x.id)
			if x.get("type") == "custom" and not x.has("op") and not probe.runner.conditions.has(x.get("id", "")):
				errors.append("condition custom sans gestionnaire : %s" % x.get("id"))
			stack.append_array(x.values())
		elif x is Array:
			stack.append_array(x)
	probe.dispose()
	if db.cards.size() < 50 or db.spaces.size() != 22 or db.champions.size() != 8:
		errors.append("contenu du JSON inattendu")


func _on_effect(_p: PlayerState, e: Dictionary, _ctx: Dictionary) -> void:
	if e.op == "custom":
		customs_seen[e.id] = true


func _on_event(name: String, _data: Dictionary) -> void:
	events_seen[name] = true
	for p in game.state.players:
		var total := p.troops_reserve + p.troops_garrison + p.troops_conflict
		if total != PlayerState.TOTAL_TROOPS:
			errors.append("%s : %d troupes au total (%s)" % [p.display_name, total, name])
		for r in ["coin", "hextech", "shimmer", "reputation"]:
			if int(p.res[r]) < 0:
				errors.append("%s : %s négatif (%s)" % [p.display_name, r, name])
		for f in p.influence:
			if int(p.influence[f]) < 0 or int(p.influence[f]) > Game.MAX_INFLUENCE:
				errors.append("%s : influence hors bornes" % p.display_name)
		if p.agents_placed < 0:
			errors.append("%s : agents_placed négatif" % p.display_name)
	var holders := {}
	for f in game.state.alliance:
		var h: int = game.state.alliance[f]
		if h >= 0 and int(game.state.players[h].influence[f]) < 4 and name != "influence_changed":
			errors.append("Alliance %s tenue avec moins de 4 Influence (%s)" % [f, name])

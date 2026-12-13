extends SceneTree
## Tests ciblés de règles précises (classement du Conflit, Influence, Alliances).
## Lancer : godot --headless --script res://tests/rules_test.gd

var failures := 0


class FirstDecider extends Decider:
	func pick(_p: PlayerState, _prompt: String, _o: Array[String], min_n: int = 1, _max_n: int = 1,
			_c: Dictionary = {}) -> Array[int]:
		var out: Array[int] = []
		for i in maxi(min_n, 1):
			out.append(i)
		return out


func _initialize() -> void:
	_run()


func _new_game(champions: Array) -> Game:
	var g := Game.new(CardDB.load_from())
	var plist: Array = []
	for c in champions:
		plist.append({"name": c, "champion": c})
	var decs: Array[Decider] = [FirstDecider.new()]
	var err := g.setup({"players": plist, "seed": 7}, decs)
	assert(err == "", err)
	return g


func _expect(cond: bool, label: String) -> void:
	if cond:
		print("  ok   ", label)
	else:
		failures += 1
		printerr("  ÉCHEC ", label)


func _set_strength(g: Game, values: Array) -> void:
	for i in values.size():
		var p := g.state.players[i]
		p.troops_conflict = 1 if values[i] > 0 else 0
		p.res.sword = maxi(0, values[i] - 2)


func _run() -> void:
	print("Classement du Conflit")
	var g4 := _new_game(["mel", "jayce", "ekko", "silco"])
	_set_strength(g4, [10, 8, 6, 4])
	_expect(str(g4.rank_conflict()) == str([{"player": 0, "reward": 0}, {"player": 1, "reward": 1}, {"player": 2, "reward": 2}]), "4 joueurs sans égalité : 1re, 2e, 3e")
	_set_strength(g4, [10, 10, 6, 4])
	_expect(str(g4.rank_conflict()) == str([{"player": 0, "reward": 1}, {"player": 1, "reward": 1}, {"player": 2, "reward": 2}]), "4 joueurs, égalité en tête : récompense 2 chacun, le suivant prend la 3")
	_set_strength(g4, [10, 6, 6, 4])
	_expect(str(g4.rank_conflict()) == str([{"player": 0, "reward": 0}, {"player": 1, "reward": 2}, {"player": 2, "reward": 2}]), "égalité pour la 2e place : récompense 3 chacun")
	_set_strength(g4, [10, 8, 4, 4])
	_expect(str(g4.rank_conflict()) == str([{"player": 0, "reward": 0}, {"player": 1, "reward": 1}]), "égalité pour la 3e place : rien")
	_set_strength(g4, [0, 0, 0, 0])
	_expect(g4.rank_conflict().is_empty(), "force 0 : aucune récompense")
	var g3 := _new_game(["mel", "jayce", "ekko"])
	_set_strength(g3, [10, 8, 6])
	_expect(str(g3.rank_conflict()) == str([{"player": 0, "reward": 0}, {"player": 1, "reward": 1}]), "3 joueurs : pas de 3e récompense pour la 3e place")
	_set_strength(g3, [10, 10, 6])
	_expect(str(g3.rank_conflict()) == str([{"player": 0, "reward": 1}, {"player": 1, "reward": 1}]), "3 joueurs, égalité en tête : le 3e ne reçoit rien")

	print("Force")
	var p := g4.state.players[0]
	p.troops_conflict = 0
	p.res.sword = 5
	_expect(p.strength() == 0, "sans troupe dans le Conflit, les Gants de Vi ne comptent pas")
	p.troops_conflict = 2
	_expect(p.strength() == 9, "2 troupes + 5 Gants de Vi = 9")

	print("Influence et Alliances")
	var g := _new_game(["mel", "jayce"])
	var a := g.state.players[0]
	var b := g.state.players[1]
	await g.change_influence(a, "noxus", 2)
	_expect(int(a.res.vp) == 1, "2 Influence : +1 PV")
	await g.change_influence(a, "noxus", 2)
	_expect(g.state.alliance.noxus == 0 and int(a.res.vp) == 2, "4 Influence : Alliance et son PV")
	_expect(a.troops_garrison == 5, "bonus de la case 4 de Noxus : 2 troupes")
	await g.change_influence(b, "noxus", 4)
	_expect(g.state.alliance.noxus == 0, "égaler le détenteur ne prend pas l'Alliance")
	await g.change_influence(b, "noxus", 1)
	_expect(g.state.alliance.noxus == 1 and int(a.res.vp) == 1 and int(b.res.vp) == 2, "dépasser le détenteur prend l'Alliance et son PV")
	await g.change_influence(b, "noxus", -3)
	_expect(g.state.alliance.noxus == 0, "le détenteur redescend sous 4 : le jeton passe à l'adversaire à 4")
	await g.change_influence(a, "noxus", -3)
	_expect(g.state.alliance.noxus == -1 and int(a.res.vp) == 0, "plus personne à 4 : le jeton retourne sur sa case")

	print("Emplacements")
	var gc := _new_game(["caitlyn", "mel"])
	var cait := gc.state.players[0]
	var cost := gc.space_cost(cait, gc.db.spaces.lever_troupes)
	_expect(int(cost[0].n) == 3, "Caitlyn : Lever des troupes coûte 3 Pièces au lieu de 4")
	cait.hand = ["dague_silco"]
	cait.res.coin = 0
	_expect(gc.legal_spaces(cait, "dague_silco") == ["tribune_conseil"], "sans Pièces, seule la Tribune du Conseil est accessible avec Dague de Silco")
	gc.state.occupied["tribune_conseil"] = [1]
	_expect(gc.legal_spaces(cait, "dague_silco").is_empty(), "un emplacement occupé est interdit")
	var ga := _new_game(["ambessa", "jayce"])
	var amb := ga.state.players[0]
	ga.state.occupied["tribune_conseil"] = [1]
	_expect(ga.legal_spaces(amb, "dague_silco").has("tribune_conseil"), "Ambessa : un Agent adverse ne la bloque pas au Conseil")

	print("Fin de partie")
	var ge := _new_game(["mel", "jayce"])
	ge.state.conflict_deck = ["rixe_ruelles_1"]
	_expect(not ge._end_triggered(), "pas de fin si personne n'a 10 PV et que le deck Conflit n'est pas vide")
	ge.state.players[1].res.vp = 10
	_expect(ge._end_triggered(), "10 PV déclenchent la fin à la fin de la manche")
	ge.state.players[1].res.vp = 0
	ge.state.conflict_deck.clear()
	_expect(ge._end_triggered(), "deck Conflit vide : fin de partie")
	var a2 := ge.state.players[0]
	var b2 := ge.state.players[1]
	a2.res.vp = 5; b2.res.vp = 5; a2.res.hextech = 1; b2.res.hextech = 1; a2.res.coin = 0; b2.res.coin = 2
	_expect(ge._score_key(b2) > ge._score_key(a2), "départage : à PV et Hextech égaux, les Pièces départagent")

	for gg in [g4, g3, g, gc, ga, ge]:
		gg.dispose()
	if failures == 0:
		print("OK : tous les tests de règles passent.")
		quit(0)
	else:
		printerr("ÉCHEC : %d test(s)." % failures)
		quit(1)

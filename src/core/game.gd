class_name Game
extends RefCounted
## Le moteur de règles : déroulé d'une partie, de la mise en place à la victoire.
##
## Il ne dessine rien. Il émet `event(name, data)` à chaque changement ; l'interface
## (2D aujourd'hui, 3D plus tard) écoute ces événements pour animer ce qu'elle veut.
## Chaque décision d'un joueur passe par un Decider (voir decider.gd).
##
## Une manche : 1. Début de manche  2. Tours des joueurs  3. Combat
##              4. Surcharge  5. Rappel (ou fin de partie)

signal event(name: String, data: Dictionary)

const VP_TO_WIN := 10
const MAX_INFLUENCE := 6

var db: CardDB
var state := GameState.new()
var runner: EffectRunner
var deciders: Array[Decider] = []


func _init(card_db: CardDB) -> void:
	db = card_db
	runner = EffectRunner.new(self)
	CustomEffects.register_all(self)


## Casse les références circulaires (moteur <-> exécuteur d'effets) en fin de partie.
func dispose() -> void:
	if runner != null:
		runner.customs.clear()
		runner.conditions.clear()
		runner.game = null
		runner = null
	deciders.clear()


# =================================================================== mise en place

## config = {"players": [{"name": "...", "champion": "jayce"}, ...], "seed": 1234}
## deciders : un par joueur (le même objet peut servir à tous en hot-seat).
func setup(config: Dictionary, player_deciders: Array[Decider]) -> String:
	var plist: Array = config.get("players", [])
	if plist.size() < 2 or plist.size() > 4:
		return "Il faut 2 à 4 joueurs."
	var camps := {}
	for pc in plist:
		var ch: Dictionary = db.champions.get(pc.champion, {})
		if ch.is_empty():
			return "Champion inconnu : %s" % pc.champion
		if camps.has(ch.camp):
			return "Deux joueurs ne peuvent pas prendre des Champions du même camp."
		camps[ch.camp] = true
	deciders = player_deciders
	if config.has("seed"):
		state.rng.seed = int(config.seed)
	else:
		state.rng.randomize()

	var s := db.setup()
	# Deck Conflit : 1 Conflit I au sommet, puis 5 Conflit II, puis 4 Conflit III.
	var counts: Dictionary = s.get("conflict_deck", {"level_1": 1, "level_2": 5, "level_3": 4})
	for level in [3, 2, 1]:
		var pool := db.conflicts_of_level(level)
		state.shuffle(pool)
		state.conflict_deck.append_array(pool.slice(0, int(counts.get("level_%d" % level, 0))))
	state.atout_deck = db.atout_deck()
	state.shuffle(state.atout_deck)
	state.rune_deck = db.rune_deck()
	state.shuffle(state.rune_deck)
	state.reserve_piles = db.reserve_piles()
	_refill_market()
	for sid in db.spaces:
		if db.spaces[sid].get("maker"):
			state.maker_bonus[sid] = 0
	for f in db.faction_ids():
		state.alliance[f] = -1

	var start: Dictionary = s.get("starting", {})
	for i in plist.size():
		var p := PlayerState.new(i, plist[i].get("name", "Joueur %d" % (i + 1)), db.champions[plist[i].champion])
		p.deck = db.starter_deck()
		state.shuffle(p.deck)
		p.res.shimmer = int(start.get("shimmer", 1))
		p.troops_garrison = int(start.get("troops_in_garrison", 3))
		p.troops_reserve = PlayerState.TOTAL_TROOPS - p.troops_garrison
		p.agents_total = int(start.get("agents", 2))
		p.res.vp = 1 if plist.size() == 4 else 0
		for f in db.faction_ids():
			p.influence[f] = 0
		state.players.append(p)
	state.first_player = state.rng.randi_range(0, plist.size() - 1)
	state.phase = "setup"
	emit_event("setup_done", {})
	return ""


## Effets de mise en place des Champions (Ekko, Silco...).
func _champion_setup() -> void:
	for p in state.players:
		await fire_hook(p, "setup", {})
		var hook: Dictionary = p.champion.get("passive", {}).get("hook", {})
		if hook.get("on") == "custom" and hook.get("id") == "masterstroke_bombs":
			var ids: Array = db.faction_ids()
			var labels: Array[String] = []
			for f in ids:
				labels.append(db.faction_name(f))
			var picked := await ask(p, "Coup de maître : posez secrètement 2 jetons Bombe", labels, 2, 2,
				{"kind": "faction", "ids": ids, "secret": true})
			for k in picked:
				p.bombs.append(ids[k])


# =================================================================== boucle

func run() -> void:
	await _champion_setup()
	while true:
		await _round_start()
		await _player_turns()
		await _combat()
		_surcharge()
		if _end_triggered():
			break
		_recall()
	await _end_game()


func _round_start() -> void:
	state.round_number += 1
	set_phase("round_start")
	state.conflict = state.conflict_deck.pop_back()
	state.conflicts_done.append(state.conflict)
	var cf: Dictionary = db.conflicts[state.conflict]
	log_text("— Manche %d — Conflit : %s" % [state.round_number, cf.name])
	emit_event("conflict_revealed", {"round": state.round_number, "conflict": state.conflict})
	# Bonus défensif : le Conflit porte sur un emplacement que vous contrôlez.
	var sid := _conflict_control_space(cf)
	if sid != "" and state.control.has(sid):
		var owner := state.players[state.control[sid]]
		if owner.troops_reserve > 0:
			if await ask_one(owner, "Bonus défensif : déployer 1 troupe de votre réserve dans le Conflit ?", ["Oui", "Non"]) == 0:
				owner.troops_reserve -= 1
				owner.troops_conflict += 1
				emit_event("troops_changed", {"player": owner.index})
	var hand_size := int(db.setup().get("hand_size", 5))
	for p in state.players:
		p.revealed = false
		draw(p, hand_size)


func _player_turns() -> void:
	set_phase("turns")
	var i := state.first_player
	while not _all_revealed():
		var p := state.players[i]
		if not p.revealed:
			state.current_player = i
			await _take_turn(p)
		i = (i + 1) % state.player_count()
	state.current_player = -1


func _all_revealed() -> bool:
	for p in state.players:
		if not p.revealed:
			return false
	return true


func _take_turn(p: PlayerState) -> void:
	p.reset_turn()
	emit_event("turn_started", {"player": p.index})
	var first_action := true
	while true:
		var labels: Array[String] = []
		var actions: Array = []
		for rid in _unique(p.runes):
			var rune: Dictionary = db.runes[rid]
			if not rune.rune_type.has("plot"):
				continue
			var timing: String = rune.get("timing", "")
			if timing == "start_of_your_turn" and not first_action:
				continue
			labels.append("Jouer la Rune : %s" % rune.name)
			actions.append(["rune", rid])
		if not playable_agent_cards(p).is_empty():
			labels.append("Tour Agent")
			actions.append(["agent"])
		labels.append("Tour Révélation")
		actions.append(["reveal"])
		if p.turn.may_pass:
			labels.append("Passer le tour")
			actions.append(["pass"])
		var a: Array = actions[await ask_one(p, "%s, à vous de jouer." % p.display_name, labels, {"kind": "turn_action"})]
		match a[0]:
			"rune":
				first_action = false
				await play_rune(p, a[1])
			"agent":
				first_action = false
				if await _agent_turn(p):
					break
			"reveal":
				await _reveal_turn(p)
				break
			"pass":
				log_text("%s passe son tour." % p.display_name)
				break
	emit_event("turn_ended", {"player": p.index})


# =================================================================== tour Agent

func agents_available(p: PlayerState) -> int:
	var merc := 1 if state.mercenary_holder == p.index else 0
	return p.agents_total + merc - p.agents_placed


func playable_agent_cards(p: PlayerState) -> Array[String]:
	var out: Array[String] = []
	for cid in _unique(p.hand):
		if not legal_spaces(p, cid).is_empty():
			out.append(cid)
	return out


func _moves_anywhere(card: Dictionary) -> bool:
	for e in card.get("effects", {}).get("agent", []):
		if e.op == "custom" and e.id == "move_agent_anywhere":
			return true
	return false


func legal_spaces(p: PlayerState, card_id: String) -> Array[String]:
	var out: Array[String] = []
	var c := db.card(card_id)
	var anywhere := _moves_anywhere(c)
	if agents_available(p) <= 0 and not (anywhere and p.agents_placed > 0):
		return out
	var icons: Array = c.get("agent_icons", []).duplicate()
	icons.append_array(p.turn.get("extra_icons", []))
	if icons.is_empty() and not anywhere:
		return out
	for sid in db.space_order:
		var s: Dictionary = db.spaces[sid]
		if not anywhere and not icons.has(s.agent_icon):
			continue
		if s.get("once_per_game") and p.once_used.has(sid):
			continue
		if not anywhere and space_blocked_for(p, sid):
			continue
		if s.get("requirement") != null and not runner.check(p, s.requirement, {}):
			continue
		if not runner.can_pay(p, space_cost(p, s)):
			continue
		out.append(sid)
	return out


func space_blocked_for(p: PlayerState, sid: String) -> bool:
	var blocker: int = state.blocked.get(sid, -1)
	if blocker != -1 and blocker != p.index:
		return true
	var occ: Array = state.occupied.get(sid, [])
	if occ.is_empty():
		return false
	if occ.has(p.index):
		return true                      # vos propres Agents vous bloquent toujours
	if p.turn.get("ignore_blocking", false):
		return false
	var hook: Dictionary = p.champion.get("passive", {}).get("hook", {})
	if hook.get("on") == "placement_rule" and hook.get("ignore_blocking_in_zones", []).has(db.spaces[sid].zone):
		return false
	return true


## Coût d'un emplacement pour ce joueur, modifié par son Champion (Caitlyn...).
func space_cost(p: PlayerState, s: Dictionary) -> Array:
	var cost: Array = s.get("cost", []).duplicate(true)
	var hook: Dictionary = p.champion.get("passive", {}).get("hook", {})
	if hook.get("on") == "space_cost_modifier" and hook.get("zone") == s.zone:
		for e in cost:
			if e.op == "pay" and e.res == hook.res:
				e.n = maxi(0, int(e.n) + int(hook.delta))
	return cost


## Renvoie false si le joueur revient en arrière avant d'avoir posé l'Agent.
func _agent_turn(p: PlayerState) -> bool:
	var cards := playable_agent_cards(p)
	var labels: Array[String] = []
	for cid in cards:
		labels.append(card_label(cid))
	labels.append("← Retour")
	var k := await ask_one(p, "Quelle carte jouer ?", labels, {"kind": "card", "ids": cards})
	if k >= cards.size():
		return false
	var cid := cards[k]
	var c := db.card(cid)
	var spaces := legal_spaces(p, cid)
	labels = []
	for sid in spaces:
		labels.append(space_label(p, sid))
	labels.append("← Retour")
	k = await ask_one(p, "Où envoyer l'Agent ?", labels, {"kind": "space", "ids": spaces})
	if k >= spaces.size():
		return false
	var sid := spaces[k]
	var s: Dictionary = db.spaces[sid]

	# Agent déplacé depuis un emplacement (carte qui envoie un Agent n'importe où).
	if _moves_anywhere(c):
		var from_ids: Array[String] = []
		var from_labels: Array[String] = []
		if agents_available(p) > 0:
			from_ids.append("")
			from_labels.append("Un Agent de votre Champion")
		for osid in state.occupied:
			if state.occupied[osid].has(p.index):
				from_ids.append(osid)
				from_labels.append("Déplacer l'Agent de %s" % db.spaces[osid].name)
		var from := from_ids[await ask_one(p, "Quel Agent envoyer ?", from_labels)]
		if from != "":
			_remove_agent(p, from)

	p.hand.erase(cid)
	p.in_play.append(cid)
	p.turn["played_card"] = cid
	p.turn["ignore_blocking"] = false
	if not state.occupied.has(sid):
		state.occupied[sid] = []
	state.occupied[sid].append(p.index)
	p.agents_placed += 1
	if s.get("once_per_game"):
		p.once_used.append(sid)
	log_text("%s joue %s et envoie un Agent sur %s." % [p.display_name, c.name, s.name])
	emit_event("card_played", {"player": p.index, "card": cid})
	emit_event("agent_placed", {"player": p.index, "card": cid, "space": sid})

	# 1. Coût de l'emplacement (avant tout le reste).
	var cost := space_cost(p, s)
	await runner.run(p, cost, {"space": sid})
	for e in cost:
		if e.op == "pay" and int(e.n) > 0:
			await fire_hook(p, "pay_space_cost", {"res": e.res, "space": sid})
	# 2. Bonus de Contrôle pour le joueur qui contrôle l'emplacement.
	var cb: Variant = s.get("control_bonus")
	if cb != null and state.control.has(sid):
		gain(state.players[state.control[sid]], cb.res, int(cb.n))
	await fire_hook(p, "space_taken", {"space": sid})
	# 3. Modificateurs de la carte valables quel que soit l'ordre choisi.
	for e in c.get("effects", {}).get("agent", []):
		if e.op == "custom" and CustomEffects.TURN_MODIFIERS.has(e.id):
			p.turn[e.id] = true
	# 4. Carte, emplacement et Influence, dans l'ordre choisi par le joueur.
	var steps: Array = []
	if not c.get("effects", {}).get("agent", []).is_empty() or c.get("script") != null:
		steps.append(["card", "Zone Agent de %s" % c.name])
	if not s.get("effects", []).is_empty() or s.get("script") != null:
		steps.append(["space", "Effet de %s" % s.name])
	if s.get("faction_influence"):
		steps.append(["influence", "+Influence chez %s" % db.faction_name(s.zone)])
	while not steps.is_empty():
		var j := 0
		if steps.size() > 1:
			var sl: Array[String] = []
			for st in steps:
				sl.append(st[1])
			j = await ask_one(p, "Que résoudre maintenant ?", sl)
		var step: Array = steps.pop_at(j)
		match step[0]:
			"card":
				await runner.resolve_card(p, c, "agent", {"space": sid})
			"space":
				await runner.resolve_space(p, s, {"space": sid})
			"influence":
				await change_influence(p, s.zone, 2 if p.turn.get("double_faction_influence", false) else 1)
	# 5. Déploiement sur un emplacement de Combat.
	if s.get("combat"):
		await deploy_up_to(p, mini(p.troops_garrison, int(p.turn.recruited) + 2), "garrison")
	return true


func _remove_agent(p: PlayerState, sid: String) -> void:
	var occ: Array = state.occupied.get(sid, [])
	occ.erase(p.index)
	if occ.is_empty():
		state.occupied.erase(sid)
	p.agents_placed -= 1
	emit_event("agent_moved", {"player": p.index, "space": sid})


# =================================================================== tour Révélation

func _reveal_turn(p: PlayerState) -> void:
	p.revealed = true
	p.turn["is_reveal"] = true
	var revealed: Array[String] = p.hand.duplicate()
	p.hand.clear()
	p.in_play.append_array(revealed)
	log_text("%s révèle : %s." % [p.display_name, ", ".join(revealed.map(func(x): return db.card(x).name))])
	emit_event("card_revealed", {"player": p.index, "cards": revealed})
	# Zones Révélation dans l'ordre choisi par le joueur.
	var pending: Array[String] = []
	for cid in revealed:
		if not db.card(cid).get("effects", {}).get("reveal", []).is_empty() or db.card(cid).get("script") != null:
			pending.append(cid)
	while not pending.is_empty():
		var j := 0
		if pending.size() > 1 and _order_matters(pending):
			var rl: Array[String] = []
			for cid in pending:
				rl.append("%s : %s" % [db.card(cid).name, db.card(cid).get("text_fr", {}).get("reveal", "")])
			j = await ask_one(p, "Quelle carte résoudre maintenant ?", rl, {"kind": "card", "ids": pending})
		await runner.resolve_card(p, db.card(pending.pop_at(j)), "reveal", {})
	if p.has_council_seat:
		gain(p, "reputation", 2)
	var bonus := int(p.round_flags.get("reveal_reputation", 0))
	if bonus > 0:
		gain(p, "reputation", bonus)
	await _buy_loop(p)
	log_text("%s : force %d dans le Conflit." % [p.display_name, p.strength()])
	emit_event("strength_changed", {"player": p.index, "strength": p.strength()})
	# Nettoyage
	p.discard.append_array(p.in_play)
	p.in_play.clear()
	p.res.reputation = 0
	if state.reserved_market.get("owner", -1) == p.index:
		state.reserved_market = {}
	emit_event("cleanup", {"player": p.index})


func card_cost(p: PlayerState, cid: String) -> int:
	var base := int(db.card(cid).get("cost", 0))
	var disc := int(p.turn.get("discounts", {}).get(cid, 0))
	if state.reserved_market.get("card", "") == cid and state.reserved_market.get("owner", -1) == p.index:
		disc += 1
	return maxi(0, base - disc)


## Cartes achetables : Marché du Pont, piles de Réserve à coût > 0, carte réservée.
func buyable_cards(p: PlayerState, max_cost: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cid in _unique(state.market):
		if card_cost(p, cid) <= max_cost:
			out.append({"id": cid, "from": "market"})
	for cid in state.reserve_piles:
		if int(state.reserve_piles[cid]) > 0 and int(db.card(cid).get("cost", 0)) > 0 and card_cost(p, cid) <= max_cost:
			out.append({"id": cid, "from": "reserve"})
	var rm := state.reserved_market
	if rm.get("owner", -1) == p.index and card_cost(p, rm.card) <= max_cost:
		out.append({"id": rm.card, "from": "reserved"})
	return out


func _buy_loop(p: PlayerState) -> void:
	while true:
		var options := buyable_cards(p, int(p.res.reputation))
		var labels: Array[String] = []
		for o in options:
			labels.append("Acquérir %s (%d)" % [db.card(o.id).name, card_cost(p, o.id)])
		var plot: Array[String] = []
		for rid in _unique(p.runes):
			if db.runes[rid].rune_type.has("plot") and db.runes[rid].get("timing", "") == "":
				plot.append(rid)
				labels.append("Jouer la Rune : %s" % db.runes[rid].name)
		labels.append("Terminer (Réputation restante : %d)" % p.res.reputation)
		var k := await ask_one(p, "Réputation : %d. Acquérir des cartes ?" % p.res.reputation, labels, {"kind": "buy"})
		if k < options.size():
			await acquire(p, options[k].id, card_cost(p, options[k].id), options[k].from)
		elif k < options.size() + plot.size():
			await play_rune(p, plot[k - options.size()])
		else:
			return


## Acquérir une carte (source : market, reserve, reserved). paid = Réputation dépensée.
func acquire(p: PlayerState, cid: String, paid: int, source: String) -> void:
	match source:
		"market":
			state.market.erase(cid)
			_refill_market()
		"reserve":
			state.reserve_piles[cid] = int(state.reserve_piles[cid]) - 1
		"reserved":
			state.reserved_market = {}
	p.res.reputation = int(p.res.reputation) - paid
	var to_top := false
	if p.round_flags.get("acquire_to_deck_top", false):
		to_top = await ask_one(p, "Où poser %s ?" % db.card(cid).name, ["Dans la défausse", "Sur le deck"]) == 1
	if to_top:
		p.deck.append(cid)
	else:
		p.discard.append(cid)
	log_text("%s acquiert %s." % [p.display_name, db.card(cid).name])
	emit_event("card_acquired", {"player": p.index, "card": cid, "source": source})
	await runner.resolve_card(p, db.card(cid), "acquire", {})


func _refill_market() -> void:
	var size := int(db.setup().get("market_size", 5))
	while state.market.size() < size and not state.atout_deck.is_empty():
		state.market.append(state.atout_deck.pop_back())
	emit_event("market_refilled", {"market": state.market.duplicate()})


# =================================================================== Runes

func play_rune(p: PlayerState, rid: String) -> void:
	p.runes.erase(rid)
	log_text("%s joue la Rune %s." % [p.display_name, db.runes[rid].name])
	emit_event("rune_played", {"player": p.index, "rune": rid})
	await runner.resolve_card(p, db.runes[rid], "play", {})
	state.rune_discard.append(rid)


func _runes_of(p: PlayerState, rune_type: String, timing: String = "") -> Array[String]:
	var out: Array[String] = []
	for rid in _unique(p.runes):
		var r: Dictionary = db.runes[rid]
		if r.rune_type.has(rune_type) and r.get("timing", "") == timing:
			out.append(rid)
	return out


# =================================================================== Combat

func _combat() -> void:
	set_phase("combat")
	emit_event("combat_started", {})
	# Runes Combat : à tour de rôle depuis le premier joueur, fin après des passes consécutives.
	var passes := 0
	var i := state.first_player
	while true:
		var involved := state.players.filter(func(q): return q.troops_conflict > 0)
		if involved.is_empty() or passes >= involved.size():
			break
		var p := state.players[i]
		i = (i + 1) % state.player_count()
		if p.troops_conflict <= 0:
			continue
		var runes := _runes_of(p, "combat")
		if runes.is_empty():
			passes += 1
			continue
		var labels: Array[String] = []
		for rid in runes:
			labels.append("Jouer %s" % db.runes[rid].name)
		labels.append("Passer")
		var k := await ask_one(p, "Combat (force %d) : jouer une Rune Combat ?" % p.strength(), labels)
		if k >= runes.size():
			passes += 1
		else:
			passes = 0
			await play_rune(p, runes[k])

	# Classement et récompenses
	var cf: Dictionary = db.conflicts[state.conflict]
	var awards := rank_conflict()
	var winner := -1
	for a in awards:
		var p := state.players[a.player]
		log_text("%s reçoit la récompense %d : %s." % [p.display_name, a.reward + 1, runner.describe(cf.rewards[a.reward])])
		if a.reward == 0:
			winner = a.player
		await runner.run(p, cf.rewards[a.reward], {"conflict": state.conflict})
	emit_event("combat_resolved", {"awards": awards, "winner": winner})
	# Runes « lorsque vous remportez un Conflit »
	if winner >= 0:
		var w := state.players[winner]
		while true:
			var runes := _runes_of(w, "combat", "on_conflict_won")
			if runes.is_empty():
				break
			var labels: Array[String] = []
			for rid in runes:
				labels.append("Jouer %s" % db.runes[rid].name)
			labels.append("Terminer")
			var k := await ask_one(w, "Vous remportez le Conflit : jouer une Rune ?", labels)
			if k >= runes.size():
				break
			await play_rune(w, runes[k])
	# Après le Combat : troupes en réserve, force à 0.
	for p in state.players:
		p.troops_reserve += p.troops_conflict
		p.troops_conflict = 0
		p.res.sword = 0
		emit_event("troops_changed", {"player": p.index})


## Renvoie [{"player": i, "reward": 0|1|2}] selon les règles d'égalité du livret.
func rank_conflict() -> Array[Dictionary]:
	var by_strength := {}
	for p in state.players:
		var f := p.strength()
		if f > 0:
			if not by_strength.has(f):
				by_strength[f] = []
			by_strength[f].append(p.index)
	var levels: Array = by_strength.keys()
	levels.sort()
	levels.reverse()
	var out: Array[Dictionary] = []
	var reward := 0
	var four := state.player_count() == 4
	for f in levels:
		var group: Array = by_strength[f]
		if reward == 0:
			if group.size() == 1:
				out.append({"player": group[0], "reward": 0})
				reward = 1
			else:
				for i in group:
					out.append({"player": i, "reward": 1})
				reward = 2
				if not four:
					break
		elif reward == 1:
			if group.size() == 1:
				out.append({"player": group[0], "reward": 1})
				reward = 2
				if not four:
					break
			else:
				for i in group:
					out.append({"player": i, "reward": 2})
				break
		elif reward == 2:
			if group.size() == 1:
				out.append({"player": group[0], "reward": 2})
			break
	return out


func _conflict_control_space(cf: Dictionary) -> String:
	for reward in cf.get("rewards", []):
		for e in reward:
			if e.op == "control":
				return e.space
	return ""


# =================================================================== Surcharge, Rappel, fin

func _surcharge() -> void:
	set_phase("surcharge")
	for sid in state.maker_bonus:
		if not state.occupied.has(sid):
			state.maker_bonus[sid] = int(state.maker_bonus[sid]) + 1
	emit_event("maker_bonus_changed", {"bonus": state.maker_bonus.duplicate()})


func _end_triggered() -> bool:
	if state.conflict_deck.is_empty():
		return true
	for p in state.players:
		if int(p.res.vp) >= VP_TO_WIN:
			return true
	return false


func _recall() -> void:
	set_phase("recall")
	state.occupied.clear()
	state.blocked.clear()
	state.reserved_market = {}
	state.mercenary_holder = state.mercenary_next_round
	state.mercenary_next_round = -1
	for p in state.players:
		p.agents_placed = 0
		p.round_flags = {}
	state.first_player = (state.first_player + 1) % state.player_count()
	emit_event("agents_recalled", {"first_player": state.first_player})


func _end_game() -> void:
	set_phase("game_over")
	log_text("— Fin de partie —")
	for p in state.order_from(state.first_player):
		while true:
			var runes := _runes_of(p, "endgame")
			if runes.is_empty():
				break
			var labels: Array[String] = []
			for rid in runes:
				labels.append("Jouer %s" % db.runes[rid].name)
			labels.append("Terminer")
			var k := await ask_one(p, "Fin de partie : jouer une Rune ?", labels)
			if k >= runes.size():
				break
			await play_rune(p, runes[k])
	var ranking := state.players.duplicate()
	ranking.sort_custom(func(a, b): return _score_key(a) > _score_key(b))
	state.winner = ranking[0].index
	log_text("%s gagne avec %d PV !" % [ranking[0].display_name, ranking[0].res.vp])
	emit_event("game_over", {"winner": state.winner, "ranking": ranking.map(func(q): return q.index)})


## Départage : PV, puis Hextech, Pièces, Shimmer, troupes au poste de garde.
func _score_key(p: PlayerState) -> Array:
	return [int(p.res.vp), int(p.res.hextech), int(p.res.coin), int(p.res.shimmer), p.troops_garrison]


# =================================================================== actions de base

func gain(p: PlayerState, res: String, n: int) -> void:
	if n == 0:
		return
	p.res[res] = int(p.res.get(res, 0)) + n
	emit_event("resource_changed", {"player": p.index, "res": res, "delta": n})


func draw(p: PlayerState, n: int) -> void:
	var drawn: Array[String] = []
	for i in n:
		if p.deck.is_empty():
			if p.discard.is_empty():
				break
			p.deck = p.discard.duplicate()
			p.discard.clear()
			state.shuffle(p.deck)
			emit_event("deck_shuffled", {"player": p.index})
		var cid: String = p.deck.pop_back()
		p.hand.append(cid)
		drawn.append(cid)
	emit_event("card_drawn", {"player": p.index, "cards": drawn})


func draw_runes(p: PlayerState, n: int) -> void:
	for i in n:
		if state.rune_deck.is_empty():
			if state.rune_discard.is_empty():
				return
			state.rune_deck = state.rune_discard.duplicate()
			state.rune_discard.clear()
			state.shuffle(state.rune_deck)
		p.runes.append(state.rune_deck.pop_back())
	emit_event("runes_drawn", {"player": p.index, "n": n})


## Recrute jusqu'à n troupes (limitées par la réserve). Renvoie le nombre recruté.
func recruit(p: PlayerState, n: int) -> int:
	var k := mini(n, p.troops_reserve)
	p.troops_reserve -= k
	p.troops_garrison += k
	p.turn["recruited"] = int(p.turn.get("recruited", 0)) + k
	emit_event("troops_changed", {"player": p.index})
	return k


## Demande combien de troupes déployer (0..max_n) depuis "garrison" ou "reserve".
func deploy_up_to(p: PlayerState, max_n: int, source: String = "garrison") -> void:
	if max_n <= 0:
		return
	var labels: Array[String] = []
	for i in max_n + 1:
		labels.append(str(i))
	var k := await ask_one(p, "Déployer combien de troupes dans le Conflit ?", labels, {"kind": "count"})
	if k == 0:
		return
	if source == "reserve":
		p.troops_reserve -= k
	else:
		p.troops_garrison -= k
	p.troops_conflict += k
	p.turn["deployed"] = int(p.turn.get("deployed", 0)) + k
	log_text("%s déploie %d troupe(s)." % [p.display_name, k])
	emit_event("troops_changed", {"player": p.index})
	await _check_bombs(p)


func retreat_up_to(p: PlayerState, max_n: int) -> void:
	if max_n <= 0:
		return
	var labels: Array[String] = []
	for i in max_n + 1:
		labels.append(str(i))
	var k := await ask_one(p, "Replier combien de troupes ?", labels, {"kind": "count"})
	p.troops_conflict -= k
	p.troops_garrison += k
	emit_event("troops_changed", {"player": p.index})


func lose_troops(p: PlayerState, n: int, from: String) -> void:
	var k: int
	if from == "conflict":
		k = mini(n, p.troops_conflict)
		p.troops_conflict -= k
	else:
		k = mini(n, p.troops_garrison)
		p.troops_garrison -= k
	p.troops_reserve += k
	emit_event("troops_changed", {"player": p.index})


func change_vp(p: PlayerState, n: int) -> void:
	gain(p, "vp", n)
	emit_event("vp_changed", {"player": p.index, "value": p.res.vp})


func change_influence(p: PlayerState, f: String, delta: int) -> void:
	if not db.factions.has(f):
		return
	var old := int(p.influence[f])
	var new := clampi(old + delta, 0, MAX_INFLUENCE)
	if new == old:
		return
	p.influence[f] = new
	emit_event("influence_changed", {"player": p.index, "faction": f, "value": new})
	if old < 2 and new >= 2:
		change_vp(p, 1)
	elif old >= 2 and new < 2:
		change_vp(p, -1)
	if old < 4 and new >= 4:
		await runner.run(p, db.factions[f].get("reward_at_4", []), {})
	await _update_alliance(f)


func _update_alliance(f: String) -> void:
	var holder: int = state.alliance.get(f, -1)
	var best_inf := -1
	var tied: Array[PlayerState] = []
	var from := state.current_player if state.current_player >= 0 else state.first_player
	for q in state.order_from(from):
		if q.index == holder:
			continue
		var inf := int(q.influence[f])
		if inf > best_inf:
			best_inf = inf
			tied = [q]
		elif inf == best_inf:
			tied.append(q)
	var new_holder := holder
	if holder == -1:
		if best_inf >= 4:
			new_holder = tied[0].index
	else:
		var h_inf := int(state.players[holder].influence[f])
		if best_inf >= 4 and (best_inf > h_inf or h_inf < 4):
			new_holder = tied[0].index
			if tied.size() > 1 and h_inf < 4:
				# Égalité : l'ancien détenteur choisit à qui passe le jeton.
				var labels: Array[String] = []
				for q in tied:
					labels.append(q.display_name)
				var k := await ask_one(state.players[holder], "Alliance %s : à qui donner le jeton ?" % db.faction_name(f), labels)
				new_holder = tied[k].index
		elif h_inf < 4:
			new_holder = -1
	if new_holder == holder:
		return
	var vp := int(db.factions[f].get("alliance_vp", 1))
	if holder != -1:
		change_vp(state.players[holder], -vp)
	if new_holder != -1:
		change_vp(state.players[new_holder], vp)
	state.alliance[f] = new_holder
	emit_event("alliance_changed", {"faction": f, "player": new_holder})


func place_control(p: PlayerState, sid: String) -> void:
	state.control[sid] = p.index
	emit_event("control_changed", {"space": sid, "player": p.index})


## target "self" : la carte qui joue l'effet ; "card" : au choix (main, défausse, en jeu).
func choose_trash(p: PlayerState, target: String, optional: bool, ctx: Dictionary) -> void:
	if target == "self":
		var cid: String = ctx.get("card_id", "")
		if p.in_play.has(cid):
			trash_card(p, cid, "in_play")
		return
	var opts: Array = []
	var labels: Array[String] = []
	for zone in ["hand", "discard", "in_play"]:
		var zname: String = {"hand": "Main", "discard": "Défausse", "in_play": "En jeu"}[zone]
		for cid in _unique(p.get(zone)):
			opts.append([zone, cid])
			labels.append("%s : %s" % [zname, db.card(cid).name])
	if opts.is_empty():
		return
	if optional:
		labels.append("Ne rien détruire")
	var k := await ask_one(p, "Détruire une carte :", labels, {"kind": "trash"})
	if k >= opts.size():
		return
	trash_card(p, opts[k][1], opts[k][0])
	await runner.resolve_card(p, db.card(opts[k][1]), "trashed", {})


func trash_card(p: PlayerState, cid: String, zone: String) -> void:
	var arr: Array = p.get(zone)
	arr.erase(cid)
	if db.card(cid).get("kind") == "reserve" and state.reserve_piles.has(cid):
		state.reserve_piles[cid] = int(state.reserve_piles[cid]) + 1
	log_text("%s détruit %s." % [p.display_name, db.card(cid).name])
	emit_event("card_trashed", {"player": p.index, "card": cid})


func choose_discard(p: PlayerState, n: int) -> void:
	var k := mini(n, p.hand.size())
	if k <= 0:
		return
	var labels: Array[String] = []
	for cid in p.hand:
		labels.append(db.card(cid).name)
	var picked := await ask(p, "Défaussez %d carte(s) :" % k, labels, k, k, {"kind": "discard"})
	var ids: Array[String] = []
	for i in picked:
		ids.append(p.hand[i])
	for cid in ids:
		p.hand.erase(cid)
		p.discard.append(cid)
	emit_event("cards_discarded", {"player": p.index, "cards": ids})


# =================================================================== capacités de Champion

## Déclenche la capacité permanente du Champion si elle écoute cet événement.
## Toutes les clés du hook (sauf on/do/mandatory) doivent correspondre à data.
## Un Champion avec un "script" reçoit aussi on_<événement>(game, player, data).
func fire_hook(p: PlayerState, on: String, data: Dictionary) -> void:
	var sc: Object = runner._script_for(p.champion)
	if sc != null and sc.has_method("on_" + on):
		await sc.call("on_" + on, self, p, data)
	var hook: Dictionary = p.champion.get("passive", {}).get("hook", {})
	if hook.get("on") != on:
		return
	for k in hook:
		if k in ["on", "do", "mandatory"]:
			continue
		if data.has(k) and data[k] != hook[k]:
			return
	if hook.has("do"):
		await runner.run(p, hook.do, data.duplicate())


func _check_bombs(p: PlayerState) -> void:
	if p.bombs.is_empty() or p.bombs_exploded or int(p.turn.get("deployed", 0)) < 4:
		return
	p.bombs_exploded = true
	log_text("%s fait exploser ses Bombes !" % p.display_name)
	emit_event("bombs_exploded", {"player": p.index, "factions": p.bombs})
	for f in p.bombs:
		await change_influence(p, f, 1)


# =================================================================== décisions

func ask(p: PlayerState, prompt: String, labels: Array[String], min_n: int = 1, max_n: int = 1,
		context: Dictionary = {}) -> Array[int]:
	if labels.size() == 1 and min_n >= 1:
		return [0]
	var d: Decider = deciders[p.index] if p.index < deciders.size() else deciders[0]
	emit_event("choice_requested", {"player": p.index, "prompt": prompt})
	var res: Array[int] = await d.pick(p, prompt, labels, min_n, max_n, context)
	return res


func ask_one(p: PlayerState, prompt: String, labels: Array[String], context: Dictionary = {}) -> int:
	var r := await ask(p, prompt, labels, 1, 1, context)
	return r[0] if not r.is_empty() else 0


# =================================================================== utilitaires

func set_phase(phase: String) -> void:
	var old := state.phase
	state.phase = phase
	emit_event("phase_changed", {"from": old, "to": phase, "round": state.round_number})


func emit_event(name: String, data: Dictionary) -> void:
	event.emit(name, data)


func log_text(text: String) -> void:
	emit_event("log", {"text": text})


func card_label(cid: String) -> String:
	var c := db.card(cid)
	var icons: Array[String] = []
	for z in c.get("agent_icons", []):
		icons.append(db.zone_name(z))
	if icons.is_empty():
		return c.name
	return "%s [%s]" % [c.name, ", ".join(icons)]


func space_label(p: PlayerState, sid: String) -> String:
	var s: Dictionary = db.spaces[sid]
	var cost := space_cost(p, s)
	var t: String = s.name
	if not cost.is_empty():
		t += " (coût : %s)" % runner.describe(cost)
	t += " — " + str(s.get("text_fr", ""))
	if s.get("combat"):
		t += " ⚔"
	return t


## L'ordre des zones Révélation ne compte que si une carte fait autre chose que des gains simples.
func _order_matters(ids: Array[String]) -> bool:
	if _unique(ids).size() <= 1:
		return false
	for cid in ids:
		var c := db.card(cid)
		if c.get("script") != null:
			return true
		for e in c.get("effects", {}).get("reveal", []):
			if e.op != "gain":
				return true
	return false


static func _unique(arr: Array) -> Array[String]:
	var out: Array[String] = []
	for x in arr:
		if not out.has(x):
			out.append(x)
	return out

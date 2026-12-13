class_name CustomEffects
extends RefCounted
## Gestionnaires des effets "custom" du JSON (un par id) et des conditions custom.
##
## Pour ajouter un effet unique : écrivez une fonction static (game, p, params, ctx),
## enregistrez-la dans register_all() sous l'id utilisé dans le JSON. C'est tout.

## Effets de carte qui modifient le tour Agent quel que soit l'ordre de résolution.
const TURN_MODIFIERS := ["double_base_harvest", "double_faction_influence"]


static func register_all(game: Game) -> void:
	var r := game.runner
	var effects := {
		"harvest": _harvest,
		"gain_reserve_card": _gain_reserve_card,
		"rune_steal": _rune_steal,
		"reputation_on_reveal_if_agent_here": _reputation_on_reveal,
		"reputation_on_reveal": _reputation_on_reveal,
		"place_councilor": _place_councilor,
		"take_mercenary": _take_mercenary,
		"take_mercenary_next_round": _take_mercenary_next_round,
		"gain_third_agent": _gain_third_agent,
		"champion_ultimate": _champion_ultimate,
		"double_base_harvest": _turn_flag.bind("double_base_harvest"),
		"double_faction_influence": _turn_flag.bind("double_faction_influence"),
		"discount_card_this_turn": _discount_card,
		"deploy_recruited": _deploy_recruited,
		"deploy_recruited_if_reveal": _deploy_recruited_if_reveal,
		"move_agent_anywhere": _noop,   # géré par le tour Agent (Game._agent_turn)
		"reputation_per_faction_card_in_play": _reputation_per_faction_card,
		"take_from_discard": _take_from_discard,
		"influence_other_faction": _influence_other_faction,
		"block_space_for_opponents": _block_space,
		"may_pass_turn": _may_pass_turn,
		"acquire_card": _acquire_card,
		"acquire_to_deck_top": _acquire_to_deck_top,
		"add_agent_icons": _add_agent_icons,
		"swap_troop": _swap_troop,
		"ignore_blocking_next_agent": _ignore_blocking,
		"peek_top_draw_or_trash": _peek_top,
		"shuffle_discard_into_deck": _shuffle_discard,
		"recall_agent": _recall_agent,
		"manipulate_market": _manipulate_market,
		"influence_where_behind": _influence_where_behind,
	}
	for id in effects:
		r.register_custom(id, effects[id].bind(game))
	r.register_condition("owns_at_least", _owns_at_least.bind(game))
	r.register_condition("owns_more_than_each_opponent", _owns_more.bind(game))
	r.register_condition("influence_tracks_at_least", _tracks_at_least.bind(game))


# Avec bind(game), game arrive en dernier argument.

static func _noop(_p: PlayerState, _params: Dictionary, _ctx: Dictionary, _g: Game) -> void:
	pass


static func _turn_flag(p: PlayerState, _params: Dictionary, _ctx: Dictionary, _g: Game, flag: String) -> void:
	p.turn[flag] = true


## Récolte d'Hextech sur un emplacement à Surcharge : base + bonus accumulé.
static func _harvest(p: PlayerState, params: Dictionary, ctx: Dictionary, g: Game) -> void:
	var sid: String = ctx.get("space", "")
	var base := int(params.get("base", 0))
	if p.turn.get("double_base_harvest", false):
		base *= 2
	var bonus := int(g.state.maker_bonus.get(sid, 0))
	g.state.maker_bonus[sid] = 0
	g.gain(p, "hextech", base + bonus)
	g.emit_event("harvest", {"player": p.index, "space": sid, "base": base, "bonus": bonus})
	await g.fire_hook(p, "harvest", {"space": sid})


static func _gain_reserve_card(p: PlayerState, params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	var cid: String = params.card
	if int(g.state.reserve_piles.get(cid, 0)) <= 0:
		return
	await g.acquire(p, cid, 0, "reserve")


static func _rune_steal(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	for opp in g.state.opponents_of(p):
		if opp.runes.size() >= 4:
			var i := g.state.rng.randi_range(0, opp.runes.size() - 1)
			p.runes.append(opp.runes[i])
			opp.runes.remove_at(i)
			g.emit_event("rune_stolen", {"from": opp.index, "to": p.index})


static func _reputation_on_reveal(p: PlayerState, params: Dictionary, _ctx: Dictionary, _g: Game) -> void:
	p.round_flags["reveal_reputation"] = int(p.round_flags.get("reveal_reputation", 0)) + int(params.get("n", 1))


static func _place_councilor(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	p.has_council_seat = true
	g.emit_event("council_seat", {"player": p.index})


static func _take_mercenary(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	if g.state.mercenary_holder == -1:
		g.state.mercenary_holder = p.index
		g.emit_event("mercenary_taken", {"player": p.index})


static func _take_mercenary_next_round(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	g.state.mercenary_next_round = p.index


static func _gain_third_agent(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	p.agents_total = 3
	g.emit_event("support_gained", {"player": p.index})


static func _champion_ultimate(p: PlayerState, _params: Dictionary, ctx: Dictionary, g: Game) -> void:
	var ult: Dictionary = p.champion.get("ultimate", {})
	g.log_text("%s active son Ultime : %s" % [p.display_name, ult.get("name", "")])
	g.emit_event("ultimate", {"player": p.index})
	await g.runner.run(p, ult.get("effects", []), ctx)


static func _discount_card(p: PlayerState, params: Dictionary, _ctx: Dictionary, _g: Game) -> void:
	var d: Dictionary = p.turn.get("discounts", {})
	d[params.card] = int(d.get(params.card, 0)) + int(params.amount)
	p.turn["discounts"] = d


static func _deploy_recruited(p: PlayerState, _params: Dictionary, ctx: Dictionary, g: Game) -> void:
	await g.deploy_up_to(p, mini(int(ctx.get("last_recruited", 0)), p.troops_garrison))


static func _deploy_recruited_if_reveal(p: PlayerState, params: Dictionary, ctx: Dictionary, g: Game) -> void:
	if p.turn.get("is_reveal", false):
		await _deploy_recruited(p, params, ctx, g)


static func _reputation_per_faction_card(p: PlayerState, params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	var n := 0
	for cid in p.in_play:
		if g.db.card(cid).get("factions", []).has(params.faction):
			n += 1
	g.gain(p, "reputation", n * int(params.get("per", 1)))


static func _take_from_discard(p: PlayerState, params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	var ids: Array[String] = []
	var labels: Array[String] = []
	for cid in Game._unique(p.discard):
		if g.db.card(cid).get("factions", []).has(params.faction):
			ids.append(cid)
			labels.append(g.db.card(cid).name)
	if ids.is_empty():
		return
	var cid := ids[await g.ask_one(p, "Reprendre en main :", labels)]
	p.discard.erase(cid)
	p.hand.append(cid)
	g.emit_event("card_to_hand", {"player": p.index, "card": cid})


static func _influence_other_faction(p: PlayerState, params: Dictionary, ctx: Dictionary, g: Game) -> void:
	var ids: Array[String] = []
	var labels: Array[String] = []
	for f in g.db.faction_ids():
		if f != ctx.get("last_faction", ""):
			ids.append(f)
			labels.append(g.db.faction_name(f))
	var f := ids[await g.ask_one(p, "Gagner %d Influence chez :" % int(params.n), labels)]
	await g.change_influence(p, f, int(params.n))


static func _block_space(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	var ids: Array[String] = []
	var labels: Array[String] = []
	for sid in g.db.space_order:
		if not g.state.occupied.has(sid) and not g.state.blocked.has(sid):
			ids.append(sid)
			labels.append(g.db.spaces[sid].name)
	if ids.is_empty():
		return
	var sid := ids[await g.ask_one(p, "Bloquer quel emplacement pour vos adversaires ?", labels, {"kind": "space", "ids": ids})]
	g.state.blocked[sid] = p.index
	g.emit_event("space_blocked", {"player": p.index, "space": sid})


static func _may_pass_turn(p: PlayerState, _params: Dictionary, _ctx: Dictionary, _g: Game) -> void:
	p.turn["may_pass"] = true


static func _acquire_card(p: PlayerState, params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	var options := g.buyable_cards(p, int(params.get("max_cost", 99)))
	if options.is_empty():
		return
	var labels: Array[String] = []
	for o in options:
		labels.append(g.db.card(o.id).name)
	labels.append("Ne rien acquérir")
	var k := await g.ask_one(p, "Acquérir une carte (coût %d ou moins) :" % int(params.get("max_cost", 99)), labels)
	if k >= options.size():
		return
	var before_top: bool = p.round_flags.get("acquire_to_deck_top", false)
	await g.acquire(p, options[k].id, 0, options[k].from)
	if params.get("to") == "deck_top" and not before_top:
		# La carte vient d'aller dans la défausse : on la pose sur le deck.
		var cid: String = options[k].id
		if p.discard.has(cid):
			p.discard.erase(cid)
			p.deck.append(cid)


static func _acquire_to_deck_top(p: PlayerState, _params: Dictionary, _ctx: Dictionary, _g: Game) -> void:
	p.round_flags["acquire_to_deck_top"] = true


static func _add_agent_icons(p: PlayerState, params: Dictionary, _ctx: Dictionary, _g: Game) -> void:
	var icons: Array = p.turn.get("extra_icons", [])
	icons.append_array(params.get("icons", []))
	p.turn["extra_icons"] = icons


static func _swap_troop(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	var opps: Array[PlayerState] = []
	var labels: Array[String] = []
	for o in g.state.opponents_of(p):
		if o.troops_conflict > 0:
			opps.append(o)
			labels.append(o.display_name)
	if not opps.is_empty():
		var o := opps[await g.ask_one(p, "Quel adversaire perd 1 troupe du Conflit ?", labels)]
		g.lose_troops(o, 1, "conflict")
	if p.troops_reserve > 0:
		p.troops_reserve -= 1
		p.troops_conflict += 1
		g.emit_event("troops_changed", {"player": p.index})


static func _ignore_blocking(p: PlayerState, _params: Dictionary, _ctx: Dictionary, _g: Game) -> void:
	p.turn["ignore_blocking"] = true


static func _peek_top(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	if p.deck.is_empty():
		return
	var cid: String = p.deck.back()
	var k := await g.ask_one(p, "Dessus du deck : %s" % g.db.card(cid).name, ["La piocher", "La détruire"])
	if k == 0:
		g.draw(p, 1)
	else:
		g.trash_card(p, cid, "deck")


static func _shuffle_discard(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	p.deck.append_array(p.discard)
	p.discard.clear()
	g.state.shuffle(p.deck)
	g.emit_event("deck_shuffled", {"player": p.index})


static func _recall_agent(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	var ids: Array[String] = []
	var labels: Array[String] = []
	for sid in g.state.occupied:
		if g.state.occupied[sid].has(p.index):
			ids.append(sid)
			labels.append(g.db.spaces[sid].name)
	if ids.is_empty():
		return
	g._remove_agent(p, ids[await g.ask_one(p, "Rappeler l'Agent de :", labels)])


## Ambessa : retire une carte du Marché, la remplace, et la réserve au joueur.
static func _manipulate_market(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	if g.state.market.is_empty():
		return
	var labels: Array[String] = []
	for cid in g.state.market:
		labels.append(g.db.card(cid).name)
	var k := await g.ask_one(p, "Retirer quelle carte du Marché du Pont ?", labels)
	var cid: String = g.state.market[k]
	g.state.market.remove_at(k)
	g.state.reserved_market = {"card": cid, "owner": p.index}
	g._refill_market()


static func _influence_where_behind(p: PlayerState, _params: Dictionary, _ctx: Dictionary, g: Game) -> void:
	var ids: Array[String] = []
	var labels: Array[String] = []
	for f in g.db.faction_ids():
		for o in g.state.opponents_of(p):
			if int(o.influence[f]) > int(p.influence[f]):
				ids.append(f)
				labels.append(g.db.faction_name(f))
				break
	if ids.is_empty():
		return
	await g.change_influence(p, ids[await g.ask_one(p, "+1 Influence chez :", labels)], 1)


# ---------------------------------------------------------------- conditions

static func _owns_at_least(p: PlayerState, c: Dictionary, _ctx: Dictionary, _g: Game) -> bool:
	return p.count_owned(c.card) >= int(c.n)


static func _owns_more(p: PlayerState, c: Dictionary, _ctx: Dictionary, g: Game) -> bool:
	var mine := p.count_owned(c.card)
	for o in g.state.opponents_of(p):
		if o.count_owned(c.card) >= mine:
			return false
	return true


static func _tracks_at_least(p: PlayerState, c: Dictionary, _ctx: Dictionary, _g: Game) -> bool:
	var n := 0
	for f in p.influence:
		if int(p.influence[f]) >= int(c.n):
			n += 1
	return n >= int(c.tracks)

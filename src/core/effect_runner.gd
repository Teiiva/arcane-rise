class_name EffectRunner
extends RefCounted
## Exécute les effets décrits dans le JSON des cartes.
##
## Un effet est un dictionnaire {"op": ..., ...}. Les ops de base sont codées ici ;
## tout effet unique passe par "custom" et appelle un gestionnaire enregistré
## avec register_custom() (voir custom_effects.gd). Une carte ou un emplacement
## peut aussi donner un "script" Godot qui remplace complètement ses effets.
##
## ctx est un dictionnaire partagé par les effets d'une même résolution :
## card_id, space, last_recruited, last_faction, auto_confirm...

signal effect_resolved(player: PlayerState, effect: Dictionary, ctx: Dictionary)

var game: Game
var customs: Dictionary = {}      # id -> Callable(player, params, ctx)
var conditions: Dictionary = {}   # id -> Callable(player, cond, ctx) -> bool
var _scripts: Dictionary = {}     # cache des scripts de cartes


func _init(g: Game) -> void:
	game = g


func register_custom(id: String, fn: Callable) -> void:
	customs[id] = fn


func register_condition(id: String, fn: Callable) -> void:
	conditions[id] = fn


# ---------------------------------------------------------------- résolution

## trigger : "agent", "reveal", "acquire", "trashed" ou "play" (Runes).
func resolve_card(p: PlayerState, card: Dictionary, trigger: String, ctx: Dictionary = {}) -> void:
	ctx["card_id"] = card.get("id", "")
	var s: Object = _script_for(card)
	if s != null and s.has_method("resolve"):
		await s.resolve(game, p, card, trigger, ctx)
		return
	await run(p, card.get("effects", {}).get(trigger, []), ctx)


func resolve_space(p: PlayerState, space: Dictionary, ctx: Dictionary = {}) -> void:
	ctx["space"] = space.id
	var s: Object = _script_for(space)
	if s != null and s.has_method("resolve"):
		await s.resolve(game, p, space, "space", ctx)
		return
	await run(p, space.get("effects", []), ctx)


func run(p: PlayerState, effects: Array, ctx: Dictionary = {}) -> void:
	for e in effects:
		await run_one(p, e, ctx)


func run_one(p: PlayerState, e: Dictionary, ctx: Dictionary) -> void:
	match e.op:
		"gain":
			game.gain(p, e.res, int(e.n))
		"pay":
			game.gain(p, e.res, -int(e.n))
		"draw":
			game.draw(p, int(e.n))
		"draw_rune":
			game.draw_runes(p, int(e.n))
		"recruit":
			ctx["last_recruited"] = game.recruit(p, int(e.n))
		"deploy":
			var source: String = e.get("from", "garrison")
			var avail := p.troops_garrison if source == "garrison" else p.troops_reserve
			var m := avail if str(e.max) == "any" else mini(int(e.max), avail)
			await game.deploy_up_to(p, m, source)
		"retreat":
			var m := p.troops_conflict if str(e.max) == "any" else mini(int(e.max), p.troops_conflict)
			await game.retreat_up_to(p, m)
		"influence":
			var f := await pick_faction(p, e.faction, "Gagner %d Influence chez :" % int(e.n), ctx)
			if f != "":
				ctx["last_faction"] = f
				await game.change_influence(p, f, int(e.n))
		"lose_influence":
			var f := await pick_faction(p, e.faction, "Perdre %d Influence chez :" % int(e.n), ctx, true)
			if f != "":
				ctx["last_faction"] = f
				await game.change_influence(p, f, -int(e.n))
		"trash":
			await game.choose_trash(p, e.get("target", "card"), e.get("optional", true), ctx)
		"discard":
			await game.choose_discard(p, int(e.n))
		"lose_troop":
			game.lose_troops(p, int(e.n), e.get("from", "garrison"))
		"control":
			game.place_control(p, e.space)
		"if":
			if check(p, e.cond, ctx):
				await run(p, e.then, ctx)
		"pay_then":
			if can_pay(p, e.cost):
				var ok: bool = ctx.get("auto_confirm", false)
				if not ok:
					var q := "Payer %s pour %s ?" % [describe(e.cost), describe(e.then)]
					ok = await game.ask_one(p, q, ["Oui", "Non"]) == 0
				if ok:
					var inner := ctx.duplicate()
					inner.erase("auto_confirm")
					await run(p, e.cost, inner)
					await run(p, e.then, inner)
					ctx["last_recruited"] = inner.get("last_recruited", 0)
		"choose":
			var feasible: Array[int] = []
			var labels: Array[String] = []
			for i in e.options.size():
				if can_do(p, e.options[i]):
					feasible.append(i)
					labels.append(describe(e.options[i]))
			if feasible.is_empty():
				return
			var n := mini(int(e.get("pick", 1)), feasible.size())
			var picked := await game.ask(p, "Choisissez %d option(s) :" % n, labels, n, n)
			for i in picked:
				var inner := ctx.duplicate()
				inner["auto_confirm"] = true
				await run(p, e.options[feasible[i]], inner)
		"each_opponent":
			for opp in game.state.opponents_of(p):
				await run(opp, e.do, ctx.duplicate())
		"custom":
			var fn: Callable = customs.get(e.id, Callable())
			if fn.is_valid():
				await fn.call(p, e.get("params", {}), ctx)
			else:
				push_warning("Effet custom non codé : %s" % e.id)
				game.log_text("[Effet non codé : %s]" % e.get("text_fr", e.id))
		_:
			push_warning("Op inconnue : %s" % e.op)
	effect_resolved.emit(p, e, ctx)
	game.emit_event("effect", {"player": p.index, "effect": e})


func pick_faction(p: PlayerState, f: String, prompt: String, _ctx: Dictionary,
		only_with_influence := false) -> String:
	if f != "any":
		return f
	var ids: Array[String] = []
	var labels: Array[String] = []
	for fid in game.db.faction_ids():
		if only_with_influence and int(p.influence[fid]) <= 0:
			continue
		ids.append(fid)
		labels.append("%s (%d)" % [game.db.faction_name(fid), p.influence[fid]])
	if ids.is_empty():
		return ""
	return ids[await game.ask_one(p, prompt, labels, {"kind": "faction", "ids": ids})]


# ---------------------------------------------------------------- conditions

func check(p: PlayerState, c: Dictionary, ctx: Dictionary) -> bool:
	match c.type:
		"alliance":
			if c.faction == "any":
				return game.state.alliance.values().has(p.index)
			return game.state.alliance.get(c.faction, -1) == p.index
		"bond":
			var n := 0
			for cid in p.in_play:
				if game.db.card(cid).get("factions", []).has(c.faction):
					n += 1
			var own := game.db.card(ctx.get("card_id", ""))
			if p.in_play.has(own.get("id", "")) and own.get("factions", []).has(c.faction):
				n -= 1
			return n >= 1
		"influence_at_least":
			return int(p.influence.get(c.faction, 0)) >= int(c.n)
		"has_council_seat":
			return p.has_council_seat
		"custom":
			var fn: Callable = conditions.get(c.id, Callable())
			if fn.is_valid():
				return fn.call(p, c, ctx)
			push_warning("Condition custom non codée : %s" % c.id)
	return false


## Le joueur peut-il payer ce coût (liste d'effets) ?
func can_pay(p: PlayerState, cost: Array) -> bool:
	var need := {}
	for e in cost:
		match e.op:
			"pay":
				need[e.res] = need.get(e.res, 0) + int(e.n)
			"trash":
				if p.hand.is_empty() and p.discard.is_empty() and p.in_play.is_empty():
					return false
			"lose_troop":
				var have := p.troops_conflict if e.get("from") == "conflict" else p.troops_garrison
				if have < int(e.n):
					return false
			"discard":
				if p.hand.size() < int(e.n):
					return false
	for r in need:
		if int(p.res.get(r, 0)) < need[r]:
			return false
	return true


## Une option d'un choix est-elle réalisable ? (on doit choisir une option possible)
func can_do(p: PlayerState, effects: Array) -> bool:
	for e in effects:
		match e.op:
			"pay_then":
				if not can_pay(p, e.cost):
					return false
			"pay", "discard", "lose_troop", "trash":
				if not can_pay(p, [e]):
					return false
	return true


# ---------------------------------------------------------------- textes

func describe(effects: Array) -> String:
	var parts: Array[String] = []
	for e in effects:
		parts.append(describe_one(e))
	return ", ".join(parts)


func describe_one(e: Dictionary) -> String:
	var db := game.db
	match e.op:
		"gain":
			return "+%d %s" % [e.n, db.resource_name(e.res)]
		"pay":
			return "%d %s" % [e.n, db.resource_name(e.res)]
		"draw":
			return "piocher %d carte(s)" % e.n
		"draw_rune":
			return "piocher %d Rune(s)" % e.n
		"recruit":
			return "recruter %d troupe(s)" % e.n
		"deploy":
			return "déployer jusqu'à %s troupe(s)" % str(e.max)
		"retreat":
			return "replier jusqu'à %s troupe(s)" % str(e.max)
		"influence":
			return "+%d Influence (%s)" % [e.n, "au choix" if e.faction == "any" else db.faction_name(e.faction)]
		"lose_influence":
			return "-%d Influence (%s)" % [e.n, "au choix" if e.faction == "any" else db.faction_name(e.faction)]
		"trash":
			return "détruire cette carte" if e.get("target") == "self" else "détruire une carte"
		"discard":
			return "défausser %d carte(s)" % e.n
		"lose_troop":
			return "perdre %d troupe(s)" % e.n
		"control":
			return "Contrôle : %s" % db.spaces.get(e.space, {}).get("name", e.space)
		"if":
			return "si %s : %s" % [e.cond.get("text_fr", e.cond.type), describe(e.then)]
		"pay_then":
			return "payer %s → %s" % [describe(e.cost), describe(e.then)]
		"choose":
			var opts: Array[String] = []
			for o in e.options:
				opts.append(describe(o))
			return "au choix : " + " OU ".join(opts)
		"each_opponent":
			return "chaque adversaire : " + describe(e.do)
		"custom":
			return e.get("text_fr", e.id)
	return e.op


func _script_for(data: Dictionary) -> Object:
	var path: Variant = data.get("script")
	if path == null or str(path) == "":
		return null
	if not _scripts.has(path):
		var sc: Variant = load(path)
		_scripts[path] = sc.new() if sc != null else null
	return _scripts[path]

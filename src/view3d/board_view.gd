extends Node3D
## Scène principale du plateau 3D. Construit le monde (BoardBuilder), écoute les
## événements du moteur (Game.event) et anime les pièces ; les choix passent par un
## UIDecider affiché par BoardHud, ou par un clic sur un emplacement surligné.
##
## Le moteur n'attend jamais une animation : chaque événement relance une
## synchronisation « état du moteur → pièces 3D » qui anime seulement ce qui a changé.
##
## Options de ligne de commande (après `--`), utiles pour tester et capturer :
##   --autoplay              joue au hasard (3 joueurs) au lieu d'attendre des clics
##   --capture=<fichier.png> enregistre une image après --wait=<secondes> puis quitte
##   --view=<ensemble|piltover|zaun|conflit|table>

const DEBUG_TABLE := "res://scenes/main.tscn"

var db: CardDB
var game: Game
var builder: BoardBuilder
var rig: CameraRig
var hud: BoardHud
var decider := UIDecider.new()

var _agent_pawns: Dictionary = {}       # "emplacement|rang" -> {"node": Node3D, "player": int}
var _seat_agents: Array = []            # par joueur : Array de Node3D
var _garrison: Array = []               # par joueur : Array de Node3D (troupes au poste de garde)
var _in_conflict: Array = []            # par joueur : Array de Node3D (troupes dans le Conflit)
var _discs: Array = []                  # par joueur : {faction: Node3D}
var _vp_markers: Array = []
var _alliance_tokens: Dictionary = {}
var _mercenary: Node3D
var _watch: Node3D
var _market_shown: Array = []
var _control_shown: Dictionary = {}
var _blocked_shown: Dictionary = {}
var _maker_shown: Dictionary = {}
var _hover_sid := ""
var _choice_space_ids: Array = []

## Joue au hasard à la place des joueurs (tests, captures, démonstration).
var autoplay := false
## Délai entre deux décisions en autoplay (0 = une image).
var autoplay_delay := 0.03
var _capture_path := ""
var _capture_wait := 6.0
var _nohud := false
var _fixed_view := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_parse_args()
	db = CardDB.load_from()
	if db == null:
		push_error("Impossible de charger les cartes")
		return
	builder = BoardBuilder.new(db)
	builder.build(self, func(cost: Array) -> String: return _describe_cost(cost))
	rig = CameraRig.new()
	rig.name = "Camera"
	add_child(rig)
	builder.attach_post(rig.camera)
	hud = BoardHud.new(db)
	add_child(hud)
	hud.start_requested.connect(_start_game)
	hud.answered.connect(func(ix: Array[int]) -> void: _clear_space_choice(); decider.answer(ix))
	hud.debug_table_requested.connect(func() -> void: get_tree().change_scene_to_file(DEBUG_TABLE))
	decider.requested.connect(_on_choice_requested)
	if autoplay:
		_rng.seed = 42
		_start_game.call_deferred([{"name": "Caitlyn", "champion": "caitlyn"}, {"name": "Silco", "champion": "silco"},
			{"name": "Ekko", "champion": "ekko"}])
	if _capture_path != "":
		_capture.call_deferred()


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--autoplay":
			autoplay = true
		elif a.begins_with("--capture="):
			_capture_path = a.get_slice("=", 1)
		elif a == "--nohud":
			_nohud = true
		elif a.begins_with("--wait="):
			_capture_wait = float(a.get_slice("=", 1))


func _capture() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="):
			_fixed_view = true
			rig.go_to(a.get_slice("=", 1), true)
	await get_tree().create_timer(_capture_wait).timeout
	if _nohud:
		hud.visible = false
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_capture_path)
	print("Capture : ", _capture_path)
	get_tree().quit()


func _describe_cost(cost: Array) -> String:
	if cost.is_empty():
		return ""
	var parts: Array[String] = []
	for e in cost:
		if e.get("op") == "pay":
			parts.append("%d %s" % [e.n, db.resource_name(e.res)])
	return " + ".join(parts)


# =================================================================== partie

func _start_game(plist: Array) -> void:
	game = Game.new(db)
	var decs: Array[Decider] = []
	for i in plist.size():
		decs.append(decider)
	var err := game.setup({"players": plist}, decs)
	if err != "":
		hud.show_setup_error(err)
		game.dispose()
		game = null
		return
	for p in game.state.players:
		p.color = ArcaneStyle.PLAYER_COLORS[p.index]
	builder.build_seats(game.state.players)
	_create_tokens()
	game.event.connect(_on_game_event)
	hud.start(game)
	_sync_all()
	game.run()


func _create_tokens() -> void:
	var st := game.state
	for p in st.players:
		_seat_agents.append([])
		_garrison.append([])
		_in_conflict.append([])
		var discs := {}
		for f in db.faction_ids():
			var d := Pieces.disc(p.color)
			add_child(d)
			d.global_position = builder.influence_pos(f, 0, p.index)
			discs[f] = d
		_discs.append(discs)
		var vm := Pieces.vp_marker(p.color)
		add_child(vm)
		vm.global_position = builder.vp_pos(p.res.vp, p.index)
		_vp_markers.append(vm)
	for f in db.faction_ids():
		var tok := Pieces.alliance_token(ArcaneStyle.zone_color(f))
		add_child(tok)
		tok.global_position = builder.alliance_home(f)
		_alliance_tokens[f] = tok
	_watch = Pieces.watch()
	add_child(_watch)
	_watch.global_position = builder.watch_pos(game.state.first_player)
	_mercenary = Pieces.mercenary()
	add_child(_mercenary)
	if builder.spaces.has("le_mercenaire"):
		_mercenary.global_position = (builder.spaces["le_mercenaire"] as SpaceTile).global_position + Vector3(0.95, 0.12, -0.2)


func _on_game_event(name: String, data: Dictionary) -> void:
	match name:
		"log":
			hud.add_log(str(data.text))
			return
		"effect":
			return
		"phase_changed":
			var titles := {"round_start": "Manche %d" % game.state.round_number, "combat": "Combat !",
				"surcharge": "Surcharge", "recall": "Rappel des Agents"}
			if titles.has(data.to):
				hud.show_banner(titles[data.to])
			if not _fixed_view:
				if data.to == "combat":
					rig.go_to("conflit")
				elif data.to == "round_start":
					rig.go_to("ensemble")
		"conflict_revealed":
			var cf: Dictionary = db.conflicts[data.conflict]
			builder.conflict_label.text = cf.name
			builder.set_conflict(str(data.conflict))
		"agent_placed":
			var tile: SpaceTile = builder.spaces.get(data.space)
			if tile != null:
				tile.flash()
		"combat_resolved":
			_pulse_arena()
		"game_over":
			_sync_all()
			hud.show_game_over(data)
			return
	_sync_all()
	hud.refresh()


# =================================================================== synchronisation

func _sync_all() -> void:
	if game == null:
		return
	_sync_agents()
	_sync_troops()
	_sync_tracks()
	_sync_board_marks()


func _sync_agents() -> void:
	var st := game.state
	var wanted := {}
	for sid in st.occupied:
		var lst: Array = st.occupied[sid]
		for j in lst.size():
			wanted["%s|%d" % [sid, j]] = int(lst[j])
	# Agents qui quittent un emplacement : retour au poste de garde.
	for key in _agent_pawns.keys():
		var info: Dictionary = _agent_pawns[key]
		if not wanted.has(key) or int(wanted[key]) != int(info.player):
			var node: Node3D = info.node
			var home := builder.seat_agent_pos(int(info.player), 0)
			_arc(node, home, 0.45, true)
			_agent_pawns.erase(key)
	# Agents qui arrivent : partent du poste de garde, sautent jusqu'à l'emplacement.
	for key in wanted:
		if _agent_pawns.has(key):
			continue
		var pi: int = wanted[key]
		var sid: String = (key as String).get_slice("|", 0)
		var slot := int((key as String).get_slice("|", 1))
		var tile: SpaceTile = builder.spaces.get(sid)
		if tile == null:
			continue
		var pawn := Pieces.agent(st.players[pi].color)
		add_child(pawn)
		pawn.global_position = builder.seat_agent_pos(pi, 0)
		_arc(pawn, tile.agent_slot(slot), 0.6, false)
		_agent_pawns[key] = {"node": pawn, "player": pi}
	# Agents en attente sur chaque poste de garde.
	for p in st.players:
		var want := maxi(game.agents_available(p), 0)
		var have: Array = _seat_agents[p.index]
		while have.size() > want:
			(have.pop_back() as Node3D).queue_free()
		while have.size() < want:
			var a := Pieces.agent(p.color)
			add_child(a)
			a.global_position = builder.seat_agent_pos(p.index, have.size())
			have.append(a)


func _sync_troops() -> void:
	for p in game.state.players:
		var g: Array = _garrison[p.index]
		var c: Array = _in_conflict[p.index]
		var dg := p.troops_garrison - g.size()
		var dc := p.troops_conflict - c.size()
		# Déploiement : les cubes passent du poste de garde à l'arène.
		var moved := mini(-dg, dc) if dg < 0 and dc > 0 else 0
		for k in moved:
			c.append(g.pop_back())
		dg = p.troops_garrison - g.size()
		dc = p.troops_conflict - c.size()
		_adjust(g, dg, p, Vector3(0, 0, 0))
		_adjust(c, dc, p, Vector3(0, 0, 0))
		for k in g.size():
			_slide(g[k], builder.seat_troop_pos(p.index, k))
		for k in c.size():
			_slide(c[k], builder.arena_troop_pos(p.index, k))


func _adjust(list: Array, delta: int, p: PlayerState, _o: Vector3) -> void:
	if delta > 0:
		for k in delta:
			var cube := Pieces.troop(p.color)
			add_child(cube)
			cube.global_position = builder.seat_troop_pos(p.index, list.size()) + Vector3(0, 3.0, 0)
			list.append(cube)
	elif delta < 0:
		for k in -delta:
			var cube: Node3D = list.pop_back()
			var tw := cube.create_tween()
			tw.tween_property(cube, "scale", Vector3(0.01, 0.01, 0.01), 0.3)
			tw.tween_callback(cube.queue_free)


func _sync_tracks() -> void:
	var st := game.state
	for p in st.players:
		var discs: Dictionary = _discs[p.index]
		for f in discs:
			_slide(discs[f], builder.influence_pos(f, int(p.influence.get(f, 0)), p.index))
		_slide(_vp_markers[p.index], builder.vp_pos(int(p.res.vp), p.index))
	var held: Array[int] = [0, 0, 0, 0]
	for f in _alliance_tokens:
		var holder: int = int(st.alliance.get(f, -1))
		var target := builder.alliance_home(f)
		if holder >= 0:
			target = builder.seat_token_pos(holder, held[holder])
			held[holder] += 1
		_slide(_alliance_tokens[f], target)
	if _mercenary != null and builder.spaces.has("le_mercenaire"):
		var target: Vector3 = (builder.spaces["le_mercenaire"] as SpaceTile).global_position + Vector3(0.95, 0.12, -0.2)
		if st.mercenary_holder >= 0:
			target = builder.seat_agent_pos(st.mercenary_holder, 2) + Vector3(0.3, 0, 0)
		_slide(_mercenary, target)


func _sync_board_marks() -> void:
	var st := game.state
	if st.market != _market_shown:
		_market_shown = st.market.duplicate()
		builder.set_market(_market_shown)
	if _watch != null:
		_slide(_watch, builder.watch_pos(st.first_player))
	for sid in builder.spaces:
		var tile: SpaceTile = builder.spaces[sid]
		var c: int = int(st.control.get(sid, -1))
		if int(_control_shown.get(sid, -1)) != c:
			tile.set_control(st.players[c].color if c >= 0 else null)
			_control_shown[sid] = c
		var b: int = int(st.blocked.get(sid, -1))
		if int(_blocked_shown.get(sid, -1)) != b:
			tile.set_blocked(st.players[b].color if b >= 0 else null)
			_blocked_shown[sid] = b
		var m: int = int(st.maker_bonus.get(sid, 0))
		if int(_maker_shown.get(sid, 0)) != m:
			tile.set_crystals(m)
			_maker_shown[sid] = m


# =================================================================== animations

## Saut en cloche d'une pièce (Agent qui part ou revient).
func _arc(node: Node3D, to: Vector3, dur: float, free_after: bool) -> void:
	var from := node.global_position
	var h := 1.6 + from.distance_to(to) * 0.12
	var tw := node.create_tween()
	tw.tween_method(func(t: float) -> void:
		var p := from.lerp(to, t)
		p.y += sin(t * PI) * h
		node.global_position = p, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if free_after:
		tw.tween_callback(node.queue_free)


## Glissement d'une pièce vers sa place (seulement si elle a bougé).
func _slide(node: Node3D, to: Vector3) -> void:
	if node.global_position.distance_to(to) < 0.01:
		return
	if node.has_meta("slide_to") and (node.get_meta("slide_to") as Vector3).distance_to(to) < 0.01:
		return
	node.set_meta("slide_to", to)
	var from := node.global_position
	var lift := 0.4 if from.distance_to(to) > 1.0 else 0.0
	var tw := node.create_tween()
	tw.tween_method(func(t: float) -> void:
		var p := from.lerp(to, t)
		p.y += sin(t * PI) * lift
		node.global_position = p, 0.0, 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _pulse_arena() -> void:
	var l := OmniLight3D.new()
	l.light_color = Color("#ff6a3c")
	l.light_energy = 8.0
	l.omni_range = 7.0
	builder.arena.add_child(l)
	l.position.y = 1.0
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 1.2)
	tw.tween_callback(l.queue_free)


# =================================================================== choix et clics

func _on_choice_requested(player: PlayerState, prompt: String, options: Array[String],
		min_n: int, max_n: int, context: Dictionary) -> void:
	_clear_space_choice()
	if str(context.get("kind", "")) == "space":
		_choice_space_ids = context.get("ids", [])
		for sid in _choice_space_ids:
			var tile: SpaceTile = builder.spaces.get(sid)
			if tile != null:
				tile.set_selectable(true)
	hud.show_choice(player, prompt, options, min_n, max_n, context)
	if autoplay:
		_auto_answer.call_deferred(options.size(), min_n, max_n)


func _auto_answer(n: int, min_n: int, max_n: int) -> void:
	if autoplay_delay > 0.0:
		await get_tree().create_timer(autoplay_delay).timeout
	else:
		await get_tree().process_frame
	var picks: Array[int] = []
	if not hud._pending:
		return
	var want := _rng.randi_range(min_n, mini(max_n, n))
	var pool: Array[int] = []
	for i in n:
		pool.append(i)
	# Évite « ← Retour » (dernière option) pour que la partie avance.
	if pool.size() > 1 and min_n == 1 and max_n == 1:
		pool.pop_back()
	pool.shuffle()
	for i in want:
		if i < pool.size():
			picks.append(pool[i])
	hud.answer(picks)


func _clear_space_choice() -> void:
	for sid in _choice_space_ids:
		var tile: SpaceTile = builder.spaces.get(sid)
		if tile != null:
			tile.set_selectable(false)
	_choice_space_ids = []


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_F2 and builder.post_material != null:
			var on: bool = builder.post_material.get_shader_parameter("enabled")
			builder.post_material.set_shader_parameter("enabled", not on)
		elif key == KEY_F3 and hud != null:
			hud.toggle_log()
	elif event is InputEventMouseMotion:
		_update_hover((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var sid := _pick_space(mb.position)
			if sid != "" and _choice_space_ids.has(sid):
				hud.answer([_choice_space_ids.find(sid)])


func _update_hover(pos: Vector2) -> void:
	var sid := _pick_space(pos)
	if sid != _hover_sid:
		if _hover_sid != "" and builder.spaces.has(_hover_sid):
			(builder.spaces[_hover_sid] as SpaceTile).set_hover(false)
		_hover_sid = sid
		if sid != "":
			(builder.spaces[sid] as SpaceTile).set_hover(true)
	if hud != null:
		hud.show_tooltip(sid, pos)


func _pick_space(pos: Vector2) -> String:
	if rig == null or rig.camera == null:
		return ""
	var from := rig.camera.project_ray_origin(pos)
	var to := from + rig.camera.project_ray_normal(pos) * 300.0
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return ""
	var col: Object = hit.collider
	if col != null and col.has_meta("space_id"):
		return str(col.get_meta("space_id"))
	return ""

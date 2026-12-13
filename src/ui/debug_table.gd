extends Control
## Table de test en 2D : sert à jouer une partie en hot-seat pour vérifier les règles.
## Volontairement sobre : la vraie présentation (plateau 3D, VFX) se branchera
## sur les mêmes signaux du moteur (Game.event) et sur un UIDecider.

const PLAYER_COLORS := [Color("#e0b341"), Color("#4fa3e0"), Color("#d0559b"), Color("#6cc070")]

var db: CardDB
var game: Game
var decider := UIDecider.new()

# Mise en place
var setup_box: VBoxContainer
var count_select: OptionButton
var rows: Array = []          # [LineEdit, OptionButton]
var setup_error: Label

# Table
var table_box: Control
var board_text: RichTextLabel
var info_text: RichTextLabel
var players_text: RichTextLabel
var log_text: RichTextLabel
var prompt_label: Label
var choices_box: HFlowContainer
var multi_selected: Array[int] = []


func _ready() -> void:
	db = CardDB.load_from()
	if db == null:
		var l := Label.new()
		l.text = "Impossible de charger data/arcane_rise_cards.json"
		add_child(l)
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#14161c")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_build_setup()
	_build_table()
	table_box.visible = false
	decider.requested.connect(_on_choice_requested)


# =================================================================== mise en place

func _build_setup() -> void:
	setup_box = VBoxContainer.new()
	setup_box.position = Vector2(40, 40)
	setup_box.custom_minimum_size = Vector2(700, 0)
	setup_box.add_theme_constant_override("separation", 10)
	add_child(setup_box)
	var title := Label.new()
	title.text = "Arcane Rise — table de test des règles"
	title.add_theme_font_size_override("font_size", 28)
	setup_box.add_child(title)
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = "Nombre de joueurs : "
	hb.add_child(l)
	count_select = OptionButton.new()
	for n in [2, 3, 4]:
		count_select.add_item("%d joueurs" % n, n)
	count_select.item_selected.connect(func(_i): _refresh_setup_rows())
	hb.add_child(count_select)
	setup_box.add_child(hb)
	var champ_ids: Array = db.champions.keys()
	for i in 4:
		var row := HBoxContainer.new()
		var name_edit := LineEdit.new()
		name_edit.text = "Joueur %d" % (i + 1)
		name_edit.custom_minimum_size = Vector2(180, 0)
		row.add_child(name_edit)
		var ch := OptionButton.new()
		for id in champ_ids:
			var c: Dictionary = db.champions[id]
			ch.add_item("%s — %s (complexité %d)" % [c.name, c.troop_name, c.complexity])
			ch.set_item_metadata(ch.item_count - 1, id)
		ch.select((i * 2) % champ_ids.size())
		row.add_child(ch)
		setup_box.add_child(row)
		rows.append([name_edit, ch, row])
	setup_error = Label.new()
	setup_error.add_theme_color_override("font_color", Color("#ff6b6b"))
	setup_box.add_child(setup_error)
	var start := Button.new()
	start.text = "Lancer la partie"
	start.pressed.connect(_start_game)
	setup_box.add_child(start)
	_refresh_setup_rows()


func _refresh_setup_rows() -> void:
	var n := count_select.get_selected_id()
	for i in rows.size():
		rows[i][2].visible = i < n


func _start_game() -> void:
	var n := count_select.get_selected_id()
	var plist: Array = []
	for i in n:
		var ch: OptionButton = rows[i][1]
		plist.append({"name": rows[i][0].text, "champion": ch.get_item_metadata(ch.selected)})
	game = Game.new(db)
	var decs: Array[Decider] = []
	for i in n:
		decs.append(decider)
	var err := game.setup({"players": plist}, decs)
	if err != "":
		setup_error.text = err
		game.dispose()
		game = null
		return
	for i in n:
		game.state.players[i].color = PLAYER_COLORS[i]
	game.event.connect(_on_game_event)
	setup_box.visible = false
	table_box.visible = true
	_refresh()
	game.run()   # coroutine : avance à chaque réponse du joueur


# =================================================================== table

func _build_table() -> void:
	table_box = VBoxContainer.new()
	table_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	table_box.offset_left = 8
	table_box.offset_top = 8
	table_box.offset_right = -8
	table_box.offset_bottom = -8
	add_child(table_box)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_box.add_child(cols)
	board_text = _panel_text(cols, 1.1)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 1.0
	cols.add_child(mid)
	info_text = _panel_text(mid, 1.0)
	log_text = _panel_text(mid, 1.0)
	log_text.scroll_following = true
	players_text = _panel_text(cols, 1.1)

	var bottom := PanelContainer.new()
	bottom.custom_minimum_size = Vector2(0, 190)
	table_box.add_child(bottom)
	var bv := VBoxContainer.new()
	bottom.add_child(bv)
	prompt_label = Label.new()
	prompt_label.add_theme_font_size_override("font_size", 20)
	prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bv.add_child(prompt_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bv.add_child(scroll)
	choices_box = HFlowContainer.new()
	choices_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(choices_box)


func _panel_text(parent: Control, ratio: float) -> RichTextLabel:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = ratio
	parent.add_child(panel)
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.scroll_active = true
	t.add_theme_font_size_override("normal_font_size", 14)
	t.add_theme_font_size_override("bold_font_size", 14)
	panel.add_child(t)
	return t


func _on_game_event(name: String, data: Dictionary) -> void:
	if name == "log":
		log_text.append_text(str(data.text) + "\n")
	if name != "effect" and name != "log":
		_refresh()
	if name == "game_over":
		_show_game_over(data)


func _show_game_over(data: Dictionary) -> void:
	_deciding_player = null
	_refresh()
	var lines: Array[String] = []
	var rank := 1
	for i in data.ranking:
		var p := game.state.players[i]
		lines.append("%d. %s — %d PV (Hextech %d, Pièces %d, Shimmer %d, poste de garde %d)" % [
			rank, p.display_name, p.res.vp, p.res.hextech, p.res.coin, p.res.shimmer, p.troops_garrison])
		rank += 1
	var w := game.state.players[data.winner]
	prompt_label.text = "Fin de partie : %s gagne !\n%s" % [w.display_name, "\n".join(lines)]
	prompt_label.add_theme_color_override("font_color", w.color)
	for c in choices_box.get_children():
		c.queue_free()
	var again := Button.new()
	again.text = "Nouvelle partie"
	again.custom_minimum_size = Vector2(60, 40)
	again.pressed.connect(func(): get_tree().reload_current_scene())
	choices_box.add_child(again)


func _pname(i: int) -> String:
	if i < 0:
		return "—"
	var p := game.state.players[i]
	return "[color=#%s]%s[/color]" % [p.color.to_html(false), p.display_name]


func _refresh() -> void:
	if game == null:
		return
	var st := game.state
	# Plateau
	var b := "[b]PLATEAU[/b]\n"
	var zone := ""
	for sid in db.space_order:
		var s: Dictionary = db.spaces[sid]
		if s.zone != zone:
			zone = s.zone
			b += "\n[b][u]%s[/u][/b]\n" % db.zone_name(zone)
		var line := "• %s" % s.name
		if s.get("combat"):
			line += " ⚔"
		var cost: Array = s.get("cost", [])
		if not cost.is_empty():
			line += " [color=#999](%s)[/color]" % game.runner.describe(cost)
		if st.occupied.has(sid):
			line += "  ← " + ", ".join(st.occupied[sid].map(func(i): return _pname(i)))
		if st.maker_bonus.has(sid) and int(st.maker_bonus[sid]) > 0:
			line += "  [color=#7fd]+%d Hextech bonus[/color]" % st.maker_bonus[sid]
		if st.control.has(sid):
			line += "  [Contrôle : %s]" % _pname(st.control[sid])
		if st.blocked.has(sid):
			line += "  [bloqué par %s]" % _pname(st.blocked[sid])
		if sid == "le_mercenaire" and st.mercenary_holder == -1:
			line += "  (Mercenaire présent)"
		b += line + "\n"
	board_text.text = b

	# Manche, Conflit, Marché
	var t := "[b]Manche %d[/b] — phase : %s — Montre d'Ekko : %s\n" % [st.round_number, st.phase, _pname(st.first_player)]
	if st.conflict != "":
		var cf: Dictionary = db.conflicts[st.conflict]
		t += "\n[b]Conflit :[/b] %s (niveau %d) — %d carte(s) restante(s)\n" % [cf.name, cf.level, st.conflict_deck.size()]
		for k in cf.rewards.size():
			t += "  %d. %s\n" % [k + 1, game.runner.describe(cf.rewards[k])]
	t += "\n[b]Marché du Pont[/b]\n"
	for cid in st.market:
		var c := db.card(cid)
		t += "• %s (%d) — %s\n" % [c.name, c.cost, _card_text(c)]
	if not st.reserved_market.is_empty():
		t += "• Réservée par %s : %s\n" % [_pname(st.reserved_market.owner), db.card(st.reserved_market.card).name]
	t += "\n[b]Réserve[/b] : "
	var piles: Array[String] = []
	for cid in st.reserve_piles:
		piles.append("%s (%d) ×%d" % [db.card(cid).name, db.card(cid).cost, st.reserve_piles[cid]])
	t += ", ".join(piles) + "\n"
	t += "\n[b]Alliances[/b] : "
	var al: Array[String] = []
	for f in st.alliance:
		al.append("%s %s" % [db.faction_name(f), _pname(st.alliance[f])])
	t += ", ".join(al)
	if st.mercenary_holder >= 0:
		t += "\nMercenaire chez %s" % _pname(st.mercenary_holder)
	info_text.text = t

	# Joueurs
	var pt := "[b]JOUEURS[/b]\n"
	for p in st.players:
		var mark := "▶ " if st.current_player == p.index else ""
		pt += "\n%s[b]%s[/b] — %s (%s)%s\n" % [mark, _pname(p.index), p.champion.name, p.troop_name(),
			"  [i]a révélé[/i]" if p.revealed else ""]
		pt += "PV %d | Pièces %d | Hextech %d | Shimmer %d | Réputation %d | Gants de Vi %d\n" % [
			p.res.vp, p.res.coin, p.res.hextech, p.res.shimmer, p.res.reputation, p.res.sword]
		var inf: Array[String] = []
		for f in p.influence:
			inf.append("%s %d" % [db.faction_name(f), p.influence[f]])
		pt += "Influence : %s\n" % ", ".join(inf)
		pt += "Troupes : réserve %d, poste de garde %d, Conflit %d → force %d\n" % [
			p.troops_reserve, p.troops_garrison, p.troops_conflict, p.strength()]
		pt += "Agents disponibles %d/%d | Runes %d | Deck %d | Défausse %d%s\n" % [
			game.agents_available(p), p.agents_total, p.runes.size(), p.deck.size(), p.discard.size(),
			" | Siège au Conseil" if p.has_council_seat else ""]
		if not p.in_play.is_empty():
			pt += "En jeu : %s\n" % ", ".join(p.in_play.map(func(x): return db.card(x).name))
	# Main du joueur qui décide (hot-seat : chacun regarde à son tour).
	var cp := _deciding_player
	if cp != null:
		pt += "\n[b]Main de %s[/b]\n" % _pname(cp.index)
		for cid in cp.hand:
			var c := db.card(cid)
			pt += "• %s — %s\n" % [game.card_label(cid), _card_text(c)]
		if not cp.runes.is_empty():
			pt += "[b]Runes[/b] : %s\n" % ", ".join(cp.runes.map(func(x): return db.runes[x].name))
		var hook: Dictionary = cp.champion.get("passive", {}).get("hook", {})
		if hook.get("peek_deck_top", false) and not cp.deck.is_empty():
			pt += "Dessus du deck : %s\n" % db.card(cp.deck.back()).name
		if not cp.bombs.is_empty() and not cp.bombs_exploded:
			pt += "Bombes cachées : %s\n" % ", ".join(cp.bombs.map(func(f): return db.faction_name(f)))
	players_text.text = pt


func _card_text(c: Dictionary) -> String:
	var tx: Variant = c.get("text_fr", {})
	if tx is Dictionary:
		var parts: Array[String] = []
		for k in tx:
			parts.append("%s : %s" % [{"agent": "Agent", "reveal": "Révélation", "acquire": "Acquisition",
				"play": "Effet", "trashed": "Détruite"}.get(k, k), tx[k]])
		return " | ".join(parts)
	return str(tx)


# =================================================================== choix

var _deciding_player: PlayerState = null


func _on_choice_requested(player: PlayerState, prompt: String, options: Array[String],
		min_n: int, max_n: int, _context: Dictionary) -> void:
	_deciding_player = player
	_refresh()
	prompt_label.text = "%s — %s" % [player.display_name, prompt]
	prompt_label.add_theme_color_override("font_color", player.color)
	for c in choices_box.get_children():
		c.queue_free()
	multi_selected.clear()
	var multi := max_n > 1
	for i in options.size():
		var btn := Button.new()
		btn.text = options[i]
		btn.custom_minimum_size = Vector2(60, 40)
		btn.add_theme_font_size_override("font_size", 16)
		if multi:
			btn.toggle_mode = true
			btn.toggled.connect(func(on): _toggle(i, on))
		else:
			btn.pressed.connect(func(): _answer([i]))
		choices_box.add_child(btn)
	if multi:
		var ok := Button.new()
		ok.text = "Valider (%d à %d)" % [min_n, max_n]
		ok.pressed.connect(func():
			if multi_selected.size() >= min_n and multi_selected.size() <= max_n:
				_answer(multi_selected.duplicate()))
		choices_box.add_child(ok)


func _toggle(i: int, on: bool) -> void:
	if on and not multi_selected.has(i):
		multi_selected.append(i)
	elif not on:
		multi_selected.erase(i)


func _answer(indices: Array[int]) -> void:
	for c in choices_box.get_children():
		c.queue_free()
	prompt_label.text = ""
	decider.answer(indices)

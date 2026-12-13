class_name BoardHud
extends CanvasLayer
## Interface 2D posée sur le plateau 3D : mise en place, bandeau de manche,
## joueurs et ressources, Marché du Pont, journal, main du joueur, choix.
## Style : panneaux sombres bordés d'or (Piltover) avec accents hextech.

signal start_requested(players: Array)
signal answered(indices: Array[int])
signal debug_table_requested

var db: CardDB
var game: Game
var theme_res: Theme

var setup_panel: PanelContainer
var count_select: OptionButton
var rows: Array = []
var setup_error: Label

var top_label: RichTextLabel
var players_label: RichTextLabel
var market_label: RichTextLabel
var log_label: RichTextLabel
var log_panel: PanelContainer
var bottom: PanelContainer
var prompt_label: Label
var choices_box: HFlowContainer
var hand_box: HBoxContainer
var tooltip: PanelContainer
var tooltip_label: RichTextLabel
var banner: Label
var help_label: Label
var game_ui: Control

var deciding: PlayerState = null
var _request_kind := ""
var _request_ids: Array = []
var _multi_selected: Array[int] = []
var _pending := false


func _init(card_db: CardDB) -> void:
	db = card_db
	layer = 10


func _ready() -> void:
	theme_res = _make_theme()
	game_ui = Control.new()
	game_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	game_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_ui.theme = theme_res
	add_child(game_ui)
	_build_game_ui()
	game_ui.visible = false
	_build_setup()


# =================================================================== thème

func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.05, 0.04, 0.07, 0.86)
	panel.border_color = Color("#c9a14a")
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(3)
	panel.set_content_margin_all(10)
	panel.shadow_color = Color(0, 0, 0, 0.5)
	panel.shadow_size = 8
	t.set_stylebox("panel", "PanelContainer", panel)
	var btn := StyleBoxFlat.new()
	btn.bg_color = Color("#14262b")
	btn.border_color = Color("#c9a14a")
	btn.set_border_width_all(1)
	btn.border_width_bottom = 3
	btn.set_corner_radius_all(2)
	btn.set_content_margin_all(8)
	var hover := btn.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#1f4a52")
	hover.border_color = Color("#ffd884")
	var pressed := btn.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#2f6f6a")
	pressed.border_color = Color("#45d6ff")
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color("#f3e6c8"))
	t.set_color("font_hover_color", "Button", Color("#ffffff"))
	t.set_color("font_pressed_color", "Button", Color("#ffffff"))
	t.set_color("font_color", "Label", Color("#f3e6c8"))
	t.set_color("default_color", "RichTextLabel", Color("#efe2c4"))
	return t


# =================================================================== mise en place

func _build_setup() -> void:
	setup_panel = PanelContainer.new()
	setup_panel.theme = theme_res
	setup_panel.set_anchors_preset(Control.PRESET_CENTER)
	setup_panel.custom_minimum_size = Vector2(720, 0)
	setup_panel.position = Vector2(-360, -230)
	add_child(setup_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	setup_panel.add_child(box)
	var title := Label.new()
	title.text = "ARCANE RISE"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color("#ffd884"))
	title.add_theme_color_override("font_outline_color", Color("#2a1030"))
	title.add_theme_constant_override("outline_size", 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := Label.new()
	sub.text = "Piltover en haut, Zaun en bas. Choisissez vos Champions."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = "Nombre de joueurs : "
	hb.add_child(l)
	count_select = OptionButton.new()
	for n in [2, 3, 4]:
		count_select.add_item("%d joueurs" % n, n)
	count_select.select(1)
	count_select.item_selected.connect(func(_i: int) -> void: _refresh_setup_rows())
	hb.add_child(count_select)
	box.add_child(hb)
	# Un Champion de chaque camp par défaut, pour respecter la règle « un camp par joueur ».
	var by_camp := {}
	for id in db.champions:
		var camp: String = db.champions[id].camp
		if not by_camp.has(camp):
			by_camp[camp] = []
		by_camp[camp].append(id)
	var camps: Array = by_camp.keys()
	var champ_ids: Array = db.champions.keys()
	for i in 4:
		var row := HBoxContainer.new()
		var name_edit := LineEdit.new()
		name_edit.text = "Joueur %d" % (i + 1)
		name_edit.custom_minimum_size = Vector2(170, 0)
		row.add_child(name_edit)
		var swatch := ColorRect.new()
		swatch.color = ArcaneStyle.PLAYER_COLORS[i]
		swatch.custom_minimum_size = Vector2(18, 18)
		row.add_child(swatch)
		var ch := OptionButton.new()
		ch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for id in champ_ids:
			var c: Dictionary = db.champions[id]
			ch.add_item("%s — %s (complexité %d)" % [c.name, c.troop_name, c.complexity])
			ch.set_item_metadata(ch.item_count - 1, id)
		var want: String = by_camp[camps[i % camps.size()]][0]
		ch.select(champ_ids.find(want))
		row.add_child(ch)
		box.add_child(row)
		rows.append([name_edit, ch, row])
	setup_error = Label.new()
	setup_error.add_theme_color_override("font_color", Color("#ff6b6b"))
	box.add_child(setup_error)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	var start := Button.new()
	start.text = "Lancer la partie"
	start.custom_minimum_size = Vector2(220, 46)
	start.pressed.connect(_on_start)
	buttons.add_child(start)
	var dbg := Button.new()
	dbg.text = "Table de test 2D"
	dbg.custom_minimum_size = Vector2(180, 46)
	dbg.pressed.connect(func() -> void: debug_table_requested.emit())
	buttons.add_child(dbg)
	box.add_child(buttons)
	_refresh_setup_rows()


func _refresh_setup_rows() -> void:
	var n := count_select.get_selected_id()
	for i in rows.size():
		(rows[i][2] as Control).visible = i < n


func _on_start() -> void:
	var n := count_select.get_selected_id()
	var plist: Array = []
	for i in n:
		var ch: OptionButton = rows[i][1]
		var name_edit: LineEdit = rows[i][0]
		plist.append({"name": name_edit.text, "champion": ch.get_item_metadata(ch.selected)})
	start_requested.emit(plist)


func show_setup_error(text: String) -> void:
	setup_error.text = text


func start(g: Game) -> void:
	game = g
	setup_panel.visible = false
	game_ui.visible = true
	refresh()


# =================================================================== interface de jeu

func _build_game_ui() -> void:
	# Bandeau du haut : manche, phase, Conflit.
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 330
	top.offset_right = -330
	top.offset_top = 8
	game_ui.add_child(top)
	top_label = _rich(top)
	top_label.fit_content = true
	top_label.scroll_active = false

	# Joueurs, à gauche.
	var left := PanelContainer.new()
	left.position = Vector2(8, 8)
	left.custom_minimum_size = Vector2(300, 0)
	game_ui.add_child(left)
	players_label = _rich(left)
	players_label.fit_content = true
	players_label.scroll_active = false

	# Marché du Pont et journal, à droite.
	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.offset_left = -322
	right.offset_right = -8
	right.offset_top = 8
	right.custom_minimum_size = Vector2(314, 0)
	game_ui.add_child(right)
	var mp := PanelContainer.new()
	mp.tooltip_text = ""
	right.add_child(mp)
	market_label = _rich(mp)
	market_label.fit_content = true
	market_label.scroll_active = false
	log_panel = PanelContainer.new()
	log_panel.custom_minimum_size = Vector2(0, 150)
	right.add_child(log_panel)
	log_label = _rich(log_panel)
	log_label.scroll_following = true
	log_label.add_theme_font_size_override("normal_font_size", 12)

	# Bas : consigne, choix, main.
	bottom = PanelContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 8
	bottom.offset_right = -8
	bottom.offset_top = -262
	bottom.offset_bottom = -8
	game_ui.add_child(bottom)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bottom.add_child(bv)
	prompt_label = Label.new()
	prompt_label.add_theme_font_size_override("font_size", 19)
	prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bv.add_child(prompt_label)
	var cs := ScrollContainer.new()
	cs.custom_minimum_size = Vector2(0, 46)
	cs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bv.add_child(cs)
	choices_box = HFlowContainer.new()
	choices_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cs.add_child(choices_box)
	var hs := ScrollContainer.new()
	hs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hs.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bv.add_child(hs)
	hand_box = HBoxContainer.new()
	hand_box.add_theme_constant_override("separation", 8)
	hs.add_child(hand_box)

	# Infobulle d'emplacement.
	tooltip = PanelContainer.new()
	tooltip.custom_minimum_size = Vector2(300, 0)
	tooltip.visible = false
	tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_ui.add_child(tooltip)
	tooltip_label = _rich(tooltip)
	tooltip_label.fit_content = true
	tooltip_label.scroll_active = false
	tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Grand titre de phase, au centre.
	banner = Label.new()
	banner.set_anchors_preset(Control.PRESET_CENTER)
	banner.position = Vector2(-500, -150)
	banner.custom_minimum_size = Vector2(1000, 80)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 54)
	banner.add_theme_color_override("font_color", Color("#ffd884"))
	banner.add_theme_color_override("font_outline_color", Color("#1a0820"))
	banner.add_theme_constant_override("outline_size", 14)
	banner.modulate.a = 0.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_ui.add_child(banner)

	help_label = Label.new()
	help_label.text = "Clic droit : tourner · Molette : zoom · ZQSD / clic milieu : déplacer · 1-4 : vues · F2 : peinture · F3 : journal"
	help_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help_label.position = Vector2(12, -290)
	help_label.add_theme_font_size_override("font_size", 12)
	help_label.modulate = Color(1, 1, 1, 0.65)
	game_ui.add_child(help_label)


func _rich(parent: Control) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.custom_minimum_size = Vector2(0, 20)
	r.add_theme_font_size_override("normal_font_size", 13)
	r.add_theme_font_size_override("bold_font_size", 14)
	parent.add_child(r)
	return r


func toggle_log() -> void:
	log_panel.visible = not log_panel.visible


func add_log(text: String) -> void:
	log_label.append_text(text + "\n")


func show_banner(text: String) -> void:
	banner.text = text
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.25)
	tw.tween_interval(1.1)
	tw.tween_property(banner, "modulate:a", 0.0, 0.6)


func show_tooltip(sid: String, at: Vector2) -> void:
	if sid == "" or game == null:
		tooltip.visible = false
		return
	var s: Dictionary = db.spaces[sid]
	var t := "[b][color=#%s]%s[/color][/b]  [color=#999](%s)[/color]\n" % [
		ArcaneStyle.zone_color(s.zone).lightened(0.3).to_html(false), s.name, db.zone_name(s.zone)]
	var cost: Array = s.get("cost", [])
	if not cost.is_empty():
		t += "Coût : %s\n" % game.runner.describe(cost)
	if s.get("combat"):
		t += "[color=#ff7b6b]Emplacement de Combat[/color]\n"
	t += str(s.get("text_fr", ""))
	var st := game.state
	if st.occupied.has(sid):
		t += "\nAgents : " + ", ".join((st.occupied[sid] as Array).map(func(i: int) -> String: return _pname(i)))
	tooltip_label.text = t
	tooltip.visible = true
	tooltip.position = at + Vector2(18, 18)
	var vp := get_viewport().get_visible_rect().size
	tooltip.position.x = minf(tooltip.position.x, vp.x - 320)
	tooltip.position.y = minf(tooltip.position.y, vp.y - 420)


# =================================================================== rafraîchissement

func _pname(i: int) -> String:
	if i < 0 or game == null:
		return "—"
	var p := game.state.players[i]
	return "[color=#%s]%s[/color]" % [p.color.to_html(false), p.display_name]


func refresh() -> void:
	if game == null:
		return
	var st := game.state
	var phases := {"setup": "Mise en place", "round_start": "Début de manche", "turns": "Tours des joueurs",
		"combat": "Combat", "surcharge": "Surcharge", "recall": "Rappel", "game_over": "Fin de partie"}
	var t := "[center][b]Manche %d[/b] · %s · Montre d'Ekko : %s" % [st.round_number,
		phases.get(st.phase, st.phase), _pname(st.first_player)]
	if st.conflict != "":
		var cf: Dictionary = db.conflicts[st.conflict]
		t += "\n[color=#ff9a7a][b]Conflit : %s[/b][/color] (niveau %d, encore %d)  " % [cf.name, cf.level, st.conflict_deck.size()]
		var rw: Array[String] = []
		for k in (cf.rewards as Array).size():
			rw.append("%d. %s" % [k + 1, game.runner.describe(cf.rewards[k])])
		t += "[color=#cfc2a4]%s[/color]" % "   ".join(rw)
	top_label.text = t + "[/center]"

	var pt := ""
	for p in st.players:
		var mark := "▶ " if st.current_player == p.index else ""
		pt += "%s[b]%s[/b] [color=#aaa]%s[/color]%s\n" % [mark, _pname(p.index), p.champion.name,
			"  [i](révélé)[/i]" if p.revealed else ""]
		pt += "[color=#ffd884]PV %d[/color]  [color=#e8c15a]● %d[/color] Pièces  [color=#45d6ff]◆ %d[/color] Hextech  [color=#c27bff]● %d[/color] Shimmer\n" % [
			p.res.vp, p.res.coin, p.res.hextech, p.res.shimmer]
		pt += "Réputation %d · Gants %d · Force %d\n" % [p.res.reputation, p.res.sword, p.strength()]
		pt += "[color=#999]Agents %d/%d · Runes %d · Deck %d · Défausse %d%s[/color]\n\n" % [
			game.agents_available(p), p.agents_total, p.runes.size(), p.deck.size(), p.discard.size(),
			" · Siège" if p.has_council_seat else ""]
	players_label.text = pt.strip_edges()

	var m := "[b][color=#ffd884]Marché du Pont[/color][/b]\n"
	for cid in st.market:
		var c := db.card(cid)
		var tip := card_text(c).replace("\"", "'").replace("\n", " — ")
		m += "[hint=\"%s\"]• %s [color=#ffd884](%d)[/color][/hint]\n" % [tip, c.name, c.cost]
	if not st.reserved_market.is_empty():
		m += "Réservée par %s : %s\n" % [_pname(st.reserved_market.owner), db.card(st.reserved_market.card).name]
	market_label.text = m.strip_edges()
	_refresh_hand()


func card_text(c: Dictionary) -> String:
	var tx: Variant = c.get("text_fr", {})
	if tx is Dictionary:
		var parts: Array[String] = []
		var names := {"agent": "Agent", "reveal": "Révélation", "acquire": "Acquisition", "play": "Effet", "trashed": "Détruite"}
		for k in tx:
			parts.append("%s : %s" % [names.get(k, k), tx[k]])
		return "\n".join(parts)
	return str(tx)


func _refresh_hand() -> void:
	for c in hand_box.get_children():
		c.queue_free()
	if deciding == null:
		_fit_bottom()
		return
	for cid in deciding.hand:
		hand_box.add_child(_card_widget(cid))
	_fit_bottom()


## Le panneau du bas ne prend de la place que s'il y a une main à montrer.
func _fit_bottom() -> void:
	var has_hand := deciding != null and not deciding.hand.is_empty()
	bottom.offset_top = -262 if has_hand else -112
	help_label.position.y = get_viewport().get_visible_rect().size.y + bottom.offset_top - 22


func _card_widget(cid: String) -> Control:
	var c := db.card(cid)
	var playable := _request_kind == "card" and _request_ids.has(cid)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(176, 150)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1b1420") if not playable else Color("#14313a")
	sb.border_color = Color("#c9a14a") if not playable else Color("#45d6ff")
	sb.set_border_width_all(2 if not playable else 3)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", 12)
	r.add_theme_font_size_override("bold_font_size", 14)
	var icons: Array = c.get("agent_icons", [])
	var icon_txt := ""
	if not icons.is_empty():
		icon_txt = "[color=#9ad]%s[/color]\n" % " · ".join(icons.map(func(z: String) -> String: return db.zone_name(z)))
	r.text = "[b]%s[/b]\n%s%s" % [c.name, icon_txt, card_text(c)]
	panel.add_child(r)
	if playable:
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
					and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				answer([_request_ids.find(cid)]))
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return panel


# =================================================================== choix

func show_choice(player: PlayerState, prompt: String, options: Array[String], min_n: int, max_n: int,
		context: Dictionary) -> void:
	deciding = player
	_pending = true
	_request_kind = str(context.get("kind", ""))
	_request_ids = context.get("ids", [])
	refresh()
	prompt_label.text = "%s — %s" % [player.display_name, prompt]
	prompt_label.add_theme_color_override("font_color", player.color.lightened(0.25))
	for c in choices_box.get_children():
		c.queue_free()
	_multi_selected.clear()
	var multi := max_n > 1
	for i in options.size():
		var btn := Button.new()
		btn.text = options[i]
		btn.custom_minimum_size = Vector2(60, 38)
		if multi:
			btn.toggle_mode = true
			btn.toggled.connect(func(on: bool) -> void: _toggle(i, on))
		else:
			btn.pressed.connect(func() -> void: answer([i]))
		choices_box.add_child(btn)
	if multi:
		var ok := Button.new()
		ok.text = "Valider (%d à %d)" % [min_n, max_n]
		ok.pressed.connect(func() -> void:
			if _multi_selected.size() >= min_n and _multi_selected.size() <= max_n:
				answer(_multi_selected.duplicate()))
		choices_box.add_child(ok)


func _toggle(i: int, on: bool) -> void:
	if on and not _multi_selected.has(i):
		_multi_selected.append(i)
	elif not on:
		_multi_selected.erase(i)


func answer(indices: Array[int]) -> void:
	if not _pending:
		return
	_pending = false
	_request_kind = ""
	_request_ids = []
	for c in choices_box.get_children():
		c.queue_free()
	prompt_label.text = ""
	answered.emit(indices)


func show_game_over(data: Dictionary) -> void:
	deciding = null
	refresh()
	var lines: Array[String] = []
	var rank := 1
	for i in data.ranking:
		var p := game.state.players[i]
		lines.append("%d. %s — %d PV" % [rank, p.display_name, p.res.vp])
		rank += 1
	var w := game.state.players[data.winner]
	prompt_label.text = "%s remporte la partie !   %s" % [w.display_name, "   ".join(lines)]
	prompt_label.add_theme_color_override("font_color", w.color)
	show_banner("%s l'emporte" % w.display_name)
	for c in choices_box.get_children():
		c.queue_free()
	var again := Button.new()
	again.text = "Nouvelle partie"
	again.custom_minimum_size = Vector2(160, 40)
	again.pressed.connect(func() -> void: get_tree().reload_current_scene())
	choices_box.add_child(again)

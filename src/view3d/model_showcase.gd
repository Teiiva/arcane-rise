extends Node3D
## Vitrine des modèles sculptés (assets/models) sous le rendu peint du plateau :
## tours de Piltover, coupelles d'emplacement par zone, figurines d'Agent par joueur.
## Lancer : godot scenes/vitrine_modeles.tscn [-- --capture=x.png --wait=4]

var _capture_path := ""
var _capture_wait := 4.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="):
			_capture_path = a.get_slice("=", 1)
		elif a.begins_with("--wait="):
			_capture_wait = float(a.get_slice("=", 1))
	_build_stage()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	# Tours.
	for i in 2:
		var t := ModelLibrary.instance("piltover_tower_dome" if i == 0 else "piltover_tower_spire")
		t.scale = Vector3.ONE * 0.62
		t.position = Vector3(-3.9 + i * 7.8, 0, -2.6)
		t.rotation.y = 0.3 if i == 0 else -0.3
		add_child(t)
	# Hexgate, cuves et baraques au fond.
	var hg := ModelLibrary.instance("hexgate")
	hg.position = Vector3(0, 3.1, -3.4)
	hg.scale = Vector3.ONE * 0.8
	add_child(hg)
	for k in 2:
		var v := ModelLibrary.instance("chem_vat", {"chem_glass": ArcaneStyle.glow(
			[ArcaneStyle.CHEM_GREEN, ArcaneStyle.SHIMMER][k].darkened(0.2), 1.4)})
		v.position = Vector3(-5.6 + k * 11.2, 0, -0.6)
		add_child(v)
	for k in 2:
		var sh := ModelLibrary.instance("zaun_shack", {"roof_tin": ArcaneStyle.toon(Color("#c2582e"))})
		sh.position = Vector3(-5.2 + k * 10.4, 0, 1.6)
		sh.scale = Vector3.ONE * 1.3
		add_child(sh)
	# Coupelles des zones, avec un Agent dans certaines.
	var zones := ["council", "academy", "black_rose", "zaun", "smuggling"]
	for i in zones.size():
		var tile := SpaceTile.new()
		add_child(tile)
		tile.setup("vitrine_%d" % i, {"zone": zones[i], "name": "", "combat": i == 3}, "")
		tile.position = Vector3(-3.2 + i * 1.6, 0, 0.2)
		if i % 2 == 0:
			var ag := Pieces.agent(ArcaneStyle.PLAYER_COLORS[(i / 2) % 4])
			ag.position = tile.agent_slot(0)
			add_child(ag)
	# Figurines des quatre joueurs, au premier plan.
	for k in 4:
		var ag := Pieces.agent(ArcaneStyle.PLAYER_COLORS[k])
		ag.scale = Vector3.ONE * 1.4
		ag.position = Vector3(-1.5 + k * 1.0, 0, 2.3)
		ag.rotation.y = rng.randf_range(-0.5, 0.5)
		add_child(ag)
	if _capture_path != "":
		_capture.call_deferred()


func _build_stage() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#20150f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a4acc8")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.08
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_hdr_threshold = 1.05
	env.ssao_enabled = true
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#fff0dc")
	sun.light_energy = 1.45
	sun.rotation_degrees = Vector3(-34, -150, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("#8fb0e8")
	fill.light_energy = 0.6
	fill.rotation_degrees = Vector3(-45, 30, 0)
	add_child(fill)
	var floor_mi := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(20, 0.2, 12)
	floor_mi.mesh = pm
	floor_mi.position = Vector3(0, -0.1, 0)
	floor_mi.material_override = ArcaneStyle.toon(ArcaneStyle.WOOD, {"dark": ArcaneStyle.WOOD_DARK, "brush": 0.5, "spec": 0.0})
	add_child(floor_mi)
	var cam := Camera3D.new()
	cam.fov = 40
	cam.position = Vector3(0, 4.4, 10.5)
	add_child(cam)
	cam.look_at(Vector3(0, 1.3, 0))
	cam.current = true
	BoardBuilder.new(null).attach_post(cam)


func _capture() -> void:
	await get_tree().create_timer(_capture_wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_capture_path)
	print("Capture : ", _capture_path)
	get_tree().quit()

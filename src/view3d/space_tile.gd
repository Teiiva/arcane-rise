class_name SpaceTile
extends Node3D
## Un emplacement du plateau : dalle hexagonale peinte, nom, coût, place pour les Agents,
## le drapeau de Contrôle, les cristaux de Surcharge et le sceau de blocage.

signal clicked(space_id: String)
signal hovered(space_id: String, on: bool)

const RADIUS := 1.15

var space_id: String = ""
var data: Dictionary = {}
var zone_color: Color = Color.WHITE
var plate_mat: ShaderMaterial
var rim_mat: StandardMaterial3D
var selectable := false
var _hover := false
var _crystals: Node3D
var _flag: Node3D
var _seal: Node3D


func setup(sid: String, space: Dictionary, cost_text: String) -> void:
	space_id = sid
	data = space
	name = sid
	zone_color = ArcaneStyle.zone_color(space.zone)

	# Socle : pierre ou métal selon la ville, puis dalle de couleur de zone.
	var is_zaun: bool = space.zone in ["zaun", "chem_barons", "smuggling"]
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = RADIUS + 0.12
	bm.bottom_radius = RADIUS + 0.22
	bm.height = 0.28
	bm.radial_segments = 6
	base.mesh = bm
	base.position.y = 0.14
	base.material_override = ArcaneStyle.toon(ArcaneStyle.IRON if is_zaun else ArcaneStyle.IVORY_DARK,
		{"brush": 0.5})
	add_child(base)

	var plate := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = RADIUS
	pm.bottom_radius = RADIUS
	pm.height = 0.12
	pm.radial_segments = 6
	plate.mesh = pm
	plate.position.y = 0.33
	var plate_color: Color = zone_color.darkened(0.62 if is_zaun else 0.5).lerp(ArcaneStyle.RUST_DARK if is_zaun else ArcaneStyle.IVORY, 0.35)
	plate_mat = ArcaneStyle.toon(plate_color, {"brush": 0.55, "dark": plate_color.darkened(0.4),
		"emission": zone_color, "emission_energy": 0.05})
	plate.material_override = plate_mat
	add_child(plate)

	# Liseré lumineux de la couleur de la zone.
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = RADIUS - 0.04
	tm.outer_radius = RADIUS + 0.03
	tm.rings = 6
	tm.ring_segments = 4
	rim.mesh = tm
	rim.position.y = 0.39
	rim.rotation.y = PI / 6.0
	rim_mat = ArcaneStyle.glow(zone_color, 1.2)
	rim.material_override = rim_mat
	add_child(rim)

	# Marque de Combat : losange rouge.
	if space.get("combat"):
		var gem := MeshInstance3D.new()
		var gm := PrismMesh.new()
		gm.size = Vector3(0.22, 0.3, 0.08)
		gem.mesh = gm
		gem.position = Vector3(-RADIUS * 0.62, 0.55, -RADIUS * 0.35)
		gem.material_override = ArcaneStyle.glow(Color("#ff3b3b"), 2.5)
		add_child(gem)

	# Textes posés sur la dalle.
	var title := Label3D.new()
	title.text = space.name
	title.font_size = 44
	title.pixel_size = 0.006
	title.outline_size = 14
	title.outline_modulate = Color(0.05, 0.03, 0.06)
	title.modulate = Color(1.0, 0.95, 0.85)
	title.width = 330
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.rotation.x = -PI / 2.0
	title.position = Vector3(0, 0.41, 0.48)
	title.double_sided = false
	add_child(title)
	if cost_text != "":
		var cost := Label3D.new()
		cost.text = cost_text
		cost.font_size = 34
		cost.pixel_size = 0.006
		cost.outline_size = 10
		cost.outline_modulate = Color(0.05, 0.03, 0.06)
		cost.modulate = zone_color.lightened(0.4)
		cost.rotation.x = -PI / 2.0
		cost.position = Vector3(0, 0.41, -0.62)
		add_child(cost)

	# Zone de clic.
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = RADIUS + 0.1
	cyl.height = 0.6
	shape.shape = cyl
	shape.position.y = 0.3
	body.add_child(shape)
	body.input_ray_pickable = true
	body.set_meta("space_id", sid)
	add_child(body)

	_crystals = Node3D.new()
	_crystals.position = Vector3(RADIUS * 0.55, 0.4, -RADIUS * 0.3)
	add_child(_crystals)


## Position d'un Agent sur la dalle (jusqu'à 4).
func agent_slot(i: int) -> Vector3:
	var offsets := [Vector3(-0.42, 0, -0.08), Vector3(0.42, 0, -0.08), Vector3(0, 0, -0.45), Vector3(0, 0, 0.3)]
	return global_transform * (Vector3(0, 0.4, 0) + offsets[i % 4])


func set_selectable(on: bool) -> void:
	selectable = on
	_update_highlight()


func set_hover(on: bool) -> void:
	_hover = on
	_update_highlight()


func _update_highlight() -> void:
	var h := 0.0
	if selectable:
		h = 1.0 if _hover else 0.55
	elif _hover:
		h = 0.15
	plate_mat.set_shader_parameter("highlight", h)
	plate_mat.set_shader_parameter("highlight_color", zone_color.lightened(0.3) if selectable else Color(1, 1, 1))
	rim_mat.emission_energy_multiplier = 4.0 if selectable else 1.2


## Petit éclat quand un Agent arrive.
func flash() -> void:
	var tw := create_tween()
	rim_mat.emission_energy_multiplier = 9.0
	tw.tween_property(rim_mat, "emission_energy_multiplier", 4.0 if selectable else 1.2, 0.6)


## Cristaux d'Hextech accumulés par la Surcharge.
func set_crystals(n: int) -> void:
	for c in _crystals.get_children():
		c.queue_free()
	for i in n:
		var m := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.14, 0.32, 0.14)
		m.mesh = pm
		m.position = Vector3((i % 3) * 0.16, 0.16, floorf(i / 3.0) * 0.16)
		m.rotation.y = i * 0.7
		m.material_override = ArcaneStyle.glow(ArcaneStyle.HEX_BLUE, 3.0)
		_crystals.add_child(m)


## Drapeau de Contrôle (couleur du joueur), -1 pour l'enlever.
func set_control(color: Variant) -> void:
	if _flag != null:
		_flag.queue_free()
		_flag = null
	if color == null:
		return
	_flag = Node3D.new()
	_flag.position = Vector3(RADIUS * 0.7, 0.4, 0.15)
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.03
	cm.height = 0.9
	pole.mesh = cm
	pole.position.y = 0.45
	pole.material_override = ArcaneStyle.toon(ArcaneStyle.GOLD, {"spec": 0.8})
	_flag.add_child(pole)
	var cloth := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.36, 0.24, 0.02)
	cloth.mesh = bm
	cloth.position = Vector3(0.19, 0.76, 0)
	cloth.material_override = ArcaneStyle.pawn(color)
	_flag.add_child(cloth)
	add_child(_flag)
	_flag.scale = Vector3(0.01, 0.01, 0.01)
	create_tween().tween_property(_flag, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Sceau de blocage (couleur du joueur qui bloque).
func set_blocked(color: Variant) -> void:
	if _seal != null:
		_seal.queue_free()
		_seal = null
	if color == null:
		return
	_seal = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.3
	tm.outer_radius = 0.4
	(_seal as MeshInstance3D).mesh = tm
	_seal.position = Vector3(0, 0.75, 0)
	(_seal as MeshInstance3D).material_override = ArcaneStyle.glow(color, 2.5)
	add_child(_seal)

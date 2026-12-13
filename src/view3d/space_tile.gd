class_name SpaceTile
extends Node3D
## Un emplacement du plateau, façon pièce de diorama : une coupelle à bord doré qui reçoit
## les Agents, avec sur sa face avant un blason aux couleurs de la zone portant son emblème.
## Devant : le nom gravé et le coût. Gère la surbrillance cliquable, le drapeau de Contrôle,
## les cristaux de Surcharge et le sceau de blocage.

signal clicked(space_id: String)
signal hovered(space_id: String, on: bool)

const CUP_R := 0.62
const CUP_H := 0.5
const CUP_FLOOR := 0.62   # hauteur du fond de la coupelle, socle compris

var space_id: String = ""
var data: Dictionary = {}
var zone_color: Color = Color.WHITE
var body_mat: ShaderMaterial
var glow_mat: StandardMaterial3D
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
	var gold := ArcaneStyle.gold_metal()

	# Socle carré de pierre, puis la coupelle.
	var plinth := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(1.5, 0.12, 2.0)
	plinth.mesh = pb
	plinth.position = Vector3(0, 0.06, 0.3)
	plinth.material_override = ArcaneStyle.toon(ArcaneStyle.STONE, {"dark": ArcaneStyle.STONE.darkened(0.35), "brush": 0.3})
	add_child(plinth)

	body_mat = ArcaneStyle.toon(zone_color.darkened(0.25), {"dark": zone_color.darkened(0.6), "brush": 0.35,
		"spec": 0.35, "rim_strength": 1.0})
	var field_mat := ArcaneStyle.toon(zone_color.darkened(0.15), {"brush": 0.25, "dark": zone_color.darkened(0.5)})
	var shield: Node3D
	if ModelLibrary.has("space_cup"):
		# Coupelle sculptée (Blender) : pied mouluré, corps galbé, lèvre dorée, écu en blason.
		var cup := ModelLibrary.instance("space_cup", {"cup_body": body_mat, "shield_field": field_mat})
		cup.position.y = 0.12
		add_child(cup)
		shield = Node3D.new()
		shield.position = Vector3(0, 0.12 + 0.33, 0.66)
		add_child(shield)
	else:
		var body := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = CUP_R
		cm.bottom_radius = CUP_R * 0.92
		cm.height = CUP_H
		cm.radial_segments = 20
		body.mesh = cm
		body.position.y = 0.12 + CUP_H * 0.5
		body.material_override = body_mat
		add_child(body)

		var rim := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = CUP_R - 0.08
		tm.outer_radius = CUP_R + 0.05
		tm.rings = 24
		tm.ring_segments = 8
		rim.mesh = tm
		rim.position.y = 0.12 + CUP_H
		rim.material_override = gold
		add_child(rim)

		var inner := MeshInstance3D.new()
		var im := CylinderMesh.new()
		im.top_radius = CUP_R - 0.06
		im.bottom_radius = CUP_R - 0.06
		im.height = 0.02
		im.radial_segments = 20
		inner.mesh = im
		inner.position.y = 0.12 + CUP_H - 0.04
		inner.material_override = ArcaneStyle.toon(Color("#1a1418"), {"brush": 0.2})
		add_child(inner)

		shield = Node3D.new()
		shield.position = Vector3(0, 0.12 + CUP_H * 0.5, CUP_R + 0.03)
		add_child(shield)
		var frame := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.62, 0.48, 0.04)
		frame.mesh = fm
		frame.material_override = gold
		shield.add_child(frame)
		var point := MeshInstance3D.new()
		var ptm := PrismMesh.new()
		ptm.size = Vector3(0.62, 0.22, 0.04)
		point.mesh = ptm
		point.rotation.z = PI
		point.position.y = -0.35
		point.material_override = gold
		shield.add_child(point)
		var field := MeshInstance3D.new()
		var fim := BoxMesh.new()
		fim.size = Vector3(0.52, 0.4, 0.05)
		field.mesh = fim
		field.position = Vector3(0, 0.0, 0.005)
		field.material_override = field_mat
		shield.add_child(field)
	# Lueur de surbrillance : anneau lumineux posé sur le bord, éteint par défaut.
	var halo := MeshInstance3D.new()
	var hm := TorusMesh.new()
	hm.inner_radius = CUP_R + 0.02
	hm.outer_radius = CUP_R + 0.1
	hm.rings = 24
	hm.ring_segments = 4
	halo.mesh = hm
	halo.position.y = 0.13
	glow_mat = ArcaneStyle.glow(zone_color.lightened(0.3), 0.0)
	halo.material_override = glow_mat
	add_child(halo)

	# Emblème de la zone sur l'écu.
	var emb := Emblems.build(str(space.zone), gold)
	emb.scale = Vector3.ONE * 0.36
	emb.position = Vector3(0, 0.0, 0.05)
	shield.add_child(emb)

	# Marque de Combat : petits Gants croisés rouges à gauche de la coupelle.
	if space.get("combat"):
		var gem := MeshInstance3D.new()
		var gm := PrismMesh.new()
		gm.size = Vector3(0.18, 0.24, 0.08)
		gem.mesh = gm
		gem.position = Vector3(-0.72, 0.3, 0.55)
		gem.material_override = ArcaneStyle.glow(Color("#ff4a3a"), 2.2)
		add_child(gem)

	var title := Label3D.new()
	title.text = space.name
	title.font_size = 40
	title.pixel_size = 0.0058
	title.outline_size = 12
	title.outline_modulate = Color(0.06, 0.04, 0.05)
	title.modulate = Color("#ffe6b0")
	title.width = 270
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.rotation.x = -PI / 2.0 + 0.35
	title.position = Vector3(0, 0.14, 0.86)
	add_child(title)
	if cost_text != "":
		var cost := Label3D.new()
		cost.text = cost_text
		cost.font_size = 34
		cost.pixel_size = 0.0055
		cost.outline_size = 10
		cost.outline_modulate = Color(0.06, 0.04, 0.05)
		cost.modulate = zone_color.lightened(0.55)
		cost.rotation.x = -PI / 2.0 + 0.35
		cost.position = Vector3(0.0, 0.14, 1.28)
		add_child(cost)

	# Zone de clic : la coupelle et son socle.
	var bodyc := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 1.0, 1.8)
	shape.shape = box
	shape.position = Vector3(0, 0.5, 0.15)
	bodyc.add_child(shape)
	bodyc.set_meta("space_id", sid)
	add_child(bodyc)

	_crystals = Node3D.new()
	_crystals.position = Vector3(0.58, 0.12, 0.6)
	add_child(_crystals)


## Position d'un Agent dans la coupelle (jusqu'à 4).
func agent_slot(i: int) -> Vector3:
	var offsets := [Vector3(0, 0, 0), Vector3(-0.28, 0, -0.1), Vector3(0.28, 0, -0.1), Vector3(0, 0, -0.32)]
	var o: Vector3 = offsets[i % 4]
	if i > 0:
		o.x *= 1.0
	return global_transform * (Vector3(0, CUP_FLOOR - 0.02, 0) + o)


func set_selectable(on: bool) -> void:
	selectable = on
	_update_highlight()


func set_hover(on: bool) -> void:
	_hover = on
	_update_highlight()


func _update_highlight() -> void:
	var h := 0.0
	if selectable:
		h = 1.0 if _hover else 0.6
	elif _hover:
		h = 0.18
	body_mat.set_shader_parameter("highlight", h)
	body_mat.set_shader_parameter("highlight_color", zone_color.lightened(0.35) if selectable else Color(1, 0.95, 0.8))
	glow_mat.emission_energy_multiplier = (4.0 if _hover else 2.6) if selectable else 0.0
	glow_mat.albedo_color = zone_color.lightened(0.3) if selectable else Color(0, 0, 0, 0)


## Petit éclat quand un Agent arrive.
func flash() -> void:
	glow_mat.albedo_color = Color("#ffe2a0")
	glow_mat.emission = Color("#ffe2a0")
	glow_mat.emission_energy_multiplier = 7.0
	var tw := create_tween()
	tw.tween_property(glow_mat, "emission_energy_multiplier", 0.0, 0.7)
	tw.tween_callback(func() -> void:
		glow_mat.emission = zone_color.lightened(0.3)
		_update_highlight())


## Cristaux d'Hextech accumulés par la Surcharge.
func set_crystals(n: int) -> void:
	for c in _crystals.get_children():
		c.queue_free()
	for i in n:
		var m := Pieces.crystal(0.75)
		m.position = Vector3((i % 3) * 0.18, 0.0, floorf(i / 3.0) * 0.18)
		m.rotation.y = i * 0.9
		_crystals.add_child(m)


## Fanion de Contrôle (couleur du joueur), null pour l'enlever.
func set_control(color: Variant) -> void:
	if _flag != null:
		_flag.queue_free()
		_flag = null
	if color == null:
		return
	_flag = Node3D.new()
	_flag.position = Vector3(-0.6, 0.12, -0.45)
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.03
	cm.height = 1.1
	pole.mesh = cm
	pole.position.y = 0.55
	pole.material_override = ArcaneStyle.gold_metal()
	_flag.add_child(pole)
	var cloth := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.4, 0.26, 0.02)
	cloth.mesh = bm
	cloth.position = Vector3(0.21, 0.95, 0)
	cloth.material_override = ArcaneStyle.pawn(color)
	_flag.add_child(cloth)
	add_child(_flag)
	_flag.scale = Vector3(0.01, 0.01, 0.01)
	create_tween().tween_property(_flag, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Sceau de blocage (couleur du joueur qui bloque), null pour l'enlever.
func set_blocked(color: Variant) -> void:
	if _seal != null:
		_seal.queue_free()
		_seal = null
	if color == null:
		return
	var seal := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.34
	tm.outer_radius = 0.42
	seal.mesh = tm
	seal.position = Vector3(0, 1.25, 0)
	seal.material_override = ArcaneStyle.glow(color, 2.5)
	_seal = seal
	add_child(_seal)

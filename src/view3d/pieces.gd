class_name Pieces
extends RefCounted
## Fabrique des pièces de jeu, façon matériel de luxe : figurines en bronze à facettes,
## cubes de métal, cristaux d'Hextech, disques, jetons d'Alliance, Mercenaire, Montre d'Ekko.
## Une fonction par pièce : facile à remplacer par un modèle plus tard.


## Agent : figurine en bronze à facettes, robe aux couleurs du joueur.
static func agent(color: Color) -> Node3D:
	var n := Node3D.new()
	var bronze := ArcaneStyle.bronze()
	var robe := ArcaneStyle.toon(color, {"dark": color.darkened(0.5), "spec": 0.9, "rim_strength": 1.4, "brush": 0.2,
		"emission": color, "emission_energy": 0.08})
	if ModelLibrary.has("agent_figure"):
		# Figurine sculptée (Blender) : manteau à plis cassés, col en pointes, capuche.
		var fig := ModelLibrary.instance("agent_figure", {"robe": robe})
		fig.scale = Vector3.ONE * 0.85
		n.add_child(fig)
		return n
	_cyl(n, 0.2, 0.23, 0.06, Vector3(0, 0.03, 0), ArcaneStyle.gold_metal(), 8)
	_cyl(n, 0.12, 0.2, 0.3, Vector3(0, 0.21, 0), robe, 6)
	_cyl(n, 0.07, 0.13, 0.3, Vector3(0, 0.51, 0), bronze, 6)
	# Col relevé en pointes (deux prismes)
	for s in [-1.0, 1.0]:
		var c := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.12, 0.18, 0.06)
		c.mesh = pm
		c.position = Vector3(0.07 * s, 0.68, 0.02)
		c.rotation.z = -0.3 * s
		c.material_override = bronze
		n.add_child(c)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	sm.radial_segments = 6
	sm.rings = 3
	head.mesh = sm
	head.position = Vector3(0, 0.78, 0)
	head.material_override = bronze
	n.add_child(head)
	return n


## Troupe : cube de métal teinté à la couleur du joueur.
static func troop(color: Color) -> Node3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.2, 0.2, 0.2)
	m.mesh = bm
	m.material_override = ArcaneStyle.toon(color.lerp(ArcaneStyle.BRONZE, 0.25), {"dark": color.darkened(0.55),
		"spec": 1.0, "rim_strength": 1.3, "brush": 0.3})
	return m


static func disc(color: Color) -> Node3D:
	var n := Node3D.new()
	_cyl(n, 0.16, 0.17, 0.08, Vector3(0, 0.04, 0), ArcaneStyle.pawn(color), 14)
	return n


static func vp_marker(color: Color) -> Node3D:
	var n := Node3D.new()
	_cyl(n, 0.2, 0.22, 0.12, Vector3(0, 0.06, 0), ArcaneStyle.pawn(color), 16)
	_cyl(n, 0.08, 0.08, 0.06, Vector3(0, 0.15, 0), ArcaneStyle.gold_metal(), 10)
	return n


static func alliance_token(faction_color: Color) -> Node3D:
	var n := Node3D.new()
	_cyl(n, 0.36, 0.36, 0.08, Vector3(0, 0.04, 0), ArcaneStyle.gold_metal(), 6)
	_cyl(n, 0.24, 0.24, 0.1, Vector3(0, 0.07, 0), ArcaneStyle.glow(faction_color, 1.6), 6)
	return n


## Cristal d'Hextech bleu.
static func crystal(scale: float = 1.0) -> Node3D:
	var m := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.0
	pm.bottom_radius = 0.09 * scale
	pm.height = 0.34 * scale
	pm.radial_segments = 5
	m.mesh = pm
	m.position.y = 0.17 * scale
	m.material_override = ArcaneStyle.glow(ArcaneStyle.HEX_BLUE, 2.4)
	var n := Node3D.new()
	n.add_child(m)
	return n


## Montre d'Ekko : montre de gousset en laiton, posée à plat.
static func watch() -> Node3D:
	var n := Node3D.new()
	var brass := ArcaneStyle.bronze(Color("#c99a4a"))
	_cyl(n, 0.42, 0.42, 0.1, Vector3(0, 0.05, 0), brass, 24)
	_cyl(n, 0.36, 0.36, 0.02, Vector3(0, 0.105, 0), ArcaneStyle.toon(Color("#efe4cc"), {"brush": 0.15}), 24)
	var hand := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.01, 0.26)
	hand.mesh = bm
	hand.position = Vector3(0.04, 0.12, -0.08)
	hand.rotation.y = 0.5
	hand.material_override = ArcaneStyle.toon(Color("#2a2420"))
	n.add_child(hand)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.07
	tm.outer_radius = 0.12
	ring.mesh = tm
	ring.rotation.x = PI / 2.0
	ring.position = Vector3(0, 0.05, -0.52)
	ring.material_override = brass
	n.add_child(ring)
	return n


static func mercenary() -> Node3D:
	var n := Node3D.new()
	var cloak := ArcaneStyle.toon(Color("#3b3f4a"), {"dark": Color("#15171c"), "rim": Color("#9fe8ff"), "rim_strength": 1.6})
	_cyl(n, 0.06, 0.24, 0.7, Vector3(0, 0.35, 0), cloak, 6)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.22
	sm.radial_segments = 6
	sm.rings = 3
	head.mesh = sm
	head.position = Vector3(0, 0.8, 0)
	head.material_override = cloak
	n.add_child(head)
	var eye := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.025, 0.02)
	eye.mesh = bm
	eye.position = Vector3(0, 0.81, 0.1)
	eye.material_override = ArcaneStyle.glow(ArcaneStyle.HEX_BLUE, 4.0)
	n.add_child(eye)
	return n


static func _cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, pos: Vector3, mat: Material, segs: int) -> void:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	m.mesh = cm
	m.position = pos
	m.material_override = mat
	parent.add_child(m)

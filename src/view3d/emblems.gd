class_name Emblems
extends RefCounted
## Emblèmes de zone, en relief doré, construits avec des formes simples.
## Chaque emblème tient dans un carré d'environ 1 x 1, dans le plan XY, tourné vers +Z.
##   Conseil : éventail solaire · Académie : engrenage · Noxus : trident
##   Rose Noire : rose · Barons de la Chimie : fiole · Zaun : clés croisées · Contrebande : caisses


static func build(zone: String, mat: Material) -> Node3D:
	var n := Node3D.new()
	match zone:
		"council":
			for i in 7:
				var a := PI * (0.12 + 0.76 * i / 6.0)
				var ray := _box(n, Vector3(0.07, 0.5, 0.06), mat)
				ray.position = Vector3(cos(a) * 0.3, sin(a) * 0.3 - 0.2, 0)
				ray.rotation.z = a - PI / 2.0
			var c := _cyl(n, 0.18, 0.06, mat, 16)
			c.position = Vector3(0, -0.2, 0)
		"academy":
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.2
			tm.outer_radius = 0.32
			tm.rings = 24
			tm.ring_segments = 6
			ring.mesh = tm
			ring.rotation.x = PI / 2.0
			ring.material_override = mat
			n.add_child(ring)
			for i in 8:
				var a := TAU * i / 8.0
				var tooth := _box(n, Vector3(0.12, 0.12, 0.08), mat)
				tooth.position = Vector3(cos(a) * 0.37, sin(a) * 0.37, 0)
				tooth.rotation.z = a
			_cyl(n, 0.08, 0.08, mat, 12)
		"noxus":
			var mid := _prism(n, Vector3(0.18, 0.8, 0.07), mat)
			mid.position.y = 0.05
			for s in [-1.0, 1.0]:
				var side := _prism(n, Vector3(0.14, 0.55, 0.07), mat)
				side.position = Vector3(0.24 * s, -0.02, 0)
				side.rotation.z = -0.35 * s
			var bar := _box(n, Vector3(0.62, 0.08, 0.07), mat)
			bar.position.y = -0.3
		"black_rose":
			for i in 5:
				var a := TAU * i / 5.0 + 0.3
				var petal := _sphere(n, 0.15, mat)
				petal.position = Vector3(cos(a) * 0.15, sin(a) * 0.15 + 0.12, 0)
				petal.scale = Vector3(1, 1, 0.45)
			var heart := _sphere(n, 0.1, mat)
			heart.position = Vector3(0, 0.12, 0.04)
			var stem := _box(n, Vector3(0.05, 0.42, 0.05), mat)
			stem.position.y = -0.25
			var leaf := _sphere(n, 0.08, mat)
			leaf.position = Vector3(0.09, -0.25, 0)
			leaf.scale = Vector3(1.4, 0.6, 0.4)
		"chem_barons":
			var bulb := _sphere(n, 0.27, mat)
			bulb.position.y = -0.15
			bulb.scale = Vector3(1, 0.9, 0.4)
			var neck := _box(n, Vector3(0.12, 0.32, 0.08), mat)
			neck.position.y = 0.22
			var cap := _box(n, Vector3(0.22, 0.07, 0.08), mat)
			cap.position.y = 0.4
		"zaun":
			for s in [-1.0, 1.0]:
				var shaft := _box(n, Vector3(0.09, 0.85, 0.06), mat)
				shaft.rotation.z = 0.75 * s
				var head := MeshInstance3D.new()
				var tm2 := TorusMesh.new()
				tm2.inner_radius = 0.06
				tm2.outer_radius = 0.13
				tm2.rings = 12
				tm2.ring_segments = 6
				head.mesh = tm2
				head.rotation.x = PI / 2.0
				head.position = Vector3(-0.3 * s, 0.3, 0)
				head.material_override = mat
				n.add_child(head)
		"smuggling":
			var crates := [Vector3(-0.17, -0.2, 0), Vector3(0.17, -0.2, 0), Vector3(0, 0.15, 0)]
			for p in crates:
				var cr := _box(n, Vector3(0.3, 0.3, 0.08), mat)
				cr.position = p
		_:
			_cyl(n, 0.3, 0.06, mat, 6)
	return n


static func _box(parent: Node3D, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	parent.add_child(m)
	return m


static func _prism(parent: Node3D, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	m.mesh = pm
	m.material_override = mat
	parent.add_child(m)
	return m


static func _sphere(parent: Node3D, r: float, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	m.mesh = sm
	m.material_override = mat
	parent.add_child(m)
	return m


## Disque à plat face à +Z (cylindre couché).
static func _cyl(parent: Node3D, r: float, depth: float, mat: Material, segs: int) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = depth
	cm.radial_segments = segs
	m.mesh = cm
	m.rotation.x = PI / 2.0
	m.material_override = mat
	parent.add_child(m)
	return m

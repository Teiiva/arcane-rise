class_name CameraRig
extends Node3D
## Caméra orbitale du plateau.
## Clic droit glissé : tourner. Molette : zoom. Clic milieu glissé ou ZQSD/WASD/flèches : déplacer.
## 1 : vue d'ensemble, 2 : Piltover, 3 : Zaun, 4 : le Conflit, 5 : à hauteur de table.

const PRESETS := {
	"ensemble": {"target": Vector3(0, 0.6, 1.2), "yaw": 0.0, "pitch": -0.82, "dist": 44.0},
	"piltover": {"target": Vector3(0, 2.4, -7.0), "yaw": 0.0, "pitch": -0.55, "dist": 20.0},
	"zaun": {"target": Vector3(0, 0.4, 4.6), "yaw": 0.0, "pitch": -0.7, "dist": 20.0},
	"conflit": {"target": Vector3(0, 1.4, -1.6), "yaw": 0.0, "pitch": -0.75, "dist": 15.0},
	"table": {"target": Vector3(0, 1.4, -2.0), "yaw": -0.35, "pitch": -0.34, "dist": 24.0},
}

var camera: Camera3D
var target := Vector3.ZERO
var yaw := 0.0
var pitch := -0.88
var dist := 34.0
var _t_target := Vector3.ZERO
var _t_yaw := 0.0
var _t_pitch := -0.88
var _t_dist := 34.0
var _orbiting := false
var _panning := false


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 38.0
	camera.near = 0.3
	camera.far = 400.0
	add_child(camera)
	go_to("ensemble", true)


func go_to(preset: String, instant: bool = false) -> void:
	var p: Dictionary = PRESETS.get(preset, PRESETS.ensemble)
	_t_target = p.target
	_t_yaw = p.yaw
	_t_pitch = p.pitch
	_t_dist = p.dist
	if instant:
		target = _t_target
		yaw = _t_yaw
		pitch = _t_pitch
		dist = _t_dist
		_apply()


## Recentre doucement sur un point (ex. l'emplacement où un Agent vient d'arriver).
func focus(point: Vector3, distance: float = -1.0) -> void:
	_t_target = point
	if distance > 0.0:
		_t_dist = distance


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_t_dist = clampf(_t_dist * 0.9, 6.0, 70.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_t_dist = clampf(_t_dist * 1.1, 6.0, 70.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbiting:
			_t_yaw -= mm.relative.x * 0.005
			_t_pitch = clampf(_t_pitch - mm.relative.y * 0.004, -1.45, -0.12)
		elif _panning:
			_pan(Vector2(-mm.relative.x, -mm.relative.y) * 0.0016 * _t_dist)
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_1: go_to("ensemble")
			KEY_2: go_to("piltover")
			KEY_3: go_to("zaun")
			KEY_4: go_to("conflit")
			KEY_5: go_to("table")


func _pan(d: Vector2) -> void:
	var right := Vector3(cos(_t_yaw), 0, -sin(_t_yaw))
	var fwd := Vector3(sin(_t_yaw), 0, cos(_t_yaw))
	_t_target += right * d.x + fwd * d.y
	_t_target.x = clampf(_t_target.x, -22.0, 22.0)
	_t_target.z = clampf(_t_target.z, -14.0, 14.0)


func _process(delta: float) -> void:
	var k := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT):
		k.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		k.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_UP):
		k.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		k.y += 1
	if k != Vector2.ZERO:
		_pan(k * delta * 0.9 * _t_dist)
	var a := 1.0 - exp(-delta * 7.0)
	target = target.lerp(_t_target, a)
	yaw = lerpf(yaw, _t_yaw, a)
	pitch = lerpf(pitch, _t_pitch, a)
	dist = lerpf(dist, _t_dist, a)
	_apply()


func _apply() -> void:
	var dir := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
	if camera == null:
		return
	camera.global_position = target + dir * dist
	camera.look_at(target, Vector3.UP)

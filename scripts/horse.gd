class_name Horse
extends StaticBody3D
## A rideable horse. While ridden it follows its rider; the server owns hp and rider.

const SADDLE := 1.52
const SEAT := -0.10      # the rider sits this far ahead of the middle
const MAX_HP := 160
# coat, mane
const COATS := [
	[Color(0.20, 0.105, 0.055), Color(0.035, 0.028, 0.024)], [Color(0.42, 0.40, 0.37), Color(0.34, 0.32, 0.29)],
	[Color(0.045, 0.038, 0.035), Color(0.022, 0.02, 0.02)], [Color(0.30, 0.165, 0.075), Color(0.50, 0.40, 0.26)],
	[Color(0.25, 0.245, 0.24), Color(0.07, 0.07, 0.075)], [Color(0.13, 0.06, 0.035), Color(0.03, 0.022, 0.02)],
]

var hid := 0
var rider := 0
var hp := MAX_HP
var alive := true
var home := Vector3.ZERO
var home_yaw := 0.0
var idle_since := 0.0
var respawn_at := 0.0

var gait := 0.0
var speed := 0.0
var airborne := false
var _last := Vector3.ZERO
var _t := 0.0
var _fall := 0.0
var _sk: Skeleton3D
var _b := {}
var _model: Node3D
var _shape := CollisionShape3D.new()


func setup(id: int, pos: Vector3, yaw: float, team: int) -> void:
	hid = id
	home = pos
	home_yaw = yaw
	position = pos
	rotation.y = yaw
	collision_layer = 4
	collision_mask = 0
	var cap := CapsuleShape3D.new()
	cap.radius = 0.5
	cap.height = 2.4
	_shape.shape = cap
	_shape.rotation_degrees.x = 90
	_shape.position.y = 1.05
	add_child(_shape)
	_build(COATS[id % COATS.size()], team)
	_last = pos


func set_solid(on: bool) -> void:
	_shape.set_deferred("disabled", not on)


func gallop_step() -> bool:
	return speed > 3.0


## How far the back rises at this point of the stride.
func bounce() -> float:
	return absf(sin(gait)) * 0.09 * clampf(speed / 12.0, 0.0, 1.0)


# --- model -----------------------------------------------------------------

func _build(coat: Array, team: int) -> void:
	_model = load("res://assets/horse/horse.glb").instantiate()
	add_child(_model)
	_sk = _model.find_children("*", "Skeleton3D", true, false)[0]
	for i in _sk.get_bone_count():
		_b[_sk.get_bone_name(i)] = i
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _material(mi.mesh.surface_get_material(i).resource_name, coat, team))


static var _mats := {}
static func _material(n: String, coat: Array, team: int) -> Material:
	var k := [n, coat[0], team]
	if _mats.has(k): return _mats[k]
	var m: Material
	match n:
		"steel": m = Warriors.steel()
		"leather": m = Warriors.material("leather", "", 0)
		"team":
			m = Warriors.material("wool_team", "", mini(team, 1)).duplicate()
			if team == 2: m.albedo_color = Color(0.30, 0.22, 0.10)
		_:
			var s := StandardMaterial3D.new()
			s.vertex_color_use_as_albedo = true
			s.albedo_color = {"coat": coat[0], "hair": coat[1], "hoof": Color(0.10, 0.08, 0.065)}.get(n, Color(0.012, 0.008, 0.006))
			s.roughness = {"eye": 0.08, "coat": 0.66, "hair": 0.6}.get(n, 0.7)
			if n == "coat":
				s.detail_enabled = false
				s.rim_enabled = true
				s.rim = 0.25
				s.rim_tint = 0.8
			m = s
	_mats[k] = m
	return m


func _turn(b: String, x: float, z := 0.0) -> void:
	_sk.set_bone_pose_rotation(_b[b], Quaternion(Vector3.BACK, z) * Quaternion(Vector3.RIGHT, x))


# For each gait: when each leg swings (left fore, right fore, left hind, right hind), as a share of the stride.
const WALK := [0.25, 0.75, 0.0, 0.5]
const TROT := [0.0, 0.5, 0.5, 0.0]
const GALLOP := [0.45, 0.62, 0.0, 0.14]
const LEGS := [["shoulder_l", "elbow_l", "knee_l", "ffet_l"], ["shoulder_r", "elbow_r", "knee_r", "ffet_r"], ["hip_l", "stifle_l", "hock_l", "hfet_l"], ["hip_r", "stifle_r", "hock_r", "hfet_r"]]


func _process(delta: float) -> void:
	_t += delta
	if delta > 0.0:
		var v := global_position.distance_to(_last) / delta
		speed = lerpf(speed, minf(v, 16.0), 1.0 - exp(-10.0 * delta))
	_last = global_position
	_fall = move_toward(_fall, 0.0 if alive else 1.0, delta * 1.9)
	var fall := smoothstep(0.0, 1.0, _fall)
	_model.rotation.z = fall * 1.45
	_model.position.y = sin(fall * PI * 0.5) * 0.30
	var trot := smoothstep(2.6, 4.5, speed)
	var gal := smoothstep(7.5, 10.0, speed)
	var amp := smoothstep(0.1, 2.2, speed) * lerpf(lerpf(0.38, 0.42, trot), 0.72, gal)
	# strides get longer as well as quicker
	var length := lerpf(lerpf(1.9, 2.9, trot), 5.2, gal)
	if speed > 0.15: gait = fmod(gait + delta * speed / length * TAU, TAU)
	var e := 1.0 - exp(-24.0 * delta)
	for i in 4:
		var fore := i < 2
		var ph := gait / TAU - lerpf(lerpf(WALK[i], TROT[i], trot), GALLOP[i], gal)
		ph = fposmod(ph, 1.0)
		# the hoof is planted while the leg sweeps back, then folds and reaches forward
		var stance := lerpf(lerpf(0.62, 0.5, trot), 0.34, gal)
		var swing: float
		var fold := 0.0
		if ph < stance: swing = lerpf(1.0, -1.0, ph / stance)
		else:
			var u := (ph - stance) / (1.0 - stance)
			swing = lerpf(-1.0, 1.0, smoothstep(0.0, 1.0, u))
			fold = sin(u * PI)
		var a := -swing * amp
		var f := fold * lerpf(0.75, 1.35, maxf(gal, trot * 0.6)) * smoothstep(0.1, 1.5, speed)
		if airborne:
			a = -0.8 if fore else 0.7
			f = 1.2 if fore else 0.3
		if not alive:
			a = -0.25 if fore else 0.2
			f = 0.4
		var r := [a * 0.45 - f * 0.25, a * 0.55 - f * 0.15, f * 1.25, f * 0.7 - absf(a) * 0.12] if fore else [a * 0.62 - f * 0.18, f * 0.62 + maxf(0.0, -a) * 0.18, -f * 0.95 - maxf(0.0, -a) * 0.10, f * 0.75]
		for j in 4:
			var q := Quaternion(Vector3.RIGHT, r[j])
			var b: int = _b[LEGS[i][j]]
			_sk.set_bone_pose_rotation(b, _sk.get_bone_pose_rotation(b).slerp(q, e))
	var calm := 1.0 - clampf(speed / 3.0, 0.0, 1.0)
	var rock := sin(gait + 0.9)
	_model.rotation.x = rock * 0.055 * gal + (-0.16 if airborne else 0.0)
	if alive: _model.position.y = bounce()
	var graze := smoothstep(0.55, 0.8, sin(_t * 0.21 + hid * 1.7)) * calm * (1.0 if rider == 0 else 0.0) if alive else 0.0
	_turn("neck1", 0.10 * gal + rock * 0.07 * gal + graze * 0.85 + sin(gait * 2.0) * 0.03 * (1.0 - calm) + sin(_t * 0.8 + hid) * 0.03 * calm)
	_turn("neck2", 0.16 * gal + graze * 0.55 + sin(_t * 0.6 + hid * 2.0) * 0.03 * calm)
	_turn("head", -0.14 * gal + graze * 0.1 + sin(_t * 1.1 + hid) * 0.04 * calm, sin(_t * 0.37 + hid) * 0.05 * calm)
	var lift := 0.55 * gal + 0.15 * trot
	_turn("tail1", lift, sin(_t * 1.9 + hid) * 0.10)
	_turn("tail2", lift * 0.5 + rock * 0.1 * gal, sin(_t * 1.9 + hid - 0.6) * 0.16)
	_turn("tail3", -lift * 0.3 + rock * 0.12 * gal, sin(_t * 1.9 + hid - 1.2) * 0.2)

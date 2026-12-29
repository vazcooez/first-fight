class_name Horse
extends StaticBody3D
## A rideable horse. While ridden it follows its rider; the server owns hp and rider.

const SADDLE := 1.44
const MAX_HP := 160
const COATS := [
	[Color(0.45, 0.26, 0.15), Color(0.14, 0.09, 0.07)], [Color(0.86, 0.83, 0.77), Color(0.62, 0.6, 0.58)],
	[Color(0.2, 0.17, 0.17), Color(0.08, 0.07, 0.08)], [Color(0.68, 0.45, 0.24), Color(0.93, 0.86, 0.7)],
	[Color(0.55, 0.53, 0.53), Color(0.2, 0.2, 0.22)], [Color(0.36, 0.17, 0.11), Color(0.12, 0.07, 0.06)],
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
var _legs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _neck: Node3D
var _tail: Node3D
var _barrel := Node3D.new()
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


# --- model -----------------------------------------------------------------

## Skins a tube through [centre, half-width, half-height] rings.
static func loft(rings: Array, sides := 8) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var pts := []
	for i in rings.size():
		var a: Vector3 = rings[maxi(i - 1, 0)][0]
		var b: Vector3 = rings[mini(i + 1, rings.size() - 1)][0]
		var dir := (b - a).normalized()
		var up := dir.cross(Vector3.RIGHT).normalized()
		var row := []
		for s in sides:
			var ang := TAU * (s + 0.5) / sides
			row.append(rings[i][0] + Vector3.RIGHT * cos(ang) * rings[i][1] + up * sin(ang) * rings[i][2])
		pts.append(row)
	for i in rings.size() - 1:
		for s in sides:
			var n := (s + 1) % sides
			for v in [pts[i][s], pts[i + 1][s], pts[i + 1][n], pts[i][s], pts[i + 1][n], pts[i][n]]:
				st.add_vertex(v)
	for s in range(1, sides - 1):
		for v in [pts[0][0], pts[0][s], pts[0][s + 1]]:
			st.add_vertex(v)
		for v in [pts[-1][0], pts[-1][s + 1], pts[-1][s]]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _build(coat: Array, team: int) -> void:
	var body := Items.mat(coat[0]).duplicate() as StandardMaterial3D
	body.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark := Items.mat(coat[1]).duplicate() as StandardMaterial3D
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cloth := Items.mat([Color(0.16, 0.4, 0.88), Color(0.85, 0.16, 0.17), Color(0.85, 0.65, 0.25)][team])
	var leather := Items.mat(Color(0.33, 0.17, 0.1))
	add_child(_barrel)
	var b := _barrel
	Items.part(b, loft([
		[Vector3(0, 1.12, -0.98), 0.16, 0.2], [Vector3(0, 1.12, -0.82), 0.36, 0.38], [Vector3(0, 1.08, -0.45), 0.42, 0.42],
		[Vector3(0, 1.03, 0.05), 0.4, 0.4], [Vector3(0, 1.08, 0.5), 0.4, 0.42], [Vector3(0, 1.13, 0.8), 0.3, 0.36], [Vector3(0, 1.16, 0.95), 0.14, 0.2]], 10), Vector3.ZERO, body)
	# caparison and saddle
	Items.part(b, loft([[Vector3(0, 1.07, -0.62), 0.5, 0.49], [Vector3(0, 1.0, -0.1), 0.5, 0.52], [Vector3(0, 1.05, 0.42), 0.49, 0.5]], 10), Vector3.ZERO, cloth)
	Items.part(b, loft([[Vector3(0, 1.5, -0.44), 0.24, 0.2], [Vector3(0, 1.46, -0.3), 0.32, 0.12], [Vector3(0, 1.46, 0.12), 0.28, 0.11], [Vector3(0, 1.52, 0.24), 0.14, 0.17]]), Vector3.ZERO, leather)
	# neck and head pivot at the withers
	_neck = Node3D.new()
	_neck.position = Vector3(0, 1.28, 0.72)
	b.add_child(_neck)
	Items.part(_neck, loft([[Vector3(0, -0.2, -0.05), 0.24, 0.36], [Vector3(0, 0.25, 0.22), 0.18, 0.26], [Vector3(0, 0.68, 0.42), 0.14, 0.19], [Vector3(0, 0.86, 0.5), 0.1, 0.13]]), Vector3.ZERO, body)
	Items.part(_neck, loft([[Vector3(0, 0.86, 0.34), 0.13, 0.14], [Vector3(0, 0.82, 0.52), 0.18, 0.2], [Vector3(0, 0.7, 0.78), 0.14, 0.16], [Vector3(0, 0.58, 1.02), 0.11, 0.12]]), Vector3.ZERO, body)
	Items.part(_neck, loft([[Vector3(0, 0.585, 1.0), 0.12, 0.13], [Vector3(0, 0.53, 1.14), 0.1, 0.1]]), Vector3.ZERO, dark)
	Items.part(_neck, loft([[Vector3(0, 0.665, 0.84), 0.15, 0.165], [Vector3(0, 0.645, 0.88), 0.147, 0.162]]), Vector3.ZERO, leather)
	Items.part(_neck, loft([[Vector3(0, 1.0, 0.44), 0.05, 0.1], [Vector3(0, 0.84, 0.28), 0.06, 0.13], [Vector3(0, 0.5, 0.1), 0.06, 0.14], [Vector3(0, 0.1, -0.16), 0.05, 0.12]], 6), Vector3.ZERO, dark)
	for sx in [-1.0, 1.0]:
		Items.part(_neck, Items.cyl(0.0, 0.065, 0.2, 5), Vector3(0.1 * sx, 1.06, 0.4), body, Vector3(-8, 0, -12 * sx))
		Items.part(_neck, Items.box(0.03, 0.075, 0.075), Vector3(0.165 * sx, 0.84, 0.6), Items.mat(Color(0.04, 0.03, 0.03), 0, 0.2))
	_tail = Node3D.new()
	_tail.position = Vector3(0, 1.3, -0.95)
	b.add_child(_tail)
	Items.part(_tail, loft([[Vector3(0, 0, 0.03), 0.06, 0.06], [Vector3(0, -0.12, -0.2), 0.1, 0.1], [Vector3(0, -0.5, -0.32), 0.12, 0.12], [Vector3(0, -0.85, -0.3), 0.03, 0.03]], 6), Vector3.ZERO, dark)
	for z in [0.62, -0.68]:
		for sx in [-1.0, 1.0]:
			var hip := Node3D.new()
			hip.position = Vector3(0.24 * sx, 0.98, z)
			b.add_child(hip)
			Items.part(hip, loft([[Vector3(0, 0.12, 0), 0.15, 0.2], [Vector3(0, -0.2, 0), 0.12, 0.15], [Vector3(0, -0.5, 0), 0.08, 0.09]]), Vector3.ZERO, body)
			var knee := Node3D.new()
			knee.position.y = -0.46
			hip.add_child(knee)
			Items.part(knee, loft([[Vector3(0, 0.05, 0), 0.085, 0.09], [Vector3(0, -0.34, 0), 0.07, 0.075]]), Vector3.ZERO, body)
			Items.part(knee, Items.cyl(0.085, 0.125, 0.18), Vector3(0, -0.42, 0.02), dark)
			_legs.append(hip)
			_knees.append(knee)


func _process(delta: float) -> void:
	_t += delta
	if delta > 0.0:
		var v := global_position.distance_to(_last) / delta
		speed = lerpf(speed, minf(v, 16.0), 1.0 - exp(-10.0 * delta))
	_last = global_position
	_fall = move_toward(_fall, 0.0 if alive else 1.0, delta * 2.2)
	_barrel.rotation.z = smoothstep(0.0, 1.0, _fall) * 1.5
	_barrel.position.y = -smoothstep(0.0, 1.0, _fall) * 0.0 + sin(_fall * PI * 0.5) * 0.38
	if not alive:
		return
	var run := clampf(speed / 12.0, 0.0, 1.0)
	gait += delta * (3.2 + speed * 0.95) if speed > 0.3 else 0.0
	var amp := clampf(speed / 3.0, 0.0, 1.0) * lerpf(0.42, 0.82, run)
	for i in 4:
		# walk: lateral sequence. gallop: front and hind pairs.
		var walk: float = [0.0, PI, PI * 1.5, PI * 0.5][i]
		var gal: float = [0.0, 0.7, PI, PI + 0.7][i]
		var ph := gait + lerpf(walk, gal, smoothstep(0.35, 0.7, run))
		var swing := sin(ph) * amp
		var bend := maxf(0.0, cos(ph)) * amp * 1.5
		if airborne:
			swing = -0.9 if i < 2 else 0.8
			bend = 1.3 if i < 2 else 0.4
		_legs[i].rotation.x = lerp_angle(_legs[i].rotation.x, -swing, 1.0 - exp(-22.0 * delta))
		_knees[i].rotation.x = lerp_angle(_knees[i].rotation.x, bend, 1.0 - exp(-22.0 * delta))
	_barrel.position.y += absf(sin(gait)) * 0.09 * run
	_barrel.rotation.x = sin(gait) * 0.06 * run + (-0.18 if airborne else 0.0)
	_neck.rotation.x = 0.28 * run + sin(gait + 0.6) * 0.1 * run + sin(_t * 0.9 + hid) * 0.05 * (1.0 - run)
	_tail.rotation.x = 0.75 * run
	_tail.rotation.z = sin(_t * 2.3 + hid) * 0.16

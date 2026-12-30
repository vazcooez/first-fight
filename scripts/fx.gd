class_name Fx
extends Node3D
## Sparks, dust, damage numbers and the models of items lying on the field.

var game: Node
var _spin: Array = []


func burst(p: Vector3, c: Color, n: int) -> void:
	_emit(p, c, n, 5.5, 0.4, 0.055, -11)


func dust(p: Vector3) -> void:
	_emit(p + Vector3.UP * 0.1, Color(0.62, 0.52, 0.4, 0.8), 3, 1.3, 0.55, 0.12, -1)


func _emit(p: Vector3, c: Color, n: int, speed: float, life: float, size: float, g: float) -> void:
	if Net.headless: return
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(p) > 45: return
	var e := CPUParticles3D.new()
	e.one_shot = true
	e.explosiveness = 1.0
	e.amount = n
	e.lifetime = life
	e.direction = Vector3.UP
	e.spread = 85
	e.initial_velocity_min = speed * 0.35
	e.initial_velocity_max = speed
	e.gravity = Vector3(0, g, 0)
	var m := SphereMesh.new()
	m.radius = size
	m.height = size * 2
	m.radial_segments = 6
	m.rings = 3
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.albedo_color = c
	if c.a < 1: mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = mt
	e.mesh = m
	var cv := Curve.new()
	cv.add_point(Vector2(0, 1))
	cv.add_point(Vector2(1, 0))
	e.scale_amount_curve = cv
	add_child(e)
	e.global_position = p
	e.emitting = true
	get_tree().create_timer(life + 0.3).timeout.connect(e.queue_free)


func heal(p: Vector3, n: int) -> void:
	_emit(p, Color(0.45, 1.0, 0.5), 14, 2.6, 0.8, 0.05, 1.5)
	number(p + Vector3.UP * 0.7, n, -1)


func number(p: Vector3, n: int, res: int) -> void:
	if Net.headless: return
	var l := Label3D.new()
	l.text = str(n)
	l.font = load("res://assets/fonts/AlegreyaSans-ExtraBold.ttf")
	l.font_size = 72 if n >= 40 else 54
	l.outline_size = 14
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = Color(1, 0.92, 0.6) if res == Game.HIT else Color(0.8, 0.85, 0.95)
	if n >= 40: l.modulate = Color(1, 0.55, 0.25)
	if res < 0:
		l.text = "+%d" % n
		l.modulate = Color(0.5, 1.0, 0.55)
	add_child(l)
	l.global_position = p + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
	var t := create_tween()
	t.tween_property(l, "position:y", l.position.y + 1.0, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.parallel().tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.45)
	t.tween_callback(l.queue_free)


func pickup(item: String, pos: Vector3) -> Node3D:
	if Net.headless: return null
	var r := Node3D.new()
	r.position = pos
	var m := Items.model(item)
	m.position.y = 0.95 if Items.is_shield(item) else (0.75 if item != "lance" else 0.9)
	m.rotation_degrees.z = 0.0 if Items.is_shield(item) else 28.0
	if item == "potion": m.scale = Vector3.ONE * 2.0
	if item == "arrows": m.scale = Vector3.ONE * 1.25
	r.add_child(m)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.5
	tm.outer_radius = 0.58
	tm.rings = 24
	tm.ring_segments = 4
	ring.mesh = tm
	ring.position.y = 0.06
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.albedo_color = Items.SUPPLIES.get(item, {}).get("ring", Color(1.0, 0.8, 0.35))
	ring.material_override = mt
	r.add_child(ring)
	add_child(r)
	return r


## A glowing circle on the ground with four pennon poles, marking a duel.
func ring(at: Vector3, r: float, c: Color) -> Node3D:
	if Net.headless: return null
	var n := Node3D.new()
	add_child(n)
	n.global_position = at
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.vertex_color_use_as_albedo = true
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w: World = game.world
	var pt := func(k: int, up: float) -> Vector3:
		var a := TAU * k / 72.0
		var p := at + Vector3(cos(a), 0, sin(a)) * r
		var h := w.height(p.x, p.z)
		return Vector3(p.x - at.x, (h if absf(h - at.y) < 3.0 else at.y) - at.y + up, p.z - at.z)
	for k in 72:
		for v in [[k, 0.0, 0.9], [k + 1, 0.0, 0.9], [k + 1, 0.9, 0.0], [k, 0.0, 0.9], [k + 1, 0.9, 0.0], [k, 0.9, 0.0]]:
			st.set_color(Color(c, v[2]))
			st.add_vertex(pt.call(v[0], v[1]))
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = mt
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(m)
	for k in 4:
		var l := Items.model("lance", k % 2)
		l.position = pt.call(k * 18 + 9, 0.35)
		n.add_child(l)
	return n


func _process(delta: float) -> void:
	for k in game.items:
		var n: Node3D = game.items[k].node
		if n: n.get_child(0).rotation.y += delta * 1.3

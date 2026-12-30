class_name World
extends Node3D
## Builds a battlefield from a fixed seed so every machine gets the same map.
## Blue holds the -X end, red the +X end; everything is mirrored for fairness.

enum {CASTLES, FROST, ARENA, HAMLET}
# hx, hz: half size. base: distance of the spawn from the middle.
# ground/dirt: two shades each. tex: recoloured scenery. sky: horizon, middle, top.
const MAPS := [
	{name = "Twin Castles", hx = 66.0, hz = 44.0, flag = 7.0, base = 52.0, tex = "",
		ground = [Color(0.125, 0.235, 0.055), Color(0.27, 0.37, 0.095)], dirt = [Color(0.30, 0.20, 0.115), Color(0.47, 0.345, 0.21)],
		grass = 42000, blade = [Color(0.115, 0.22, 0.05), Color(0.27, 0.42, 0.085), Color(0.46, 0.50, 0.15)],
		sky = [Color(0.93, 0.83, 0.68), Color(0.48, 0.70, 0.90), Color(0.14, 0.36, 0.72)], fog = Color(0.72, 0.8, 0.88), fog_to = 260.0,
		sun = Vector3(-38, -52, 0), sun_color = Color(1.0, 0.9, 0.74), sun_energy = 1.25, ambient = 0.75, stars = 0.0, torch = 1.6},
	{name = "Frostmere Pass", hx = 56.0, hz = 40.0, flag = 7.0, base = 44.0, tex = "snow",
		ground = [Color(0.62, 0.70, 0.80), Color(0.83, 0.87, 0.92)], dirt = [Color(0.36, 0.33, 0.33), Color(0.55, 0.53, 0.54)],
		grass = 5000, blade = [Color(0.40, 0.42, 0.36), Color(0.62, 0.60, 0.46), Color(0.80, 0.80, 0.72)],
		sky = [Color(0.93, 0.80, 0.78), Color(0.62, 0.74, 0.88), Color(0.30, 0.45, 0.70)], fog = Color(0.78, 0.82, 0.90), fog_to = 150.0,
		sun = Vector3(-24, -40, 0), sun_color = Color(1.0, 0.84, 0.72), sun_energy = 0.95, ambient = 0.6, stars = 0.0, torch = 1.8},
	{name = "Sunfire Arena", hx = 37.0, hz = 29.0, flag = 6.0, base = 30.0, tex = "sand",
		ground = [Color(0.44, 0.29, 0.14), Color(0.58, 0.41, 0.22)], dirt = [Color(0.44, 0.27, 0.15), Color(0.58, 0.39, 0.23)],
		grass = 1200, blade = [Color(0.36, 0.27, 0.10), Color(0.56, 0.45, 0.16), Color(0.66, 0.56, 0.26)],
		sky = [Color(0.98, 0.78, 0.50), Color(0.86, 0.74, 0.62), Color(0.32, 0.50, 0.74)], fog = Color(0.90, 0.76, 0.58), fog_to = 240.0,
		sun = Vector3(-46, 35, 0), sun_color = Color(1.0, 0.86, 0.62), sun_energy = 1.35, ambient = 0.7, stars = 0.0, torch = 1.6},
	{name = "Nightfall Hamlet", hx = 50.0, hz = 38.0, flag = 7.0, base = 42.0, tex = "",
		ground = [Color(0.075, 0.15, 0.06), Color(0.15, 0.24, 0.09)], dirt = [Color(0.20, 0.16, 0.13), Color(0.33, 0.28, 0.23)],
		grass = 26000, blade = [Color(0.07, 0.14, 0.05), Color(0.15, 0.26, 0.09), Color(0.24, 0.32, 0.13)],
		sky = [Color(0.16, 0.19, 0.33), Color(0.06, 0.09, 0.21), Color(0.015, 0.025, 0.08)], fog = Color(0.10, 0.13, 0.24), fog_to = 170.0,
		sun = Vector3(-42, -60, 0), sun_color = Color(0.62, 0.74, 1.0), sun_energy = 0.55, ambient = 1.5, stars = 1.0, torch = 5.0},
]

var map := 0
var m: Dictionary = MAPS[0]
var hx := 66.0
var hz := 44.0

var region: NavigationRegion3D
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var blockers: Array = []   # [Vector2, radius] kept clear of scatter
var flag_root := Node3D.new()
var flag_cloth: MeshInstance3D
var flag_ring: MeshInstance3D
var lights: Array = []
var sun: DirectionalLight3D
var env: Environment
var grass: MultiMeshInstance3D
var _shapes := {}


func _init(which := 0) -> void:
	map = clampi(which, 0, MAPS.size() - 1)
	m = MAPS[map]
	hx = m.hx
	hz = m.hz


func _ready() -> void:
	rng.seed = 4242 + map
	noise.seed = 11 + map * 7
	noise.frequency = 0.022
	noise.fractal_octaves = 3
	region = NavigationRegion3D.new()
	add_child(region)
	_terrain()
	_centre()
	match map:
		CASTLES:
			_bases()
			_village()
		FROST: _frost()
		ARENA: _arena()
		HAMLET: _hamlet()
	_bounds()
	_scatter()
	if not Net.headless:
		_sky()
		_grass()
	apply_quality()


# --- layout queries --------------------------------------------------------

func road_z(x: float) -> float:
	match map:
		CASTLES: return 5.0 * sin(x * 0.075)
		FROST: return -7.0 * sin(x * 0.085)
	return 0.0


## Distance from the nearest road's centre line.
func road_dist(x: float, z: float) -> float:
	match map:
		ARENA: return 99.0
		HAMLET: return minf(absf(z), minf(absf(x), absf(absf(x) - 25.0)) if absf(z) < 26.0 else 99.0)
	return absf(z - road_z(x))


func height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var n := noise.get_noise_2d(x, z) + noise.get_noise_2d(-x, -z)
	var h: float
	match map:
		ARENA:
			h = n * 0.35 * smoothstep(8.0, 14.0, r) + 0.7 * (1.0 - smoothstep(6.0, 9.5, r))
		FROST:
			# banner island, ring of ice, then rolling snow
			h = n * 2.7 * smoothstep(17.0, 27.0, r)
			h -= 0.7 * smoothstep(8.0, 10.5, r) * (1.0 - smoothstep(16.0, 19.5, r))
			h += 1.0 * (1.0 - smoothstep(6.5, 10.0, r))
		HAMLET:
			h = n * 0.9 * smoothstep(8.0, 20.0, r)
		_:
			h = n * 1.9 * smoothstep(8.0, 20.0, r) + 2.2 * (1.0 - smoothstep(9.0, 21.0, r))
	var base := 1.0 - smoothstep(17.0, 25.0, Vector2(absf(x) - m.base - 2.0, z * 0.8).length())
	h = lerpf(h, 0.2, base * smoothstep(8.0, 20.0, r))
	if map != FROST or r > 20.0:
		h = lerpf(h, h * 0.35, (1.0 - smoothstep(2.0, 6.0, road_dist(x, z))) * smoothstep(20.0, 24.0, r) if map == FROST else 1.0 - smoothstep(2.0, 6.0, road_dist(x, z)))
	var out := maxf(absf(x) - hx - 3.0, absf(z) - hz - 3.0)
	h += smoothstep(0.0, 24.0, out) * (7.0 if map != ARENA else 0.0)
	return h


func at(x: float, z: float, dy := 0.0) -> Vector3:
	return Vector3(x, height(x, z) + dy, z)


## 25 places per side.
func spawn_point(team: int, i: int) -> Vector3:
	var s := -1.0 if team == 0 else 1.0
	return at(s * (m.base - 1.0 + 2.2 * [0, 1, 2, -1, -2][i / 5 % 5]), s * [0, 1, -1, 2, -2][i % 5] * 2.4, 0.3)


func spawn_yaw(team: int) -> float:
	return PI / 2 if team == 0 else -PI / 2


## [item, position] list; the server respawns these.
func item_spots() -> Array:
	var pairs := []   # mirrored for each side
	var mid := []
	match map:
		CASTLES:
			pairs = [["sword", 43, -4], ["sword", 43, 4], ["round", 44, -6.5], ["round", 44, 6.5], ["falchion", 42.5, 9], ["lance", 45, 15.5], ["lance", 45, 18.5], ["kite", 42.5, -9],
				["greatsword", 17, 21], ["rapier", 24, -20], ["katana", 21, -24.5], ["kite", 20, 23], ["axe", 27, 30], ["spiked", 15, -15], ["lance", 28, 10], ["falchion", 13, 13], ["sword", 25, 0], ["mace", 42.5, 11.5], ["hammer", 22, 27],
				["bow", 42.5, -11.5], ["bow", 26.4, 14.4], ["arrows", 40.3, -13.2], ["arrows", 18.3, 12.8], ["potion", 40.1, 7], ["potion", 20, -8], ["potion", 12, 25]]
			mid = [["greatsword", 0, 4.6], ["axe", 0, -4.6], ["tower", -4.6, 0], ["tower", 4.6, 0], ["katana", 0, 33], ["spiked", 0, -33]]
		FROST:
			pairs = [["sword", 36, -4], ["falchion", 36, 4], ["round", 36, -6.5], ["kite", 36, 6.5], ["lance", 38, 14], ["lance", 38, 17], ["rapier", 34, -12],
				["axe", 23, 16], ["greatsword", 20, -24], ["katana", 27, 27], ["tower", 14, 25], ["spiked", 25, -14], ["sword", 21, 4], ["round", 12, -26], ["mace", 35, 9], ["hammer", 18, 20],
				["bow", 35, -9], ["bow", 22, 11], ["arrows", 33, -10], ["arrows", 17, -15], ["potion", 31, 3], ["potion", 23, -8], ["potion", 9.7, 26.9]]
			mid = [["greatsword", 4.6, 0], ["katana", -4.6, 0], ["tower", 0, 4.6], ["axe", 0, -4.6], ["lance", 0, 30], ["lance", 0, -30]]
		ARENA:
			pairs = [["sword", 25, -4], ["sword", 25, 4], ["round", 25, -7], ["kite", 25, 7], ["lance", 26, 11], ["falchion", 24, -11], ["katana", 14, 15],
				["greatsword", 11, -9], ["spiked", 16, 0], ["rapier", 9, 18], ["axe", 18, -18], ["mace", 24, 14], ["hammer", 12, 11],
				["bow", 23, -14], ["bow", 6, 20], ["arrows", 22, -8], ["arrows", 9, -16], ["potion", 20, 4], ["potion", 8, 8]]
			mid = [["greatsword", 0, 4], ["axe", 0, -4], ["tower", 4, 0], ["tower", -4, 0], ["lance", 0, 21], ["lance", 0, -21]]
		HAMLET:
			pairs = [["sword", 34, -3.5], ["sword", 34, 3.5], ["round", 34, -6], ["round", 34, 6], ["lance", 37, 13], ["falchion", 33, 10], ["kite", 33, -10],
				["rapier", 25, 17], ["katana", 25, -17], ["axe", 13, 3.6], ["spiked", 13, -3.6], ["greatsword", 12.5, 23], ["tower", 12.5, -22], ["mace", 32.5, 12.5], ["hammer", 22, 21],
				["bow", 32.5, -12], ["bow", 20, 5], ["arrows", 30, -8], ["arrows", 14.7, 12], ["potion", 29, 4], ["potion", 15.4, -9.1], ["potion", 7.2, 21.2]]
			mid = [["greatsword", 0, 4.6], ["katana", 0, -4.6], ["axe", 0, 20], ["axe", 0, -20]]
	var o := []
	for s in [-1.0, 1.0]:
		for d in pairs:
			o.append([d[0], at(s * d[1], s * d[2])])
	for d in mid:
		o.append([d[0], at(d[1], d[2])])
	return o


## [position, yaw, team colour index] list.
func horse_spots() -> Array:
	var cfg: Array = [[47.5, 15.5, 3], [40.5, 14.5, 3], [30.0, 13.0, 2], [40.0, 14.0, 2]][map]
	var o := []
	for s in [-1.0, 1.0]:
		for i in cfg[2]:
			o.append([at(s * cfg[0], s * (cfg[1] + i * 3.4)), -s * PI / 2, 0 if s < 0 else 1])
	if map != ARENA:
		var p: Vector2 = [Vector2(9, 30), Vector2(9, 32), Vector2.ZERO, Vector2(5, 30)][map]
		o.append([at(-p.x, -p.y), 0.8, 2])
		o.append([at(p.x, p.y), 0.8 + PI, 2])
	return o


# --- building blocks -------------------------------------------------------

func _place(file: String, pos: Vector3, yaw_deg := 0.0, scale := 1.0, solid := "mesh", clear := 0.0) -> Node3D:
	var n: Node3D = load("res://assets/%s" % file).instantiate()
	n.position = pos
	n.rotation_degrees.y = yaw_deg
	n.scale = Vector3.ONE * scale
	region.add_child(n)
	if m.tex != "" and file.begins_with("nature/") and not "cloud" in file:
		Items.retexture(n, "res://assets/nature/scenery_%s.png" % m.tex)
	if not Net.headless and not "cloud" in file: Items.weather(n)
	if not Net.headless and "tree_single" in file: _pine(n, "a" if "_A" in file else "b")
	if clear > 0.0:
		blockers.append([Vector2(pos.x, pos.z), clear])
	if solid == "":
		return n
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var key := "%s/%s/%s/%.2f" % [file, mi.name, solid, scale]
		var rel := _to(n, mi)
		var xf := Transform3D(Basis.from_euler(n.rotation), n.position)
		if not _shapes.has(key):
			var sc := Transform3D(Basis.from_scale(n.scale), Vector3.ZERO) * rel
			_shapes[key] = _shape(mi.mesh, sc, solid)
		var b := StaticBody3D.new()
		b.collision_layer = 1
		b.collision_mask = 0
		b.transform = xf
		var cs := CollisionShape3D.new()
		cs.shape = _shapes[key][0]
		cs.position = _shapes[key][1]
		b.add_child(cs)
		region.add_child(b)
	return n


## Stands a proper conifer where a toy tree was. The toy keeps its place for collisions.
func _pine(n: Node3D, kind: String) -> void:
	var top := 0.0
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (_to(n, mi) * mi.get_aabb()).end.y)
		mi.visible = false
	var t: Node3D = load("res://assets/ground/pine_%s.glb" % kind).instantiate()
	t.scale = Vector3.ONE * top * 1.25
	n.add_child(t)
	for mi: MeshInstance3D in t.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var bark: bool = mi.mesh.surface_get_material(i).resource_name == "bark"
			var c: Color = Color(0.10, 0.07, 0.05) if bark else {FROST: Color(0.36, 0.46, 0.42), HAMLET: Color(0.12, 0.2, 0.1)}.get(map, Color(0.15, 0.215, 0.095))
			var k := Items.mat(c, 0.0, 0.95).duplicate() as StandardMaterial3D
			k.vertex_color_use_as_albedo = true
			mi.set_surface_override_material(i, k)


func _to(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != root:
		t = n.transform * t
		n = n.get_parent()
	return t


func _shape(mesh: Mesh, xf: Transform3D, kind: String) -> Array:
	if kind == "mesh":
		var f := mesh.get_faces()
		for i in f.size():
			f[i] = xf * f[i]
		var c := ConcavePolygonShape3D.new()
		c.set_faces(f)
		c.backface_collision = true
		return [c, Vector3.ZERO]
	var bb := xf * mesh.get_aabb()
	if kind == "trunk":
		var cy := CylinderShape3D.new()
		cy.radius = 0.4
		cy.height = 5
		return [cy, Vector3(0, 2.3, 0)]
	var bx := BoxShape3D.new()
	bx.size = bb.size
	return [bx, bb.get_center()]


## Places a prop for blue and its mirror image for red. "%s" in the file becomes the team colour.
func _pair(file: String, x: float, z: float, yaw := 0.0, scale := 1.0, solid := "mesh", clear := 0.0, dy := 0.0) -> void:
	for t in 2:
		var s := -1.0 if t == 0 else 1.0
		var f := file % ["blue", "red"][t] if "%s" in file else file
		_place(f, at(s * x, s * z, dy), yaw + (0.0 if t == 0 else 180.0), scale, solid, clear)


# --- terrain ---------------------------------------------------------------

func _terrain() -> void:
	var nx := 190
	var nz := 150
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz + 1:
		for i in nx + 1:
			var x := (i - nx / 2.0) * 1.05
			var z := (j - nz / 2.0) * 1.05
			var dirt := 1.0 - smoothstep(2.0, 4.6, road_dist(x, z) + noise.get_noise_2d(x * 9, z * 9) * 2.2)
			if absf(x) > hx - 6: dirt = 0.0
			dirt = maxf(dirt, 1.0 - smoothstep(6.0, 11.5, Vector2(x, z).length() + noise.get_noise_2d(x * 7, z * 7) * 4))
			dirt = maxf(dirt, 0.8 * (1.0 - smoothstep(7.0, 13.0, Vector2(absf(x) - m.base + 3.0, z * 0.8).length() + noise.get_noise_2d(x * 7, z * 7) * 4)))
			var ice := 0.0
			if map == FROST:
				var r := Vector2(x, z).length()
				ice = smoothstep(9.0, 10.5, r) * (1.0 - smoothstep(16.5, 18.5, r))
				if r < 20.0: dirt *= 1.0 - smoothstep(6.0, 9.0, r)
			st.set_color(Color(dirt, noise.get_noise_2d(x * 3 + 500, z * 3) * 0.5 + 0.5, ice))
			st.add_vertex(Vector3(x, height(x, z), z))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			for k in [a, a + 1, a + nx + 2, a, a + nx + 2, a + nx + 1]:
				st.add_index(k)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var tm := ShaderMaterial.new()
	tm.shader = load("res://shaders/terrain.gdshader")
	for i in 2:
		tm.set_shader_parameter("ground%d" % (i + 1), m.ground[i].linear_to_srgb())
		tm.set_shader_parameter("dirt%d" % (i + 1), m.dirt[i].linear_to_srgb())
	tm.set_shader_parameter("photo", 0.75 if map in [CASTLES, HAMLET] else 0.35)
	for t in [["ground", "snow" if map == FROST else ("dirt" if map == ARENA else "grass")], ["dirt", "dirt"]]:
		tm.set_shader_parameter(t[0] + "_tex", load("res://assets/ground/%s.jpg" % t[1]))
		tm.set_shader_parameter(t[0] + "_nor", load("res://assets/ground/%s_n.jpg" % t[1]))
	mi.material_override = tm
	region.add_child(mi)
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	b.add_child(cs)
	region.add_child(b)


# --- set pieces ------------------------------------------------------------

func _bases() -> void:
	_pair("buildings/building_castle_%s.gltf", 72, 0, 90, 9.0, "mesh", 12)
	_pair("buildings/building_barracks_%s.gltf", 58, -20, 60, 6.5, "mesh", 7)
	_pair("buildings/building_blacksmith_%s.gltf", 47, -20, 20, 6.0, "mesh", 6)
	_pair("buildings/building_archeryrange_%s.gltf", 60, 25, 120, 6.0, "mesh", 7)
	# curtain wall with a main gate and two flank openings
	for z in [-32.0, -11.0, 11.0, 32.0]:
		_pair("buildings/wall_straight.gltf", 38, z, 90, 5.0, "mesh", 6, -0.8)
	for z in [-5.2, 5.2]:
		_pair("buildings/building_tower_A_%s.gltf", 38, z, 90, 4.2, "mesh", 4, -0.3)
	for z in [-38.5, 38.5]:
		_pair("buildings/building_tower_B_%s.gltf", 38, z, 90, 5.0, "mesh", 5, -0.5)
	_pair("buildings/building_tower_catapult_%s.gltf", 38, -26.2, 90, 4.2, "mesh", 4, -0.3)
	_pair("buildings/building_tower_catapult_%s.gltf", 38, 26.2, 90, 4.2, "mesh", 4, -0.3)
	# armoury racks beside the weapon spawns
	for z in [-4.0, 4.0, -9.0, 9.0]:
		_pair("buildings/weaponrack.gltf", 41.6, z, 90, 7.0, "box", 1.5)
	for z in [-7.5, 7.5]:
		_pair("props/banner_patternA_%s.glb", 60.5, z, 90, 1.4, "", 1)
		_pair("props/pillar.glb", 60, z, 90, 1.1, "box", 2)
	for d in [[52, -11, 30], [56, -12, 80], [53, 12, 200]]:
		_pair("buildings/tent.gltf", d[0], d[1], d[2], 6.0, "mesh", 3)
	# stables
	for z in [13.6, 24.2]:
		_pair("props/barrier.glb", 47.5, z, 0, 1.0, "box", 2)
	for z in [15.5, 19.0, 22.4]:
		_pair("props/barrier.glb", 50.2, z, 90, 0.9, "box", 2)
	_pair("props/barrel_small_stack.glb", 45.5, -11, 30, 0.9, "box", 2)
	_pair("props/crates_stacked.glb", 55, 8, 15, 1.0, "box", 2)
	_pair("buildings/wheelbarrow.gltf", 50, 9, 40, 6.0, "box", 1.5)
	for z in [-2.4, 2.4]:
		_torch(40.6, z)


func _torch(x: float, z: float) -> void:
	for s in [-1.0, 1.0]:
		var p := at(s * x, s * z)
		_place("props/column.glb", p, 0, 0.8, "box", 1)
		_place("props/torch_lit.glb", p + Vector3(0, 1.4, 0), 0, 1.1, "")
		if not Net.headless:
			var l := OmniLight3D.new()
			l.position = p + Vector3(0, 2.6, 0)
			l.light_color = Color(1.0, 0.62, 0.28)
			l.light_energy = m.torch
			l.omni_range = 8 if map != HAMLET else 13
			add_child(l)
			lights.append(l)


func _centre() -> void:
	blockers.append([Vector2.ZERO, 13.0])
	# banner pole
	Items.part(region, Items.cyl(0.09, 0.13, 7.5), at(0, 0, 3.7), Items.mat(Items.WOOD))
	Items.part(region, Items.cyl(0.0, 0.16, 0.4, 6), at(0, 0, 7.6), Items.mat(Items.GOLD, 0.3, 0.4))
	var pole := StaticBody3D.new()
	pole.collision_layer = 1
	pole.position = at(0, 0, 2)
	var pc := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 0.9
	cy.height = 4
	pc.shape = cy
	pole.add_child(pc)
	region.add_child(pole)
	Items.part(region, Items.cyl(0.9, 1.1, 0.7, 8), at(0, 0, 0.2), Items.mat(Color(0.55, 0.57, 0.6)))
	flag_cloth = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.size = Vector2(3.2, 2.0)
	pm.subdivide_width = 16
	pm.center_offset = Vector3(1.6, 0, 0)
	flag_cloth.mesh = pm
	flag_cloth.position.y = 6.3
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/flag.gdshader")
	flag_cloth.material_override = fm
	add_child(flag_root)
	flag_root.add_child(flag_cloth)
	Items.part(flag_root, Items.cyl(0.1, 0.14, 7.5), Vector3(0, 3.7, 0), Items.mat(Items.WOOD))
	flag_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = m.flag - 0.12
	tm.outer_radius = m.flag + 0.12
	tm.rings = 64
	tm.ring_segments = 6
	flag_ring.mesh = tm
	flag_ring.position.y = 0.08
	flag_ring.scale.y = 0.4
	flag_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flag_ring.material_override = rm
	flag_root.add_child(flag_ring)
	set_flag(-1, at(0, 0), true)
	if map == HAMLET or map == ARENA:
		return
	# ring of ruins
	var files := ["wall_broken", "pillar", "wall_cracked", "column", "wall_arched", "pillar_decorated"]
	for i in 12:
		if i % 3 == 0:
			continue
		var a := TAU * (i + 0.5) / 12.0
		var r := 11.5 if map == CASTLES else 21.5
		if map == FROST and i % 3 == 1: continue
		_place("props/%s.glb" % files[i % 6], at(cos(a) * r, sin(a) * r, -0.25), rad_to_deg(-a) + 90, 1.0, "mesh" if "wall" in files[i % 6] else "box", 2)
	if map == FROST: return
	for d in [[8.5, 7.8, 40], [-8.5, -7.8, 220]]:
		_place("props/rubble_half.glb", at(d[0], d[1], -0.4), d[2], 0.6, "mesh", 2)


func _village() -> void:
	_pair("buildings/building_home_A_%s.gltf", 21, 27, 200, 8.0, "mesh", 5)
	_pair("buildings/building_home_B_%s.gltf", 30, 20, 260, 7.0, "mesh", 5)
	_pair("buildings/building_tavern_%s.gltf", 28, -27, 20, 7.0, "mesh", 6)
	_pair("buildings/building_market_%s.gltf", 17, -20, 60, 5.5, "mesh", 6)
	_pair("buildings/building_well_%s.gltf", 23, -12, 0, 5.0, "mesh", 3)
	_pair("buildings/building_windmill_%s.gltf", 14, 39, 180, 8.0, "mesh", 6, 3.6)
	_pair("buildings/building_destroyed.gltf", 12, -31, 30, 7.0, "mesh", 6)
	_pair("buildings/building_stage_C.gltf", 30, 36, 30, 6.0, "mesh", 5)
	_pair("buildings/resource_lumber.gltf", 25, 13, 20, 6.0, "box", 2)
	_pair("buildings/resource_stone.gltf", 18, 15, 60, 5.0, "box", 2)
	_pair("props/table_long_broken.glb", 23, -23, 70, 0.8, "box", 2)
	_pair("props/barrel_large.glb", 24.5, -22, 0, 0.8, "box", 2)
	_pair("props/box_stacked.glb", 33, -20, 20, 0.8, "box", 2)
	_pair("props/barrier.glb", 20, 10, 80, 1.0, "box", 2)
	_pair("props/barrier.glb", 20, 0, 100, 1.0, "box", 2)
	_pair("props/barrier.glb", 29, -7, 60, 1.0, "box", 2)
	_pair("props/rubble_large.glb", 6, 21, 15, 0.7, "mesh", 4)
	_pair("props/crates_stacked.glb", 15, 9, 40, 0.8, "box", 2)
	_pair("props/wall_window_open.glb", 6, -20, 0, 1.0, "mesh", 3)
	_pair("props/wall_broken.glb", 10, -20, 0, 1.0, "mesh", 3)
	_torch(12.5, -5.0)


## Wooden palisade section, 5.8 m long. The model sits on its hex edge, so shift it to its centre.
func _fence(x: float, z: float, yaw: float) -> void:
	for s in [-1.0, 1.0]:
		var y := yaw + (0.0 if s < 0 else 180.0)
		_place("buildings/fence_wood_straight.gltf", at(s * x, s * z, -0.2) + Basis(Vector3.UP, deg_to_rad(y)) * Vector3(5, 0, 0), y, 5.0, "mesh", 3)


func _camp(x: float) -> void:
	for d in [[x + 4, -11, 30], [x + 6, 10, 80]]:
		_pair("buildings/tent.gltf", d[0], d[1], d[2], 6.0, "mesh", 3)
	for z in [-4.0, 4.0]:
		_pair("buildings/weaponrack.gltf", x - 9.4, z, 90, 7.0, "box", 1.5)
	for z in [-7.5, 7.5]:
		_pair("props/banner_patternA_%s.glb", x + 8.5, z, 90, 1.4, "", 1)
		_pair("props/pillar.glb", x + 8, z, 90, 1.1, "box", 2)


func _frost() -> void:
	_camp(44)
	_pair("buildings/building_castle_%s.gltf", 64, 0, 90, 8.0, "mesh", 10)
	_pair("buildings/building_barracks_%s.gltf", 49, -20, 60, 5.5, "mesh", 6)
	for z in [-7.5, 7.5]:
		_pair("buildings/building_tower_A_%s.gltf", 31, z, 90, 4.0, "mesh", 4, -0.3)
	for z in [-12.6, -18.4, -31.0, 12.6, 18.4, 31.0]:
		_fence(31, z, 0)
	_pair("buildings/building_tower_catapult_%s.gltf", 31, 36, 90, 4.0, "mesh", 4, -0.3)
	_pair("buildings/building_tower_catapult_%s.gltf", 31, -36, 90, 4.0, "mesh", 4, -0.3)
	for z in [12.6, 23.2]:
		_pair("props/barrier.glb", 40.5, z, 0, 1.0, "box", 2)
	_pair("buildings/building_mine_%s.gltf", 13, 34, 180, 8.0, "mesh", 8)
	_pair("buildings/building_lumbermill_%s.gltf", 22, 22, 220, 7.0, "mesh", 6)
	_pair("buildings/building_home_A_%s.gltf", 22, -30, 20, 7.5, "mesh", 5)
	_pair("buildings/building_home_B_%s.gltf", 25, -20, 300, 6.5, "mesh", 5)
	_pair("buildings/resource_lumber.gltf", 26, 12, 20, 6.0, "box", 2)
	_pair("buildings/building_destroyed.gltf", 5, -33, 60, 6.0, "mesh", 6)
	_pair("props/crates_stacked.glb", 17, -20, 20, 0.8, "box", 2)
	_pair("props/barrier.glb", 24, 0, 70, 1.0, "box", 2)
	_pair("props/barrier.glb", 21, 10, 40, 1.0, "box", 2)
	_torch(33.5, -3.4)
	_torch(33.5, 3.4)
	_torch(19.5, -11)


func _arena() -> void:
	# two tiers of arcades around an oval floor
	for tier in 2:
		var rx: float = hx + 1.0 + tier * 5.0
		var rz: float = hz + 1.0 + tier * 5.0
		var n := 40 + tier * 4
		for i in n:
			var a := TAU * (i + 0.5) / n
			var p := Vector2(cos(a) * rx, sin(a) * rz)
			var yaw := rad_to_deg(atan2(cos(a) / rx, sin(a) / rz))
			var f: String = "wall_arched" if tier == 1 else ("wall_pillar" if i % 2 else "wall")
			_place("props/%s.glb" % f, Vector3(p.x, -0.3 + tier * 4.6, p.y), yaw, 1.45 if tier == 0 else 1.7, "mesh" if tier == 0 else "")
			if tier == 1:
				_place("props/wall.glb", Vector3(p.x, -1.6, p.y), yaw, 1.7, "")
			elif i % 4 == 2:
				var t := "red" if p.x > 0 else "blue"
				_place("props/banner_%s_%s.glb" % ["patternA" if i % 8 == 2 else "triple", t], Vector3(p.x, 0.3, p.y) - Vector3(cos(a), 0, sin(a)) * 0.5, yaw + 180, 1.3, "")
	for d in [[25.5, -14.5, 1.3], [21, 12, 1.0], [12, 5.5, 1.0], [13, -14, 1.0], [5, 14, 1.0]]:
		_pair("props/%s.glb" % ("pillar_decorated" if d[2] > 1.1 else "pillar"), d[0], d[1], 0, d[2], "box", 2)
	_pair("props/wall_broken.glb", 9, 12.5, 25, 1.0, "mesh", 3)
	_pair("props/wall_cracked.glb", 19, 5.5, 90, 0.8, "mesh", 3)
	_pair("props/rubble_half.glb", 15, -20, 40, 0.8, "mesh", 3)
	_pair("props/rubble_large.glb", 4, -14.5, 10, 0.55, "mesh", 3)
	_pair("props/barrier.glb", 20, -7, 80, 1.0, "box", 2)
	_pair("props/crates_stacked.glb", 24, 17, 20, 0.8, "box", 2)
	_pair("props/barrel_small_stack.glb", 28, -11, 50, 0.9, "box", 2)
	_pair("props/barrier.glb", 30, 11.2, 0, 0.9, "box", 2)
	for z in [-3.5, 3.5]:
		_pair("buildings/weaponrack.gltf", 23.6, z, 90, 7.0, "box", 1.5)
	_torch(9, -8)


func _hamlet() -> void:
	_camp(42)
	_pair("buildings/building_barracks_%s.gltf", 50, -20, 60, 6.0, "mesh", 6)
	_pair("buildings/building_tower_B_%s.gltf", 50, 22, 90, 5.0, "mesh", 5)
	for d in [["home_B", 18.5, 9.5, 0], ["home_A", 18.5, -9.5, 180], ["tavern", 18, 19, 270], ["blacksmith", 18, -18.5, 90], ["market", 8.2, 13, 200],
			["church", 8, -14.5, 20], ["home_A", 31, 16, 90], ["home_B", 31, -16, 90], ["home_A", 9, 28, 160], ["home_B", 18.5, 29.5, 180], ["home_A", 18.5, -28.5, 0], ["well", 6, 23, 0]]:
		_pair("buildings/building_%s_%%s.gltf" % d[0], d[1], d[2], d[3], 5.0 if d[0] in ["well", "market"] else 7.0, "mesh", 5)
	_pair("buildings/building_windmill_%s.gltf", 35, 31, 200, 8.0, "mesh", 6, 3.6)
	_pair("buildings/building_destroyed.gltf", 32, -29, 200, 7.0, "mesh", 6)
	_pair("buildings/wheelbarrow.gltf", 14, 14.5, 40, 6.0, "box", 1.5)
	_pair("props/crates_stacked.glb", 28.5, 8.5, 15, 0.8, "box", 2)
	_pair("props/barrel_large.glb", 28.5, -8.5, 0, 0.8, "box", 2)
	_pair("props/barrel_small_stack.glb", 12.5, 9.5, 60, 0.8, "box", 2)
	_pair("props/barrier.glb", 22, 3.6, 0, 0.9, "box", 2)
	_pair("props/barrier.glb", 9.5, -4.2, 35, 0.9, "box", 2)
	for z in [11.8, 21.0]:
		_pair("props/barrier.glb", 40, z, 0, 1.0, "box", 2)
	for d in [[6.5, 6.5], [6.5, -6.5], [15, 4.4], [22, -4.4], [28, 4.4], [34.5, -7.6], [22, 14], [28.2, -13], [3.5, 17.5], [3.5, 29]]:
		_torch(d[0], d[1])


func _bounds() -> void:
	for d in [[Vector3(hx + 1, 6, 0), Vector3(2, 40, hz * 2 + 6)], [Vector3(-hx - 1, 6, 0), Vector3(2, 40, hz * 2 + 6)],
			[Vector3(0, 6, hz + 1), Vector3(hx * 2 + 6, 40, 2)], [Vector3(0, 6, -hz - 1), Vector3(hx * 2 + 6, 40, 2)]]:
		var b := StaticBody3D.new()
		b.collision_layer = 1
		b.position = d[0]
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = d[1]
		cs.shape = bx
		b.add_child(cs)
		add_child(b)
	if Net.headless:
		return
	var mts := ["mountain_A", "mountain_B_grass_trees", "mountain_C_grass_trees", "mountain_A_grass"]
	for i in 26:
		var a := TAU * i / 26.0
		var p := Vector2(cos(a) * (hx + 62), sin(a) * (hz + 62))
		_place("nature/%s.gltf" % mts[i % 4], Vector3(p.x, 3, p.y), rng.randf() * 360, rng.randf_range(17, 26), "")
	if map == ARENA:
		return
	for i in 90:
		var side := i % 4
		var x := rng.randf_range(-hx - 14, hx + 14)
		var z := rng.randf_range(-hz - 14, hz + 14)
		match side:
			0, 1: z = (hz + rng.randf_range(4, 24)) * (1 if side == 0 else -1)
			_: x = (hx + rng.randf_range(14, 26)) * (1 if side == 2 else -1)
		_place("nature/%s.gltf" % ["trees_A_large", "trees_B_large", "trees_A_medium", "trees_B_medium", "hills_A_trees"][rng.randi() % 5], at(x, z, -0.2), rng.randf() * 360, rng.randf_range(5, 8), "")


func _free(p: Vector2, r: float) -> bool:
	if road_dist(p.x, p.y) < 4.0 + r:
		return false
	for b in blockers:
		if p.distance_to(b[0]) < b[1] + r:
			return false
	for s in item_spots() + horse_spots():
		var q: Vector3 = s[1] if s[1] is Vector3 else s[0]
		if p.distance_to(Vector2(q.x, q.z)) < 2.2 + r:
			return false
	return true


func _scatter() -> void:
	var n := 0
	var tries := 0
	while n < [34, 42, 6, 16][map] and tries < 4000:
		tries += 1
		var p := Vector2(rng.randf_range(4, m.base - 10.0), rng.randf_range(-hz + 2, hz - 2))
		if map == FROST and p.length() < 21.0: continue
		var rock := n % 3 == 0 or map == ARENA
		var sc := rng.randf_range(6, 11) if rock else rng.randf_range(4.2, 6.4)
		var yw := rng.randf() * 360
		var f := "nature/rock_single_%s.gltf" % ["B", "C", "D", "E"][rng.randi() % 4] if rock else "nature/tree_single_%s.gltf" % ["A", "B"][rng.randi() % 2]
		if not _free(p, 1.6) or not _free(-p, 1.6):
			continue
		_pair(f, p.x, p.y, yw, sc, "mesh" if rock else "trunk", 2.0)
		n += 1


# --- atmosphere (skipped on a dedicated server) ------------------------------

func _sky() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = m.sun
	sun.light_color = m.sun_color
	sun.light_energy = m.sun_energy
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	for i in 3: sm.set_shader_parameter("c%d" % i, Vector3(m.sky[i].r, m.sky[i].g, m.sky[i].b))
	sm.set_shader_parameter("stars", m.stars)
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = m.ambient
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.62 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 0.86
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.86
	env.adjustment_contrast = 1.04
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 60
	env.fog_depth_end = m.fog_to
	env.fog_density = 0.55
	env.fog_light_color = m.fog
	env.fog_sky_affect = 0.0
	env.glow_intensity = 0.35
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _grass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var a := TAU * i / 5.0
		var o := Vector3(cos(a), 0, sin(a)) * 0.13
		var side := Vector3(-sin(a + 0.5), 0, cos(a + 0.5)) * 0.045
		var tip := o * 1.9 + Vector3(0, 0.34 + 0.1 * (i % 3), 0)
		for v in [[o - side, 0.0], [tip, 1.0], [o + side, 0.0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0, v[1]))
			st.add_vertex(v[0])
	var pts: Array[Transform3D] = []
	var g := RandomNumberGenerator.new()
	g.seed = 9
	for i in int(m.grass):
		var x := g.randf_range(-hx - 4, hx + 4)
		var z := g.randf_range(-hz - 6, hz + 6)
		if road_dist(x, z) < 3.6 or Vector2(x, z).length() < (10.5 if map != FROST else 20.0) or noise.get_noise_2d(x * 3 + 500, z * 3) < -0.22:
			continue
		if Vector2(absf(x) - m.base + 3.0, z * 0.8).length() < 9.0:
			continue
		pts.append(Transform3D(Basis(Vector3.UP, g.randf() * TAU).scaled(Vector3.ONE * g.randf_range(0.7, 1.35)), at(x, z, -0.02)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, pts[i])
	grass = MultiMeshInstance3D.new()
	grass.multimesh = mm
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/grass.gdshader")
	for i in 3: gm.set_shader_parameter("c%d" % i, m.blade[i].linear_to_srgb())
	grass.material_override = gm
	add_child(grass)


func apply_quality() -> void:
	if Net.headless:
		return
	var q: int = Cfg.quality
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q == 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [45, 70, 90][q]
	env.glow_enabled = q > 0
	env.ssao_enabled = q == 2
	grass.multimesh.visible_instance_count = [0, grass.multimesh.instance_count / 2, -1][q]
	for l in lights:
		l.visible = q > 0 or map == HAMLET


func set_flag(team: int, pos: Vector3, shown: bool) -> void:
	flag_root.position = pos
	flag_root.visible = shown
	var c: Color = Color(0.92, 0.88, 0.76) if team < 0 else Fighter.TEAM_COLORS[team]
	flag_cloth.material_override.set_shader_parameter("tint", c)
	flag_ring.material_override.albedo_color = c




## Server only: walkable map for the bots.
func bake_nav() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.3
	nm.cell_height = 0.2
	nm.agent_radius = 0.9
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.4
	nm.agent_max_slope = 42
	nm.region_min_size = 40
	nm.filter_baking_aabb = AABB(Vector3(-hx, -5, -hz), Vector3(hx * 2, 14, hz * 2))
	region.navigation_mesh = nm
	region.bake_navigation_mesh(true)

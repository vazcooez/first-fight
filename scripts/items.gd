class_name Items
## Weapon and shield data, plus the code that builds their models.

## Seconds from the start of each clip until the blow lands.
const IMPACT := {
	"1H_Melee_Attack_Chop": 0.62, "1H_Melee_Attack_Slice_Diagonal": 0.42, "1H_Melee_Attack_Slice_Horizontal": 0.27,
	"1H_Melee_Attack_Stab": 0.45, "2H_Melee_Attack_Chop": 0.83, "2H_Melee_Attack_Slice": 0.40,
	"2H_Melee_Attack_Spin": 0.80, "2H_Melee_Attack_Stab": 0.45, "Unarmed_Melee_Attack_Kick": 0.37,
	"Unarmed_Melee_Attack_Punch_A": 0.47, "Unarmed_Melee_Attack_Punch_B": 0.50, "Block_Attack": 0.40,
}
const DIAG := "1H_Melee_Attack_Slice_Diagonal"
const HORI := "1H_Melee_Attack_Slice_Horizontal"
const CHOP := "1H_Melee_Attack_Chop"
const STAB := "1H_Melee_Attack_Stab"

# light / heavy: [animations, wind-up s, total s, damage, reach m, arc deg, stamina, knockback]
const WEAPONS := {
	"fists": {name = "Fists", two = false, move = 1.0, guard = 0.5, sound = "swing_fist", hit = "punch",
		light = [["Unarmed_Melee_Attack_Punch_A", "Unarmed_Melee_Attack_Punch_B"], 0.17, 0.42, 11, 1.5, 80, 7, 2.0],
		heavy = [["Unarmed_Melee_Attack_Kick"], 0.32, 0.75, 20, 1.75, 60, 22, 9.0]},
	"sword": {name = "Arming Sword", two = false, move = 1.0, guard = 0.65, sound = "swing_light", hit = "slash",
		light = [[DIAG, HORI], 0.26, 0.60, 24, 2.2, 100, 12, 3.0],
		heavy = [[CHOP], 0.48, 0.98, 42, 2.3, 60, 24, 5.0]},
	"falchion": {name = "Falchion", two = false, move = 1.04, guard = 0.55, sound = "swing_light", hit = "slash",
		light = [[HORI, DIAG], 0.20, 0.48, 19, 1.9, 110, 10, 2.5],
		heavy = [[CHOP], 0.42, 0.85, 37, 1.95, 70, 21, 4.0]},
	"rapier": {name = "Rapier", two = false, move = 1.06, guard = 0.5, sound = "swing_light", hit = "slash",
		light = [[STAB], 0.20, 0.52, 21, 2.7, 34, 10, 1.5],
		heavy = [[STAB], 0.38, 0.85, 40, 3.1, 28, 22, 3.0]},
	"katana": {name = "Katana", two = true, move = 1.03, guard = 0.6, sound = "swing_light", hit = "slash",
		light = [["2H_Melee_Attack_Slice"], 0.24, 0.60, 28, 2.4, 110, 13, 2.5],
		heavy = [["2H_Melee_Attack_Chop"], 0.46, 0.95, 50, 2.5, 55, 26, 4.0]},
	"greatsword": {name = "Greatsword", two = true, move = 0.92, guard = 0.72, sound = "swing_heavy", hit = "slash",
		light = [["2H_Melee_Attack_Slice"], 0.38, 0.88, 38, 2.9, 130, 18, 5.0],
		heavy = [["2H_Melee_Attack_Spin"], 0.62, 1.35, 55, 3.0, 360, 34, 8.0]},
	"axe": {name = "Battle Axe", two = true, move = 0.93, guard = 0.6, sound = "swing_heavy", hit = "slash",
		light = [["2H_Melee_Attack_Slice"], 0.40, 0.92, 42, 2.4, 110, 19, 6.0],
		heavy = [["2H_Melee_Attack_Chop"], 0.66, 1.25, 72, 2.5, 50, 34, 8.0]},
	"lance": {name = "Lance", two = false, move = 0.95, guard = 0.45, sound = "swing_heavy", hit = "slash",
		light = [[STAB], 0.34, 0.85, 30, 3.8, 26, 15, 5.0],
		heavy = [[STAB], 0.55, 1.15, 50, 4.2, 22, 28, 9.0]},
}
# guard: share of damage stopped, cost: stamina lost per point of damage blocked
const SHIELDS := {
	"round": {name = "Round Shield", model = "shield_round", guard = 1.0, cost = 0.75, move = 1.0, arc = 0.35},
	"kite": {name = "Kite Shield", model = "shield_badge", guard = 1.0, cost = 0.62, move = 0.98, arc = 0.25},
	"spiked": {name = "Spiked Shield", model = "shield_spikes", guard = 1.0, cost = 0.7, move = 0.97, arc = 0.35, thorns = 6},
	"tower": {name = "Tower Shield", model = "shield_square", guard = 1.0, cost = 0.45, move = 0.92, arc = 0.0},
}
const BASH := [["Block_Attack"], 0.26, 0.70, 14, 1.8, 80, 20, 10.0]

static var _mats := {}


static func is_shield(id: String) -> bool:
	return SHIELDS.has(id)


static func label(id: String) -> String:
	return SHIELDS[id].name if is_shield(id) else WEAPONS[id].name


static func hint(id: String) -> String:
	if is_shield(id):
		return "hold right mouse to block"
	return "two-handed" if WEAPONS[id].two else "one-handed"


## Attack row for a fighter's current gear. Kinds: 0 light, 1 heavy, 2 shield bash.
static func attack(weapon: String, kind: int) -> Array:
	if kind == 2:
		return BASH
	return WEAPONS[weapon].heavy if kind == 1 else WEAPONS[weapon].light


## Model with its grip at the origin and the blade along +Y (shields face +Z).
static func model(id: String, team := -1) -> Node3D:
	var root := Node3D.new()
	match id:
		"fists", "":
			return root
		"sword": _add(root, "sword_1handed")
		"greatsword": _add(root, "sword_2handed_color")
		"axe": _add(root, "axe_2handed")
		"falchion": _add(root, "dagger", Vector3(1.35, 1.25, 1.1))
		"rapier": _rapier(root)
		"katana": _katana(root)
		"lance": _lance(root, team)
		_:
			var n := _add(root, SHIELDS[id].model + ("_color" if team >= 0 else ""))
			if team >= 0:
				retexture(n, "res://assets/weapons/shield_%s.png" % ["blue", "red"][team])
	return root


static func _add(root: Node3D, file: String, scale := Vector3.ONE) -> Node3D:
	var n: Node3D = load("res://assets/weapons/%s.gltf" % file).instantiate()
	n.scale = scale
	root.add_child(n)
	return n


static func retexture(n: Node, path: String) -> void:
	if not _mats.has(path):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(path)
		m.roughness = 0.75
		_mats[path] = m
	for c in n.find_children("*", "MeshInstance3D", true, false):
		c.material_override = _mats[path]
	if n is MeshInstance3D:
		n.material_override = _mats[path]


static func mat(c: Color, metal := 0.0, rough := 0.7) -> StandardMaterial3D:
	var k := [c, metal, rough]
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.metallic = metal
		m.roughness = rough
		_mats[k] = m
	return _mats[k]


static func part(root: Node3D, mesh: Mesh, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.position = pos
	i.rotation_degrees = rot
	i.material_override = m
	root.add_child(i)
	return i


static func cyl(r_top: float, r_bottom: float, h: float, sides := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c


static func box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


const STEEL := Color(0.72, 0.77, 0.82)
const GOLD := Color(0.93, 0.7, 0.25)
const WOOD := Color(0.5, 0.27, 0.17)


static func _rapier(r: Node3D) -> void:
	part(r, cyl(0.045, 0.05, 0.3), Vector3(0, -0.05, 0), mat(Color(0.15, 0.13, 0.16)))
	part(r, cyl(0.02, 0.07, 0.1), Vector3(0, -0.24, 0), mat(GOLD, 0.3, 0.4))
	part(r, cyl(0.2, 0.08, 0.1, 10), Vector3(0, 0.14, 0), mat(GOLD, 0.3, 0.4))
	part(r, box(0.5, 0.045, 0.045), Vector3(0, 0.2, 0), mat(GOLD, 0.3, 0.4))
	part(r, cyl(0.008, 0.045, 1.65, 4), Vector3(0, 1.0, 0), mat(STEEL, 0.4, 0.35))


static func _katana(r: Node3D) -> void:
	part(r, cyl(0.05, 0.055, 0.55, 6), Vector3(0, -0.1, 0), mat(Color(0.13, 0.13, 0.18)))
	for i in 4:
		part(r, cyl(0.058, 0.058, 0.03, 6), Vector3(0, -0.3 + i * 0.13, 0), mat(Color(0.75, 0.2, 0.2)))
	part(r, cyl(0.15, 0.15, 0.04, 10), Vector3(0, 0.2, 0), mat(GOLD, 0.3, 0.4))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ring := func(t: float) -> Array:
		var y := 0.2 + t * 1.5
		var x := 0.16 * t * t
		var w := 0.055 if t < 0.93 else 0.005
		return [Vector3(x - w - 0.02, y, 0), Vector3(x, y, 0.022), Vector3(x + w, y + (0.0 if t < 0.93 else 0.05), 0), Vector3(x, y, -0.022)]
	var ts := [0.0, 0.2, 0.4, 0.6, 0.78, 0.9, 1.0]
	for i in ts.size() - 1:
		var a: Array = ring.call(ts[i])
		var b: Array = ring.call(ts[i + 1])
		for k in 4:
			var n := (k + 1) % 4
			for v in [a[k], b[k], b[n], a[k], b[n], a[n]]:
				st.add_vertex(v)
	st.generate_normals()
	var m := mat(STEEL, 0.4, 0.3).duplicate() as StandardMaterial3D
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	part(r, st.commit(), Vector3.ZERO, m)


static func _lance(r: Node3D, team: int) -> void:
	var c: Color = [Color(0.16, 0.4, 0.88), Color(0.85, 0.16, 0.17)][team] if team >= 0 else Color(0.85, 0.65, 0.25)
	part(r, cyl(0.05, 0.1, 0.75), Vector3(0, -0.5, 0), mat(WOOD))
	part(r, cyl(0.05, 0.05, 0.3), Vector3(0, 0, 0), mat(Color(0.2, 0.16, 0.14)))
	part(r, cyl(0.08, 0.26, 0.28, 10), Vector3(0, 0.28, 0), mat(STEEL, 0.3, 0.45))
	var y := 0.4
	for i in 6:
		var r0 := lerpf(0.095, 0.04, i / 6.0)
		var r1 := lerpf(0.095, 0.04, (i + 1) / 6.0)
		part(r, cyl(r1, r0, 0.4), Vector3(0, y + 0.2, 0), mat(c if i % 2 == 0 else Color(0.93, 0.91, 0.85)))
		y += 0.4
	part(r, cyl(0.0, 0.08, 0.36, 6), Vector3(0, y + 0.16, 0), mat(STEEL, 0.4, 0.35))

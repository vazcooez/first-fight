class_name Items
## Weapon, kick and shield data, plus the code that loads their models.

# What a fighter can do. The first four are the directions of a blow.
enum {RIGHT, LEFT, OVER, STAB, BASH, FRONT, LOW, ROUND, KNEE, SWEEP, FLY, STOMP, ARROW}
## Every fighting clip lands its blow this many seconds in.
const IMPACT := 0.40
# columns of an attack row
enum {CLIP, WIND, TOTAL, DMG, REACH, ARC, COST, KNOCK, KIND}
# what the kinds mean to a guard: a light blow, a heavy one, or one that crushes guards and cannot be parried
enum {LIGHT, HEAVY, CRUSH}
# extra effects of a hit
enum {NONE, SLOW, DOWN}

# wind: seconds until the blow lands, reach in metres, cost: stamina
const WEAPONS := {
	"fists": {name = "Fists", style = "", move = 1.0, guard = 0.5, sound = "swing_fist", wind = 0.19, dmg = 12, reach = 1.6, cost = 7, knock = 2.0, tip = 0.0},
	"sword": {name = "Arming Sword", style = "One", move = 1.0, guard = 0.65, sound = "swing_light", wind = 0.28, dmg = 24, reach = 2.5, cost = 12, knock = 3.0, tip = 0.9},
	"falchion": {name = "Falchion", style = "One", move = 1.04, guard = 0.55, sound = "swing_light", wind = 0.23, dmg = 21, reach = 2.3, cost = 10, knock = 2.5, tip = 0.76},
	"rapier": {name = "Estoc", style = "One", move = 1.05, guard = 0.5, sound = "swing_light", wind = 0.24, dmg = 20, reach = 2.7, cost = 10, knock = 2.0, tip = 1.1, stab = 1.45},
	"mace": {name = "Flanged Mace", style = "One", move = 0.99, guard = 0.5, sound = "swing_heavy", wind = 0.31, dmg = 28, reach = 2.2, cost = 14, knock = 6.0, tip = 0.6, stab = 0.5, crush = 1.6},
	"katana": {name = "Katana", style = "Two", move = 1.03, guard = 0.6, sound = "swing_light", wind = 0.27, dmg = 30, reach = 2.6, cost = 13, knock = 2.5, tip = 0.88},
	"greatsword": {name = "Greatsword", style = "Two", move = 0.93, guard = 0.72, sound = "swing_heavy", wind = 0.37, dmg = 40, reach = 3.1, cost = 18, knock = 5.0, tip = 1.22},
	"axe": {name = "Battle Axe", style = "Two", move = 0.94, guard = 0.6, sound = "swing_heavy", wind = 0.39, dmg = 44, reach = 2.7, cost = 19, knock = 6.0, tip = 0.8, stab = 0.45, crush = 1.4},
	"hammer": {name = "War Hammer", style = "Two", move = 0.92, guard = 0.6, sound = "swing_heavy", wind = 0.41, dmg = 42, reach = 2.6, cost = 20, knock = 9.0, tip = 0.65, stab = 0.45, crush = 1.9},
	"lance": {name = "Lance", style = "Lance", move = 0.95, guard = 0.45, sound = "swing_heavy", wind = 0.36, dmg = 32, reach = 4.1, cost = 15, knock = 5.0, tip = 2.78},
	"bow": {name = "Longbow", style = "Bow", move = 0.98, guard = 0.0, sound = "bow", wind = 0.3, dmg = 0, reach = 1.6, cost = 9, knock = 2.0, tip = 0.0},
}
# guard: share of damage stopped, cost: stamina lost per point of damage blocked
const SHIELDS := {
	"round": {name = "Round Shield", model = "shield_round", guard = 1.0, cost = 0.75, move = 1.0, arc = 0.35},
	"kite": {name = "Kite Shield", model = "kite", guard = 1.0, cost = 0.62, move = 0.98, arc = 0.25},
	"spiked": {name = "Spiked Buckler", model = "shield_spiked", guard = 1.0, cost = 0.7, move = 0.99, arc = 0.4, thorns = 6},
	"tower": {name = "Heater Shield", model = "shield_tower", guard = 1.0, cost = 0.5, move = 0.94, arc = 0.1},
}
const FISTS := [["HookR", 1.15, 90], ["HookL", 1.15, 90], ["Upper", 1.45, 55], ["Jab", 0.9, 55]]
# Feet and legs: attack rows followed by the extra effect.
const KICKS := {
	BASH: ["Bash", 0.26, 0.70, 14, 1.8, 80, 20, 10.0, CRUSH, NONE],
	FRONT: ["KickFront", 0.27, 0.64, 15, 1.9, 60, 16, 12.0, CRUSH, NONE],
	LOW: ["KickLow", 0.21, 0.52, 11, 1.8, 70, 10, 1.0, LIGHT, SLOW],
	ROUND: ["KickRound", 0.31, 0.78, 25, 1.95, 95, 22, 8.0, HEAVY, NONE],
	KNEE: ["Knee", 0.19, 0.50, 18, 1.3, 70, 13, 3.0, LIGHT, NONE],
	SWEEP: ["Sweep", 0.31, 0.84, 8, 1.9, 130, 22, 1.5, HEAVY, DOWN],
	FLY: ["KickFly", 0.30, 0.82, 27, 2.1, 50, 28, 14.0, CRUSH, DOWN],
	STOMP: ["Stomp", 0.27, 0.66, 14, 1.5, 80, 14, 0.0, HEAVY, NONE],
}
const MOVE_NAMES := {BASH: "Shield Bash", FRONT: "Front Kick", LOW: "Low Kick", ROUND: "Roundhouse", KNEE: "Knee", SWEEP: "Leg Sweep", FLY: "Flying Kick", STOMP: "Stomp", ARROW: "Arrow"}
# Taken by walking over them.
const SUPPLIES := {
	"potion": {name = "Healing Flask", heal = 50, back = 30.0, ring = Color(1.0, 0.25, 0.25)},
	"arrows": {name = "Arrows", back = 20.0, ring = Color(0.75, 0.85, 1.0)},
}
# the bow
const DRAW := 0.9         # seconds to full draw
const QUIVER := 12        # arrows that come with a bow or a bundle
const MAX_ARROWS := 24
const RELOAD := 0.55

const GOLD := Color(0.93, 0.7, 0.25)
const WOOD := Color(0.36, 0.23, 0.14)

static var _mats := {}


static func is_shield(id: String) -> bool:
	return SHIELDS.has(id)


static func two(id: String) -> bool:
	return WEAPONS[id].style in ["Two", "Bow"]


static func is_kick(move: int) -> bool:
	return move >= FRONT


static func label(id: String) -> String:
	if MOVE_NAMES.has(int(id)) and id.is_valid_int(): return MOVE_NAMES[int(id)]
	if SUPPLIES.has(id): return SUPPLIES[id].name
	return SHIELDS[id].name if is_shield(id) else WEAPONS[id].name


static func hint(id: String) -> String:
	if is_shield(id):
		return "hold right mouse to block"
	if id == "bow": return "hold left mouse to draw, let go to shoot"
	return "two-handed" if two(id) else "one-handed"


## Speed and damage of an arrow at a given draw, 0 to 1.
static func arrow_speed(p: float) -> float:
	return lerpf(20.0, 54.0, p)


static func arrow_damage(p: float) -> float:
	return lerpf(8.0, 36.0, p)


## The row for a move with a weapon: clip, wind-up, total, damage, reach, arc, stamina, knockback, kind.
static func attack(weapon: String, move: int, heavy := false) -> Array:
	if KICKS.has(move):
		return KICKS[move]
	var w: Dictionary = WEAPONS[weapon]
	var r: Array
	if weapon == "fists":
		var f: Array = FISTS[move]
		r = ["Cross" if move == STAB and heavy else f[0], w.wind * f[1], 0, w.dmg * f[1], w.reach, f[2], w.cost * f[1], w.knock, LIGHT]
	else:
		var side := move < OVER
		var k: float = 1.0 if side else (1.2 if move == OVER else w.get("stab", 0.9))
		var clip: String = "LanceStab" if w.style == "Lance" else w.style + ["Right", "Left", "Over", "Stab"][move]
		r = [clip, w.wind * (1.0 if side else (1.15 if move == OVER else 0.95)), 0, w.dmg * k, w.reach + (0.35 if move == STAB and w.style != "Lance" else 0.0),
			26 if w.style == "Lance" else [125, 125, 60, 34][move], w.cost * (1.0 if move != OVER else 1.15), w.knock * k, LIGHT]
	if heavy:
		r[WIND] *= 1.65
		r[DMG] *= 1.7
		r[COST] *= 1.9
		r[KNOCK] *= 1.7
		r[KIND] = HEAVY
	r[TOTAL] = r[WIND] * (2.2 if not heavy else 1.95)
	return r


## Model with its grip at the origin and the blade along +Y (shields face +Z).
static func model(id: String, team := -1) -> Node3D:
	var root := Node3D.new()
	if id == "fists" or id == "": return root
	var n: Node3D = load("res://assets/arms/%s.glb" % (SHIELDS[id].model if is_shield(id) else {"rapier": "estoc", "hammer": "warhammer"}.get(id, id))).instantiate()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _arm(mi.mesh.surface_get_material(i).resource_name, id, team))
	root.add_child(n)
	return root


static func _arm(n: String, id: String, team: int) -> Material:
	var k := "arm/%s/%s/%d" % [n, id if n == "shield_face" else "", team if n in ["shield_face", "team"] else 0]
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	var dir := "res://assets/arms/"
	match n:
		"blade", "steel", "brass", "leather": 
			m = Warriors.material("steel" if n == "blade" else n, "", 0)
			if n == "blade":
				m = m.duplicate()
				m.albedo_color = Color(0.62, 0.64, 0.67)
				m.roughness = 0.9
		"wood", "wrap":
			m.albedo_texture = load(dir + n + ".png")
			m.normal_enabled = true
			m.normal_texture = load(dir + n + "_n.png")
			m.uv1_scale = Vector3.ONE * (2.5 if n == "wood" else 12.0)
			m.roughness = 0.75
		"fletch":
			m = mat(Color(0.86, 0.83, 0.76), 0.0, 0.9)
		"glass":
			m.albedo_color = Color(0.62, 0.03, 0.05)
			m.roughness = 0.08
			m.emission_enabled = true
			m.emission = Color(0.5, 0.02, 0.03)
		"team":
			m = Warriors.material("wool_team", "", maxi(team, 0))
		"shield_face":
			m.albedo_texture = load(dir + "%s_%s.jpg" % [SHIELDS[id].model, ["blue", "red"][maxi(team, 0)]])
			m.roughness = 0.7
		_:   # scanned models: ph_<name>
			var f := n.trim_prefix("ph_")
			f = {"kite": "kite_body", "kite1": "kite_clamps_trim"}.get(f, f)
			m.albedo_texture = load(dir + f + "_diff.jpg")
			m.normal_enabled = true
			m.normal_texture = load(dir + f + "_nor_gl.jpg")
			var t: Texture2D = load(dir + f + "_arm.jpg")
			m.ao_enabled = true
			m.ao_texture = t
			m.roughness_texture = t
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.metallic = 1.0
			m.metallic_texture = t
			m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	_mats[k] = m
	return m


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


## Swaps a scenery model's flat materials for weathered ones that keep its colours.
static func weather(n: Node, scale := 1.0) -> void:
	for c: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in c.mesh.get_surface_count():
			var src := (c.material_override if c.material_override else c.get_active_material(i)) as StandardMaterial3D
			if not src or not src.albedo_texture or src.emission_enabled: continue
			var k := "weather/" + src.albedo_texture.resource_path + str(src.albedo_texture.get_rid().get_id())
			if not _mats.has(k):
				var m := ShaderMaterial.new()
				m.shader = load("res://shaders/scenery.gdshader")
				m.set_shader_parameter("atlas", src.albedo_texture)
				for t in ["stone", "rock"]:
					m.set_shader_parameter(t, load("res://assets/ground/%s.jpg" % t))
					m.set_shader_parameter(t + "_n", load("res://assets/ground/%s_n.jpg" % t))
				_mats[k] = m
			c.set_surface_override_material(i, _mats[k])
		c.material_override = null

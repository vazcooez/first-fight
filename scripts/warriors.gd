class_name Warriors
## The realistic fighters: loads the bodies and gives their surfaces materials.
## Bodies, clothes and textures are built by tools/warriors/build.py.

const FILES := ["knight", "huskarl", "manatarms", "outlaw"]
const DIR := "res://assets/warriors/"
const TEAM := [Color(0.10, 0.16, 0.34), Color(0.40, 0.06, 0.05)]
static var _mats := {}


static func body(look: int, team: int) -> Node3D:
	var f: String = FILES[look % FILES.size()]
	var b: Node3D = load(DIR + f + ".glb").instantiate()
	for mi: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, material(mi.mesh.surface_get_material(i).resource_name, f, team))
	return b


static func material(n: String, who: String, team: int) -> Material:
	var k := "%s/%s/%d" % [n, who if n == "skin" else "", team if n in ["tabard", "vtunic", "wool_team", "quilt"] else 0]
	if not _mats.has(k):
		_mats[k] = _make(n, who, team)
	return _mats[k]


static func _tiled(n: String, metres: float, normal := 1.0, orm := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = load(DIR + n + ".png")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.normal_enabled = true
	m.normal_texture = load(DIR + n + "_n.png")
	m.normal_scale = normal
	m.uv1_scale = Vector3.ONE / metres
	m.roughness = 0.9
	if orm:
		var t: Texture2D = load(DIR + n + "_orm.png")
		m.ao_enabled = true
		m.ao_texture = t
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness = 1.0
		m.roughness_texture = t
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic = 1.0
		m.metallic_texture = t
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	return m


static func _painted(path: String, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = load(DIR + path)
	m.roughness = rough
	return m


static func _hair(path: String) -> StandardMaterial3D:
	var m := _painted(path, 0.65)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Fine weave over a painted garment, using the metric second UV set.
static func _weave(m: StandardMaterial3D, n: String, metres: float) -> StandardMaterial3D:
	m.detail_enabled = true
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_albedo = load(DIR + n + ".png")
	m.normal_enabled = true
	m.normal_scale = 0.0
	m.detail_normal = load(DIR + n + "_n.png")
	m.uv2_scale = Vector3.ONE / metres
	return m


static func _make(n: String, who: String, team: int) -> Material:
	var m: StandardMaterial3D
	match n:
		"skin":
			m = _painted("skin_%s.jpg" % who, 0.55)
			m.albedo_color = Color(0.86, 0.74, 0.67)
			m.subsurf_scatter_enabled = true
			m.subsurf_scatter_strength = 0.12
		"eye": m = _painted("eye.png", 0.15)
		"mail":
			m = _tiled("mail", 0.13, 1.0, true)
		"steel": m = steel()
		"brass":
			m = steel().duplicate()
			m.albedo_color = Color(0.95, 0.68, 0.30)
		"dark":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(0.012, 0.012, 0.014)
			m.roughness = 1.0
		"tabard": m = _weave(_painted("tabard_%s.jpg" % ["blue", "red"][team], 0.95), "wool", 0.11)
		"vtunic": m = _painted("vtunic_%s.jpg" % ["blue", "red"][team], 0.85)
		"vboots": m = _painted("vboots.jpg", 0.8)
		"wool": m = _tiled("wool", 0.11, 0.35)
		"wool_team":
			m = _tiled("wool", 0.11, 0.35)
			m.albedo_color = TEAM[team]
		"linen": m = _tiled("linen", 0.10, 0.35)
		"quilt":
			m = _tiled("quilt", 0.42, 1.0)
			m.albedo_color = TEAM[team].lerp(Color(0.5, 0.45, 0.36), 0.12)
		"leather":
			m = _tiled("leather", 0.3, 0.8)
			m.roughness = 0.6
		"fur": m = _tiled("fur", 0.25, 1.0)
		_:
			m = _hair(n + ".png")
	return m


static func steel() -> StandardMaterial3D:
	if not _mats.has("steel!"):
		_mats["steel!"] = _tiled("steel", 0.35, 0.5, true)
	return _mats["steel!"]

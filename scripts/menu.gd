class_name Menu
extends Node3D
## Title screen: fighter preview, hosting, joining and settings.

signal start(mode: String, opts: Dictionary)

var _ui := CanvasLayer.new()
var _root := Control.new()
var _panel: PanelContainer
var _box: VBoxContainer
var _msg: Label
var _stage := Node3D.new()
var _pre: Node3D
var _servers: VBoxContainer
var _t := 0.0
var _cam := Camera3D.new()


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_scene()
	add_child(_ui)
	_root.theme = UI.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_root)
	var side := VBoxContainer.new()
	side.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 64)
	side.grow_vertical = Control.GROW_DIRECTION_BOTH
	side.add_theme_constant_override("separation", 14)
	_root.add_child(side)
	side.add_child(UI.shadow(UI.label("Banner Clash", 62, UI.GOLD, true), 10))
	_panel = PanelContainer.new()
	_panel.custom_minimum_size.x = 470
	side.add_child(_panel)
	_msg = UI.shadow(UI.label("", 20, Color(1, 0.75, 0.55)))
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg.custom_minimum_size.x = 470
	side.add_child(_msg)
	_main()


func message(t: String) -> void:
	_msg.text = t


func _page() -> void:
	Net.listen(false)
	_servers = null
	if _box: _box.queue_free()
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_panel.add_child(_box)


func _main() -> void:
	_page()
	var n := LineEdit.new()
	n.text = Cfg.pname
	n.max_length = 16
	n.text_changed.connect(func(s): Cfg.pname = s)
	_box.add_child(UI.row("Name", n, 110))
	_box.add_child(UI.row("Fighter", UI.options(Fighter.LOOK_NAMES, Cfg.look, func(i): Cfg.look = i; _preview()), 110))
	_box.add_child(UI.row("Team", UI.options(["Auto", "Blue", "Red"], Cfg.team + 1, func(i): Cfg.team = i - 1; _preview()), 110))
	_box.add_child(HSeparator.new())
	var hint := UI.label(Game.MODE_HINTS[Cfg.mode], 17, Color(0.75, 0.72, 0.65))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(420, 44)
	_box.add_child(UI.row("Mode", UI.options(Game.MODES, Cfg.mode, func(i): Cfg.mode = i; hint.text = Game.MODE_HINTS[i]), 110))
	_box.add_child(hint)
	_box.add_child(UI.row("Map", UI.options(["Rotate through all"] + World.MAPS.map(func(m): return m.name), Cfg.map + 1, func(i): Cfg.map = i - 1), 110))
	_box.add_child(UI.button("Practice against bots", func(): _go("solo", {}), true))
	_box.add_child(UI.button("Host a game", _host))
	_box.add_child(UI.button("Join a game", _join))
	_box.add_child(UI.button("Settings", _settings))
	_box.add_child(UI.button("Quit", func(): Cfg.save(); get_tree().quit()))


func _go(mode: String, o: Dictionary) -> void:
	Cfg.save()
	Net.listen(false)
	o.merge({bots = Cfg.bots, limit = Cfg.score_limit, map = Cfg.map, mode = Cfg.mode, rules = Cfg.rules(), name = "%s's battle" % Cfg.pname})
	message("Entering the field...")
	await get_tree().process_frame
	await get_tree().process_frame
	start.emit(mode, o)


func _host() -> void:
	_page()
	_box.add_child(UI.label("Host %s" % Game.MODES[Cfg.mode], 28, UI.GOLD, true))
	var bl := UI.label(str(Cfg.bots), 20)
	bl.custom_minimum_size.x = 34
	var br := UI.row("Bots to fill with", UI.slider(0, Net.MAX_PLAYERS - 1, 1, Cfg.bots, func(v): Cfg.bots = int(v); bl.text = str(int(v))))
	br.add_child(bl)
	_box.add_child(br)
	var limits := [150, 300, 500, 1000]
	if Cfg.mode != Game.SIEGE:
		var names := ["10", "20", "30", "50"] if Cfg.mode == Game.FREE else ["150", "300", "500", "1000"]
		_box.add_child(UI.row("Kills to win" if Cfg.mode == Game.FREE else "Score to win", UI.options(names, maxi(0, limits.find(Cfg.score_limit)), func(i): Cfg.score_limit = limits[i])))
	_box.add_child(UI.label("Allowed in battle", 21, UI.GOLD))
	var checks := HBoxContainer.new()
	checks.add_theme_constant_override("separation", 22)
	_box.add_child(checks)
	for d in [["Fists", "allow_fists"], ["Weapons", "allow_weapons"], ["Feet and legs", "allow_kicks"]]:
		var c := CheckBox.new()
		c.text = d[0]
		c.button_pressed = Cfg.get(d[1])
		c.toggled.connect(func(v):
			Cfg.set(d[1], v)
			# a fight needs at least one way to fight
			if Cfg.rules() == 0:
				Cfg.set(d[1], true)
				c.set_pressed_no_signal(true)
				message("Allow at least one way to fight."))
		checks.add_child(c)
	var up := UI.check(false, func(_v): pass)
	_box.add_child(UI.row("Open to internet", up))
	var ips := Net.lan_ips()
	var l := UI.label("Players on your network see this game in their Join list, or can type %s. Allow the game through Windows Firewall if asked." % (", ".join(ips.slice(0, 2)) if ips else "your IP address"), 17, Color(0.75, 0.72, 0.65))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 420
	_box.add_child(l)
	_box.add_child(UI.button("Start hosting", func(): _go("host", {upnp = up.button_pressed}), true))
	_box.add_child(UI.button("Back", _main))


func _join() -> void:
	_page()
	Net.listen(true)
	_box.add_child(UI.label("Join a game", 28, UI.GOLD, true))
	_servers = VBoxContainer.new()
	_box.add_child(_servers)
	var ip := LineEdit.new()
	ip.text = Cfg.last_ip
	ip.placeholder_text = "192.168.1.20 or 192.168.1.20:24642"
	_box.add_child(UI.row("Address", ip, 110))
	var go := func(): Cfg.last_ip = ip.text.strip_edges(); _go("join", _addr(Cfg.last_ip))
	ip.text_submitted.connect(func(_s): go.call())
	_box.add_child(UI.button("Join address", go, true))
	_box.add_child(UI.button("Back", _main))
	_list()


static func _addr(s: String) -> Dictionary:
	var p := s.rsplit(":", true, 1)
	if s.count(":") == 1 and p[1].is_valid_int():
		return {ip = p[0], port = int(p[1])}
	return {ip = s, port = Net.PORT}


var _seen := ""
func _list() -> void:
	if not _servers: return
	var key := str(Net.servers.values().map(func(s): return [s.ip, s.port, s.players, s.map]))
	if key == _seen and _servers.get_child_count() > 0: return
	_seen = key
	for c in _servers.get_children(): c.queue_free()
	if Net.servers.is_empty():
		_servers.add_child(UI.label("Looking for games on your network...", 18, Color(0.75, 0.72, 0.65)))
	for s in Net.servers.values():
		_servers.add_child(UI.button("%s   %s   %d of %d playing" % [s.name, s.map, s.players, Net.MAX_PLAYERS], func(): _go("join", {ip = s.ip, port = s.port})))


func _settings() -> void:
	_page()
	_box.add_child(UI.label("Settings", 28, UI.GOLD, true))
	UI.settings(_box, func(): pass)
	_box.add_child(UI.button("Back", func(): Cfg.save(); _main()))


# --- backdrop ----------------------------------------------------------------

func _scene() -> void:
	add_child(_stage)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, -130, 0)
	sun.light_color = Color(1, 0.88, 0.7)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	e.sky.sky_material = sm
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.ambient_light_energy = 0.75
	e.tonemap_exposure = 0.88
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_depth_begin = 25
	e.fog_depth_end = 160
	e.fog_density = 0.6
	e.fog_light_color = Color(0.78, 0.8, 0.82)
	e.fog_sky_affect = 0
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	g.mesh = pm
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/terrain.gdshader")
	gm.set_shader_parameter("plain", true)
	gm.set_shader_parameter("ground_tex", load("res://assets/ground/grass.jpg"))
	gm.set_shader_parameter("ground_nor", load("res://assets/ground/grass_n.jpg"))
	gm.set_shader_parameter("dirt_tex", load("res://assets/ground/dirt.jpg"))
	gm.set_shader_parameter("dirt_nor", load("res://assets/ground/dirt_n.jpg"))
	g.material_override = gm
	add_child(g)
	for d in [["buildings/building_castle_blue", Vector3(-9, 0, -46), 20, 8.0], ["buildings/building_castle_red", Vector3(38, 0, -44), -25, 8.0], ["nature/mountain_B_grass_trees", Vector3(12, -2, -95), 0, 26.0],
			["nature/mountain_C_grass_trees", Vector3(62, -2, -85), 60, 26.0], ["nature/mountain_A_grass", Vector3(-40, -2, -90), 30, 26.0], ["nature/trees_A_large", Vector3(16, 0, -24), 0, 6.0], ["nature/trees_B_large", Vector3(-6, 0, -26), 50, 6.0],
			["nature/trees_B_medium", Vector3(26, 0, -22), 20, 6.0], ["buildings/tent", Vector3(8.5, 0, -9), 30, 6.0]]:
		var n: Node3D = load("res://assets/%s.gltf" % d[0]).instantiate()
		n.position = d[1]
		n.rotation_degrees.y = d[2]
		n.scale = Vector3.ONE * d[3]
		Items.weather(n)
		add_child(n)
	var h := Horse.new()
	h.setup(3, Vector3(4.4, 0, -2.6), -0.75, 2)
	add_child(h)
	add_child(_cam)
	_cam.position = Vector3(0.2, 1.5, 3.9)
	_cam.fov = 52
	_cam.look_at(Vector3(0.75, 1.0, 0))
	_cam.current = true
	add_child(_pivot)
	_pivot.position = Vector3(1.85, 0, 0)
	_preview()


var _pivot := Node3D.new()
func _preview() -> void:
	if _pre: _pre.queue_free()
	var team := maxi(Cfg.team, 0)
	_pre = Fighter.make_body(Cfg.look, team)
	_pivot.add_child(_pre)
	_pivot.rotation.y = -0.3
	var sk: Skeleton3D = _pre.find_children("*", "Skeleton3D", true, false)[0]
	Fighter.attach_hand(sk, "handslot_r").add_child(Items.model(["sword", "axe", "mace", "falchion"][Cfg.look], team))
	if Cfg.look != 1:
		Fighter.attach_hand(sk, "handslot_l").add_child(Fighter.shield_model(["tower", "", "kite", "round"][Cfg.look], team))
	_pre.get_node("AnimationPlayer").play("Stance2H" if Cfg.look == 1 else "Low1H")


func _process(delta: float) -> void:
	_t += delta
	_cam.position.x = 0.2 + sin(_t * 0.25) * 0.15
	if Engine.get_process_frames() % 30 == 0: _list()

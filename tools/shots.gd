extends Node
## Test helper: renders a set of staged screenshots.  -- --solo --bots N --shots DIR --only a,b
var dir := ""
var only := ""

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	dir = a[a.find("--shots") + 1]
	if "--only" in a: only = a[a.find("--only") + 1]
	run()

func wait(s: float) -> void:
	RenderingServer.render_loop_enabled = false   # nothing is drawn while waiting
	await get_tree().create_timer(s).timeout
	RenderingServer.render_loop_enabled = true
	for i in 2: await RenderingServer.frame_post_draw

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [dir, n], 0.9)
	print("shot ", n)

func want(n: String) -> bool:
	return only == "" or n in only.split(",")

func run() -> void:
	await wait(2.5)
	var g: Game = get_parent().game
	if not g:
		await snap("menu")
		get_parent().menu._host(); await wait(0.3); await snap("menu_host")
		get_tree().quit()
		return
	var f := g.me()
	var c := g.ctl
	Cfg.show_controls = want("keys")
	var id := g.my_id()
	var put := func(p: Vector3, yaw: float, pitch := -0.1):
		f.global_position = p
		c.look_yaw = yaw
		c.look_pitch = pitch
	var fp := func(on: bool):
		c.first_person = on
		c._apply_view()
	fp.call(false)
	if want("base"):
		put.call(g.world.at(-46, 6), 0.9); await wait(0.7); await snap("base")
	if want("centre"):
		put.call(g.world.at(-20, 2), 1.6, 0.0); await wait(0.7); await snap("centre")
	if want("castle"):
		put.call(g.world.at(-36, 0), -1.57, 0.12); await wait(0.7); await snap("castle")
	if want("stable"):
		put.call(g.world.at(-41, -21), -1.2, -0.1); await wait(0.7); await snap("stable")
	if want("keys"):
		put.call(g.world.at(-20, 2), 1.6, 0.0); await wait(0.7); await snap("keys")
		g.s_equip(id, "sword", "tower"); g.rules = Game.WEAPONS; await wait(0.5); await snap("keys_weapons")
		var h := InputEventAction.new(); h.action = "controls"; h.pressed = true
		Input.parse_input_event(h); await wait(0.5); await snap("keys_hidden")
		Cfg.show_controls = true; Cfg.save(); g.rules = 7
	if want("bow"):
		var foe: Fighter = g.fighters.values().filter(func(o): return o != f)[0]
		g._brains.clear(); g.s_equip(id, "bow", ""); g.s_arrows(id, 12); g.s_equip(foe.id, "sword", "round")
		var press := func(on: bool):
			if on: Input.action_press("attack")
			else: Input.action_release("attack")
		var spot := g.world.at(-33, g.world.road_z(-33))
		var place := func():
			g.s_mount(foe.id, 0)
			foe.global_position = g.world.at(-24, g.world.road_z(-24)); foe.yaw = -PI / 2; foe.in_move = Vector2.ZERO; foe.in_block = false; foe.hp = 100
		place.call(); put.call(spot, 1.57, -0.02); await wait(0.6); await snap("bow_ready")
		press.call(true); await wait(1.3); await snap("bow_drawn")
		press.call(false); await wait(0.12); await snap("bow_loose"); await wait(0.8)
		for i in 2:
			place.call(); foe.in_block = i == 1; press.call(true); await wait(0.8)
			var to: Vector3 = foe.global_position + Vector3.UP * (1.15 if i == 0 else 1.3) - c.cam.global_position
			c.look_yaw = atan2(to.x, to.z); c.look_pitch = atan2(to.y, Vector2(to.x, to.z).length()) + 0.02
			await wait(0.5); press.call(false); await wait(0.6)
		c.set_process(false); place.call(); g._sv_put("potion", g.world.at(-23, g.world.road_z(-23) - 1.7), 0.0); g._sv_put("arrows", g.world.at(-22.6, g.world.road_z(-22.6)), 0.0); g._sv_put("bow", g.world.at(-23, g.world.road_z(-23) + 1.8), 0.0)
		c.cam.global_transform = Transform3D(Basis.IDENTITY, foe.global_position + Vector3(-2.3, 1.6, 1.3)).looking_at(foe.global_position + Vector3(0.4, 0.9, 0))
		await wait(0.2); await snap("bow_hit")
		c.set_process(true); press.call(true); await wait(1.1); c.set_process(false)
		c.cam.global_transform = Transform3D(Basis.IDENTITY, f.global_position + Vector3(1.6, 1.6, 2.2)).looking_at(f.global_position + Vector3(0.1, 1.25, 0))
		await wait(0.1); await snap("bow_side"); c.set_process(true)
		fp.call(true); await wait(0.5); await snap("bow_first"); press.call(false); await wait(0.6)
	if want("crowd"):
		put.call(g.world.at(-9, 5, 0.3), 2.1, -0.12); await wait(14.0)
		c.set_process(false)
		c.cam.global_transform = Transform3D(Basis.IDENTITY, g.world.at(-13, 9, 5.0)).looking_at(g.world.at(0, 0, 1.0))
		await wait(0.2); await snap("crowd")
		print("draws %d  triangles %d  fighters %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), g.fighters.size()])
		Input.action_press("scores"); await wait(0.4); await snap("scores"); Input.action_release("scores")
	if want("tour"):
		var b: float = g.world.m.base
		put.call(g.world.at(-b, 0, 0.3), 1.57, 0.0); await wait(0.8); await snap("m%d_a" % g.world.map)
		put.call(g.world.at(-b * 0.42, 1.0, 0.3), 1.57, 0.02); await wait(0.8); await snap("m%d_b" % g.world.map)
		put.call(g.world.at(2, 24, 0.3), 3.3, 0.0); await wait(0.8); await snap("m%d_c" % g.world.map)
	if want("top"):
		c.set_process(false)
		c.cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, -1, -0.55)), Vector3(0, 70, 40))
		g.world.env.fog_enabled = false
		await wait(0.5); await snap("top%d" % g.world.map)
		g.world.env.fog_enabled = true
		c.set_process(true)
	if want("fp"):
		fp.call(true)
		put.call(g.world.at(-24, 2), 1.6, 0.0)
		for w in [["fists", ""], ["sword", "kite"], ["greatsword", ""], ["lance", "round"], ["katana", ""], ["rapier", "tower"]]:
			g.s_equip(id, w[0], w[1]); f.stamina = 100; await wait(0.5); await snap("fp_" + w[0])
			f.try_attack(0); await wait(Items.attack(w[0], 0)[Items.WIND] * 0.95); await snap("fp_%s_atk" % w[0])
			await wait(0.8)
		c.brain = null
		g.s_equip(id, "sword", "kite")
		g.s_mount(id, 1); await wait(0.6); put.call(g.world.at(-24, 2), 1.6, 0.0); await wait(0.5); await snap("fp_horse")
		g.s_mount(id, 0)
		fp.call(false)
	if want("punch"):
		fp.call(true)
		put.call(g.world.at(-24, 2), 1.6, 0.0)
		for w in ["fists", "sword"]:
			g.s_equip(id, w, "" if w == "fists" else "round"); await wait(0.6)
			for i in 6:
				f.try_attack(0); await wait(0.08 * i + 0.02); await snap("punch_%s%d" % [w, i]); await wait(1.0)
		fp.call(false)
	if want("tp"):
		for w in [["fists", ""], ["sword", "kite"], ["greatsword", ""], ["lance", "round"], ["axe", ""], ["rapier", "spiked"]]:
			g.s_equip(id, w[0], w[1])
			put.call(g.world.at(-24, 2), 1.6, -0.1); await wait(0.5); await snap("tp_" + w[0])
			f.try_attack(0); await wait(Items.attack(w[0], 0)[Items.WIND] * 0.95); await snap("tp_%s_atk" % w[0])
			await wait(0.8)
	if want("moves"):       # directions, kicks and a foe to use them on
		var o: Fighter = g.fighters.values().filter(func(x): return x != f)[0]
		g._brains.clear()
		var part := int(OS.get_cmdline_user_args()[OS.get_cmdline_user_args().find("--part") + 1])
		for m in [[0, "sword"], [1, "greatsword"], [2, "axe"], [3, "rapier"], [5, "fists"], [6, "fists"], [7, "fists"], [8, "fists"], [9, "fists"], [10, "fists"], [11, "fists"]].slice(part * 4, part * 4 + 4):
			g.s_equip(id, m[1], ""); g.s_equip(o.id, "sword", "tower")
			put.call(g.world.at(-31, g.world.road_z(-31)), 1.6, -0.1)
			o.in_move = Vector2.ZERO; o.in_block = false; o.hp = 100; f.hp = 100; f.stamina = 100
			o.global_position = f.global_position + Vector3(1.5, 0, 0); o.yaw = -1.6
			await wait(1.0)
			f.global_position = o.global_position - Vector3(1.5, 0, 0)
			f.try_attack(m[0])
			await wait(Items.attack(m[1], m[0])[Items.WIND] * 1.05); await snap("move%d" % m[0])
			if m[0] in [9, 10]: await wait(0.7); await snap("move%d_down" % m[0])
			await wait(1.6)
	if want("duel"):
		var o: Fighter = g.fighters.values().filter(func(x): return x != f)[0]
		put.call(g.world.at(-24, 2), 1.6, -0.1)
		o.global_position = f.global_position + Vector3(5, 0, 0)
		await wait(0.2); await snap("duel_ask")
		g._asks.clear(); g.sv_duel(o.id, id); await wait(0.2); await snap("duel_asked")
		if f.duel == 0: g.sv_duel(id, o.id)
		await wait(1.0); await snap("duel_count"); await wait(2.6); f.yaw = 1.6; await snap("duel_fight")
	if want("fight"):
		c.brain = BotBrain.new(g, f)
		await wait(9.0)
		for i in 9:
			await wait(1.7); await snap("fight%d" % i)
			if i == 4: fp.call(true)
		c.brain = null
		fp.call(false)
	if want("ride"):
		g.s_equip(id, "lance", "round")
		for h: Horse in g.horses.values():
			if h.rider == 0 and h.alive and not f.mount: g.s_mount(id, h.hid)
		print("same horse twice: ", g.fighters.values().any(func(o): return o != f and o.mount and o.mount == f.mount))
		c.set_process(false)
		put.call(g.world.at(-31, g.world.road_z(-31)), 1.57, 0.0)
		f.byaw = 1.57
		c.set_physics_process(false)
		f.yaw = 1.57
		f.in_move = Vector2(0, 1); f.in_sprint = true; f.in_block = false
		for i in 3:
			await wait(1.3 if i else 0.7)
			c.cam.global_transform = Transform3D(Basis.IDENTITY, f.global_position + Vector3(1.0, 1.7, 5.4)).looking_at(f.global_position + Vector3(0, 1.4, 0))
			await snap("ride%d" % i)
			f.in_block = true
	get_tree().quit()

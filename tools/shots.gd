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
	await get_tree().create_timer(s).timeout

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
		get_tree().quit()
		return
	var f := g.me()
	var c := g.ctl
	g.hud._help.visible = false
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
			g.s_equip(id, w[0], w[1]); await wait(0.5); await snap("fp_" + w[0])
			f.try_attack(0); await wait(Items.attack(w[0], 0)[1] * 0.95); await snap("fp_%s_atk" % w[0])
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
			f.try_attack(0); await wait(Items.attack(w[0], 0)[1] * 0.95); await snap("tp_%s_atk" % w[0])
			await wait(0.8)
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
		g.s_mount(id, 1)
		c.set_process(false)
		put.call(g.world.at(-31, g.world.road_z(-31)), 1.57, 0.0)
		f.byaw = 1.57
		c.set_physics_process(false)
		f.yaw = 1.57
		f.in_move = Vector2(0, 1); f.in_sprint = true; f.in_block = false
		for i in 3:
			for k in 40 if i else 70:
				c.cam.global_transform = Transform3D(Basis.IDENTITY, f.global_position + Vector3(1.5, 2.0, 4.6)).looking_at(f.global_position + Vector3(0, 1.5, 0))
				await get_tree().process_frame
			await snap("ride%d" % i)
			f.in_block = true
	get_tree().quit()

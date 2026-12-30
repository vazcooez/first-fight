extends Node
## godot -- --sheet horses OUT.png : a ridden horse at several speeds and one at rest.
func _ready() -> void:
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = false   # draw only the frames that are kept
	var w := Node3D.new(); add_child(w)
	var e := WorldEnvironment.new(); e.environment = Environment.new(); w.add_child(e)
	var sky := Sky.new(); sky.sky_material = ProceduralSkyMaterial.new(); e.environment.sky = sky; e.environment.background_mode = Environment.BG_SKY; e.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-42, 30, 0); s.light_energy = 1.5; s.shadow_enabled = true; w.add_child(s)
	var g := MeshInstance3D.new(); g.mesh = PlaneMesh.new(); g.mesh.size = Vector2(60, 60); var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.3, 0.28, 0.22); g.material_override = gm; w.add_child(g)
	var hs := []
	for i in 6:
		var h := Horse.new(); h.setup(i, Vector3((i % 3 - 1) * 3.4, 0, -(i / 3) * 4.0), [1.57, 1.57, 1.2, 0.4, 1.57, -0.8][i], i % 3); w.add_child(h); hs.append(h)
		if i in [1, 2, 4]:
			var b := Fighter.make_body(i % 4, i % 2); w.add_child(b); b.rotation.y = h.rotation.y
			b.position = h.position + Vector3.UP * (Horse.SADDLE - Fighter.HIP + 0.08) + Fighter.dir_of(h.rotation.y) * Horse.SEAT
			var ap: AnimationPlayer = b.get_node("AnimationPlayer"); ap.play("Ride")
	var c := Camera3D.new(); w.add_child(c); c.fov = 36; c.position = Vector3(0, 3.0, 10.5); c.rotation_degrees.x = -11; c.current = true
	for k in 40:
		for i in 6: hs[i]._last = hs[i].global_position - Vector3([0, 1.8, 0, 0, 12.0, 6.0][i] / 60.0, 0, 0); hs[i].speed = [0, 1.8, 0, 0, 12.0, 6.0][i]
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[2]); get_tree().quit()

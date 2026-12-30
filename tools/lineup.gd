extends Node
## godot -- --sheet lineup OUT.png [face] : renders all fighters in both colours.
func _ready() -> void:
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = false   # draw only the frames that are kept
	var a := OS.get_cmdline_user_args().slice(2); var face := "face" in a
	var w := Node3D.new(); add_child(w)
	var e := WorldEnvironment.new(); e.environment = Environment.new(); w.add_child(e)
	var sky := Sky.new(); sky.sky_material = ProceduralSkyMaterial.new(); e.environment.sky = sky; e.environment.background_mode = Environment.BG_SKY
	e.environment.tonemap_mode = Environment.TONE_MAPPER_ACES; e.environment.ambient_light_energy = 0.9
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-42, -38, 0); s.light_energy = 1.5; s.shadow_enabled = true; w.add_child(s)
	var g := MeshInstance3D.new(); g.mesh = PlaneMesh.new(); g.mesh.size = Vector2(30, 30); var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.32, 0.30, 0.25); g.material_override = gm; w.add_child(g)
	for i in 8:
		var b := Warriors.body(i % 4, i / 4); w.add_child(b); b.position.x = (i - 3.5) * (0.42 if face else 1.12); b.rotation_degrees.y = -14 if face else [12, -20, 0, 200, 0, 20, 90, 0][i]
	var c := Camera3D.new(); w.add_child(c); c.fov = 24
	c.position = Vector3(0, 1.72, 4.2) if face else Vector3(0, 1.3, 11.5); c.look_at(Vector3(0, 1.70 if face else 0.95, 0)); c.current = true
	for i in 8: await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[0]); get_tree().quit()

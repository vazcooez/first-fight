extends Node
## godot -- --sheet poses OUT.png LOOK Clip:weapon:shield,... : one row per clip, a column per moment.
func _ready() -> void:
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = false   # draw only the frames that are kept
	var a := OS.get_cmdline_user_args().slice(2); var rows := a[2].split(",")
	var w := Node3D.new(); add_child(w)
	var e := WorldEnvironment.new(); e.environment = Environment.new(); w.add_child(e)
	e.environment.background_mode = Environment.BG_COLOR; e.environment.background_color = Color(0.62, 0.66, 0.7); e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.environment.ambient_light_color = Color.WHITE; e.environment.ambient_light_energy = 0.7
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-42, 30, 0); s.light_energy = 1.3; w.add_child(s)
	var ts := [0.0, 0.16, 0.27, 0.34, 0.40, 0.46, 0.52, 0.7]
	for r in rows.size():
		var p := rows[r].split(":")
		for c in ts.size():
			var b := Fighter.make_body(int(a[1]), r % 2); w.add_child(b); b.position = Vector3(c * 1.9, -r * 2.5, 0); b.rotation_degrees.y = 50
			var sk: Skeleton3D = b.find_children("*", "Skeleton3D", true, false)[0]
			if p.size() > 1 and p[1] != "": Fighter.attach_hand(sk, "handslot_r").add_child(Items.model(p[1], 0))
			if p.size() > 2 and p[2] != "": Fighter.attach_hand(sk, "handslot_l").add_child(Fighter.shield_model(p[2], 0))
			var ap: AnimationPlayer = b.get_node("AnimationPlayer"); var l := ap.get_animation(p[0]).length
			ap.play(p[0]); ap.seek(ts[c] if l < 1.2 and l > 0.6 else l * c / (ts.size() - 1.0), true); ap.pause()
	var c := Camera3D.new(); w.add_child(c); c.projection = Camera3D.PROJECTION_ORTHOGONAL; c.size = rows.size() * 2.5
	c.position = Vector3(6.65, -(rows.size() - 1) * 1.25 + 1.15, 20); c.current = true
	for i in 6: await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[0]); get_tree().quit()

class_name PlayerCtl
extends Node3D
## The human at this machine: input, camera (third or first person) and first-person arms.

var game: Node
var f: Fighter
var cam := Camera3D.new()
var first_person := false
var look_yaw := 0.0
var look_pitch := -0.1
var shake := 0.0
var brain: BotBrain           # drives the player when testing with --autoplay
var killer := 0

var _dist := 3.8
var _vm: Node3D
var _vm_nodes := {}
var _vm_r: BoneAttachment3D
var _vm_l: BoneAttachment3D
var _bob := 0.0
var _tilt := 0.0
var _sway := Vector2.ZERO
var _eye := Vector3.ZERO


func _ready() -> void:
	cam.far = 400
	cam.near = 0.05
	cam.current = not Net.headless
	add_child(cam)
	first_person = Cfg.first_person
	cam.position = Vector3(0, 16, 34)
	cam.look_at(Vector3(0, 2, 0))


func attach(nf: Fighter) -> void:
	f = nf
	if _vm:
		_vm.queue_free()
		_vm = null
	if not f: return
	if "--autoplay" in OS.get_cmdline_user_args():
		brain = BotBrain.new(game, f)
		if not multiplayer.is_server(): game.world.bake_nav()
	_build_viewmodel()
	_apply_view()


func capture(on: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


func on_spawn() -> void:
	look_yaw = f.yaw
	look_pitch = -0.08
	killer = 0
	game.hud.on_spawn()
	if brain: brain.reset()
	elif not game.hud.blocking_input(): capture(true)
	_apply_view()


func on_death(by: int) -> void:
	killer = by
	shake = 0.5
	game.hud.on_death(by)
	_apply_view()


func on_hurt(from: Vector3, dmg: int, res: int, _stun: float) -> void:
	shake = maxf(shake, clampf(dmg / 60.0, 0.08, 0.5))
	if dmg > 0 and res != Game.HORSE:
		game.hud.hurt(dmg)
		var d := from - f.global_position
		game.hud.hurt_dir(angle_difference(look_yaw, atan2(d.x, d.z)))


func on_mount() -> void:
	_apply_view()


# --- first-person arms -------------------------------------------------------

func _build_viewmodel() -> void:
	_vm = Fighter.make_body(f.look, f.skin)
	for c in _vm.find_children("*", "MeshInstance3D", true, false):
		if not "Arm" in c.name:
			c.visible = false
	var sk: Skeleton3D = _vm.find_children("*", "Skeleton3D", true, false)[0]
	_vm_r = Fighter.attach_hand(sk, "handslot.r")
	_vm_l = Fighter.attach_hand(sk, "handslot.l")
	cam.add_child(_vm)
	_vm.rotation.y = PI
	_vm_nodes = Fighter.build_tree(_vm.get_node("AnimationPlayer"))
	on_equip()


func on_equip() -> void:
	if not _vm: return
	for h in [_vm_r, _vm_l]:
		for c in h.get_children():
			h.remove_child(c)
			c.queue_free()
	_vm_r.add_child(Items.model(f.weapon, f.skin))
	if f.shield != "":
		_vm_l.add_child(Fighter.shield_model(f.shield, f.skin))
	_vm_nodes.idle.animation = f.nodes.idle.animation
	for c: MeshInstance3D in _vm.find_children("*", "MeshInstance3D", true, false):
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in c.mesh.get_surface_count():
			var src := c.get_active_material(i)
			if src is StandardMaterial3D and not src.use_z_clip_scale:
				var m: StandardMaterial3D = src.duplicate()
				# keep arms and weapon from poking through walls
				m.use_z_clip_scale = true
				m.z_clip_scale = 0.12
				m.use_fov_override = true
				m.fov_override = 72
				c.material_override = null
				c.set_surface_override_material(i, m)
	_apply_view()


func on_attack(slot: String, clip: String, s: float) -> void:
	if _vm:
		Fighter.shot(_vm_nodes, "atk" if not clip.ends_with("Kick") else slot, clip, s)


func _apply_view() -> void:
	var fp := first_person and f != null and f.alive
	if _vm: _vm.visible = fp
	if f: f.set_first_person(fp)


# --- input -------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if not f or game.hud.blocking_input(): return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s: float = 0.0022 * Cfg.sens
		look_yaw = wrapf(look_yaw - e.relative.x * s, -PI, PI)
		look_pitch = clampf(look_pitch - e.relative.y * s * (-1.0 if Cfg.invert_y else 1.0), -1.25, 1.1)
		_sway = (_sway + e.relative * 0.0004).limit_length(0.05)
	elif e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not brain:
		capture(true)
		get_viewport().set_input_as_handled()
		return
	if e.is_echo(): return
	if e.is_action_pressed("view"):
		first_person = not first_person
		Cfg.first_person = first_person
		Cfg.save()
		_apply_view()
	if not f.alive: return
	if e.is_action_pressed("attack"): f.try_attack(0)
	elif e.is_action_pressed("heavy"): f.try_attack(1)
	elif e.is_action_pressed("dodge"): f.try_dodge(_move())
	elif e.is_action_pressed("jump"): f.in_jump = true
	elif e.is_action_pressed("use"): game.c_use.rpc_id(1)
	elif e.is_action_pressed("drop"): game.c_drop.rpc_id(1)


func _move() -> Vector2:
	return Vector2(Input.get_axis("left", "right"), Input.get_axis("back", "fwd"))


func _physics_process(delta: float) -> void:
	if not f or not f.alive: return
	if brain:
		brain.think(delta)
		look_yaw = f.yaw
		look_pitch = f.pitch
		return
	var ok: bool = not game.hud.blocking_input()
	f.yaw = look_yaw
	f.pitch = look_pitch
	f.in_move = _move() if ok else Vector2.ZERO
	f.in_sprint = ok and Input.is_action_pressed("sprint")
	f.in_block = ok and Input.is_action_pressed("block")


# --- camera ------------------------------------------------------------------

func _process(delta: float) -> void:
	if not f or Net.headless: return
	shake = maxf(0.0, shake - delta * 1.6)
	var base := f.global_position
	var aim := Basis(Vector3.UP, look_yaw + PI) * Basis(Vector3.RIGHT, look_pitch)
	var up := Horse.SADDLE - 0.35 if f.mount else 0.0
	var sp := f.ground_vel.length()
	_bob += delta * (sp * 1.6 + 1.5)
	if not f.alive:
		var k: Fighter = game.fighters.get(killer)
		if k and k != f:
			var d := k.global_position - base
			look_yaw = lerp_angle(look_yaw, atan2(d.x, d.z), 1.0 - exp(-3.0 * delta))
		look_pitch = lerpf(look_pitch, -0.35, 1.0 - exp(-3.0 * delta))
		_place(base + Vector3.UP * 1.0, aim, 5.0, delta)
	elif first_person:
		var bob := sin(_bob * 1.4) * 0.03 * clampf(sp / 6.0, 0, 1)
		if f.mount: bob = absf(sin(f.mount.gait)) * 0.12 * clampf(sp / 12.0, 0, 1)
		cam.global_transform = Transform3D(aim, base + Vector3(0, 1.62 + up + bob, 0) + Fighter.dir_of(f.byaw) * (0.12 if not f.mount else 0.0))
		_viewmodel(delta, sp)
	else:
		var side := aim.x * (0.95 if not f.mount else 1.1)
		_place(base + Vector3.UP * (2.1 + up) + side, aim, 5.8 if f.mount else 4.1, delta)
	if shake > 0.0:
		var s := shake * shake * 0.12
		cam.rotate_object_local(Vector3.RIGHT, randf_range(-s, s))
		cam.rotate_object_local(Vector3.FORWARD, randf_range(-s, s))
	var want: float = Cfg.fov + (8.0 if f.sprinting and sp > 5 else 0.0)
	cam.fov = lerpf(cam.fov, want, 1.0 - exp(-7.0 * delta))


func _place(pivot: Vector3, aim: Basis, dist: float, delta: float) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.22
	q.shape = s
	q.collision_mask = 1
	q.transform.origin = f.global_position + Vector3.UP * (pivot.y - f.global_position.y)
	var space := get_world_3d().direct_space_state
	q.motion = pivot - q.transform.origin
	pivot = q.transform.origin + q.motion * space.cast_motion(q)[0]
	q.transform.origin = pivot
	q.motion = aim.z * dist
	var d := dist * space.cast_motion(q)[0]
	_dist = d if d < _dist else lerpf(_dist, d, 1.0 - exp(-6.0 * delta))
	cam.global_transform = Transform3D(aim, pivot + aim.z * _dist)


func _viewmodel(delta: float, sp: float) -> void:
	_sway = _sway.lerp(Vector2.ZERO, 1.0 - exp(-8.0 * delta))
	var run := clampf(sp / 6.0, 0, 1)
	# one-handed gear is carried low by the body clips, so tip it up into view
	var raised: bool = f.weapon != "lance" and not Items.WEAPONS[f.weapon].two and (f.weapon != "fists" or f.shield != "")
	var tilt := 0.0
	if raised: tilt = 0.25 if Fighter.now() < f.busy_until else 0.5
	_tilt = lerpf(_tilt, tilt, 1.0 - exp(-12.0 * delta))
	var off := Vector3(sin(_bob * 0.7) * 0.02 * run - _sway.x, -1.42 + sin(_bob * 1.4) * 0.015 * run + _sway.y, -0.16)
	_vm.transform = Transform3D(Basis(Vector3.RIGHT, _tilt), Vector3(0.05, -0.17, -0.22) * minf(_tilt * 2.0, 1.0)) * Transform3D(Basis(Vector3.UP, PI), off)
	var t: AnimationTree = _vm_nodes.tree
	_vm_nodes.guard_anim.animation = f.nodes.guard_anim.animation
	t["parameters/guard/blend_amount"] = lerpf(t["parameters/guard/blend_amount"], 1.0 if f.blocking else 0.0, 1.0 - exp(-14.0 * delta))

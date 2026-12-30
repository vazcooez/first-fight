class_name PlayerCtl
extends Node3D
## The human at this machine: input, camera (third or first person).

var game: Node
var f: Fighter
var cam := Camera3D.new()
var first_person := false
var look_yaw := 0.0
var look_pitch := -0.1
var shake := 0.0
var brain: BotBrain           # drives the player when testing with --autoplay
var killer := 0

var swing_dir := -1           # direction the mouse is choosing: Items.RIGHT..STAB, or -1

var _dist := 2.9
var _bob := 0.0
var _mouse := Vector2.ZERO
var _side := 0
var _eye := Vector3.ZERO
var _eyed := false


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
	if not f: return
	if "--autoplay" in OS.get_cmdline_user_args():
		brain = BotBrain.new(game, f)
		if not multiplayer.is_server(): game.world.bake_nav()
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


func on_equip() -> void:
	pass


func on_attack(_slot: String, _clip: String, _s: float) -> void:
	pass


func _apply_view() -> void:
	_eyed = false
	if f: f.set_first_person(first_person and f.alive)


## Direction of the next blow: where the mouse is moving, or the other side from last time.
func _pick() -> int:
	if swing_dir >= 0: return swing_dir
	if f.weapon == "fists" or f.weapon == "rapier": return Items.STAB
	_side = 1 - _side
	return _side


# --- input -------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if not f or game.hud.blocking_input(): return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s: float = 0.0022 * Cfg.sens
		look_yaw = wrapf(look_yaw - e.relative.x * s, -PI, PI)
		look_pitch = clampf(look_pitch - e.relative.y * s * (-1.0 if Cfg.invert_y else 1.0), -1.25, 1.1)
		_mouse = (_mouse + e.relative * s * 14.0).limit_length(1.6)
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
	if e.is_action_pressed("attack"): f.try_attack(_pick())
	elif e.is_action_pressed("heavy"): f.try_attack(_pick(), true)
	elif e.is_action_pressed("kick"): f.try_kick(_move())
	elif e.is_action_pressed("sweep"): f.try_kick(_move(), true)
	elif e.is_action_pressed("duel"): game.c_duel.rpc_id(1, duel_target())
	elif e.is_action_pressed("refuse") and game.ask_until > Fighter.now():
		game.ask_from = 0
		game.ask_until = 0.0
		game.c_duel_no.rpc_id(1)
	elif e.is_action_pressed("dodge"): f.try_dodge(_move())
	elif e.is_action_pressed("jump"): f.in_jump = true
	elif e.is_action_pressed("use"): game.c_use.rpc_id(1)
	elif e.is_action_pressed("drop"): game.c_drop.rpc_id(1)


func _move() -> Vector2:
	return Vector2(Input.get_axis("left", "right"), Input.get_axis("back", "fwd"))


## Whoever the player is looking at, close enough to be challenged.
func duel_target() -> int:
	var best := 0
	var top := 0.93
	for o: Fighter in game.fighters.values():
		if o == f or not o.alive or o.duel: continue
		var d := o.global_position + Vector3.UP * 1.2 - cam.global_position
		if o.global_position.distance_to(f.global_position) > Game.DUEL_RANGE: continue
		var a := d.normalized().dot(-cam.global_basis.z)
		if a > top:
			top = a
			best = o.id
	return best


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
	f.in_draw = ok and f.weapon == "bow" and Input.is_action_pressed("attack")
	if f.weapon == "bow": f.aim_dir = _aim()


## From the bow to whatever is under the crosshair.
func _aim() -> Vector3:
	var fwd := -cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(cam.global_position + fwd * (_dist + 0.6 if not first_person else 0.6), cam.global_position + fwd * 120.0, 1 | 2, [f.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var to: Vector3 = hit.position if hit else q.to
	return (to - f.arrow_from(f.global_position)).normalized()


# --- camera ------------------------------------------------------------------

func _process(delta: float) -> void:
	if not f or Net.headless: return
	shake = maxf(0.0, shake - delta * 1.6)
	_mouse *= exp(-7.0 * delta)
	if _mouse.length() < 0.22: swing_dir = -1
	elif absf(_mouse.x) > absf(_mouse.y): swing_dir = Items.RIGHT if _mouse.x > 0 else Items.LEFT
	else: swing_dir = Items.OVER if _mouse.y < 0 else Items.STAB
	var base := f.global_position
	var aim := Basis(Vector3.UP, look_yaw + PI) * Basis(Vector3.RIGHT, look_pitch)
	var up := Horse.SADDLE - 0.75 if f.mount else 0.0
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
		# ride on the head, at eye level, with the jolts of the animation softened
		var h: Vector3 = f.head_pos() - base
		if not _eyed or h.distance_to(_eye) > 1.2: _eye = h
		_eyed = true
		_eye = _eye.lerp(h, 1.0 - exp(-22.0 * delta))
		cam.global_transform = Transform3D(aim, base + _eye + Vector3.UP * 0.03 - Vector3(aim.z.x, 0, aim.z.z).normalized() * 0.07)
	else:
		var side := aim.x * (0.55 if not f.mount else 0.75)
		_place(base + Vector3.UP * (1.72 + up) + side, aim, 4.3 if f.mount else 2.75, delta)
	if shake > 0.0:
		var s := shake * shake * 0.12
		cam.rotate_object_local(Vector3.RIGHT, randf_range(-s, s))
		cam.rotate_object_local(Vector3.FORWARD, randf_range(-s, s))
	var want: float = Cfg.fov + (8.0 if f.sprinting and sp > 5 else 0.0)
	if f.drawing: want -= 14.0 * f.draw_power()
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

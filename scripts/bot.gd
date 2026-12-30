class_name BotBrain
extends RefCounted
## Drives a Fighter with the same inputs a player has.

var game: Node
var f: Fighter
var target: Fighter
var goal := Vector3.ZERO
var skill := 0.6
var _think := 0.0
var _path := PackedVector3Array()
var _pi := 0
var _repath := 0.0
var _strafe := 1.0
var _block_until := 0.0
var _next_attack := 0.0
var _stuck := 0.0
var _last := Vector3.ZERO
var _want_horse := false
var _want_gear := true
var _pass_until := 0.0
var _use_at := 0.0
var _react := 0.0
var _seen_attack := {}
var _sees := false       # an archer's clear line to the target
var _hold := 0.0
var _archer: Fighter = null   # someone taking aim at this bot
var _cover := 0.0             # shield up until then
var _miss := Vector2.ZERO


func _init(g: Node, fighter: Fighter) -> void:
	game = g
	f = fighter
	skill = randf_range(0.35, 0.85)
	reset()


func reset() -> void:
	target = null
	_path = PackedVector3Array()
	_want_horse = randf() < 0.3
	_want_gear = true
	_think = randf() * 0.3


func think(delta: float) -> void:
	f.in_move = Vector2.ZERO
	f.in_sprint = false
	f.in_block = false
	f.in_draw = false
	if not f.alive or not game.fighting(): return
	var t := Fighter.now()
	var pos := f.global_position
	_think -= delta
	if _think <= 0.0:
		_think = randf_range(0.25, 0.45)
		_decide(pos, t)
	var foe := target if is_instance_valid(target) and target.alive else null
	if foe:
		var d := foe.global_position - pos
		var dist := Vector2(d.x, d.z).length()
		if f.weapon == "bow" and f.arrows > 0 and _sees and dist < 34.0 and (dist > 3.0 or not game.allowed(f, Items.FRONT)):
			_shoot(foe, d, dist, delta, t)
			return
		if dist < (12.0 if f.mount else 6.5) or f.duel:
			_fight(foe, d, dist, delta, t)
			return
	_travel(pos, delta, t)
	# cover up when an archer takes aim
	if is_instance_valid(_archer) and t < _cover:
		_face(atan2(_archer.global_position.x - pos.x, _archer.global_position.z - pos.z), 0.0, delta, 12.0)
		f.in_block = true
		f.in_sprint = false


func _decide(pos: Vector3, t: float) -> void:
	target = null
	var best := (26.0 if f.weapon != "bow" else 36.0) if game.mode != Game.FREE else 90.0
	for o: Fighter in game.fighters.values():
		if not game.hostile(f, o) or not o.alive: continue
		var d := pos.distance_to(o.global_position)
		if o.drawing and f.shield != "" and not f.mount and d < 35.0 and randf() < skill:
			var to := pos - o.global_position
			if absf(angle_difference(o.yaw, atan2(to.x, to.z))) < 0.15:
				_archer = o
				_cover = t + 1.1
		if o.mount and not f.mount: d += 4
		if d < best:
			best = d
			target = o
	_sees = f.weapon == "bow" and target != null and game._sv_ray(f.arrow_from(pos), target.global_position + Vector3.UP * 1.3)
	if f.duel == 0 and best > 4.0:
		var k := _find_supply(pos)
		if k:
			goal = game.items[k].pos
			_sees = false
			return
	if f.weapon == "bow" and f.arrows <= 0 and f.duel == 0 and t > _use_at:
		_use_at = t + 1.0
		if f.is_bot: game.sv_drop(f.id)
		else: game.c_drop.rpc_id(1)
	if t > _use_at and best > 5.0 and f.duel == 0:
		if f.weapon == "fists" or (f.shield == "" and not Items.two(f.weapon) and _want_gear):
			var k := _find_item(pos, 22.0)
			if k:
				goal = game.items[k].pos
				if pos.distance_to(goal) < 2.0:
					_use(t)
					if f.weapon != "fists" and randf() < 0.5: _want_gear = false
				return
		if _want_horse and not f.mount:
			var h: Horse = game.nearest_horse(pos, 24.0)
			if h:
				goal = h.global_position
				if pos.distance_to(goal) < 2.6: _use(t)
				return
			_want_horse = false
	if target and (game.mode == Game.FREE or best < 18.0 or randf() < 0.3):
		goal = target.global_position
	else:
		# hold or contest the banner, spread around it
		var a := float(f.id) * 2.4
		var p: Vector3 = game.flag_pos()
		goal = game.world.at(p.x + cos(a) * 4.0, p.z + sin(a) * 4.0)


func _use(t: float) -> void:
	_use_at = t + 0.6
	if f.is_bot: game.sv_use(f.id)
	else: game.c_use.rpc_id(1)


## A flask when hurt, or a bundle when the quiver runs low.
func _find_supply(pos: Vector3) -> int:
	var best := 0
	var r := 18.0
	for k in game.items:
		var it: String = game.items[k].item
		if not Items.SUPPLIES.has(it) or not game.wants(f, it): continue
		if it == "potion" and f.hp > 55 or it == "arrows" and f.arrows > 3: continue
		var d: float = pos.distance_to(game.items[k].pos)
		if d < r:
			r = d
			best = k
	return best


## Archery: lead the target, allow for the drop, and miss a little.
func _shoot(foe: Fighter, d: Vector3, dist: float, delta: float, t: float) -> void:
	if randf() < delta * 0.5: _strafe = -_strafe
	f.in_move = Vector2(_strafe * 0.4, -0.6 if dist < 8.0 else 0.0)
	var time := dist / Items.arrow_speed(0.95)
	var at: Vector3 = d + foe.velocity * time + Vector3.UP * (1.15 + (Horse.SADDLE - 0.85 if foe.mount else 0.0) - 1.52 - (Horse.SADDLE - 0.85 if f.mount else 0.0) + 0.5 * Arrow.GRAVITY * time * time)
	var flat := Vector2(at.x, at.z).length()
	_face(atan2(at.x, at.z) + _miss.x, atan2(at.y, flat) + _miss.y, delta, 9.0)
	if not f.drawing:
		_hold = t + Items.DRAW + randf_range(0.1, 0.9 - 0.5 * skill)
		var wild := lerpf(0.055, 0.014, skill)
		_miss = Vector2(randfn(0.0, wild), randfn(0.0, wild * 0.5))
	f.in_draw = f.stamina > 15 and not (f.drawing and t > _hold)


func _find_item(pos: Vector3, r: float) -> int:
	var best := 0
	for k in game.items:
		var it: String = game.items[k].item
		if Items.SUPPLIES.has(it): continue
		if Items.is_shield(it):
			if f.shield != "" or Items.two(f.weapon) or f.weapon == "fists": continue
		elif f.weapon != "fists": continue
		var d: float = pos.distance_to(game.items[k].pos) * (1.0 + 0.4 * sin(f.id * 3.7 + k))
		if _want_horse and it == "lance": d *= 0.4
		if d < r:
			r = d
			best = k
	return best


func _travel(pos: Vector3, delta: float, t: float) -> void:
	_repath -= delta
	if _repath <= 0.0:
		_repath = randf_range(0.6, 1.0)
		var map := f.get_world_3d().navigation_map
		_path = NavigationServer3D.map_get_path(map, pos, goal, true) if NavigationServer3D.map_get_iteration_id(map) > 0 else PackedVector3Array()
		_pi = 0
	var next := goal
	while _pi < _path.size() and Vector2(_path[_pi].x - pos.x, _path[_pi].z - pos.z).length() < (1.8 if f.mount else 0.8):
		_pi += 1
	if _pi < _path.size(): next = _path[_pi]
	var d := next - pos
	d.y = 0
	var far := Vector2(goal.x - pos.x, goal.z - pos.z).length()
	if far < 1.4:
		_face(f.yaw + sin(t + f.id) * 0.02, 0.0, delta, 3.0)
		return
	_face(atan2(d.x, d.z), 0.0, delta, 9.0)
	f.in_move = Vector2(0, 1)
	f.in_sprint = f.stamina > 45 or (f.sprinting and f.stamina > 15)
	# wedged against something: hop and sidestep
	if pos.distance_to(_last) < 0.02: _stuck += delta
	else: _stuck = maxf(0.0, _stuck - delta * 2)
	_last = pos
	if _stuck > 0.5:
		f.in_move = Vector2(_strafe, 0.2)
		f.in_jump = _stuck > 0.9
		if _stuck > 1.3:
			_stuck = 0.0
			_strafe = -_strafe
			if f.mount and randf() < 0.4:
				_want_horse = false
				_use(t)


func _face(yaw: float, pitch: float, delta: float, rate: float) -> void:
	f.yaw = lerp_angle(f.yaw, yaw, 1.0 - exp(-rate * delta))
	f.pitch = lerpf(f.pitch, pitch, 1.0 - exp(-rate * delta))


func _fight(foe: Fighter, d: Vector3, dist: float, delta: float, t: float) -> void:
	var my_eye := 1.15 + (Horse.SADDLE if f.mount else 0.0)
	var aim_h := 1.1 + (Horse.SADDLE if foe.mount and int(t) % 3 != 0 else 0.0)
	var pitch := atan2(d.y + aim_h - my_eye, maxf(dist, 0.6))
	var a := Items.attack(f.weapon, Items.RIGHT)
	var reach: float = a[Items.REACH] + Fighter.RADIUS
	if not game.allowed(f, Items.RIGHT): reach = 1.9 + Fighter.RADIUS
	if f.mount:
		_joust(foe, d, dist, pitch, reach, delta, t)
		return
	_face(atan2(d.x, d.z), pitch, delta, 7.0 + skill * 7.0)
	if randf() < delta * 0.7: _strafe = -_strafe
	# defend against a swing that is on its way
	var foe_swing: bool = foe.busy_until > t and dist < 4.5
	if foe_swing and _seen_attack.get(foe.id, 0.0) != foe.busy_until:
		_seen_attack[foe.id] = foe.busy_until
		var r := randf()
		if r < skill * 0.75 and f.stamina > 20:
			_react = t + randf_range(0.05, 0.2)
			_block_until = t + randf_range(0.45, 0.8)
		elif r > 0.93:
			f.try_dodge(Vector2(_strafe, -0.3))
	if t < _block_until and t > _react:
		f.in_block = true
		f.in_move = Vector2(_strafe * 0.4, 0.1)
		if f.shield != "" and randf() < delta * 1.2: f.try_attack(Items.BASH)
		return
	var fwd := 1.0 if dist > reach * 0.85 else (-0.7 if dist < reach * 0.5 else 0.1)
	if f.stamina < 22: fwd = -0.8
	f.in_move = Vector2(_strafe * 0.55, fwd)
	f.in_sprint = dist > 4.5
	if dist < reach + 0.35 and t > _next_attack and f.stamina > 25:
		if _strike(foe, dist):
			_next_attack = t + randf_range(0.45, 1.5) * (1.45 - skill)


## Mounted: gallop through the target, swing in passing, then wheel round.
func _joust(foe: Fighter, d: Vector3, dist: float, pitch: float, reach: float, delta: float, t: float) -> void:
	var to := atan2(d.x, d.z)
	if t < _pass_until:
		_face(f.byaw, 0.0, delta, 6)
		f.in_move = Vector2(0, 1)
		f.in_sprint = true
		if _pass_until - t < 0.1 and dist < 7: _pass_until = t + 0.2
		return
	_face(to, pitch, delta, 8)
	f.in_move = Vector2(0, 1)
	f.in_sprint = true
	if f.weapon == "lance" and f.hspeed > 6: f.in_block = true
	elif dist < reach + 1.3 and t > _next_attack:
		if f.try_attack(randi() % 2): _next_attack = t + 0.9
	if dist < 1.7 or (f.hspeed < 2 and dist < 3):
		_pass_until = t + randf_range(1.0, 1.7)


## Picks a blow or a kick that suits the moment and the host's rules.
func _strike(foe: Fighter, dist: float) -> bool:
	var kicks: bool = game.allowed(f, Items.FRONT) and dist < 2.3
	var hands: bool = game.allowed(f, Items.RIGHT)
	if kicks and (not hands or foe.is_down() or randf() < (0.45 if foe.blocking else (0.32 if f.weapon == "fists" else 0.14))):
		var m := Items.FRONT
		var r := randf()
		if foe.is_down(): m = Items.STOMP
		elif foe.blocking: m = Items.FRONT if r < 0.7 else Items.SWEEP
		elif dist < 1.5 and r < 0.4: m = Items.KNEE
		elif r < 0.55: m = Items.LOW
		elif r < 0.75: m = Items.ROUND
		elif r < 0.87: m = Items.SWEEP
		elif r < 0.93 and dist > 1.7: m = Items.FLY
		return f.try_attack(m)
	if not hands: return false
	return f.try_attack([Items.RIGHT, Items.LEFT, Items.OVER, Items.STAB][randi() % 4], randf() < 0.22 or (foe.blocking and randf() < 0.5))

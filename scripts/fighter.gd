class_name Fighter
extends CharacterBody3D
## One combatant. The machine that controls it simulates movement; everyone else interpolates.
## yaw 0 faces +Z. All damage is decided by the server in game.gd.

const LOOK_NAMES := ["Knight", "Huskarl", "Man-at-Arms", "Outlaw"]
const TEAM_COLORS := [Color(0.3, 0.58, 1.0), Color(1.0, 0.32, 0.3)]
const MAX_HP := 100
const WALK := 4.4
const SPRINT := 7.0
const TROT := 6.5
const GALLOP := 12.5
const GRAVITY := 22.0
const F_BLOCK := 1
const F_SPRINT := 2
const F_GROUND := 4
const F_DRAW := 8
const HIP := 0.99      # height of the hips when standing
const RADIUS := 0.45
const INTERP := 0.1

var game: Node
var id := 0
var pname := ""
var team := 0
var skin := 0
var look := 0
var is_bot := false
var controlled := false   # simulated on this machine
var is_local := false     # the human at this keyboard

var alive := true
var hp := MAX_HP
var stamina := 100.0
var weapon := "fists"
var shield := ""
var mount: Horse = null
var epoch := 0

var yaw := 0.0
var pitch := 0.0
var byaw := 0.0
var in_move := Vector2.ZERO
var in_sprint := false
var in_block := false
var in_jump := false
var in_draw := false     # holding the bowstring
var aim_dir := Vector3.ZERO   # where the player's crosshair points, or zero for straight ahead
var drawing := false
var arrows := 0
var blocking := false
var sprinting := false
var grounded := true
var hspeed := 0.0
var busy_until := 0.0
var stun_until := 0.0
var dodge_until := 0.0
var dodge_dir := Vector3.ZERO
var dodge_ready := 0.0
var knock_until := 0.0
var combo := 0
var slow_until := 0.0    # limping from a low kick
var rooted_until := 0.0  # planted while kicking
var down_until := 0.0    # knocked off the feet
var duel := 0            # id of the duel opponent
var duel_from := 0.0

var _draw_from := 0.0
var _let_go := Vector2.ZERO   # draw and time of the last release
var _spent := false      # the string was dropped; press again to draw
var _pull := 0.0         # how far the bow is drawn on screen
var _bow: Array = []     # bow model, two halves of the string, nocked arrow

# server-only bookkeeping
var sv_atk: Array = []
var sv_move := 0
var sv_hit_from := 0.0
var sv_hit_to := 0.0
var sv_hit_set := {}
var sv_block_since := 0.0
var sv_regen_at := 0.0
var sv_dodge_until := 0.0
var sv_respawn_at := 0.0
var sv_net_pos := Vector3.ZERO
var sv_net_time := 0.0
var sv_net_vel := Vector3.ZERO
var sv_budget := 4.0
var sv_trample := {}

var snaps: Array = []
var body: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var tree: AnimationTree
var aim: AimModifier
var hand_r: BoneAttachment3D
var hand_l: BoneAttachment3D
var meshes: Array[MeshInstance3D] = []
var tag: Label3D
var bar: MeshInstance3D
var shape := CollisionShape3D.new()
var capsule := CapsuleShape3D.new()
var nodes := {}
var ground_vel := Vector3.ZERO
var _last := Vector3.ZERO
var _step := 0.0
var _trail: MeshInstance3D
var _trail_pts: Array = []
var _trail_on := Vector2.ZERO
var _flash := 0.0
var _loco := 0.0
var _legs := 0.0
var _still := 1.0
var _fp := false
var _stance := "StanceFist"
var _owed := 0.0
var _frame := 0
var _getup := 0.0


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


static func dir_of(y: float) -> Vector3:
	return Vector3(sin(y), 0, cos(y))


func setup(g: Node, info: Dictionary) -> void:
	game = g
	id = info.id
	pname = info.name
	team = info.team
	skin = game.skin(id)
	look = info.look
	is_bot = info.bot
	name = "F%d" % id
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50)
	shape.shape = capsule
	add_child(shape)
	_size_capsule()
	_build_body()
	_build_tag()
	_trail = MeshInstance3D.new()
	_trail.top_level = true
	_trail.mesh = ImmediateMesh.new()
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail.material_override = m
	add_child(_trail)


func _size_capsule() -> void:
	capsule.radius = 0.7 if mount else 0.42
	capsule.height = 3.2 if mount else 1.9
	shape.position.y = capsule.height * 0.5


# --- model and animation ---------------------------------------------------

static func make_body(look_id: int, team_id: int) -> Node3D:
	var b := Warriors.body(look_id, team_id)
	var ap: AnimationPlayer = b.get_node_or_null("AnimationPlayer")
	if not ap:
		ap = AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		b.add_child(ap)
	if not ap.has_animation_library(""): ap.add_animation_library("", _moves())
	return b


static var _lib: AnimationLibrary
static func _moves() -> AnimationLibrary:
	if not _lib:
		var n: Node = load("res://assets/warriors/moves.glb").instantiate()
		_lib = n.get_node("AnimationPlayer").get_animation_library("")
		n.free()
		for a in ["Idle", "Walk", "Jog", "Sprint", "Air", "Dead", "Stance1H", "Low1H", "Stance2H", "StanceFist", "StanceLance", "StanceBow", "AimBow", "BlockShield", "Block1H", "Block2H", "BlockFist", "Couch", "Ride", "WalkBack"]:
			_lib.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	return _lib


static func attach_hand(sk: Skeleton3D, bone: String) -> BoneAttachment3D:
	var h := BoneAttachment3D.new()
	h.bone_name = bone
	sk.add_child(h)
	return h


func _build_body() -> void:
	body = make_body(look, skin)
	add_child(body)
	skel = body.find_children("*", "Skeleton3D", true, false)[0]
	for c in body.find_children("*", "MeshInstance3D", true, false):
		meshes.append(c)
	hand_r = attach_hand(skel, "handslot_r")
	hand_l = attach_hand(skel, "handslot_l")
	aim = AimModifier.new()
	skel.add_child(aim)
	anim = body.get_node("AnimationPlayer")
	nodes = build_tree(anim)
	tree = nodes.tree
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


const SK := "Rig/Skeleton3D:"
const LOWER := ["pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r", "ball_l", "ball_r"]
const UPPER := ["spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r"]


## Layers, first to last: standing or moving, weapon carried ready, guard, blow, legs that keep moving, air, saddle, whole-body action, death.
static func build_tree(ap: AnimationPlayer) -> Dictionary:
	var n := {}
	var bt := AnimationNodeBlendTree.new()
	n.idle = _clip("StanceFist")
	n.carry_anim = _clip("StanceFist")
	n.guard_anim = _clip("BlockFist")
	bt.add_node("loco", _strides(n.idle))
	bt.add_node("loco_ts", AnimationNodeTimeScale.new())
	bt.connect_node("loco_ts", 0, "loco")
	bt.add_node("loco2", _strides(_clip("Idle")))
	bt.add_node("loco2_ts", AnimationNodeTimeScale.new())
	bt.connect_node("loco2_ts", 0, "loco2")
	var prev := "loco_ts"
	for d in [["carry", n.carry_anim, UPPER], ["guard", n.guard_anim, UPPER], ["atk", null, []], ["legs", null, LOWER], ["air", _clip("Air"), LOWER], ["ride", _clip("Ride"), LOWER], ["full", null, []], ["dead", _clip("Dead"), []]]:
		var node: AnimationNode
		var src: String = d[0] + "_a"
		if d[0] in ["atk", "full"]:
			node = AnimationNodeOneShot.new()
			node.fadein_time = 0.07
			node.fadeout_time = 0.18
			n[d[0] + "_anim"] = _clip("HitChest")
			bt.add_node(src, n[d[0] + "_anim"])
			bt.add_node(d[0] + "_ts", AnimationNodeTimeScale.new())
			bt.connect_node(d[0] + "_ts", 0, src)
			src = d[0] + "_ts"
		else:
			node = AnimationNodeBlend2.new()
			node.sync = true
			if d[0] == "legs": src = "loco2_ts"
			else: bt.add_node(src, d[1])
		if not d[2].is_empty():
			node.filter_enabled = true
			for b in d[2]: node.set_filter_path(SK + b, true)
		bt.add_node(d[0], node)
		bt.connect_node(d[0], 0, prev)
		bt.connect_node(d[0], 1, src)
		prev = d[0]
	bt.connect_node("output", 0, prev)
	var t := AnimationTree.new()
	t.tree_root = bt
	ap.get_parent().add_child(t)
	t.anim_player = t.get_path_to(ap)
	t.active = true
	n.tree = t
	return n


static func _clip(a: String, back := false) -> AnimationNodeAnimation:
	var x := AnimationNodeAnimation.new()
	x.animation = a
	if back: x.play_mode = AnimationNodeAnimation.PLAY_MODE_BACKWARD
	return x


## Standing, walking, jogging and sprinting; negative positions step backwards.
static func _strides(idle: AnimationNodeAnimation) -> AnimationNodeBlendSpace1D:
	var sp := AnimationNodeBlendSpace1D.new()
	sp.min_space = -2
	sp.max_space = 3
	var i := 0
	for d in [[idle, 0.0], [_clip("Walk"), 1.0], [_clip("Jog"), 2.0], [_clip("Sprint"), 3.0], [_clip("Walk", true), -1.0], [_clip("Jog", true), -2.0]]:
		sp.add_blend_point(d[0], d[1], -1, "p%d" % i)
		i += 1
	return sp


static func shot(n: Dictionary, slot: String, clip: String, scale := 1.0) -> void:
	n[slot + "_anim"].animation = clip
	n.tree["parameters/%s_ts/scale" % slot] = scale
	n.tree["parameters/%s/request" % slot] = AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE


func _build_tag() -> void:
	tag = Label3D.new()
	tag.text = pname
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.outline_size = 12
	tag.pixel_size = 0.006
	tag.modulate = TEAM_COLORS[skin].lightened(0.35)
	tag.outline_modulate = Color(0, 0, 0, 0.75)
	add_child(tag)
	bar = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 0.11)
	bar.mesh = q
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/hpbar.gdshader")
	m.set_shader_parameter("tint", TEAM_COLORS[skin])
	bar.material_override = m
	add_child(bar)


func set_first_person(on: bool) -> void:
	_fp = on
	aim.first_person = on
	_show_stance()


func _show_stance() -> void:
	var st := "Low1H" if _fp and _stance == "Stance1H" else _stance
	nodes.idle.animation = st
	nodes.carry_anim.animation = st


func head_pos() -> Vector3:
	return skel.global_transform * aim.head_at


func equip(w: String, s: String) -> void:
	weapon = w
	shield = s
	for h in [hand_r, hand_l]:
		for c in h.get_children():
			h.remove_child(c)
			c.queue_free()
	_bow = []
	set_drawing(false)
	if w == "bow": _string_bow()
	else: hand_r.add_child(Items.model(w, skin))
	if s != "":
		hand_l.add_child(shield_model(s, skin))
	var style: String = Items.WEAPONS[w].style
	var st: String = {"One": "Stance1H", "Two": "Stance2H", "Lance": "StanceLance", "Bow": "StanceBow"}.get(style, "StanceFist" if s == "" else "Stance1H")
	_stance = st
	_show_stance()
	game.on_equip(self)


func _string_bow() -> void:
	var b := Items.model("bow", skin)
	hand_l.add_child(b)
	_bow = [b]
	for i in 2:
		_bow.append(Items.part(hand_l, Items.cyl(0.0022, 0.0022, 1.0, 5), Vector3.ZERO, Items.mat(Color(0.8, 0.76, 0.66))))
	var a := Items.model("arrow")
	hand_l.add_child(a)
	_bow.append(a)


## Bends the bow and runs the string from its tips to the drawing hand.
func _draw_bow() -> void:
	if _bow.is_empty(): return
	var bend := Vector3(1.0 + 0.8 * _pull, 1.0 - 0.09 * _pull, 1.0)
	_bow[0].scale = bend
	var nock := Vector3(0.163 * bend.x, 0, 0)
	if _pull > 0.02:
		var h: Vector3 = hand_l.global_transform.affine_inverse() * hand_r.global_position
		nock = nock.lerp(h, clampf(_pull * 3.0, 0.0, 1.0))
	for i in 2:
		var tip := Vector3(0.163, 0.81 * (1 - 2 * i), 0) * bend
		var d := tip - nock
		_bow[1 + i].transform = Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())) * Basis.from_scale(Vector3(1, d.length(), 1)), (tip + nock) * 0.5)
	_bow[3].visible = _pull > 0.02
	if _bow[3].visible:
		_bow[3].transform = Transform3D(Basis(Quaternion(Vector3.UP, (Vector3(0, 0.02, 0.022) - nock).normalized())), nock)


static func shield_model(s: String, t: int) -> Node3D:
	var m := Items.model(s, t)
	m.position = Vector3(0, 0, 0.0)
	return m


func set_mount(h: Horse) -> void:
	if mount and mount != h:
		mount.rider = 0
		mount.airborne = false
		mount.idle_since = now()
		mount.set_solid(mount.alive)
	mount = h
	hspeed = 0.0
	if h:
		h.rider = id
		h.set_solid(false)
		byaw = h.rotation.y
		if controlled:
			global_position = h.global_position
		snaps.clear()
	_size_capsule()


# --- actions ---------------------------------------------------------------

func can_act() -> bool:
	var t := now()
	return alive and t >= busy_until and t >= stun_until and t >= dodge_until and game.fighting()


func try_attack(move: int, heavy := false) -> bool:
	if weapon == "bow" and move < Items.BASH: return false
	if not can_act():
		return false
	if in_block and shield != "" and not mount and move < Items.BASH and game.allowed(self, Items.BASH):
		move = Items.BASH
	if not game.allowed(self, move):
		if is_local: game.hud.refuse(move)
		return false
	if stamina < Items.attack(weapon, move, heavy)[Items.COST] * 0.5:
		if is_local:
			game.hud.flash_stamina()
		return false
	play_attack(move, heavy)
	if is_bot: game.sv_attack(id, move, heavy)
	else: game.c_attack.rpc_id(1, move, heavy)
	return true


## Picks the kick that suits the moment: d is the movement input.
func try_kick(d: Vector2, sweep := false) -> bool:
	var m := Items.FRONT
	var foe: Fighter = game.nearest_foe(self, 1.9)
	if sweep: m = Items.SWEEP
	elif not grounded or (sprinting and hspeed_now() > 5.0): m = Items.FLY
	elif foe and foe.is_down(): m = Items.STOMP
	elif absf(d.x) > 0.5: m = Items.ROUND
	elif d.y < -0.1: m = Items.LOW
	elif d.y > 0.1 and foe and foe.global_position.distance_to(global_position) < 1.45: m = Items.KNEE
	return try_attack(m)


func hspeed_now() -> float:
	return Vector2(velocity.x, velocity.z).length()


func is_down() -> bool:
	return now() < down_until


func play_attack(move: int, heavy: bool) -> void:
	var a := Items.attack(weapon, move, heavy)
	busy_until = now() + a[Items.TOTAL]
	combo += 1
	var s: float = Items.IMPACT / a[Items.WIND]
	var kick := Items.is_kick(move)
	var slot := "full" if kick else "atk"
	shot(nodes, slot, a[Items.CLIP], s)
	if kick:
		rooted_until = now() + a[Items.WIND] + 0.16
		if controlled and move in [Items.FLY, Items.KNEE, Items.FRONT, Items.ROUND]:
			velocity = dir_of(yaw) * {Items.FLY: 8.5, Items.KNEE: 4.0, Items.FRONT: 3.0, Items.ROUND: 2.5}[move] + Vector3.UP * (4.2 if move == Items.FLY and grounded else maxf(velocity.y, 0.0) * 0.4)
	_trail_on = Vector2(now() + a[Items.WIND] * 0.7, now() + a[Items.WIND] * 1.35) if weapon != "fists" and move < Items.BASH else Vector2.ZERO
	Sfx.at("swing_fist" if kick or move == Items.BASH else Items.WEAPONS[weapon].sound, global_position + Vector3.UP, 0.0 if is_local else -4.0)
	if is_local:
		game.ctl.on_attack(slot, a[Items.CLIP], s)


# --- the bow ----------------------------------------------------------------

func set_drawing(on: bool) -> void:
	if on == drawing: return
	if on: _draw_from = now()
	else: _let_go = Vector2(draw_power(), now())
	drawing = on


## How far the string is drawn, 0 to 1.
func draw_power() -> float:
	return clampf((now() - _draw_from) / Items.DRAW, 0.0, 1.0) if drawing else 0.0


## The strongest shot the server accepts; clients report the draw a little late.
func sv_max_power() -> float:
	return minf(1.0, maxf(draw_power(), _let_go.x if now() - _let_go.y < 0.5 else 0.0) + 0.3)


## Where an arrow leaves the bow.
func arrow_from(at: Vector3) -> Vector3:
	return at + Vector3.UP * (1.52 + (Horse.SADDLE - 0.85 if mount else 0.0))


func _bow_step(free: bool) -> void:
	var t := now()
	var ready_: bool = weapon == "bow" and free and arrows > 0 and t >= busy_until and t >= dodge_until and not in_block
	if not in_draw: _spent = false
	if drawing and not ready_:
		_spent = true
		set_drawing(false)
	elif drawing and not in_draw:
		var p := draw_power()
		set_drawing(false)
		if p < 0.12: return
		var d := aim_dir if aim_dir != Vector3.ZERO else dir_of(yaw) * cos(pitch) + Vector3.UP * sin(pitch)
		play_loose()
		if is_bot: game.sv_loose(id, d, p)
		else: game.c_loose.rpc_id(1, d, p)
	elif in_draw and ready_ and not _spent:
		set_drawing(true)


func play_loose() -> void:
	busy_until = now() + Items.RELOAD
	_pull = 0.0
	shot(nodes, "atk", "LooseBow", 1.0)
	Sfx.at("bow", global_position + Vector3.UP, 0.0 if is_local else -3.0)


## Leaves an arrow standing in the body, or in the shield that stopped it.
func stick_arrow(at: Vector3, v: Vector3, in_shield: bool) -> void:
	if Net.headless or (is_local and _fp and not in_shield): return
	var a := Items.model("arrow")
	var holder: BoneAttachment3D = hand_l if in_shield and shield != "" else null
	if not holder:
		for c in skel.get_children():
			if c is BoneAttachment3D and c.bone_name == "spine_02": holder = c
		if not holder: holder = attach_hand(skel, "spine_02")
	holder.add_child(a)
	# pull the point to the skin: hits are measured against a rounder body than the one on screen
	var core := Vector3(global_position.x, at.y, global_position.z)
	var p := at if holder == hand_l else core + (at - core).limit_length(0.12)
	a.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, v.normalized())), p - v.normalized() * (Arrow.LENGTH - 0.1))
	a.create_tween().tween_callback(a.queue_free).set_delay(12.0)


func _pull_out() -> void:
	for c in skel.get_children():
		if c is BoneAttachment3D and c.bone_name == "spine_02":
			for a in c.get_children(): a.queue_free()


func try_dodge(local_dir: Vector2) -> void:
	if not can_act() or mount or not is_on_floor() or stamina < 15 or now() < dodge_ready:
		return
	var d := local_dir if local_dir.length() > 0.1 else Vector2(0, -1)
	var f := dir_of(yaw)
	dodge_dir = (f * d.y + Vector3(-f.z, 0, f.x) * d.x).normalized()
	dodge_until = now() + 0.34
	dodge_ready = now() + 0.8
	var k := 0
	if absf(d.x) > absf(d.y):
		k = 2 if d.x > 0 else 1
	elif d.y < 0:
		k = 3
	play_dodge(k)
	if is_bot: game.sv_dodge(id, k)
	else: game.c_dodge.rpc_id(1, k)


func play_dodge(k: int) -> void:
	if k == 0: shot(nodes, "full", "Roll", 2.6)
	else: _legs = [0.0, 1.3, -1.3, 0.0][k]
	Sfx.at("dodge", global_position)


func push(v: Vector3, stun: float) -> void:
	if not controlled:
		return
	if mount:
		hspeed *= 0.7
	else:
		velocity += v
		knock_until = now() + 0.22
	if stun > 0.0:
		stun_until = maxf(stun_until, now() + stun)


func show_hit(stun: float, fx := 0) -> void:
	_flash = 1.0
	var t := now()
	if fx == Items.SLOW: slow_until = t + 2.0
	if not alive or stun <= 0.0: return
	busy_until = 0.0
	rooted_until = 0.0
	tree["parameters/atk/request"] = AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT
	if fx == Items.DOWN and not mount:
		down_until = t + stun
		_getup = t + stun - 0.75
		shot(nodes, "full", "Knockdown", 1.3)
	else:
		shot(nodes, "atk", "HitHead" if stun > 0.6 else "HitChest", 0.4 / minf(stun, 0.7) if stun > 0.6 else 1.0)
	if is_local:
		game.ctl.on_attack("atk", "HitChest", 1.0)


func die() -> void:
	alive = false
	hp = 0
	set_mount(null)
	set_drawing(false)
	shape.set_deferred("disabled", true)
	tree["parameters/atk/request"] = AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT
	tree["parameters/dead/blend_amount"] = 1.0
	_getup = 0.0
	shot(nodes, "full", "Death", 1.5)
	Sfx.at("death", global_position)


func respawn(pos: Vector3, y: float, ep: int) -> void:
	set_mount(null)
	alive = true
	hp = MAX_HP
	stamina = 100
	set_drawing(false)
	_pull_out()
	epoch = ep
	global_position = pos
	_last = pos
	sv_net_pos = pos
	sv_net_vel = Vector3.ZERO
	sv_budget = 6.0
	sv_atk = []
	sv_block_since = 0.0
	velocity = Vector3.ZERO
	yaw = y
	byaw = y
	pitch = 0
	busy_until = 0
	stun_until = 0
	dodge_until = 0
	slow_until = 0
	rooted_until = 0
	down_until = 0
	_getup = 0
	duel = 0
	snaps.clear()
	shape.set_deferred("disabled", false)
	tree["parameters/dead/blend_amount"] = 0.0
	tree["parameters/full/request"] = AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT


func flags() -> int:
	return (F_BLOCK if blocking else 0) | (F_SPRINT if sprinting else 0) | (F_GROUND if grounded else 0) | (F_DRAW if drawing else 0)


func apply_flags(f: int) -> void:
	blocking = f & F_BLOCK != 0
	sprinting = f & F_SPRINT != 0
	grounded = f & F_GROUND != 0
	set_drawing(f & F_DRAW != 0)


## Newest known position, used by the server for hit tests.
func auth_pos() -> Vector3:
	return global_position if controlled else sv_net_pos


func push_snap(p: Vector3, y: float, pi: float, b: float, v: Vector3, f: int) -> void:
	snaps.append([now(), p, y, pi, b, v, f])
	if snaps.size() > 20:
		snaps.pop_front()


# --- simulation ------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if controlled:
		if alive:
			_simulate(delta)
	else:
		_interpolate()


func _simulate(delta: float) -> void:
	var t := now()
	var live: bool = game.fighting()
	var free := live and t >= stun_until
	var mv := in_move.limit_length(1.0) if free else Vector2.ZERO
	var acting := t < busy_until
	_bow_step(free)
	acting = t < busy_until
	blocking = in_block and weapon != "bow" and free and not acting and t >= dodge_until and stamina > 1.0
	var f := dir_of(yaw)
	var wish := f * mv.y + Vector3(-f.z, 0, f.x) * mv.x
	grounded = is_on_floor()
	var vy := velocity.y - GRAVITY * delta
	if in_jump and grounded and free and t >= dodge_until and stamina > 8.0:
		vy = 8.2 if not mount else 9.0
		Sfx.at("jump", global_position, -6)
		if is_bot: game.sv_jump(id)
		else: game.c_jump.rpc_id(1)
	in_jump = false
	if mount:
		_ride(delta, wish, free)
		velocity = dir_of(byaw) * hspeed
	else:
		byaw = yaw
		sprinting = in_sprint and mv.y > 0.5 and not blocking and not drawing and not acting and stamina > 2.0 and t > slow_until
		var sp := SPRINT if sprinting else WALK
		sp *= Items.WEAPONS[weapon].move * (Items.SHIELDS[shield].move if shield != "" else 1.0)
		if mv.y < 0: sp *= 0.8
		if blocking or drawing: sp *= 0.55
		if acting: sp *= 0.75
		if t < slow_until: sp *= 0.55
		var target := wish * sp
		var hv := Vector3(velocity.x, 0, velocity.z)
		if t < dodge_until:
			hv = dodge_dir * 9.5
		elif t < knock_until or t < rooted_until:
			hv = hv.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * delta))
		else:
			hv = hv.lerp(target, 1.0 - exp(-(13.0 if grounded else 3.0) * delta))
		velocity = hv
	velocity.y = vy
	move_and_slide()
	if mount:
		var real := Vector2(get_real_velocity().x, get_real_velocity().z).length()
		hspeed = minf(hspeed, real + 2.0)
	if global_position.y < -20:
		global_position = game.world.spawn_point(team, 0)


func _ride(delta: float, wish: Vector3, _free: bool) -> void:
	var w := wish.length()
	sprinting = in_sprint and w > 0.5 and stamina > 2.0
	var want := (GALLOP if sprinting else TROT) * w
	if w > 0.1:
		var d := angle_difference(byaw, atan2(wish.x, wish.z))
		var rate := lerpf(3.6, 1.9, hspeed / GALLOP)
		byaw = wrapf(byaw + clampf(d, -rate * delta, rate * delta), -PI, PI)
		if absf(d) > 1.2:
			want = minf(want, 3.0)
	hspeed = move_toward(hspeed, want, (6.5 if want > hspeed else 13.0) * delta)


func _interpolate() -> void:
	if snaps.is_empty():
		return
	var t := now() - INTERP
	while snaps.size() > 2 and snaps[1][0] <= t:
		snaps.pop_front()
	var a: Array = snaps[0]
	var b: Array = snaps[mini(1, snaps.size() - 1)]
	var k := clampf((t - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
	global_position = a[1].lerp(b[1], k) if a[1].distance_to(b[1]) < 6.0 else b[1]
	velocity = a[5].lerp(b[5], k)
	if multiplayer.is_server():
		return   # the server keeps the newest facing and guard for combat
	yaw = lerp_angle(a[2], b[2], k)
	pitch = lerpf(a[3], b[3], k)
	byaw = lerp_angle(a[4], b[4], k)
	apply_flags(b[6])


# --- presentation ----------------------------------------------------------

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var moved := (global_position - _last) / delta
	_last = global_position
	if moved.length() > 40.0:
		moved = Vector3.ZERO
	ground_vel = ground_vel.lerp(Vector3(moved.x, 0, moved.z), 1.0 - exp(-14.0 * delta))
	var sp := ground_vel.length()
	var ground := sp
	body.rotation.y = byaw
	var f := dir_of(byaw)
	var fwd := ground_vel.dot(f)
	var left := ground_vel.dot(Vector3(f.z, 0, -f.x))
	var e := 1.0 - exp(-14.0 * delta)
	if mount:
		mount.global_position = global_position
		mount.rotation.y = byaw
		mount.airborne = not grounded
		body.position = Vector3(0, Horse.SADDLE + mount.bounce() - HIP + 0.08, 0) + f * Horse.SEAT
		sp = 0.0
	else:
		body.position = Vector3.ZERO
	# the hips turn towards the direction of travel; beyond a quarter turn the legs step backwards instead
	var back := fwd < -0.25 * absf(left) - 0.1
	var hips := 0.0
	if sp > 0.6: hips = atan2(-left, -fwd) if back else atan2(left, fwd)
	_legs = lerp_angle(_legs, clampf(hips, -1.5, 1.5), 1.0 - exp(-11.0 * delta))
	var g := 0.0
	if sp > 0.3: g = sp / 1.4 if sp < 1.4 else (1.0 + (sp - 1.4) / 2.8 if sp < 4.2 else 2.0 + (sp - 4.2) / 2.6)
	_loco = lerpf(_loco, -minf(g, 2.0) if back else minf(g, 3.0), 1.0 - exp(-12.0 * delta))
	var pace := absf(_loco)
	var natural := 1.4 * pace if pace < 1.0 else (1.4 + (pace - 1.0) * 2.8 if pace < 2.0 else 4.2 + (pace - 2.0) * 2.6)
	var rate := clampf(sp / maxf(natural, 0.8), 0.7, 1.4) if sp > 0.5 else 1.0
	_still = lerpf(_still, 1.0 if sp < 0.7 else 0.0, e)
	for l in ["loco", "loco2"]:
		_param(l + "/blend_position", _loco)
		_param(l + "_ts/scale", rate)
	_param("legs/blend_amount", 1.0 - _still)
	_param("carry/blend_amount", (1.0 - _still) * lerpf(1.0, 0.45, clampf(pace - 2.0, 0, 1)) if not mount else 1.0)
	var whole: bool = tree["parameters/full/active"]
	aim.legs = _legs * (0.0 if whole or not alive or mount else 1.0)
	aim.yaw = clampf(angle_difference(byaw, yaw), -1.9, 1.9) if mount and alive else 0.0
	aim.pitch = clampf(pitch, -0.9, 0.9) if alive and not whole else 0.0
	_param("air/blend_amount", lerpf(tree["parameters/air/blend_amount"], 0.0 if grounded or mount else 1.0, e))
	_param("ride/blend_amount", 1.0 if mount else 0.0)
	var couch := weapon == "lance" and mount != null
	nodes.guard_anim.animation = "Couch" if couch else ("AimBow" if weapon == "bow" else ("BlockShield" if shield != "" else {"Two": "Block2H", "One": "Block1H", "Lance": "Block2H"}.get(Items.WEAPONS[weapon].style, "BlockFist")))
	if _fp:
		var up: Vector2 = {"One": Vector2(0.45, 0.45), "Two": Vector2(0.32, 0.32), "Lance": Vector2(0.45, 0.12), "Bow": Vector2(0.25, 0.25).lerp(Vector2(0.04, 0.04), _pull)}.get(Items.WEAPONS[weapon].style, Vector2(0.62, 0.62))
		if shield != "": up.x = 0.0 if blocking else (-0.7 if weapon == "lance" else -0.1)
		aim.lift = aim.lift.lerp(up, e)
	if weapon == "bow":
		_pull = draw_power()
		_param("guard/blend_amount", lerpf(tree["parameters/guard/blend_amount"], sqrt(_pull) if drawing else 0.0, e))
	else:
		_param("guard/blend_amount", lerpf(tree["parameters/guard/blend_amount"], 1.0 if blocking else 0.0, e))
	aim.lean = 0.25 if weapon != "bow" else lerpf(0.25, 0.333, _pull)
	if _getup > 0.0 and now() > _getup:
		_getup = 0.0
		if alive: shot(nodes, "full", "GetUp", 1.9)
	_animate(delta)
	_steps(ground * delta, ground)
	_draw_trail()
	_update_tag()
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 5.0)
		for m in meshes:
			m.material_overlay = game.flash_mat if _flash > 0.25 else null


## Moves the skeleton. Distant fighters are animated in fewer, larger steps.
func _animate(delta: float) -> void:
	if Net.headless: return
	_owed += delta
	_frame += 1
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(global_position) if cam else 0.0
	var every := 1 if d < 22.0 else (2 if d < 45.0 else 3)
	if (_frame + id) % every == 0:
		tree.advance(_owed)
		_owed = 0.0
	_draw_bow()


func _param(p: String, v: Variant) -> void:
	tree["parameters/" + p] = v


func _steps(d: float, sp: float) -> void:
	if not alive or not grounded or sp < 1.0:
		return
	_step += d
	if _step > (2.4 if mount else 1.9):
		_step = 0.0
		Sfx.at("step%d" % (randi() % 3 + 1), global_position, 2.0 if mount else (-10.0 if is_local else -5.0), 0.8 if mount else 1.0)
		if sp > 6.0:
			game.fx.dust(global_position)


func _draw_trail() -> void:
	var im: ImmediateMesh = _trail.mesh
	var t := now()
	if t > _trail_on.x and t < _trail_on.y and alive and not (is_local and game.ctl.first_person):
		var x := hand_r.global_transform
		var tip: float = Items.WEAPONS[weapon].tip
		_trail_pts.append([t, x * Vector3(0, tip * 0.35, 0), x * Vector3(0, tip, 0)])
	while not _trail_pts.is_empty() and t - _trail_pts[0][0] > 0.11:
		_trail_pts.pop_front()
	im.clear_surfaces()
	if _trail_pts.size() < 2:
		return
	_trail.global_transform = Transform3D.IDENTITY
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p in _trail_pts:
		var al: float = clampf(1.0 - (t - p[0]) / 0.11, 0, 1)
		im.surface_set_color(Color(1, 1, 1, 0.0))
		im.surface_add_vertex(p[1])
		im.surface_set_color(Color(1, 1, 1, al * 0.28))
		im.surface_add_vertex(p[2])
	im.surface_end()


func _update_tag() -> void:
	var h := 2.12 + (Horse.SADDLE - 0.85 if mount else 0.0)
	tag.position.y = h + 0.22
	bar.position.y = h
	var cam := get_viewport().get_camera_3d()
	var on := alive and not is_local and cam != null
	if on:
		var d := cam.global_position.distance_to(global_position)
		on = d < (60.0 if game.mode != Game.FREE and team == game.my_team() else 22.0)
	tag.visible = on
	bar.visible = on
	bar.set_instance_shader_parameter("hp", hp / float(MAX_HP))

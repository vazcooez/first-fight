class_name Game
extends Node3D
## Match rules. The server (host or dedicated) runs everything prefixed sv_ and decides all
## damage, deaths, items, horses and score. s_* RPCs tell clients; c_* RPCs are client requests.

const PROTOCOL := 3
const RESPAWN := 5.0
const MATCH_TIME := 900.0
const KILL_POINTS := 5
const TICK := 1.0 / 30.0
const ITEM_RESPAWN := 14.0
enum {WAR, FREE, SIEGE}
const MODES := ["Banner War", "Free Fight", "Attack & Defend"]
const MODE_HINTS := ["Two teams fight. Kills score, and so does every second you hold the banner.",
	"No teams. Everyone is your enemy, first to the kill target wins.",
	"Attackers storm the centre banner, then the keep. Defenders hold them off, then the sides swap."]
const SIEGE_TIME := 240.0
const SIEGE_BONUS := 150.0
const BOT_NAMES := ["Aldric", "Brunhild", "Cedric", "Doran", "Edda", "Faramund", "Greta", "Hakon", "Isolde", "Jorund", "Katla", "Leofric", "Maud", "Njal", "Osric", "Petra",
	"Ragnar", "Sigrid", "Theodric", "Ulla", "Volkmar", "Wynn", "Yrsa", "Baldwin", "Astrid", "Conrad", "Dagny", "Eadric", "Frida", "Gunther", "Hilda", "Ivar", "Joan", "Knut", "Leif", "Matilda", "Odo", "Ragnhild", "Sweyn", "Tove"]
# hit results
enum {HIT, SHIELDED, WEAPON_BLOCK, PARRY, BREAK, HORSE, TRAMPLE}
# what the host allows, as bits
const FISTS := 1
const WEAPONS := 2
const KICKS := 4
# duels fought in the middle of a battle
const DUEL_RANGE := 25.0
const DUEL_RING := 9.0
const DUEL_COUNT := 3.0
const DUEL_TIME := 90.0
const DUEL_ASK := 12.0
const DUEL_REST := 20.0
const DUEL_POINTS := 100

var world: World
var hud: Hud
var ctl: PlayerCtl
var fx: Fx
var flash_mat := StandardMaterial3D.new()

var players := {}       # id -> {id, name, team, look, bot, k, d, pts}
var fighters := {}      # id -> Fighter
var horses := {}        # hid -> Horse
var items := {}         # iid -> {item, pos, node, spot, expires}
var state := 0          # 0 playing, 1 ended
var time_left := MATCH_TIME
var score := [0.0, 0.0]
var limit := 300
var flag_owner := -1
var flag_prog := 0.0    # -1 blue .. +1 red
var options := {}
var mode := WAR
var attacker := 0        # Attack & Defend: attacking team, objective reached, round
var stage := 0
var siege_round := 1

var _next_item := 1
var _next_bot := -1
var _snap_t := 0.0
var _info_t := 0.0
var _restart_at := 0.0
var _spots: Array = []  # [item, pos, iid, respawn_at]
var _brains := {}
var _strikes := {}
var _arrows := {}       # aid -> Arrow in flight
var _next_arrow := 1
var _rotate := true
var rules := FISTS | WEAPONS | KICKS
var duels := {}          # lower id -> {a, b, at, ends, out, node}
var _asks := {}          # challenged id -> [challenger id, expires]
var _duel_rest := {}     # id -> time it may duel again
var _bot_duel := 0.0
var _pestered := {}      # id -> time a bot may challenge this player again
var ask_from := 0        # who is challenging the player at this machine
var ask_until := 0.0


func _ready() -> void:
	name = "Game"
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.albedo_color = Color(1, 1, 1, 0.55)
	fx = Fx.new()
	fx.game = self
	add_child(fx)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	ctl = PlayerCtl.new()
	ctl.game = self
	add_child(ctl)
	Sfx.ambience(true)
	if multiplayer.is_server():
		_rotate = options.get("map", -1) < 0
		_load_map(0 if _rotate else options.map)
		_sv_start()
	else:
		c_hello.rpc_id(1, PROTOCOL, Cfg.pname, Cfg.look, Cfg.team)


func _exit_tree() -> void:
	Sfx.ambience(false)


func my_id() -> int:
	return 0 if Net.headless else multiplayer.get_unique_id()


func me() -> Fighter:
	return fighters.get(my_id())


func my_team() -> int:
	return players[my_id()].team if players.has(my_id()) else 0


func hostile(a: Fighter, b: Fighter) -> bool:
	if a.duel or b.duel: return a != b and a.duel == b.id and b.duel == a.id
	return a != b and (mode == FREE or a.team != b.team)


## Whether the host's rules let a fighter use a move.
func allowed(f: Fighter, move: int) -> bool:
	if move == Items.BASH: return f.shield != ""
	if f.weapon == "bow" and move < Items.BASH: return false
	if Items.is_kick(move): return rules & KICKS != 0 and not f.mount
	return rules & (FISTS if f.weapon == "fists" else WEAPONS) != 0


func rules_text() -> String:
	var o := []
	if rules & WEAPONS: o.append("weapons")
	if rules & FISTS: o.append("fists")
	if rules & KICKS: o.append("kicks")
	return ("Only " if o.size() < 3 else "") + ", ".join(o)


func nearest_foe(f: Fighter, r: float) -> Fighter:
	var best: Fighter = null
	for o: Fighter in fighters.values():
		if o.alive and hostile(f, o) and f.global_position.distance_to(o.global_position) < r:
			r = f.global_position.distance_to(o.global_position)
			best = o
	return best


## Colour a player is shown in. In a free fight you are blue and everyone else is red.
func skin(id: int) -> int:
	if mode == FREE: return 0 if id == my_id() else 1
	return players[id].team if players.has(id) else 0


func fighting() -> bool:
	return state == 0


static func now() -> float:
	return Fighter.now()


# ===========================================================================
# server: setup and roster
# ===========================================================================

func _sv_start() -> void:
	rules = options.get("rules", 7) & 7
	if rules == 0: rules = FISTS
	mode = clampi(options.get("mode", 0), 0, 2)
	limit = options.get("limit", 300)
	if mode == FREE: limit = {150: 10, 300: 20, 500: 30, 1000: 50}.get(limit, maxi(1, limit))
	elif mode == SIEGE: limit = 2
	_sv_clock()
	multiplayer.peer_disconnected.connect(_sv_left, CONNECT_DEFERRED)
	_sv_map_ready()
	if not Net.headless:
		_sv_add(multiplayer.get_unique_id(), Cfg.pname, Cfg.look, Cfg.team, false)
	_sv_balance_bots()
	sv_horn()


func _sv_map_ready() -> void:
	world.bake_nav()
	_spots.clear()
	for s in world.item_spots():
		if not rules & WEAPONS and s[0] != "potion": continue
		_spots.append([s[0], s[1], 0, 0.0])


## Builds a battlefield and its horses, replacing the current one.
func _load_map(which: int) -> void:
	for f: Fighter in fighters.values():
		f.set_mount(null)
	for h: Horse in horses.values():
		h.queue_free()
	horses.clear()
	if world:
		remove_child(world)
		world.queue_free()
	world = World.new(which)
	add_child(world)
	var hs := world.horse_spots()
	for i in hs.size():
		_add_horse(i + 1, hs[i][0], hs[i][1], hs[i][2])


func sv_horn() -> void:
	if mode == SIEGE:
		s_banner.rpc("Round %d: %s attacks" % [siege_round, ["Blue", "Red"][attacker]], "horn_start")
	else:
		s_banner.rpc(world.m.name, "horn_start")


func _sv_clock() -> void:
	time_left = options.get("time", 0.0)
	if time_left <= 0.0: time_left = [MATCH_TIME, 600.0, SIEGE_TIME][mode]
	flag_owner = 1 - attacker if mode == SIEGE else -1
	flag_prog = 0.0
	stage = 0


## Where the current objective stands: the centre, or the defenders' keep in the second siege stage.
func flag_pos() -> Vector3:
	if mode == SIEGE and stage >= 1:
		return world.at((1.0 if attacker == 0 else -1.0) * (world.m.base - 9.0), 0)
	return world.at(0, 0)


## Free fight: open ground as far from everyone else as possible.
func _sv_open_spot(f: Fighter) -> Vector3:
	var best := Vector3.ZERO
	var top := -1.0
	var c: Array = world.item_spots().map(func(s): return s[1])
	for i in 5:
		c.append(world.spawn_point(0, i))
		c.append(world.spawn_point(1, i))
	for p: Vector3 in c:
		var near := 60.0
		for o: Fighter in fighters.values():
			if o != f and o.alive: near = minf(near, p.distance_to(o.auth_pos()))
		near += randf() * 12.0
		if near > top:
			top = near
			best = p
	return best + Vector3(0, 0.3, 0)


func _team_count(t: int) -> int:
	var n := 0
	for p in players.values():
		if p.team == t: n += 1
	return n


func _sv_add(id: int, nm: String, look: int, want: int, bot: bool) -> void:
	nm = nm.strip_edges().replace("\n", " ").left(16)
	if nm == "": nm = "Warrior"
	var humans := [0, 0]
	for p in players.values():
		if not p.bot: humans[p.team] += 1
	var team := want
	if team < 0 or team > 1:
		var a := humans if not bot else [_team_count(0), _team_count(1)]
		team = 0 if a[0] < a[1] else (1 if a[1] < a[0] else randi() % 2)
	var slot := 0
	while players.values().any(func(p): return p.slot == slot): slot += 1
	var info := {slot = slot, id = id, name = nm, team = team, look = clampi(look, 0, 3), bot = bot, k = 0, d = 0, pts = 0}
	s_add.rpc(info)
	_sv_spawn(fighters[id])
	if not bot:
		s_feed.rpc("%s joined" % nm if mode == FREE else "%s joined %s" % [nm, ["Blue", "Red"][team]], -1 if mode == FREE else team)


## Keeps the total at the requested size by adding or removing bots.
func _sv_balance_bots() -> void:
	var want: int = options.get("bots", 0)
	var bots := players.values().filter(func(p): return p.bot)
	var humans := players.size() - bots.size()
	var target := maxi(0, mini(want + 1, Net.MAX_PLAYERS) - humans) if want > 0 else 0
	while bots.size() > target:
		bots.sort_custom(func(a, b): return _team_count(a.team) > _team_count(b.team))
		var b: Dictionary = bots.pop_front()
		_sv_remove(b.id)
	while bots.size() < target:
		var id := _next_bot
		_next_bot -= 1
		_sv_add(id, BOT_NAMES[-id % BOT_NAMES.size()], randi() % 4, 0 if _team_count(0) <= _team_count(1) else 1, true)
		bots.append(players[id])
	if mode == FREE: return
	# even out sides that humans made lopsided
	for i in 8:
		var diff := _team_count(0) - _team_count(1)
		if absi(diff) < 2: break
		var big := 0 if diff > 0 else 1
		var c := players.values().filter(func(p): return p.bot and p.team == big)
		if c.is_empty(): break
		var nm: String = c[0].name
		var lk: int = c[0].look
		_sv_remove(c[0].id)
		var id := _next_bot
		_next_bot -= 1
		_sv_add(id, nm, lk, 1 - big, true)


func _sv_remove(id: int) -> void:
	if fighters.has(id):
		if fighters[id].duel: _sv_duel_end(id, fighters[id].duel, "The duel is over, %s left the field" % players[id].name)
		_sv_unseat(fighters[id])
		_sv_drop_all(fighters[id])
	s_remove.rpc(id)


func _sv_left(id: int) -> void:
	if players.has(id):
		s_feed.rpc("%s left" % players[id].name, players[id].team)
		_sv_remove(id)
		_sv_balance_bots()


## The first place in a team's base that nobody stands on.
func _sv_base_spot(f: Fighter) -> Vector3:
	var start := randi() % 5
	for i in 25:
		var p := world.spawn_point(f.team, i if i >= 5 else (i + start) % 5)
		if not fighters.values().any(func(o): return o != f and o.alive and o.auth_pos().distance_to(p) < 1.1): return p
	return world.spawn_point(f.team, randi() % 25)


func _sv_spawn(f: Fighter) -> void:
	if f.duel: _sv_duel_end(f.id, 0, "")
	f.sv_respawn_at = 0.0
	if mode == FREE:
		var p := _sv_open_spot(f)
		s_spawn.rpc(f.id, p, atan2(-p.x, -p.z), (f.epoch + 1) % 256)
	else:
		s_spawn.rpc(f.id, _sv_base_spot(f), world.spawn_yaw(f.team), (f.epoch + 1) % 256)
	# where fists are not allowed, nobody starts empty-handed
	s_equip.rpc(f.id, _bare(), "")


func _bare() -> String:
	return "fists" if rules & (FISTS | KICKS) or not rules & WEAPONS else "sword"


@rpc("any_peer", "call_remote", "reliable")
func c_hello(proto: int, nm: String, look: int, want: int) -> void:
	if not multiplayer.is_server(): return
	var id := multiplayer.get_remote_sender_id()
	if players.has(id): return
	if proto != PROTOCOL:
		s_refuse.rpc_id(id, "This server runs a different game version.")
		return
	if players.values().filter(func(p): return not p.bot).size() >= Net.MAX_PLAYERS:
		s_refuse.rpc_id(id, "This battle is full (%d players)." % Net.MAX_PLAYERS)
		return
	var fs := []
	for f: Fighter in fighters.values():
		fs.append([f.id, f.auth_pos(), f.yaw, f.epoch, f.alive, f.hp, f.weapon, f.shield, f.mount.hid if f.mount else 0, f.arrows])
	var hs := []
	for h: Horse in horses.values():
		hs.append([h.hid, h.home, h.home_yaw, h.global_position, h.rotation.y, h.hp, h.alive])
	var its := []
	for k in items:
		its.append([k, items[k].item, items[k].pos])
	s_welcome.rpc_id(id, players.values(), fs, hs, its, limit, state, world.map, mode, rules)
	for k in duels: s_duel.rpc_id(id, duels[k].a, duels[k].b, duels[k].at, maxf(0.0, duels[k].from - now()))
	_sv_add(id, nm, look, want, false)
	_sv_balance_bots()


@rpc("any_peer", "call_local", "reliable")
func c_switch_team() -> void:
	var id := _sender()
	if not fighters.has(id) or players[id].bot or mode == FREE: return
	var p: Dictionary = players[id].duplicate()
	_sv_remove(id)
	_sv_add(id, p.name, p.look, 1 - p.team, false)
	_sv_balance_bots()


func _sender() -> int:
	return multiplayer.get_remote_sender_id() if multiplayer.get_remote_sender_id() != 0 else multiplayer.get_unique_id()


func _acting(id: int) -> Fighter:
	if not multiplayer.is_server(): return null
	var f: Fighter = fighters.get(id)
	return f if f and f.alive and state == 0 else null


# ===========================================================================
# server: per-tick simulation
# ===========================================================================

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		_send_state(delta)
		return
	var t := now()
	if state == 0:
		for b: BotBrain in _brains.values():
			b.think(delta)
		for f: Fighter in fighters.values():
			_sv_fighter(f, delta, t)
		_sv_flag(delta)
		time_left -= delta
		match mode:
			WAR:
				if time_left <= 0.0 or maxf(score[0], score[1]) >= limit: _sv_end()
			FREE:
				if time_left <= 0.0 or players.values().any(func(p): return p.k >= limit): _sv_end()
			SIEGE:
				if time_left <= 0.0 or stage >= 2: _sv_siege_over()
	elif t >= _restart_at:
		_sv_restart()
	_sv_items(t)
	_sv_horses(t)
	_sv_duels(t)
	_snap_t += delta
	if _snap_t >= TICK:
		_snap_t = fmod(_snap_t, TICK)
		_sv_snapshot()
	_info_t += delta
	if _info_t >= 0.25:
		_info_t = 0.0
		s_match.rpc(state, time_left, score[0], score[1], flag_owner, flag_prog, attacker, stage, siege_round)
		Net.info.map = "%s on %s%s" % [MODES[mode], world.m.name, "" if rules == 7 else " (%s)" % rules_text().to_lower()]
		Net.info.name = options.get("name", "Banner Clash")
		Net.info.players = players.values().filter(func(p): return not p.bot).size()


func _sv_fighter(f: Fighter, delta: float, t: float) -> void:
	if not f.alive:
		if t >= f.sv_respawn_at:
			_sv_spawn(f)
		return
	if f.blocking and f.sv_block_since == 0.0:
		f.sv_block_since = t
	elif not f.blocking:
		f.sv_block_since = 0.0
	if f.sprinting:
		f.stamina = maxf(0.0, f.stamina - (7.0 if not f.mount else 4.0) * delta)
		f.sv_regen_at = t + 0.5
	elif t > f.sv_regen_at:
		f.stamina = minf(100.0, f.stamina + (12.0 if f.blocking else 27.0) * delta)
	if not f.sv_atk.is_empty() and t >= f.sv_hit_from:
		if t > f.sv_hit_to:
			f.sv_atk = []
		else:
			_sv_swing(f)
	if f.mount:
		_sv_charge(f, t)


func _sv_ray(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Tests the live swing against every enemy; each enemy can be struck once per swing.
func _sv_swing(a: Fighter) -> void:
	var atk := a.sv_atk
	var from := a.auth_pos()
	var eye := 1.15 + (Horse.SADDLE if a.mount else 0.0)
	var face := Fighter.dir_of(a.yaw)
	if a.duel and now() < a.duel_from: return
	var move := a.sv_move
	for d: Fighter in fighters.values():
		if not hostile(a, d) or not d.alive or a.sv_hit_set.has(d.id):
			continue
		var to := d.auth_pos()
		var flat := Vector3(to.x - from.x, 0, to.z - from.z)
		var dist := flat.length()
		var gap := dist - Fighter.RADIUS - (0.55 if d.mount else 0.0)
		var reach: float = atk[Items.REACH] + (0.5 if a.mount else 0.0) + 0.25
		if gap > reach:
			continue
		if dist > 0.7 and atk[Items.ARC] < 360 and face.angle_to(flat) > deg_to_rad(atk[Items.ARC] * 0.5) + atan2(Fighter.RADIUS, dist):
			continue
		var y := from.y + eye + tan(clampf(a.pitch, -1.2, 1.2)) * minf(dist, reach)
		var tol := 1.5 if a.mount else 0.75
		var top := to.y + 2.1 + (Horse.SADDLE if d.mount else 0.0)
		if y < to.y - tol or y > top + tol:
			continue
		# jumping clears a sweep; a stomp is for those on the ground
		if move == Items.SWEEP and (d.mount or not d.grounded): continue
		if not _sv_ray(from + Vector3(0, eye, 0), to + Vector3(0, eye if not d.mount else 1.6, 0)):
			continue
		a.sv_hit_set[d.id] = true
		var dmg: float = atk[Items.DMG]
		if a.mount:
			dmg *= 1.0 + 0.5 * clampf(_speed(a) / Fighter.GALLOP, 0, 1)
		if d.mount and not a.mount and y < to.y + 1.75:
			_sv_hurt_horse(d.mount, dmg, a)
			continue
		if d.is_down(): dmg *= 2.2 if move == Items.STOMP else 1.25
		_sv_strike(a, d, dmg, atk[Items.KNOCK], atk[Items.KIND], -1, atk[9] if atk.size() > 9 else 0, Items.WEAPONS[a.weapon].get("crush", 1.0) if move < Items.BASH else 1.0)


func _speed(f: Fighter) -> float:
	var v := f.velocity if f.controlled else f.sv_net_vel
	return Vector2(v.x, v.z).length()


## Resolves one blow: dodge, parry, block, guard break or clean hit.
func _sv_strike(a: Fighter, d: Fighter, dmg: float, knock: float, kind: int, forced := -1, fx := 0, crush := 1.0) -> void:
	var t := now()
	if t < d.sv_dodge_until or (d.duel and t < d.duel_from):
		return
	var dir := d.auth_pos() - a.auth_pos()
	dir.y = 0
	dir = dir.normalized()
	var facing := Fighter.dir_of(d.yaw).dot(-dir)
	var res := HIT if forced < 0 else forced
	var stun := 0.32 if kind == 0 else 0.5
	var arc: float = Items.SHIELDS[d.shield].arc if d.shield != "" else 0.45
	if d.blocking and facing > arc and forced != TRAMPLE:
		var armed := d.weapon != "fists" or d.shield != "" or a.weapon == "fists"
		if armed and kind != 2 and d.sv_block_since > 0.0 and t - d.sv_block_since < 0.22:
			s_hit.rpc(d.id, a.id, PARRY, 0, d.hp, Vector3.ZERO, 0.0)
			a.sv_atk = []
			s_hit.rpc(a.id, d.id, PARRY, 0, a.hp, -dir * 3.0, 0.95)
			return
		var guard: float = Items.WEAPONS[d.weapon].guard
		var cost := 0.9
		res = WEAPON_BLOCK
		if d.shield != "":
			guard = Items.SHIELDS[d.shield].guard
			cost = Items.SHIELDS[d.shield].cost
			res = SHIELDED
		if kind == 1: cost *= 1.4
		if kind == 2: cost *= 2.6
		cost *= crush
		fx = 0
		d.stamina -= dmg * cost
		d.sv_regen_at = t + 0.9
		if d.stamina <= 0.0:
			d.stamina = 0.0
			res = BREAK
			stun = 1.1
			dmg *= 0.4
		else:
			dmg *= 1.0 - guard
			stun = 0.0
			knock *= 0.5
			if res == SHIELDED and Items.SHIELDS[d.shield].has("thorns") and a.weapon == "fists":
				_sv_damage(a, d, Items.SHIELDS[d.shield].thorns, HIT, dir * -2.0, 0.0)
	elif facing < -0.4 and forced < 0:
		dmg *= 1.3   # struck from behind
	if res in [HIT, TRAMPLE, BREAK]:
		d.sv_atk = []
	if fx == Items.DOWN and res == HIT: stun = 1.7
	_sv_damage(d, a, dmg, res, dir * knock + Vector3(0, knock * 0.22, 0), stun, fx, a.sv_move)


func _sv_damage(d: Fighter, a: Fighter, dmg: float, res: int, knock: Vector3, stun: float, fx := 0, move := 0) -> void:
	var n := int(round(dmg))
	d.hp = maxi(0, d.hp - n)
	s_hit.rpc(d.id, a.id, res, n, d.hp, knock, stun, fx)
	if players.has(a.id):
		players[a.id].pts += n
	if d.hp <= 0:
		_sv_kill(d, a, move)


func _sv_kill(d: Fighter, a: Fighter, move := 0) -> void:
	var dueled: bool = d.duel != 0 and d.duel == a.id
	d.sv_respawn_at = now() + RESPAWN
	d.sv_atk = []
	players[d.id].d += 1
	if a != d:
		players[a.id].k += 1
		players[a.id].pts += 50
		if mode == WAR and a.team != d.team: score[a.team] += KILL_POINTS
	_sv_drop_all(d)
	_sv_unseat(d)
	s_die.rpc(d.id, a.id, str(move) if move >= Items.BASH else a.weapon)
	if dueled: _sv_duel_end(d.id, a.id, "%s wins the duel against %s" % [players[a.id].name, players[d.id].name])
	_sv_stats()


func _sv_stats() -> void:
	var o := []
	for p in players.values():
		o.append([p.id, p.k, p.d, p.pts])
	s_stats.rpc(o)


## Mounted contact damage: a couched lance skewers, the horse itself tramples.
func _sv_charge(a: Fighter, t: float) -> void:
	var sp := _speed(a)
	if sp < 6.5:
		return
	var couch := a.blocking and a.weapon == "lance"
	var from := a.auth_pos()
	var fwd := Fighter.dir_of(a.byaw)
	for d: Fighter in fighters.values():
		if not hostile(a, d) or not d.alive or t < a.sv_trample.get(d.id, 0.0):
			continue
		var v := d.auth_pos() - from
		if absf(v.y) > 2.0: continue
		v.y = 0
		var dist := v.length()
		var lance := couch and dist < 5.0 and dist > 0.8 and Fighter.dir_of(a.yaw).angle_to(v) < 0.32
		var ram := dist < 1.9 and fwd.dot(v.normalized()) > 0.45 and not d.mount
		if not lance and not ram:
			continue
		if not _sv_ray(from + Vector3.UP * 1.6, d.auth_pos() + Vector3.UP * 1.6):
			continue
		a.sv_trample[d.id] = t + 1.6
		if lance:
			var rider := d.mount != null
			_sv_strike(a, d, 20.0 + sp * 4.0, 12.0, 1)
			if rider and d.alive and not d.blocking:
				_sv_unseat(d)
		else:
			_sv_strike(a, d, 10.0 + sp * 1.3, 11.0, 1, TRAMPLE)


func _sv_flag(delta: float) -> void:
	if mode == FREE: return
	var fp := flag_pos()
	var n := [0, 0]
	for f: Fighter in fighters.values():
		var p := f.auth_pos()
		if f.alive and not f.duel and Vector2(p.x - fp.x, p.z - fp.z).length() < world.m.flag and absf(p.y - fp.y) < 5.0:
			n[f.team] += 1
	if mode == SIEGE:
		_sv_siege(delta, n[attacker], n[1 - attacker])
		return
	var push := clampi(n[1] - n[0], -3, 3)
	if n[0] == 0 or n[1] == 0:
		if push != 0:
			flag_prog = clampf(flag_prog + push * 0.14 * delta, -1, 1)
	var o := flag_owner
	if flag_prog >= 1.0: o = 1
	elif flag_prog <= -1.0: o = 0
	elif (o == 1 and flag_prog <= 0.0) or (o == 0 and flag_prog >= 0.0): o = -1
	if o != flag_owner:
		flag_owner = o
		if o >= 0:
			s_banner.rpc("%s holds the banner" % ["Blue", "Red"][o], "capture")
	if flag_owner >= 0:
		score[flag_owner] += delta


## Attackers gain ground while they outnumber the defenders on the objective.
func _sv_siege(delta: float, atk: int, def: int) -> void:
	var to := 1.0 if attacker == 1 else -1.0
	var p := absf(flag_prog)
	if atk > def: p += mini(atk - def, 3) * 0.055 * delta
	elif atk == 0: p -= (0.03 + 0.03 * mini(def, 2)) * delta
	flag_prog = clampf(p, 0.0, 1.0) * to
	score[attacker] = maxf(score[attacker], stage + absf(flag_prog))
	if absf(flag_prog) >= 1.0:
		stage += 1
		flag_prog = 0.0
		if stage == 1:
			time_left += SIEGE_BONUS if options.get("time", 0.0) <= 0.0 else options.time * 0.6
			s_banner.rpc("The banner has fallen. Storm the keep!", "capture")


func _sv_siege_over() -> void:
	# a full capture is worth 2, plus a little for the time to spare
	score[attacker] = 2.0 + clampf(time_left / 1000.0, 0.0, 0.9) if stage >= 2 else minf(score[attacker], 1.99)
	if siege_round == 2:
		_sv_end()
		return
	siege_round = 2
	attacker = 1 - attacker
	_sv_clock()
	for f: Fighter in fighters.values():
		_sv_unseat(f)
		_sv_spawn(f)
	for h: Horse in horses.values():
		s_horse.rpc(h.hid, h.home, h.home_yaw, Horse.MAX_HP, true)
	sv_horn()


func _sv_end() -> void:
	state = 1
	for k in duels.keys(): _sv_duel_end(k, 0, "")
	_restart_at = now() + 12.0
	var tie: bool = absf(score[0] - score[1]) < 0.005 if mode == SIEGE else int(score[0]) == int(score[1])
	var w := -1 if tie else (0 if score[0] > score[1] else 1)
	var text := "Draw" if tie else "%s wins the field" % ["Blue", "Red"][w]
	if mode == FREE:
		var ps := players.values()
		ps.sort_custom(func(a, b): return a.k > b.k or (a.k == b.k and a.d < b.d))
		w = ps[0].id
		text = "%s wins the fight" % ps[0].name
	_sv_stats()
	s_end.rpc(w, text)


func _sv_restart() -> void:
	state = 0
	score = [0.0, 0.0]
	attacker = 0
	siege_round = 1
	_sv_clock()
	for p in players.values():
		p.k = 0
		p.d = 0
		p.pts = 0
	for k in items.keys():
		s_item_del.rpc(k)
	s_restart.rpc((world.map + 1) % World.MAPS.size() if _rotate else world.map)
	_sv_map_ready()
	for f: Fighter in fighters.values():
		_sv_spawn(f)
	_sv_stats()
	sv_horn()


# --- duels -----------------------------------------------------------------

func _can_duel(f: Fighter) -> bool:
	return f != null and f.alive and f.duel == 0 and now() >= _duel_rest.get(f.id, 0.0)


## The duel key. Accepts a waiting challenge, or else challenges fighter `who`.
@rpc("any_peer", "call_local", "reliable")
func c_duel(who: int) -> void:
	sv_duel(_sender(), who)


func sv_duel(id: int, who: int) -> void:
	var f := _acting(id)
	if not f: return
	var t := now()
	if _asks.has(id) and t < _asks[id][1]:
		var by: Fighter = fighters.get(_asks[id][0])
		_asks.erase(id)
		if not _can_duel(by) or not _can_duel(f):
			_tell(id, "The challenge no longer stands")
			return
		_sv_duel_start(by, f)
		return
	var o: Fighter = fighters.get(who)
	if not o or o == f: return
	if not _can_duel(f):
		_tell(id, "You need a moment before another duel")
	elif not _can_duel(o) or (_asks.has(who) and t < _asks[who][1]):
		_tell(id, "%s cannot duel right now" % o.pname)
	elif f.auth_pos().distance_to(o.auth_pos()) > DUEL_RANGE + 4.0:
		_tell(id, "%s is too far away" % o.pname)
	else:
		_asks[who] = [id, t + DUEL_ASK]
		_tell(id, "You challenge %s to a duel" % o.pname)
		if o.is_bot:
			# bots take most challenges after a moment's thought
			get_tree().create_timer(randf_range(0.6, 1.4)).timeout.connect(func():
				if not _asks.has(who) or _asks[who][0] != id: return
				if randf() < 0.85: sv_duel(who, id)
				else: sv_duel_no(who))
		else:
			s_ask.rpc_id(who, id)


@rpc("any_peer", "call_local", "reliable")
func c_duel_no() -> void:
	sv_duel_no(_sender())


func sv_duel_no(id: int) -> void:
	if not _asks.has(id): return
	_tell(_asks[id][0], "%s turns down your challenge" % players[id].name)
	_asks.erase(id)


## A line of text for one player only.
func _tell(id: int, text: String) -> void:
	if players.has(id) and not players[id].bot: s_feed.rpc_id(id, text, -1)


func _sv_duel_start(a: Fighter, b: Fighter) -> void:
	for f: Fighter in [a, b]:
		_sv_unseat(f)
		f.hp = Fighter.MAX_HP
		f.stamina = 100.0
		f.sv_atk = []
		_asks.erase(f.id)
	var at := (a.auth_pos() + b.auth_pos()) * 0.5
	at.y = world.height(at.x, at.z) if absf(at.y - world.height(at.x, at.z)) < 3.0 else at.y
	s_duel.rpc(a.id, b.id, at, DUEL_COUNT)
	s_feed.rpc("%s and %s duel" % [a.pname, b.pname], -1)


func _sv_duel_end(id: int, winner: int, text: String) -> void:
	var k := _duel_of(id)
	if k == 0: return
	var d: Dictionary = duels[k]
	for i in [d.a, d.b]: _duel_rest[i] = now() + DUEL_REST
	var w: Fighter = fighters.get(winner)
	if w and w.alive:
		w.hp = Fighter.MAX_HP
		w.stamina = 100.0
		players[winner].pts += DUEL_POINTS
	s_duel_end.rpc(d.a, d.b, winner, text)


func _duel_of(id: int) -> int:
	for k in duels:
		if duels[k].a == id or duels[k].b == id: return k
	return 0


func _sv_duels(t: float) -> void:
	for k in _asks.keys():
		if t > _asks[k][1]:
			_tell(_asks[k][0], "Your challenge went unanswered")
			_asks.erase(k)
	for k in duels.keys():
		var d: Dictionary = duels[k]
		var a: Fighter = fighters.get(d.a)
		var b: Fighter = fighters.get(d.b)
		if t > d.ends:
			_sv_duel_end(d.a, 0, "The duel between %s and %s ends in a draw" % [a.pname, b.pname])
			continue
		for f: Fighter in [a, b]:
			var v := f.auth_pos() - d.at as Vector3
			if Vector2(v.x, v.z).length() < DUEL_RING:
				d.out[f.id] = t + 5.0
			elif t > d.out.get(f.id, t + 5.0):
				_sv_duel_end(f.id, d.b if f == a else d.a, "%s flees the duel" % f.pname)
				break
	# now and then a bot singles somebody out
	if t > _bot_duel and state == 0:
		_bot_duel = t + randf_range(20.0, 40.0)
		for f: Fighter in fighters.values():
			if not f.is_bot or not _can_duel(f) or f.mount or f.hp < 60: continue
			var o := nearest_foe(f, 14.0)
			if o and _can_duel(o) and not o.mount and t > _pestered.get(o.id, 0.0):
				_pestered[o.id] = t + 90.0
				sv_duel(f.id, o.id)
				break


@rpc("authority", "call_local", "reliable")
func s_ask(by: int) -> void:
	ask_from = by
	ask_until = now() + DUEL_ASK
	Sfx.ui("horn_start", -10)


@rpc("authority", "call_local", "reliable")
func s_duel(a: int, b: int, at: Vector3, wait: float) -> void:
	if not fighters.has(a) or not fighters.has(b): return
	var t := now()
	duels[a] = {a = a, b = b, at = at, from = t + wait, ends = t + wait + DUEL_TIME, out = {}, node = fx.ring(at, DUEL_RING, Color(1.0, 0.72, 0.25))}
	for p in [[a, b], [b, a]]:
		var f: Fighter = fighters[p[0]]
		f.duel = p[1]
		f.duel_from = t + wait
		f.hp = Fighter.MAX_HP
	if my_id() in [a, b]:
		ask_from = 0
		hud.banner("Duel with %s" % players[b if my_id() == a else a].name)
		Sfx.ui("horn_start")


@rpc("authority", "call_local", "reliable")
func s_duel_end(a: int, b: int, winner: int, text: String) -> void:
	if duels.has(a):
		if duels[a].node: duels[a].node.queue_free()
		duels.erase(a)
	for i in [a, b]:
		if fighters.has(i): fighters[i].duel = 0
	if text != "":
		hud.feed(text, -1)
		if my_id() in [a, b]:
			hud.banner("You win the duel" if winner == my_id() else ("The duel is a draw" if winner == 0 else "You lose the duel"))
			if winner == my_id(): Sfx.ui("capture")


# --- items -----------------------------------------------------------------

func _sv_items(t: float) -> void:
	for s in _spots:
		if s[2] == 0 and t >= s[3]:
			s[2] = _sv_put(s[0], s[1], 0.0)
	for k in items.keys():
		if items[k].expires > 0.0 and t > items[k].expires:
			s_item_del.rpc(k)
	for k in items.keys():
		if not items.has(k) or not Items.SUPPLIES.has(items[k].item): continue
		for f: Fighter in fighters.values():
			if f.alive and state == 0 and wants(f, items[k].item) and f.auth_pos().distance_to(items[k].pos) < (1.4 if not f.mount else 2.2):
				_sv_supply(f, items[k].item)
				_sv_take(k)
				break


## Whether a fighter can use a supply. Nobody heals in the middle of a duel.
func wants(f: Fighter, item: String) -> bool:
	if item == "potion": return f.hp < Fighter.MAX_HP and f.duel == 0
	return f.weapon == "bow" and f.arrows < Items.MAX_ARROWS


func _sv_supply(f: Fighter, item: String) -> void:
	if item == "potion":
		var gain := mini(Items.SUPPLIES.potion.heal, Fighter.MAX_HP - f.hp)
		s_heal.rpc(f.id, f.hp + gain, gain)
	else:
		s_arrows.rpc(f.id, mini(Items.MAX_ARROWS, f.arrows + Items.QUIVER))


## arrows: how many come with a bow.
func _sv_put(item: String, pos: Vector3, life: float, arrows := Items.QUIVER) -> int:
	var iid := _next_item
	_next_item += 1
	s_item_add.rpc(iid, item, pos)
	items[iid].expires = t_or_zero(life)
	items[iid].arrows = arrows
	return iid


static func t_or_zero(life: float) -> float:
	return now() + life if life > 0.0 else 0.0


func _sv_take(iid: int) -> void:
	for s in _spots:
		if s[2] == iid:
			s[2] = 0
			s[3] = now() + Items.SUPPLIES.get(s[0], {}).get("back", ITEM_RESPAWN)
	s_item_del.rpc(iid)


func _sv_drop(f: Fighter, item: String) -> void:
	if item == "" or item == "fists": return
	var p := f.auth_pos() + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8))
	p.y = maxf(world.height(p.x, p.z), p.y - 0.2)
	_sv_put(item, p, 25.0, f.arrows)


func _sv_drop_all(f: Fighter) -> void:
	_sv_drop(f, f.weapon)
	_sv_drop(f, f.shield)


## E key: pick up the nearest item, else mount or dismount.
func sv_use(id: int) -> void:
	var f := _acting(id)
	if not f: return
	var pos := f.auth_pos()
	if f.mount:
		_sv_unseat(f)
		return
	var pick: Variant = usable(f, pos)
	if pick is int:
		var iid: int = pick
		var it: String = items[iid].item
		var full: int = items[iid].arrows
		var w := f.weapon
		var s := f.shield
		_sv_take(iid)
		if Items.is_shield(it):
			_sv_drop(f, s)
			s = it
			if Items.two(w):
				_sv_drop(f, w)
				w = "fists"
		else:
			_sv_drop(f, w)
			w = it
			if Items.two(w):
				_sv_drop(f, s)
				s = ""
		f.sv_atk = []
		s_equip.rpc(id, w, s)
		if it == "bow": s_arrows.rpc(id, full)
		return
	if pick is Horse:
		s_mount.rpc(id, pick.hid)


## What E would act on: an item id, a Horse, or null. Whichever is closer wins.
func usable(f: Fighter, pos: Vector3) -> Variant:
	var iid := nearest_item(pos, 2.4, f)
	var h := nearest_horse(pos, 3.0) if not f.duel else null
	if iid and h and h.global_position.distance_to(pos) - 0.9 < pos.distance_to(items[iid].pos):
		iid = 0
	if iid: return iid
	return h


func nearest_item(pos: Vector3, r: float, f: Fighter) -> int:
	var best := 0
	for k in items:
		if Items.SUPPLIES.has(items[k].item): continue
		if items[k].item == f.weapon or items[k].item == f.shield: continue
		var d: float = pos.distance_to(items[k].pos)
		if d < r:
			r = d
			best = k
	return best


func nearest_horse(pos: Vector3, r: float) -> Horse:
	var best: Horse = null
	for h: Horse in horses.values():
		if h.alive and h.rider == 0 and pos.distance_to(h.global_position) < r:
			r = pos.distance_to(h.global_position)
			best = h
	return best


# --- horses ----------------------------------------------------------------

func _sv_unseat(f: Fighter) -> void:
	if not f.mount: return
	var h := f.mount
	var p := f.auth_pos()
	s_mount.rpc(f.id, 0)
	s_horse.rpc(h.hid, p, f.byaw, h.hp, h.alive)
	# step off to whichever side is free
	if f.alive:
		var side := Fighter.dir_of(f.byaw + PI / 2)
		for s in [1.0, -1.0, 0.0]:
			var q: Vector3 = p + side * 1.35 * s
			if s == 0.0 or _sv_ray(p + Vector3.UP, q + Vector3.UP):
				s_place.rpc(f.id, q + Vector3.UP * 0.15, (f.epoch + 1) % 256)
				break


func _sv_hurt_horse(h: Horse, dmg: float, a: Fighter) -> void:
	h.hp = maxi(0, h.hp - int(dmg))
	var rider: Fighter = fighters.get(h.rider)
	if rider:
		s_hit.rpc(rider.id, a.id, HORSE, int(dmg), rider.hp, Vector3.ZERO, 0.0)
	if h.hp <= 0:
		h.alive = false
		h.respawn_at = now() + 22.0
		if rider:
			_sv_unseat(rider)
			s_hit.rpc(rider.id, a.id, BREAK, 0, rider.hp, Vector3.ZERO, 1.0)


func _sv_horses(t: float) -> void:
	for h: Horse in horses.values():
		if not h.alive and t > h.respawn_at:
			s_horse.rpc(h.hid, h.home, h.home_yaw, Horse.MAX_HP, true)
		elif h.alive and h.rider == 0 and t - h.idle_since > 45.0 and h.global_position.distance_to(h.home) > 3.0:
			s_horse.rpc(h.hid, h.home, h.home_yaw, Horse.MAX_HP, true)


# ===========================================================================
# client requests
# ===========================================================================

@rpc("any_peer", "call_local", "reliable")
func c_attack(move: int, heavy: bool) -> void:
	sv_attack(_sender(), move, heavy)


func sv_attack(id: int, move: int, heavy: bool) -> void:
	var f := _acting(id)
	if not f or move < 0 or move > Items.STOMP or not allowed(f, move): return
	var t := now()
	var remote: bool = id != my_id() and not players[id].bot
	# small allowance for jitter on remote clients
	if remote and (t < f.busy_until - 0.12 or t < f.stun_until - 0.12):
		return
	var a := Items.attack(f.weapon, move, heavy)
	if f.stamina < a[Items.COST] * 0.4: return
	f.stamina = maxf(0.0, f.stamina - a[Items.COST])
	f.sv_regen_at = t + 0.55
	f.sv_atk = a
	f.sv_move = move
	f.sv_hit_from = t + a[Items.WIND] * 0.85
	f.sv_hit_to = t + a[Items.WIND] + (0.14 if move != Items.FLY else 0.3)
	f.sv_hit_set = {}
	f.busy_until = t + a[Items.TOTAL]
	if move == Items.FLY: f.sv_budget += 2.0
	s_attack.rpc(id, move, heavy)


@rpc("any_peer", "call_local", "reliable")
func c_loose(dir: Vector3, power: float) -> void:
	sv_loose(_sender(), dir, power)


## Lets an arrow fly, if the archer really has one and has drawn that far.
func sv_loose(id: int, dir: Vector3, power: float) -> void:
	var f := _acting(id)
	if not f or f.weapon != "bow" or f.arrows <= 0 or not rules & WEAPONS: return
	if not dir.is_finite() or not is_finite(power) or dir.length() < 0.1: return
	var t := now()
	if id != my_id() and not players[id].bot and (t < f.busy_until - 0.12 or t < f.stun_until - 0.12): return
	if t < f.sv_dodge_until or f.is_down(): return
	power = clampf(power, 0.0, f.sv_max_power() if not f.controlled else 1.0)
	var face := Fighter.dir_of(f.yaw) * cos(f.pitch) + Vector3.UP * sin(f.pitch)
	dir = dir.normalized()
	if dir.angle_to(face) > 0.6: dir = face
	f.busy_until = t + Items.RELOAD
	f.stamina = maxf(0.0, f.stamina - Items.WEAPONS.bow.cost)
	f.sv_regen_at = t + 0.5
	s_shoot.rpc(id, _next_arrow, f.arrow_from(f.auth_pos()) + dir * 0.4, dir * Items.arrow_speed(power), power, f.arrows - 1)
	_next_arrow += 1


## Tests a step of an arrow's flight against every enemy. True if it struck someone.
func sv_arrow(a: Arrow, from: Vector3, to: Vector3) -> bool:
	var s: Fighter = fighters.get(a.by)
	if not s: return false
	var hit: Fighter = null
	var best := 2.0
	var step := to - from
	var flat := Vector2(step.x, step.z)
	for d: Fighter in fighters.values():
		if not d.alive or a.seen.has(d.id) or not hostile(s, d): continue
		var p := d.auth_pos()
		var rel := Vector2(p.x - from.x, p.z - from.z)
		var k := clampf(rel.dot(flat) / maxf(flat.length_squared(), 0.0001), 0.0, 1.0)
		var y := from.y + step.y * k - p.y
		var off := (rel - flat * k).length()
		var tall := 1.92 + (Horse.SADDLE - 0.85 if d.mount else 0.0)
		var wide := 0.36 if not d.mount or y > Horse.SADDLE else 0.75
		if off < wide and y > 0.0 and y < tall and k < best:
			best = k
			hit = d
	if not hit: return false
	var t := now()
	if t < hit.sv_dodge_until or (hit.duel and t < hit.duel_from):
		a.seen[hit.id] = true
		return false
	var at := from + step * best
	var y := at.y - hit.auth_pos().y
	var dir := Vector3(step.x, 0, step.z).normalized()
	var dmg := Items.arrow_damage(a.power)
	var stopped := false
	if hit.mount and y < Horse.SADDLE:
		_sv_hurt_horse(hit.mount, dmg, s)
	elif hit.shield != "" and hit.blocking and Fighter.dir_of(hit.yaw).dot(-dir) > Items.SHIELDS[hit.shield].arc:
		stopped = true
		hit.stamina = maxf(0.0, hit.stamina - dmg * Items.SHIELDS[hit.shield].cost * 0.6)
		hit.sv_regen_at = t + 0.7
		s_hit.rpc(hit.id, s.id, SHIELDED, 0, hit.hp, dir * 0.5, 0.0)
	else:
		if y > (1.55 if not hit.mount else 1.55 + Horse.SADDLE - 0.85): dmg *= 1.6
		hit.sv_atk = []
		_sv_damage(hit, s, dmg, HIT, dir * 2.5 * a.power, 0.25, 0, Items.ARROW)
	s_arrow_hit.rpc(a.aid, hit.id, at, stopped)
	return true


@rpc("any_peer", "call_local", "reliable")
func c_dodge(k: int) -> void:
	sv_dodge(_sender(), k)


func sv_dodge(id: int, k: int) -> void:
	var f := _acting(id)
	if not f or f.stamina < 10 or f.mount or now() < f.sv_dodge_until + 0.35: return
	f.stamina = maxf(0.0, f.stamina - 20)
	f.sv_regen_at = now() + 0.6
	f.sv_dodge_until = now() + 0.3
	f.sv_budget += 2.5
	s_dodge.rpc(id, clampi(k, 0, 3))


@rpc("any_peer", "call_local", "reliable")
func c_jump() -> void:
	sv_jump(_sender())


func sv_jump(id: int) -> void:
	var f := _acting(id)
	if f: f.stamina = maxf(0.0, f.stamina - 8)


@rpc("any_peer", "call_local", "reliable")
func c_use() -> void:
	sv_use(_sender())


@rpc("any_peer", "call_local", "reliable")
func c_drop() -> void:
	sv_drop(_sender())


func sv_drop(id: int) -> void:
	var f := _acting(id)
	if not f: return
	if f.weapon != "fists":
		_sv_drop(f, f.weapon)
		s_equip.rpc(f.id, "fists", f.shield)
	elif f.shield != "":
		_sv_drop(f, f.shield)
		s_equip.rpc(f.id, "fists", "")


@rpc("any_peer", "call_local", "reliable")
func c_chat(text: String) -> void:
	var id := _sender()
	if not players.has(id): return
	var t := now()
	if t < _strikes.get("chat%d" % id, 0.0): return
	_strikes["chat%d" % id] = t + 0.5
	text = text.strip_edges().replace("\n", " ").left(120)
	if text != "":
		s_feed.rpc("%s: %s" % [players[id].name, text], players[id].team)


# --- movement state --------------------------------------------------------

func _send_state(delta: float) -> void:
	_snap_t += delta
	var f := me()
	if _snap_t < TICK or not f or not f.alive: return
	_snap_t = fmod(_snap_t, TICK)
	c_state.rpc_id(1, f.epoch, f.global_position, f.yaw, f.pitch, f.byaw, f.velocity, f.flags())


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func c_state(ep: int, pos: Vector3, yaw: float, pitch: float, byaw: float, vel: Vector3, fl: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	var f := _acting(id)
	if not f or ep != f.epoch: return
	if not (pos.is_finite() and vel.is_finite() and is_finite(yaw) and is_finite(pitch) and is_finite(byaw)): return
	# Movement check: distance is paid from a budget that refills at top speed.
	var t := now()
	var top := (Fighter.GALLOP if f.mount else Fighter.SPRINT * 1.1) * 1.2
	f.sv_budget = minf(f.sv_budget + (t - f.sv_net_time) * top, 9.0 if f.mount else 6.0)
	f.sv_net_time = t
	var step := Vector2(pos.x - f.sv_net_pos.x, pos.z - f.sv_net_pos.z).length()
	if step > f.sv_budget or absf(pos.x) > world.hx + 2 or absf(pos.z) > world.hz + 2 or pos.y > 40:
		s_place.rpc(id, f.sv_net_pos, (f.epoch + 1) % 256)
		return
	f.sv_budget -= step
	f.sv_net_pos = pos
	f.sv_net_vel = vel.limit_length(20)
	f.push_snap(pos, yaw, pitch, byaw, vel, fl)
	# combat uses the newest facing and guard, not the smoothed one
	f.yaw = yaw
	f.pitch = pitch
	f.byaw = byaw
	f.apply_flags(fl)


const FAR := 32.0        # beyond this a client hears of a fighter half as often
const POS := 160.0       # position steps per metre
var _tick := 0
var _slots := {}         # slot -> Fighter, on clients


## Each client gets its own packet: 19 bytes per fighter, distant ones only every other tick.
func _sv_snapshot() -> void:
	_tick += 1
	var ids := multiplayer.get_peers()
	if ids.is_empty(): return
	var rows := []
	for f: Fighter in fighters.values():
		var b := StreamPeerBuffer.new()
		var p := f.auth_pos()
		var v := f.velocity if f.controlled else f.sv_net_vel
		b.put_u8(players[f.id].slot)
		b.put_u8(f.epoch)
		for x in [p.x, p.y, p.z]: b.put_16(clampi(roundi(x * POS), -32767, 32767))
		for x in [f.yaw, f.byaw]: b.put_16(roundi(wrapf(x, -PI, PI) / PI * 32767.0))
		b.put_8(clampi(roundi(f.pitch * 80.0), -127, 127))
		for x in [v.x, v.y, v.z]: b.put_8(clampi(roundi(x * 6.0), -127, 127))
		b.put_u8(f.flags())
		b.put_u8(f.hp)
		b.put_u8(int(f.stamina))
		rows.append([players[f.id].slot, p, b.data_array, f.id])
	for id in ids:
		if not fighters.has(id): continue
		var at: Vector3 = fighters[id].auth_pos()
		var out := PackedByteArray()
		for r in rows:
			if r[3] == id or (_tick + r[0]) % 2 == 0 or at.distance_squared_to(r[1]) < FAR * FAR:
				out.append_array(r[2])
		s_snap.rpc_id(id, out)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func s_snap(data: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	while b.get_available_bytes() >= 19:
		var f: Fighter = _slots.get(b.get_u8())
		var ep := b.get_u8()
		var p := Vector3(b.get_16(), b.get_16(), b.get_16()) / POS
		var y := b.get_16() / 32767.0 * PI
		var by := b.get_16() / 32767.0 * PI
		var pi := b.get_8() / 80.0
		var v := Vector3(b.get_8(), b.get_8(), b.get_8()) / 6.0
		var fl := b.get_u8()
		var h := b.get_u8()
		var st := b.get_u8()
		if not is_instance_valid(f) or ep != f.epoch: continue
		f.stamina = st
		if f.alive: f.hp = h
		if not f.controlled:
			f.push_snap(p, y, pi, by, v, fl)


# ===========================================================================
# server announcements (run on every machine)
# ===========================================================================

@rpc("authority", "call_remote", "reliable")
func s_refuse(why: String) -> void:
	Net.close()
	Net.lost.emit(why)


@rpc("authority", "call_remote", "reliable")
func s_welcome(ps: Array, fs: Array, hs: Array, its: Array, lim: int, st: int, which: int, md: int, ru: int) -> void:
	rules = ru
	mode = md
	_load_map(which)
	limit = lim
	state = st
	for h in hs:
		s_horse(h[0], h[3], h[4], h[5], h[6])
	for p in ps:
		s_add(p)
	for f in fs:
		s_spawn(f[0], f[1], f[2], f[3])
		s_equip(f[0], f[6], f[7])
		s_arrows(f[0], f[9])
		fighters[f[0]].hp = f[5]
		if f[8]: s_mount(f[0], f[8])
		if not f[4]: fighters[f[0]].die()
	for i in its:
		s_item_add(i[0], i[1], i[2])


@rpc("authority", "call_local", "reliable")
func s_add(info: Dictionary) -> void:
	if fighters.has(info.id): s_remove(info.id)
	players[info.id] = info
	var f := Fighter.new()
	f.controlled = info.id == my_id() or (info.bot and multiplayer.is_server())
	f.is_local = info.id == my_id()
	fighters[info.id] = f
	_slots[info.slot] = f
	f.setup(self, info)
	add_child(f)
	if info.bot and multiplayer.is_server():
		_brains[info.id] = BotBrain.new(self, f)
	if f.is_local:
		ctl.attach(f)


@rpc("authority", "call_local", "reliable")
func s_remove(id: int) -> void:
	if fighters.has(id):
		var f: Fighter = fighters[id]
		if players.has(id): _slots.erase(players[id].slot)
		f.set_mount(null)
		if f.is_local: ctl.attach(null)
		f.queue_free()
		f.name = "gone%d" % randi()
	fighters.erase(id)
	players.erase(id)
	_brains.erase(id)


@rpc("authority", "call_local", "reliable")
func s_spawn(id: int, pos: Vector3, yaw: float, ep: int) -> void:
	var f: Fighter = fighters.get(id)
	if not f: return
	f.respawn(pos, yaw, ep)
	if _brains.has(id): _brains[id].reset()
	if f.is_local: ctl.on_spawn()


@rpc("authority", "call_local", "reliable")
func s_place(id: int, pos: Vector3, ep: int) -> void:
	var f: Fighter = fighters.get(id)
	if not f: return
	f.epoch = ep
	f.global_position = pos
	f.sv_net_pos = pos
	f.sv_budget = 4.0
	f.snaps.clear()


@rpc("authority", "call_local", "reliable")
func s_equip(id: int, w: String, s: String) -> void:
	var f: Fighter = fighters.get(id)
	if not f: return
	if w != f.weapon and w != "fists" or s != f.shield and s != "":
		Sfx.at("pickup", f.global_position)
	f.equip(w, s)


func on_equip(f: Fighter) -> void:
	if f.is_local:
		ctl.on_equip()


@rpc("authority", "call_local", "reliable")
func s_attack(id: int, move: int, heavy: bool) -> void:
	var f: Fighter = fighters.get(id)
	if f and not f.controlled and f.alive:
		f.play_attack(move, heavy)


@rpc("authority", "call_local", "reliable")
func s_shoot(id: int, aid: int, at: Vector3, v: Vector3, power: float, left: int) -> void:
	var f: Fighter = fighters.get(id)
	if not f: return
	f.arrows = left
	if not f.controlled and f.alive: f.play_loose()
	var a := Arrow.new()
	_arrows[aid] = a
	a.launch(self, aid, id, at, v, power)
	add_child(a)


@rpc("authority", "call_local", "reliable")
func s_arrow_hit(aid: int, id: int, at: Vector3, stopped: bool) -> void:
	var a: Arrow = _arrows.get(aid)
	var f: Fighter = fighters.get(id)
	if is_instance_valid(a):
		if f and f.alive and not (f.mount and at.y - f.global_position.y < Horse.SADDLE): f.stick_arrow(at, a.vel, stopped)
		a.queue_free()
	Sfx.at("arrow_hit", at, 2)
	_arrows.erase(aid)


func drop_arrow(aid: int) -> void:
	_arrows.erase(aid)


@rpc("authority", "call_local", "reliable")
func s_arrows(id: int, n: int) -> void:
	var f: Fighter = fighters.get(id)
	if not f: return
	if n > f.arrows and f.is_local:
		Sfx.at("pickup", f.global_position)
	f.arrows = n


@rpc("authority", "call_local", "reliable")
func s_heal(id: int, hp: int, gain: int) -> void:
	var f: Fighter = fighters.get(id)
	if not f: return
	f.hp = hp
	Sfx.at("heal", f.global_position, 0 if f.is_local else -6)
	fx.heal(f.global_position + Vector3.UP * 1.2, gain)
	if f.is_local: hud.healed(gain)


@rpc("authority", "call_local", "reliable")
func s_dodge(id: int, k: int) -> void:
	var f: Fighter = fighters.get(id)
	if f and not f.controlled and f.alive:
		f.play_dodge(k)


@rpc("authority", "call_local", "reliable")
func s_hit(id: int, by: int, res: int, dmg: int, hp: int, knock: Vector3, stun: float, fx_ := 0) -> void:
	var f: Fighter = fighters.get(id)
	var a: Fighter = fighters.get(by)
	if not f: return
	f.hp = hp
	f.push(knock, stun)
	f.show_hit(stun, fx_)
	var up := 1.2 + (Horse.SADDLE if f.mount and res != HORSE else 0.0)
	var p := f.global_position + Vector3(0, up, 0)
	if a: p += (a.global_position - f.global_position).normalized() * 0.4
	match res:
		HIT, TRAMPLE, HORSE:
			Sfx.any("punch" if res != HIT or not a or a.weapon == "fists" or a.rooted_until > now() - 0.4 or a.weapon in ["mace", "hammer"] else "slash", p, 2)
			fx.burst(p, Color(1.0, 0.85, 0.5) if res != HORSE else Color(0.8, 0.6, 0.4), 10)
		SHIELDED:
			Sfx.any("shield", p, 2)
			fx.burst(p, Color(0.8, 0.85, 1.0), 7)
		WEAPON_BLOCK:
			Sfx.any("clang", p)
			fx.burst(p, Color(1.0, 0.8, 0.4), 9)
		PARRY:
			if dmg == 0 and stun == 0.0:
				Sfx.at("parry", p, 4)
				fx.burst(p, Color(1, 1, 0.8), 22)
		BREAK:
			Sfx.at("guardbreak", p, 3)
			fx.burst(p, Color(1, 0.6, 0.3), 16)
	if by == my_id() and id != by and dmg > 0:
		fx.number(p + Vector3.UP * 0.6, dmg, res)
		hud.hitmark(hp <= 0 and res != HORSE)
	if f.is_local and a:
		ctl.on_hurt(a.global_position, dmg, res, stun)


@rpc("authority", "call_local", "reliable")
func s_die(id: int, by: int, weapon: String) -> void:
	var f: Fighter = fighters.get(id)
	if not f: return
	f.die()
	if players.has(id) and players.has(by):
		hud.kill(players[by], players[id], weapon)
	if f.is_local:
		ctl.on_death(by)


@rpc("authority", "call_local", "reliable")
func s_mount(id: int, hid: int) -> void:
	var f: Fighter = fighters.get(id)
	if not f: return
	f.set_mount(horses.get(hid) if hid else null)
	if hid: Sfx.at("jump", f.global_position)
	if f.is_local: ctl.on_mount()


@rpc("authority", "call_local", "reliable")
func s_horse(hid: int, pos: Vector3, yaw: float, hp: int, alive: bool) -> void:
	var h: Horse = horses.get(hid)
	if not h: return
	h.global_position = pos
	h.rotation.y = yaw
	h.hp = hp
	h.alive = alive
	h.idle_since = now()
	h._last = pos
	h.set_solid(alive and h.rider == 0)


func _add_horse(hid: int, pos: Vector3, yaw: float, team: int) -> void:
	var h := Horse.new()
	horses[hid] = h
	h.setup(hid, pos, yaw, team)
	add_child(h)


@rpc("authority", "call_local", "reliable")
func s_item_add(iid: int, item: String, pos: Vector3) -> void:
	s_item_del(iid)
	items[iid] = {item = item, pos = pos, expires = 0.0, node = fx.pickup(item, pos)}


@rpc("authority", "call_local", "reliable")
func s_item_del(iid: int) -> void:
	if items.has(iid):
		if items[iid].node: items[iid].node.queue_free()
		items.erase(iid)


@rpc("authority", "call_local", "reliable")
func s_stats(rows: Array) -> void:
	for r in rows:
		if players.has(r[0]):
			players[r[0]].k = r[1]
			players[r[0]].d = r[2]
			players[r[0]].pts = r[3]


@rpc("authority", "call_local", "reliable")
func s_match(st: int, tl: float, b: float, r: float, o: int, pr: float, at: int, sg: int, rd: int) -> void:
	state = st
	time_left = tl
	if not multiplayer.is_server():
		score = [b, r]
		flag_prog = pr
		attacker = at
		siege_round = rd
	stage = sg
	if world and world.get_meta("flag", []) != [o, sg, at]:
		world.set_meta("flag", [o, sg, at])
		world.set_flag(o, flag_pos(), mode != FREE)
	flag_owner = o


@rpc("authority", "call_local", "reliable")
func s_banner(text: String, sound: String) -> void:
	hud.banner(text)
	Sfx.ui(sound, -4)


@rpc("authority", "call_local", "reliable")
func s_feed(text: String, team: int) -> void:
	hud.feed(text, team)
	if Net.headless: print(text)


@rpc("authority", "call_local", "reliable")
func s_end(winner: int, text: String) -> void:
	state = 1
	hud.show_end(text, winner if mode != FREE else (0 if winner == my_id() else 1))
	Sfx.ui("horn_win" if winner == (my_id() if mode == FREE else my_team()) else "horn_lose", -3)
	for f: Fighter in fighters.values():
		if f.alive and (f.id if mode == FREE else f.team) == winner and not f.mount:
			Fighter.shot(f.nodes, "full", "Cheer")


@rpc("authority", "call_local", "reliable")
func s_restart(which: int) -> void:
	state = 0
	_load_map(which)
	hud.hide_end()

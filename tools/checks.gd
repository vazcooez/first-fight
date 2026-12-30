extends Node
## Checks the host's rules, kicks and duels:  godot --headless -- --server --bots 3 --mode 0 --rules R --checks [--duels | --arms | --bow]
## R is weapons, fists,kicks or fists,weapons,kicks. Exits with 1 if anything is wrong.
var g: Game
var bad := 0

func ok(name: String, v: bool) -> void:
	print(("ok    " if v else "WRONG ") + name)
	if not v: bad += 1

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

## Puts b in front of a, both fresh, and lets a use a move. Returns the damage b took.
func hit(a: Fighter, b: Fighter, move: int, gap := 1.3) -> int:
	await wait(1.0)
	for f in [a, b]:
		f.hp = 100; f.stamina = 100.0; f.busy_until = 0.0; f.stun_until = 0.0; f.velocity = Vector3.ZERO; f.in_block = false
	var at := Vector3(g.world.at(-20, 2)) + Vector3.UP * 0.1
	if a.duel and g.duels: at = g.duels.values()[0].at
	a.global_position = at; b.global_position = at + Vector3(gap, 0, 0)
	a.yaw = PI / 2; b.yaw = -PI / 2; a.pitch = 0
	await wait(0.15)
	a.try_attack(move)
	await wait(0.62)
	return 100 - b.hp

func _ready() -> void:
	await wait(0.8)
	g = get_parent().game
	g._brains.clear()
	g._bot_duel = INF
	var fs := g.fighters.values()
	var a: Fighter = fs[0]
	var b: Fighter = fs.filter(func(f): return f.team != a.team)[0]
	var c: Fighter = fs.filter(func(f): return f != a and f != b)[0]
	for f in fs: f.in_move = Vector2.ZERO
	c.global_position = g.world.at(-20, 14)
	var duel := "--duels" in OS.get_cmdline_user_args()
	var arms := "--arms" in OS.get_cmdline_user_args()
	if "--bow" in OS.get_cmdline_user_args(): await archery(a, b, c)
	else: match -1 if duel else (-2 if arms else g.rules):
		-2:
			for w in Items.WEAPONS.keys().filter(func(w): return w != "bow"):
				g.s_equip(a.id, w, "")
				var got := []
				for m in 4: got.append(await hit(a, b, m))
				ok("%s, four directions %s" % [Items.label(w), got], got.min() > 0)
		-1: await duels(a, b, c)
		Game.WEAPONS:
			ok("everyone starts armed", a.weapon == "sword")
			ok("sword works", await hit(a, b, Items.RIGHT) > 0)
			ok("kick is refused", await hit(a, b, Items.FRONT) == 0)
			g.s_equip(a.id, "fists", "")
			ok("punch is refused", await hit(a, b, Items.STAB) == 0)
			g.sv_attack(a.id, Items.FRONT, false); await wait(0.6)
			ok("server refuses a forged kick", b.hp == 100)
			ok("weapons lie on the field", g.items.size() > 0)
		Game.FISTS | Game.KICKS:
			ok("no weapons on the field", g.items.values().all(func(i): return i.item == "potion") and g.items.size() > 0)
			ok("punch works", await hit(a, b, Items.STAB) > 0)
			ok("kick works", await hit(a, b, Items.FRONT) > 0)
			g.s_equip(a.id, "sword", "")
			ok("weapon blow is refused", await hit(a, b, Items.RIGHT) == 0)
		Game.KICKS:
			ok("punch is refused", await hit(a, b, Items.STAB) == 0)
			ok("kick works", await hit(a, b, Items.ROUND) > 0)
		_:
			for m in [Items.FRONT, Items.LOW, Items.ROUND, Items.KNEE, Items.FLY]:
				ok("%s lands" % Items.MOVE_NAMES[m], await hit(a, b, m, 1.1 if m == Items.KNEE else 1.4) > 0)
				if m == Items.LOW: ok("low kick slows", b.slow_until > Fighter.now())
			ok("sweep lands", await hit(a, b, Items.SWEEP) > 0)
			ok("sweep knocks down", b.is_down())
			a.busy_until = 0.0; b.hp = 100; a.try_attack(Items.STOMP); await wait(0.5)
			ok("stomp hurts the fallen (%d)" % (100 - b.hp), b.hp <= 75)
	print("%d wrong" % bad)
	get_tree().quit(1 if bad else 0)


func duels(a: Fighter, b: Fighter, c: Fighter) -> void:
	g.s_equip(a.id, "fists", ""); g.s_equip(b.id, "fists", "")
	await wait(1.2)
	a.hp = 40
	a.global_position = g.world.at(-20, 2); b.global_position = g.world.at(-17, 2)
	g._asks[b.id] = [a.id, Fighter.now() + 9]; g.sv_duel(b.id, a.id)
	ok("duel starts, both healed", a.duel == b.id and b.duel == a.id and a.hp == 100)
	ok("no blows during the countdown", await hit(a, b, Items.STAB) == 0)
	await wait(2.0)
	ok("others cannot hurt a duellist", await hit(c, b, Items.STAB) == 0)
	ok("a duellist cannot hurt others", await hit(a, c, Items.STAB) == 0)
	ok("duellists hurt each other", await hit(a, b, Items.STAB) > 0)
	var k: int = g.players[a.id].k
	b.hp = 1; a.busy_until = 0.0; b.global_position = a.global_position + Vector3(1.3, 0, 0); await wait(0.7); a.try_attack(Items.STAB); await wait(0.5)
	ok("the duel ends with a kill", not b.alive and g.players[a.id].k == k + 1 and a.duel == 0 and g.duels.is_empty() and a.hp == 100)
	g._duel_rest.clear()
	var pts: float = g.score[a.team]
	c.team = a.team
	g._asks[c.id] = [a.id, Fighter.now() + 9]; g.sv_duel(c.id, a.id)
	ok("team-mates can duel", a.duel == c.id)
	await wait(3.1)
	c.global_position = g.world.at(-20, 22)
	await wait(5.6)
	ok("leaving the ring loses the duel", a.duel == 0 and c.alive and g.score[a.team] < pts + 5.0)


## a shoots at b from a distance. Returns the damage done.
func shoot(a: Fighter, b: Fighter, gap: float, hold := 1.0, up := 0.0) -> int:
	for f in [a, b]:
		f.hp = 100; f.stamina = 100.0; f.busy_until = 0.0; f.stun_until = 0.0; f.velocity = Vector3.ZERO
	a.global_position = g.world.at(-24, 0) + Vector3.UP * 0.1
	b.global_position = g.world.at(-24 + gap, 0) + Vector3.UP * 0.1
	b.yaw = -PI / 2
	await wait(0.2)
	var time := gap / Items.arrow_speed(minf(1.0, hold / Items.DRAW))
	a.aim_dir = b.global_position + Vector3.UP * (1.2 + up + 0.5 * Arrow.GRAVITY * time * time) - a.arrow_from(a.global_position)
	a.yaw = PI / 2; a.pitch = atan2(a.aim_dir.y, gap)
	a.in_draw = true
	await wait(hold)
	a.in_draw = false
	await wait(0.2 + time)
	return 100 - b.hp


func archery(a: Fighter, b: Fighter, c: Fighter) -> void:
	c.global_position = g.world.at(-40, 20)
	g._spots.clear()
	for k in g.items.keys(): g.s_item_del(k)
	g._sv_put("bow", a.global_position, 0.0); g.sv_use(a.id)
	ok("bow picked up with %d arrows" % a.arrows, a.weapon == "bow" and a.arrows == Items.QUIVER)
	var full := await shoot(a, b, 14.0)
	ok("full draw hits at 14 m (%d)" % full, full > 25)
	ok("an arrow is used up", a.arrows == Items.QUIVER - 1)
	var weak := await shoot(a, b, 7.0, 0.35)
	ok("a short draw is weaker (%d)" % weak, weak > 0 and weak < full)
	var head := await shoot(a, b, 10.0, 1.0, 0.55)
	ok("a head shot hurts more (%d)" % head, head > full)
	g.s_equip(b.id, "sword", "kite"); b.in_block = true
	ok("a raised shield stops arrows", await shoot(a, b, 10.0) == 0)
	b.in_block = false
	c.team = a.team; c.global_position = g.world.at(-20, 0)
	ok("arrows pass friends", await shoot(a, b, 10.0) > 0 and c.hp == 100)
	c.global_position = g.world.at(-40, 20)
	g._sv_put("sword", a.global_position, 0.0); g.sv_use(a.id)
	var bow: Array = g.items.values().filter(func(i): return i.item == "bow")
	ok("a dropped bow keeps its arrows", bow.size() == 1 and bow[0].arrows == Items.QUIVER - 5)
	g.sv_use(a.id); g.s_arrows(a.id, 0)
	ok("no arrows, no shot", await shoot(a, b, 10.0) == 0)
	g._sv_put("arrows", a.global_position, 0.0); await wait(0.1)
	ok("a bundle refills the quiver", a.arrows == Items.QUIVER)
	var n := a.arrows
	a.in_draw = true; await wait(0.5); a.in_block = true; await wait(0.1); a.in_draw = false; await wait(0.1); a.in_block = false
	ok("right mouse lowers the bow", a.arrows == n)
	a.hp = 30; g._sv_put("potion", a.global_position, 0.0); await wait(0.1)
	ok("a flask heals 50", a.hp == 80)
	g._sv_put("potion", a.global_position, 0.0); await wait(0.1)
	ok("never above full health", a.hp == 100)
	g._sv_put("potion", a.global_position, 0.0); await wait(0.1)
	ok("the healthy leave a flask", g.items.values().any(func(i): return i.item == "potion"))
	# every supply and bow must stand where people can walk
	var blocked := 0
	for m in 4:
		g._load_map(m); g.world.bake_nav(); await wait(0.4)
		var map := g.get_world_3d().navigation_map
		var free := func(q: Vector3) -> bool:
			var p := NavigationServer3D.map_get_closest_point(map, q)
			return Vector2(p.x - q.x, p.z - q.z).length() < 0.5 and absf(p.y - q.y) < 1.0
		for s in g.world.item_spots():
			if not s[0] in ["bow", "arrows", "potion"] or free.call(s[1]): continue
			blocked += 1
			var hint := ""
			for k in 200:   # nearest free ground on both sides of the map
				var o := Vector2.from_angle(k * 2.4) * 0.35 * sqrt(k)
				var q := g.world.at(s[1].x + o.x, s[1].z + o.y)
				if free.call(q) and free.call(g.world.at(-q.x, -q.z)):
					hint = "%.1f, %.1f" % [q.x, q.z]
					break
			print("%s: %s at %.1f, %.1f is out of reach, try %s" % [g.world.m.name, s[0], s[1].x, s[1].z, hint])
	ok("supplies are within reach on all maps", blocked == 0)

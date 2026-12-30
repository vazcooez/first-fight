extends Node
## Checks the host's rules, kicks and duels:  godot --headless -- --server --bots 3 --mode 0 --rules R --checks [--duels | --arms]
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
	match -1 if duel else (-2 if arms else g.rules):
		-2:
			for w in Items.WEAPONS:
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
			ok("no weapons on the field", g.items.is_empty())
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

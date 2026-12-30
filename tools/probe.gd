extends Node
## Test helper:  godot --headless -- --solo --probe 20 [...]  prints match facts, then quits.
var t := 0.0
var last := 0.0
var end := 0.0
var travel := {}
var prev := {}
var frames := 0
var maxstep := 0.0

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	end = float(a[a.find("--probe") + 1])

func _process(d: float) -> void:
	t += d
	frames += 1
	maxstep = maxf(maxstep, d)
	var g: Game = get_parent().game
	if g:
		for f in g.fighters.values():
			if prev.has(f.id): travel[f.id] = travel.get(f.id, 0.0) + minf(3.0, f.global_position.distance_to(prev[f.id]))
			prev[f.id] = f.global_position
	if t - last > 5.0 and g:
		last = t
		print("%s/%s att=%d stage=%d rd=%d " % [Game.MODES[g.mode], g.world.m.name if g.world else "", g.attacker, g.stage, g.siege_round], "t=%.0f players=%d duels=%d fps=%d worst=%.3f state=%d score=%s flag=%d prog=%.2f items=%d" % [t, g.players.size(), g.duels.size(), frames / t, maxstep, g.state, g.score, g.flag_owner, g.flag_prog, g.items.size()])
		maxstep = 0
	if t > end:
		if g:
			for p in g.players.values():
				var f: Fighter = g.fighters[p.id]
				print("%s team=%d k=%d d=%d pts=%d travel=%.0f %s/%s mount=%s hp=%d pos=%s" % [p.name, p.team, p.k, p.d, p.pts, travel.get(p.id, 0), f.weapon, f.shield, f.mount != null, f.hp, f.global_position.round()])
		get_tree().quit()

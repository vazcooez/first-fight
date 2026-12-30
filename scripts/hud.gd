class_name Hud
extends CanvasLayer
## In-match interface.

var game: Node
var root := Control.new()
var _score: Array[Label] = []
var _score_bar: Array[ProgressBar] = []
var _timer: Label
var _role: Label
var _sides: Array[Label] = []
var _hp: ProgressBar
var _st: ProgressBar
var _horse: ProgressBar
var _gear: Label
var _gear2: Label
var _prompt: Label
var _banner: Label
var _feed := VBoxContainer.new()
var _log := VBoxContainer.new()
var _chat := LineEdit.new()
var _cross: Control
var _mark := 0.0
var _mark_kill := false
var _red := ColorRect.new()
var _red_a := 0.0
var _dir := 0.0
var _dir_a := 0.0
var _dead: Label
var _dead_at := 0.0
var _board: PanelContainer
var _board_box: VBoxContainer
var _end: Label
var _pause: Control
var _obj: Label
var _help := PanelContainer.new()
var _help_grid := GridContainer.new()
var _help_state := ""
var _flag_bar: Control
var _st_flash := 0.0
var _no_until := 0.0
var _foe: Label
var _foe_hp: ProgressBar
var _ask: Label


func _ready() -> void:
	visible = not Net.headless
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UI.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_red.set_anchors_preset(Control.PRESET_FULL_RECT)
	_red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = "shader_type canvas_item; uniform float a; void fragment(){ float d = distance(UV, vec2(0.5)) * 1.45; COLOR = vec4(0.7, 0.02, 0.02, smoothstep(0.55, 1.1, d) * a); }"
	_red.material = sm
	root.add_child(_red)
	_cross = Control.new()
	_cross.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.draw.connect(_draw_cross)
	root.add_child(_cross)
	_top()
	_bottom()
	_obj = _lab("", 17, UI.PARCH)
	_prompt = _anchored(_lab("", 23), Control.PRESET_CENTER, Vector2(0, 120))
	_banner = _anchored(_lab("", 44, UI.PARCH, true), Control.PRESET_CENTER_TOP, Vector2(0, 150))
	_ask = _anchored(_lab("", 26, UI.GOLD), Control.PRESET_CENTER_TOP, Vector2(0, 215))
	_foe = _anchored(_lab("", 21), Control.PRESET_CENTER_TOP, Vector2(0, 0))
	_foe.offset_top = 112
	_foe.grow_vertical = Control.GROW_DIRECTION_END
	_foe_hp = _bar(Color(0.8, 0.2, 0.18), 320, 14)
	_foe_hp.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_foe_hp.offset_left = -160
	_foe_hp.offset_right = 160
	_foe_hp.offset_top = 142
	_foe_hp.offset_bottom = 156
	root.add_child(_foe_hp)
	_dead = _anchored(_lab("", 34, UI.PARCH, true), Control.PRESET_CENTER, Vector2(0, -60))
	_end = _anchored(_lab("", 58, UI.GOLD, true), Control.PRESET_CENTER_TOP, Vector2(0, 70))
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 18)
	_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_feed)
	_controls()
	_scoreboard()


## The list of keys at the left edge. H hides it, and the choice is remembered.
func _controls() -> void:
	_help.add_theme_stylebox_override("panel", UI.style(Color(0.04, 0.045, 0.06, 0.58), Color(0, 0, 0, 0), 0, 10))
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.position = Vector2(18, 84)
	_help_grid.columns = 2
	_help_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help_grid.add_theme_constant_override("h_separation", 12)
	_help_grid.add_theme_constant_override("v_separation", 0)
	_help.add_child(_help_grid)
	root.add_child(_help)


## Shows only what works right now: on foot or on horseback, and what the host allows.
func _fill_controls(f: Fighter) -> void:
	var riding: bool = f != null and f.mount != null
	var shield: bool = f != null and f.shield != ""
	var lance: bool = f != null and f.weapon == "lance"
	var bow: bool = f != null and f.weapon == "bow"
	var state := str([Cfg.show_controls, riding, shield, lance, bow, game.rules])
	if state == _help_state: return
	_help_state = state
	for c in _help_grid.get_children():
		_help_grid.remove_child(c)
		c.queue_free()
	var rows := []
	if Cfg.show_controls:
		rows = [["W A S D", "Ride" if riding else "Move"], ["Shift", "Gallop" if riding else "Sprint"], ["Space", "Jump"]]
		if not riding: rows.append(["Ctrl", "Dodge"])
		if bow:
			rows += [["Hold left", "Draw the bow"], ["Let go", "Shoot"], ["Right mouse", "Lower the bow"]]
		elif game.rules & (Game.FISTS | Game.WEAPONS):
			rows += [["Left mouse", "Strike"], ["+ move mouse", "Left, right, over, thrust"], ["Q", "Heavy strike"]]
		if not bow: rows.append(["Right mouse", "Couch lance at speed" if riding and lance else "Block"])
		if shield and not riding: rows.append(["Block + left", "Shield bash"])
		if game.rules & Game.KICKS and not riding:
			rows += [["F", "Kick"], ["A or D + F", "Roundhouse"], ["S + F", "Low kick"], ["W + F", "Knee, up close"], ["Sprint + F", "Flying kick"], ["F on fallen", "Stomp"], ["C", "Leg sweep"]]
		if not riding: rows.append(["B", "Duel"])
		rows.append(["E", "Dismount" if riding else "Pick up, mount"])
		if game.rules & Game.WEAPONS: rows.append(["G", "Drop weapon"])
		rows += [["V", "First or third person"], ["Tab", "Scores"], ["T", "Chat"], ["Esc", "Menu"]]
	rows.append(["H", "Hide controls" if Cfg.show_controls else "Show controls"])
	for r in rows:
		for i in 2:
			var l := UI.shadow(UI.label(r[i], 16, UI.GOLD if i == 0 else UI.PARCH))
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_help_grid.add_child(l)
	_help.reset_size()


func _lab(t: String, s := 20, c := UI.PARCH, title := false) -> Label:
	var l := UI.shadow(UI.label(t, s, c, title))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l


func _anchored(l: Label, p: int, off: Vector2) -> Label:
	l.set_anchors_preset(p)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.grow_vertical = Control.GROW_DIRECTION_BOTH
	l.offset_left = off.x
	l.offset_right = off.x
	l.offset_top = off.y
	l.offset_bottom = off.y
	return l


func _bar(c: Color, w: float, h: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(w, h)
	b.max_value = 100
	b.step = 0.1
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("background", UI.style(Color(0.04, 0.045, 0.06, 0.8), Color(0, 0, 0, 0.6), 2, 0))
	b.add_theme_stylebox_override("fill", UI.style(c, Color(0, 0, 0, 0.6), 2, 0))
	return b


func _top() -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 12)
	h.grow_horizontal = Control.GROW_DIRECTION_BOTH
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(h)
	for t in 2:
		var l := UI.shadow(UI.label("0", 36, UI.team(t).lightened(0.15)))
		l.add_theme_font_override("font", load("res://assets/fonts/AlegreyaSans-ExtraBold.ttf"))
		l.custom_minimum_size.x = 80
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if t == 0 else HORIZONTAL_ALIGNMENT_LEFT
		var b := _bar(UI.team(t).darkened(0.12), 210, 16)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if t == 0: b.fill_mode = ProgressBar.FILL_END_TO_BEGIN
		_score.append(l)
		_score_bar.append(b)
	_timer = UI.shadow(UI.label("15:00", 24))
	_timer.custom_minimum_size.x = 76
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for c in [_score[0], _score_bar[0], _timer, _score_bar[1], _score[1]]:
		h.add_child(c)
	_role = _anchored(_lab("", 19), Control.PRESET_CENTER_TOP, Vector2(0, 0))
	_role.grow_vertical = Control.GROW_DIRECTION_END
	_role.offset_top = 82
	for t in 2:
		var l := _anchored(_lab(["You", "Best rival"][t], 19), Control.PRESET_CENTER_TOP, Vector2([-155, 155][t], 48))
		l.grow_vertical = Control.GROW_DIRECTION_END
		_sides.append(l)
	_flag_bar = Control.new()
	_flag_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_flag_bar.offset_top = 66
	_flag_bar.draw.connect(_draw_flag)
	root.add_child(_flag_bar)


func _draw_flag() -> void:
	var w := 90.0
	_flag_bar.draw_rect(Rect2(-w - 2, -2, w * 2 + 4, 11), Color(0, 0, 0, 0.6))
	var p: float = game.flag_prog
	_flag_bar.draw_rect(Rect2(minf(0, p * w), 0, absf(p) * w, 7), UI.team(0 if p < 0 else 1))
	_flag_bar.draw_rect(Rect2(-1, -4, 2, 15), UI.PARCH)


func _bottom() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 22)
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(v)
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_log)
	_chat.visible = false
	_chat.max_length = 120
	_chat.placeholder_text = "Say something, Enter to send"
	_chat.custom_minimum_size.x = 380
	_chat.text_submitted.connect(func(s): game.c_chat.rpc_id(1, s) if s != "" else null; _close_chat())
	v.add_child(_chat)
	_horse = _bar(Color(0.72, 0.5, 0.28), 300, 12)
	_horse.max_value = Horse.MAX_HP
	_hp = _bar(Color(0.8, 0.2, 0.18), 300, 24)
	_st = _bar(Color(0.93, 0.76, 0.32), 300, 12)
	for b in [_horse, _hp, _st]:
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(b)
	var g := VBoxContainer.new()
	g.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 22)
	g.grow_vertical = Control.GROW_DIRECTION_BEGIN
	g.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(g)
	_gear = UI.shadow(UI.label("Fists", 30, UI.PARCH, true))
	_gear2 = UI.shadow(UI.label("", 20, Color(0.85, 0.8, 0.7)))
	for l in [_gear, _gear2]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		g.add_child(l)


func _draw_cross() -> void:
	var c := _cross.size * 0.5
	var f: Fighter = game.me()
	if f and f.alive:
		for r in [[3.4, Color(0, 0, 0, 0.55)], [2.0, Color(1, 1, 1, 0.9)]]:
			_cross.draw_circle(c, r[0], r[1])
		if f.weapon == "bow":
			if f.drawing:
				var k := f.draw_power()
				_cross.draw_arc(c, 20, -PI / 2, -PI / 2 + TAU * k, 32, Color(1, 0.86, 0.5, 0.95) if k < 1.0 else Color(1, 1, 1), 3.0)
		elif game.ctl.swing_dir >= 0 and (f.weapon != "fists" or game.rules & Game.FISTS):
			var v: Vector2 = [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN][game.ctl.swing_dir]
			var n := Vector2(-v.y, v.x)
			_cross.draw_colored_polygon(PackedVector2Array([c + v * 25, c + v * 16 + n * 7, c + v * 16 - n * 7]), Color(1, 0.86, 0.5, 0.95))
	if _mark > 0.0:
		var col := Color(1, 0.3, 0.25, _mark) if _mark_kill else Color(1, 1, 1, _mark)
		for a in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_cross.draw_line(c + a * 7, c + a * (15 if not _mark_kill else 19), col, 2.5)
	if _dir_a > 0.0:
		var ang := -_dir - PI / 2
		_cross.draw_arc(c, 110, ang - 0.35, ang + 0.35, 20, Color(1, 0.25, 0.2, _dir_a * 0.8), 7)


# --- events ----------------------------------------------------------------

func flash_stamina() -> void: _st_flash = 1.0
func refuse(move: int) -> void:
	if _no_until > Fighter.now() or (game.me() and game.me().mount): return
	_no_until = Fighter.now() + 3.0
	feed("%s are not allowed here" % ("Kicks" if Items.is_kick(move) else ("Fists" if game.me().weapon == "fists" else "Weapons")), -1)
func healed(n: int) -> void: feed("Healing flask: +%d health" % n, -1)
func hitmark(kill_: bool) -> void:
	_mark = 1.0
	_mark_kill = kill_
	Sfx.ui("hitmark", -8)
func hurt(d: int) -> void: _red_a = clampf(_red_a + d / 35.0, 0.35, 1.0)
func hurt_dir(a: float) -> void:
	_dir = a
	_dir_a = 1.0


func banner(t: String) -> void:
	_banner.text = t
	_banner.modulate.a = 1
	var tw := create_tween()
	tw.tween_interval(2.4)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.7)


func _fade(box: Container, c: Control, secs: float, most: int) -> void:
	box.add_child(c)
	if box.get_child_count() > most: box.get_child(0).queue_free()
	var tw := c.create_tween()
	tw.tween_interval(secs)
	tw.tween_property(c, "modulate:a", 0.0, 0.6)
	tw.tween_callback(c.queue_free)


func feed(t: String, team: int) -> void:
	_fade(_log, UI.shadow(UI.label(t, 19, UI.team(team).lightened(0.35)), 5), 9, 7)


func kill(a: Dictionary, d: Dictionary, weapon: String) -> void:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_END
	h.add_theme_constant_override("separation", 9)
	h.add_child(UI.shadow(UI.label(a.name, 19, UI.team(game.skin(a.id)).lightened(0.2)), 5))
	h.add_child(UI.shadow(UI.label(Items.label(weapon), 16, Color(0.82, 0.78, 0.68)), 5))
	h.add_child(UI.shadow(UI.label(d.name, 19, UI.team(game.skin(d.id)).lightened(0.2)), 5))
	_fade(_feed, h, 6, 6)


func on_spawn() -> void: _dead_at = 0.0
func on_death(by: int) -> void:
	_dead_at = Fighter.now() + Game.RESPAWN
	_dead.set_meta("by", game.players[by].name if game.players.has(by) else "the field")


func show_end(text: String, w: int) -> void:
	_end.text = text
	_end.add_theme_color_override("font_color", UI.team(w))
func hide_end() -> void: _end.text = ""


# --- scoreboard, chat, pause -----------------------------------------------

func _scoreboard() -> void:
	_board = PanelContainer.new()
	_board.set_anchors_preset(Control.PRESET_CENTER)
	_board.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_board.grow_vertical = Control.GROW_DIRECTION_BOTH
	_board.visible = false
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_box = VBoxContainer.new()
	_board.add_child(_board_box)
	root.add_child(_board)


func _fill_board() -> void:
	for c in _board_box.get_children():
		_board_box.remove_child(c)
		c.queue_free()
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	_board_box.add_child(cols)
	var free: bool = game.mode == Game.FREE
	var many: int = game.players.size()
	var size := 20 if many <= 24 else 16
	var split: bool = free and many > 20
	for t in 1 if free and not split else 2:
		var g := GridContainer.new()
		g.columns = 4
		g.add_theme_constant_override("v_separation", 4 if many <= 24 else 0)
		g.add_theme_constant_override("h_separation", 20)
		cols.add_child(g)
		for h in ["Free Fight" if free else ["Blue", "Red"][t], "Kills", "Deaths", "Points"]:
			var head: bool = h in ["Blue", "Red", "Free Fight"]
			var l := UI.label(h, 26 if head else 17, (UI.GOLD if free else UI.team(t)) if head else Color(0.7, 0.67, 0.6), head)
			if head: l.custom_minimum_size.x = 190
			l.size_flags_vertical = Control.SIZE_SHRINK_END
			g.add_child(l)
		var rows: Array = game.players.values().filter(func(p): return free or p.team == t)
		rows.sort_custom(func(a, b): return a.k > b.k if free and a.k != b.k else a.pts > b.pts)
		if split: rows = rows.slice(0, ceili(rows.size() / 2.0)) if t == 0 else rows.slice(ceili(rows.size() / 2.0))
		for p in rows:
			var c: Color = UI.GOLD if p.id == game.my_id() else UI.PARCH
			g.add_child(UI.label(p.name + ("  (bot)" if p.bot else ""), size, c))
			for k in ["k", "d", "pts"]:
				var l := UI.label(str(p[k]), size, c)
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				g.add_child(l)


func blocking_input() -> bool:
	return _chat.visible or _pause != null


func _close_chat() -> void:
	_chat.visible = false
	_chat.text = ""
	_chat.release_focus()
	game.ctl.capture(true)


func _input(e: InputEvent) -> void:
	if Net.headless or e.is_echo(): return
	if e.is_action_pressed("menu"):
		if _chat.visible: _close_chat()
		elif _pause: close_pause()
		else: open_pause()
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("controls") and not blocking_input():
		Cfg.show_controls = not Cfg.show_controls
		Cfg.save()
	elif e.is_action_pressed("chat") and not blocking_input():
		_chat.visible = true
		_chat.grab_focus()
		get_viewport().set_input_as_handled()


func open_pause() -> void:
	game.ctl.capture(false)
	_pause = ColorRect.new()
	_pause.color = Color(0, 0, 0, 0.45)
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_pause)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size.x = 440
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	p.add_child(v)
	v.add_child(UI.label("Banner Clash", 32, UI.GOLD, true))
	v.add_child(UI.button("Return to battle", close_pause, true))
	if game.mode != Game.FREE: v.add_child(UI.button("Switch team", func(): close_pause(); game.c_switch_team.rpc_id(1)))
	UI.settings(v, func(): if game.world: game.world.apply_quality())
	v.add_child(UI.button("Leave match", func(): Cfg.save(); Net.close(); Net.lost.emit("")))


func close_pause() -> void:
	Cfg.save()
	if _pause: _pause.queue_free()
	_pause = null
	game.ctl.capture(true)


# --- per frame -------------------------------------------------------------

func _process(delta: float) -> void:
	if Net.headless: return
	var f: Fighter = game.me()
	for t in 2:
		_score[t].text = str(int(game.score[t]))
		_score_bar[t].max_value = game.limit
		_score_bar[t].value = game.score[t]
	_role.text = ""
	if game.mode == Game.FREE:
		var mine: int = game.players[game.my_id()].k if game.players.has(game.my_id()) else 0
		var top := 0
		for p in game.players.values():
			if p.id != game.my_id(): top = maxi(top, p.k)
		for t in 2:
			_score[t].text = str([mine, top][t])
			_score_bar[t].value = [mine, top][t]
	elif game.mode == Game.SIEGE and game.world:
		for t in 2:
			_score[t].text = "%d%%" % int(minf(game.score[t], 2.0) * 50.0)
		var job := "Take" if game.my_team() == game.attacker else "Hold"
		_role.text = "%s the %s   Round %d of 2" % [job, "keep" if game.stage >= 1 else "centre banner", game.siege_round]
	_flag_bar.visible = game.mode != Game.FREE
	for l in _sides: l.visible = game.mode == Game.FREE
	var tl := maxi(0, int(game.time_left))
	_timer.text = "%d:%02d" % [tl / 60, tl % 60]
	_flag_bar.queue_redraw()
	_mark = maxf(0, _mark - delta * 3.5)
	_dir_a = maxf(0, _dir_a - delta * 1.3)
	_red_a = maxf(0, _red_a - delta * 1.1)
	_st_flash = maxf(0, _st_flash - delta * 2.5)
	_red.material.set_shader_parameter("a", maxf(_red_a, 0.45 if f and f.alive and f.hp < 25 else 0.0))
	_cross.queue_redraw()
	_st.modulate = Color(1, 1, 1).lerp(Color(1, 0.3, 0.3), _st_flash)
	var show_board: bool = Input.is_action_pressed("scores") and not blocking_input() or game.state == 1
	if show_board and (not _board.visible or Engine.get_process_frames() % 20 == 0): _fill_board()
	_board.visible = show_board
	_dead.visible = _dead_at > 0.0 and game.state == 0
	if _dead.visible:
		_dead.text = "Slain by %s\nBack in %d" % [_dead.get_meta("by", ""), maxi(0, ceili(_dead_at - Fighter.now()))]
	_objective()
	_duel(f)
	_fill_controls(f)
	_help.visible = not _board.visible
	_prompt.text = ""
	if not f: return
	_hp.value = lerpf(_hp.value, f.hp, 1.0 - exp(-14.0 * delta))
	_st.value = lerpf(_st.value, f.stamina, 1.0 - exp(-14.0 * delta))
	_horse.visible = f.mount != null
	if f.mount: _horse.value = f.mount.hp
	_gear.text = Items.label(f.weapon)
	_gear2.text = Items.label(f.shield) if f.shield != "" else ""
	if f.weapon == "bow": _gear2.text = "Arrows  %d" % f.arrows if f.arrows > 0 else "No arrows left. Find a bundle"
	if f.mount and f.weapon == "lance":
		_gear2.text = "Hold right mouse at speed to couch the lance"
	if f.alive and game.state == 0:
		if f.mount:
			if f.ground_vel.length() < 1.0: _prompt.text = "[E] Dismount"
		else:
			var u: Variant = game.usable(f, f.global_position)
			if u is int:
				var it: String = game.items[u].item
				_prompt.text = "[E] %s  (%s)" % [Items.label(it), Items.hint(it)]
			elif u is Horse:
				_prompt.text = "[E] Ride horse"
			elif f.duel == 0 and not f.drawing:
				var o: Fighter = game.fighters.get(game.ctl.duel_target())
				if o and o.global_position.distance_to(f.global_position) < 12.0: _prompt.text = "[B] Challenge %s to a duel" % o.pname


func _duel(f: Fighter) -> void:
	var t := Fighter.now()
	var foe: Fighter = game.fighters.get(f.duel) if f and f.duel else null
	_foe.visible = foe != null
	_foe_hp.visible = foe != null
	_ask.text = ""
	if foe:
		_foe_hp.value = foe.hp
		_foe.text = "Duel with %s" % foe.pname
		if t < f.duel_from: _ask.text = "Fight in %d" % ceili(f.duel_from - t)
		elif game.duels.has(f.id) or game.duels.has(f.duel):
			var d: Dictionary = game.duels[f.id if game.duels.has(f.id) else f.duel]
			if Vector2(f.global_position.x - d.at.x, f.global_position.z - d.at.z).length() > Game.DUEL_RING: _ask.text = "Return to the ring or lose the duel"
	elif game.ask_from and t < game.ask_until and game.players.has(game.ask_from):
		_ask.text = "%s challenges you to a duel\n[B] Accept    [N] Refuse    %d" % [game.players[game.ask_from].name, ceili(game.ask_until - t)]


func _objective() -> void:
	if not game.world: return
	var cam: Camera3D = game.ctl.cam
	var p: Vector3 = game.flag_pos() + Vector3(0, 9.0, 0)
	var d := cam.global_position.distance_to(p)
	_obj.visible = d > 16 and game.state == 0 and game.mode != Game.FREE
	var s := cam.unproject_position(p)
	var vp := root.size
	if cam.is_position_behind(p):
		s.x = vp.x - s.x
		s.y = vp.y * 0.5
		s.x = 60.0 if s.x < vp.x * 0.5 else vp.x - 60
	s = s.clamp(Vector2(60, 95), vp - Vector2(60, 140))
	if s.x > vp.x - 330: s.y = maxf(s.y, 225)  # stay below the kill feed
	_obj.text = "%s\n%dm" % ["Keep" if game.mode == Game.SIEGE and game.stage >= 1 else "Banner", int(d)]
	_obj.add_theme_color_override("font_color", UI.team(game.flag_owner))
	_obj.position = s - _obj.size * 0.5

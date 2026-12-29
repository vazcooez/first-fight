class_name UI
## Shared look for menus and the HUD.

const INK := Color(0.07, 0.075, 0.1, 0.82)
const PARCH := Color(0.95, 0.91, 0.8)
const GOLD := Color(0.95, 0.74, 0.33)
const BLUE := Color(0.3, 0.58, 1.0)
const RED := Color(1.0, 0.34, 0.32)

static var _theme: Theme


static func team(t: int) -> Color:
	return [BLUE, RED][t] if t in [0, 1] else PARCH


static func style(bg: Color, border := Color.TRANSPARENT, w := 0, pad := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(w)
	s.set_corner_radius_all(4)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.55
	s.content_margin_bottom = pad * 0.55
	return s


static func theme() -> Theme:
	if _theme: return _theme
	var t := Theme.new()
	t.default_font = load("res://assets/fonts/AlegreyaSans.ttf")
	t.default_font_size = 20
	for c in ["Button", "OptionButton"]:
		t.set_stylebox("normal", c, style(Color(0.16, 0.17, 0.22, 0.95), Color(0.4, 0.37, 0.3), 1, 16))
		t.set_stylebox("hover", c, style(Color(0.25, 0.25, 0.3, 0.98), GOLD, 1, 16))
		t.set_stylebox("pressed", c, style(Color(0.35, 0.27, 0.14, 1), GOLD, 1, 16))
		t.set_stylebox("disabled", c, style(Color(0.12, 0.12, 0.15, 0.7), Color(0.25, 0.25, 0.25), 1, 16))
		t.set_stylebox("focus", c, style(Color.TRANSPARENT, GOLD, 2, 16))
		t.set_color("font_color", c, PARCH)
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_pressed_color", c, Color.WHITE)
	t.set_stylebox("normal", "LineEdit", style(Color(0.03, 0.035, 0.05, 0.9), Color(0.4, 0.37, 0.3), 1, 12))
	t.set_stylebox("focus", "LineEdit", style(Color.TRANSPARENT, GOLD, 2, 12))
	t.set_stylebox("panel", "PanelContainer", style(INK, Color(0.45, 0.38, 0.24, 0.7), 1, 22))
	t.set_color("font_color", "Label", PARCH)
	t.set_color("font_color", "CheckButton", PARCH)
	_theme = t
	return t


static func label(text: String, size := 20, color := PARCH, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if title:
		l.add_theme_font_override("font", title_font())
	return l


static func title_font() -> Font:
	var f := FontVariation.new()
	f.base_font = load("res://assets/fonts/Cinzel.ttf")
	f.variation_opentype = {"wght": 800}
	return f


static func shadow(l: Label, n := 6) -> Label:
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", n)
	return l


static func button(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(func(): Sfx.ui("click"); cb.call())
	if primary:
		b.add_theme_stylebox_override("normal", style(Color(0.62, 0.42, 0.12), GOLD, 1, 16))
		b.add_theme_stylebox_override("hover", style(Color(0.76, 0.53, 0.17), Color(1, 0.9, 0.6), 1, 16))
	return b


static func row(text: String, c: Control, w := 170) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := label(text, 19, Color(0.82, 0.78, 0.7))
	l.custom_minimum_size.x = w
	h.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	return h


static func options(list: Array, sel: int, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	for i in list: o.add_item(i)
	o.select(sel)
	o.item_selected.connect(cb)
	return o


static func slider(lo: float, hi: float, step: float, v: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = v
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(180, 24)
	s.value_changed.connect(cb)
	return s


static func check(v: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.button_pressed = v
	c.toggled.connect(cb)
	return c


## Settings rows, used by both the main menu and the pause menu.
static func settings(box: VBoxContainer, changed: Callable) -> void:
	var ap := func(k: String, v: Variant):
		Cfg.set(k, v)
		Cfg.apply()
		Sfx.music_volume()
		changed.call()
	box.add_child(row("Mouse speed", slider(0.2, 3, 0.05, Cfg.sens, func(v): ap.call("sens", v))))
	box.add_child(row("Field of view", slider(60, 105, 1, Cfg.fov, func(v): ap.call("fov", v))))
	box.add_child(row("Volume", slider(0, 1, 0.02, Cfg.volume, func(v): ap.call("volume", v))))
	box.add_child(row("Music", slider(0, 1, 0.02, Cfg.music, func(v): ap.call("music", v))))
	box.add_child(row("Graphics", options(["Low", "Medium", "High"], Cfg.quality, func(i): ap.call("quality", i))))
	box.add_child(row("Fullscreen", check(Cfg.fullscreen, func(v): ap.call("fullscreen", v))))
	box.add_child(row("Invert mouse", check(Cfg.invert_y, func(v): ap.call("invert_y", v))))

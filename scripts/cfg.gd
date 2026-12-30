extends Node
## Player settings, saved to user://settings.cfg, and the input map.

const PATH := "user://settings.cfg"
var pname := ""
var look := 0
var team := -1
var sens := 1.0
var fov := 72.0
var volume := 0.8
var music := 0.5
var fullscreen := false
var quality := 2
var invert_y := false
var last_ip := "127.0.0.1"
var map := -1
var mode := 0
var bots := 9
var score_limit := 300
var first_person := false
var allow_fists := true
var allow_weapons := true
var allow_kicks := true
const KEYS := ["show_controls", "pname", "look", "team", "sens", "fov", "volume", "music", "fullscreen", "quality", "invert_y", "last_ip", "map", "mode", "bots", "score_limit", "first_person", "allow_fists", "allow_weapons", "allow_kicks"]
var show_controls := true   # the list of keys during a match

const BINDS := {
	"fwd": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D, "jump": KEY_SPACE, "sprint": KEY_SHIFT, "dodge": KEY_CTRL,
	"use": KEY_E, "drop": KEY_G, "view": KEY_V, "heavy": KEY_Q, "kick": KEY_F, "sweep": KEY_C, "duel": KEY_B, "refuse": KEY_N, "scores": KEY_TAB, "chat": KEY_T, "controls": KEY_H, "menu": KEY_ESCAPE,
}


func _ready() -> void:
	for a in BINDS:
		InputMap.add_action(a)
		var e := InputEventKey.new()
		e.physical_keycode = BINDS[a]
		InputMap.action_add_event(a, e)
	for m in [["attack", MOUSE_BUTTON_LEFT], ["block", MOUSE_BUTTON_RIGHT], ["heavy", MOUSE_BUTTON_MIDDLE]]:
		if not InputMap.has_action(m[0]):
			InputMap.add_action(m[0])
		var e := InputEventMouseButton.new()
		e.button_index = m[1]
		InputMap.action_add_event(m[0], e)
	var c := ConfigFile.new()
	if c.load(PATH) == OK:
		for k in KEYS:
			var v: Variant = c.get_value("s", k, get(k))
			if typeof(v) == typeof(get(k)):
				set(k, v)
	if pname == "":
		pname = "Warrior%d" % (randi() % 900 + 100)
	apply()


## Host rules as the bits Game uses.
func rules() -> int:
	return (Game.FISTS if allow_fists else 0) | (Game.WEAPONS if allow_weapons else 0) | (Game.KICKS if allow_kicks else 0)


func save() -> void:
	var c := ConfigFile.new()
	for k in KEYS:
		c.set_value("s", k, get(k))
	c.save(PATH)


func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	var cur := DisplayServer.window_get_mode()
	if fullscreen != (cur == DisplayServer.WINDOW_MODE_FULLSCREEN):
		DisplayServer.window_set_mode(want)
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
	get_viewport().scaling_3d_scale = [0.75, 1.0, 1.0][quality]

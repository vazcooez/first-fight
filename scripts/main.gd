extends Node
## Entry point. Switches between the menu and a match.
## Command line (after --):  --server  --port N  --bots N  --limit N  --map 0-3  --mode 0-2  --time SECONDS  --rules fists,weapons,kicks  --connect IP  --name X  --autoplay

var menu: Menu
var game: Game


func _ready() -> void:
	get_window().title = "Banner Clash"
	Net.joined.connect(func(): _begin({}))
	Net.failed.connect(_to_menu)
	Net.lost.connect(_to_menu)
	Net.upnp_done.connect(func(t): if game: game.hud.feed(t, -1))
	var a := _args()
	if a.has("name"): Cfg.pname = a.name
	if a.has("team"): Cfg.team = int(a.team)
	if a.has("look"): Cfg.look = int(a.look)
	if a.has("quality"): Cfg.quality = int(a.quality)
	if a.has("fps"): Cfg.first_person = true
	if OS.has_feature("editor") and (a.has("shots") or a.has("probe") or a.has("checks")): add_child(load("res://tools/%s.gd" % ("shots" if a.has("shots") else ("checks" if a.has("checks") else "probe"))).new())
	if OS.has_feature("editor") and a.has("sheet"):   # contact sheets of models and moves
		add_child(load("res://tools/%s.gd" % a.sheet).new())
		return
	var opts := {bots = int(a.get("bots", Cfg.bots)), limit = int(a.get("limit", Cfg.score_limit)), map = int(a.get("map", Cfg.map)), mode = int(a.get("mode", Cfg.mode)), rules = _rules(a.rules) if a.has("rules") else Cfg.rules(), time = float(a.get("time", 0)), name = a.get("name", "%s's battle" % Cfg.pname)}
	var port := int(a.get("port", Net.PORT))
	if a.has("server") or a.has("host"):
		if Net.host(port) != OK:
			printerr("Could not open UDP port %d" % port)
			get_tree().quit(1)
			return
		print("Banner Clash server on UDP %d" % port)
		_begin(opts)
	elif a.has("solo"):
		Net.host(port, true)
		_begin(opts)
	elif a.has("connect"):
		Net.join(a.connect, port)
	else:
		_to_menu("")


func _args() -> Dictionary:
	var o := {}
	var l := OS.get_cmdline_user_args()
	for i in l.size():
		if l[i].begins_with("--"):
			o[l[i].substr(2)] = l[i + 1] if i + 1 < l.size() and not l[i + 1].begins_with("--") else ""
	return o


static func _rules(s: String) -> int:
	var o := 0
	for w in s.split(","): o |= {"fists": Game.FISTS, "weapons": Game.WEAPONS, "kicks": Game.KICKS}.get(w.strip_edges(), 0)
	return o


func _to_menu(why: String) -> void:
	if Net.headless or DisplayServer.get_name() == "headless":
		if why != "": print(why)
		get_tree().quit()
		return
	if game:
		game.name = "OldGame"
		game.queue_free()
		game = null
	if not menu:
		menu = Menu.new()
		menu.start.connect(_start)
		add_child(menu)
	menu.message(why)


func _start(mode: String, o: Dictionary) -> void:
	match mode:
		"solo":
			Net.host(0, true)
			_begin(o)
		"host":
			if Net.host() != OK:
				menu.message("Port %d is already in use. Is another game being hosted on this PC?" % Net.PORT)
				return
			_begin(o)
			if o.get("upnp", false): Net.open_upnp(Net.PORT)
		"join":
			menu.message("Connecting to %s..." % o.ip)
			if Net.join(o.ip, o.port) != OK:
				menu.message("That address is not valid.")


func _begin(o: Dictionary) -> void:
	if menu:
		menu.queue_free()
		menu = null
	game = Game.new()
	game.options = o
	game.name = "Game"
	add_child(game)

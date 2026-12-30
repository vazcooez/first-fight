extends Node
## Connection handling: hosting, joining and LAN discovery.

signal joined
signal failed(why: String)
signal lost(why: String)
signal upnp_done(text: String)

const PORT := 24642
const DISCOVERY := 24643
const MAX_PLAYERS := 40       # people and bots together
const MAGIC := "BANNERCLASH1"

var headless := false        # no local player and no visuals
var _beacon: PacketPeerUDP
var _listen: PacketPeerUDP
var _beat := 0.0
var _thread: Thread
var _upnp_port := 0
var servers := {}             # ip:port -> info
var info := {name = "", players = 0, port = PORT, map = ""}


func _ready() -> void:
	headless = "--server" in OS.get_cmdline_user_args()
	multiplayer.connected_to_server.connect(func(): _patience(1); joined.emit())
	multiplayer.peer_connected.connect(_patience)
	multiplayer.connection_failed.connect(func(): close(); failed.emit("Could not reach that server."))
	multiplayer.server_disconnected.connect(func(): close(); lost.emit("The host closed the game."))


## A PC that stalls while loading the battlefield should not be dropped: wait 20 to 40 seconds.
func _patience(id: int) -> void:
	if not multiplayer.is_server() and id != 1: return   # clients only talk to the host
	var p := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if p and p.get_peer(id): p.get_peer(id).set_timeout(64, 20000, 40000)


func host(port := PORT, solo := false) -> Error:
	var p := ENetMultiplayerPeer.new()
	if solo:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		return OK
	var e := p.create_server(port, MAX_PLAYERS + 4)   # spare places so late comers can be told the game is full
	if e != OK:
		return e
	multiplayer.multiplayer_peer = p
	info.port = port
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	return OK


func join(ip: String, port := PORT) -> Error:
	var p := ENetMultiplayerPeer.new()
	var e := p.create_client(ip, port)
	if e == OK:
		multiplayer.multiplayer_peer = p
		get_tree().create_timer(8.0).timeout.connect(func():
			if multiplayer.multiplayer_peer == p and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING:
				close()
				failed.emit("No answer from %s. Check the address, and that the host allowed the game through its firewall." % ip))
	return e


func close() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_beacon = null


func listen(on: bool) -> void:
	servers.clear()
	if _listen:
		_listen.close()
		_listen = null
	if on:
		_listen = PacketPeerUDP.new()
		if _listen.bind(DISCOVERY) != OK:
			_listen = null


func _process(delta: float) -> void:
	_beat -= delta
	if _beacon and _beat <= 0.0:
		_beat = 1.0
		var msg := JSON.stringify({m = MAGIC, name = info.name, players = info.players, port = info.port, map = info.map}).to_utf8_buffer()
		for ip in ["255.255.255.255", "127.0.0.1"]:
			_beacon.set_dest_address(ip, DISCOVERY)
			_beacon.put_packet(msg)
	if _listen:
		while _listen.get_available_packet_count() > 0:
			var pkt := _listen.get_packet()
			var ip := _listen.get_packet_ip()
			if pkt.size() > 512:
				continue
			var d: Variant = JSON.parse_string(pkt.get_string_from_utf8())
			if d is Dictionary and d.get("m") == MAGIC:
				servers["%s:%d" % [ip, int(d.get("port", PORT))]] = {ip = ip, port = int(d.get("port", PORT)),
					name = str(d.get("name", "?")).left(24), map = str(d.get("map", "")).left(48), players = int(d.get("players", 0)), seen = Time.get_ticks_msec()}
	for k in servers.keys():
		if Time.get_ticks_msec() - servers[k].seen > 3500:
			servers.erase(k)


func lan_ips() -> Array:
	var o := []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			o.append(a)
	return o


## Asks the router to forward the port so friends can join over the internet.
func open_upnp(port: int) -> void:
	if _thread:
		return
	_thread = Thread.new()
	_thread.start(func():
		var u := UPNP.new()
		var text := "Router did not allow automatic port forwarding. Forward UDP %d by hand for internet play." % port
		if u.discover() == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() and u.get_gateway().is_valid_gateway():
			if u.add_port_mapping(port, port, "Banner Clash", "UDP") == UPNP.UPNP_RESULT_SUCCESS:
				_upnp_port = port
				text = "Internet play ready. Friends join %s" % u.query_external_address()
		upnp_done.emit.call_deferred(text))


func _exit_tree() -> void:
	if _thread:
		_thread.wait_to_finish()
	if _upnp_port:
		var u := UPNP.new()
		if u.discover() == UPNP.UPNP_RESULT_SUCCESS:
			u.delete_port_mapping(_upnp_port, "UDP")

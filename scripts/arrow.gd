class_name Arrow
extends Node3D
## An arrow in flight. Every machine flies its own copy; only the server decides whom it hits.

const GRAVITY := 8.0
const LENGTH := 0.8
const LIFE := 14.0        # seconds an arrow stays where it struck

var game: Node
var aid := 0
var by := 0
var vel := Vector3.ZERO
var power := 1.0
var seen := {}            # server: fighters it has already flown past while they dodged
var _age := 0.0
var _stuck := false


func launch(g: Node, id: int, shooter: int, at: Vector3, v: Vector3, p: float) -> void:
	game = g
	aid = id
	by = shooter
	vel = v
	power = p
	if not Net.headless: add_child(Items.model("arrow"))
	position = at
	_point(v)


## The model lies along +Y; the node's origin is the head of the arrow.
func _point(v: Vector3) -> void:
	basis = Basis(Quaternion(Vector3.UP, v.normalized()))
	if get_child_count(): get_child(0).position.y = -LENGTH


func _physics_process(delta: float) -> void:
	_age += delta
	if _stuck:
		if _age > LIFE: queue_free()
		return
	vel.y -= GRAVITY * delta
	var from := position
	var to := from + vel * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var wall := get_world_3d().direct_space_state.intersect_ray(q)
	if wall: to = wall.position
	if game.multiplayer.is_server() and game.sv_arrow(self, from, to): return
	position = to
	_point(vel)
	var w: World = game.world
	if absf(to.x) > w.hx + 1.0 or absf(to.z) > w.hz + 1.0 or to.y < -20.0 or _age > 6.0:
		game.drop_arrow(aid)
		queue_free()
	elif wall:
		game.drop_arrow(aid)
		Sfx.at("arrow_hit", to, -4)
		stick()


func stick() -> void:
	_stuck = true
	_age = randf() * 2.0
	position += vel.normalized() * 0.12

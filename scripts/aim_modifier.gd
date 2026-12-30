class_name AimModifier
extends SkeletonModifier3D
## Runs after animation: points the legs where the fighter walks and the chest where it looks.
## Every bone rests unrotated, so a turn in model space needs only the parent's pose.

var yaw := 0.0      # chest, relative to the body
var pitch := 0.0
var lean := 0.25    # share of the pitch each of the three spine joints takes
var legs := 0.0     # hips, relative to the body
var first_person := false   # hides the head and lifts the hands into view
var lift := Vector2(0.4, 0.4)   # left and right hand
var head_at := Vector3(0, 1.62, 0)
var _pelvis := -1
var _head := -1
var _arms := []
var _spine := []


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if _pelvis < 0:
		_pelvis = sk.find_bone("pelvis")
		_spine = [sk.find_bone("spine_01"), sk.find_bone("spine_02"), sk.find_bone("spine_03")]
		_head = sk.find_bone("head")
		_arms = [sk.find_bone("upperarm_l"), sk.find_bone("upperarm_r")]
	if legs != 0.0:
		_turn(sk, _pelvis, Quaternion(Vector3.UP, legs))
	var y := (yaw - legs) / 3.0
	var q := Quaternion(Vector3.UP, y)
	for i in 3 if y != 0.0 or pitch != 0.0 else 0:
		# lean about the axis the chest will face, not the hips
		var a := Quaternion(Vector3.UP, legs + y * (i + 1)) * Vector3.RIGHT
		_turn(sk, _spine[i], Quaternion(a, -pitch * lean) * q)

	head_at = sk.get_bone_global_pose(_head).origin
	if first_person:
		var side := Quaternion(Vector3.UP, yaw) * Vector3.RIGHT
		for i in 2: _turn(sk, _arms[i], Quaternion(side, -lift[i]))
		sk.set_bone_pose_scale(_head, Vector3.ONE * 0.01)


func _turn(sk: Skeleton3D, b: int, q: Quaternion) -> void:
	var p := sk.get_bone_global_pose(sk.get_bone_parent(b)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(b, p.inverse() * q * p * sk.get_bone_pose_rotation(b))

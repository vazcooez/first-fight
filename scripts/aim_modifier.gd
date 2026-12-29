class_name AimModifier
extends SkeletonModifier3D
## Twists the spine after animation so fighters lean and turn toward their aim.

var yaw := 0.0
var pitch := 0.0
var ride := 0.0
var spine := -1


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if spine < 0:
		spine = sk.find_bone("spine")
	var p := sk.get_bone_pose_rotation(spine)
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(spine)).basis.get_rotation_quaternion()
	var twist := Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, -pitch * 0.6)
	sk.set_bone_pose_rotation(spine, parent.inverse() * twist * parent * p)
	if ride > 0.0:
		for s in [["upperleg.l", 1.0], ["upperleg.r", -1.0]]:
			var b := sk.find_bone(s[0])
			var par := sk.get_bone_global_pose(sk.get_bone_parent(b)).basis.get_rotation_quaternion()
			var q := Quaternion(Vector3.UP, 0.65 * s[1]) * Quaternion(Vector3.RIGHT, 0.75)
			sk.set_bone_pose_rotation(b, par.inverse() * q * par * sk.get_bone_pose_rotation(b))

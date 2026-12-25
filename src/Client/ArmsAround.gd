class_name ArmsAround
extends SkeletonModifier3D
## Pone los brazos rodeando algo a la altura del pecho, encima de cualquier animacion: las piernas siguen a lo suyo.

# Hacia donde apunta cada hueso, visto por el personaje: +Y arriba, +Z al frente, +X su izquierda.
const POSE := {
	"upperarm.l": Vector3(0.45, -0.75, 0.6), "lowerarm.l": Vector3(-0.6, 0.12, 0.8),
	"upperarm.r": Vector3(-0.45, -0.75, 0.6), "lowerarm.r": Vector3(0.6, -0.02, 0.8),
}


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	for bone: String in POSE: # en orden: el antebrazo parte de donde ha quedado el brazo
		var i := sk.find_bone(bone)
		var pose := sk.get_bone_global_pose(i)
		var turn := Quaternion(pose.basis.y.normalized(), (POSE[bone] as Vector3).normalized())
		pose.basis = Basis(turn) * pose.basis
		sk.set_bone_global_pose(i, pose)

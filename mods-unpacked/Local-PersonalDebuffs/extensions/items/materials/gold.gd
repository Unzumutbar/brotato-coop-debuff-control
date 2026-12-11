extends "res://items/materials/gold.gd"

# Personal Debuffs: a material remembers what kind of drop it came from (enemy, tree, poacher zone).

const PD_MOD_PATH: = "/root/ModLoader/Local-PersonalDebuffs"

var pd_tag = null


func _pd_core():
	var tree = Engine.get_main_loop()
	if tree == null or not tree is SceneTree:
		return null
	return tree.root.get_node_or_null(PD_MOD_PATH)


func drop(pos: Vector2, p_rotation: float, p_push_back_destiation: Vector2) -> void:
	.drop(pos, p_rotation, p_push_back_destiation)
	var core = _pd_core()
	pd_tag = core.get_tag_for(pos) if core != null else null

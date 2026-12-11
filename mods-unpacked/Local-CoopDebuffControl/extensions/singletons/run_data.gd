extends "res://singletons/run_data.gd"

# Co-op Debuff Control: shared material effects for the drop value, personal value when materials are handed out.

const PD_MOD_PATH: = "/root/ModLoader/Local-CoopDebuffControl"

var _pd_core_node = null


func _pd_core():
	if _pd_core_node == null or not is_instance_valid(_pd_core_node):
		_pd_core_node = get_node_or_null(PD_MOD_PATH)
	return _pd_core_node


# While Main.get_gold_value() runs, the material effects only count with their shared part.
# With "-x% number of enemies" switched off, enemy spawns ignore the negative values.
func sum_all_player_effects(key: int) -> int:
	var core = _pd_core()
	if core != null:
		if core._in_gold_value and core.is_material_key(key):
			return core.shared_material_sum(key)
		if key == Keys.number_of_enemies_hash and core.enemy_count_changed():
			return core.shared_enemy_count_sum()
	return .sum_all_player_effects(key)


# While a picked up material is handed out, each player gets it with their personal debuff/buff applied.
func add_gold(value: int, player_index: int) -> void:
	var core = _pd_core()
	if core != null and core._pickup_active:
		value = core.scale_pickup_gold(value, player_index)
	.add_gold(value, player_index)

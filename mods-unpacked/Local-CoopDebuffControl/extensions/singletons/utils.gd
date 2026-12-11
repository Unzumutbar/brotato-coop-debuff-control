extends "res://singletons/utils.gd"

# Co-op Debuff Control: "+x% enemy health" leaves the enemy health factor (EntityService.get_final_enemy_health).

const PD_MOD_PATH: = "/root/ModLoader/Local-CoopDebuffControl"

var _pd_core_node = null


func _pd_core():
	if _pd_core_node == null or not is_instance_valid(_pd_core_node):
		_pd_core_node = get_node_or_null(PD_MOD_PATH)
	return _pd_core_node


func sum_all_player_stats(stat_hsh: int) -> float:
	if stat_hsh == Keys.enemy_health_hash:
		var core = _pd_core()
		if core != null and core.health_changed():
			return core.shared_enemy_health_sum()
	return .sum_all_player_stats(stat_hsh)

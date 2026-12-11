extends "res://entities/units/unit/unit.gd"

# Co-op Debuff Control: instead of "+x% enemy health" for everyone, hits from that character deal 1 / (1 + x%).
# Players have their own get_damage_value() and are not affected.

const PD_MOD_PATH: = "/root/ModLoader/Local-CoopDebuffControl"

var _pd_core_node = null


func _pd_core():
	if _pd_core_node == null or not is_instance_valid(_pd_core_node):
		var tree = Engine.get_main_loop()
		if tree == null or not tree is SceneTree:
			return null
		_pd_core_node = tree.root.get_node_or_null(PD_MOD_PATH)
	return _pd_core_node


func get_damage_value(dmg_value: int, from_player_index: int, armor_applied: = true, _dodgeable: = true, _is_crit: = false, hitbox: Hitbox = null, _p_is_burning: = false) -> GetDamageValueResult:
	var result = .get_damage_value(dmg_value, from_player_index, armor_applied, _dodgeable, _is_crit, hitbox, _p_is_burning)
	if from_player_index >= 0 and result.value > 0:
		var core = _pd_core()
		if core != null:
			var factor: float = core.damage_factor(from_player_index)
			if factor < 1.0:
				result.value = core.scale_damage(result.value, factor)
	return result

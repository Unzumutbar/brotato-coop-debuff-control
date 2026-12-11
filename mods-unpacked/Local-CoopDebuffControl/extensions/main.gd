extends "res://main.gd"

# Co-op Debuff Control: drops are made without the personal debuffs, materials remember what dropped them, and the
# hand-out to the players applies each player's own debuff.

const PD_MOD_PATH: = "/root/ModLoader/Local-CoopDebuffControl"

var _pd_core_node = null


func _pd_core():
	if _pd_core_node == null or not is_instance_valid(_pd_core_node):
		_pd_core_node = get_node_or_null(PD_MOD_PATH)
	return _pd_core_node


func get_gold_value(entity_type: int, args: Entity.DieArgs, base_value: float, unit: Unit = null) -> float:
	var core = _pd_core()
	if core == null or not core.materials_changed():
		return .get_gold_value(entity_type, args, base_value, unit)

	# Poacher zones whose debuff is personal or off do not lower the shared value.
	var saved_counts = null
	var poacher_owners: = []
	if unit != null and core.poacher_debuff_changed():
		var counts = unit.get("_poacher_zone_counts")
		if counts is Dictionary and not counts.empty():
			var split: Array = core.split_poacher_counts(counts)
			saved_counts = counts
			unit.set("_poacher_zone_counts", split[0])
			poacher_owners = split[1]

	core.begin_gold_value()
	var value: float = .get_gold_value(entity_type, args, base_value, unit)
	core.end_gold_value()

	if saved_counts != null:
		unit.set("_poacher_zone_counts", saved_counts)

	core.set_pending_tag(entity_type, poacher_owners)
	return value


func spawn_gold(value: float, pos: Vector2, spread: int) -> void:
	var core = _pd_core()
	if core != null:
		core.bind_pending_tag(pos)
	.spawn_gold(value, pos, spread)


func on_gold_picked_up(gold: Node, player_index: int) -> void:
	var core = _pd_core()
	if core == null or player_index < 0 or gold.already_picked_up or not core.materials_personal():
		.on_gold_picked_up(gold, player_index)
		return

	core.begin_pickup(gold.get("pd_tag"))
	.on_gold_picked_up(gold, player_index)
	core.end_pickup()

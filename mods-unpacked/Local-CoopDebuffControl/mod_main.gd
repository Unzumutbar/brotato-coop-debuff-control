extends Node

# Co-op Debuff Control
#
# In vanilla co-op two character debuffs hit the whole team:
#   - "-x% materials dropped" (gold_drops, enemy_gold_drops, neutral_gold_drops, poacher zone): averaged over
#     all players and applied to every drop. Materials are then handed out to the players in turn.
#   - "+x% enemy health": summed over all players (two Divers = +400% for everyone).
#
# Per debuff the menu offers:
#   PD_MODE_PERSONAL  only the character with the debuff pays for it (default)
#                       materials: drops are made without the debuff; when a material is handed to that
#                       character, it only counts with the debuff (fractions are carried over, nothing is lost).
#                       Harvesting is not affected.
#                       enemy health: enemies have normal health; that character deals correspondingly less
#                       damage (+175% health -> 1/2.75 of the damage), so for them it is just as tough as before.
#   PD_MODE_VANILLA   unchanged game behaviour
#   PD_MODE_OFF       the debuff is ignored completely
# "+x% materials dropped" buffs stay shared like in vanilla, or can be made personal.
# "-x% number of enemies" (Jack, Old) stays like in vanilla, or can be switched off.
#
# Everything only applies with 2+ players; solo always plays exactly like vanilla.
# Enemy damage, number of enemies and every other effect stay untouched.

const MOD_ID: = "Local-CoopDebuffControl"
const MOD_DIR: = "res://mods-unpacked/Local-CoopDebuffControl/"
const MOD_OPTIONS_PATH: = "/root/ModLoader/Oudstand-ModOptions/ModOptions"

const MODE_PERSONAL: = "PD_MODE_PERSONAL"
const MODE_VANILLA: = "PD_MODE_VANILLA"
const MODE_OFF: = "PD_MODE_OFF"

const OPTION_CHOICES: = {
	"material_debuffs": [MODE_PERSONAL, MODE_VANILLA, MODE_OFF],
	"enemy_health_debuffs": [MODE_PERSONAL, MODE_VANILLA, MODE_OFF],
	"material_buffs": [MODE_VANILLA, MODE_PERSONAL],
	"enemy_count_debuffs": [MODE_VANILLA, MODE_OFF],
}

# Main.MIN_GOLD_CHANCE: a drop is never worth less than half its base value.
const MIN_GOLD_FACTOR: = 0.5
const MAX_PLAYERS: = 4
const DAMAGE_FACTOR_REFRESH_MSEC: = 500

# Settings. Defaults apply when ModOptions is not installed.
var material_debuffs: String = MODE_PERSONAL
var enemy_health_debuffs: String = MODE_PERSONAL
var material_buffs: String = MODE_VANILLA
var enemy_count_debuffs: String = MODE_VANILLA

var _mod_options = null

# Runtime state, used by the script extensions.
var _in_gold_value: = false
var _pending_tag = null
var _tags_by_pos: = {}
var _pickup_active: = false
var _pickup_tag = null
var _gold_carry: = [0.0, 0.0, 0.0, 0.0]
var _damage_factors: = [1.0, 1.0, 1.0, 1.0]
var _damage_factors_msec: = -100000


func _init() -> void:
	var extensions_dir: String = MOD_DIR + "extensions/"
	var extensions: = [
		"singletons/run_data.gd",
		"singletons/utils.gd",
		"singletons/text.gd",
		"main.gd",
		"items/materials/gold.gd",
		"entities/units/unit/unit.gd"
	]
	for path in extensions:
		ModLoaderMod.install_script_extension(extensions_dir + path)
	_load_translations()
	ModLoaderLog.info("Init", MOD_ID)


func _ready() -> void:
	call_deferred("_register_mod_options")
	call_deferred("_check_extensions")


# ---------------------------------------------------------------------------------------------------------
# Common
# ---------------------------------------------------------------------------------------------------------

func is_coop() -> bool:
	return RunData.get_player_count() > 1


func _player_effect(key: int, player_index: int) -> int:
	return RunData.get_player_effects(player_index).get(key, 0)


# ---------------------------------------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------------------------------------

func _material_debuffs_personal() -> bool:
	return material_debuffs == MODE_PERSONAL and is_coop()


func _material_debuffs_off() -> bool:
	return material_debuffs == MODE_OFF and is_coop()


func _material_buffs_personal() -> bool:
	return material_buffs == MODE_PERSONAL and is_coop()


# Something differs from vanilla for the drop value.
func materials_changed() -> bool:
	return _material_debuffs_off() or _material_debuffs_personal() or _material_buffs_personal()


# Materials handed to a player can be worth more or less than for the others.
func materials_personal() -> bool:
	return _material_debuffs_personal() or _material_buffs_personal()


# The poacher zone debuff leaves the shared drop value.
func poacher_debuff_changed() -> bool:
	return _material_debuffs_off() or _material_debuffs_personal()


func is_material_key(key: int) -> bool:
	return key == Keys.gold_drops_hash or key == Keys.enemy_gold_drops_hash or key == Keys.neutral_gold_drops_hash


# Same keys get_gold_value() adds up for each kind of drop.
func _material_keys_for(entity_type: int) -> Array:
	if entity_type == EntityType.ENEMY:
		return [Keys.gold_drops_hash, Keys.enemy_gold_drops_hash]
	if entity_type == EntityType.NEUTRAL:
		return [Keys.gold_drops_hash, Keys.neutral_gold_drops_hash]
	return [Keys.gold_drops_hash]


# Splits one player's effect value into [shared part, personal part]. A negative net value is the debuff.
func _split_material(value: int) -> Array:
	if value < 0:
		if _material_debuffs_off():
			return [0, 0]
		if _material_debuffs_personal():
			return [0, value]
	elif value > 0 and _material_buffs_personal():
		return [0, value]
	return [value, 0]


# Replaces RunData.sum_all_player_effects() for the material keys while get_gold_value() runs.
func shared_material_sum(key: int) -> int:
	var sum: = 0
	for player_index in RunData.get_player_count():
		sum += _split_material(_player_effect(key, player_index))[0]
	return sum


func begin_gold_value() -> void:
	_in_gold_value = true


func end_gold_value() -> void:
	_in_gold_value = false


# Poacher zones of the dying enemy: [counts that stay in the shared value, owners whose debuff became personal].
func split_poacher_counts(counts: Dictionary) -> Array:
	var kept: = {}
	var personal: = []
	for zone_owner in counts:
		var modifier: = 0
		if zone_owner >= 0 and zone_owner < RunData.get_player_count():
			modifier = _player_effect(Keys.poacher_zone_materials_hash, zone_owner)
		if counts[zone_owner] > 0 and modifier < 0:
			if _material_debuffs_personal():
				personal.append(zone_owner)
			continue
		kept[zone_owner] = counts[zone_owner]
	return [kept, personal]


# get_gold_value() remembers what kind of drop it was; spawn_gold() binds it to the drop position and every
# material dropped there picks it up (spawn_gold can resume a frame later, so the position is the link).
func set_pending_tag(entity_type: int, poacher_owners: Array) -> void:
	_pending_tag = {"type": entity_type, "poacher": poacher_owners}


func bind_pending_tag(pos: Vector2) -> void:
	if _pending_tag == null:
		return
	if _tags_by_pos.size() > 256:
		_tags_by_pos.clear()
	_tags_by_pos[pos] = _pending_tag
	_pending_tag = null


func get_tag_for(pos: Vector2):
	return _tags_by_pos.get(pos)


func begin_pickup(tag) -> void:
	_pickup_tag = tag
	_pickup_active = true


func end_pickup() -> void:
	_pickup_active = false
	_pickup_tag = null


# Called from RunData.add_gold() while a picked up material is handed out.
func scale_pickup_gold(value: int, player_index: int) -> int:
	if value <= 0 or player_index < 0 or player_index >= MAX_PLAYERS:
		return value
	var multiplier: = personal_material_multiplier(player_index, _pickup_tag)
	if multiplier == 1.0:
		return value
	var total: float = _gold_carry[player_index] + value * multiplier
	var whole: = int(floor(total + 0.0001))
	_gold_carry[player_index] = max(0.0, total - whole)
	return whole


# How much a material is worth for this player compared to the shared drop value: the drop as it would be with
# the shared effects plus this player's personal ones, divided by the drop with the shared effects only.
func personal_material_multiplier(player_index: int, tag) -> float:
	var entity_type: int = EntityType.ENEMY
	var poacher_owners: = []
	if tag is Dictionary:
		entity_type = tag.type
		poacher_owners = tag.poacher

	var nb_players: int = RunData.get_player_count()
	var shared: = 0
	var personal: = 0
	for key in _material_keys_for(entity_type):
		shared += shared_material_sum(key) / nb_players
		personal += _split_material(_player_effect(key, player_index))[1]

	var multiplier: = 1.0
	if personal != 0:
		var coop_factor: float = 1.0 + CoopService.get_coop_materials_factor()
		var with_personal: float = max(coop_factor * (1.0 + (shared + personal) / 100.0), MIN_GOLD_FACTOR)
		var without_personal: float = max(coop_factor * (1.0 + shared / 100.0), MIN_GOLD_FACTOR)
		multiplier = with_personal / without_personal

	if poacher_owners.has(player_index):
		var modifier: float = _player_effect(Keys.poacher_zone_materials_hash, player_index)
		multiplier *= max(0.0, 1.0 + modifier / 100.0)

	return multiplier


# ---------------------------------------------------------------------------------------------------------
# Enemy health
# ---------------------------------------------------------------------------------------------------------

func _health_debuffs_personal() -> bool:
	return enemy_health_debuffs == MODE_PERSONAL and is_coop()


func health_changed() -> bool:
	return (enemy_health_debuffs == MODE_OFF and is_coop()) or _health_debuffs_personal()


# Replaces Utils.sum_all_player_stats(enemy_health) for the enemy health factor: positive values (the debuff)
# are left out, negative ones (less enemy health) stay shared.
func shared_enemy_health_sum() -> float:
	var sum: = 0.0
	for player_index in RunData.get_player_count():
		var value: float = Utils.get_stat(Keys.enemy_health_hash, player_index)
		if value > 0:
			continue
		sum += value
	return sum


# Damage factor for hits from this player: 1 / (1 + own enemy health debuff).
func damage_factor(player_index: int) -> float:
	if player_index < 0 or player_index >= MAX_PLAYERS or not _health_debuffs_personal():
		return 1.0

	var now: = OS.get_ticks_msec()
	if now - _damage_factors_msec > DAMAGE_FACTOR_REFRESH_MSEC or now < _damage_factors_msec:
		_damage_factors_msec = now
		var nb_players: int = RunData.get_player_count()
		for i in MAX_PLAYERS:
			var factor: = 1.0
			if i < nb_players:
				var value: float = Utils.get_stat(Keys.enemy_health_hash, i)
				if value > 0:
					factor = 1.0 / (1.0 + value / 100.0)
			_damage_factors[i] = factor

	return _damage_factors[player_index]


# Rounds randomly so that small hits keep their average damage (0.36 damage = 1 damage in 36% of hits).
static func scale_damage(value: int, factor: float) -> int:
	var scaled: = value * factor
	var whole: = int(scaled)
	if randf() < scaled - whole:
		whole += 1
	return whole


# ---------------------------------------------------------------------------------------------------------
# Number of enemies
# ---------------------------------------------------------------------------------------------------------

func enemy_count_changed() -> bool:
	return enemy_count_debuffs == MODE_OFF and is_coop()


# Replaces RunData.sum_all_player_effects(number_of_enemies): a player's negative net value (the debuff) is left
# out, more enemies (Loud, Explorer, items) still count.
func shared_enemy_count_sum() -> int:
	var sum: = 0
	for player_index in RunData.get_player_count():
		var value: = _player_effect(Keys.number_of_enemies_hash, player_index)
		if value > 0:
			sum += value
	return sum


# ---------------------------------------------------------------------------------------------------------
# Effect descriptions
# ---------------------------------------------------------------------------------------------------------

const DISPLAY_NORMAL: = 0
const DISPLAY_PERSONAL: = 1
const DISPLAY_STRUCK: = 2

# Text keys (Effect.get_text: text_key, or the effect key when it has none) of the handled effects.
const TEXT_KEY_MATERIALS: = 0
const TEXT_KEY_POACHER: = 1
const TEXT_KEY_ENEMY_HEALTH: = 2
const TEXT_KEY_ENEMY_COUNT: = 3
const HANDLED_TEXT_KEYS: = {
	"EFFECT_GOLD_DROPS": TEXT_KEY_MATERIALS,
	"EFFECT_ENEMY_GOLD_DROPS": TEXT_KEY_MATERIALS,
	"EFFECT_NEUTRAL_GOLD_DROPS": TEXT_KEY_MATERIALS,
	"GOLD_DROPS": TEXT_KEY_MATERIALS,
	"ENEMY_GOLD_DROPS": TEXT_KEY_MATERIALS,
	"NEUTRAL_GOLD_DROPS": TEXT_KEY_MATERIALS,
	"EFFECT_POACHER_ZONE_MATERIALS": TEXT_KEY_POACHER,
	"POACHER_ZONE_MATERIALS": TEXT_KEY_POACHER,
	"ENEMY_HEALTH": TEXT_KEY_ENEMY_HEALTH,
	"EFFECT_ENEMY_HEALTH": TEXT_KEY_ENEMY_HEALTH,
	"NUMBER_OF_ENEMIES": TEXT_KEY_ENEMY_COUNT,
	"EFFECT_NUMBER_OF_ENEMIES": TEXT_KEY_ENEMY_COUNT,
}


# How Text.text() shows an effect line, judged by the sign of the effect's own value. "Disabled" is shown
# like the settings themselves only in co-op; solo plays vanilla and shows the vanilla text.
func get_effect_display(text_key: String, value_text: String) -> int:
	var category = HANDLED_TEXT_KEYS.get(text_key)
	if category == null:
		category = HANDLED_TEXT_KEYS.get(text_key.to_upper())
		if category == null:
			return DISPLAY_NORMAL

	var value: = float(value_text)
	if category == TEXT_KEY_MATERIALS and value != 0.0:
		return _display_for_mode(material_debuffs if value < 0.0 else material_buffs)
	if category == TEXT_KEY_POACHER and value < 0.0:
		return _display_for_mode(material_debuffs)
	if category == TEXT_KEY_ENEMY_HEALTH and value > 0.0:
		return _display_for_mode(enemy_health_debuffs)
	if category == TEXT_KEY_ENEMY_COUNT and value < 0.0:
		return _display_for_mode(enemy_count_debuffs)
	return DISPLAY_NORMAL


func _display_for_mode(mode: String) -> int:
	if not is_coop_display():
		return DISPLAY_NORMAL
	if mode == MODE_OFF:
		return DISPLAY_STRUCK
	if mode == MODE_PERSONAL:
		return DISPLAY_PERSONAL
	return DISPLAY_NORMAL


# Co-op for the descriptions: the co-op switch of the character selection (RunData.is_coop_run, also set during
# a co-op run), or more than one player.
func is_coop_display() -> bool:
	return bool(RunData.get("is_coop_run")) or is_coop()


# ---------------------------------------------------------------------------------------------------------
# Settings (Oudstand-ModOptions)
# ---------------------------------------------------------------------------------------------------------

func _register_mod_options() -> void:
	_mod_options = get_node_or_null(MOD_OPTIONS_PATH)
	if _mod_options == null:
		ModLoaderLog.info("ModOptions not installed, using defaults: %s" % _describe(), MOD_ID)
		return

	if not _mod_options.get_registered_mods().has(MOD_ID):
		_mod_options.register_mod_options(MOD_ID, {
			"tab_title": "PD_TAB",
			"options": [
				{
					"type": "dropdown",
					"id": "material_debuffs",
					"label": "PD_MATERIAL_DEBUFFS",
					"default": MODE_PERSONAL,
					"choices": OPTION_CHOICES["material_debuffs"]
				},
				{
					"type": "dropdown",
					"id": "enemy_health_debuffs",
					"label": "PD_ENEMY_HEALTH_DEBUFFS",
					"default": MODE_PERSONAL,
					"choices": OPTION_CHOICES["enemy_health_debuffs"]
				},
				{
					"type": "dropdown",
					"id": "material_buffs",
					"label": "PD_MATERIAL_BUFFS",
					"default": MODE_VANILLA,
					"choices": OPTION_CHOICES["material_buffs"]
				},
				{
					"type": "dropdown",
					"id": "enemy_count_debuffs",
					"label": "PD_ENEMY_COUNT_DEBUFFS",
					"default": MODE_VANILLA,
					"choices": OPTION_CHOICES["enemy_count_debuffs"]
				}
			],
			"info_text": "PD_INFO"
		})

	for option_id in OPTION_CHOICES:
		_apply_option(option_id, _mod_options.get_value(MOD_ID, option_id))

	if not _mod_options.is_connected("config_changed", self, "_on_config_changed"):
		_mod_options.connect("config_changed", self, "_on_config_changed")

	ModLoaderLog.info("Settings: %s" % _describe(), MOD_ID)


func _on_config_changed(mod_id: String, option_id: String, new_value) -> void:
	if mod_id != MOD_ID or not OPTION_CHOICES.has(option_id):
		return
	_apply_option(option_id, new_value)
	ModLoaderLog.info("Settings: %s" % _describe(), MOD_ID)


func _apply_option(option_id: String, value) -> void:
	if value == null or not OPTION_CHOICES[option_id].has(str(value)):
		return
	set(option_id, str(value))
	if option_id == "enemy_health_debuffs":
		# Enemy health is cached per wave; let new enemies use the new setting right away.
		_damage_factors_msec = -100000
		EntityService.reset_cache()


func _describe() -> String:
	return "materials -x%%=%s, enemy health +x%%=%s, materials +x%%=%s, number of enemies -x%%=%s" % [
		material_debuffs.trim_prefix("PD_MODE_"),
		enemy_health_debuffs.trim_prefix("PD_MODE_"),
		material_buffs.trim_prefix("PD_MODE_"),
		enemy_count_debuffs.trim_prefix("PD_MODE_")
	]


# Logs whether every hook is live, so a game update that breaks one shows up in modloader.log.
func _check_extensions() -> void:
	var checks: = {
		"RunData": RunData.has_method("_pd_core"),
		"Utils": Utils.has_method("_pd_core"),
		"Text": Text.has_method("_pd_core"),
		"Main": _script_has_method("res://main.gd", "_pd_core"),
		"Gold": _script_has_method("res://items/materials/gold.gd", "_pd_core"),
		"Unit": _script_has_method("res://entities/units/unit/unit.gd", "_pd_core")
	}

	var missing: = []
	for key in checks:
		if not checks[key]:
			missing.append(key)

	if missing.empty():
		ModLoaderLog.success("All hooks active", MOD_ID)
	else:
		ModLoaderLog.warning("Hooks NOT active for: %s (a game update may have changed things)" % PoolStringArray(missing).join(", "), MOD_ID)


static func _script_has_method(path: String, method: String) -> bool:
	var script = load(path)
	if script == null:
		return false
	for entry in script.get_script_method_list():
		if entry.name == method:
			return true
	return false


# ---------------------------------------------------------------------------------------------------------
# Translations
# ---------------------------------------------------------------------------------------------------------

# translations/coop_debuff_control.csv: first column is the key, the header row names the locales.
# The file is read in one go: looping on File.eof_reached() can hang when a read from the mod zip fails.
func _load_translations() -> void:
	var file: = File.new()
	if file.open(MOD_DIR + "translations/coop_debuff_control.csv", File.READ) != OK:
		ModLoaderLog.error("Translations not found", MOD_ID)
		return
	var text: = file.get_as_text()
	file.close()

	var rows: = _parse_csv(text)
	if rows.size() < 2:
		ModLoaderLog.error("Translations could not be read", MOD_ID)
		return

	var header: Array = rows[0]
	var translations: = []
	for column in range(1, header.size()):
		var translation: = Translation.new()
		translation.locale = header[column].strip_edges()
		translations.append(translation)

	for row_index in range(1, rows.size()):
		var row: Array = rows[row_index]
		if row.size() < 2 or row[0].strip_edges() == "":
			continue
		for column in range(1, min(row.size(), header.size())):
			if row[column] != "":
				translations[column - 1].add_message(row[0].strip_edges(), row[column])

	var locales: = []
	for translation in translations:
		TranslationServer.add_translation(translation)
		locales.append("%s (%d)" % [translation.locale, translation.get_message_count()])
	ModLoaderLog.info("Translations: %s" % PoolStringArray(locales).join(", "), MOD_ID)


# Minimal CSV: commas separate fields, double quotes wrap fields that contain commas, quotes or line breaks,
# "" inside quotes is a quote.
static func _parse_csv(text: String) -> Array:
	var rows: = []
	var row: = []
	var field: = ""
	var in_quotes: = false
	var i: = 0
	var length: = text.length()

	while i < length:
		var c: = text[i]
		if in_quotes:
			if c == "\"":
				if i + 1 < length and text[i + 1] == "\"":
					field += "\""
					i += 1
				else:
					in_quotes = false
			else:
				field += c
		elif c == "\"":
			in_quotes = true
		elif c == ",":
			row.append(field)
			field = ""
		elif c == "\n" or c == "\r":
			if c == "\r" and i + 1 < length and text[i + 1] == "\n":
				i += 1
			row.append(field)
			rows.append(row)
			row = []
			field = ""
		else:
			field += c
		i += 1

	if field != "" or not row.empty():
		row.append(field)
		rows.append(row)

	return rows

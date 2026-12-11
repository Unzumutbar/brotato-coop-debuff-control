extends "res://singletons/text.gd"

# Co-op Debuff Control: effect descriptions (character selection, items, ...) show the setting of each handled
# effect: greyed out, struck through and marked "(disabled)" when it is switched off, with a note when only
# that character pays for it. Godot's strikethrough line is only 1 px, so the grey colour and the note are
# what makes a disabled line stand out.

const PD_MOD_PATH: = "/root/ModLoader/Local-CoopDebuffControl"
const PD_DISABLED_COLOR: = "7d7d7d"
const PD_NOTE_COLOR: = "9a9a9a"

var _pd_core_node = null
var _pd_color_tags: RegEx = null


func _pd_core():
	if _pd_core_node == null or not is_instance_valid(_pd_core_node):
		_pd_core_node = get_node_or_null(PD_MOD_PATH)
	return _pd_core_node


func text(key: String, args: Array = [], arg_signs: Array = []) -> String:
	var result: String = .text(key, args, arg_signs)
	if result == "" or args.empty():
		return result

	var core = _pd_core()
	if core == null:
		return result

	var display: int = core.get_effect_display(key, str(args[0]))
	if display == core.DISPLAY_STRUCK:
		return "[color=#%s][s]%s[/s][/color] [color=#%s]%s[/color]" % [
			PD_DISABLED_COLOR, _pd_strip_colors(result), PD_NOTE_COLOR, tr("PD_HINT_OFF")
		]
	if display == core.DISPLAY_PERSONAL:
		return "%s [color=#%s]%s[/color]" % [result, PD_NOTE_COLOR, tr("PD_HINT_PERSONAL")]
	return result


# The value colours (green/red) would override the grey, so they are removed from a disabled line.
func _pd_strip_colors(bbcode: String) -> String:
	if _pd_color_tags == null:
		_pd_color_tags = RegEx.new()
		_pd_color_tags.compile("\\[/?color[^\\]]*\\]")
	return _pd_color_tags.sub(bbcode, "", true)

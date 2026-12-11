extends SceneTree

# Uploads the mod to the Steam Workshop through the Steam client you're logged in to.
# Run with Brotato's GodotWorkshopUtility.exe (it has the Steam module built in), from the game folder:
#   GodotWorkshopUtility.exe --no-window -s <repo>/workshop/upload.gd
# First run creates the item and writes workshop/item_id.txt; later runs update that item.
# Expects workshop/content/Local-CoopDebuffControl.zip (python build.py workshop/content/Local-CoopDebuffControl.zip).

const APP_ID: = 1942280
const TITLE: = "Co-op Debuff Control"
const TAGS: = ["Characters", "New Mechanics"]
const VISIBILITY_PUBLIC: = 0
const TIMEOUT_SECONDS: = 600.0

var dir: String
var steam
var log_file: = File.new()
var elapsed: = 0.0
var update_handle: = -1
var done: = false


func _initialize() -> void:
	dir = (get_script() as Script).resource_path.get_base_dir()
	log_file.open(dir.plus_file("upload.log"), File.WRITE)

	if not Engine.has_singleton("Steam"):
		_finish("No Steam module; run this with GodotWorkshopUtility.exe")
		return
	steam = Engine.get_singleton("Steam")

	var init: Dictionary = steam.steamInitEx(APP_ID, true)
	if init.status != 0 or not steam.loggedOn():
		_finish("Steam init failed: %s" % str(init))
		return

	steam.connect("item_created", self, "_on_item_created")
	steam.connect("item_updated", self, "_on_item_updated")

	var item_id: = _read_item_id()
	if item_id > 0:
		_log("Updating item %d" % item_id)
		_update(item_id)
	else:
		_log("Creating a new Workshop item")
		steam.createItem(APP_ID, 0)


func _idle(delta: float) -> bool:
	if steam != null:
		steam.run_callbacks()
	elapsed += delta
	if not done and elapsed > TIMEOUT_SECONDS:
		_finish("Timed out")
	return false


func _on_item_created(result: int, file_id: int, needs_agreement: bool) -> void:
	if result != 1:
		_finish("createItem failed, result %d" % result)
		return
	_log("Created item %d%s" % [file_id, " (accept the Workshop agreement to make it visible)" if needs_agreement else ""])
	var f: = File.new()
	f.open(dir.plus_file("item_id.txt"), File.WRITE)
	f.store_line(str(file_id))
	f.close()
	_update(file_id)


func _update(file_id: int) -> void:
	var content: String = ProjectSettings.globalize_path(dir.plus_file("content"))
	var preview: String = ProjectSettings.globalize_path(dir.get_base_dir().plus_file("art/preview.png"))
	var description: = File.new()
	description.open(dir.plus_file("description.txt"), File.READ)

	update_handle = steam.startItemUpdate(APP_ID, file_id)
	steam.setItemTitle(update_handle, TITLE)
	steam.setItemDescription(update_handle, description.get_as_text())
	description.close()
	steam.setItemTags(update_handle, TAGS, false)
	steam.setItemVisibility(update_handle, VISIBILITY_PUBLIC)
	steam.setItemPreview(update_handle, preview)
	steam.setItemContent(update_handle, content)
	_log("Submitting content %s, preview %s" % [content, preview])
	steam.submitItemUpdate(update_handle, _changenote())


func _on_item_updated(result: int, needs_agreement: bool, _file_id: int = 0) -> void:
	if result == 1:
		_finish("Upload OK%s" % (" (accept the Workshop agreement to make it visible)" if needs_agreement else ""))
	else:
		_finish("Upload failed, result %d" % result)


func _changenote() -> String:
	var f: = File.new()
	if f.open(dir.plus_file("changenote.txt"), File.READ) != OK:
		return ""
	var text: = f.get_as_text()
	f.close()
	return text


func _read_item_id() -> int:
	var f: = File.new()
	if f.open(dir.plus_file("item_id.txt"), File.READ) != OK:
		return 0
	var id: = int(f.get_as_text().strip_edges())
	f.close()
	return id


func _log(message: String) -> void:
	log_file.store_line(message)
	log_file.flush()


func _finish(message: String) -> void:
	done = true
	_log(message)
	log_file.close()
	quit()

extends RefCounted
class_name GameData

## The complete, lossless content snapshot from the web prototype.
## Keeping the script as data (rather than re-typing it) also makes it possible
## to verify that every route in the Godot port still resolves.
static var content: Dictionary = {}

static func ensure_loaded() -> void:
	if not content.is_empty():
		return
	var path := "res://data/content.json"
	if not FileAccess.file_exists(path):
		push_error("The Spy content file is missing: " + path)
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Unable to open The Spy content file")
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		content = parsed
	else:
		push_error("The Spy content file does not contain a JSON object")

static func get_section(section: String) -> Dictionary:
	ensure_loaded()
	var value: Variant = content.get(section, {})
	return value if value is Dictionary else {}

static func get_list(section: String) -> Array:
	ensure_loaded()
	var value: Variant = content.get(section, [])
	return value if value is Array else []

static func node(node_id: String) -> Dictionary:
	return get_section("dialogue_nodes").get(node_id, {})

static func skill(skill_id: String) -> Dictionary:
	return get_section("skills").get(skill_id, {})

static func item(item_id: String) -> Dictionary:
	return get_section("items").get(item_id, {})

static func clue(clue_id: String) -> Dictionary:
	return get_section("clues").get(clue_id, {})

static func thought(thought_id: String) -> Dictionary:
	return get_section("thoughts").get(thought_id, {})

static func zone(zone_id: String) -> Dictionary:
	return get_section("zones").get(zone_id, {})

static func ending(ending_id: String) -> Dictionary:
	return get_section("endings").get(ending_id, {})

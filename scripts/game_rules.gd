extends RefCounted
class_name GameRules

## Pure game rules for The Spy.  The web prototype kept this logic in
## TypeScript; this file is the Godot equivalent and deliberately has no
## scene-tree dependencies so it can be tested headlessly.

const Data = preload("res://scripts/game_data.gd")
const XP_PER_SKILL_POINT := 60
const SETTINGS_STORAGE_KEY := "the_spy_settings_v4"
const SAVE_SLOTS_STORAGE_KEY := "the_spy_save_slots_v4"
const SKILL_ORDER := ["groundology", "shadowcraft", "inertia", "paranoia"]
const ZONE_ORDER := ["rental", "street", "underpass", "railway", "village", "house"]

const DEFAULT_SETTINGS := {
	"music_volume": 0.72,
	"sfx_volume": 0.75,
	"ink_intensity": "standard",
	"text_scale": "normal",
	"camera_distance": 1.0,
}

# Coordinates are the same world-space coordinates used by the prototype.
const SCENE_BOUNDS := {
	"rental": {
		"min_x": -5.4, "max_x": 5.4, "min_z": -4.2, "max_z": 4.2,
		"spawn_x": -2.4, "spawn_z": 1.8,
		"obstacles": [
			{"min_x": -5.4, "max_x": -2.0, "min_z": -4.2, "max_z": -1.8},
			{"min_x": 2.8, "max_x": 5.4, "min_z": -3.6, "max_z": 0.4},
			{"min_x": -0.6, "max_x": 0.8, "min_z": -0.5, "max_z": 0.7},
		],
	},
	"district": {
		"min_x": -43.0, "max_x": 43.0, "min_z": -58.0, "max_z": 27.5,
		"spawn_x": -12.0, "spawn_z": 24.0,
		"obstacles": [
			{"min_x": -13.75, "max_x": -3.25, "min_z": 3.0, "max_z": 7.4},
			{"min_x": 1.2, "max_x": 11.8, "min_z": 3.0, "max_z": 7.4},
			{"min_x": 18.7, "max_x": 30.3, "min_z": 3.0, "max_z": 7.4},
			{"min_x": -41.5, "max_x": -36.5, "min_z": 5.5, "max_z": 9.5},
			{"min_x": -26.5, "max_x": -22.5, "min_z": 5.5, "max_z": 9.5},
			{"min_x": -41.5, "max_x": -36.5, "min_z": -6.5, "max_z": -2.5},
			{"min_x": -26.5, "max_x": -22.5, "min_z": -6.5, "max_z": -2.5},
			{"min_x": -42.5, "max_x": -35.8, "min_z": -28.5, "max_z": -19.5},
			{"min_x": -12.0, "max_x": -5.5, "min_z": -2.8, "max_z": -0.6},
			{"min_x": 3.0, "max_x": 11.2, "min_z": -4.2, "max_z": -1.8},
			{"min_x": -10.5, "max_x": -4.5, "min_z": -21.5, "max_z": -19.0},
			{"min_x": 5.0, "max_x": 12.5, "min_z": -19.5, "max_z": -17.0},
			{"min_x": -13.0, "max_x": -4.2, "min_z": -13.2, "max_z": -11.8},
			{"min_x": 0.4, "max_x": 13.0, "min_z": -13.2, "max_z": -11.8},
			{"min_x": 18.0, "max_x": 43.0, "min_z": -13.2, "max_z": -11.8},
			{"min_x": 16.0, "max_x": 30.0, "min_z": -58.5, "max_z": -55.0},
			{"min_x": 33.4, "max_x": 44.0, "min_z": -55.0, "max_z": -31.0},
		],
	},
	"house": {
		"min_x": -7.2, "max_x": 7.2, "min_z": -4.8, "max_z": 4.8,
		"spawn_x": -3.2, "spawn_z": 2.4,
		"obstacles": [
			{"min_x": -1.7, "max_x": 1.5, "min_z": -0.6, "max_z": 0.8},
			{"min_x": 2.5, "max_x": 4.1, "min_z": 0.8, "max_z": 2.1},
		],
	},
}

static func _array(value: Variant) -> Array:
	return value if value is Array else []

static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}

static func as_text(value: Variant) -> String:
	return "" if value == null else str(value)

static func _add_unique(list: Array, value: Variant) -> Array:
	if value == null or value == "":
		return list
	var text := str(value)
	if not list.has(text):
		list.append(text)
	return list

static func _add_many_unique(list: Array, values: Variant) -> Array:
	for value in _array(values):
		_add_unique(list, value)
	return list

static func _clamp_float(value: float, minimum: float, maximum: float) -> float:
	return maxf(minimum, minf(maximum, value))

static func _clamp_int(value: int, minimum: int, maximum: int) -> int:
	return clampi(value, minimum, maximum)

static func detect_district_zone(scene: String, x: float, z: float) -> String:
	if scene == "rental":
		return "rental"
	if scene == "house":
		return "house"
	if z <= -27.5 and x >= -4.0:
		return "village"
	if x <= -20.0 and z <= 14.5:
		return "underpass"
	if z <= 3.0 and z > -27.5:
		return "railway"
	return "street"

static func get_terrain_friction(scene: String, x: float, z: float) -> Dictionary:
	if scene == "rental" or scene == "house":
		return {"speed_multiplier": 1.0, "in_brush": false, "surface": "wood"}
	if z <= 2.4 and z >= -27.0 and x > -19.5:
		var on_narrow_path := absf(x + 2.0) < 1.35 or absf(x - 15.5) < 1.35
		if z <= -13.5 and z >= -18.5:
			return {"speed_multiplier": 0.72, "in_brush": false, "surface": "gravel"}
		if not on_narrow_path:
			return {"speed_multiplier": 0.54, "in_brush": true, "surface": "brush"}
		return {"speed_multiplier": 0.74, "in_brush": true, "surface": "brush"}
	if z < -27.0:
		return {"speed_multiplier": 0.94, "in_brush": false, "surface": "gravel"}
	return {"speed_multiplier": 1.0, "in_brush": false, "surface": "concrete"}

static func format_day_label(day: int, time_of_day: String) -> String:
	var roman := "DAY I"
	if day == 2:
		roman = "DAY II"
	elif day == 3:
		roman = "DAY III"
	elif day == 4:
		roman = "DAY IV"
	return roman + " · " + time_of_day

static func create_initial_game_state() -> Dictionary:
	Data.ensure_loaded()
	var spawn := _dict(SCENE_BOUNDS["rental"])
	var skills := {}
	for skill_id in SKILL_ORDER:
		skills[skill_id] = int(Data.skill(skill_id).get("baseLevel", 1))
	return {
		"phase": "title",
		"scene": "rental",
		"current_zone": "rental",
		"player_x": float(spawn.get("spawn_x", -2.4)),
		"player_z": float(spawn.get("spawn_z", 1.8)),
		"perspective": "L",
		"day": 1,
		"time_of_day": "16:40",
		"day_time_label": "第一天 · 16:40 阁楼出租屋",
		"skills": skills,
		"xp": 0,
		"skill_points": 1,
		"suspicion": 1,
		"detachment": 8,
		"flags": [],
		"clues": [],
		"items": [],
		"equipped_items": [],
		"thoughts": [],
		"active_thoughts": [],
		"completed_checks": {},
		"inspected_ids": [],
		"triggered_barks": [],
		"sketch_mode": false,
		"active_dialogue_node_id": null,
		"active_interactable_id": null,
		"transcript": [],
		"last_roll": null,
		"ending_id": null,
		"play_seconds": 0,
	}

static func get_effective_skill(state: Dictionary, skill_id: String) -> int:
	var skills := _dict(state.get("skills", {}))
	var total := int(skills.get(skill_id, 1))
	for thought_id in _array(state.get("thoughts", [])):
		var bonus := _dict(Data.thought(str(thought_id)).get("skillBonus", {}))
		total += int(bonus.get(skill_id, 0))
	for item_id in _array(state.get("equipped_items", [])):
		var bonus := _dict(Data.item(str(item_id)).get("skillBonus", {}))
		total += int(bonus.get(skill_id, 0))
	return maxi(1, total)

static func spend_skill_point(state: Dictionary, skill_id: String) -> Dictionary:
	var next := state.duplicate(true)
	var skills := _dict(next.get("skills", {}))
	if int(next.get("skill_points", 0)) <= 0 or int(skills.get(skill_id, 1)) >= 9:
		return next
	next["skill_points"] = int(next.get("skill_points", 0)) - 1
	skills[skill_id] = int(skills.get(skill_id, 1)) + 1
	next["skills"] = skills
	return next

static func toggle_equip_item(state: Dictionary, item_id: String) -> Dictionary:
	var next := state.duplicate(true)
	if not _array(next.get("items", [])).has(item_id):
		return next
	var equipped := _array(next.get("equipped_items", [])).duplicate()
	if equipped.has(item_id):
		equipped.erase(item_id)
		next["equipped_items"] = equipped
		return next
	var item := Data.item(item_id)
	var target_slot := str(item.get("slot", ""))
	if target_slot != "":
		var filtered: Array = []
		for equipped_id in equipped:
			if str(Data.item(str(equipped_id)).get("slot", "")) != target_slot:
				filtered.append(equipped_id)
		equipped = filtered
	equipped.append(item_id)
	next["equipped_items"] = equipped
	return next

static func get_visible_tasks(state: Dictionary) -> Array:
	var result: Array = []
	for task in Data.get_list("tasks"):
		var task_dict := _dict(task)
		var unlock_flag := str(task_dict.get("unlockFlag", ""))
		var complete_flag := str(task_dict.get("completeFlag", ""))
		var flags := _array(state.get("flags", []))
		if unlock_flag == "" or flags.has(unlock_flag) or flags.has(complete_flag):
			var visible := task_dict.duplicate(true)
			visible["completed"] = flags.has(complete_flag)
			result.append(visible)
	return result

static func check_passive_bark(state: Dictionary, x: float, z: float) -> Dictionary:
	for bark in Data.get_list("passive_barks"):
		var bark_dict := _dict(bark)
		if str(bark_dict.get("scene", "")) != str(state.get("scene", "")):
			continue
		if _array(state.get("triggered_barks", [])).has(str(bark_dict.get("id", ""))):
			continue
		var distance := Vector2(x - float(bark_dict.get("x", 0.0)), z - float(bark_dict.get("z", 0.0))).length()
		if distance <= float(bark_dict.get("radius", 0.0)) and get_effective_skill(state, str(bark_dict.get("skillId", ""))) >= int(bark_dict.get("minSkill", 0)):
			return bark_dict
	return {}

static func get_check_modifiers(state: Dictionary, check: Dictionary) -> Dictionary:
	var bonus := 0
	var labels: Array = []
	for modifier in _array(check.get("modifiers", [])):
		var mod := _dict(modifier)
		var matched := false
		var flag := str(mod.get("flag", ""))
		var clue := str(mod.get("clue", ""))
		var thought := str(mod.get("thought", ""))
		var item := str(mod.get("item", ""))
		if flag != "" and _array(state.get("flags", [])).has(flag):
			matched = true
		if clue != "" and _array(state.get("clues", [])).has(clue):
			matched = true
		if thought != "" and _array(state.get("thoughts", [])).has(thought):
			matched = true
		if item != "" and _array(state.get("equipped_items", [])).has(item):
			matched = true
		if matched:
			bonus += int(mod.get("bonus", 0))
			labels.append(str(mod.get("label", "")))
	return {"bonus": bonus, "labels": labels}

static func calculate_check_probability(state: Dictionary, check: Dictionary) -> int:
	var skill_level := get_effective_skill(state, str(check.get("skill", "")))
	var modifiers := get_check_modifiers(state, check)
	var bonus := int(modifiers["bonus"])
	var difficulty := int(check.get("difficulty", 0))
	var wins := 0
	for die1 in range(1, 7):
		for die2 in range(1, 7):
			if die1 == 6 and die2 == 6:
				wins += 1
			elif die1 == 1 and die2 == 1:
				pass
			elif die1 + die2 + skill_level + bonus >= difficulty:
				wins += 1
	return int(round(float(wins) / 36.0 * 100.0))

static func _make_roll(state: Dictionary, check: Dictionary, die1: int, die2: int) -> Dictionary:
	var skill_id := str(check.get("skill", ""))
	var skill_level := get_effective_skill(state, skill_id)
	var modifiers := get_check_modifiers(state, check)
	var bonus := int(modifiers["bonus"])
	var total := die1 + die2 + skill_level + bonus
	var critical_success := die1 == 6 and die2 == 6
	var critical_failure := die1 == 1 and die2 == 1
	var success := total >= int(check.get("difficulty", 0))
	if critical_success:
		success = true
	elif critical_failure:
		success = false
	return {
		"check_id": str(check.get("id", "")),
		"skill": skill_id,
		"die1": die1,
		"die2": die2,
		"skill_level": skill_level,
		"modifier_bonus": bonus,
		"modifier_labels": _array(modifiers["labels"]).duplicate(),
		"total": total,
		"difficulty": int(check.get("difficulty", 0)),
		"success": success,
		"is_critical_success": critical_success,
		"is_critical_failure": critical_failure,
	}

static func resolve_skill_check(state: Dictionary, check: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var generator := rng
	if generator == null:
		generator = RandomNumberGenerator.new()
		generator.randomize()
	var die1 := int(floor(generator.randf() * 6.0)) + 1
	var die2 := int(floor(generator.randf() * 6.0)) + 1
	return _make_roll(state, check, die1, die2)

static func resolve_skill_check_for_dice(state: Dictionary, check: Dictionary, die1: int, die2: int) -> Dictionary:
	return _make_roll(state, check, die1, die2)

static func is_choice_visible(state: Dictionary, choice: Dictionary) -> bool:
	var current_day := int(state.get("day", 1))
	if choice.has("minDay") and current_day < int(choice["minDay"]):
		return false
	if choice.has("maxDay") and current_day > int(choice["maxDay"]):
		return false
	if str(choice.get("onceFlag", "")) != "" and _array(state.get("flags", [])).has(str(choice["onceFlag"])):
		return false
	if str(choice.get("requireFlag", "")) != "" and not _array(state.get("flags", [])).has(str(choice["requireFlag"])):
		return false
	if str(choice.get("forbidFlag", "")) != "" and _array(state.get("flags", [])).has(str(choice["forbidFlag"])):
		return false
	if str(choice.get("requireClue", "")) != "" and not _array(state.get("clues", [])).has(str(choice["requireClue"])):
		return false
	if choice.has("check"):
		var check := _dict(choice["check"])
		var previous := str(_dict(state.get("completed_checks", {})).get(str(check.get("id", "")), ""))
		if previous == "passed":
			return false
		if str(check.get("kind", "")) == "red" and previous == "failed":
			return false
	return true

static func resolve_interactable_node_id(state: Dictionary, definition: Dictionary) -> String:
	var current_day := int(state.get("day", 1))
	for rule in _array(definition.get("conditionalDialogue", [])):
		var condition := _dict(rule)
		if condition.has("minDay") and current_day < int(condition["minDay"]):
			continue
		if condition.has("maxDay") and current_day > int(condition["maxDay"]):
			continue
		if str(condition.get("requireFlag", "")) != "" and not _array(state.get("flags", [])).has(str(condition["requireFlag"])):
			continue
		if str(condition.get("forbidFlag", "")) != "" and _array(state.get("flags", [])).has(str(condition["forbidFlag"])):
			continue
		return str(condition.get("nodeId", ""))
	return str(definition.get("dialogueNodeId", ""))

static func get_scene_interactables(state: Dictionary, scene: String = "") -> Array:
	var active_scene := scene if scene != "" else str(state.get("scene", "rental"))
	var result: Array = []
	for item in Data.get_list("interactables"):
		var definition := _dict(item)
		if str(definition.get("scene", "")) != active_scene:
			continue
		if str(definition.get("requireFlag", "")) != "" and not _array(state.get("flags", [])).has(str(definition["requireFlag"])):
			continue
		if str(definition.get("forbidFlag", "")) != "" and _array(state.get("flags", [])).has(str(definition["forbidFlag"])):
			continue
		if bool(definition.get("hiddenUntilSketch", false)) and not bool(state.get("sketch_mode", false)):
			continue
		result.append(definition)
	return result

static func _add_xp(state: Dictionary, amount: int) -> Dictionary:
	if amount <= 0:
		return {"xp": int(state.get("xp", 0)), "skill_points": int(state.get("skill_points", 0))}
	var old_xp := int(state.get("xp", 0))
	var total_xp := old_xp + amount
	var earned := int(floor(float(total_xp) / XP_PER_SKILL_POINT)) - int(floor(float(old_xp) / XP_PER_SKILL_POINT))
	return {"xp": total_xp, "skill_points": int(state.get("skill_points", 0)) + maxi(0, earned)}

static func open_dialogue_node(state: Dictionary, node_id: String, interactable_id: Variant = null, roll: Variant = null) -> Dictionary:
	var dialogue_node := Data.node(node_id)
	if dialogue_node.is_empty():
		return state.duplicate(true)
	var next := state.duplicate(true)
	var old_clues := _array(next.get("clues", [])).duplicate()
	var old_inspected := _array(next.get("inspected_ids", [])).duplicate()
	var on_enter_clue := str(dialogue_node.get("onEnterClue", ""))
	var is_new_clue := on_enter_clue != "" and not old_clues.has(on_enter_clue)
	var is_new_inspection := interactable_id != null and not old_inspected.has(str(interactable_id))
	var flags := _array(next.get("flags", [])).duplicate()
	_add_many_unique(flags, dialogue_node.get("onEnterFlags", []))
	next["flags"] = flags
	var clues := old_clues.duplicate()
	_add_unique(clues, on_enter_clue)
	next["clues"] = clues
	var thoughts := _array(next.get("thoughts", [])).duplicate()
	_add_unique(thoughts, dialogue_node.get("onEnterThought", ""))
	next["thoughts"] = thoughts
	var items := _array(next.get("items", [])).duplicate()
	var on_enter_item := str(dialogue_node.get("onEnterItem", ""))
	var new_item := on_enter_item != "" and not items.has(on_enter_item)
	_add_unique(items, on_enter_item)
	next["items"] = items
	var equipped := _array(next.get("equipped_items", [])).duplicate()
	if new_item:
		var slot := str(Data.item(on_enter_item).get("slot", ""))
		var slot_busy := true
		if slot != "":
			slot_busy = false
			for equipped_id in equipped:
				if str(Data.item(str(equipped_id)).get("slot", "")) == slot:
					slot_busy = true
					break
		if not slot_busy:
			equipped.append(on_enter_item)
	next["equipped_items"] = equipped
	var inspected := old_inspected.duplicate()
	if interactable_id != null:
		_add_unique(inspected, str(interactable_id))
	next["inspected_ids"] = inspected
	var xp_gain := int(dialogue_node.get("onEnterXp", 0))
	if is_new_clue:
		xp_gain += 15
	if is_new_inspection:
		xp_gain += 5
	var xp_state := _add_xp(next, xp_gain)
	next["xp"] = xp_state["xp"]
	next["skill_points"] = xp_state["skill_points"]
	next["active_dialogue_node_id"] = node_id
	next["active_interactable_id"] = interactable_id
	var old_transcript := _array(next.get("transcript", [])).duplicate()
	var base_id := node_id + "_" + str(old_transcript.size())
	var new_lines: Array = []
	if roll is Dictionary:
		var roll_dict := _dict(roll)
		var skill_id := str(roll_dict.get("skill", ""))
		var skill_name := str(Data.skill(skill_id).get("name", skill_id))
		var modifier := int(roll_dict.get("modifier_bonus", 0))
		var modifier_text := ""
		if modifier != 0:
			modifier_text = " + 修正" + str(modifier) if modifier > 0 else " - " + str(absi(modifier))
		var result_text := "检定通过" if bool(roll_dict.get("success", false)) else "检定失败"
		new_lines.append({
			"id": base_id + "_roll",
			"speaker": skill_name + "检定",
			"speaker_kind": "skill",
			"skill_id": skill_id,
			"text": result_text + "（" + str(roll_dict.get("die1", 0)) + "+" + str(roll_dict.get("die2", 0)) + " + 技能" + str(roll_dict.get("skill_level", 0)) + modifier_text + " = " + str(roll_dict.get("total", 0)) + " / 难度 " + str(roll_dict.get("difficulty", 0)) + "）",
			"roll": roll_dict.duplicate(true),
		})
	var entries := _array(dialogue_node.get("entries", []))
	for index in range(entries.size()):
		var entry := _dict(entries[index])
		new_lines.append({
			"id": base_id + "_" + str(index),
			"speaker": str(entry.get("speaker", "")),
			"speaker_kind": str(entry.get("speakerKind", "narrator")),
			"skill_id": str(entry.get("skillId", "")),
			"text": str(entry.get("text", "")),
			"note": str(entry.get("note", "")),
		})
	var transcript := old_transcript
	transcript.append_array(new_lines)
	if transcript.size() > 48:
		transcript = transcript.slice(transcript.size() - 48)
	next["transcript"] = transcript
	next["last_roll"] = roll.duplicate(true) if roll is Dictionary else null
	return next

static func apply_dialogue_choice(state: Dictionary, choice: Dictionary, rng: RandomNumberGenerator = null, forced_dice: Array = []) -> Dictionary:
	var next := state.duplicate(true)
	var items := _array(next.get("items", [])).duplicate()
	var add_item := str(choice.get("addItem", ""))
	var new_item := add_item != "" and not items.has(add_item)
	_add_unique(items, add_item)
	next["items"] = items
	var equipped := _array(next.get("equipped_items", [])).duplicate()
	if new_item:
		var slot := str(Data.item(add_item).get("slot", ""))
		var slot_busy := true
		if slot != "":
			slot_busy = false
			for equipped_id in equipped:
				if str(Data.item(str(equipped_id)).get("slot", "")) == slot:
					slot_busy = true
					break
		if not slot_busy:
			equipped.append(add_item)
	next["equipped_items"] = equipped
	var xp_state := _add_xp(next, int(choice.get("grantXp", 0)))
	next["xp"] = xp_state["xp"]
	next["skill_points"] = xp_state["skill_points"]
	var flags := _array(next.get("flags", [])).duplicate()
	_add_unique(flags, choice.get("onceFlag", ""))
	_add_many_unique(flags, choice.get("setFlags", []))
	next["flags"] = flags
	var next_day := int(next.get("day", 1))
	if choice.has("advanceToDay"):
		next_day = maxi(next_day, int(choice["advanceToDay"]))
	var next_time := str(choice.get("setTimeOfDay", next.get("time_of_day", "16:40")))
	var day_names := {1: "第一天", 2: "第二天", 3: "第三天", 4: "第四天"}
	next["day"] = next_day
	next["time_of_day"] = next_time
	next["day_time_label"] = str(day_names.get(next_day, "第一天")) + " · " + next_time
	var clues := _array(next.get("clues", [])).duplicate()
	_add_unique(clues, choice.get("addClue", ""))
	next["clues"] = clues
	var thoughts := _array(next.get("thoughts", [])).duplicate()
	_add_unique(thoughts, choice.get("unlockThought", ""))
	next["thoughts"] = thoughts
	next["suspicion"] = _clamp_int(int(next.get("suspicion", 0)) + int(choice.get("adjustSuspicion", 0)), 0, 10)
	next["detachment"] = _clamp_int(int(next.get("detachment", 0)) + int(choice.get("adjustDetachment", 0)), 0, 10)
	if choice.has("switchPerspective"):
		next["perspective"] = str(choice["switchPerspective"])
	if choice.has("adjustSkill"):
		var skills := _dict(next.get("skills", {})).duplicate(true)
		for skill_id in _dict(choice["adjustSkill"]).keys():
			skills[skill_id] = _clamp_int(int(skills.get(skill_id, 1)) + int(_dict(choice["adjustSkill"])[skill_id]), 1, 9)
		next["skills"] = skills
	var teleport_to: Variant = choice.get("teleportTo", null)
	if choice.has("check"):
		var check := _dict(choice["check"])
		var roll: Dictionary
		if forced_dice.size() >= 2:
			roll = _make_roll(next, check, int(forced_dice[0]), int(forced_dice[1]))
		else:
			roll = resolve_skill_check(next, check, rng)
		var check_xp := _add_xp(next, 20 if bool(roll["success"]) else 5)
		next["xp"] = check_xp["xp"]
		next["skill_points"] = check_xp["skill_points"]
		if not bool(roll["success"]):
			next["detachment"] = _clamp_int(int(next.get("detachment", 0)) - 1, 0, 10)
		var completed := _dict(next.get("completed_checks", {})).duplicate(true)
		completed[str(check.get("id", ""))] = "passed" if bool(roll["success"]) else "failed"
		next["completed_checks"] = completed
		var target_node := str(check.get("successNodeId", "")) if bool(roll["success"]) else str(check.get("failNodeId", ""))
		next = open_dialogue_node(next, target_node, next.get("active_interactable_id", null), roll)
		return {"next_state": next, "roll": roll, "scene_changed": false, "teleport_to": null}
	if str(choice.get("triggerEnding", "")) != "":
		next["phase"] = "gameover"
		next["ending_id"] = str(choice["triggerEnding"])
		next["active_dialogue_node_id"] = null
		next["active_interactable_id"] = null
		return {"next_state": next, "roll": null, "scene_changed": false, "teleport_to": null}
	var scene_changed := false
	var transition_scene := str(choice.get("transitionScene", ""))
	if transition_scene != "" and transition_scene != str(next.get("scene", "")):
		scene_changed = true
		var spawn := _dict(SCENE_BOUNDS.get(transition_scene, {}))
		var tx := float(spawn.get("spawn_x", 0.0))
		var tz := float(spawn.get("spawn_z", 0.0))
		if teleport_to is Dictionary:
			tx = float(_dict(teleport_to).get("x", tx))
			tz = float(_dict(teleport_to).get("z", tz))
		var zone := detect_district_zone(transition_scene, tx, tz)
		next["scene"] = transition_scene
		next["player_x"] = tx
		next["player_z"] = tz
		next["current_zone"] = zone
		next["day_time_label"] = "清晨七点前 · 灰色阴天" if zone == "village" and _array(next["flags"]).has("flag_ready_final_gate") else str(Data.zone(zone).get("timeLabel", ""))
	elif teleport_to is Dictionary:
		var tx := float(_dict(teleport_to).get("x", next.get("player_x", 0.0)))
		var tz := float(_dict(teleport_to).get("z", next.get("player_z", 0.0)))
		var zone := detect_district_zone(str(next.get("scene", "district")), tx, tz)
		next["player_x"] = tx
		next["player_z"] = tz
		next["current_zone"] = zone
		next["day_time_label"] = str(Data.zone(zone).get("timeLabel", ""))
	if str(choice.get("nextNodeId", "")) != "":
		next = open_dialogue_node(next, str(choice["nextNodeId"]), next.get("active_interactable_id", null), null)
	elif bool(choice.get("closeDialogue", false)):
		next["active_dialogue_node_id"] = null
		next["active_interactable_id"] = null
		next["last_roll"] = null
	return {"next_state": next, "roll": null, "scene_changed": scene_changed, "teleport_to": teleport_to}

static func clamp_to_walk_bounds(scene: String, x: float, z: float, prev_x: float, prev_z: float) -> Dictionary:
	var bounds := _dict(SCENE_BOUNDS.get(scene, SCENE_BOUNDS["rental"]))
	var nx := _clamp_float(x, float(bounds.get("min_x", -10.0)), float(bounds.get("max_x", 10.0)))
	var nz := _clamp_float(z, float(bounds.get("min_z", -10.0)), float(bounds.get("max_z", 10.0)))
	var pad := 0.5
	for obstacle in _array(bounds.get("obstacles", [])):
		var obs := _dict(obstacle)
		var min_x := float(obs.get("min_x", 0.0))
		var max_x := float(obs.get("max_x", 0.0))
		var min_z := float(obs.get("min_z", 0.0))
		var max_z := float(obs.get("max_z", 0.0))
		var inside := nx > min_x - pad and nx < max_x + pad and nz > min_z - pad and nz < max_z + pad
		if inside:
			var prev_inside_x := prev_x > min_x - pad and prev_x < max_x + pad
			var prev_inside_z := prev_z > min_z - pad and prev_z < max_z + pad
			if not prev_inside_x:
				nx = min_x - pad if prev_x < (min_x + max_x) * 0.5 else max_x + pad
			elif not prev_inside_z:
				nz = min_z - pad if prev_z < (min_z + max_z) * 0.5 else max_z + pad
			else:
				nx = prev_x
				nz = prev_z
	return {"x": nx, "z": nz}

static func compute_companion_follow_target(leader_x: float, leader_z: float, leader_yaw: float, companion_x: float, companion_z: float, desired_gap: float = 1.4) -> Dictionary:
	var dx := leader_x - companion_x
	var dz := leader_z - companion_z
	var distance := sqrt(dx * dx + dz * dz)
	if distance <= desired_gap:
		return {"target_x": companion_x, "target_z": companion_z, "should_move": false}
	var back_x := leader_x - sin(leader_yaw) * desired_gap * 0.9
	var back_z := leader_z - cos(leader_yaw) * desired_gap * 0.9
	return {"target_x": back_x, "target_z": back_z, "should_move": true}

static func get_completion_stats(state: Dictionary) -> Dictionary:
	return {
		"clues_found": _array(state.get("clues", [])).size(),
		"clues_total": Data.get_section("clues").size(),
		"thoughts_unlocked": _array(state.get("thoughts", [])).size(),
		"thoughts_total": Data.get_section("thoughts").size(),
		"inspected_count": _array(state.get("inspected_ids", [])).size(),
		"ending_id": state.get("ending_id", null),
	}

static func normalize_state(raw: Dictionary) -> Dictionary:
	## Accept both this port's snake_case saves and the original web saves.
	var result := create_initial_game_state()
	var source := raw.duplicate(true)
	var key_map := {
		"currentZone": "current_zone", "playerX": "player_x", "playerZ": "player_z",
		"timeOfDay": "time_of_day", "dayTimeLabel": "day_time_label",
		"skillPoints": "skill_points", "equippedItems": "equipped_items",
		"completedChecks": "completed_checks", "inspectedIds": "inspected_ids",
		"triggeredBarks": "triggered_barks", "sketchMode": "sketch_mode",
		"activeDialogueNodeId": "active_dialogue_node_id",
		"activeInteractableId": "active_interactable_id", "lastRoll": "last_roll",
		"endingId": "ending_id", "playSeconds": "play_seconds",
	}
	for old_key in key_map.keys():
		if source.has(old_key):
			source[key_map[old_key]] = source[old_key]
	for key in source.keys():
		result[key] = source[key]
	for array_key in ["flags", "clues", "items", "equipped_items", "thoughts", "active_thoughts", "inspected_ids", "triggered_barks", "transcript"]:
		result[array_key] = _array(result.get(array_key, [])).duplicate(true)
	result["skills"] = _dict(result.get("skills", {})).duplicate(true)
	var base_skills := _dict(create_initial_game_state()["skills"])
	for skill_id in SKILL_ORDER:
		if not result["skills"].has(skill_id):
			result["skills"][skill_id] = base_skills[skill_id]
	result["completed_checks"] = _dict(result.get("completed_checks", {})).duplicate(true)
	result["day"] = _clamp_int(int(result.get("day", 1)), 1, 4)
	result["xp"] = maxi(0, int(result.get("xp", 0)))
	result["skill_points"] = maxi(0, int(result.get("skill_points", 1)))
	result["suspicion"] = _clamp_int(int(result.get("suspicion", 1)), 0, 10)
	result["detachment"] = _clamp_int(int(result.get("detachment", 8)), 0, 10)
	result["play_seconds"] = maxi(0, int(result.get("play_seconds", 0)))
	result["player_x"] = float(result.get("player_x", -2.4))
	result["player_z"] = float(result.get("player_z", 1.8))
	result["scene"] = str(result.get("scene", "rental"))
	if not SCENE_BOUNDS.has(str(result["scene"])):
		result["scene"] = "rental"
	result["current_zone"] = str(result.get("current_zone", detect_district_zone(str(result["scene"]), float(result["player_x"]), float(result["player_z"]))))
	var transcript: Array = []
	for line in _array(result.get("transcript", [])):
		if not line is Dictionary:
			continue
		var clean := _dict(line).duplicate(true)
		if clean.has("speakerKind"):
			clean["speaker_kind"] = clean["speakerKind"]
		if clean.has("skillId"):
			clean["skill_id"] = clean["skillId"]
		if clean.has("roll") and clean["roll"] is Dictionary:
			clean["roll"] = _normalize_roll(_dict(clean["roll"]))
		transcript.append(clean)
	result["transcript"] = transcript
	if result.get("last_roll", null) is Dictionary:
		result["last_roll"] = _normalize_roll(_dict(result["last_roll"]))
	return result

static func _normalize_roll(raw: Dictionary) -> Dictionary:
	var roll := raw.duplicate(true)
	var key_map := {
		"checkId": "check_id", "skillLevel": "skill_level",
		"modifierBonus": "modifier_bonus", "modifierLabels": "modifier_labels",
		"isCriticalSuccess": "is_critical_success", "isCriticalFailure": "is_critical_failure",
	}
	for old_key in key_map.keys():
		if roll.has(old_key):
			roll[key_map[old_key]] = roll[old_key]
	roll["modifier_labels"] = _array(roll.get("modifier_labels", [])).duplicate()
	return roll

static func parse_settings(raw: Variant) -> Dictionary:
	var parsed: Variant = raw
	if raw is String:
		if raw == "":
			return DEFAULT_SETTINGS.duplicate(true)
		parsed = JSON.parse_string(raw)
	if not parsed is Dictionary:
		return DEFAULT_SETTINGS.duplicate(true)
	var source := _dict(parsed)
	var ink := str(source.get("inkIntensity", source.get("ink_intensity", DEFAULT_SETTINGS["ink_intensity"])))
	if ink not in ["low", "standard", "bold"]:
		ink = DEFAULT_SETTINGS["ink_intensity"]
	var text_scale := str(source.get("textScale", source.get("text_scale", DEFAULT_SETTINGS["text_scale"])))
	if text_scale not in ["normal", "large"]:
		text_scale = DEFAULT_SETTINGS["text_scale"]
	return {
		"music_volume": _clamp_float(float(source.get("musicVolume", source.get("music_volume", DEFAULT_SETTINGS["music_volume"]))), 0.0, 1.0),
		"sfx_volume": _clamp_float(float(source.get("sfxVolume", source.get("sfx_volume", DEFAULT_SETTINGS["sfx_volume"]))), 0.0, 1.0),
		"ink_intensity": ink,
		"text_scale": text_scale,
		"camera_distance": _clamp_float(float(source.get("cameraDistance", source.get("camera_distance", DEFAULT_SETTINGS["camera_distance"]))), 0.85, 1.35),
	}

static func parse_save_slots(raw: Variant) -> Array:
	var parsed: Variant = raw
	if raw is String:
		if raw == "":
			return []
		parsed = JSON.parse_string(raw)
	if not parsed is Array:
		return []
	var result: Array = []
	for slot in parsed:
		if slot is Dictionary and slot.has("slotId") and slot.has("state") and slot.has("scene"):
			result.append(_dict(slot).duplicate(true))
	return result

static func upsert_save_slot(existing: Array, slot_id: String, label: String, state: Dictionary) -> Array:
	var clean_state := state.duplicate(true)
	clean_state["phase"] = "playing"
	clean_state["active_dialogue_node_id"] = null
	clean_state["active_interactable_id"] = null
	clean_state["ending_id"] = null
	var now := Time.get_datetime_dict_from_system()
	var saved_at := "%02d:%02d:%02d" % [int(now.get("hour", 0)), int(now.get("minute", 0)), int(now.get("second", 0))]
	var entry := {
		"slotId": slot_id,
		"slot_id": slot_id,
		"label": label,
		"savedAt": saved_at,
		"saved_at": saved_at,
		"scene": str(state.get("scene", "rental")),
		"zone": str(state.get("current_zone", "rental")),
		"cluesCount": _array(state.get("clues", [])).size(),
		"clues_count": _array(state.get("clues", [])).size(),
		"playSeconds": int(state.get("play_seconds", 0)),
		"play_seconds": int(state.get("play_seconds", 0)),
		"state": clean_state,
	}
	var filtered: Array = []
	for old_slot in existing:
		var old := _dict(old_slot)
		if str(old.get("slotId", old.get("slot_id", ""))) != slot_id:
			filtered.append(old)
	filtered.push_front(entry)
	if filtered.size() > 4:
		filtered = filtered.slice(0, 4)
	return filtered

static func zone_discovery_flag(zone: String) -> String:
	match zone:
		"underpass":
			return "flag_visited_underpass"
		"railway":
			return "flag_visited_railway"
		"village":
			return "flag_visited_village"
		_:
			return ""

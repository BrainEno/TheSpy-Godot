extends SceneTree

## Headless regression suite.  Run with:
## godot --headless --path . --script res://tests/run_tests.gd

const Rules = preload("res://scripts/game_rules.gd")
const Data = preload("res://scripts/game_data.gd")

var passed := 0
var failed := 0

func _initialize() -> void:
	Data.ensure_loaded()
	_test_content_graph()
	_test_all_content_execution()
	_test_initial_state()
	_test_zones_and_terrain()
	_test_skill_checks()
	_test_bonuses_and_tasks()
	_test_dialogue_timeline()
	_test_barks_and_check_visibility()
	_test_bounds_and_companion()
	_test_persistence_and_normalization()
	print("THE SPY TESTS: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)

func _check(condition: bool, message: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + message)

func _choice(node_id: String, choice_id: String) -> Dictionary:
	for choice in Data.node(node_id).get("choices", []):
		if str(choice.get("id", "")) == choice_id:
			return choice
	return {}

func _test_content_graph() -> void:
	_check(Data.get_section("dialogue_nodes").size() == 70, "all 70 dialogue nodes are present")
	_check(Data.get_list("interactables").size() == 27, "all 27 interactables are present")
	_check(Data.get_section("clues").size() == 16, "all 16 clues are present")
	_check(Data.get_section("thoughts").size() == 6, "all 6 thoughts are present")
	_check(Data.get_section("items").size() == 8, "all 8 items are present")
	_check(Data.get_list("tasks").size() == 6, "all 6 tasks are present")
	_check(Data.get_list("passive_barks").size() == 12, "all 12 passive barks are present")
	for item in Data.get_list("interactables"):
		_check(Data.node(str(item.get("dialogueNodeId", ""))).size() > 0, "interactable route resolves: " + str(item.get("id", "")))
		for condition in item.get("conditionalDialogue", []):
			_check(Data.node(str(condition.get("nodeId", ""))).size() > 0, "conditional route resolves on " + str(item.get("id", "")))
	var choice_count := 0
	var check_count := 0
	for node_id in Data.get_section("dialogue_nodes").keys():
		var node := Data.node(str(node_id))
		choice_count += node.get("choices", []).size()
		for choice in node.get("choices", []):
			if choice.has("check"):
				check_count += 1
		if str(node.get("onEnterClue", "")) != "":
			_check(not Data.clue(str(node["onEnterClue"])).is_empty(), "node clue resolves: " + str(node_id))
		if str(node.get("onEnterItem", "")) != "":
			_check(not Data.item(str(node["onEnterItem"])).is_empty(), "node item resolves: " + str(node_id))
		if str(node.get("onEnterThought", "")) != "":
			_check(not Data.thought(str(node["onEnterThought"])).is_empty(), "node thought resolves: " + str(node_id))
		for choice in node.get("choices", []):
			if str(choice.get("nextNodeId", "")) != "":
				_check(Data.node(str(choice["nextNodeId"])).size() > 0, "choice route resolves: " + str(choice.get("id", "")))
			if choice.has("check"):
				var check: Dictionary = choice["check"]
				_check(Data.node(str(check.get("successNodeId", ""))).size() > 0, "check success route resolves")
				_check(Data.node(str(check.get("failNodeId", ""))).size() > 0, "check fail route resolves")
			if str(choice.get("addClue", "")) != "":
				_check(not Data.clue(str(choice["addClue"])).is_empty(), "choice clue resolves")
			if str(choice.get("addItem", "")) != "":
				_check(not Data.item(str(choice["addItem"])).is_empty(), "choice item resolves")
			if str(choice.get("unlockThought", "")) != "":
				_check(not Data.thought(str(choice["unlockThought"])).is_empty(), "choice thought resolves")
			if str(choice.get("triggerEnding", "")) != "":
				_check(not Data.ending(str(choice["triggerEnding"])).is_empty(), "choice ending resolves")
	_check(choice_count == 114, "all 114 dialogue choices are present")
	_check(check_count == 8, "all 8 skill checks are present")

func _test_all_content_execution() -> void:
	for node_id in Data.get_section("dialogue_nodes").keys():
		var initial := Rules.create_initial_game_state()
		initial["phase"] = "playing"
		initial["scene"] = "district"
		var opened := Rules.open_dialogue_node(initial, str(node_id), "test_interactable", null)
		_check(str(opened.get("active_dialogue_node_id", "")) == str(node_id), "open every dialogue node: " + str(node_id))
		for choice in Data.node(str(node_id)).get("choices", []):
			var choice_id := str(choice.get("id", ""))
			var choice_state: Dictionary = opened.duplicate(true)
			var transition_scene := str(choice.get("transitionScene", ""))
			if transition_scene != "":
				choice_state["scene"] = "rental" if transition_scene != "rental" else "district"
			for dice in [[6, 6], [1, 1]]:
				var result := Rules.apply_dialogue_choice(choice_state, choice, null, dice)
				_check(result.has("next_state") and result["next_state"] is Dictionary, "execute choice " + choice_id + " with " + str(dice))
				_check(result.has("roll") and result.has("scene_changed") and result.has("teleport_to"), "choice result shape: " + choice_id)
				var next_state: Dictionary = result["next_state"]
				if choice.has("check"):
					var check: Dictionary = choice["check"]
					var expected_node := str(check.get("successNodeId", "")) if dice[0] == 6 else str(check.get("failNodeId", ""))
					_check(Rules.as_text(next_state.get("active_dialogue_node_id")) == expected_node, "check routes to its result node: " + choice_id)
				elif str(choice.get("triggerEnding", "")) != "":
					_check(str(next_state.get("phase", "")) == "gameover" and str(next_state.get("ending_id", "")) == str(choice["triggerEnding"]), "ending choice reaches ending: " + choice_id)
				elif str(choice.get("nextNodeId", "")) != "":
					_check(Rules.as_text(next_state.get("active_dialogue_node_id")) == str(choice["nextNodeId"]), "choice routes to next node: " + choice_id)
				elif bool(choice.get("closeDialogue", false)):
					_check(next_state.get("active_dialogue_node_id") == null, "close choice clears dialogue: " + choice_id)
				if not choice.has("check") and str(choice.get("transitionScene", "")) != "":
					_check(bool(result["scene_changed"]) and str(next_state.get("scene", "")) == str(choice["transitionScene"]), "scene choice changes scene: " + choice_id)
				if not choice.has("check") and choice.get("teleportTo", null) is Dictionary:
					_check(result["teleport_to"] is Dictionary, "teleport choice returns destination: " + choice_id)

func _test_initial_state() -> void:
	var state := Rules.create_initial_game_state()
	_check(state["active_dialogue_node_id"] == null, "fresh game has no forced dialogue")
	_check(int(state["skill_points"]) == 1, "fresh game has one skill point")
	_check(str(state["scene"]) == "rental" and str(state["current_zone"]) == "rental", "fresh game starts in rental")
	_check(int(state["day"]) == 1 and Rules.format_day_label(1, "16:40") == "DAY I · 16:40", "chronological Day 1 opening")

func _test_zones_and_terrain() -> void:
	_check(Rules.detect_district_zone("rental", -2.4, 1.8) == "rental", "rental zone")
	_check(Rules.detect_district_zone("district", -12, 24) == "street", "street zone")
	_check(Rules.detect_district_zone("district", -31, 2) == "underpass", "underpass zone")
	_check(Rules.detect_district_zone("district", 8, -7) == "railway", "railway zone")
	_check(Rules.detect_district_zone("district", 18, -35) == "village", "village zone")
	_check(Rules.detect_district_zone("house", 0, 0) == "house", "house zone")
	var street := Rules.get_terrain_friction("district", -12, 24)
	var scrub := Rules.get_terrain_friction("district", 6, -4.5)
	_check(not bool(street["in_brush"]) and float(street["speed_multiplier"]) == 1.0, "street full speed")
	_check(bool(scrub["in_brush"]) and float(scrub["speed_multiplier"]) < 0.7, "brush slows player")

func _test_skill_checks() -> void:
	var state := Rules.create_initial_game_state()
	var hard := {"id": "test_hard", "skill": "groundology", "difficulty": 20, "kind": "white", "successNodeId": "sc1_bus_stop_success", "failNodeId": "sc1_bus_stop_fail"}
	var critical := Rules.resolve_skill_check_for_dice(state, hard, 6, 6)
	_check(bool(critical["success"]) and bool(critical["is_critical_success"]), "double six always succeeds")
	var easy := hard.duplicate(true)
	easy["difficulty"] = 2
	var critical_fail := Rules.resolve_skill_check_for_dice(state, easy, 1, 1)
	_check(not bool(critical_fail["success"]) and bool(critical_fail["is_critical_failure"]), "double one always fails")
	_check(Rules.calculate_check_probability(state, hard) >= 0 and Rules.calculate_check_probability(state, hard) <= 100, "probability is a percentage")

func _test_bonuses_and_tasks() -> void:
	var state := Rules.create_initial_game_state()
	var check: Dictionary = Data.node("sc2_s_peering")["choices"][0]["check"]
	var base_skill := Rules.get_effective_skill(state, "shadowcraft")
	var base_probability := Rules.calculate_check_probability(state, check)
	state["thoughts"] = ["shadow_loyalty"]
	state["clues"] = ["loose_red_bricks"]
	state["items"] = ["survey_flyer"]
	state["equipped_items"] = ["survey_flyer"]
	_check(Rules.get_effective_skill(state, "shadowcraft") == base_skill + 2, "thought and item bonuses stack")
	_check(Rules.calculate_check_probability(state, check) > base_probability, "bonuses improve probability")
	var unequipped := Rules.toggle_equip_item(state, "survey_flyer")
	_check(Rules.get_effective_skill(unequipped, "shadowcraft") == base_skill + 1, "unequipping removes item bonus")
	var fresh := Rules.create_initial_game_state()
	var base_ground := int(fresh["skills"]["groundology"])
	var upgraded := Rules.spend_skill_point(fresh, "groundology")
	_check(int(upgraded["skills"]["groundology"]) == base_ground + 1 and int(upgraded["skill_points"]) == 0, "skill point spends once")
	var capped := Rules.spend_skill_point(upgraded, "groundology")
	_check(int(capped["skills"]["groundology"]) == base_ground + 1, "skill point cannot be spent twice")
	var initial_tasks := Rules.get_visible_tasks(fresh)
	_check(initial_tasks.size() == 1 and str(initial_tasks[0]["id"]) == "task_rental_eviction", "only first task visible initially")
	var unlocked_state := fresh.duplicate(true)
	unlocked_state["flags"] = ["flag_left_rental"]
	var unlocked := Rules.get_visible_tasks(unlocked_state)
	_check(unlocked.size() == 2 and bool(unlocked[0]["completed"]), "tasks unlock and complete chronologically")

func _test_dialogue_timeline() -> void:
	var state := Rules.create_initial_game_state()
	state["scene"] = "district"
	state["current_zone"] = "underpass"
	state["day"] = 1
	var sleep := _choice("sc1_underpass_day1", "underpass_sleep_day2")
	var result := Rules.apply_dialogue_choice(state, sleep)
	var next: Dictionary = result["next_state"]
	_check(int(next["day"]) == 2 and str(next["time_of_day"]) == "09:30", "underpass sleep advances to Day 2 09:30")
	_check(not Rules.is_choice_visible(next, sleep), "sleep choice cannot repeat")
	var gatekeeper: Dictionary = {}
	for item in Data.get_list("interactables"):
		if str(item.get("id", "")) == "gatekeeper_post":
			gatekeeper = item
	var day2 := Rules.create_initial_game_state()
	day2["scene"] = "district"
	day2["day"] = 2
	var restaurant := _choice("sc2_gatekeeper_entry", "gk_say_diner")
	_check(Rules.is_choice_visible(day2, restaurant), "restaurant option available on Day 2")
	var after_ask: Dictionary = Rules.apply_dialogue_choice(day2, restaurant)["next_state"]
	_check(not Rules.is_choice_visible(after_ask, restaurant), "restaurant option hides after asking")
	_check(Rules.resolve_interactable_node_id(after_ask, gatekeeper) == "sc2_gatekeeper_revisit", "gatekeeper revisit route")
	var day3 := day2.duplicate(true)
	day3["day"] = 3
	_check(not Rules.is_choice_visible(day3, restaurant), "restaurant option hidden on Day 3")
	_check(Rules.resolve_interactable_node_id(day3, gatekeeper) == "sc2_gatekeeper_day3", "gatekeeper Day 3 route")

func _test_barks_and_check_visibility() -> void:
	var state := Rules.create_initial_game_state()
	var bark := Rules.check_passive_bark(state, -2.4, 1.8)
	_check(not bark.is_empty() and str(bark["id"]) == "bark_rental_clutter", "spatial bark triggers near landmark")
	state["triggered_barks"].append(str(bark["id"]))
	_check(Rules.check_passive_bark(state, -2.4, 1.8).is_empty(), "spatial bark never duplicates")
	var white_state := Rules.open_dialogue_node(Rules.create_initial_game_state(), "sc1_bus_stop", "bus_stop_pole")
	var white: Dictionary = Data.node("sc1_bus_stop")["choices"][0]
	var white_result: Dictionary = Rules.apply_dialogue_choice(white_state, white, null, [1, 1])
	_check(Rules.is_choice_visible(white_result["next_state"], white), "white check remains retryable")
	var red_state := Rules.open_dialogue_node(Rules.create_initial_game_state(), "sc2_s_peering", "s_peering_wall")
	var red: Dictionary = Data.node("sc2_s_peering")["choices"][0]
	var red_result: Dictionary = Rules.apply_dialogue_choice(red_state, red, null, [1, 1])
	_check(not Rules.is_choice_visible(red_result["next_state"], red), "red check locks after failure")

func _test_bounds_and_companion() -> void:
	var under_bridge := Rules.clamp_to_walk_bounds("district", -31.5, 4.0, -31.5, 6.0)
	_check(is_equal_approx(float(under_bridge["z"]), 4.0), "underpass is walkable between piers")
	var through_gate := Rules.clamp_to_walk_bounds("district", 15.5, -13.5, 15.5, -11.0)
	_check(is_equal_approx(float(through_gate["z"]), -13.5), "fence gate opening is walkable")
	var blocked := Rules.clamp_to_walk_bounds("district", 6.0, -13.5, 6.0, -10.5)
	_check(float(blocked["z"]) > -12.0, "solid fence blocks player")
	var rental := Rules.clamp_to_walk_bounds("rental", -20, 0, -2, 0)
	_check(float(rental["x"]) >= -5.4, "rental bounds clamp")
	var far := Rules.compute_companion_follow_target(0, 20, 0, 0, 24, 1.4)
	var near := Rules.compute_companion_follow_target(0, 20, 0, 0, 20.6, 1.4)
	_check(bool(far["should_move"]) and not bool(near["should_move"]), "companion follows and stops at gap")

func _test_persistence_and_normalization() -> void:
	var state := Rules.create_initial_game_state()
	state["clues"] = ["eviction_ledger"]
	var slots := Rules.upsert_save_slot([], "slot_1", "存档一 · 出租屋", state)
	var parsed := Rules.parse_save_slots(JSON.stringify(slots))
	_check(parsed.size() == 1 and int(parsed[0]["cluesCount"]) == 1, "save slots round-trip")
	var config := Rules.parse_settings(JSON.stringify({"musicVolume": 0.4, "inkIntensity": "bold"}))
	_check(is_equal_approx(float(config["music_volume"]), 0.4) and str(config["ink_intensity"]) == "bold" and str(config["text_scale"]) == "normal", "settings round-trip and defaults")
	var web_state := {"scene": "district", "currentZone": "street", "playerX": 4.0, "playerZ": 20.0, "day": 2, "skills": {"groundology": 5}, "transcript": [{"speaker": "S", "speakerKind": "S", "text": "hello"}]}
	var normalized := Rules.normalize_state(web_state)
	_check(str(normalized["current_zone"]) == "street" and is_equal_approx(float(normalized["player_x"]), 4.0), "web save coordinates normalize")
	_check(int(normalized["skills"]["groundology"]) == 5 and int(normalized["skills"]["shadowcraft"]) == 4, "missing web skills receive defaults")
	_check(str(normalized["transcript"][0]["speaker_kind"]) == "S", "web transcript normalizes")

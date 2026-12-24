extends SceneTree

## End-to-end controller coverage using the real main scene.  Dice are injected
## only at the test boundary so success and failure branches are repeatable.

const Rules = preload("res://scripts/game_rules.gd")
const Data = preload("res://scripts/game_data.gd")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("GAMEPLAY FAIL: " + message)

func _choice(node_id: String, choice_id: String) -> Dictionary:
	for choice in Data.node(node_id).get("choices", []):
		if str(choice.get("id", "")) == choice_id:
			return choice
	return {}

func _find_slot(slots: Array, slot_id: String) -> Dictionary:
	for slot in slots:
		var data: Dictionary = slot
		if str(data.get("slotId", data.get("slot_id", ""))) == slot_id:
			return data
	return {}

func _remove_user_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _run() -> void:
	Data.ensure_loaded()
	var packed: PackedScene = load("res://main.tscn")
	_check(packed != null, "main scene loads for gameplay")
	if packed == null:
		quit(1)
		return
	var app := packed.instantiate()
	if app.get_script() == null:
		_check(false, "main script compiles for gameplay")
		app.queue_free()
		await process_frame
		quit(1)
		return
	app.settings_path = "user://the_spy_gameplay_test_settings.json"
	app.save_path = "user://the_spy_gameplay_test_saves.json"
	_remove_user_file(app.settings_path)
	_remove_user_file(app.save_path)
	root.add_child(app)
	await process_frame
	await process_frame
	_check(str(app.state.get("phase", "")) == "title", "game boots to title")

	print("GAMEPLAY PHASE: start")
	app._start_new()
	await process_frame
	_check(str(app.state.get("phase", "")) == "playing", "new game enters playing phase")
	_check(str(app.world.active_scene_id) == "rental", "new game builds rental scene")
	_check(app.sound.music_stream != null, "procedural soundtrack is generated")

	# Real controller interaction and a non-check dialogue branch.
	print("GAMEPLAY PHASE: rental dialogue")
	app._on_world_interact("rental_landlord")
	await process_frame
	_check(Rules.as_text(app.state.get("active_dialogue_node_id")) == "sc0_landlord_clash", "landlord interaction opens dialogue")
	_check(str(app.world.active_interactable_id) == "rental_landlord", "world remembers active interaction")
	app._select_choice(_choice("sc0_landlord_clash", "landlord_leave_quiet"))
	await process_frame
	_check(Rules.as_text(app.state.get("active_dialogue_node_id")) == "sc0_landlord_evict_calm", "dialogue choice advances node")
	_check(app.state.get("clues", []).has("eviction_ledger"), "dialogue grants clue")
	_check(app.state.get("items", []).has("landlord_rent_receipt"), "dialogue grants item")
	app._on_ui_action("close_dialogue", null)
	await process_frame
	_check(app.state.get("active_dialogue_node_id") == null, "close action clears nullable dialogue id")
	_check(not app.ui.dialogue_panel.visible, "closed dialogue panel is hidden")

	# Actual disk save, mutation, and load through the controller.
	print("GAMEPLAY PHASE: save and load")
	app._save_slot({"slot_id": "slot_1", "label": "测试手动档案"})
	await process_frame
	var saved_slot := _find_slot(app.save_slots, "slot_1")
	_check(not saved_slot.is_empty(), "manual save slot is written")
	_check(FileAccess.file_exists(app.save_path), "save file exists on disk")
	app.state["clues"] = []
	app.state["scene"] = "district"
	app._load_slot(saved_slot)
	await process_frame
	_check(str(app.world.active_scene_id) == "rental", "load restores saved scene")
	_check(app.state.get("clues", []).has("eviction_ledger"), "load restores saved clues")
	_check(app.state.get("active_dialogue_node_id") == null, "load clears transient dialogue")
	app._on_ui_action("settings_ink", "bold")
	await process_frame
	_check(str(app.settings.get("ink_intensity", "")) == "bold", "settings action changes ink intensity")
	_check(FileAccess.file_exists(app.settings_path), "settings file exists on disk")

	# Three complete ending routes, including deterministic white checks.
	print("GAMEPLAY PHASE: water ending")
	app._jump_zone("house")
	await process_frame
	app._on_world_interact("house_notebook_table")
	await process_frame
	_check(Rules.as_text(app.state.get("active_dialogue_node_id")) == "sc3_notebook_water", "house notebook opens")
	app._select_choice(_choice("sc3_notebook_water", "nb_pour_water_ending"))
	await process_frame
	_check(str(app.state.get("phase", "")) == "gameover", "water ending enters gameover")
	_check(str(app.state.get("ending_id", "")) == "waterlogged_retirement", "water ending id is correct")
	_check(app.ui.modal_layer.visible, "water ending modal is visible")

	print("GAMEPLAY PHASE: S ending")
	app._start_new()
	app._jump_zone("house")
	await process_frame
	app._on_world_interact("house_notebook_table")
	await process_frame
	app._select_choice(_choice("sc3_notebook_water", "nb_inspect_tear_check"), [6, 6])
	await process_frame
	_check(Rules.as_text(app.state.get("active_dialogue_node_id")) == "sc3_notebook_s_pov", "successful tear check reaches S perspective")
	_check(app.state.get("flags", []).has("flag_ready_final_gate"), "S perspective unlocks final gate")
	app._select_choice(_choice("sc3_notebook_s_pov", "pov_become_s_ending"))
	await process_frame
	_check(str(app.state.get("ending_id", "")) == "s_perspective_departure", "S perspective ending is reachable")
	_check(str(app.state.get("perspective", "")) == "S", "S ending switches perspective")

	print("GAMEPLAY PHASE: recursive ending")
	app._start_new()
	app._jump_zone("house")
	await process_frame
	app._on_world_interact("house_window_frame")
	await process_frame
	app._select_choice(_choice("sc3_window_paranoia", "win_listen_check"), [6, 6])
	await process_frame
	_check(Rules.as_text(app.state.get("active_dialogue_node_id")) == "sc3_window_success", "window check reaches success node")
	app._select_choice(_choice("sc3_window_success", "win_succ_go_gate"))
	await process_frame
	_check(str(app.state.get("scene", "")) == "district", "final gate choice changes scene")
	_check(str(app.state.get("current_zone", "")) == "village", "final gate choice reaches village")
	_check(int(app.state.get("day", 0)) == 4, "final gate choice advances to day four")
	_check(str(app.world.active_scene_id) == "district" and bool(app.world.is_finale_sofa), "world builds finale district")
	app._on_world_interact("gatekeeper_post")
	await process_frame
	_check(Rules.as_text(app.state.get("active_dialogue_node_id")) == "sc2_final_recursive", "ready flag opens recursive finale")
	app._select_choice(_choice("sc2_final_recursive", "final_confirm"))
	await process_frame
	_check(str(app.state.get("ending_id", "")) == "recursive_gatekeeper", "recursive ending is reachable")

	# Open every authored interactable through the real controller and close it.
	print("GAMEPLAY PHASE: all interactables")
	app._start_new()
	app.world.set_process(false)
	app.ui.set_process(false)
	for definition in Data.get_list("interactables"):
		print("GAMEPLAY INTERACTABLE: " + str(definition.get("id", "")))
		var interactable_id := str(definition.get("id", ""))
		var target_scene := str(definition.get("scene", "district"))
		if str(app.world.active_scene_id) != target_scene:
			var zone := "rental" if target_scene == "rental" else "house" if target_scene == "house" else "street"
			app._jump_zone(zone)
			await process_frame
		var expected_node := Rules.resolve_interactable_node_id(app.state, definition)
		print("GAMEPLAY STEP: " + interactable_id + " open")
		app._on_world_interact(interactable_id)
		print("GAMEPLAY STEP: " + interactable_id + " opened")
		await process_frame
		print("GAMEPLAY STEP: " + interactable_id + " frame")
		_check(Rules.as_text(app.state.get("active_dialogue_node_id")) == expected_node, "controller opens " + interactable_id)
		_check(str(app.world.active_interactable_id) == interactable_id, "world interaction pose for " + interactable_id)
		app._on_ui_action("close_dialogue", null)
		print("GAMEPLAY STEP: " + interactable_id + " closed")
		await process_frame
		print("GAMEPLAY STEP: " + interactable_id + " done")

	app.world.set_process(true)
	app.ui.set_process(true)
	# Companion staging: finale sofa, then the live walk/drop/prone sequence.
	print("GAMEPLAY PHASE: companion")
	app._start_new()
	app.state["flags"].append("flag_ready_final_gate")
	app._jump_zone("village")
	await process_frame
	_check(app.world.companion_pos.distance_to(Vector3(15.2, 0.08, -35.2)) < 0.2, "S waits beside finale sofa")
	app.state["flags"].erase("flag_ready_final_gate")
	app.state["scene"] = "district"
	app.state["current_zone"] = "village"
	app.world.game_state = app.state
	app.world.load_scene("district", false, Vector2(22, -37))
	app.world.set_phase("playing")
	app.world.set_active_interaction("s_peering_wall")
	for index in range(160):
		app.world._update_companion(0.1)
	_check(str(app.world.s_prone_state) == "prone", "S completes walk/drop/prone sequence")
	_check(bool(app.world.companion_prone), "S prone pose is active")
	var marker_ids: Array = []
	for marker in app.world.get_markers():
		marker_ids.append(str(marker.get("id", "")))
	_check(not marker_ids.has("partner_s"), "prone S no longer offers partner marker")

	for zone in Rules.ZONE_ORDER:
		app.sound.set_zone(str(zone))
		_check(str(app.sound.current_zone) == str(zone), "soundtrack zone switches to " + str(zone))

	var settings_path: String = app.settings_path
	var save_path: String = app.save_path
	app.queue_free()
	await process_frame
	_remove_user_file(settings_path)
	_remove_user_file(save_path)
	print("THE SPY GAMEPLAY: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)

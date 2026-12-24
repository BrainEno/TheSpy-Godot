extends Node

## Application controller: one authoritative GameState dictionary is shared by
## the world, the UI and the save system.  All prototype content stays in Data.

const Rules = preload("res://scripts/game_rules.gd")
const Data = preload("res://scripts/game_data.gd")
const WorldScript = preload("res://scripts/world.gd")
const UIScript = preload("res://scripts/game_ui.gd")
const SoundScript = preload("res://scripts/sound_engine.gd")

const SETTINGS_PATH := "user://the_spy_settings_v4.json"
const SAVE_PATH := "user://the_spy_save_slots_v4.json"

var settings_path := SETTINGS_PATH
var save_path := SAVE_PATH
var state: Dictionary = {}
var settings: Dictionary = {}
var save_slots: Array = []
var world: SpyWorld
var ui: SpyGameUI
var sound: SpySoundEngine
var notebook_open := false
var current_modal := ""
var play_accum := 0.0
var bark_accum := 0.0
var autosave_accum := 0.0

func _ready() -> void:
	Data.ensure_loaded()
	state = Rules.create_initial_game_state()
	settings = Rules.parse_settings(_read_text(settings_path))
	save_slots = Rules.parse_save_slots(_read_text(save_path))
	sound = SoundScript.new()
	sound.name = "SoundEngine"
	add_child(sound)
	world = WorldScript.new()
	world.name = "World"
	add_child(world)
	world.game_state = state
	var canvas := CanvasLayer.new()
	canvas.name = "Interface"
	add_child(canvas)
	ui = UIScript.new()
	ui.name = "GameUI"
	canvas.add_child(ui)
	ui.world = world
	world.interact_requested.connect(_on_world_interact)
	world.zone_changed.connect(_on_world_zone)
	world.player_moved.connect(_on_world_moved)
	world.footstep.connect(_on_footstep)
	world.dialogue_break_requested.connect(_on_dialogue_break_requested)
	ui.action_requested.connect(_on_ui_action)
	_apply_settings(false)
	world.game_state = state
	world.load_scene("district", false)
	world.set_phase("title")
	ui.set_muted(sound.muted)
	ui.refresh(state, settings, save_slots)

func _process(delta: float) -> void:
	if state.is_empty():
		return
	if str(state.get("phase", "")) == "playing":
		play_accum += delta
		if play_accum >= 1.0:
			var whole_seconds := floori(play_accum)
			state["play_seconds"] = int(state.get("play_seconds", 0)) + whole_seconds
			play_accum -= float(whole_seconds)
		bark_accum += delta
		if bark_accum >= 0.25:
			bark_accum = 0.0
			_check_passive_bark()
		autosave_accum += delta
		if autosave_accum >= 30.0:
			autosave_accum = 0.0
			_autosave()

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode
	if key == 0:
		key = event.keycode
	# Escape closes the topmost modal before it pauses the game.
	if key == KEY_ESCAPE:
		if current_modal == "settings" or current_modal == "save" or current_modal == "load":
			_close_modal()
			get_viewport().set_input_as_handled()
			return
		if notebook_open:
			_set_notebook_open(false)
			get_viewport().set_input_as_handled()
			return
	if str(state.get("phase", "")) == "title":
		if key == KEY_ENTER and current_modal == "":
			_start_new()
			get_viewport().set_input_as_handled()
		return
	if str(state.get("phase", "")) == "gameover":
		return
	if key == KEY_M:
		_toggle_mute()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_ESCAPE or key == KEY_P:
		if notebook_open:
			_set_notebook_open(false)
		elif str(state.get("phase", "")) == "paused":
			_resume()
		elif current_modal != "":
			_close_modal()
		else:
			_pause()
		get_viewport().set_input_as_handled()
		return
	if str(state.get("phase", "")) != "playing" or current_modal != "":
		return
	if key == KEY_TAB:
		_toggle_sketch()
		get_viewport().set_input_as_handled()
	elif key == KEY_N:
		_set_notebook_open(not notebook_open)
		get_viewport().set_input_as_handled()
	elif key == KEY_E:
		world.interact_nearest()
		get_viewport().set_input_as_handled()
	elif key >= KEY_1 and key <= KEY_6 and Rules.as_text(state.get("active_dialogue_node_id")) != "":
		ui.activate_choice_index(key - KEY_1)
		get_viewport().set_input_as_handled()

func _on_ui_action(action: String, payload: Variant) -> void:
	match action:
		"start", "restart":
			_start_new()
		"load_menu":
			current_modal = "load"
			ui.show_save_load("load")
			_sync_modal()
		"save_menu":
			current_modal = "save"
			ui.show_save_load("save")
			_sync_modal()
		"settings_menu":
			current_modal = "settings"
			ui.show_settings()
			_sync_modal()
		"settings_close", "save_close", "modal_closed":
			_close_modal()
		"resume":
			_resume()
		"pause":
			_pause()
		"title":
			_return_title()
		"choice":
			_select_choice(payload)
		"close_dialogue":
			state["active_dialogue_node_id"] = null
			state["active_interactable_id"] = null
			state["last_roll"] = null
			world.set_active_interaction("")
			sound.play_dialogue_click()
			_after_state_changed()
		"marker":
			world.walk_to_and_interact(str(payload))
		"partner":
			_on_partner_requested()
		"toggle_sketch":
			_toggle_sketch()
		"notebook_close":
			_set_notebook_open(false)
		"notebook_tab":
			notebook_open = true
			ui.set_notebook_open(true, str(payload))
			_sync_modal()
		"skill_spend":
			state = Rules.spend_skill_point(state, str(payload))
			sound.play_passive_chime()
			_after_state_changed()
		"item_toggle":
			state = Rules.toggle_equip_item(state, str(payload))
			sound.play_dialogue_click()
			_after_state_changed()
		"zone_jump":
			_jump_zone(str(payload))
		"mute":
			_toggle_mute()
		"save_slot":
			_save_slot(payload)
		"load_slot":
			_load_slot(payload)
		"delete_slot":
			_delete_slot(str(payload))
		"settings_change":
			settings = Rules.parse_settings(payload)
			_apply_settings(true)
			ui.settings = settings
		"settings_ink":
			var changed := settings.duplicate(true)
			changed["ink_intensity"] = str(payload)
			settings = Rules.parse_settings(changed)
			_apply_settings(true)
			ui.settings = settings
		"settings_text_scale":
			var changed := settings.duplicate(true)
			changed["text_scale"] = str(payload)
			settings = Rules.parse_settings(changed)
			_apply_settings(true)
			ui.settings = settings
		_:
			pass

func _toggle_sketch() -> void:
	if str(state.get("phase", "")) != "playing" or current_modal != "":
		return
	state["sketch_mode"] = not bool(state.get("sketch_mode", false))
	sound.play_sketch_toggle(bool(state["sketch_mode"]))
	_after_state_changed(false)

func _on_partner_requested() -> void:
	if str(state.get("phase", "")) != "playing" or current_modal != "" or notebook_open:
		return
	var target := "partner_s"
	if str(state.get("scene", "")) == "rental":
		target = "rental_s"
	elif str(state.get("current_zone", "")) == "village":
		target = "s_peering_wall"
	world.walk_to_and_interact(target)

func _on_world_interact(interactable_id: String) -> void:
	if str(state.get("phase", "")) != "playing" or current_modal != "" or notebook_open:
		return
	var definition: Dictionary = {}
	for item in Data.get_list("interactables"):
		if str(item.get("id", "")) == interactable_id:
			definition = item
			break
	if definition.is_empty():
		return
	var node_id := Rules.resolve_interactable_node_id(state, definition)
	state = Rules.open_dialogue_node(state, node_id, interactable_id, null)
	world.set_active_interaction(interactable_id)
	if interactable_id == "rental_phone" or interactable_id == "house_landline_phone":
		sound.play_phone_static()
	else:
		sound.play_dialogue_click()
	_after_state_changed()

func _on_world_zone(zone: String, x: float, z: float) -> void:
	if str(state.get("phase", "")) != "playing":
		return
	state["current_zone"] = zone
	state["player_x"] = x
	state["player_z"] = z
	var discovery := Rules.zone_discovery_flag(zone)
	if discovery != "" and not state["flags"].has(discovery):
		state["flags"].append(discovery)
	var finale: bool = zone == "village" and bool(state["flags"].has("flag_ready_final_gate"))
	state["day_time_label"] = "清晨七点前 · 灰色阴天" if finale else str(Data.zone(zone).get("timeLabel", ""))
	sound.set_zone(zone)
	_after_state_changed()

func _on_dialogue_break_requested() -> void:
	if Rules.as_text(state.get("active_dialogue_node_id")) == "":
		return
	state["active_dialogue_node_id"] = null
	state["active_interactable_id"] = null
	state["last_roll"] = null
	world.set_active_interaction("")
	_after_state_changed()

func _on_world_moved(x: float, z: float) -> void:
	if str(state.get("phase", "")) != "playing":
		return
	state["player_x"] = x
	state["player_z"] = z
	_check_passive_bark()

func _on_footstep(surface: String) -> void:
	if surface == "brush":
		sound.play_brush_rustle()
	else:
		sound.play_footstep(surface)

func _check_passive_bark() -> void:
	if str(state.get("phase", "")) != "playing" or current_modal != "" or notebook_open or Rules.as_text(state.get("active_dialogue_node_id")) != "":
		return
	var bark := Rules.check_passive_bark(state, float(state.get("player_x", 0)), float(state.get("player_z", 0)))
	if bark.is_empty():
		return
	var bark_id := str(bark.get("id", ""))
	if state["triggered_barks"].has(bark_id):
		return
	state["triggered_barks"].append(bark_id)
	sound.play_passive_chime()
	_after_state_changed()
	ui.show_bark(bark)

func _select_choice(payload: Variant, forced_dice: Array = []) -> void:
	if not payload is Dictionary:
		return
	var result := Rules.apply_dialogue_choice(state, payload, null, forced_dice)
	var next := _dict(result.get("next_state", state))
	state = next
	if result.get("roll", null) is Dictionary:
		sound.play_dice_roll(bool(_dict(result["roll"]).get("success", false)))
	elif bool(result.get("scene_changed", false)) or result.get("teleport_to", null) != null:
		sound.play_scene_transition()
	else:
		sound.play_dialogue_click()
	if bool(result.get("scene_changed", false)):
		world.game_state = state
		world.set_active_interaction("")
		var teleport: Variant = result.get("teleport_to", null)
		var spawn: Variant = teleport if teleport is Dictionary else Vector2(float(state.get("player_x", 0)), float(state.get("player_z", 0)))
		world.load_scene(str(state.get("scene", "district")), state["flags"].has("flag_ready_final_gate"), spawn)
	elif result.get("teleport_to", null) is Dictionary:
		var target := _dict(result["teleport_to"])
		world.teleport_player(float(target.get("x", 0)), float(target.get("z", 0)))
	var active_id: Variant = state.get("active_interactable_id", null)
	if Rules.as_text(state.get("active_dialogue_node_id")) == "" or active_id == null:
		world.set_active_interaction("")
	else:
		world.set_active_interaction(str(active_id))
	if str(state.get("phase", "")) == "gameover":
		current_modal = "ending"
		ui.show_ending()
	_after_state_changed()
	if Rules.as_text(state.get("active_dialogue_node_id")) != "":
		var latest := _latest_speaker()
		world.trigger_gesture_pulse(latest)

func _latest_speaker() -> String:
	var transcript: Array = state.get("transcript", [])
	for index in range(transcript.size() - 1, -1, -1):
		var line := _dict(transcript[index])
		if not line.has("roll") and str(line.get("speaker_kind", line.get("speakerKind", ""))) != "narrator":
			var kind := str(line.get("speaker_kind", line.get("speakerKind", "")))
			return "S" if kind == "S" else "L" if kind == "L" else "other"
	return "other"

func _start_new() -> void:
	state = Rules.create_initial_game_state()
	state["phase"] = "playing"
	notebook_open = false
	current_modal = ""
	ui.force_close_modal()
	ui.close_notebook()
	world.game_state = state
	world.load_scene("rental", false, Vector2(float(state["player_x"]), float(state["player_z"])))
	world.set_phase("playing")
	sound.start_music()
	sound.set_zone("rental")
	_after_state_changed()
	call_deferred("_check_passive_bark")

func _return_title() -> void:
	state = Rules.create_initial_game_state()
	notebook_open = false
	current_modal = ""
	ui.force_close_modal()
	ui.close_notebook()
	sound.stop_music()
	world.game_state = state
	world.load_scene("district", false)
	world.set_phase("title")
	ui.refresh(state, settings, save_slots)
	_sync_modal()

func _pause() -> void:
	if str(state.get("phase", "")) != "playing":
		return
	state["phase"] = "paused"
	current_modal = "pause"
	ui.show_pause()
	_after_state_changed(false)

func _resume() -> void:
	if str(state.get("phase", "")) != "paused":
		return
	state["phase"] = "playing"
	current_modal = ""
	ui.force_close_modal()
	_after_state_changed(false)

func _close_modal() -> void:
	current_modal = ""
	ui.force_close_modal()
	if str(state.get("phase", "")) == "paused":
		current_modal = "pause"
		ui.show_pause()
	_sync_modal()

func _set_notebook_open(value: bool) -> void:
	notebook_open = value
	ui.set_notebook_open(value, "tasks" if value else "")
	if value:
		sound.play_paper_flip()
	_sync_modal()

func _sync_modal() -> void:
	if world != null:
		world.set_modal_blocking(notebook_open or current_modal != "")
		world.set_phase(str(state.get("phase", "title")))

func _after_state_changed(autosave: bool = true) -> void:
	if world != null and world.active_scene_id == str(state.get("scene", "")) and str(state.get("phase", "")) != "title":
		var position := world.get_player_position()
		state["player_x"] = position.x
		state["player_z"] = position.y
	if world != null:
		world.game_state = state
		world.set_game_state(state)
		world.set_phase(str(state.get("phase", "title")))
	if ui != null:
		ui.refresh(state, settings, save_slots)
	_sync_modal()
	if autosave and str(state.get("phase", "")) == "playing":
		_autosave()

func _apply_settings(persist: bool) -> void:
	if sound != null:
		sound.set_music_volume(float(settings.get("music_volume", 0.72)))
		sound.set_sfx_volume(float(settings.get("sfx_volume", 0.75)))
	if world != null:
		world.set_settings(settings)
	if persist:
		_write_text(settings_path, JSON.stringify(settings))

func _toggle_mute() -> void:
	var is_muted := sound.toggle_mute()
	ui.set_muted(is_muted)
	if not is_muted and str(state.get("phase", "")) == "playing":
		sound.unlock_and_resume(true)

func _jump_zone(zone_id: String) -> void:
	var zone := Data.zone(zone_id)
	if zone.is_empty():
		return
	var teleport := _dict(zone.get("teleport", {}))
	var target_scene := str(teleport.get("scene", "district"))
	var x := float(teleport.get("x", 0))
	var z := float(teleport.get("z", 0))
	state["scene"] = target_scene
	state["current_zone"] = zone_id
	state["player_x"] = x
	state["player_z"] = z
	var discovery := Rules.zone_discovery_flag(zone_id)
	if discovery != "" and not state["flags"].has(discovery):
		state["flags"].append(discovery)
	state["day_time_label"] = "清晨七点前 · 灰色阴天" if zone_id == "village" and state["flags"].has("flag_ready_final_gate") else str(zone.get("timeLabel", ""))
	state["active_dialogue_node_id"] = null
	state["active_interactable_id"] = null
	notebook_open = false
	ui.close_notebook()
	current_modal = ""
	ui.force_close_modal()
	world.game_state = state
	var wants_finale: bool = target_scene == "district" and bool(state["flags"].has("flag_ready_final_gate"))
	if world.active_scene_id != target_scene or bool(world.is_finale_sofa) != wants_finale:
		world.load_scene(target_scene, wants_finale, Vector2(x, z))
	else:
		world.teleport_player(x, z)
	sound.play_scene_transition()
	sound.set_zone(zone_id)
	_after_state_changed()

func _save_slot(payload: Variant) -> void:
	if not payload is Dictionary:
		return
	var data := _dict(payload)
	var slot_id := str(data.get("slot_id", data.get("slotId", "slot_1")))
	var label := str(data.get("label", "存档"))
	var snapshot := state.duplicate(true)
	if world.active_scene_id == str(state.get("scene", "")):
		var position := world.get_player_position()
		snapshot["player_x"] = position.x
		snapshot["player_z"] = position.y
	save_slots = Rules.upsert_save_slot(save_slots, slot_id, label, snapshot)
	_write_text(save_path, JSON.stringify(save_slots))
	sound.play_paper_flip()
	current_modal = ""
	ui.force_close_modal()
	if str(state.get("phase", "")) == "paused":
		current_modal = "pause"
		ui.show_pause()
	ui.refresh(state, settings, save_slots)
	_sync_modal()

func _load_slot(payload: Variant) -> void:
	if not payload is Dictionary:
		return
	var slot := _dict(payload)
	var saved := _dict(slot.get("state", {}))
	sound.play_paper_flip()
	state = Rules.normalize_state(saved)
	state["phase"] = "playing"
	state["active_dialogue_node_id"] = null
	state["active_interactable_id"] = null
	state["ending_id"] = null
	notebook_open = false
	current_modal = ""
	ui.force_close_modal()
	ui.close_notebook()
	world.game_state = state
	world.load_scene(str(state.get("scene", "rental")), state["flags"].has("flag_ready_final_gate"), Vector2(float(state.get("player_x", 0)), float(state.get("player_z", 0))))
	sound.start_music()
	sound.unlock_and_resume(true)
	sound.set_zone(str(state.get("current_zone", "rental")))
	_after_state_changed()

func _delete_slot(slot_id: String) -> void:
	var mode := ui.modal_mode
	var filtered: Array = []
	for slot in save_slots:
		var data := _dict(slot)
		if str(data.get("slotId", data.get("slot_id", ""))) != slot_id:
			filtered.append(data)
	save_slots = filtered
	_write_text(save_path, JSON.stringify(save_slots))
	sound.play_dialogue_click()
	ui.show_save_load(mode if mode == "save" or mode == "load" else "load")
	ui.refresh(state, settings, save_slots)

func _autosave() -> void:
	if str(state.get("phase", "")) != "playing":
		return
	var snapshot := state.duplicate(true)
	if world.active_scene_id == str(state.get("scene", "")):
		var position := world.get_player_position()
		snapshot["player_x"] = position.x
		snapshot["player_z"] = position.y
	save_slots = Rules.upsert_save_slot(save_slots, "autosave", "自动勘察记录", snapshot)
	_write_text(save_path, JSON.stringify(save_slots))

func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text

func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()

func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_apply_settings(true)
		_autosave()

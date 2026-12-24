extends SceneTree

## Boots the actual main scene, not just the rules.  This catches invalid
## Control properties, missing resources and scene-construction errors in CI.

const Rules = preload("res://scripts/game_rules.gd")
const Data = preload("res://scripts/game_data.gd")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("SMOKE FAIL: " + message)

func _run() -> void:
	Data.ensure_loaded()
	var packed: PackedScene = load("res://main.tscn")
	_check(packed != null, "main scene loads")
	if packed == null:
		quit(1)
		return
	var app := packed.instantiate()
	if app.get_script() == null:
		_check(false, "main script compiles")
		app.queue_free()
		await process_frame
		quit(1)
		return
	root.add_child(app)
	await process_frame
	await process_frame
	_check(app.state.get("phase", "") == "title", "title phase boots")
	app._start_new()
	await process_frame
	await process_frame
	_check(str(app.state.get("phase", "")) == "playing", "new game starts")
	_check(str(app.world.active_scene_id) == "rental", "new game builds rental")
	for scene_id in ["rental", "district", "house"]:
		app.world.game_state = app.state
		app.world.load_scene(str(scene_id), false)
		await process_frame
		_check(str(app.world.active_scene_id) == str(scene_id), "world builds " + str(scene_id))
	# Exercise every dialogue's transcript, portrait and choice rendering.
	for node_id in Data.get_section("dialogue_nodes").keys():
		app.state = Rules.create_initial_game_state()
		app.state["phase"] = "playing"
		app.state = Rules.open_dialogue_node(app.state, str(node_id), null, null)
		app.ui.refresh(app.state, app.settings, app.save_slots)
		await process_frame
	# Exercise all notebook pages and modal builders.
	for tab in ["tasks", "clues", "thoughts", "skills", "items", "zones"]:
		app.ui.set_notebook_open(true, str(tab))
		await process_frame
	app.ui.close_notebook()
	app._pause()
	await process_frame
	app._resume()
	app.current_modal = "settings"
	app.ui.show_settings()
	await process_frame
	app._close_modal()
	app.current_modal = "save"
	app.ui.show_save_load("save")
	await process_frame
	app._close_modal()
	app.current_modal = "load"
	app.ui.show_save_load("load")
	await process_frame
	app._close_modal()
	app.state["phase"] = "gameover"
	app.state["ending_id"] = "waterlogged_retirement"
	app.ui.show_ending()
	await process_frame
	_check(app.ui.modal_layer.visible, "ending modal renders")
	print("THE SPY MAIN SCENE SMOKE: %d failure(s)" % failures)
	app.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

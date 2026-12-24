extends Node3D
class_name SpyWorld

## Procedural 2.5D world.  All coordinates and collision rectangles come from
## GameRules, so the Godot map and the original prototype share one source of truth.

signal interact_requested(interactable_id: String)
signal zone_changed(zone: String, x: float, z: float)
signal player_moved(x: float, z: float)
signal footstep(surface: String)
signal dialogue_break_requested

const Rules = preload("res://scripts/game_rules.gd")
const Data = preload("res://scripts/game_data.gd")

var game_state: Dictionary = {}
var phase := "title"
var modal_blocking := false
var sketch_mode := false
var active_scene_id := "district"
var active_zone := "street"
var camera: Camera3D
var world_environment: WorldEnvironment
var world_root: Node3D
var player_rig: Node3D
var companion_rig: Node3D
var player_pos := Vector3(-12, 0, 24)
var companion_pos := Vector3(-13.6, 0, 25)
var player_yaw := 0.5
var companion_yaw := 0.5
var click_target: Variant = null
var pending_interact_id := ""
var hovered_interactable_id := ""
var camera_distance := 1.0
var wheel_zoom := 1.0
var ink_intensity := "standard"
var original_materials: Dictionary = {}
var sketch_material: StandardMaterial3D
var sketch_dark_material: StandardMaterial3D
var active_interactable_id := ""
var active_pose := "none"
var active_target_pos := Vector3.ZERO
var companion_prone := false
var is_finale_sofa := false
var s_prone_state := "following"
var s_prone_progress := 0.0
var move_emit_accum := 0.0
var step_accum := 0.0
var anim_time := 0.0
var gesture_timer := 0.0
var gesture_speaker := "other"
var marker_nodes: Dictionary = {}
var marker_defs: Array = []
var fan_rig: Node3D
var clock_hand: Node3D
var lamp_lights: Array = []
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 1989
	camera = Camera3D.new()
	camera.name = "ObliqueCamera"
	camera.fov = 35.0
	camera.near = 0.1
	camera.far = 220.0
	add_child(camera)
	camera.current = true
	_build_lighting()
	player_rig = _make_character("L")
	player_rig.name = "L"
	add_child(player_rig)
	companion_rig = _make_character("S")
	companion_rig.name = "S"
	add_child(companion_rig)
	load_scene("district", false)

func _build_lighting() -> void:
	world_environment = WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("171714")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b8c4cf")
	environment.ambient_light_energy = 0.72
	world_environment.environment = environment
	add_child(world_environment)
	var key_light := DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.light_color = Color("ffe0b0")
	key_light.light_energy = 1.15
	key_light.rotation_degrees = Vector3(-48, -28, 0)
	add_child(key_light)
	var rim_light := DirectionalLight3D.new()
	rim_light.name = "RimLight"
	rim_light.light_color = Color("8fb7d0")
	rim_light.light_energy = 0.48
	rim_light.rotation_degrees = Vector3(-25, 145, 0)
	add_child(rim_light)

func _material(color: Color, roughness: float = 0.86, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, roughness: float = 0.86, metallic: float = 0.0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(color, roughness, metallic)
	instance.position = pos
	instance.rotation = rot
	parent.add_child(instance)
	return instance

func _cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, rot: Vector3 = Vector3.ZERO, sides: int = 12) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(color, 0.78, 0.08)
	instance.position = pos
	instance.rotation = rot
	parent.add_child(instance)
	return instance

func _sphere(parent: Node3D, pos: Vector3, radius: float, color: Color, scale_value: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(color, 0.8)
	instance.position = pos
	instance.scale = scale_value
	parent.add_child(instance)
	return instance

func _omni(parent: Node3D, pos: Vector3, color: Color, energy: float = 0.8, range_value: float = 8.0) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_value
	parent.add_child(light)
	lamp_lights.append(light)
	return light

func _make_character(role: String) -> Node3D:
	var root := Node3D.new()
	var is_l := role == "L"
	var coat := Color("4b4b45") if is_l else Color("596b65")
	var trousers := Color("292a29")
	var skin := Color("c9a98c")
	var height_scale := 1.09 if is_l else 1.0
	# Legs and boots.
	for side in [-1.0, 1.0]:
		_box(root, Vector3(0.12 * side, 0.34 * height_scale, 0), Vector3(0.14, 0.62 * height_scale, 0.16), trousers)
		_box(root, Vector3(0.12 * side, 0.07, 0.07), Vector3(0.16, 0.12, 0.28), Color("171716"), Vector3.ZERO, 0.55)
	# Long coat, lapels, belt and satchel.
	_box(root, Vector3(0, 0.93 * height_scale, 0), Vector3(0.46, 0.72 * height_scale, 0.28), coat, Vector3.ZERO, 0.92)
	_box(root, Vector3(0, 0.67 * height_scale, 0.01), Vector3(0.48, 0.12, 0.3), coat.darkened(0.12))
	_box(root, Vector3(0, 0.91 * height_scale, 0.155), Vector3(0.48, 0.055, 0.025), Color("211d19"), Vector3.ZERO, 0.5, 0.25)
	_box(root, Vector3(0.04, 0.91 * height_scale, 0.17), Vector3(0.065, 0.055, 0.025), Color("b08e51"), Vector3.ZERO, 0.35, 0.65)
	for side in [-1.0, 1.0]:
		_box(root, Vector3(0.13 * side, 1.16 * height_scale, 0.16), Vector3(0.09, 0.28 * height_scale, 0.025), coat.lightened(0.12), Vector3(0, 0, -0.22 * side))
		_box(root, Vector3(0.29 * side, 0.98 * height_scale, 0), Vector3(0.13, 0.55 * height_scale, 0.15), coat)
		_sphere(root, Vector3(0.29 * side, 0.67 * height_scale, 0.02), 0.065, skin)
	_box(root, Vector3(-0.28, 0.89 * height_scale, -0.02), Vector3(0.13, 0.3, 0.25), Color("302921"))
	# Head, hair, nose and glasses.
	_cylinder(root, Vector3(0, 1.35 * height_scale, 0), 0.075, 0.14, skin)
	_sphere(root, Vector3(0, 1.55 * height_scale, 0), 0.155, skin, Vector3(0.92, 1.08, 0.94))
	_sphere(root, Vector3(0, 1.64 * height_scale, -0.015), 0.16, Color("24211e"), Vector3(1.0, 0.55, 1.0))
	_box(root, Vector3(0, 1.53 * height_scale, 0.145), Vector3(0.035, 0.055, 0.055), skin)
	if is_l:
		for side in [-1.0, 1.0]:
			_cylinder(root, Vector3(0.065 * side, 1.57 * height_scale, 0.145), 0.035, 0.008, Color("1b1b19"), Vector3(PI * 0.5, 0, 0), 12)
		_box(root, Vector3(0, 1.57 * height_scale, 0.15), Vector3(0.035, 0.008, 0.008), Color("1b1b19"))
	else:
		_box(root, Vector3(0.08, 1.48 * height_scale, 0.15), Vector3(0.018, 0.018, 0.012), Color("b54b3e"))
	root.set_meta("role", role)
	return root

func _make_npc(definition: Dictionary) -> Node3D:
	var id := str(definition.get("id", ""))
	var role := "npc"
	var root := _make_character(role)
	var coat := Color("6b5b4c")
	if id.contains("gatekeeper"):
		coat = Color("3d3430")
		root.scale = Vector3(1.18, 1.12, 1.18)
	elif id.contains("landlord"):
		coat = Color("62534a")
	elif id.contains("passerby"):
		coat = Color("665e55")
	# Replace the torso color with a role-specific coat while retaining the silhouette.
	for child in root.get_children():
		if child is MeshInstance3D and child.position.y > 0.6 and child.position.y < 1.3:
			var material := StandardMaterial3D.new()
			material.albedo_color = coat
			material.roughness = 0.9
			child.material_override = material
	if id.contains("gatekeeper"):
		_cylinder(root, Vector3(0, 1.78, 0), 0.22, 0.08, Color("211d1a"), Vector3.ZERO, 12)
	return root

func load_scene(scene_id: String, finale: bool = false, spawn_override: Variant = null) -> void:
	_restore_materials()
	original_materials.clear()
	active_scene_id = scene_id
	is_finale_sofa = scene_id == "district" and finale
	active_interactable_id = ""
	active_pose = "none"
	active_target_pos = Vector3.ZERO
	if world_root != null:
		remove_child(world_root)
		world_root.queue_free()
	world_root = Node3D.new()
	world_root.name = "Scene_" + scene_id
	add_child(world_root)
	marker_nodes.clear()
	marker_defs.clear()
	fan_rig = null
	clock_hand = null
	lamp_lights.clear()
	var bounds: Dictionary = Rules.SCENE_BOUNDS.get(scene_id, Rules.SCENE_BOUNDS["district"])
	var spawn := Vector2(float(bounds.get("spawn_x", -12)), float(bounds.get("spawn_z", 24)))
	if spawn_override is Vector2:
		spawn = spawn_override
	elif spawn_override is Dictionary:
		spawn = Vector2(float(spawn_override.get("x", spawn.x)), float(spawn_override.get("z", spawn.y)))
	var clamped_spawn: Dictionary = Rules.clamp_to_walk_bounds(scene_id, spawn.x, spawn.y, spawn.x, spawn.y)
	player_pos = Vector3(float(clamped_spawn["x"]), 0, float(clamped_spawn["z"]))
	companion_pos = player_pos + Vector3(-1.2, 0, 0.8)
	click_target = null
	pending_interact_id = ""
	active_zone = Rules.detect_district_zone(scene_id, player_pos.x, player_pos.z)
	match scene_id:
		"rental":
			_build_rental()
		"house":
			_build_house()
		_:
			_build_district(finale)
	_refresh_markers()
	_sync_companion_for_zone(active_zone, true)
	_apply_sketch_materials()
	player_rig.position = player_pos
	companion_rig.position = companion_pos
	_update_camera(1.0, true)

func _sync_companion_for_zone(zone: String, snap_near_player: bool = true) -> void:
	if active_scene_id == "house":
		companion_rig.visible = false
		s_prone_state = "following"
		s_prone_progress = 0.0
		companion_prone = false
		return
	companion_rig.visible = true
	if active_scene_id == "rental":
		s_prone_state = "following"
		s_prone_progress = 0.0
		companion_prone = false
		companion_pos = Vector3(-0.4, 0.02, 2.2)
		companion_yaw = -2.35
		companion_rig.position = companion_pos
		companion_rig.rotation.y = companion_yaw
		return
	if zone == "village" and is_finale_sofa:
		s_prone_state = "following"
		s_prone_progress = 0.0
		companion_prone = false
		companion_pos = Vector3(15.2, 0.08, -35.2)
		companion_yaw = 1.2
		companion_rig.position = companion_pos
		companion_rig.rotation.y = companion_yaw
		return
	if zone != "village":
		s_prone_state = "following"
		s_prone_progress = 0.0
	var distance := Vector2(companion_pos.x - player_pos.x, companion_pos.z - player_pos.z).length()
	if snap_near_player or distance > 10.0:
		companion_pos = player_pos + Vector3(-1.35, 0, 0.85)
		companion_yaw = player_yaw
		companion_rig.position = companion_pos
		companion_rig.rotation.y = companion_yaw
	companion_prone = s_prone_state != "following"

func _build_rental() -> void:
	var root := world_root
	_box(root, Vector3(0, -0.12, 0), Vector3(11.2, 0.24, 8.6), Color("51483d"))
	_box(root, Vector3(0, 1.5, -4.25), Vector3(11.2, 3.0, 0.18), Color("716658"))
	_box(root, Vector3(-5.5, 1.5, 0), Vector3(0.18, 3.0, 8.5), Color("625a50"))
	_box(root, Vector3(5.5, 1.5, 0), Vector3(0.18, 3.0, 8.5), Color("625a50"))
	# Hoarder's newspaper and cardboard mountain.
	for i in range(28):
		var x := -4.7 + float(i % 6) * 0.42 + rng.randf_range(-0.12, 0.12)
		var z := -3.7 + (float(i) / 6.0) * 0.38
		var y := 0.18 + (float(i) / 6.0) * 0.22
		_box(root, Vector3(x, y, z), Vector3(0.62, 0.16, 0.48), Color("b7aa8e").darkened(float(i % 4) * 0.06), Vector3(0, rng.randf_range(-0.3, 0.3), rng.randf_range(-0.12, 0.12)))
	for i in range(7):
		_box(root, Vector3(-4.4 + i * 0.35, 1.65 + (i % 2) * 0.25, -2.7), Vector3(0.55, 0.32, 0.5), Color("8b6545"), Vector3(0, i * 0.4, 0.08))
	# Narrow bed and crates on the east wall.
	_box(root, Vector3(4.0, 0.32, -2.1), Vector3(2.1, 0.35, 3.0), Color("493c32"))
	_box(root, Vector3(4.0, 0.58, -2.1), Vector3(1.85, 0.18, 2.7), Color("8c806c"))
	for i in range(5):
		_box(root, Vector3(3.2 + (i % 2) * 0.7, 0.28 + floori(float(i) / 2.0) * 0.45, 0.1 + (i % 3) * 0.45), Vector3(0.62, 0.42, 0.58), Color("826044"), Vector3(0, i * 0.3, 0))
	# Center stool and box pile.
	_cylinder(root, Vector3(0.1, 0.38, 0.1), 0.32, 0.76, Color("5c4634"), Vector3.ZERO, 8)
	_box(root, Vector3(0.1, 0.82, 0.1), Vector3(0.72, 0.1, 0.62), Color("8b6a48"))
	# Wall telephone, wires, door and a weak warm bulb.
	_box(root, Vector3(-5.35, 1.55, 0.2), Vector3(0.18, 0.62, 0.42), Color("272724"), Vector3.ZERO, 0.5, 0.25)
	_cylinder(root, Vector3(-5.18, 1.55, 0.2), 0.12, 0.12, Color("1c1c1a"), Vector3(0, 0, PI * 0.5), 12)
	_box(root, Vector3(5.35, 1.25, 3.1), Vector3(0.16, 2.5, 1.25), Color("393b38"), Vector3.ZERO, 0.55, 0.35)
	_box(root, Vector3(5.23, 1.25, 3.1), Vector3(0.05, 0.08, 0.08), Color("c29b57"), Vector3.ZERO, 0.3, 0.7)
	_omni(root, Vector3(-1.5, 2.65, 0.5), Color("ffd18a"), 0.85, 8.0)
	_cylinder(root, Vector3(-1.5, 2.85, 0.5), 0.18, 0.12, Color("f2d49a"), Vector3.ZERO, 12)
	# A few bottles and papers make the room feel inhabited.
	for i in range(12):
		_cylinder(root, Vector3(-4.5 + rng.randf_range(0, 1.5), 0.22, -1.4 + rng.randf_range(0, 1.2)), 0.07, 0.38, Color("66756b"), Vector3.ZERO, 8)
	# NPCs at their authored positions.
	for definition in Data.get_list("interactables"):
		if str(definition.get("scene", "")) == "rental" and str(definition.get("kind", "")) == "person" and str(definition.get("id", "")) != "rental_s":
			var npc := _make_npc(definition)
			npc.position = Vector3(float(definition.get("x", 0)), 0, float(definition.get("z", 0)))
			npc.rotation.y = PI
			root.add_child(npc)

func _build_house() -> void:
	var root := world_root
	_box(root, Vector3(0, -0.12, 0), Vector3(14.6, 0.24, 9.8), Color("5b554b"))
	_box(root, Vector3(0, 1.6, -4.85), Vector3(14.6, 3.2, 0.18), Color("77716a"))
	_box(root, Vector3(-7.3, 1.6, 0), Vector3(0.18, 3.2, 9.7), Color("68635c"))
	_box(root, Vector3(7.3, 1.6, 0), Vector3(0.18, 3.2, 9.7), Color("68635c"))
	# Sparse furniture: the emptiness is intentional.
	_box(root, Vector3(-0.1, 0.42, 0.1), Vector3(3.0, 0.65, 1.25), Color("4b3830"))
	_box(root, Vector3(-0.1, 0.82, -0.35), Vector3(3.0, 0.65, 0.25), Color("5c4136"))
	for side in [-1.0, 1.0]:
		_box(root, Vector3(-0.1 + side * 1.35, 0.65, 0.1), Vector3(0.25, 0.85, 1.25), Color("5c4136"))
	_box(root, Vector3(3.35, 0.55, 1.4), Vector3(2.0, 0.18, 1.25), Color("6e5139"))
	for x in [2.55, 4.15]:
		for z in [0.9, 1.9]:
			_box(root, Vector3(x, 0.26, z), Vector3(0.12, 0.52, 0.12), Color("3d3028"))
	_box(root, Vector3(3.35, 0.68, 1.4), Vector3(0.48, 0.06, 0.62), Color("1e2221"), Vector3(0, 0.2, 0))
	# Wall clock with moving hands.
	_cylinder(root, Vector3(-4.2, 2.35, -4.68), 0.48, 0.12, Color("b7ad96"), Vector3(PI * 0.5, 0, 0), 24)
	_cylinder(root, Vector3(-4.2, 2.35, -4.59), 0.39, 0.02, Color("e0d7c2"), Vector3(PI * 0.5, 0, 0), 24)
	clock_hand = Node3D.new()
	clock_hand.position = Vector3(-4.2, 2.35, -4.54)
	root.add_child(clock_hand)
	_box(clock_hand, Vector3(0, 0.13, 0), Vector3(0.025, 0.28, 0.02), Color("25231f"))
	_box(clock_hand, Vector3(0.11, 0, 0), Vector3(0.24, 0.025, 0.02), Color("25231f"))
	# Black fan, with a separate rotating rig.
	_cylinder(root, Vector3(-2.7, 2.55, -4.55), 0.18, 0.18, Color("252725"), Vector3(PI * 0.5, 0, 0), 16)
	fan_rig = Node3D.new()
	fan_rig.position = Vector3(-2.7, 2.55, -4.35)
	root.add_child(fan_rig)
	for i in range(4):
		_box(fan_rig, Vector3(0, 0, 0), Vector3(0.16, 0.72, 0.035), Color("1d201f"), Vector3(0, 0, i * PI * 0.5))
	# Landline and its dangling wire.
	_box(root, Vector3(-1.4, 0.72, -4.35), Vector3(0.58, 0.28, 0.42), Color("292b28"), Vector3.ZERO, 0.5, 0.2)
	_cylinder(root, Vector3(-1.4, 0.93, -4.35), 0.09, 0.5, Color("1c1e1c"), Vector3(0, 0, PI * 0.5), 10)
	for i in range(8):
		_cylinder(root, Vector3(-1.4 + sin(i * 0.8) * 0.25, 0.5 - i * 0.055, -4.1), 0.018, 0.18, Color("171916"), Vector3(0, 0, 0.4), 6)
	# Window frame and door.
	_box(root, Vector3(4.0, 1.8, -4.7), Vector3(2.0, 1.65, 0.12), Color("282d2c"))
	_box(root, Vector3(4.0, 1.8, -4.61), Vector3(1.65, 1.3, 0.03), Color("71838a"))
	_box(root, Vector3(4.0, 1.8, -4.56), Vector3(0.06, 1.35, 0.04), Color("272b29"))
	_box(root, Vector3(-6.95, 1.25, 3.6), Vector3(0.16, 2.5, 1.3), Color("343936"), Vector3.ZERO, 0.55, 0.35)
	_omni(root, Vector3(0, 2.8, 1.0), Color("d7e1df"), 0.55, 10.0)

func _build_district(finale: bool) -> void:
	var root := world_root
	# Continuous ground and three visual bands: street, scrub/rail, village.
	_box(root, Vector3(0, -0.18, -15), Vector3(90, 0.35, 90), Color("4c4b45"))
	_box(root, Vector3(0, 0.01, 15), Vector3(86, 0.08, 25), Color("68645b"))
	_box(root, Vector3(0, 0.015, -12), Vector3(86, 0.08, 30), Color("5c6250"))
	_box(root, Vector3(0, 0.02, -43), Vector3(86, 0.08, 30), Color("65665f"))
	# Pavement seams and road markings.
	for x in range(-40, 41, 4):
		_box(root, Vector3(x, 0.07, 15), Vector3(0.035, 0.02, 24), Color("77736a"))
	for z in range(-54, 27, 4):
		_box(root, Vector3(0, 0.07, z), Vector3(84, 0.02, 0.035), Color("77736a"))
	for x in range(-36, 37, 8):
		_box(root, Vector3(x, 0.09, 16), Vector3(3.2, 0.025, 0.12), Color("c1b28a"))
	# North-side commercial buildings, with alleys left open for walking.
	_build_shop(root, -8.5, 5.2, 10.5, 5.8, Color("706b61"), "KANCELAR 04")
	_build_shop(root, 6.5, 5.2, 10.6, 7.0, Color("625f59"), "OBVOD IV")
	_build_shop(root, 24.5, 5.2, 11.6, 6.2, Color("77716a"), "HOTEL")
	# Overpass piers and deck; the space between piers remains walkable.
	for x in [-39.0, -24.5]:
		for z in [7.5, -4.5]:
			_box(root, Vector3(x, 3.0, z), Vector3(4.6, 6.0, 3.8), Color("77776f"))
			_box(root, Vector3(x, 0.25, z), Vector3(5.0, 0.5, 4.2), Color("5c5d58"))
	_box(root, Vector3(-31.7, 6.2, 1.5), Vector3(31.0, 0.8, 5.0), Color("85847b"))
	_box(root, Vector3(-31.7, 5.65, 1.5), Vector3(30.0, 0.18, 4.4), Color("55564f"))
	for x in range(-44, -18, 3):
		_box(root, Vector3(x, 6.7, -0.9), Vector3(0.12, 0.8, 0.12), Color("494b47"))
	# Superior's house exterior.
	_box(root, Vector3(-39.1, 2.4, -24), Vector3(6.7, 4.8, 9.0), Color("69675f"))
	_box(root, Vector3(-35.7, 1.3, -20.5), Vector3(0.18, 2.6, 1.4), Color("303633"), Vector3.ZERO, 0.5, 0.4)
	for z in [-26.0, -22.0]:
		_box(root, Vector3(-35.72, 2.6, z), Vector3(0.05, 1.0, 1.25), Color("87999a"))
	# Street furniture and stalls.
	for pos in [Vector3(-16.5, 0, 21), Vector3(-8.5, 0, 9), Vector3(15.5, 0, 18), Vector3(4.5, 0, 22)]:
		_cylinder(root, pos + Vector3(0, 1.5, 0), 0.07, 3.0, Color("3c403e"), Vector3.ZERO, 8)
		_box(root, pos + Vector3(0, 3.0, 0), Vector3(0.7, 0.12, 0.35), Color("34403e"))
	_build_stall(root, Vector3(15.5, 0, 18), Color("7d4c3e"))
	_build_car(root, Vector3(-5.5, 0, 18), Color("5c6662"))
	_build_car(root, Vector3(25.0, 0, 20), Color("6c5145"))
	# Bus stop sign and loose red bricks.
	_box(root, Vector3(-16.5, 2.7, 21), Vector3(0.75, 0.5, 0.08), Color("b5aa8e"))
	for i in range(9):
		_box(root, Vector3(-7.5 + (i % 3) * 0.55, 0.12, 24.0 + floori(float(i) / 3.0) * 0.55), Vector3(0.48, 0.12, 0.42), Color("824c3e"), Vector3(0, i * 0.17, 0.04))
	# Scrubland brambles and reeds.  Paths at x=-2 and x=15.5 stay readable.
	for i in range(155):
		var x := rng.randf_range(-18.0, 32.0)
		var z := rng.randf_range(-26.0, 2.0)
		if absf(x + 2.0) < 1.6 or absf(x - 15.5) < 1.6:
			continue
		var height := rng.randf_range(0.5, 1.65)
		var color := Color("59634b").lightened(rng.randf_range(0, 0.16))
		_cylinder(root, Vector3(x, height * 0.5, z), 0.025, height, color, Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15)), 5)
		if i % 3 == 0:
			_sphere(root, Vector3(x, height, z), 0.18, Color("48543f"), Vector3(1.4, 0.7, 1.0))
	# Rusted signal box.
	_box(root, Vector3(8.2, 0.65, -7.8), Vector3(0.75, 1.3, 0.55), Color("6e5140"), Vector3.ZERO, 0.65, 0.35)
	_box(root, Vector3(8.2, 0.9, -7.48), Vector3(0.42, 0.32, 0.04), Color("b08a52"), Vector3.ZERO, 0.4, 0.5)
	# Fence segments with three authored openings.
	for segment in [Vector2(-8.6, 8.8), Vector2(6.7, 12.6), Vector2(30.5, 25.0)]:
		var center_x: float = segment.x
		var width: float = segment.y
		for x in range(int(center_x - width * 0.5), int(center_x + width * 0.5) + 1, 2):
			_cylinder(root, Vector3(x, 0.85, -12.5), 0.045, 1.7, Color("3f5548"), Vector3.ZERO, 6)
		for y in [0.35, 0.85, 1.35]:
			_box(root, Vector3(center_x, y, -12.5), Vector3(width, 0.025, 0.025), Color("4c6652"))
	# Railway ballast, sleepers and rails.
	_box(root, Vector3(-2, 0.12, -16), Vector3(74, 0.22, 5.0), Color("77776c"))
	for x in range(-38, 35, 2):
		_box(root, Vector3(x, 0.28, -16), Vector3(0.18, 0.12, 4.5), Color("4b4035"))
	for z in [-17.0, -15.0]:
		_box(root, Vector3(-2, 0.42, z), Vector3(76, 0.09, 0.09), Color("343a38"), Vector3.ZERO, 0.35, 0.7)
	# Railway crossing barrier.
	_cylinder(root, Vector3(-17, 0.85, -13.5), 0.09, 1.7, Color("3c403d"), Vector3.ZERO, 8)
	_box(root, Vector3(-17, 1.55, -13.5), Vector3(4.0, 0.16, 0.16), Color("c1a04f"), Vector3(0, 0, 0.08))
	# Village houses and green factory glass.
	for x in [7.0, 18.0, 28.0]:
		_box(root, Vector3(x, 1.7, -48), Vector3(8.0, 3.4, 8.0), Color("676b65"))
		for wx in [-2.2, 0.0, 2.2]:
			_box(root, Vector3(x + wx, 2.0, -43.95), Vector3(1.25, 1.15, 0.06), Color("527b78"), Vector3.ZERO, 0.25, 0.25)
	_box(root, Vector3(23, 2.8, -56.5), Vector3(14, 5.6, 3.0), Color("5c6560"))
	# Gatekeeper's post and sofa.
	_box(root, Vector3(17.5, 0.35, -35.5), Vector3(3.2, 0.55, 1.4), Color("633b36"))
	_box(root, Vector3(17.5, 0.85, -36.0), Vector3(3.2, 0.8, 0.25), Color("74443c"))
	_cylinder(root, Vector3(17.5, 0.4, -34.4), 0.32, 0.8, Color("4a3c32"), Vector3.ZERO, 8)
	# Sunken courtyard on the east side, with a raised ledge.
	_box(root, Vector3(38.5, -1.8, -43), Vector3(10.0, 0.3, 22.0), Color("4e5552"))
	for z in [-34.0, -52.0]:
		_box(root, Vector3(38.5, -0.6, z), Vector3(10.0, 2.4, 0.25), Color("8a8b80"))
	_box(root, Vector3(33.3, 0.6, -43), Vector3(0.35, 1.2, 22.0), Color("92938a"))
	# S peering over the ledge.
	var s_npc := _make_character("S")
	s_npc.position = Vector3(31.0, 0.2, -43.0)
	s_npc.rotation.y = -PI * 0.5
	root.add_child(s_npc)
	# A few trees and lamps break up the large continuous map.
	for pos in [Vector3(-20, 0, 18), Vector3(29, 0, 12), Vector3(-15, 0, -31), Vector3(29, 0, -29)]:
		_build_tree(root, pos)
	for pos in [Vector3(-20, 0, 10), Vector3(12, 0, 8), Vector3(-20, 0, -28), Vector3(14, 0, -31)]:
		_cylinder(root, pos + Vector3(0, 2.8, 0), 0.08, 5.6, Color("353b39"), Vector3.ZERO, 8)
		_box(root, pos + Vector3(0, 5.5, 0), Vector3(0.65, 0.16, 0.4), Color("d1b77b"))
		_omni(root, pos + Vector3(0, 5.2, 0), Color("f2c77e"), 0.42, 8.0)
	if finale:
		_box(root, Vector3(17.5, 0.08, -35.5), Vector3(4.0, 0.04, 2.0), Color("a34b3d"))
		_omni(root, Vector3(17.5, 2.0, -35.5), Color("d76b55"), 0.8, 7.0)

func _build_shop(root: Node3D, x: float, z: float, width: float, height: float, color: Color, sign_text: String) -> void:
	_box(root, Vector3(x, height * 0.5, z), Vector3(width, height, 4.4), color)
	_box(root, Vector3(x, 0.35, z - 2.25), Vector3(width * 0.85, 0.7, 0.12), Color("353a38"))
	for wx in [-width * 0.28, 0.0, width * 0.28]:
		_box(root, Vector3(x + wx, height * 0.58, z - 2.23), Vector3(width * 0.18, height * 0.28, 0.06), Color("82999a"), Vector3.ZERO, 0.25, 0.2)
	# English signage stays readable even without a font asset in the 3D scene.
	var label := Label3D.new()
	label.text = sign_text
	label.font_size = 42
	label.pixel_size = 0.006
	label.modulate = Color("d7c9a7")
	label.position = Vector3(x, height * 0.82, z - 2.28)
	root.add_child(label)

func _build_stall(root: Node3D, pos: Vector3, awning: Color) -> void:
	for x in [-1.5, 1.5]:
		for z in [-0.8, 0.8]:
			_cylinder(root, pos + Vector3(x, 1.15, z), 0.045, 2.3, Color("3c403e"), Vector3.ZERO, 6)
	_box(root, pos + Vector3(0, 2.3, 0), Vector3(3.6, 0.1, 2.2), awning, Vector3(0.08, 0, 0))
	_box(root, pos + Vector3(0, 0.65, 0), Vector3(3.1, 0.75, 1.1), Color("6f553b"))
	for i in range(3):
		_box(root, pos + Vector3(-1.0 + i, 0.25, 1.0), Vector3(0.72, 0.42, 0.55), Color("826044"), Vector3(0, i * 0.2, 0))
	_omni(root, pos + Vector3(0, 1.9, 0), Color("ffd08a"), 0.35, 4.0)

func _build_car(root: Node3D, pos: Vector3, paint: Color) -> void:
	_box(root, pos + Vector3(0, 0.55, 0), Vector3(4.1, 0.65, 1.7), paint, Vector3.ZERO, 0.5, 0.25)
	_box(root, pos + Vector3(0, 1.0, 0), Vector3(2.1, 0.55, 1.5), paint, Vector3.ZERO, 0.45, 0.25)
	_box(root, pos + Vector3(0, 1.03, 0), Vector3(1.9, 0.38, 1.54), Color("344a50"), Vector3.ZERO, 0.2, 0.35)
	for x in [-1.35, 1.35]:
		for z in [-0.83, 0.83]:
			_cylinder(root, pos + Vector3(x, 0.35, z), 0.31, 0.18, Color("191b1a"), Vector3(PI * 0.5, 0, 0), 12)

func _build_tree(root: Node3D, pos: Vector3) -> void:
	_cylinder(root, pos + Vector3(0, 1.5, 0), 0.16, 3.0, Color("51483a"), Vector3.ZERO, 8)
	for offset in [Vector3(-0.45, 3.0, 0), Vector3(0.4, 3.35, 0.1), Vector3(0, 3.8, -0.2)]:
		_sphere(root, pos + offset, 0.85, Color("46533f"), Vector3(1.0, 0.8, 1.0))

func _refresh_markers() -> void:
	if world_root == null:
		return
	for old_marker in marker_nodes.values():
		if is_instance_valid(old_marker):
			old_marker.queue_free()
	marker_nodes.clear()
	marker_defs = Rules.get_scene_interactables(game_state, active_scene_id)
	for definition in marker_defs:
		var id := str(definition.get("id", ""))
		var kind := str(definition.get("kind", "object"))
		var color := Color("e8b65d")
		if kind == "portal":
			color = Color("d4583b")
		elif kind == "person":
			color = Color("7cb8a2")
		var y := 1.65
		if kind == "ground":
			y = 0.35
		elif kind == "portal":
			y = 1.25
		var marker := _box(world_root, Vector3(float(definition.get("x", 0)), y, float(definition.get("z", 0))), Vector3(0.18, 0.18, 0.18), color, Vector3(0, PI * 0.25, PI * 0.25), 0.5, 0.15)
		marker.name = "Marker_" + id
		marker_nodes[id] = marker

func _sketch_material(dark: bool = false) -> StandardMaterial3D:
	if dark and sketch_dark_material == null:
		sketch_dark_material = _material(Color("36352f"), 1.0)
	if not dark and sketch_material == null:
		sketch_material = _material(Color("d8d2c4"), 1.0)
	var result := sketch_dark_material if dark else sketch_material
	var ink_multiplier := 0.55 if ink_intensity == "low" else 1.55 if ink_intensity == "bold" else 1.0
	result.albedo_color = (Color("36352f") if dark else Color("d8d2c4")).darkened(0.08 * ink_multiplier)
	return result

func _apply_sketch_materials() -> void:
	if world_environment != null and world_environment.environment != null:
		world_environment.environment.background_color = Color("f0ede4") if sketch_mode else Color("171714")
	if sketch_mode:
		_swap_materials(world_root)
		_swap_materials(player_rig)
		_swap_materials(companion_rig)
	else:
		_restore_materials()

func _swap_materials(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		if child is MeshInstance3D and not str(child.name).begins_with("Marker_"):
			var mesh_instance := child as MeshInstance3D
			var id := mesh_instance.get_instance_id()
			if not original_materials.has(id):
				original_materials[id] = mesh_instance.material_override
			var dark := mesh_instance is MeshInstance3D and mesh_instance.mesh is PrismMesh
			mesh_instance.material_override = _sketch_material(dark)
		_swap_materials(child)

func _restore_materials() -> void:
	for node in [world_root, player_rig, companion_rig]:
		_restore_node_materials(node)

func _restore_node_materials(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		if child is MeshInstance3D:
			var mesh_instance := child as MeshInstance3D
			var id := mesh_instance.get_instance_id()
			if original_materials.has(id):
				mesh_instance.material_override = original_materials[id]
		_restore_node_materials(child)

func set_active_interaction(interactable_id: String) -> void:
	active_interactable_id = interactable_id
	active_pose = "none"
	active_target_pos = Vector3.ZERO
	if interactable_id == "":
		return
	for definition in marker_defs:
		if str(definition.get("id", "")) == interactable_id:
			active_target_pos = Vector3(float(definition.get("x", 0)), 0, float(definition.get("z", 0)))
			break
	if interactable_id == "partner_s":
		active_target_pos = companion_pos
	if interactable_id == "s_peering_wall" and active_scene_id == "district" and not is_finale_sofa and s_prone_state == "following":
		s_prone_state = "walking_to_ledge"
	if interactable_id == "rental_phone":
		active_target_pos = Vector3(-5.25, 0, 0.2)
	elif interactable_id == "house_landline_phone":
		active_target_pos = Vector3(-1.4, 0, -4.6)
	elif interactable_id == "s_peering_wall":
		active_target_pos = Vector3(33.2, 0, -43.0)
	match interactable_id:
		"loose_bricks_spot", "back_narrow_path", "bridge_underpass_camp", "rental_hoard":
			active_pose = "crouch_ground"
		"house_notebook_table":
			active_pose = "inspect_notebook"
		"house_sofa":
			active_pose = "sit_sofa"
		"s_peering_wall":
			active_pose = "peer_ledge"
		"rental_phone", "house_landline_phone":
			active_pose = "use_phone"
		"partner_s", "rental_s", "rental_landlord", "passerby_survey", "gatekeeper_post", "bus_stop_pole", "street_stalls":
			active_pose = "lean_talk"
		_:
			active_pose = "inspect_wall"

func set_game_state(value: Dictionary) -> void:
	var old_marker_ids: Array = []
	for definition in marker_defs:
		old_marker_ids.append(str(definition.get("id", "")))
	var old_sketch_mode := sketch_mode
	game_state = value
	sketch_mode = bool(value.get("sketch_mode", false))
	if world_root != null:
		var next_marker_ids: Array = []
		for definition in Rules.get_scene_interactables(game_state, active_scene_id):
			next_marker_ids.append(str(definition.get("id", "")))
		# Dialogue, inventory and transcript updates do not change the 3D scene.
		# Avoid destroying and recreating hundreds of render nodes on every click.
		if old_marker_ids != next_marker_ids or old_sketch_mode != sketch_mode:
			_refresh_markers()
		if old_sketch_mode != sketch_mode:
			_apply_sketch_materials()

func set_phase(value: String) -> void:
	phase = value
	if phase != "playing":
		click_target = null

func set_modal_blocking(value: bool) -> void:
	modal_blocking = value
	if modal_blocking:
		click_target = null

func set_sketch_mode(value: bool) -> void:
	sketch_mode = value
	game_state["sketch_mode"] = value
	_refresh_markers()
	_apply_sketch_materials()

func set_settings(value: Dictionary) -> void:
	camera_distance = float(value.get("camera_distance", 1.0))
	ink_intensity = str(value.get("ink_intensity", "standard"))
	_apply_sketch_materials()

func get_player_position() -> Vector2:
	return Vector2(player_pos.x, player_pos.z)

func teleport_player(x: float, z: float) -> void:
	var clamped: Dictionary = Rules.clamp_to_walk_bounds(active_scene_id, x, z, x, z)
	var target_x := float(clamped["x"])
	var target_z := float(clamped["z"])
	player_pos = Vector3(target_x, 0, target_z)
	click_target = null
	pending_interact_id = ""
	active_interactable_id = ""
	active_pose = "none"
	var next_zone := Rules.detect_district_zone(active_scene_id, target_x, target_z)
	_sync_companion_for_zone(next_zone, true)
	active_zone = next_zone
	player_rig.position = player_pos
	companion_rig.position = companion_pos
	_update_camera(1.0, true)
	zone_changed.emit(active_zone, target_x, target_z)
	player_moved.emit(target_x, target_z)

func walk_to_and_interact(interactable_id: String) -> void:
	if active_interactable_id != "" and active_interactable_id != interactable_id:
		_break_dialogue_for_movement()
	if interactable_id == "partner_s" and active_zone == "village" and (is_finale_sofa or s_prone_state != "following"):
		return
	for definition in marker_defs:
		if str(definition.get("id", "")) != interactable_id:
			continue
		var target_x := float(definition.get("x", player_pos.x))
		var target_z := float(definition.get("z", player_pos.z))
		var stop_distance := 1.25
		match interactable_id:
			"house_notebook_table":
				target_x = 2.42
				target_z = 1.38
				stop_distance = 0.55
			"house_sofa":
				target_x = -0.2
				target_z = 0.44
				stop_distance = 0.55
			"house_landline_phone":
				target_x = -1.4
				target_z = -3.75
				stop_distance = 0.6
			"rental_phone":
				target_x = -4.42
				target_z = 0.2
				stop_distance = 0.6
			"rental_landlord":
				target_x = 0.55
				target_z = -0.85
				stop_distance = 0.8
			"s_peering_wall":
				target_x = 29.85
				target_z = -43.0
				stop_distance = 0.65
				if active_scene_id == "district" and not is_finale_sofa and s_prone_state == "following":
					s_prone_state = "walking_to_ledge"
			"gatekeeper_post":
				target_x = 17.4
				target_z = -33.35
				stop_distance = 0.7
			"loose_bricks_spot":
				stop_distance = 1.0
			"partner_s":
				target_x = companion_pos.x
				target_z = companion_pos.z
		var distance := Vector2(player_pos.x - target_x, player_pos.z - target_z).length()
		if distance <= stop_distance + 0.35:
			pending_interact_id = ""
			click_target = null
			interact_requested.emit(interactable_id)
		else:
			pending_interact_id = interactable_id
			click_target = Vector2(target_x, target_z)
		return

func interact_nearest() -> void:
	var id := get_nearest_interactable()
	if id != "":
		interact_requested.emit(id)

func get_nearest_interactable() -> String:
	var best := ""
	var best_distance := INF
	for marker in get_markers():
		var id := str(marker.get("id", ""))
		var definition: Dictionary = {}
		for item in marker_defs:
			if str(item.get("id", "")) == id:
				definition = item
				break
		if definition.is_empty():
			continue
		var distance := float(marker.get("distance", INF))
		if distance <= float(definition.get("radius", 2.0)) + 0.35 and distance < best_distance:
			best = id
			best_distance = distance
	return best

func get_markers() -> Array:
	var result: Array = []
	var max_range := 24.0 if active_scene_id == "house" or active_scene_id == "rental" else 36.0 if sketch_mode else 24.0
	for definition in marker_defs:
		var id := str(definition.get("id", ""))
		if id == "partner_s" and active_zone == "village" and (is_finale_sofa or s_prone_state != "following"):
			continue
		var marker_x := companion_pos.x if id == "partner_s" else float(definition.get("x", 0))
		var marker_z := companion_pos.z if id == "partner_s" else float(definition.get("z", 0))
		var world_position := Vector3(marker_x, 1.5 if str(definition.get("kind", "")) != "ground" else 0.4, marker_z)
		var distance := Vector2(player_pos.x - marker_x, player_pos.z - marker_z).length()
		if distance > max_range:
			continue
		result.append({
			"id": id,
			"label": str(definition.get("label", id)),
			"sublabel": str(definition.get("sublabel", "")),
			"kind": str(definition.get("kind", "object")),
			"world_position": world_position,
			"distance": distance,
			"hovered": id == hovered_interactable_id,
			"inspected": game_state.get("inspected_ids", []).has(id),
		})
	return result

func trigger_gesture_pulse(speaker: String) -> void:
	gesture_timer = 1.15
	gesture_speaker = speaker

func _unhandled_input(event: InputEvent) -> void:
	if phase != "playing" or modal_blocking:
		return
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		var direction := -0.06 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.06
		wheel_zoom = clampf(wheel_zoom + direction, 0.75, 1.45)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var mouse_position: Vector2 = event.position
		# Marker buttons are also available in the UI; this catches clicks on the
		# sculptural diamond itself when the UI layer is transparent.
		for marker in get_markers():
			if camera.is_position_behind(marker["world_position"]):
				continue
			var screen_position := camera.unproject_position(marker["world_position"])
			if screen_position.distance_to(mouse_position) < 24.0:
				walk_to_and_interact(str(marker["id"]))
				get_viewport().set_input_as_handled()
				return
		var ray_origin := camera.project_ray_origin(mouse_position)
		var ray_direction := camera.project_ray_normal(mouse_position)
		if absf(ray_direction.y) > 0.001:
			var distance := -ray_origin.y / ray_direction.y
			if distance > 0:
				var hit := ray_origin + ray_direction * distance
				click_target = Vector2(hit.x, hit.z)
				pending_interact_id = ""
				get_viewport().set_input_as_handled()

func _break_dialogue_for_movement() -> void:
	if active_interactable_id == "":
		return
	active_interactable_id = ""
	active_pose = "none"
	dialogue_break_requested.emit()

func _interaction_destination(interactable_id: String) -> Vector2:
	for definition in marker_defs:
		if str(definition.get("id", "")) != interactable_id:
			continue
		var target := Vector2(float(definition.get("x", player_pos.x)), float(definition.get("z", player_pos.z)))
		match interactable_id:
			"house_notebook_table":
				target = Vector2(2.42, 1.38)
			"house_sofa":
				target = Vector2(-0.2, 0.44)
			"house_landline_phone":
				target = Vector2(-1.4, -3.75)
			"rental_phone":
				target = Vector2(-4.42, 0.2)
			"rental_landlord":
				target = Vector2(0.55, -0.85)
			"s_peering_wall":
				target = Vector2(29.85, -43.0)
			"gatekeeper_post":
				target = Vector2(17.4, -33.35)
			"partner_s":
				target = Vector2(companion_pos.x, companion_pos.z)
		return target
	return Vector2(player_pos.x, player_pos.z)

func _interaction_stop_distance(interactable_id: String) -> float:
	match interactable_id:
		"house_notebook_table", "house_sofa":
			return 0.55
		"house_landline_phone", "rental_phone":
			return 0.6
		"rental_landlord":
			return 0.8
		"s_peering_wall":
			return 0.65
		"gatekeeper_post":
			return 0.7
		"loose_bricks_spot":
			return 1.0
		_:
			return 1.25

func _process(delta: float) -> void:
	anim_time += delta
	if fan_rig != null:
		fan_rig.rotation.z += delta * 5.0
	if clock_hand != null:
		clock_hand.rotation.z = -anim_time * 0.08
	if gesture_timer > 0:
		gesture_timer = maxf(0, gesture_timer - delta)
	_update_hover()
	if phase == "playing" and not modal_blocking:
		var input_vector := Vector2(
			float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		)
		if input_vector.length() > 0.01:
			_break_dialogue_for_movement()
			click_target = null
			pending_interact_id = ""
			var forward := Vector2(-camera.global_transform.basis.z.x, -camera.global_transform.basis.z.z).normalized()
			var right := Vector2(camera.global_transform.basis.x.x, camera.global_transform.basis.x.z).normalized()
			var direction := (right * input_vector.x + forward * -input_vector.y).normalized()
			_move_player(direction, delta)
		elif click_target is Vector2:
			if pending_interact_id == "partner_s":
				click_target = _interaction_destination(pending_interact_id)
			var target := click_target as Vector2
			var offset := target - Vector2(player_pos.x, player_pos.z)
			var stop_at := _interaction_stop_distance(pending_interact_id) if pending_interact_id != "" else 0.18
			if offset.length() > stop_at:
				_break_dialogue_for_movement()
				_move_player(offset.normalized(), delta)
			else:
				click_target = null
		if pending_interact_id != "":
			var destination := _interaction_destination(pending_interact_id)
			var distance := Vector2(player_pos.x - destination.x, player_pos.z - destination.y).length()
			if distance <= _interaction_stop_distance(pending_interact_id) + 0.35:
				var id := pending_interact_id
				pending_interact_id = ""
				click_target = null
				interact_requested.emit(id)
	_update_companion(delta)
	_update_camera(delta, false)
	_animate_rigs()

func _move_player(direction: Vector2, delta: float) -> void:
	var friction := Rules.get_terrain_friction(active_scene_id, player_pos.x, player_pos.z)
	var speed := 4.2 * float(friction.get("speed_multiplier", 1.0))
	var proposed := Vector3(player_pos.x + direction.x * speed * delta, 0, player_pos.z + direction.y * speed * delta)
	var clamped := Rules.clamp_to_walk_bounds(active_scene_id, proposed.x, proposed.z, player_pos.x, player_pos.z)
	var actual := Vector3(clamped["x"], 0, clamped["z"])
	if actual.distance_to(player_pos) > 0.0001:
		player_pos = actual
		player_yaw = atan2(direction.x, direction.y)
		player_rig.rotation.y = player_yaw
		move_emit_accum += delta
		step_accum += delta
		if move_emit_accum >= 0.12:
			move_emit_accum = 0
			player_moved.emit(player_pos.x, player_pos.z)
		if step_accum >= 0.38:
			step_accum = 0
			footstep.emit(str(friction.get("surface", "concrete")))
			if bool(friction.get("in_brush", false)):
				footstep.emit("brush")
		var zone := Rules.detect_district_zone(active_scene_id, player_pos.x, player_pos.z)
		if zone != active_zone:
			active_zone = zone
			_sync_companion_for_zone(zone, false)
			zone_changed.emit(zone, player_pos.x, player_pos.z)

func _update_companion(delta: float) -> void:
	if not companion_rig.visible:
		return
	if active_scene_id == "rental":
		var look_x := 1.6 if active_interactable_id == "rental_landlord" else player_pos.x
		var look_z := -1.6 if active_interactable_id == "rental_landlord" else player_pos.z
		var look_offset := Vector2(look_x - companion_pos.x, look_z - companion_pos.z)
		if look_offset.length() > 0.15:
			companion_yaw = lerp_angle(companion_yaw, atan2(look_offset.x, look_offset.y), 1.0 - exp(-7.0 * delta))
		return
	if active_scene_id != "district":
		return
	if active_zone == "village" and is_finale_sofa:
		return
	if active_zone == "village" and not is_finale_sofa and s_prone_state == "following":
		if (player_pos.x > 21.5 and player_pos.z < -36.5) or active_interactable_id == "s_peering_wall" or pending_interact_id == "s_peering_wall":
			s_prone_state = "walking_to_ledge"
	if s_prone_state == "walking_to_ledge":
		var ledge := Vector3(31.2, 0.08, -43.0)
		var ledge_offset := Vector2(ledge.x - companion_pos.x, ledge.z - companion_pos.z)
		if ledge_offset.length() <= 0.32:
			companion_pos = ledge
			s_prone_state = "dropping"
			s_prone_progress = 0.0
		else:
			var direction := ledge_offset.normalized()
			companion_pos += Vector3(direction.x, 0, direction.y) * minf(ledge_offset.length(), delta * 5.4)
			companion_yaw = lerp_angle(companion_yaw, atan2(direction.x, direction.y), 1.0 - exp(-11.0 * delta))
		companion_prone = s_prone_state != "following"
		return
	if s_prone_state == "dropping" or s_prone_state == "prone":
		companion_prone = true
		if s_prone_state == "dropping":
			s_prone_progress = minf(1.0, s_prone_progress + delta / 1.35)
			if s_prone_progress >= 1.0:
				s_prone_state = "prone"
		companion_yaw = lerp_angle(companion_yaw, PI * 0.5, 1.0 - exp(-10.0 * delta))
		return
	companion_prone = false
	if active_interactable_id != "":
		return
	var follow := Rules.compute_companion_follow_target(player_pos.x, player_pos.z, player_yaw, companion_pos.x, companion_pos.z, 1.45)
	if bool(follow.get("should_move", false)):
		var target := Vector2(float(follow["target_x"]), float(follow["target_z"]))
		var offset := target - Vector2(companion_pos.x, companion_pos.z)
		if offset.length() > 0.08:
			var direction := offset.normalized()
			var friction := Rules.get_terrain_friction(active_scene_id, companion_pos.x, companion_pos.z)
			companion_pos += Vector3(direction.x, 0, direction.y) * minf(offset.length(), delta * 5.2 * float(friction.get("speed_multiplier", 1.0)))
			companion_yaw = lerp_angle(companion_yaw, atan2(direction.x, direction.y), 1.0 - exp(-12.0 * delta))

func _update_camera(delta: float, immediate: bool) -> void:
	if camera == null or player_rig == null:
		return
	var is_interior: bool = active_scene_id == "house" or active_scene_id == "rental"
	var inspecting: bool = active_interactable_id != ""
	var interaction_zoom: float = 0.74 if inspecting else 1.0
	var zoom: float = camera_distance * wheel_zoom * interaction_zoom
	var dialogue_offset_x: float = (1.45 if is_interior else 2.15) if inspecting else 0.0
	var focus_x: float = player_pos.x
	var focus_z: float = player_pos.z
	if inspecting:
		focus_x = player_pos.x * 0.72 + active_target_pos.x * 0.28
		focus_z = player_pos.z * 0.72 + active_target_pos.z * 0.28
	var target_x: float = focus_x * 0.65 + dialogue_offset_x if is_interior else focus_x + dialogue_offset_x
	var target_z: float = focus_z * 0.65 if is_interior else focus_z
	var target_y: float = 0.95 if inspecting else 1.05
	var target := Vector3(target_x, target_y, target_z)
	var base_offset := Vector3(8.8, 11.0, 12.0) if active_scene_id == "rental" else Vector3(9.8, 12.2, 13.4) if active_scene_id == "house" else Vector3(12.6, 15.8, 17.6)
	var desired: Vector3 = target + base_offset * zoom
	if immediate:
		camera.global_position = desired
	else:
		camera.global_position = camera.global_position.lerp(desired, 1.0 - exp(-5.0 * delta))
	camera.look_at(target, Vector3.UP)

func _animate_rigs() -> void:
	var bob := sin(anim_time * 8.0) * 0.018
	var player_pitch := 0.0
	var player_lift := 0.0
	var player_height := 1.0
	match active_pose:
		"crouch_ground":
			player_pitch = 0.28
			player_height = 0.78
		"inspect_notebook", "use_phone":
			player_pitch = 0.12
		"sit_sofa":
			player_pitch = -0.12
			player_lift = 0.24
			player_height = 0.78
		"peer_ledge":
			player_pitch = 0.18
		"lean_talk":
			player_pitch = 0.06
	player_rig.position = player_pos + Vector3(0, bob + player_lift, 0)
	player_rig.rotation = Vector3(player_pitch, player_yaw, 0)
	player_rig.scale = Vector3(1.0, player_height, 1.0)
	var prone_pitch := 1.3 * maxf(0.2, s_prone_progress) if companion_prone else 0.0
	companion_rig.position = companion_pos + Vector3(0, -bob, 0)
	companion_rig.rotation = Vector3(prone_pitch, companion_yaw, 0)
	companion_rig.scale = Vector3.ONE
	if gesture_timer > 0:
		var rig := companion_rig if gesture_speaker == "S" else player_rig
		rig.scale = rig.scale * (1.0 + sin(gesture_timer * 18.0) * 0.025)

func _update_hover() -> void:
	if camera == null or not is_inside_tree():
		return
	var mouse := get_viewport().get_mouse_position()
	var best := ""
	var best_distance := 24.0
	for marker in get_markers():
		if camera.is_position_behind(marker["world_position"]):
			continue
		var distance := camera.unproject_position(marker["world_position"]).distance_to(mouse)
		if distance < best_distance:
			best = str(marker["id"])
			best_distance = distance
	hovered_interactable_id = best
	for id in marker_nodes.keys():
		var node: MeshInstance3D = marker_nodes[id]
		if is_instance_valid(node):
			var target_scale := 1.35 if id == hovered_interactable_id or sketch_mode else 1.0
			node.scale = node.scale.lerp(Vector3.ONE * target_scale, 0.25)

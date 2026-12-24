extends Control
class_name SpyGameUI

## Godot Control-layer port of the React overlays.  The world remains visible
## underneath; all text and controls are real Godot nodes and remain keyboard
## accessible without a browser or a web server.

signal action_requested(action: String, payload: Variant)

const Rules = preload("res://scripts/game_rules.gd")
const Data = preload("res://scripts/game_data.gd")

const INK := Color("ece7dc")
const MUTED_INK := Color("a9a08f")
const PAPER := Color("f1eadb")
const PAPER_DARK := Color("ded4c0")
const RED := Color("c44836")
const GOLD := Color("d8ae62")
const GREEN := Color("7cb8a2")

var world: SpyWorld
var state: Dictionary = {}
var settings: Dictionary = {}
var save_slots: Array = []
var muted := false
var notebook_open := false
var notebook_tab := "tasks"
var modal_mode := ""
var active_bark: Dictionary = {}
var bark_remaining := 0.0
var font: Font

var title_layer: Control
var hud_layer: Control
var dialogue_panel: PanelContainer
var notebook_panel: PanelContainer
var modal_layer: Control
var modal_panel: PanelContainer
var markers_layer: Control
var sketch_frame: Panel
var bark_panel: PanelContainer
var top_left_label: Label
var zone_label: Label
var perspective_label: Label
var task_label: Label
var suspicion_bar: ProgressBar
var detachment_bar: ProgressBar
var suspicion_label: Label
var detachment_label: Label
var skill_label: Label
var l_portrait: TextureRect
var s_portrait: TextureRect
var l_portrait_button: Button
var s_portrait_button: Button
var hud_toolbar: HBoxContainer
var zone_toolbar: HBoxContainer
var sketch_button: Button
var bark_portrait: TextureRect
var bark_title: Label
var bark_text: Label
var transcript_box: VBoxContainer
var choices_box: VBoxContainer
var dialogue_portrait: TextureRect
var dialogue_caption: Label
var dialogue_hint: Label
var notebook_content: VBoxContainer
var notebook_title: Label
var modal_content: VBoxContainer
var marker_buttons: Dictionary = {}
var marker_signature := ""
var portrait_cache: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_font()
	_build_title()
	_build_hud()
	_build_dialogue()
	_build_notebook()
	_build_modal()
	set_process(true)

func _load_font() -> void:
	var resource := load("res://assets/fonts/NotoSerifSC-Regular.woff2")
	if resource is Font:
		font = resource
	else:
		font = ThemeDB.fallback_font

func _style(bg: Color, border: Color = Color(0, 0, 0, 0), width: int = 0, margin: int = 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = width
	style.border_width_right = width
	style.border_width_top = width
	style.border_width_bottom = width
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	return style

func _label(parent: Node, text_value: String, size_value: int = 16, color_value: Color = INK, wrap_text: bool = false) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size_value)
	label.add_theme_color_override("font_color", color_value)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap_text:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(parent: Node, text_value: String, action: String, payload: Variant = null, accent: bool = false) -> Button:
	var button := Button.new()
	button.text = text_value
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, 42)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color("f7f4ec") if accent else INK)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_stylebox_override("normal", _style(RED if accent else Color("292622"), Color("e06b58") if accent else Color("5d564b"), 1, 10))
	button.add_theme_stylebox_override("hover", _style(Color("d65441") if accent else Color("3a352e"), GOLD, 1, 10))
	button.add_theme_stylebox_override("pressed", _style(Color("9d382b") if accent else Color("211f1b"), GOLD, 1, 10))
	button.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), GOLD, 1, 10))
	button.pressed.connect(_on_button_pressed.bind(action, payload))
	parent.add_child(button)
	return button

func _on_button_pressed(action: String, payload: Variant) -> void:
	action_requested.emit(action, payload)

func _emit(action: String, payload: Variant = null) -> void:
	action_requested.emit(action, payload)

func _full_rect(control: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _fixed(control: Control, x: float, y: float, w: float, h: float) -> void:
	control.position = Vector2(x, y)
	control.size = Vector2(w, h)

func _texture(path: String) -> Texture2D:
	if portrait_cache.has(path):
		return portrait_cache[path]
	var resource := load(path)
	var texture: Texture2D = null
	if resource is Texture2D:
		texture = resource
	portrait_cache[path] = texture
	return texture

func _portrait_rect(parent: Node, path: String, width_value: float, height_value: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = _texture(path)
	rect.custom_minimum_size = Vector2(width_value, height_value)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect

func _portrait_button(parent: Node, path: String, width_value: float, height_value: float, action: String, payload: Variant) -> Button:
	var button := Button.new()
	button.flat = true
	button.custom_minimum_size = Vector2(width_value, height_value)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", _style(Color(0, 0, 0, 0), Color("756957"), 1, 0))
	button.add_theme_stylebox_override("hover", _style(Color(0, 0, 0, 0), GOLD, 2, 0))
	button.add_theme_stylebox_override("pressed", _style(Color(0, 0, 0, 0), RED, 2, 0))
	button.pressed.connect(_on_button_pressed.bind(action, payload))
	parent.add_child(button)
	var rect := TextureRect.new()
	rect.texture = _texture(path)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return button

func _build_title() -> void:
	title_layer = Control.new()
	title_layer.name = "TitleScreen"
	add_child(title_layer)
	_full_rect(title_layer)
	var shade := ColorRect.new()
	shade.color = Color(0.055, 0.05, 0.043, 0.82)
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.anchor_right = 0.72
	shade.offset_right = 0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_layer.add_child(shade)
	_label(title_layer, "OBVOD IV   /   ARCHIVE № 09", 12, MUTED_INK).position = Vector2(48, 30)
	var red_line := ColorRect.new()
	red_line.color = RED
	_fixed(red_line, 48, 142, 4, 184)
	red_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_layer.add_child(red_line)
	_label(title_layer, "间 谍", 76, Color("f1ece0")).position = Vector2(70, 142)
	var english_panel := PanelContainer.new()
	_fixed(english_panel, 360, 166, 116, 34)
	english_panel.add_theme_stylebox_override("panel", _style(Color(0, 0, 0, 0), RED, 2, 4))
	title_layer.add_child(english_panel)
	_label(english_panel, "THE SPY", 13, Color("e06b58")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(title_layer, "地面承载了所有的影子 · 第四辖区勘察录", 16, Color("bfb6a5")).position = Vector2(74, 254)
	var menu := VBoxContainer.new()
	_fixed(menu, 74, 326, 282, 170)
	menu.add_theme_constant_override("separation", 10)
	title_layer.add_child(menu)
	_button(menu, "开始游戏     START", "start", null, true)
	_button(menu, "载入游戏     LOAD", "load_menu")
	_button(menu, "设置         SETTINGS", "settings_menu")
	_label(title_layer, "WASD / 点击地面 漫游  ·  滚轮缩放视距  ·  E 勘察  ·  Tab 凝视草图  ·  N 笔记本  ·  Esc 菜单", 13, Color("c7bfb0")).position = Vector2(48, 660)

func _build_hud() -> void:
	hud_layer = Control.new()
	hud_layer.name = "HudOverlay"
	add_child(hud_layer)
	_full_rect(hud_layer)
	sketch_frame = Panel.new()
	_full_rect(sketch_frame)
	sketch_frame.add_theme_stylebox_override("panel", _style(Color(0, 0, 0, 0), Color(0.77, 0.28, 0.21, 0.65), 5, 0))
	sketch_frame.visible = false
	hud_layer.add_child(sketch_frame)
	markers_layer = Control.new()
	_full_rect(markers_layer)
	hud_layer.add_child(markers_layer)
	var top_panel := PanelContainer.new()
	_fixed(top_panel, 20, 18, 650, 52)
	top_panel.add_theme_stylebox_override("panel", _style(Color(0.07, 0.065, 0.055, 0.9), Color("3c372f"), 1, 8))
	hud_layer.add_child(top_panel)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_panel.add_child(top_row)
	top_left_label = _label(top_row, "DAY I · 16:40", 12, GOLD)
	zone_label = _label(top_row, "阁楼出租屋 · 14 室", 15, INK)
	perspective_label = _label(top_row, "L", 12, MUTED_INK)
	var utilities := HBoxContainer.new()
	_fixed(utilities, 1130, 18, 132, 42)
	utilities.add_theme_constant_override("separation", 6)
	hud_layer.add_child(utilities)
	_button(utilities, "♪", "mute", null).custom_minimum_size = Vector2(42, 42)
	_button(utilities, "Ⅱ", "pause", null).custom_minimum_size = Vector2(42, 42)
	# Portraits and segmented composure/suspicion meters.
	var status_panel := PanelContainer.new()
	_fixed(status_panel, 20, 584, 370, 120)
	status_panel.add_theme_stylebox_override("panel", _style(Color(0.07, 0.065, 0.055, 0.94), Color("4f483d"), 1, 8))
	hud_layer.add_child(status_panel)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	status_panel.add_child(status_row)
	l_portrait_button = _portrait_button(status_row, "res://assets/portraits/expr_portrait_l_1797856477347.jpg", 70, 94, "notebook_tab", "skills")
	l_portrait = l_portrait_button.get_child(0) as TextureRect
	s_portrait_button = _portrait_button(status_row, "res://assets/portraits/expr_portrait_s_1797856479700.jpg", 58, 82, "partner", null)
	s_portrait = s_portrait_button.get_child(0) as TextureRect
	var meters := VBoxContainer.new()
	meters.custom_minimum_size = Vector2(190, 98)
	meters.add_theme_constant_override("separation", 3)
	status_row.add_child(meters)
	suspicion_label = _label(meters, "狭缝疑心  1/10", 12, Color("df8a78"))
	suspicion_bar = _make_meter(meters, Color("c44836"))
	detachment_label = _label(meters, "巡查的陌生感  8/10", 12, Color("9cc4b2"))
	detachment_bar = _make_meter(meters, Color("63b0b5"))
	skill_label = _label(meters, "地面 4  影子 4  停驻 3  疑心 3", 11, MUTED_INK)
	task_label = _label(hud_layer, "", 13, Color("d8cfc0"), true)
	_fixed(task_label, 600, 548, 650, 48)
	zone_toolbar = HBoxContainer.new()
	_fixed(zone_toolbar, 600, 600, 660, 34)
	zone_toolbar.add_theme_constant_override("separation", 4)
	hud_layer.add_child(zone_toolbar)
	for item in [["rental", "出租屋"], ["street", "街区"], ["underpass", "桥洞"], ["railway", "荒草铁道"], ["village", "村口"], ["house", "老屋"]]:
		_button(zone_toolbar, str(item[1]), "zone_jump", str(item[0])).custom_minimum_size = Vector2(96, 32)
	hud_toolbar = HBoxContainer.new()
	_fixed(hud_toolbar, 600, 644, 660, 44)
	hud_toolbar.add_theme_constant_override("separation", 5)
	hud_layer.add_child(hud_toolbar)
	for item in [["tasks", "任务"], ["items", "物品"], ["thoughts", "思绪"], ["skills", "声部"]]:
		_button(hud_toolbar, str(item[1]), "notebook_tab", str(item[0])).custom_minimum_size = Vector2(82, 38)
	sketch_button = _button(hud_toolbar, "勘察高亮 [Tab]", "toggle_sketch")
	sketch_button.custom_minimum_size = Vector2(154, 38)
	# Non-blocking passive skill bark.
	bark_panel = PanelContainer.new()
	_fixed(bark_panel, 370, 18, 540, 88)
	bark_panel.add_theme_stylebox_override("panel", _style(Color(0.07, 0.065, 0.055, 0.96), Color("5a5245"), 1, 8))
	bark_panel.visible = false
	hud_layer.add_child(bark_panel)
	var bark_row := HBoxContainer.new()
	bark_row.add_theme_constant_override("separation", 10)
	bark_panel.add_child(bark_row)
	bark_portrait = _portrait_rect(bark_row, "res://assets/portraits/portrait_voice_ground_1797854246380.jpg", 48, 64)
	var bark_copy := VBoxContainer.new()
	bark_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bark_row.add_child(bark_copy)
	bark_title = _label(bark_copy, "", 11, GOLD)
	bark_text = _label(bark_copy, "", 13, INK, true)

func _make_meter(parent: Node, fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = 10
	bar.value = 0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(180, 10)
	bar.add_theme_stylebox_override("background", _style(Color("292622"), Color("4a443b"), 1, 0))
	bar.add_theme_stylebox_override("fill", _style(fill_color, Color(0, 0, 0, 0), 0, 0))
	parent.add_child(bar)
	return bar

func _build_dialogue() -> void:
	dialogue_panel = PanelContainer.new()
	dialogue_panel.name = "DialogueColumn"
	_fixed(dialogue_panel, 800, 0, 480, 720)
	dialogue_panel.add_theme_stylebox_override("panel", _style(Color(0.075, 0.07, 0.06, 0.98), Color("453e35"), 1, 0))
	dialogue_panel.visible = false
	add_child(dialogue_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	dialogue_panel.add_child(column)
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _style(Color("121110"), Color("343029"), 1, 10))
	column.add_child(header)
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	header.add_child(header_row)
	dialogue_portrait = _portrait_rect(header_row, "res://assets/portraits/expr_portrait_l_1797856477347.jpg", 62, 78)
	var header_copy := VBoxContainer.new()
	header_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(header_copy)
	_label(header_copy, "现场勘察笔录 · 视点", 11, MUTED_INK)
	dialogue_caption = _label(header_copy, "L（我）", 18, INK)
	dialogue_hint = _label(header_copy, "[1–6] 回应 · WASD 可随时走开", 11, Color("80786a"), true)
	_button(header_row, "×", "close_dialogue").custom_minimum_size = Vector2(34, 34)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	transcript_box = VBoxContainer.new()
	transcript_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	transcript_box.add_theme_constant_override("separation", 14)
	scroll.add_child(transcript_box)
	var choice_scroll := ScrollContainer.new()
	choice_scroll.custom_minimum_size = Vector2(0, 190)
	choice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(choice_scroll)
	choices_box = VBoxContainer.new()
	choices_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices_box.add_theme_constant_override("separation", 7)
	choice_scroll.add_child(choices_box)

func _build_notebook() -> void:
	notebook_panel = PanelContainer.new()
	notebook_panel.name = "NotebookDrawer"
	_fixed(notebook_panel, 130, 42, 1020, 636)
	notebook_panel.add_theme_stylebox_override("panel", _style(PAPER, Color("23211e"), 2, 16))
	notebook_panel.visible = false
	add_child(notebook_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	notebook_panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	notebook_title = _label(header, "勘察笔记本", 25, Color("191815"))
	notebook_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(header, "关闭  ×", "notebook_close").custom_minimum_size = Vector2(100, 36)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	column.add_child(tabs)
	for tab in [["tasks", "任务"], ["clues", "线索"], ["thoughts", "处方"], ["skills", "声部"], ["items", "物品"], ["zones", "区域"]]:
		_button(tabs, str(tab[1]), "notebook_tab", str(tab[0])).custom_minimum_size = Vector2(100, 34)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	notebook_content = VBoxContainer.new()
	notebook_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notebook_content.add_theme_constant_override("separation", 12)
	scroll.add_child(notebook_content)

func _build_modal() -> void:
	modal_layer = Control.new()
	modal_layer.name = "ModalLayer"
	add_child(modal_layer)
	_full_rect(modal_layer)
	modal_layer.visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.035, 0.03, 0.86)
	_full_rect(shade)
	modal_layer.add_child(shade)
	modal_panel = PanelContainer.new()
	_fixed(modal_panel, 330, 70, 620, 580)
	modal_panel.add_theme_stylebox_override("panel", _style(Color("1c1b18"), Color("544d42"), 2, 20))
	modal_layer.add_child(modal_panel)
	modal_content = VBoxContainer.new()
	modal_content.add_theme_constant_override("separation", 12)
	modal_panel.add_child(modal_content)

func refresh(value: Dictionary, new_settings: Dictionary, new_saves: Array) -> void:
	state = value
	settings = new_settings
	save_slots = new_saves
	var playing := str(state.get("phase", "title")) == "playing"
	title_layer.visible = str(state.get("phase", "title")) == "title"
	hud_layer.visible = playing or str(state.get("phase", "title")) == "paused"
	sketch_frame.visible = playing and bool(state.get("sketch_mode", false))
	refresh_hud()
	refresh_dialogue()
	refresh_markers()
	if notebook_open:
		refresh_notebook()
	if modal_mode == "ending":
		_show_ending_content()

func refresh_hud() -> void:
	if top_left_label == null:
		return
	var playing: bool = str(state.get("phase", "")) == "playing"
	var day := int(state.get("day", 1))
	var time := str(state.get("time_of_day", "16:40"))
	top_left_label.text = Rules.format_day_label(day, time)
	var zone := Data.zone(str(state.get("current_zone", "rental")))
	zone_label.text = str(zone.get("title", ""))
	perspective_label.text = "视点 " + str(state.get("perspective", "L"))
	var skills := _dict(state.get("skills", {}))
	skill_label.text = "地面 %d  影子 %d  停驻 %d  疑心 %d" % [int(skills.get("groundology", 0)), int(skills.get("shadowcraft", 0)), int(skills.get("inertia", 0)), int(skills.get("paranoia", 0))]
	var suspicion := int(state.get("suspicion", 0))
	var detachment := int(state.get("detachment", 0))
	suspicion_bar.value = suspicion
	detachment_bar.value = detachment
	suspicion_label.text = "狭缝疑心  %d/10" % suspicion
	detachment_label.text = "巡查的陌生感  %d/10" % detachment
	var tasks := Rules.get_visible_tasks(state)
	var active_count := 0
	for task in tasks:
		if not bool(task.get("completed", false)):
			active_count += 1
	task_label.text = "当前任务 %d  ·  线索 %d/%d  ·  技能点 %d\nN 笔记本  ·  Tab 凝视  ·  E 勘察  ·  Esc 暂停" % [active_count, state.get("clues", []).size(), Data.get_section("clues").size(), int(state.get("skill_points", 0))]
	var dialogue_open: bool = Rules.as_text(state.get("active_dialogue_node_id")) != ""
	var show_play_controls: bool = playing and not dialogue_open
	if hud_toolbar != null:
		hud_toolbar.visible = show_play_controls
	if zone_toolbar != null:
		zone_toolbar.visible = show_play_controls
	if s_portrait_button != null:
		s_portrait_button.visible = show_play_controls and str(state.get("scene", "rental")) != "house"
	if sketch_button != null:
		sketch_button.text = "退出高亮 [Tab]" if bool(state.get("sketch_mode", false)) else "勘察高亮 [Tab]"
	sketch_frame.visible = bool(state.get("sketch_mode", false)) and str(state.get("phase", "")) == "playing"

func refresh_dialogue() -> void:
	if dialogue_panel == null:
		return
	var node_id := Rules.as_text(state.get("active_dialogue_node_id"))
	var dialogue_node := Data.node(node_id)
	var is_open := node_id != "" and not dialogue_node.is_empty() and str(state.get("phase", "")) == "playing"
	dialogue_panel.visible = is_open
	if not is_open:
		return
	for child in transcript_box.get_children():
		child.queue_free()
	for child in choices_box.get_children():
		child.queue_free()
	var entries := _array(dialogue_node.get("entries", []))
	var primary: Dictionary = {}
	for index in range(entries.size() - 1, -1, -1):
		var entry := _dict(entries[index])
		if str(entry.get("speakerKind", "")) in ["bureau", "npc", "S"]:
			primary = entry
			break
	if primary.is_empty() and not state.get("transcript", []).is_empty():
		primary = _dict(state["transcript"][state["transcript"].size() - 1])
	var portrait := _portrait_for_entry(primary)
	dialogue_portrait.texture = _texture(str(portrait.get("path", "")))
	dialogue_caption.text = str(portrait.get("caption", "L（我）"))
	dialogue_hint.text = "[1–%d] 回应 · 点击地面或按 WASD 随时走开" % maxi(1, _visible_choices().size())
	var transcript := _array(state.get("transcript", []))
	for line in transcript:
		_add_transcript_line(_dict(line))
	var visible_choices := _visible_choices()
	for index in range(visible_choices.size()):
		var choice := _dict(visible_choices[index])
		var label := "%d  %s" % [index + 1, str(choice.get("label", ""))]
		if choice.has("check"):
			var check := _dict(choice["check"])
			var skill := Data.skill(str(check.get("skill", "")))
			label += "   [%s · %d%%]" % [str(skill.get("name", "")), Rules.calculate_check_probability(state, check)]
		var button := _button(choices_box, label, "choice", choice)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size = Vector2(0, 48)
	if visible_choices.is_empty():
		_label(choices_box, "没有可用回应 · Esc 或 × 关闭", 13, MUTED_INK, true)

func _add_transcript_line(line: Dictionary) -> void:
	if line.has("roll") and line["roll"] is Dictionary:
		var roll := _dict(line["roll"])
		var roll_panel := PanelContainer.new()
		roll_panel.add_theme_stylebox_override("panel", _style(Color("1f1d19"), Color("524b3f"), 1, 10))
		transcript_box.add_child(roll_panel)
		var roll_copy := VBoxContainer.new()
		roll_panel.add_child(roll_copy)
		var skill := Data.skill(str(roll.get("skill", "")))
		var result := "双六大成" if bool(roll.get("is_critical_success", false)) else "双一失手" if bool(roll.get("is_critical_failure", false)) else "通过" if bool(roll.get("success", false)) else "未通过"
		_label(roll_copy, "%s 2d6 检定     %s" % [str(skill.get("name", "")), result], 13, GREEN if bool(roll.get("success", false)) else Color("de6250"))
		_label(roll_copy, "%d  +  %d  +  技能 %d  =  %d / %d" % [int(roll.get("die1", 0)), int(roll.get("die2", 0)), int(roll.get("skill_level", 0)), int(roll.get("total", 0)), int(roll.get("difficulty", 0))], 15, INK)
		if not _array(roll.get("modifier_labels", [])).is_empty():
			_label(roll_copy, "修正来源：" + " · ".join(_array(roll.get("modifier_labels", []))), 11, MUTED_INK, true)
		return
	var copy := VBoxContainer.new()
	copy.add_theme_constant_override("separation", 3)
	transcript_box.add_child(copy)
	var kind := str(line.get("speaker_kind", line.get("speakerKind", "narrator")))
	var speaker := str(line.get("speaker", ""))
	var color := Color("9f988b")
	var prefix := ""
	match kind:
		"skill":
			var skill := Data.skill(str(line.get("skill_id", line.get("skillId", ""))))
			color = Color(str(skill.get("color", "#e06b58")))
			prefix = str(skill.get("name", speaker)) + " [" + str(skill.get("enName", "")) + "]"
		"L":
			color = Color("e9c87b")
			prefix = "L（我）"
		"S":
			color = Color("9cc4b2")
			prefix = speaker
		"meta":
			color = Color("d46a5a")
			prefix = speaker
		"bureau":
			color = Color("78c9c7")
			prefix = speaker
		"npc":
			color = Color("dfb88e")
			prefix = speaker
	if prefix != "":
		_label(copy, prefix, 12, color)
	_label(copy, str(line.get("text", "")), 17 if str(settings.get("text_scale", "normal")) == "large" else 15, INK, true)

func _visible_choices() -> Array:
	var result: Array = []
	var node_id := Rules.as_text(state.get("active_dialogue_node_id"))
	var dialogue_node := Data.node(node_id)
	for choice in _array(dialogue_node.get("choices", [])):
		if Rules.is_choice_visible(state, _dict(choice)):
			result.append(_dict(choice))
	return result

func activate_choice_index(index: int) -> void:
	var choices := _visible_choices()
	if index >= 0 and index < choices.size():
		_emit("choice", choices[index])

func _portrait_for_entry(entry: Dictionary) -> Dictionary:
	if entry.is_empty():
		return {"path": "res://assets/portraits/expr_portrait_l_1797856477347.jpg", "caption": "L（我）"}
	var kind := str(entry.get("speaker_kind", entry.get("speakerKind", "narrator")))
	var speaker := str(entry.get("speaker", ""))
	var skill_id := str(entry.get("skill_id", entry.get("skillId", "")))
	if kind == "skill" and skill_id != "":
		var paths := {
			"groundology": "res://assets/portraits/portrait_voice_ground_1797854246380.jpg",
			"shadowcraft": "res://assets/portraits/portrait_voice_shadow_1797854288849.jpg",
			"inertia": "res://assets/portraits/portrait_voice_inertia_1797854285563.jpg",
			"paranoia": "res://assets/portraits/portrait_voice_paranoia_1797854245689.jpg",
		}
		return {"path": paths.get(skill_id, paths["groundology"]), "caption": speaker}
	if kind == "S" or speaker.begins_with("S"):
		return {"path": "res://assets/portraits/expr_portrait_s_1797856479700.jpg", "caption": "S（搭档）"}
	if kind == "bureau" or (kind == "npc" and (speaker.contains("总机") or speaker.contains("第四局") or speaker.contains("电话") or speaker.contains("女上司") or speaker.contains("上级"))):
		return {"path": "res://assets/portraits/expr_portrait_bureau_1797861542829.jpg", "caption": speaker if speaker != "" else "第四局 · 内线电台"}
	if kind == "npc":
		if speaker.contains("看门") or speaker.contains("村长"):
			return {"path": "res://assets/portraits/expr_portrait_gatekeeper_1797856481721.jpg", "caption": speaker}
		if speaker.contains("房东"):
			return {"path": "res://assets/portraits/expr_portrait_landlord_1797861545030.jpg", "caption": speaker}
		return {"path": "res://assets/portraits/expr_portrait_passerby_1797856481976.jpg", "caption": speaker if speaker != "" else "街面行人"}
	if kind == "meta":
		if speaker.contains("第四局") or speaker.contains("总机") or speaker.contains("加密"):
			return {"path": "res://assets/portraits/expr_portrait_bureau_1797861542829.jpg", "caption": speaker}
		return {"path": "res://assets/portraits/portrait_voice_paranoia_1797854245689.jpg", "caption": speaker if speaker != "" else "档案附注"}
	return {"path": "res://assets/portraits/expr_portrait_l_1797856477347.jpg", "caption": "L（我）"}

func refresh_markers() -> void:
	if markers_layer == null or world == null:
		return
	var markers := world.get_markers()
	var ids: Array = []
	for marker in markers:
		ids.append(str(marker.get("id", "")))
	ids.sort()
	var next_signature := "|".join(ids)
	if next_signature == marker_signature:
		return
	for child in markers_layer.get_children():
		child.queue_free()
	marker_buttons.clear()
	for marker in markers:
		var id := str(marker.get("id", ""))
		var button := Button.new()
		button.text = "◆"
		button.tooltip_text = str(marker.get("label", id))
		button.custom_minimum_size = Vector2(48, 30)
		button.size = Vector2(48, 30)
		button.flat = true
		button.add_theme_font_override("font", font)
		button.add_theme_font_size_override("font_size", 18)
		button.add_theme_color_override("font_color", Color("e8b65d"))
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_on_button_pressed.bind("marker", id))
		markers_layer.add_child(button)
		marker_buttons[id] = button
	marker_signature = next_signature

func _process(delta: float) -> void:
	if bark_remaining > 0:
		bark_remaining -= delta
		if bark_remaining <= 0:
			bark_panel.visible = false
	if world == null or markers_layer == null:
		return
	var current_markers := world.get_markers()
	var current_ids: Array = []
	for marker in current_markers:
		current_ids.append(str(marker.get("id", "")))
	current_ids.sort()
	if "|".join(current_ids) != marker_signature:
		refresh_markers()
		current_markers = world.get_markers()
	var show_markers := str(state.get("phase", "")) == "playing" and Rules.as_text(state.get("active_dialogue_node_id")) == ""
	for marker in current_markers:
		var id := str(marker.get("id", ""))
		if not marker_buttons.has(id):
			continue
		var button: Button = marker_buttons[id]
		button.visible = show_markers
		if not show_markers or world.camera.is_position_behind(marker["world_position"]):
			button.visible = false
			continue
		var screen := world.camera.unproject_position(marker["world_position"])
		button.position = screen - Vector2(24, 15)
		var highlighted := bool(state.get("sketch_mode", false)) or bool(marker.get("hovered", false))
		button.text = str(marker.get("label", id)) if highlighted else "◆"
		button.add_theme_color_override("font_color", Color("f4efe3") if highlighted else Color("e8b65d"))

func show_bark(bark: Dictionary) -> void:
	active_bark = bark
	bark_remaining = 5.6
	var skill := Data.skill(str(bark.get("skillId", "")))
	var paths := {
		"groundology": "res://assets/portraits/portrait_voice_ground_1797854246380.jpg",
		"shadowcraft": "res://assets/portraits/portrait_voice_shadow_1797854288849.jpg",
		"inertia": "res://assets/portraits/portrait_voice_inertia_1797854285563.jpg",
		"paranoia": "res://assets/portraits/portrait_voice_paranoia_1797854245689.jpg",
	}
	bark_portrait.texture = _texture(str(paths.get(str(bark.get("skillId", "")), paths["groundology"])))
	bark_title.text = "%s [%s · 被动检定通过]" % [str(skill.get("name", "")), str(skill.get("enName", ""))]
	bark_title.add_theme_color_override("font_color", Color(str(skill.get("color", "#e06b58"))))
	bark_text.text = "“" + str(bark.get("text", "")) + "”"
	bark_panel.visible = Rules.as_text(state.get("active_dialogue_node_id")) == ""

func set_muted(value: bool) -> void:
	muted = value

func set_notebook_open(value: bool, tab: String = "") -> void:
	notebook_open = value
	if tab != "":
		notebook_tab = tab
	notebook_panel.visible = value
	if value:
		refresh_notebook()

func close_notebook() -> void:
	set_notebook_open(false)

func refresh_notebook() -> void:
	if notebook_content == null:
		return
	for child in notebook_content.get_children():
		child.queue_free()
	match notebook_tab:
		"clues":
			_build_clues_tab()
		"thoughts":
			_build_thoughts_tab()
		"skills":
			_build_skills_tab()
		"items":
			_build_items_tab()
		"zones":
			_build_zones_tab()
		_:
			_build_tasks_tab()

func _paper_panel(parent: Node) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color("f5f0e2"), Color("c1b8a6"), 1, 12))
	parent.add_child(panel)
	var copy := VBoxContainer.new()
	copy.add_theme_constant_override("separation", 5)
	panel.add_child(copy)
	return copy

func _build_tasks_tab() -> void:
	_label(notebook_content, "当前线索与时间线", 18, Color("191815"))
	for task in Rules.get_visible_tasks(state):
		var copy := _paper_panel(notebook_content)
		_label(copy, str(task.get("title", "")), 17, Color("191815"), true)
		_label(copy, str(task.get("description", "")), 14, Color("38332c"), true)
		_label(copy, "✓ 已完成" if bool(task.get("completed", false)) else "○ 进行中  ·  " + str(Data.zone(str(task.get("zone", ""))).get("title", "")), 12, Color("9d382b"))

func _build_clues_tab() -> void:
	var clues := _array(state.get("clues", []))
	if clues.is_empty():
		_label(notebook_content, "本子目前几乎是空的，只留着几段标着 p.13、p.103 的无关摘抄。去商业街、桥洞或铁丝网旁勘察吧。", 15, Color("5c554a"), true)
		return
	for clue_id in clues:
		var clue := Data.clue(str(clue_id))
		var copy := _paper_panel(notebook_content)
		_label(copy, str(clue.get("title", clue_id)), 17, Color("191815"), true)
		_label(copy, "%s · %s" % [str(clue.get("pageRef", "")), str(Data.zone(str(clue.get("zone", ""))).get("title", ""))], 12, Color("6b6254"))
		_label(copy, str(clue.get("summary", "")), 14, Color("2d2924"), true)
		_label(copy, "“" + str(clue.get("quote", "")) + "”", 13, Color("6d372f"), true)

func _build_thoughts_tab() -> void:
	var thoughts := _array(state.get("thoughts", []))
	if thoughts.is_empty():
		_label(notebook_content, "尚未开出任何今日处方。靠在公交站牌前或盯紧松动的深红地砖试试。", 15, Color("5c554a"), true)
		return
	for thought_id in thoughts:
		var thought := Data.thought(str(thought_id))
		var copy := _paper_panel(notebook_content)
		_label(copy, str(thought.get("title", thought_id)), 17, Color("191815"), true)
		_label(copy, str(thought.get("subtitle", "")), 12, Color("6b6254"))
		_label(copy, str(thought.get("prescription", "")), 14, Color("2e2a24"), true)
		_label(copy, "效果：" + str(thought.get("effectText", "")), 13, Color("9d382b"), true)

func _build_skills_tab() -> void:
	var header := _paper_panel(notebook_content)
	_label(header, "投入技能点可永久强化对应声部，提升所有 2d6 白色与红色检定成功率。", 14, Color("3c362e"), true)
	_label(header, "剩余可用技能点：%d" % int(state.get("skill_points", 0)), 15, Color("9d382b"))
	var paths := {
		"groundology": "res://assets/portraits/portrait_voice_ground_1797854246380.jpg",
		"shadowcraft": "res://assets/portraits/portrait_voice_shadow_1797854288849.jpg",
		"inertia": "res://assets/portraits/portrait_voice_inertia_1797854285563.jpg",
		"paranoia": "res://assets/portraits/portrait_voice_paranoia_1797854245689.jpg",
	}
	for skill_id in Rules.SKILL_ORDER:
		var skill := Data.skill(skill_id)
		var copy := _paper_panel(notebook_content)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		copy.add_child(row)
		_portrait_rect(row, str(paths[skill_id]), 58, 82)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		var effective := Rules.get_effective_skill(state, skill_id)
		var base := int(_dict(state.get("skills", {})).get(skill_id, 1))
		_label(details, "%s  %s  ·  %d（基础 %d）" % [str(skill.get("name", "")), str(skill.get("enName", "")), effective, base], 17, Color(str(skill.get("color", "#e06b58"))))
		_label(details, str(skill.get("description", "")), 13, Color("38332c"), true)
		if int(state.get("skill_points", 0)) > 0 and base < 9:
			_button(details, "+1 强化 " + str(skill.get("name", "")), "skill_spend", skill_id)

func _build_items_tab() -> void:
	var items := _array(state.get("items", []))
	if items.is_empty():
		_label(notebook_content, "随身物品栏还是空的。在公告板、桥洞和空置公寓里寻找证物与工具。", 15, Color("5c554a"), true)
		return
	for item_id in items:
		var item := Data.item(str(item_id))
		var copy := _paper_panel(notebook_content)
		var equipped := _array(state.get("equipped_items", [])).has(str(item_id))
		_label(copy, str(item.get("name", item_id)) + ("  ·  已装备" if equipped else ""), 17, Color("9d382b") if equipped else Color("191815"), true)
		_label(copy, str(item.get("subtitle", "")), 12, Color("6d6355"))
		_label(copy, str(item.get("description", "")), 14, Color("2f2b25"), true)
		_button(copy, "卸下" if equipped else "装备", "item_toggle", str(item_id))

func _build_zones_tab() -> void:
	_label(notebook_content, "商业街、立交桥洞、梯形铁路与干涸沟渠、绿色铁丝网、以及村口下陷窄巷全部连在一张完整连续的大地图上。", 14, Color("595247"), true)
	for zone_id in Rules.ZONE_ORDER:
		var zone := Data.zone(zone_id)
		var copy := _paper_panel(notebook_content)
		_label(copy, "%s · %s" % [str(zone.get("chapter", "")), str(zone.get("timeLabel", ""))], 12, Color("6e6659"))
		_label(copy, str(zone.get("title", zone_id)), 17, Color("1b1916"), true)
		_label(copy, str(zone.get("ambientNote", "")), 13, Color("4f4940"), true)
		var current: bool = str(state.get("current_zone", "")) == str(zone_id)
		var button := _button(copy, "当前所在" if current else "前往此处", "zone_jump", zone_id)
		button.disabled = current

func show_pause() -> void:
	modal_mode = "pause"
	modal_layer.visible = true
	_clear_modal()
	_label(modal_content, "停 驻 · PAUSED", 12, MUTED_INK)
	_label(modal_content, "暂时停下", 28, INK)
	_button(modal_content, "继续调查", "resume", null, true)
	_button(modal_content, "保存进度", "save_menu")
	_button(modal_content, "载入游戏", "load_menu")
	_button(modal_content, "设置", "settings_menu")
	_button(modal_content, "重新开始", "restart")
	_button(modal_content, "返回主菜单", "title")

func show_settings() -> void:
	modal_mode = "settings"
	modal_layer.visible = true
	_clear_modal()
	_label(modal_content, "配 置 · SETTINGS", 12, MUTED_INK)
	_label(modal_content, "设置", 26, INK)
	_add_slider("实验配乐音量", "music_volume", 0.0, 1.0)
	_add_slider("环境与脚步音效", "sfx_volume", 0.0, 1.0)
	_add_slider("等轴镜头视距", "camera_distance", 0.85, 1.35)
	_label(modal_content, "手绘墨线描边", 15, INK)
	var ink_row := HBoxContainer.new()
	modal_content.add_child(ink_row)
	for item in [["low", "轻淡"], ["standard", "标准"], ["bold", "粗重"]]:
		_button(ink_row, str(item[1]), "settings_ink", str(item[0]))
	_label(modal_content, "文学笔录字号", 15, INK)
	var text_row := HBoxContainer.new()
	modal_content.add_child(text_row)
	for item in [["normal", "标准"], ["large", "偏大"]]:
		_button(text_row, str(item[1]), "settings_text_scale", str(item[0]))
	_button(modal_content, "完成", "settings_close", null, true)

func _add_slider(title: String, key: String, minimum: float, maximum: float) -> void:
	_label(modal_content, title, 15, INK)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.05
	slider.value = float(settings.get(key, 1.0))
	slider.custom_minimum_size = Vector2(0, 28)
	slider.value_changed.connect(_on_slider_changed.bind(key))
	modal_content.add_child(slider)

func _on_slider_changed(value: float, key: String) -> void:
	var changed := settings.duplicate(true)
	changed[key] = value
	_emit("settings_change", changed)

func _find_save_slot(slot_id: String) -> Dictionary:
	for slot in save_slots:
		var slot_dict := _dict(slot)
		if str(slot_dict.get("slotId", slot_dict.get("slot_id", ""))) == slot_id:
			return slot_dict
	return {}

func show_save_load(mode: String) -> void:
	modal_mode = mode
	modal_layer.visible = true
	_clear_modal()
	_label(modal_content, "存 档 · ARCHIVE" if mode == "save" else "载 入 · ARCHIVE", 12, MUTED_INK)
	_label(modal_content, "保存进度" if mode == "save" else "载入游戏", 25, INK)
	var fixed_slots := [
		{"id": "autosave", "label": "自动勘察记录", "auto": true},
		{"id": "slot_1", "label": "手动档案 · 壹"},
		{"id": "slot_2", "label": "手动档案 · 贰"},
		{"id": "slot_3", "label": "手动档案 · 叁"},
	]
	for definition in fixed_slots:
		var slot_id := str(definition["id"])
		if mode == "save" and bool(definition.get("auto", false)):
			continue
		var slot_label := str(definition["label"])
		var existing := _find_save_slot(slot_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		modal_content.add_child(row)
		var copy := VBoxContainer.new()
		copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(copy)
		_label(copy, slot_label, 15, INK)
		if existing.is_empty():
			_label(copy, "空白档案位", 12, MUTED_INK)
		else:
			var seconds := int(existing.get("playSeconds", existing.get("play_seconds", 0)))
			_label(copy, "%s · 线索 %d · %02d:%02d" % [str(existing.get("scene", "")), int(existing.get("cluesCount", existing.get("clues_count", 0))), floori(float(seconds) / 60.0), seconds % 60], 12, MUTED_INK)
		if mode == "save":
			_button(row, "覆盖保存" if not existing.is_empty() else "写入档案", "save_slot", {"slot_id": slot_id, "label": slot_label})
		else:
			var load_button := _button(row, "载入", "load_slot", existing)
			load_button.disabled = existing.is_empty()
		if not existing.is_empty():
			_button(row, "删除", "delete_slot", slot_id)
	_button(modal_content, "返回", "save_close")

func show_ending() -> void:
	modal_mode = "ending"
	modal_layer.visible = true
	_show_ending_content()

func _show_ending_content() -> void:
	_clear_modal()
	var ending := Data.ending(Rules.as_text(state.get("ending_id")) if Rules.as_text(state.get("ending_id")) != "" else "waterlogged_retirement")
	if ending.is_empty():
		ending = Data.ending("waterlogged_retirement")
	_label(modal_content, str(ending.get("code", "")) + " · " + str(ending.get("subtitle", "")), 12, Color("6d6558"))
	_label(modal_content, str(ending.get("title", "")), 27, Color("191815"), true)
	_label(modal_content, str(ending.get("stamp", "")), 16, Color("b53d2e"))
	for paragraph in _array(ending.get("epilogue", [])):
		_label(modal_content, str(paragraph), 15, Color("23201b"), true)
	var stats := Rules.get_completion_stats(state)
	_label(modal_content, "线索 %d/%d  ·  处方 %d/%d  ·  漫游 %02d:%02d" % [int(stats["clues_found"]), int(stats["clues_total"]), int(stats["thoughts_unlocked"]), int(stats["thoughts_total"]), floori(float(state.get("play_seconds", 0)) / 60.0), int(state.get("play_seconds", 0)) % 60], 14, Color("191815"))
	_button(modal_content, "再次漫游（探索另一终局）", "restart", null, true)
	_button(modal_content, "返回标题", "title")

func close_modal(notify: bool = true) -> void:
	modal_mode = ""
	modal_layer.visible = false
	if notify:
		_emit("modal_closed")

func force_close_modal() -> void:
	close_modal(false)

func _clear_modal() -> void:
	for child in modal_content.get_children():
		child.queue_free()

func reset_for_play() -> void:
	force_close_modal()
	close_notebook()
	active_bark = {}
	bark_remaining = 0
	bark_panel.visible = false
	refresh(state, settings, save_slots)

func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}

func _array(value: Variant) -> Array:
	return value if value is Array else []

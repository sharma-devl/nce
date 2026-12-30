@tool
class_name NCEQuickAdd
extends PopupPanel
## Fuzzy-search Quick-Add popup triggered via Space or Right-Click on the NCE canvas.

signal block_chosen(def_id: StringName, global_spawn_pos: Vector2)

const _MAX_RESULTS := 40

var _registry: NCERegistry = null
var _search_edit: LineEdit = null
var _scroll: ScrollContainer = null
var _results_vbox: VBoxContainer = null

var _matches: Array[NCEBlockDef] = []
var _row_panels: Array[PanelContainer] = []
var _selected_index: int = 0
var _spawn_global_pos: Vector2 = Vector2.ZERO


func _init(p_registry: NCERegistry = null) -> void:
	_registry = p_registry


func _ready() -> void:
	size = Vector2i(320, 380)
	add_theme_stylebox_override("panel", NCETheme.make_glass_panel_style(10))
	_build_ui()


## Assigns or refreshes the NCERegistry queried for fuzzy search results.
func set_registry(p_registry: NCERegistry) -> void:
	_registry = p_registry


## Opens the popup near `global_pos` and focuses the search input immediately.
func open_at(global_pos: Vector2) -> void:
	_spawn_global_pos = global_pos
	if _search_edit != null:
		_search_edit.text = ""
	_refresh_results("")

	var popup_pos := Vector2i(int(global_pos.x), int(global_pos.y))
	popup(Rect2i(popup_pos, size))

	if _search_edit != null:
		_search_edit.grab_focus()
		_search_edit.caret_column = 0


# ------------------------------------------------------------------------------
# UI Construction
# ------------------------------------------------------------------------------
func _build_ui() -> void:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "Quick Add Block"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", NCETheme.ACCENT_CYAN)
	title.add_theme_font_size_override("font_size", 12)
	hdr.add_child(title)

	var hint := Label.new()
	hint.text = "↑↓ • Enter • Esc"
	hint.add_theme_color_override("font_color", NCETheme.TEXT_DIM)
	hint.add_theme_font_size_override("font_size", 10)
	hdr.add_child(hint)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Type to fuzzy-search blocks..."
	_search_edit.clear_button_enabled = true
	NCETheme.style_line_edit(_search_edit)
	_search_edit.text_changed.connect(_refresh_results)
	_search_edit.gui_input.connect(_on_search_gui_input)
	vbox.add_child(_search_edit)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_scroll)

	_results_vbox = VBoxContainer.new()
	_results_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_results_vbox.add_theme_constant_override("separation", 3)
	_scroll.add_child(_results_vbox)


# ------------------------------------------------------------------------------
# Fuzzy Filtering & Selection
# ------------------------------------------------------------------------------
func _refresh_results(query: String) -> void:
	if _results_vbox == null or _registry == null:
		return
	for child: Node in _results_vbox.get_children():
		child.queue_free()
	_matches.clear()
	_row_panels.clear()
	_selected_index = 0

	var q: String = query.strip_edges().to_lower()
	var scored: Array[Dictionary] = []
	for def: NCEBlockDef in _registry.get_all_defs():
		if q.is_empty():
			scored.append({"def": def, "score": 0})
		else:
			var s_title: int = _fuzzy_score(q, def.title.to_lower())
			var s_id: int = _fuzzy_score(q, String(def.id).to_lower())
			var s_cat: int = _fuzzy_score(q, def.category.to_lower())
			var best: int = maxi(s_title, maxi(s_id, s_cat - 20))
			if best >= 0:
				scored.append({"def": def, "score": best})

	if not q.is_empty():
		scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa: int = int(a["score"])
			var sb: int = int(b["score"])
			if sa != sb:
				return sa > sb
			return (a["def"] as NCEBlockDef).title < (b["def"] as NCEBlockDef).title
		)
	else:
		scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var da: NCEBlockDef = a["def"]
			var db: NCEBlockDef = b["def"]
			if da.category != db.category:
				return da.category < db.category
			return da.title < db.title
		)

	var limit: int = mini(scored.size(), _MAX_RESULTS)
	if limit == 0:
		var empty_lbl := Label.new()
		empty_lbl.text = "No matching blocks."
		empty_lbl.add_theme_color_override("font_color", NCETheme.TEXT_DIM)
		_results_vbox.add_child(empty_lbl)
		return

	for i: int in range(limit):
		var def: NCEBlockDef = scored[i]["def"]
		_matches.append(def)
		var row_panel: PanelContainer = _create_result_row(i, def)
		_row_panels.append(row_panel)
		_results_vbox.add_child(row_panel)

	_update_highlight()


func _create_result_row(index: int, def: NCEBlockDef) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.add_theme_stylebox_override("panel", NCETheme.make_palette_item_style(def.color, false))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)

	var name_lbl := Label.new()
	name_lbl.text = def.title
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.add_theme_color_override("font_color", NCETheme.TEXT_PRIMARY)
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_lbl)

	var cat_lbl := Label.new()
	cat_lbl.text = def.category
	cat_lbl.add_theme_color_override("font_color", NCETheme.TEXT_DIM)
	cat_lbl.add_theme_font_size_override("font_size", 10)
	cat_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(cat_lbl)

	panel.mouse_entered.connect(func() -> void:
		_selected_index = index
		_update_highlight()
	)
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				_selected_index = index
				_confirm_selection()
	)
	return panel


func _update_highlight() -> void:
	for i: int in range(_row_panels.size()):
		var p: PanelContainer = _row_panels[i]
		if not is_instance_valid(p) or i >= _matches.size():
			continue
		var is_sel: bool = (i == _selected_index)
		p.add_theme_stylebox_override("panel", NCETheme.make_palette_item_style(_matches[i].color, is_sel))
		if is_sel and _scroll != null:
			_scroll.ensure_control_visible(p)


func _on_search_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event
	if not ke.pressed:
		return
	match ke.keycode:
		KEY_DOWN:
			if not _matches.is_empty():
				_selected_index = mini(_selected_index + 1, _matches.size() - 1)
				_update_highlight()
			_search_edit.accept_event()
		KEY_UP:
			if not _matches.is_empty():
				_selected_index = maxi(_selected_index - 1, 0)
				_update_highlight()
			_search_edit.accept_event()
		KEY_ENTER, KEY_KP_ENTER:
			_confirm_selection()
			_search_edit.accept_event()
		KEY_ESCAPE:
			hide()
			_search_edit.accept_event()


func _confirm_selection() -> void:
	if _matches.is_empty() or _selected_index < 0 or _selected_index >= _matches.size():
		return
	var chosen_id: StringName = _matches[_selected_index].id
	hide()
	block_chosen.emit(chosen_id, _spawn_global_pos)


## Lightweight fuzzy match scorer returning >= 0 on match (higher is better), or -1 if no match.
func _fuzzy_score(query: String, target: String) -> int:
	if target == query:
		return 1000
	if target.begins_with(query):
		return 800 - (target.length() - query.length())
	var sub_idx: int = target.find(query)
	if sub_idx >= 0:
		return 600 - sub_idx * 2 - (target.length() - query.length())

	# Ordered subsequence fuzzy match.
	var qi: int = 0
	var ti: int = 0
	var score: int = 200
	var last_match: int = -2
	while qi < query.length() and ti < target.length():
		if query[qi] == target[ti]:
			if ti == last_match + 1:
				score += 18
			elif ti == 0 or target[ti - 1] == " " or target[ti - 1] == "_":
				score += 12
			last_match = ti
			qi += 1
		else:
			score -= 2
		ti += 1
	if qi == query.length():
		return maxi(score, 1)
	return -1

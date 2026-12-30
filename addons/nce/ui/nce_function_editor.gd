@tool
class_name NCEFunctionEditor
extends Control
## Dedicated sub-canvas editor for creating and editing custom NCE functions
## scoped to the current script, Local Project Library, or Global User Library.

signal function_saved(entry_dict: Dictionary)
signal editor_closed()

const _RETURN_TYPE_ITEMS: Array[Array] = [
	["void", NCELibrary.RETURN_VOID],
	["int", NCETypes.SocketType.INT],
	["float", NCETypes.SocketType.FLOAT],
	["bool", NCETypes.SocketType.BOOL],
	["String", NCETypes.SocketType.STRING],
	["Vector2", NCETypes.SocketType.VECTOR2],
	["Vector3", NCETypes.SocketType.VECTOR3],
	["Node", NCETypes.SocketType.NODE],
	["ANY", NCETypes.SocketType.ANY],
]

const _PARAM_TYPE_ITEMS: Array[Array] = [
	["ANY", NCETypes.SocketType.ANY],
	["int", NCETypes.SocketType.INT],
	["float", NCETypes.SocketType.FLOAT],
	["bool", NCETypes.SocketType.BOOL],
	["String", NCETypes.SocketType.STRING],
	["Vector2", NCETypes.SocketType.VECTOR2],
	["Vector3", NCETypes.SocketType.VECTOR3],
	["Color", NCETypes.SocketType.COLOR],
	["Array", NCETypes.SocketType.ARRAY],
	["Dictionary", NCETypes.SocketType.DICTIONARY],
	["Node", NCETypes.SocketType.NODE],
]

var _registry: NCERegistry = null
var _body_block_views: Array[NCEBlockView] = []
var _param_rows: Array[Dictionary] = []
var _editing_original_id: String = ""
var _editing_author: String = ""
var _editing_version: String = "1.0.0"

var _name_edit: LineEdit = null
var _desc_edit: LineEdit = null
var _sig_preview: Label = null
var _return_opt: OptionButton = null
var _scope_opt: OptionButton = null
var _params_vbox: VBoxContainer = null
var _body_scroll: ScrollContainer = null
var _body_drop_panel: PanelContainer = null
var _body_vbox: VBoxContainer = null
var _body_empty_lbl: Label = null
var _export_dialog: EditorFileDialog = null
var _view_wiring_callback: Callable = Callable()


func _init(p_registry: NCERegistry = null) -> void:
	_registry = p_registry if p_registry != null else NCERegistry.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	_refresh_signature_preview()


func _exit_tree() -> void:
	if _export_dialog != null and is_instance_valid(_export_dialog):
		_export_dialog.queue_free()
	_export_dialog = null


## Sets the callback NCEWorkspace uses to wire drag/drop & selection signals on body block views.
func set_view_wiring_callback(cb: Callable) -> void:
	_view_wiring_callback = cb


## Returns the body drop panel and VBoxContainer so NCEWorkspace can reuse its exact drag/drop logic.
func get_body_drop_zone() -> Dictionary:
	return {
		"panel": _body_drop_panel,
		"vbox": _body_vbox,
	}


## Returns all direct top-level NCEBlockView nodes inside this function's body.
func get_body_block_views() -> Array[NCEBlockView]:
	var out: Array[NCEBlockView] = []
	if _body_vbox != null:
		for child: Node in _body_vbox.get_children():
			if child is NCEBlockView and is_instance_valid(child):
				out.append(child as NCEBlockView)
	return out


## Inserts a block view into this function's body canvas at `index`.
func insert_body_view(view: NCEBlockView, index: int) -> void:
	if _body_vbox == null or view == null:
		return
	if view.get_parent() != null:
		view.get_parent().remove_child(view)
	_body_vbox.add_child(view)
	var clamped: int = clampi(index, 0, _body_vbox.get_child_count() - 1)
	_body_vbox.move_child(view, clamped)
	if _view_wiring_callback.is_valid():
		_view_wiring_callback.call(view)
	_sync_body_views_list()


## Removes a block view from this function's body canvas.
func remove_body_view(view: NCEBlockView) -> bool:
	if _body_vbox != null and view != null and view.get_parent() == _body_vbox:
		_body_vbox.remove_child(view)
		_sync_body_views_list()
		return true
	return false


## Highlights or unhighlights the function body drop zone during drag-over.
func set_body_highlight(highlighted: bool) -> void:
	if _body_drop_panel != null:
		_body_drop_panel.add_theme_stylebox_override(
			"panel",
			NCETheme.make_body_drop_zone_style(Color(0.18, 0.72, 0.78), highlighted)
		)


## Opens the editor initialized for creating a brand-new custom function.
func open_for_new(default_name: String = "", default_scope: String = "global") -> void:
	_clear_state()
	_editing_original_id = ""
	_editing_author = ""
	_editing_version = "1.0.0"
	_name_edit.text = default_name
	_desc_edit.text = ""
	_select_return_type(NCELibrary.RETURN_VOID)
	_select_scope(default_scope)
	_refresh_body_empty_hint()
	_refresh_signature_preview()


## Opens the editor populated with an existing function entry dictionary (script, local, or global).
func open_for_entry(entry: Dictionary) -> void:
	_clear_state()
	_editing_original_id = str(entry.get("id", ""))
	_editing_author = str(entry.get("author", ""))
	_editing_version = str(entry.get("version", "1.0.0"))
	_name_edit.text = str(entry.get("func_name", entry.get("display_name", "custom_func")))
	_desc_edit.text = str(entry.get("description", ""))
	_select_return_type(int(entry.get("return_type", NCELibrary.RETURN_VOID)))
	_select_scope(str(entry.get("scope", "local")))

	var raw_params: Variant = entry.get("params", [])
	if raw_params is Array:
		for p_var: Variant in raw_params:
			if p_var is Dictionary:
				var p: Dictionary = p_var
				var p_name: String = str(p.get("name", "param"))
				var p_type: int = int(p.get("type", NCETypes.SocketType.ANY))
				var p_default: Variant = NCEBlockInstance._deserialize_value(p.get("default_value", null))
				_add_param_row(p_name, p_type, _default_to_edit_text(p_default))

	var raw_body: Variant = entry.get("body", [])
	if raw_body is Array:
		for item: Variant in raw_body:
			var inst: NCEBlockInstance = null
			if item is NCEBlockInstance:
				inst = item
			elif item is Dictionary:
				inst = NCEBlockInstance.from_dict(item as Dictionary)
			if inst != null:
				var view := NCEBlockView.new()
				view.bind(inst, _registry)
				insert_body_view(view, _body_vbox.get_child_count())

	_refresh_body_empty_hint()
	_refresh_signature_preview()


## Collects the current editor state into a normalized entry Dictionary.
func build_current_entry() -> Dictionary:
	var raw_name: String = _name_edit.text.strip_edges()
	var clean_name: String = NCELibrary.sanitize_func_name(raw_name if not raw_name.is_empty() else "custom_func")
	var display_name: String = raw_name if not raw_name.is_empty() else clean_name
	var scope: String = _get_selected_scope()
	var ret_type: int = _get_selected_return_type()

	var params: Array[Dictionary] = []
	for row: Dictionary in _param_rows:
		var name_le: LineEdit = row["name_edit"]
		var type_opt: OptionButton = row["type_opt"]
		var def_le: LineEdit = row["default_edit"]
		var p_name: String = NCELibrary.sanitize_func_name(name_le.text)
		var p_type: int = int(type_opt.get_selected_metadata())
		var p_default: Variant = _parse_default_text(def_le.text, p_type as NCETypes.SocketType)
		params.append({
			"name": p_name,
			"type": p_type,
			"default_value": p_default,
		})

	var body_instances: Array[NCEBlockInstance] = []
	for view: NCEBlockView in get_body_block_views():
		view.sync_model_from_ui()
		body_instances.append(view.instance)

	var entry: Dictionary = NCELibrary.build_entry_dict(
		clean_name,
		display_name,
		scope,
		params,
		ret_type,
		body_instances,
		_desc_edit.text.strip_edges(),
		_editing_author,
		_editing_version
	)
	if not _editing_original_id.is_empty() and str(entry["func_name"]) == _editing_original_id.trim_prefix("custom_"):
		entry["id"] = _editing_original_id
	return entry


# ------------------------------------------------------------------------------
# UI Construction
# ------------------------------------------------------------------------------
func _build_ui() -> void:
	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", NCETheme.make_workspace_bg_style())
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	# Header settings card.
	var hdr_card := PanelContainer.new()
	hdr_card.add_theme_stylebox_override("panel", NCETheme.make_glass_panel_style(10))
	root.add_child(hdr_card)

	var hdr_vbox := VBoxContainer.new()
	hdr_vbox.add_theme_constant_override("separation", 8)
	hdr_card.add_child(hdr_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	hdr_vbox.add_child(top_row)

	var title_lbl := Label.new()
	title_lbl.text = "Custom Block Editor"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_color_override("font_color", Color(0.18, 0.72, 0.78))
	title_lbl.add_theme_font_size_override("font_size", 14)
	top_row.add_child(title_lbl)

	var close_x := Button.new()
	close_x.text = "×"
	close_x.flat = true
	close_x.tooltip_text = "Close Custom Block Editor"
	close_x.focus_mode = Control.FOCUS_NONE
	close_x.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	close_x.add_theme_color_override("font_hover_color", NCETheme.DANGER)
	close_x.pressed.connect(func() -> void: editor_closed.emit())
	top_row.add_child(close_x)

	_sig_preview = Label.new()
	_sig_preview.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	_sig_preview.add_theme_font_size_override("font_size", 12)
	hdr_vbox.add_child(_sig_preview)

	# Name / Return / Scope row.
	var fields_row := HBoxContainer.new()
	fields_row.add_theme_constant_override("separation", 10)
	hdr_vbox.add_child(fields_row)

	var name_lbl := Label.new()
	name_lbl.text = "Name"
	name_lbl.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	fields_row.add_child(name_lbl)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "e.g. move_by"
	_name_edit.custom_minimum_size = Vector2(180, 0)
	NCETheme.style_line_edit(_name_edit)
	_name_edit.text_changed.connect(func(_t: String) -> void: _refresh_signature_preview())
	fields_row.add_child(_name_edit)

	var ret_lbl := Label.new()
	ret_lbl.text = "Return"
	ret_lbl.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	fields_row.add_child(ret_lbl)

	_return_opt = OptionButton.new()
	_return_opt.focus_mode = Control.FOCUS_NONE
	for pair: Array in _RETURN_TYPE_ITEMS:
		var idx: int = _return_opt.item_count
		_return_opt.add_item(str(pair[0]))
		_return_opt.set_item_metadata(idx, int(pair[1]))
	_return_opt.item_selected.connect(func(_i: int) -> void: _refresh_signature_preview())
	fields_row.add_child(_return_opt)

	var scope_lbl := Label.new()
	scope_lbl.text = "Scope"
	scope_lbl.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	fields_row.add_child(scope_lbl)

	_scope_opt = OptionButton.new()
	_scope_opt.focus_mode = Control.FOCUS_NONE
	_scope_opt.add_item("This Script Only")
	_scope_opt.set_item_metadata(0, "script")
	_scope_opt.add_item("Local Project Library")
	_scope_opt.set_item_metadata(1, "local")
	_scope_opt.add_item("Global Library (All Projects)")
	_scope_opt.set_item_metadata(2, "global")
	_scope_opt.select(2)
	fields_row.add_child(_scope_opt)

	_desc_edit = LineEdit.new()
	_desc_edit.placeholder_text = "Optional description..."
	NCETheme.style_line_edit(_desc_edit)
	hdr_vbox.add_child(_desc_edit)

	# Parameters row.
	var params_hdr := HBoxContainer.new()
	params_hdr.add_theme_constant_override("separation", 8)
	hdr_vbox.add_child(params_hdr)

	var p_lbl := Label.new()
	p_lbl.text = "Parameters"
	p_lbl.add_theme_color_override("font_color", NCETheme.TEXT_PRIMARY)
	p_lbl.add_theme_font_size_override("font_size", 12)
	params_hdr.add_child(p_lbl)

	var add_param_btn := Button.new()
	add_param_btn.text = "+ Add Parameter"
	add_param_btn.focus_mode = Control.FOCUS_NONE
	add_param_btn.add_theme_font_size_override("font_size", 11)
	NCETheme.style_button(add_param_btn, NCETheme.ACCENT_CYAN)
	add_param_btn.pressed.connect(func() -> void:
		_add_param_row("param_%d" % (_param_rows.size() + 1), NCETypes.SocketType.FLOAT, "0.0")
		_refresh_signature_preview()
	)
	params_hdr.add_child(add_param_btn)

	_params_vbox = VBoxContainer.new()
	_params_vbox.add_theme_constant_override("separation", 4)
	hdr_vbox.add_child(_params_vbox)

	# Body drop canvas card.
	var body_label := Label.new()
	body_label.text = "Custom Block Body  (click or drag any block from the left palette here)"
	body_label.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	body_label.add_theme_font_size_override("font_size", 12)
	root.add_child(body_label)

	_body_scroll = ScrollContainer.new()
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(_body_scroll)

	_body_drop_panel = PanelContainer.new()
	_body_drop_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_drop_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_drop_panel.custom_minimum_size = Vector2(360, 120)
	_body_drop_panel.add_theme_stylebox_override("panel", NCETheme.make_body_drop_zone_style(Color(0.18, 0.72, 0.78), false))
	_body_drop_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_body_scroll.add_child(_body_drop_panel)

	var body_stack := Control.new()
	body_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_stack.mouse_filter = Control.MOUSE_FILTER_PASS
	_body_drop_panel.add_child(body_stack)

	_body_vbox = VBoxContainer.new()
	_body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_vbox.add_theme_constant_override("separation", 6)
	_body_vbox.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_body_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	body_stack.add_child(_body_vbox)

	_body_empty_lbl = Label.new()
	_body_empty_lbl.text = "Drop statements here to define this custom block.\nTip: type a parameter name (like 'offset') inside any block socket to use it."
	_body_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body_empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body_empty_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body_empty_lbl.add_theme_color_override("font_color", NCETheme.TEXT_DIM)
	_body_empty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_stack.add_child(_body_empty_lbl)

	# Bottom actions bar.
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	root.add_child(footer)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(cancel_btn)
	cancel_btn.pressed.connect(func() -> void: editor_closed.emit())
	footer.add_child(cancel_btn)

	var export_btn := Button.new()
	export_btn.text = "Export Block JSON"
	export_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(export_btn, Color(0.506, 0.549, 0.973))
	export_btn.pressed.connect(_on_export_pressed)
	footer.add_child(export_btn)

	var save_btn := Button.new()
	save_btn.text = "Save Custom Block"
	save_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(save_btn, Color(0.290, 0.871, 0.502))
	save_btn.pressed.connect(func() -> void:
		var entry: Dictionary = build_current_entry()
		function_saved.emit(entry)
	)
	footer.add_child(save_btn)

	_export_dialog = EditorFileDialog.new()
	_export_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_export_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_export_dialog.add_filter("*.json", "NCE Block JSON")
	_export_dialog.file_selected.connect(_on_export_file_selected)
	add_child(_export_dialog)


func _add_param_row(p_name: String, p_type: int, p_default_text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_params_vbox.add_child(row)

	var name_le := LineEdit.new()
	name_le.text = p_name
	name_le.placeholder_text = "param_name"
	name_le.custom_minimum_size = Vector2(140, 0)
	NCETheme.style_line_edit(name_le)
	name_le.text_changed.connect(func(_t: String) -> void: _refresh_signature_preview())
	row.add_child(name_le)

	var type_opt := OptionButton.new()
	type_opt.focus_mode = Control.FOCUS_NONE
	var sel_idx: int = 0
	for i: int in range(_PARAM_TYPE_ITEMS.size()):
		var pair: Array = _PARAM_TYPE_ITEMS[i]
		type_opt.add_item(str(pair[0]))
		type_opt.set_item_metadata(i, int(pair[1]))
		if int(pair[1]) == p_type:
			sel_idx = i
	type_opt.select(sel_idx)
	type_opt.item_selected.connect(func(_i: int) -> void: _refresh_signature_preview())
	row.add_child(type_opt)

	var def_le := LineEdit.new()
	def_le.text = p_default_text
	def_le.placeholder_text = "default"
	def_le.custom_minimum_size = Vector2(120, 0)
	NCETheme.style_line_edit(def_le)
	def_le.text_changed.connect(func(_t: String) -> void: _refresh_signature_preview())
	row.add_child(def_le)

	var entry := {
		"row": row,
		"name_edit": name_le,
		"type_opt": type_opt,
		"default_edit": def_le,
	}
	_param_rows.append(entry)

	var del_btn := Button.new()
	del_btn.text = "×"
	del_btn.flat = true
	del_btn.focus_mode = Control.FOCUS_NONE
	del_btn.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	del_btn.add_theme_color_override("font_hover_color", NCETheme.DANGER)
	del_btn.pressed.connect(func() -> void:
		_param_rows.erase(entry)
		row.queue_free()
		_refresh_signature_preview()
	)
	row.add_child(del_btn)


func _clear_state() -> void:
	for row: Dictionary in _param_rows:
		var r: Node = row.get("row", null) as Node
		if r != null and is_instance_valid(r):
			r.queue_free()
	_param_rows.clear()

	if _body_vbox != null:
		for child: Node in _body_vbox.get_children():
			child.queue_free()
	_body_block_views.clear()
	_refresh_body_empty_hint()


func _sync_body_views_list() -> void:
	_body_block_views = get_body_block_views()
	_refresh_body_empty_hint()


func _refresh_body_empty_hint() -> void:
	if _body_empty_lbl != null:
		_body_empty_lbl.visible = get_body_block_views().is_empty()


func _refresh_signature_preview() -> void:
	if _sig_preview == null:
		return
	var clean: String = NCELibrary.sanitize_func_name(_name_edit.text if not _name_edit.text.is_empty() else "custom_func")
	var ret_str: String = NCELibrary.return_type_to_gd(_get_selected_return_type())
	var parts: Array[String] = []
	for row: Dictionary in _param_rows:
		var pn: String = NCELibrary.sanitize_func_name((row["name_edit"] as LineEdit).text)
		var pt: int = int((row["type_opt"] as OptionButton).get_selected_metadata())
		parts.append("%s: %s" % [pn, NCETypes.socket_type_to_gd_type(pt as NCETypes.SocketType)])
	_sig_preview.text = "func %s(%s) -> %s:" % [clean, ", ".join(parts), ret_str]


func _select_return_type(ret_val: int) -> void:
	for i: int in range(_return_opt.item_count):
		if int(_return_opt.get_item_metadata(i)) == ret_val:
			_return_opt.select(i)
			return
	_return_opt.select(0)


func _get_selected_return_type() -> int:
	if _return_opt == null or _return_opt.selected < 0:
		return NCELibrary.RETURN_VOID
	return int(_return_opt.get_selected_metadata())


func _select_scope(scope: String) -> void:
	for i: int in range(_scope_opt.item_count):
		if str(_scope_opt.get_item_metadata(i)) == scope:
			_scope_opt.select(i)
			return
	_scope_opt.select(2)


func _get_selected_scope() -> String:
	if _scope_opt == null or _scope_opt.selected < 0:
		return "local"
	return str(_scope_opt.get_selected_metadata())


func _on_export_pressed() -> void:
	var entry: Dictionary = build_current_entry()
	if _export_dialog != null:
		_export_dialog.current_file = "%s.json" % str(entry["id"])
		_export_dialog.popup_centered_ratio(0.55)


func _on_export_file_selected(target_path: String) -> void:
	var entry: Dictionary = build_current_entry()
	var file: FileAccess = FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		push_error("NCEFunctionEditor: Failed to export block JSON to %s" % target_path)
		return
	file.store_string(JSON.stringify(entry, "\t") + "\n")
	file.close()
	print("NCE: Exported custom block JSON to %s" % target_path)


func _default_to_edit_text(val: Variant) -> String:
	if val == null:
		return ""
	if val is Vector3:
		var v: Vector3 = val
		return "Vector3(%.1f, %.1f, %.1f)" % [v.x, v.y, v.z]
	if val is Vector2:
		var v: Vector2 = val
		return "Vector2(%.1f, %.1f)" % [v.x, v.y]
	return str(val)


func _parse_default_text(text: String, p_type: NCETypes.SocketType) -> Variant:
	var t: String = text.strip_edges()
	if t.is_empty():
		return NCETypes.default_value_for_type(p_type)
	match p_type:
		NCETypes.SocketType.INT:
			return t.to_int() if t.is_valid_int() else int(round(t.to_float())) if t.is_valid_float() else 0
		NCETypes.SocketType.FLOAT, NCETypes.SocketType.NUMBER:
			return t.to_float() if t.is_valid_float() else 0.0
		NCETypes.SocketType.BOOL:
			return t.to_lower() == "true" or t == "1"
		NCETypes.SocketType.STRING:
			return text
		NCETypes.SocketType.VECTOR2:
			if t.begins_with("Vector2(") and t.ends_with(")"):
				var inner: String = t.substr(8, t.length() - 9)
				var parts: PackedStringArray = inner.split(",")
				if parts.size() >= 2:
					return Vector2(parts[0].strip_edges().to_float(), parts[1].strip_edges().to_float())
			return Vector2.ZERO
		NCETypes.SocketType.VECTOR3:
			if t.begins_with("Vector3(") and t.ends_with(")"):
				var inner3: String = t.substr(8, t.length() - 9)
				var parts3: PackedStringArray = inner3.split(",")
				if parts3.size() >= 3:
					return Vector3(
						parts3[0].strip_edges().to_float(),
						parts3[1].strip_edges().to_float(),
						parts3[2].strip_edges().to_float()
					)
			return Vector3.ZERO
		_:
			if t == "true":
				return true
			if t == "false":
				return false
			if t.is_valid_int():
				return t.to_int()
			if t.is_valid_float():
				return t.to_float()
			return text

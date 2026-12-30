@tool
class_name NCEBlockView
extends PanelContainer
## Single generic data-driven UI view that renders any NCEBlockInstance
## using its NCEBlockDef from NCERegistry.

signal block_changed(view: NCEBlockView)
signal block_drag_started(view: NCEBlockView, global_mouse_pos: Vector2)
signal block_drag_ended(view: NCEBlockView, global_mouse_pos: Vector2)
signal block_selected(view: NCEBlockView)
signal block_deleted(view: NCEBlockView)
signal custom_func_new_requested(caller_view: NCEBlockView)
signal custom_func_edit_requested(caller_view: NCEBlockView, func_name: String)

const _DRAG_THRESHOLD := 4.0

var instance: NCEBlockInstance = null
var def: NCEBlockDef = null
var registry: NCERegistry = null
var is_selected: bool = false
var _func_list_provider: Callable = Callable()

var _root_vbox: VBoxContainer = null
var _header_panel: PanelContainer = null
var _delete_btn: Button = null
var _body_panel: PanelContainer = null
var _body_vbox: VBoxContainer = null
var _branches_vbox: VBoxContainer = null
var _else_panel: PanelContainer = null
var _else_vbox: VBoxContainer = null

## Maps socket_name (String) -> { "slot": PanelContainer, "type": int, "literal": Control, "nested_holder": Control, "nested_view": NCEBlockView }
var _socket_slots: Dictionary = {}
## Tracks branch entries: { "condition_input": LineEdit, "body_panel": PanelContainer, "body_vbox": VBoxContainer, "collapsed": bool }
var _branch_entries: Array[Dictionary] = []

var _is_hovered: bool = false
var _press_pending: bool = false
var _drag_active: bool = false
var _press_global_pos: Vector2 = Vector2.ZERO
var _else_collapsed: bool = false
var _is_building: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	if instance != null and registry != null and _root_vbox == null:
		_rebuild_ui()


## Binds this view to an NCEBlockInstance and builds its UI from NCERegistry.
func bind(p_instance: NCEBlockInstance, p_registry: NCERegistry) -> void:
	instance = p_instance
	registry = p_registry
	def = registry.get_def(instance.def_id) if (instance != null and registry != null) else null
	if def == null and instance != null:
		# Graceful fallback definition for unknown blocks loaded from disk.
		def = NCEBlockDef.create(
			instance.def_id,
			String(instance.def_id),
			"Unknown",
			NCETypes.BlockKind.STATEMENT,
			NCETheme.DANGER,
			String(instance.def_id)
		)
	_rebuild_ui()


## Updates selection visual state and delete-button visibility.
func set_selected(selected: bool) -> void:
	is_selected = selected
	_refresh_card_style()
	_refresh_delete_visibility()


## Clears internal drag flags after workspace completes or cancels a drag operation.
func reset_drag_state() -> void:
	_press_pending = false
	_drag_active = false


## Returns the socket slot metadata dictionary for workspace hit-testing.
func get_socket_slots() -> Dictionary:
	return _socket_slots


## Sets the provider Callable returning Array[Dictionary] of available custom functions
## (script + local library + global library) for smart `custom_func_call` dropdowns.
func set_func_list_provider(provider: Callable) -> void:
	if _func_list_provider == provider:
		return
	_func_list_provider = provider
	if def != null and def.id == &"custom_func_call" and _root_vbox != null:
		_rebuild_ui()


## Returns the effective return type for socket compatibility checks (respecting selected custom funcs).
func get_effective_return_type() -> NCETypes.SocketType:
	if def != null and def.id == &"custom_func_call" and instance != null:
		var ret_raw: Variant = instance.custom_meta.get("return_type", NCELibrary.RETURN_VOID)
		if ret_raw is int or ret_raw is float:
			var r_int: int = int(ret_raw)
			if r_int >= 0:
				return r_int as NCETypes.SocketType
		return NCETypes.SocketType.ANY
	if def != null:
		return def.return_type
	return NCETypes.SocketType.ANY


## Applies a custom function entry dictionary to a `custom_func_call` block and rebuilds its typed sockets.
func apply_custom_function_entry(entry: Dictionary) -> void:
	if instance == null or def == null or def.id != &"custom_func_call":
		return
	var fn_name: String = str(entry.get("func_name", ""))
	if fn_name.is_empty():
		return
	instance.custom_meta["func_name"] = fn_name
	instance.custom_meta["entry_id"] = str(entry.get("id", ""))
	instance.custom_meta["return_type"] = int(entry.get("return_type", NCELibrary.RETURN_VOID))

	var param_defs: Array[Dictionary] = []
	var param_names: Array[String] = []
	var raw_params: Variant = entry.get("params", [])
	if raw_params is Array:
		for p_var: Variant in raw_params:
			if p_var is Dictionary:
				var p: Dictionary = p_var
				var p_name: String = str(p.get("name", "param"))
				var p_type: int = int(p.get("type", NCETypes.SocketType.ANY))
				var p_default: Variant = p.get("default_value", null)
				param_defs.append({
					"name": p_name,
					"type": p_type,
					"default_value": p_default,
				})
				param_names.append(p_name)
				if not instance.inputs.has(p_name):
					instance.inputs[p_name] = NCEBlockInstance._deserialize_value(p_default)

	instance.custom_meta["param_defs"] = param_defs
	instance.custom_meta["param_names"] = param_names
	instance.inputs["name"] = fn_name
	_rebuild_ui()
	block_changed.emit(self)


## Rebuilds the dropdown/sockets on `custom_func_call` blocks when the library changes.
func refresh_custom_func_dropdown() -> void:
	if def != null and def.id == &"custom_func_call":
		_rebuild_ui()


## Highlights a specific socket pill: 0 = normal, 1 = compatible, 2 = incompatible.
func set_socket_highlight(socket_name: String, state: int) -> void:
	if not _socket_slots.has(socket_name):
		return
	var entry: Dictionary = _socket_slots[socket_name]
	var slot: PanelContainer = entry["slot"]
	var s_type: NCETypes.SocketType = entry["type"] as NCETypes.SocketType
	slot.add_theme_stylebox_override("panel", NCETheme.make_socket_pill_style(s_type, state))


## Highlights or unhighlights a C-block body / else / branch drop zone.
func set_zone_highlight(panel: PanelContainer, highlighted: bool) -> void:
	if panel == null or def == null:
		return
	panel.add_theme_stylebox_override("panel", NCETheme.make_body_drop_zone_style(def.color, highlighted))


## Clears all drop highlights on this view (sockets and body drop zones).
func clear_all_highlights() -> void:
	for s_name: Variant in _socket_slots.keys():
		set_socket_highlight(str(s_name), 0)
	if _body_panel != null:
		set_zone_highlight(_body_panel, false)
	if _else_panel != null:
		set_zone_highlight(_else_panel, false)
	for entry: Dictionary in _branch_entries:
		var b_panel: PanelContainer = entry.get("body_panel", null) as PanelContainer
		if b_panel != null:
			set_zone_highlight(b_panel, false)


## Returns all body/branch/else drop zones exposed by this block for drag-and-drop hit-testing.
func get_body_drop_zones() -> Array[Dictionary]:
	var zones: Array[Dictionary] = []
	if _body_panel != null and _body_vbox != null and _body_panel.visible:
		zones.append({
			"owner": self,
			"kind": "body",
			"branch_index": -1,
			"panel": _body_panel,
			"vbox": _body_vbox,
		})
	for i: int in range(_branch_entries.size()):
		var entry: Dictionary = _branch_entries[i]
		var bp: PanelContainer = entry.get("body_panel", null) as PanelContainer
		var bv: VBoxContainer = entry.get("body_vbox", null) as VBoxContainer
		if bp != null and bv != null and bp.visible:
			zones.append({
				"owner": self,
				"kind": "branch",
				"branch_index": i,
				"panel": bp,
				"vbox": bv,
			})
	if _else_panel != null and _else_vbox != null and _else_panel.visible:
		zones.append({
			"owner": self,
			"kind": "else",
			"branch_index": -1,
			"panel": _else_panel,
			"vbox": _else_vbox,
		})
	return zones


## Returns every direct nested NCEBlockView (inside sockets, body, branches, or else).
func get_child_block_views() -> Array[NCEBlockView]:
	var out: Array[NCEBlockView] = []
	for s_name: Variant in _socket_slots.keys():
		var entry: Dictionary = _socket_slots[s_name]
		var nv: NCEBlockView = entry.get("nested_view", null) as NCEBlockView
		if nv != null and is_instance_valid(nv):
			out.append(nv)
	if _body_vbox != null:
		for child: Node in _body_vbox.get_children():
			if child is NCEBlockView:
				out.append(child as NCEBlockView)
	for entry: Dictionary in _branch_entries:
		var bv: VBoxContainer = entry.get("body_vbox", null) as VBoxContainer
		if bv != null:
			for child: Node in bv.get_children():
				if child is NCEBlockView:
					out.append(child as NCEBlockView)
	if _else_vbox != null:
		for child: Node in _else_vbox.get_children():
			if child is NCEBlockView:
				out.append(child as NCEBlockView)
	return out


## Plugs a VALUE NCEBlockView into `socket_name`, replacing any literal widget visibility.
func attach_value_block(socket_name: String, value_view: NCEBlockView) -> void:
	if not _socket_slots.has(socket_name) or value_view == null:
		return
	var entry: Dictionary = _socket_slots[socket_name]
	var existing: NCEBlockView = entry.get("nested_view", null) as NCEBlockView
	if existing != null and existing != value_view and is_instance_valid(existing):
		existing.queue_free()

	var literal: Control = entry["literal"] as Control
	var holder: Control = entry["nested_holder"] as Control
	if literal != null:
		literal.visible = false
	if value_view.get_parent() != null:
		value_view.get_parent().remove_child(value_view)
	holder.add_child(value_view)
	holder.visible = true
	entry["nested_view"] = value_view
	instance.inputs[socket_name] = value_view.instance
	block_changed.emit(self)


## Detaches and returns the nested NCEBlockView inside `socket_name`, restoring the literal control.
func detach_value_block(socket_name: String) -> NCEBlockView:
	if not _socket_slots.has(socket_name):
		return null
	var entry: Dictionary = _socket_slots[socket_name]
	var nv: NCEBlockView = entry.get("nested_view", null) as NCEBlockView
	if nv == null:
		return null
	if nv.get_parent() != null:
		nv.get_parent().remove_child(nv)
	entry["nested_view"] = null
	var holder: Control = entry["nested_holder"] as Control
	var literal: Control = entry["literal"] as Control
	if holder != null:
		holder.visible = false
	if literal != null:
		literal.visible = true
	var socket_def: Dictionary = def.get_socket(socket_name) if def != null else {}
	instance.inputs[socket_name] = socket_def.get("default_value", null)
	block_changed.emit(self)
	return nv


## Inserts a statement NCEBlockView into one of this block's body VBoxContainers at `index`.
func insert_statement_view(target_vbox: VBoxContainer, stmt_view: NCEBlockView, index: int) -> void:
	if target_vbox == null or stmt_view == null:
		return
	if stmt_view.get_parent() != null:
		stmt_view.get_parent().remove_child(stmt_view)
	target_vbox.add_child(stmt_view)
	var clamped_idx: int = clampi(index, 0, target_vbox.get_child_count() - 1)
	target_vbox.move_child(stmt_view, clamped_idx)
	sync_model_from_ui()
	block_changed.emit(self)


## Removes `child_view` from whichever socket or body container currently owns it.
func remove_child_view(child_view: NCEBlockView) -> bool:
	if child_view == null:
		return false
	for s_name: Variant in _socket_slots.keys():
		var entry: Dictionary = _socket_slots[s_name]
		if entry.get("nested_view", null) == child_view:
			detach_value_block(str(s_name))
			return true
	if _body_vbox != null and child_view.get_parent() == _body_vbox:
		_body_vbox.remove_child(child_view)
		sync_model_from_ui()
		block_changed.emit(self)
		return true
	if _else_vbox != null and child_view.get_parent() == _else_vbox:
		_else_vbox.remove_child(child_view)
		sync_model_from_ui()
		block_changed.emit(self)
		return true
	for entry: Dictionary in _branch_entries:
		var bv: VBoxContainer = entry.get("body_vbox", null) as VBoxContainer
		if bv != null and child_view.get_parent() == bv:
			bv.remove_child(child_view)
			sync_model_from_ui()
			block_changed.emit(self)
			return true
	return false


## Recursively synchronizes instance.body, instance.else_body, instance.branches, and nested inputs
## from the live child NCEBlockView hierarchy.
func sync_model_from_ui() -> void:
	if instance == null:
		return

	# Sync nested VALUE block references in inputs.
	for s_name: Variant in _socket_slots.keys():
		var key: String = str(s_name)
		var entry: Dictionary = _socket_slots[key]
		var nv: NCEBlockView = entry.get("nested_view", null) as NCEBlockView
		if nv != null and is_instance_valid(nv):
			nv.sync_model_from_ui()
			instance.inputs[key] = nv.instance

	# Sync main C-block body.
	if _body_vbox != null:
		var body_arr: Array[NCEBlockInstance] = []
		for child: Node in _body_vbox.get_children():
			if child is NCEBlockView:
				var cv: NCEBlockView = child
				cv.sync_model_from_ui()
				body_arr.append(cv.instance)
		instance.body = body_arr

	# Sync elif / match branches.
	if not _branch_entries.is_empty():
		var branch_arr: Array[Dictionary] = []
		for i: int in range(_branch_entries.size()):
			var entry: Dictionary = _branch_entries[i]
			var bv: VBoxContainer = entry.get("body_vbox", null) as VBoxContainer
			var b_body: Array[NCEBlockInstance] = []
			if bv != null:
				for child: Node in bv.get_children():
					if child is NCEBlockView:
						var cv: NCEBlockView = child
						cv.sync_model_from_ui()
						b_body.append(cv.instance)
			var cond_val: Variant = instance.branches[i].get("condition", true) if i < instance.branches.size() else true
			branch_arr.append({
				"condition": cond_val,
				"body": b_body,
			})
		instance.branches = branch_arr
	elif def != null and (def.has_elif or def.is_repeatable_branches):
		instance.branches = []

	# Sync else body.
	if _else_vbox != null:
		var else_arr: Array[NCEBlockInstance] = []
		for child: Node in _else_vbox.get_children():
			if child is NCEBlockView:
				var cv: NCEBlockView = child
				cv.sync_model_from_ui()
				else_arr.append(cv.instance)
		instance.else_body = else_arr


# ------------------------------------------------------------------------------
# UI Construction
# ------------------------------------------------------------------------------
func _rebuild_ui() -> void:
	_is_building = true
	for child: Node in get_children():
		child.queue_free()

	_socket_slots.clear()
	_branch_entries.clear()
	_body_panel = null
	_body_vbox = null
	_branches_vbox = null
	_else_panel = null
	_else_vbox = null

	if def == null or instance == null:
		_is_building = false
		return

	_refresh_card_style()

	_root_vbox = VBoxContainer.new()
	_root_vbox.add_theme_constant_override("separation", 5)
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_root_vbox)

	_build_header()

	if def.has_body:
		_build_main_body()

	if def.has_elif or def.is_repeatable_branches:
		_build_branches_section()

	if def.has_else:
		_build_else_section()

	_refresh_delete_visibility()
	_is_building = false


func _build_header() -> void:
	var is_value: bool = (def.kind == NCETypes.BlockKind.VALUE)
	var is_hat: bool = (def.kind == NCETypes.BlockKind.HAT)

	_header_panel = PanelContainer.new()
	_header_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_header_panel.mouse_default_cursor_shape = Control.CURSOR_DRAG
	if not is_value:
		_header_panel.add_theme_stylebox_override("panel", NCETheme.make_block_header_style(def.color, def.kind))
	else:
		var empty_sb := StyleBoxEmpty.new()
		_header_panel.add_theme_stylebox_override("panel", empty_sb)
	_header_panel.gui_input.connect(_on_header_gui_input)
	_root_vbox.add_child(_header_panel)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 7)
	header_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_header_panel.add_child(header_row)

	# Subtle drag handle glyph.
	var grip := Label.new()
	grip.text = "⋮⋮"
	grip.add_theme_color_override("font_color", Color(def.color.r, def.color.g, def.color.b, 0.80))
	grip.add_theme_font_size_override("font_size", 11)
	grip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(grip)

	# Distinct EVENT badge on Hat blocks.
	if is_hat:
		var hat_badge := PanelContainer.new()
		hat_badge.add_theme_stylebox_override("panel", NCETheme.make_kind_badge_style(def.color))
		hat_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hat_lbl := Label.new()
		hat_lbl.text = "EVENT"
		hat_lbl.add_theme_color_override("font_color", def.color.lightened(0.35))
		hat_lbl.add_theme_font_size_override("font_size", 9)
		hat_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hat_badge.add_child(hat_lbl)
		header_row.add_child(hat_badge)

	# Block title.
	var title_lbl := Label.new()
	title_lbl.text = "Custom Block" if def.id == &"custom_func_call" else def.title
	title_lbl.add_theme_color_override("font_color", NCETheme.TEXT_PRIMARY)
	title_lbl.add_theme_font_size_override("font_size", 12 if is_value else 13)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(title_lbl)

	# Smart dropdown + dynamic parameter sockets for custom_func_call blocks.
	if def.id == &"custom_func_call":
		_build_custom_func_call_controls(header_row)
	else:
		# Standard inline sockets.
		for socket: Dictionary in def.sockets:
			_add_socket_control(header_row, socket)

	# Subtle return-type pill badge for VALUE blocks.
	if is_value:
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", NCETheme.make_type_badge_style(def.return_type))
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_lbl := Label.new()
		badge_lbl.text = NCETypes.socket_type_name(def.return_type).to_lower()
		badge_lbl.add_theme_color_override("font_color", NCETheme.get_socket_color(def.return_type))
		badge_lbl.add_theme_font_size_override("font_size", 9)
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(badge_lbl)
		header_row.add_child(badge)

	# Spacer pushes delete button cleanly to the right edge.
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(spacer)

	_delete_btn = Button.new()
	_delete_btn.text = "×"
	_delete_btn.flat = true
	_delete_btn.tooltip_text = "Delete block"
	_delete_btn.custom_minimum_size = Vector2(20, 20)
	_delete_btn.focus_mode = Control.FOCUS_NONE
	_delete_btn.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	_delete_btn.add_theme_color_override("font_hover_color", NCETheme.DANGER)
	_delete_btn.add_theme_font_size_override("font_size", 14)
	_delete_btn.pressed.connect(func() -> void: block_deleted.emit(self))
	header_row.add_child(_delete_btn)


func _build_custom_func_call_controls(header_row: HBoxContainer) -> void:
	var funcs: Array = []
	if _func_list_provider.is_valid():
		var res: Variant = _func_list_provider.call()
		if res is Array:
			funcs = res as Array

	var current_fn: String = str(instance.custom_meta.get("func_name", ""))
	var dropdown := OptionButton.new()
	dropdown.focus_mode = Control.FOCUS_NONE
	dropdown.custom_minimum_size = Vector2(138, 0)
	dropdown.add_theme_font_size_override("font_size", 11)

	var selected_idx: int = -1
	var entry_by_idx: Array[Dictionary] = []
	for i: int in range(funcs.size()):
		if funcs[i] is Dictionary:
			var e: Dictionary = funcs[i] as Dictionary
			var scope: String = str(e.get("scope", "local"))
			var tag: String = "[G]" if scope == "global" else ("[L]" if scope == "local" else "[S]")
			var label: String = "%s %s" % [str(e.get("func_name", e.get("display_name", "fn"))), tag]
			var item_idx: int = dropdown.item_count
			dropdown.add_item(label)
			dropdown.set_item_metadata(item_idx, str(e.get("func_name", "")))
			entry_by_idx.append(e)
			if str(e.get("func_name", "")) == current_fn and not current_fn.is_empty():
				selected_idx = item_idx

	if not entry_by_idx.is_empty():
		dropdown.add_separator()
		entry_by_idx.append({})
	var new_idx: int = dropdown.item_count
	dropdown.add_item("+ New Custom Block")
	dropdown.set_item_metadata(new_idx, "__new__")
	entry_by_idx.append({})

	if selected_idx >= 0:
		dropdown.select(selected_idx)
	else:
		dropdown.select(new_idx)

	var prev_idx: int = dropdown.selected
	dropdown.item_selected.connect(func(idx: int) -> void:
		var meta: String = str(dropdown.get_item_metadata(idx))
		if meta == "__new__":
			dropdown.select(prev_idx)
			custom_func_new_requested.emit(self)
			return
		if idx >= 0 and idx < entry_by_idx.size() and not entry_by_idx[idx].is_empty():
			apply_custom_function_entry(entry_by_idx[idx])
	)
	header_row.add_child(dropdown)

	var edit_btn := Button.new()
	edit_btn.text = "✎"
	edit_btn.tooltip_text = "Edit custom block"
	edit_btn.flat = true
	edit_btn.focus_mode = Control.FOCUS_NONE
	edit_btn.custom_minimum_size = Vector2(22, 20)
	edit_btn.disabled = (selected_idx < 0)
	edit_btn.add_theme_color_override("font_color", NCETheme.ACCENT_CYAN if not edit_btn.disabled else NCETheme.TEXT_DIM)
	edit_btn.pressed.connect(func() -> void:
		if not current_fn.is_empty():
			custom_func_edit_requested.emit(self, current_fn)
	)
	header_row.add_child(edit_btn)

	# Render dynamic typed sockets matching the selected function's parameters.
	var raw_pdefs: Variant = instance.custom_meta.get("param_defs", [])
	if raw_pdefs is Array and not (raw_pdefs as Array).is_empty():
		for p_var: Variant in raw_pdefs:
			if p_var is Dictionary:
				var p: Dictionary = p_var
				var p_name: String = str(p.get("name", "param"))
				var p_type: NCETypes.SocketType = int(p.get("type", NCETypes.SocketType.ANY)) as NCETypes.SocketType
				var p_def: Variant = NCEBlockInstance._deserialize_value(p.get("default_value", null))
				var sock := NCEBlockDef.make_socket(p_name, p_name, p_type, p_def)
				_add_socket_control(header_row, sock)


func _add_socket_control(parent_row: HBoxContainer, socket: Dictionary) -> void:
	var s_name: String = str(socket.get("name", ""))
	var s_label: String = str(socket.get("label", s_name))
	var s_type: NCETypes.SocketType = socket.get("type", NCETypes.SocketType.ANY) as NCETypes.SocketType
	var default_val: Variant = socket.get("default_value", null)
	var current_val: Variant = instance.inputs.get(s_name, default_val)

	var slot := PanelContainer.new()
	slot.tooltip_text = "%s (%s)" % [s_label, NCETypes.socket_type_name(s_type)]
	slot.add_theme_stylebox_override("panel", NCETheme.make_socket_pill_style(s_type, 0))
	slot.mouse_filter = Control.MOUSE_FILTER_PASS
	parent_row.add_child(slot)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 5)
	slot_row.mouse_filter = Control.MOUSE_FILTER_PASS
	slot.add_child(slot_row)

	var type_badge := PanelContainer.new()
	type_badge.add_theme_stylebox_override("panel", NCETheme.make_type_badge_style(s_type))
	type_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var type_lbl := Label.new()
	type_lbl.text = NCETheme.get_socket_short_tag(s_type)
	type_lbl.add_theme_color_override("font_color", NCETheme.get_socket_color(s_type))
	type_lbl.add_theme_font_size_override("font_size", 9)
	type_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	type_badge.add_child(type_lbl)
	slot_row.add_child(type_badge)

	var lbl := Label.new()
	lbl.text = s_label
	lbl.add_theme_color_override("font_color", NCETheme.TEXT_PRIMARY.darkened(0.18))
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_row.add_child(lbl)

	var literal_ctrl: Control = _create_literal_editor(s_name, s_type, current_val)
	slot_row.add_child(literal_ctrl)

	var nested_holder := HBoxContainer.new()
	nested_holder.mouse_filter = Control.MOUSE_FILTER_PASS
	nested_holder.visible = false
	slot_row.add_child(nested_holder)

	var nested_view: NCEBlockView = null
	if current_val is NCEBlockInstance:
		nested_view = NCEBlockView.new()
		nested_view.bind(current_val as NCEBlockInstance, registry)
		nested_holder.add_child(nested_view)
		nested_holder.visible = true
		literal_ctrl.visible = false

	_socket_slots[s_name] = {
		"slot": slot,
		"type": s_type,
		"literal": literal_ctrl,
		"nested_holder": nested_holder,
		"nested_view": nested_view,
	}


func _create_literal_editor(
	socket_name: String,
	socket_type: NCETypes.SocketType,
	current_val: Variant
) -> Control:
	if socket_type == NCETypes.SocketType.BOOL:
		var cb := CheckBox.new()
		cb.button_pressed = bool(current_val) if (current_val is bool) else false
		cb.text = "true" if cb.button_pressed else "false"
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_font_size_override("font_size", 11)
		cb.toggled.connect(func(pressed: bool) -> void:
			cb.text = "true" if pressed else "false"
			if not _is_building:
				instance.inputs[socket_name] = pressed
				block_changed.emit(self)
		)
		return cb

	if socket_type == NCETypes.SocketType.INT:
		var sp := SpinBox.new()
		sp.step = 1.0
		sp.rounded = true
		sp.allow_greater = true
		sp.allow_lesser = true
		sp.value = float(current_val) if (current_val is int or current_val is float) else 0.0
		NCETheme.style_spin_box(sp, NCETheme.SOCKET_SPIN_INT_MIN_WIDTH)
		sp.value_changed.connect(func(v: float) -> void:
			if not _is_building:
				instance.inputs[socket_name] = int(round(v))
				block_changed.emit(self)
		)
		return sp

	if socket_type == NCETypes.SocketType.FLOAT or socket_type == NCETypes.SocketType.NUMBER:
		var spf := SpinBox.new()
		spf.step = 0.1
		spf.allow_greater = true
		spf.allow_lesser = true
		spf.value = float(current_val) if (current_val is int or current_val is float) else 0.0
		NCETheme.style_spin_box(spf, NCETheme.SOCKET_SPIN_FLOAT_MIN_WIDTH)
		spf.value_changed.connect(func(v: float) -> void:
			if not _is_building:
				instance.inputs[socket_name] = v
				block_changed.emit(self)
		)
		return spf

	var edit := LineEdit.new()
	var is_compound: bool = (
		current_val is Vector2
		or current_val is Vector2i
		or current_val is Vector3
		or current_val is Vector3i
		or current_val is Vector4
		or current_val is Color
	)
	edit.custom_minimum_size = Vector2(
		NCETheme.SOCKET_VECTOR_MIN_WIDTH if is_compound else NCETheme.SOCKET_LINE_EDIT_MIN_WIDTH,
		0
	)
	edit.expand_to_text_length = true
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_font_size_override("font_size", 11)
	NCETheme.style_line_edit(edit)

	if current_val is NCEBlockInstance:
		edit.text = ""
		edit.placeholder_text = "nested"
	elif current_val == null:
		edit.text = ""
		edit.placeholder_text = "null"
	elif current_val is NodePath:
		edit.text = String(current_val)
		edit.placeholder_text = "NodePath"
	elif current_val is StringName:
		edit.text = String(current_val)
		edit.placeholder_text = "StringName"
	elif current_val is Vector3:
		var v3: Vector3 = current_val
		edit.text = ""
		edit.placeholder_text = "(%.1f, %.1f, %.1f)" % [v3.x, v3.y, v3.z]
	elif current_val is Vector2:
		var v2: Vector2 = current_val
		edit.text = ""
		edit.placeholder_text = "(%.1f, %.1f)" % [v2.x, v2.y]
	else:
		edit.text = str(current_val)

	edit.text_changed.connect(func(new_text: String) -> void:
		if _is_building:
			return
		instance.inputs[socket_name] = _parse_literal_text(new_text, socket_type)
		block_changed.emit(self)
	)
	return edit


func _parse_literal_text(text: String, socket_type: NCETypes.SocketType) -> Variant:
	match socket_type:
		NCETypes.SocketType.NODE_PATH:
			return NodePath(text)
		NCETypes.SocketType.STRING_NAME:
			return StringName(text)
		NCETypes.SocketType.STRING, NCETypes.SocketType.NODE, NCETypes.SocketType.CALLABLE:
			return text
		NCETypes.SocketType.ANY:
			var t: String = text.strip_edges()
			if t.is_empty() or t == "null":
				return null
			if t == "true":
				return true
			if t == "false":
				return false
			if t.is_valid_int():
				return t.to_int()
			if t.is_valid_float():
				return t.to_float()
			return text
		_:
			return text


func _build_main_body() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_vbox.add_child(margin)

	_body_panel = PanelContainer.new()
	_body_panel.custom_minimum_size = Vector2(180, 40)
	_body_panel.add_theme_stylebox_override("panel", NCETheme.make_body_drop_zone_style(def.color, false))
	_body_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(_body_panel)

	_body_vbox = VBoxContainer.new()
	_body_vbox.add_theme_constant_override("separation", 5)
	_body_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_body_panel.add_child(_body_vbox)

	for child_inst: NCEBlockInstance in instance.body:
		if child_inst != null:
			var cv := NCEBlockView.new()
			cv.bind(child_inst, registry)
			_body_vbox.add_child(cv)


func _build_branches_section() -> void:
	_branches_vbox = VBoxContainer.new()
	_branches_vbox.add_theme_constant_override("separation", 4)
	_branches_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_vbox.add_child(_branches_vbox)

	for i: int in range(instance.branches.size()):
		_add_branch_ui(i, instance.branches[i])

	var add_row := HBoxContainer.new()
	add_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_vbox.add_child(add_row)

	var add_btn := Button.new()
	add_btn.text = "+ case" if def.is_repeatable_branches else "+ elif"
	add_btn.focus_mode = Control.FOCUS_NONE
	add_btn.add_theme_font_size_override("font_size", 11)
	NCETheme.style_button(add_btn, def.color)
	add_btn.pressed.connect(_on_add_branch_pressed)
	add_row.add_child(add_btn)


func _add_branch_ui(branch_index: int, branch_data: Dictionary) -> void:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 3)
	section.mouse_filter = Control.MOUSE_FILTER_PASS
	_branches_vbox.add_child(section)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	hdr.mouse_filter = Control.MOUSE_FILTER_PASS
	section.add_child(hdr)

	var fold_btn := Button.new()
	fold_btn.text = "▾"
	fold_btn.flat = true
	fold_btn.focus_mode = Control.FOCUS_NONE
	fold_btn.custom_minimum_size = Vector2(20, 20)
	fold_btn.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	hdr.add_child(fold_btn)

	var kind_lbl := Label.new()
	kind_lbl.text = "case" if def.is_repeatable_branches else "elif"
	kind_lbl.add_theme_color_override("font_color", def.color.lightened(0.25))
	kind_lbl.add_theme_font_size_override("font_size", 12)
	hdr.add_child(kind_lbl)

	var cond_edit := LineEdit.new()
	cond_edit.custom_minimum_size = Vector2(NCETheme.SOCKET_LINE_EDIT_MIN_WIDTH, 0)
	cond_edit.expand_to_text_length = true
	cond_edit.add_theme_font_size_override("font_size", 11)
	NCETheme.style_line_edit(cond_edit)
	var raw_cond: Variant = branch_data.get("condition", "_" if def.is_repeatable_branches else true)
	cond_edit.text = str(raw_cond) if not (raw_cond is NCEBlockInstance) else "<block>"
	cond_edit.text_changed.connect(func(new_text: String) -> void:
		if _is_building or branch_index >= instance.branches.size():
			return
		var parsed: Variant = new_text if def.is_repeatable_branches else _parse_literal_text(new_text, NCETypes.SocketType.ANY)
		instance.branches[branch_index]["condition"] = parsed
		block_changed.emit(self)
	)
	hdr.add_child(cond_edit)

	var rm_btn := Button.new()
	rm_btn.text = "×"
	rm_btn.flat = true
	rm_btn.focus_mode = Control.FOCUS_NONE
	rm_btn.add_theme_color_override("font_color", NCETheme.TEXT_DIM)
	rm_btn.add_theme_color_override("font_hover_color", NCETheme.DANGER)
	rm_btn.pressed.connect(func() -> void:
		if branch_index < instance.branches.size():
			sync_model_from_ui()
			instance.branches.remove_at(branch_index)
			_rebuild_ui()
			block_changed.emit(self)
	)
	hdr.add_child(rm_btn)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	section.add_child(margin)

	var bp := PanelContainer.new()
	bp.custom_minimum_size = Vector2(160, 34)
	bp.add_theme_stylebox_override("panel", NCETheme.make_body_drop_zone_style(def.color, false))
	bp.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(bp)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 5)
	bv.mouse_filter = Control.MOUSE_FILTER_PASS
	bp.add_child(bv)

	var raw_body: Variant = branch_data.get("body", [])
	if raw_body is Array:
		for item: Variant in raw_body:
			if item is NCEBlockInstance:
				var cv := NCEBlockView.new()
				cv.bind(item as NCEBlockInstance, registry)
				bv.add_child(cv)

	fold_btn.pressed.connect(func() -> void:
		bp.visible = not bp.visible
		fold_btn.text = "▾" if bp.visible else "▸"
	)

	_branch_entries.append({
		"condition_input": cond_edit,
		"body_panel": bp,
		"body_vbox": bv,
	})


func _on_add_branch_pressed() -> void:
	sync_model_from_ui()
	var empty_body: Array[NCEBlockInstance] = []
	var default_cond: Variant = "_" if def.is_repeatable_branches else false
	instance.branches.append({
		"condition": default_cond,
		"body": empty_body,
	})
	_rebuild_ui()
	block_changed.emit(self)


func _build_else_section() -> void:
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	hdr.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_vbox.add_child(hdr)

	var fold_btn := Button.new()
	fold_btn.text = "▸" if _else_collapsed else "▾"
	fold_btn.flat = true
	fold_btn.focus_mode = Control.FOCUS_NONE
	fold_btn.custom_minimum_size = Vector2(20, 20)
	fold_btn.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	hdr.add_child(fold_btn)

	var lbl := Label.new()
	lbl.text = "else:"
	lbl.add_theme_color_override("font_color", def.color.lightened(0.25))
	lbl.add_theme_font_size_override("font_size", 12)
	hdr.add_child(lbl)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_vbox.add_child(margin)

	_else_panel = PanelContainer.new()
	_else_panel.custom_minimum_size = Vector2(160, 34)
	_else_panel.visible = not _else_collapsed
	_else_panel.add_theme_stylebox_override("panel", NCETheme.make_body_drop_zone_style(def.color, false))
	_else_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(_else_panel)

	_else_vbox = VBoxContainer.new()
	_else_vbox.add_theme_constant_override("separation", 5)
	_else_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_else_panel.add_child(_else_vbox)

	for child_inst: NCEBlockInstance in instance.else_body:
		if child_inst != null:
			var cv := NCEBlockView.new()
			cv.bind(child_inst, registry)
			_else_vbox.add_child(cv)

	fold_btn.pressed.connect(func() -> void:
		_else_collapsed = not _else_collapsed
		_else_panel.visible = not _else_collapsed
		fold_btn.text = "▸" if _else_collapsed else "▾"
	)


# ------------------------------------------------------------------------------
# Visual State & Drag Events
# ------------------------------------------------------------------------------
func _refresh_card_style() -> void:
	if def == null:
		return
	var is_value: bool = (def.kind == NCETypes.BlockKind.VALUE)
	var accent: Color = NCETheme.get_socket_color(def.return_type) if is_value else def.color
	add_theme_stylebox_override("panel", NCETheme.make_block_style(accent, is_selected, is_value, def.kind, _is_hovered))


func _refresh_delete_visibility() -> void:
	if _delete_btn != null:
		_delete_btn.modulate.a = 1.0 if (is_selected or _is_hovered) else 0.18


func _on_mouse_entered() -> void:
	_is_hovered = true
	_refresh_card_style()
	_refresh_delete_visibility()


func _on_mouse_exited() -> void:
	_is_hovered = false
	_refresh_card_style()
	_refresh_delete_visibility()


func _on_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press_pending = true
				_drag_active = false
				_press_global_pos = mb.global_position
				block_selected.emit(self)
				accept_event()
			else:
				if _drag_active:
					_drag_active = false
					block_drag_ended.emit(self, mb.global_position)
					accept_event()
				_press_pending = false
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _press_pending and not _drag_active:
			if mm.global_position.distance_to(_press_global_pos) >= _DRAG_THRESHOLD:
				_drag_active = true
				_press_pending = false
				block_drag_started.emit(self, mm.global_position)
				accept_event()

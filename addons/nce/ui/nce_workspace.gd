@tool
class_name NCEWorkspace
extends Control
## Main-screen visual block editor workspace for NCE (Phase 2).
## Provides top toolbar, searchable palette, infinite-feeling pan/zoom canvas,
## typed socket & C-block drag-and-drop snapping, live GDScript preview, and .nce/.gd saving.

const _DEFAULT_SAVE_DIR := "res://nce_scripts"
const _MIN_ZOOM := 0.5
const _MAX_ZOOM := 1.6
const _GRID_SPACING := 28.0
const _DRAG_START_DIST := 5.0

var _registry: NCERegistry = null
var _library: NCELibrary = null
var _compiler: NCECompiler = null

var _extends_type: String = "Node3D"
var _class_name_str: String = ""
var _current_nce_path: String = ""
var _current_gd_path: String = ""
var _attached_node: Node = null
var _spawn_counter: int = 0
var _active_tab: String = "main"  # "main" | "func_editor"
var _pending_caller_view: NCEBlockView = null

var _top_blocks: Array[NCEBlockView] = []
var _selected_view: NCEBlockView = null

# Canvas pan/zoom state.
var _pan_offset: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _is_panning: bool = false
var _pan_last_pos: Vector2 = Vector2.ZERO
var _right_click_pending: bool = false
var _right_press_pos: Vector2 = Vector2.ZERO

# Undo/Redo state.
var _undo_redo: EditorUndoRedoManager = null
var _is_applying_undo: bool = false
var _drag_before_snapshot: Dictionary = {}

# Active drag-and-drop state.
var _dragging_view: NCEBlockView = null
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_from_palette: bool = false
var _palette_drag_def_id: StringName = &""
var _palette_drag_start_pos: Vector2 = Vector2.ZERO
var _palette_drag_active: bool = false

# Active drop target descriptor.
## mode: "canvas" | "socket" | "body"
var _drop_target: Dictionary = {"mode": "canvas"}
var _highlighted_socket_owner: NCEBlockView = null
var _highlighted_socket_name: String = ""
var _highlighted_zone_owner: NCEBlockView = null
var _highlighted_zone_panel: PanelContainer = null

# UI references.
var _status_label: Label = null
var _preview_toggle_btn: Button = null
var _search_edit: LineEdit = null
var _palette_list: VBoxContainer = null
var _canvas_viewport: Control = null
var _canvas_root: Control = null
var _empty_hint: Label = null
var _zoom_label: Button = null
var _drag_layer: Control = null
var _drop_line: Panel = null
var _preview_panel: PanelContainer = null
var _preview_edit: CodeEdit = null
var _open_dialog: EditorFileDialog = null
var _save_dialog: EditorFileDialog = null
var _import_dialog: EditorFileDialog = null
var _export_lib_dialog: EditorFileDialog = null
var _import_target_scope: String = "local"
var _export_target_id: StringName = &""
var _auto_compile_live: bool = false

# Phase 3 & 4 UI references.
var _func_editor: NCEFunctionEditor = null
var _workspace_vsplit: VSplitContainer = null
var _library_window: Window = null
var _library_list_vbox: VBoxContainer = null
var _quick_add: NCEQuickAdd = null
var _preview_debounce_timer: Timer = null
var _preview_visibility_handler: Callable = Callable()


func _init(p_registry: NCERegistry = null, p_compiler: NCECompiler = null) -> void:
	_registry = p_registry if p_registry != null else NCERegistry.new()
	_library = NCELibrary.new()
	_library.load_all(_registry)
	_compiler = p_compiler if p_compiler != null else NCECompiler.new(_registry, _library)
	_compiler.set_library(_library)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	_populate_palette("")
	_refresh_status()
	_refresh_preview()


func _exit_tree() -> void:
	_clear_drag_state()
	if _preview_debounce_timer != null and is_instance_valid(_preview_debounce_timer):
		_preview_debounce_timer.stop()
		_preview_debounce_timer.queue_free()
	_preview_debounce_timer = null
	for win: Window in [_open_dialog, _save_dialog, _import_dialog, _export_lib_dialog, _library_window, _quick_add]:
		if win != null and is_instance_valid(win):
			win.queue_free()
	_open_dialog = null
	_save_dialog = null
	_import_dialog = null
	_export_lib_dialog = null
	_library_window = null
	_quick_add = null
	_pending_caller_view = null
	_attached_node = null
	_undo_redo = null


## Supplies Godot's EditorUndoRedoManager so NCE actions integrate with Ctrl+Z / Ctrl+Shift+Z.
func set_undo_redo(undo_redo: EditorUndoRedoManager) -> void:
	_undo_redo = undo_redo


## Supplies the plugin callback that opens/hides Godot's bottom panel for GDScript Preview.
func set_preview_visibility_handler(handler: Callable) -> void:
	_preview_visibility_handler = handler


## Creates and returns the detached GDScript Preview panel mounted in Godot's bottom panel.
func create_detached_preview_panel() -> Control:
	if _preview_panel != null and is_instance_valid(_preview_panel):
		return _preview_panel
	_preview_panel = _build_detached_preview_panel()
	_refresh_preview()
	return _preview_panel


func _input(event: InputEvent) -> void:
	if not visible:
		return

	# Space opens the Quick-Add fuzzy search popup unless typing inside a text field.
	if event is InputEventKey:
		var ke: InputEventKey = event
		if ke.pressed and not ke.echo and ke.keycode == KEY_SPACE:
			if not ke.ctrl_pressed and not ke.alt_pressed and not ke.shift_pressed:
				var focus_owner: Control = get_viewport().gui_get_focus_owner()
				var typing: bool = (focus_owner is LineEdit or focus_owner is TextEdit or focus_owner is CodeEdit)
				if not typing and _quick_add != null and not _quick_add.visible:
					_quick_add.open_at(get_global_mouse_position())
					get_viewport().set_input_as_handled()
					return

	# Palette drag initiation.
	if _palette_drag_def_id != &"" and _dragging_view == null:
		if event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event
			if mm.global_position.distance_to(_palette_drag_start_pos) >= _DRAG_START_DIST:
				_palette_drag_active = true
				var def_id: StringName = _palette_drag_def_id
				_palette_drag_def_id = &""
				var spawned: NCEBlockView = _create_block_view_from_def(def_id)
				if spawned != null:
					_start_dragging_view(spawned, mm.global_position, true)
		elif event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				var clicked_def: StringName = _palette_drag_def_id
				var was_drag: bool = _palette_drag_active
				_palette_drag_def_id = &""
				_palette_drag_active = false
				if not was_drag:
					_spawn_block_on_canvas(clicked_def)

	# Active block dragging.
	if _dragging_view != null:
		if event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event
			_update_drag(mm.global_position)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				_finish_drag(mb.global_position)
				get_viewport().set_input_as_handled()


# ------------------------------------------------------------------------------
# UI Construction
# ------------------------------------------------------------------------------
func _build_ui() -> void:
	# Matte-black workspace backdrop.
	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", NCETheme.make_workspace_bg_style())
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_vbox.add_theme_constant_override("separation", 0)
	add_child(outer_vbox)

	_build_toolbar(outer_vbox)

	var main_split := HSplitContainer.new()
	main_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_split.split_offset = 215
	outer_vbox.add_child(main_split)

	_build_palette(main_split)

	# Full-width vertical split: Main Script canvas on top, in-place Custom Block editor drawer at bottom.
	_workspace_vsplit = VSplitContainer.new()
	_workspace_vsplit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workspace_vsplit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_workspace_vsplit.dragger_visibility = SplitContainer.DRAGGER_HIDDEN_COLLAPSED
	main_split.add_child(_workspace_vsplit)

	_build_canvas(_workspace_vsplit)

	_func_editor = NCEFunctionEditor.new(_registry)
	_func_editor.visible = false
	_func_editor.custom_minimum_size = Vector2(0, 290)
	_func_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_func_editor.size_flags_vertical = Control.SIZE_FILL
	_func_editor.set_view_wiring_callback(Callable(self, "_connect_block_view_tree"))
	_func_editor.function_saved.connect(_on_function_editor_saved)
	_func_editor.editor_closed.connect(func() -> void: _switch_tab("main"))
	_workspace_vsplit.add_child(_func_editor)

	_build_status_bar(outer_vbox)

	# Full-rect transparent drag overlay rendered on top of palette, canvas, and preview.
	_drag_layer = Control.new()
	_drag_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drag_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_drag_layer)

	_drop_line = Panel.new()
	_drop_line.visible = false
	_drop_line.custom_minimum_size = Vector2(120, 5)
	_drop_line.size = Vector2(180, 5)
	_drop_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drop_line.add_theme_stylebox_override("panel", NCETheme.make_drop_line_style())
	_drag_layer.add_child(_drop_line)

	_build_file_dialogs()

	_quick_add = NCEQuickAdd.new(_registry)
	_quick_add.block_chosen.connect(_on_quick_add_block_chosen)
	add_child(_quick_add)

	_preview_debounce_timer = Timer.new()
	_preview_debounce_timer.one_shot = true
	_preview_debounce_timer.wait_time = 0.1
	_preview_debounce_timer.timeout.connect(_refresh_preview)
	add_child(_preview_debounce_timer)


func _build_toolbar(parent: Control) -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", NCETheme.make_toolbar_style())
	parent.add_child(bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	bar.add_child(row)

	var brand := Label.new()
	brand.text = "NCE"
	brand.add_theme_color_override("font_color", NCETheme.ACCENT_CYAN)
	brand.add_theme_font_size_override("font_size", 15)
	row.add_child(brand)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	var lib_btn := Button.new()
	lib_btn.text = "Library"
	lib_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(lib_btn, Color(0.84, 0.34, 0.56))
	lib_btn.pressed.connect(_on_open_library_manager)
	row.add_child(lib_btn)

	var new_btn := Button.new()
	new_btn.text = "New Script"
	new_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(new_btn)
	new_btn.pressed.connect(_on_new_script_pressed)
	row.add_child(new_btn)

	var open_btn := Button.new()
	open_btn.text = "Open .nce"
	open_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(open_btn)
	open_btn.pressed.connect(_on_open_pressed)
	row.add_child(open_btn)

	var attach_btn := Button.new()
	attach_btn.text = "Attach Node"
	attach_btn.tooltip_text = "Attach compiled script to the currently selected node in the Scene tree"
	attach_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(attach_btn, Color(0.506, 0.549, 0.973))
	attach_btn.pressed.connect(_on_attach_selected_node_pressed)
	row.add_child(attach_btn)

	var save_btn := Button.new()
	save_btn.text = "Save & Compile"
	save_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(save_btn, Color(0.290, 0.871, 0.502))
	save_btn.pressed.connect(_on_save_and_compile_pressed)
	row.add_child(save_btn)

	_preview_toggle_btn = Button.new()
	_preview_toggle_btn.text = "Show GDScript"
	_preview_toggle_btn.tooltip_text = "Open live GDScript preview in Godot's bottom panel"
	_preview_toggle_btn.toggle_mode = true
	_preview_toggle_btn.button_pressed = false
	_preview_toggle_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(_preview_toggle_btn)
	_preview_toggle_btn.toggled.connect(func(on: bool) -> void:
		if _preview_visibility_handler.is_valid():
			_preview_visibility_handler.call(on)
	)
	row.add_child(_preview_toggle_btn)


func _build_status_bar(parent: Control) -> void:
	var bar := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = NCETheme.BG_PANEL
	sb.border_color = NCETheme.BORDER_SUBTLE
	sb.border_width_top = 1
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	bar.add_theme_stylebox_override("panel", sb)
	parent.add_child(bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	bar.add_child(row)

	_status_label = Label.new()
	_status_label.text = "No node attached  •  extends Node3D  •  unsaved"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	_status_label.add_theme_font_size_override("font_size", 11)
	row.add_child(_status_label)

	var tip := Label.new()
	tip.text = "Space / Right-Click: Quick Add   •   Middle / Right-Drag: Pan   •   Scroll: Zoom"
	tip.add_theme_color_override("font_color", NCETheme.TEXT_DIM)
	tip.add_theme_font_size_override("font_size", 10)
	row.add_child(tip)


func _build_palette(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(205, 0)
	panel.add_theme_stylebox_override("panel", NCETheme.make_glass_panel_style(0))
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "Block Palette"
	title.add_theme_color_override("font_color", NCETheme.TEXT_PRIMARY)
	title.add_theme_font_size_override("font_size", 13)
	vbox.add_child(title)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search blocks..."
	_search_edit.clear_button_enabled = true
	NCETheme.style_line_edit(_search_edit)
	_search_edit.text_changed.connect(func(q: String) -> void: _populate_palette(q))
	vbox.add_child(_search_edit)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_palette_list = VBoxContainer.new()
	_palette_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_palette_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_palette_list)


func _build_canvas(parent: Control) -> void:
	_canvas_viewport = Control.new()
	_canvas_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_viewport.clip_contents = true
	_canvas_viewport.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas_viewport.draw.connect(_on_canvas_draw)
	_canvas_viewport.gui_input.connect(_on_canvas_gui_input)
	parent.add_child(_canvas_viewport)

	_canvas_root = Control.new()
	_canvas_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas_viewport.add_child(_canvas_root)

	_empty_hint = Label.new()
	_empty_hint.text = "Click or drag blocks from the palette to start building.\nMiddle/Right drag to pan • Scroll to zoom"
	_empty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_empty_hint.add_theme_color_override("font_color", NCETheme.TEXT_DIM)
	_empty_hint.add_theme_font_size_override("font_size", 13)
	_empty_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas_viewport.add_child(_empty_hint)

	_zoom_label = Button.new()
	_zoom_label.text = "100%"
	_zoom_label.tooltip_text = "Click to reset pan & zoom"
	_zoom_label.focus_mode = Control.FOCUS_NONE
	_zoom_label.anchor_left = 1.0
	_zoom_label.anchor_top = 1.0
	_zoom_label.anchor_right = 1.0
	_zoom_label.anchor_bottom = 1.0
	_zoom_label.offset_left = -72.0
	_zoom_label.offset_top = -38.0
	_zoom_label.offset_right = -12.0
	_zoom_label.offset_bottom = -10.0
	NCETheme.style_button(_zoom_label)
	_zoom_label.pressed.connect(func() -> void:
		_pan_offset = Vector2.ZERO
		_zoom = 1.0
		_apply_canvas_transform()
	)
	_canvas_viewport.add_child(_zoom_label)


func _build_detached_preview_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 220)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", NCETheme.make_glass_panel_style(0))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 6)
	vbox.add_child(hdr_row)

	var hdr := Label.new()
	hdr.text = "NCE Compiled GDScript (Read-Only)"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_theme_color_override("font_color", NCETheme.TEXT_MUTED)
	hdr.add_theme_font_size_override("font_size", 12)
	hdr_row.add_child(hdr)

	var copy_btn := Button.new()
	copy_btn.text = "Copy Code"
	copy_btn.focus_mode = Control.FOCUS_NONE
	copy_btn.add_theme_font_size_override("font_size", 11)
	NCETheme.style_button(copy_btn)
	copy_btn.pressed.connect(func() -> void:
		if _preview_edit != null:
			DisplayServer.clipboard_set(_preview_edit.text)
			print("NCE: Copied compiled GDScript to clipboard.")
	)
	hdr_row.add_child(copy_btn)

	var open_gd_btn := Button.new()
	open_gd_btn.text = "Open .gd"
	open_gd_btn.tooltip_text = "Open compiled .gd in Godot's Script Editor"
	open_gd_btn.focus_mode = Control.FOCUS_NONE
	open_gd_btn.add_theme_font_size_override("font_size", 11)
	NCETheme.style_button(open_gd_btn, NCETheme.ACCENT_CYAN)
	open_gd_btn.pressed.connect(_on_open_gd_in_script_editor)
	hdr_row.add_child(open_gd_btn)

	_preview_edit = CodeEdit.new()
	_preview_edit.editable = false
	_preview_edit.gutters_draw_line_numbers = true
	_preview_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_edit.syntax_highlighter = _create_gdscript_highlighter()
	_preview_edit.add_theme_stylebox_override("normal", NCETheme.make_input_style(false))
	_preview_edit.add_theme_stylebox_override("read_only", NCETheme.make_input_style(false))
	_preview_edit.add_theme_color_override("font_color", NCETheme.TEXT_PRIMARY)
	_preview_edit.add_theme_color_override("font_readonly_color", NCETheme.TEXT_PRIMARY)
	_preview_edit.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_preview_edit)
	return panel


func _build_file_dialogs() -> void:
	_open_dialog = EditorFileDialog.new()
	_open_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_open_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_open_dialog.add_filter("*.nce", "NCE Graph Files")
	_open_dialog.file_selected.connect(_load_from_nce_path)
	add_child(_open_dialog)

	_save_dialog = EditorFileDialog.new()
	_save_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_save_dialog.add_filter("*.nce", "NCE Graph Files")
	_save_dialog.file_selected.connect(func(path: String) -> void:
		var base: String = path.get_basename()
		_current_nce_path = base + ".nce"
		_current_gd_path = base + ".gd"
		_perform_save_and_compile()
	)
	add_child(_save_dialog)

	_import_dialog = EditorFileDialog.new()
	_import_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_import_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_import_dialog.add_filter("*.json", "NCE Block JSON")
	_import_dialog.file_selected.connect(func(source_path: String) -> void:
		var imported: Dictionary = _library.import_entry(source_path, _import_target_scope, _registry)
		if not imported.is_empty():
			_populate_palette(_search_edit.text)
			_refresh_all_custom_func_dropdowns()
			_refresh_library_list()
			print("NCE: Imported %s into %s library." % [str(imported.get("display_name", "")), _import_target_scope])
	)
	add_child(_import_dialog)

	_export_lib_dialog = EditorFileDialog.new()
	_export_lib_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_export_lib_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_export_lib_dialog.add_filter("*.json", "NCE Block JSON")
	_export_lib_dialog.file_selected.connect(func(target_path: String) -> void:
		if _export_target_id != &"":
			var err: Error = _library.export_entry(_export_target_id, target_path)
			if err == OK:
				print("NCE: Exported %s to %s" % [String(_export_target_id), target_path])
			else:
				push_error("NCE: Export failed (error %d)" % err)
	)
	add_child(_export_lib_dialog)

	_build_library_window()


# ------------------------------------------------------------------------------
# Palette
# ------------------------------------------------------------------------------
func _populate_palette(query: String) -> void:
	if _palette_list == null:
		return
	for child: Node in _palette_list.get_children():
		child.queue_free()

	var q: String = query.strip_edges()
	if not q.is_empty():
		var hits: Array[NCEBlockDef] = _registry.search(q)
		if hits.is_empty():
			var empty_lbl := Label.new()
			empty_lbl.text = "No matching blocks."
			empty_lbl.add_theme_color_override("font_color", NCETheme.TEXT_DIM)
			_palette_list.add_child(empty_lbl)
			return
		for d: NCEBlockDef in hits:
			_palette_list.add_child(_make_palette_item(d))
		return

	for cat: String in _registry.get_all_categories():
		var defs: Array[NCEBlockDef] = _registry.get_by_category(cat)
		if defs.is_empty():
			continue

		var items_box := VBoxContainer.new()
		items_box.add_theme_constant_override("separation", 4)

		var cat_btn := Button.new()
		cat_btn.text = "▾ %s (%d)" % [cat, defs.size()]
		cat_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cat_btn.focus_mode = Control.FOCUS_NONE
		cat_btn.add_theme_font_size_override("font_size", 11)
		NCETheme.style_button(cat_btn, defs[0].color)
		cat_btn.pressed.connect(func() -> void:
			items_box.visible = not items_box.visible
			cat_btn.text = "%s %s (%d)" % ["▾" if items_box.visible else "▸", cat, defs.size()]
		)
		_palette_list.add_child(cat_btn)
		_palette_list.add_child(items_box)

		for d: NCEBlockDef in defs:
			items_box.add_child(_make_palette_item(d))


func _make_palette_item(def: NCEBlockDef) -> Control:
	var item := PanelContainer.new()
	item.add_theme_stylebox_override("panel", NCETheme.make_palette_item_style(def.color, false))
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.tooltip_text = "%s\n%s" % [def.title, def.gd_template]

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(row)

	var lbl := Label.new()
	lbl.text = def.title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.clip_text = true
	lbl.add_theme_color_override("font_color", NCETheme.TEXT_PRIMARY)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)

	if def.kind == NCETypes.BlockKind.VALUE:
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", NCETheme.make_type_badge_style(def.return_type))
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bl := Label.new()
		bl.text = NCETypes.socket_type_name(def.return_type).to_lower()
		bl.add_theme_color_override("font_color", NCETheme.get_socket_color(def.return_type))
		bl.add_theme_font_size_override("font_size", 9)
		bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(bl)
		row.add_child(badge)

	item.mouse_entered.connect(func() -> void:
		item.add_theme_stylebox_override("panel", NCETheme.make_palette_item_style(def.color, true))
	)
	item.mouse_exited.connect(func() -> void:
		item.add_theme_stylebox_override("panel", NCETheme.make_palette_item_style(def.color, false))
	)
	item.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				_palette_drag_def_id = def.id
				_palette_drag_start_pos = mb.global_position
				_palette_drag_active = false
	)
	return item


# ------------------------------------------------------------------------------
# Canvas Drawing, Pan & Zoom
# ------------------------------------------------------------------------------
func _on_canvas_draw() -> void:
	var vp_size: Vector2 = _canvas_viewport.size
	var step: float = _GRID_SPACING * _zoom
	if step < 10.0:
		return
	var major_every: int = 5
	var start_ix: int = int(floor(-_pan_offset.x / step)) - 1
	var end_ix: int = int(ceil((vp_size.x - _pan_offset.x) / step)) + 1
	var start_iy: int = int(floor(-_pan_offset.y / step)) - 1
	var end_iy: int = int(ceil((vp_size.y - _pan_offset.y) / step)) + 1

	# Subtle major coordinate grid lines.
	for ix: int in range(start_ix, end_ix + 1):
		if ix % major_every == 0:
			var lx: float = _pan_offset.x + ix * step
			_canvas_viewport.draw_line(Vector2(lx, 0.0), Vector2(lx, vp_size.y), Color(NCETheme.GRID_MINOR.r, NCETheme.GRID_MINOR.g, NCETheme.GRID_MINOR.b, 0.30), 1.0)
	for iy: int in range(start_iy, end_iy + 1):
		if iy % major_every == 0:
			var ly: float = _pan_offset.y + iy * step
			_canvas_viewport.draw_line(Vector2(0.0, ly), Vector2(vp_size.x, ly), Color(NCETheme.GRID_MINOR.r, NCETheme.GRID_MINOR.g, NCETheme.GRID_MINOR.b, 0.30), 1.0)

	# Crisp minor & major dot intersections.
	for ix: int in range(start_ix, end_ix + 1):
		var px: float = _pan_offset.x + ix * step
		var is_major_x: bool = (ix % major_every == 0)
		for iy: int in range(start_iy, end_iy + 1):
			var py: float = _pan_offset.y + iy * step
			if is_major_x and (iy % major_every == 0):
				_canvas_viewport.draw_circle(Vector2(px, py), 2.1, NCETheme.GRID_MAJOR)
			else:
				_canvas_viewport.draw_circle(Vector2(px, py), 1.25, NCETheme.GRID_MINOR)


func _on_canvas_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_panning = mb.pressed
			_pan_last_pos = mb.global_position
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_is_panning = true
				_right_click_pending = true
				_right_press_pos = mb.global_position
				_pan_last_pos = mb.global_position
			else:
				var was_click: bool = _right_click_pending and mb.global_position.distance_to(_right_press_pos) < 6.0
				_is_panning = false
				_right_click_pending = false
				if was_click and _quick_add != null:
					_quick_add.open_at(mb.global_position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.1)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.1)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_select_view(null)
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _is_panning:
			if _right_click_pending and mm.global_position.distance_to(_right_press_pos) >= 6.0:
				_right_click_pending = false
			_pan_offset += mm.global_position - _pan_last_pos
			_pan_last_pos = mm.global_position
			_apply_canvas_transform()
			accept_event()


func _zoom_at(local_mouse: Vector2, factor: float) -> void:
	var old_zoom: float = _zoom
	_zoom = clampf(_zoom * factor, _MIN_ZOOM, _MAX_ZOOM)
	if is_equal_approx(old_zoom, _zoom):
		return
	var canvas_point: Vector2 = (local_mouse - _pan_offset) / old_zoom
	_pan_offset = local_mouse - canvas_point * _zoom
	_apply_canvas_transform()


func _apply_canvas_transform() -> void:
	if _canvas_root != null:
		_canvas_root.position = _pan_offset
		_canvas_root.scale = Vector2(_zoom, _zoom)
	if _canvas_viewport != null:
		_canvas_viewport.queue_redraw()
	if _zoom_label != null:
		_zoom_label.text = "%d%%" % int(round(_zoom * 100.0))


func _global_to_canvas_local(global_pos: Vector2) -> Vector2:
	var vp_local: Vector2 = global_pos - _canvas_viewport.global_position
	return (vp_local - _pan_offset) / _zoom


# ------------------------------------------------------------------------------
# Block Creation, Selection & Tree Wiring
# ------------------------------------------------------------------------------
func _create_block_view_from_def(def_id: StringName) -> NCEBlockView:
	var def: NCEBlockDef = _registry.get_def(def_id)
	if def == null:
		return null
	var defaults: Dictionary = {}
	for s: Dictionary in def.sockets:
		defaults[str(s["name"])] = s.get("default_value", null)
	var inst := NCEBlockInstance.create(def.id, defaults)
	var view := NCEBlockView.new()
	view.bind(inst, _registry)
	_connect_block_view_tree(view)
	return view


func _spawn_block_on_canvas(def_id: StringName, global_override_pos: Vector2 = Vector2.INF) -> void:
	var view: NCEBlockView = _create_block_view_from_def(def_id)
	if view == null:
		return
	if _active_tab == "func_editor" and _func_editor != null:
		_func_editor.insert_body_view(view, _func_editor.get_body_block_views().size())
		_select_view(view)
		return
	var before_snap: Dictionary = _capture_graph_snapshot()
	var target_pos: Vector2 = Vector2.ZERO
	if global_override_pos.is_finite():
		target_pos = _global_to_canvas_local(global_override_pos)
	else:
		_spawn_counter += 1
		var center_canvas: Vector2 = _global_to_canvas_local(
			_canvas_viewport.global_position + _canvas_viewport.size * 0.5
		)
		var stagger: Vector2 = Vector2((_spawn_counter % 5) * 24.0 - 48.0, (_spawn_counter % 5) * 20.0 - 40.0)
		target_pos = center_canvas - Vector2(120, 30) + stagger
	_add_top_level_view(view, target_pos)
	_select_view(view)
	_record_undo_action("NCE: Add Block", before_snap)
	_on_graph_changed()


func _add_top_level_view(view: NCEBlockView, canvas_pos: Vector2, allow_overlap: bool = false) -> void:
	if view.get_parent() != null:
		view.get_parent().remove_child(view)
	_canvas_root.add_child(view)
	var final_pos: Vector2 = canvas_pos
	if not allow_overlap:
		final_pos = _resolve_non_overlapping_pos(view, canvas_pos)
	view.position = final_pos
	view.instance.position = final_pos
	if not _top_blocks.has(view):
		_top_blocks.append(view)
	_connect_block_view_tree(view)
	_refresh_empty_hint()


## Estimates a block view's canvas-space size safely even before its first layout frame.
func _estimate_block_size(view: NCEBlockView) -> Vector2:
	var min_s: Vector2 = view.get_combined_minimum_size()
	var sx: float = maxf(view.size.x, min_s.x)
	var sy: float = maxf(view.size.y, min_s.y)
	return Vector2(maxf(sx, 220.0), maxf(sy, 58.0))


## Shifts a top-level block position so it never sits hidden on top of another block.
func _resolve_non_overlapping_pos(moving_view: NCEBlockView, desired_pos: Vector2) -> Vector2:
	const GAP := 20.0
	var moving_size: Vector2 = _estimate_block_size(moving_view)
	var candidate: Vector2 = desired_pos
	var start_x: float = desired_pos.x
	var max_col_y: float = desired_pos.y + 520.0

	for _attempt: int in range(60):
		var cand_rect := Rect2(candidate, moving_size)
		var hit: bool = false
		for other: NCEBlockView in _top_blocks:
			if other == moving_view or not is_instance_valid(other):
				continue
			var other_rect := Rect2(other.position, _estimate_block_size(other)).grow(GAP * 0.5)
			if cand_rect.intersects(other_rect):
				# Prefer stacking cleanly below; wrap right into a new column if getting too tall.
				var next_y: float = other_rect.end.y + GAP * 0.5
				if next_y <= max_col_y:
					candidate.y = next_y
				else:
					candidate.x = maxf(candidate.x, other_rect.end.x + GAP * 0.5)
					candidate.y = desired_pos.y
					max_col_y = desired_pos.y + 520.0
				hit = true
				break
		if not hit:
			return candidate
		# Avoid getting stuck on the same X column forever.
		if candidate.x < start_x - 10.0:
			candidate.x = start_x
	return candidate


func _connect_block_view_tree(view: NCEBlockView) -> void:
	if view == null or not is_instance_valid(view):
		return
	var c_changed := Callable(self, "_on_block_changed")
	var c_start := Callable(self, "_on_block_drag_started")
	var c_end := Callable(self, "_on_block_drag_ended")
	var c_sel := Callable(self, "_on_block_selected")
	var c_del := Callable(self, "_on_block_deleted")
	var c_new_fn := Callable(self, "_on_custom_func_new_requested")
	var c_edit_fn := Callable(self, "_on_custom_func_edit_requested")

	if not view.block_changed.is_connected(c_changed):
		view.block_changed.connect(c_changed)
	if not view.block_drag_started.is_connected(c_start):
		view.block_drag_started.connect(c_start)
	if not view.block_drag_ended.is_connected(c_end):
		view.block_drag_ended.connect(c_end)
	if not view.block_selected.is_connected(c_sel):
		view.block_selected.connect(c_sel)
	if not view.block_deleted.is_connected(c_del):
		view.block_deleted.connect(c_del)
	if not view.custom_func_new_requested.is_connected(c_new_fn):
		view.custom_func_new_requested.connect(c_new_fn)
	if not view.custom_func_edit_requested.is_connected(c_edit_fn):
		view.custom_func_edit_requested.connect(c_edit_fn)

	if view.def != null and view.def.id == &"custom_func_call":
		view.set_func_list_provider(Callable(self, "_get_all_available_functions"))

	for child_view: NCEBlockView in view.get_child_block_views():
		_connect_block_view_tree(child_view)


func _select_view(view: NCEBlockView) -> void:
	if _selected_view != null and is_instance_valid(_selected_view):
		_selected_view.set_selected(false)
	_selected_view = view
	if _selected_view != null and is_instance_valid(_selected_view):
		_selected_view.set_selected(true)


func _find_parent_block_view(child_view: NCEBlockView) -> NCEBlockView:
	var p: Node = child_view.get_parent()
	while p != null and p != _canvas_root:
		if p is NCEBlockView:
			return p as NCEBlockView
		p = p.get_parent()
	return null


# ------------------------------------------------------------------------------
# Drag-and-Drop & Hit Testing
# ------------------------------------------------------------------------------
func _on_block_selected(view: NCEBlockView) -> void:
	_select_view(view)


func _on_block_changed(view: NCEBlockView) -> void:
	# Re-wire any child views recreated after branch add/remove rebuilds.
	_connect_block_view_tree(view)
	_on_graph_changed()


func _on_block_deleted(view: NCEBlockView) -> void:
	var in_func_editor: bool = (_active_tab == "func_editor" and _func_editor != null)
	var before_snap: Dictionary = {} if in_func_editor else _capture_graph_snapshot()
	if _selected_view == view:
		_selected_view = null
	var owner: NCEBlockView = _find_parent_block_view(view)
	if owner != null:
		owner.remove_child_view(view)
	elif _func_editor != null and _func_editor.remove_body_view(view):
		pass
	else:
		_top_blocks.erase(view)
	if view.get_parent() != null:
		view.get_parent().remove_child(view)
	view.queue_free()
	_refresh_empty_hint()
	if not in_func_editor:
		_record_undo_action("NCE: Delete Block", before_snap)
	_on_graph_changed()


func _on_block_drag_started(view: NCEBlockView, global_mouse_pos: Vector2) -> void:
	_start_dragging_view(view, global_mouse_pos, false)


func _on_block_drag_ended(_view: NCEBlockView, global_mouse_pos: Vector2) -> void:
	if _dragging_view != null:
		_finish_drag(global_mouse_pos)


func _start_dragging_view(view: NCEBlockView, global_mouse_pos: Vector2, from_palette: bool) -> void:
	if _dragging_view != null:
		_clear_drag_state()

	_dragging_view = view
	_drag_from_palette = from_palette
	_select_view(view)
	_drag_before_snapshot = _capture_graph_snapshot() if _active_tab == "main" else {}

	# Compute offset before detaching so canvas blocks stay anchored cleanly under cursor.
	if from_palette:
		_drag_offset = Vector2(56, 18)
	else:
		_drag_offset = global_mouse_pos - view.global_position

	# Detach cleanly from parent block, function editor body, or top-level canvas.
	var owner: NCEBlockView = _find_parent_block_view(view)
	if owner != null:
		owner.remove_child_view(view)
	elif _func_editor != null and _func_editor.remove_body_view(view):
		pass
	else:
		_top_blocks.erase(view)

	if view.get_parent() != null:
		view.get_parent().remove_child(view)
	_drag_layer.add_child(view)
	view.scale = Vector2.ONE
	view.modulate = Color(1.0, 1.0, 1.0, 0.90)
	view.global_position = global_mouse_pos - _drag_offset
	view.z_index = 100
	_refresh_empty_hint()


func _update_drag(global_mouse_pos: Vector2) -> void:
	if _dragging_view == null:
		return
	_dragging_view.global_position = global_mouse_pos - _drag_offset
	_clear_highlights()
	_drop_target = {"mode": "canvas"}

	var dragged_def: NCEBlockDef = _dragging_view.def
	if dragged_def == null:
		return

	var excluded: Dictionary = {}
	_collect_subtree_set(_dragging_view, excluded)
	var candidates: Array[NCEBlockView] = _collect_all_canvas_views_depth_first(excluded)

	# Priority 1: Typed VALUE socket drop (accepts VALUE blocks, plus expression-returning blocks like custom_func_call/await).
	var is_expr_block: bool = (
		dragged_def.kind == NCETypes.BlockKind.VALUE
		or dragged_def.id == &"custom_func_call"
		or dragged_def.id == &"await"
	)
	if is_expr_block:
		for view: NCEBlockView in candidates:
			var slots: Dictionary = view.get_socket_slots()
			for s_name_var: Variant in slots.keys():
				var s_name: String = str(s_name_var)
				var entry: Dictionary = slots[s_name]
				var slot_ctrl: PanelContainer = entry["slot"] as PanelContainer
				if slot_ctrl == null or not slot_ctrl.is_visible_in_tree():
					continue
				if _get_scaled_global_rect(slot_ctrl).grow(3.0).has_point(global_mouse_pos):
					var expected_type: NCETypes.SocketType = entry["type"] as NCETypes.SocketType
					var ok: bool = NCETypes.is_compatible(expected_type, _dragging_view.get_effective_return_type())
					view.set_socket_highlight(s_name, 1 if ok else 2)
					_highlighted_socket_owner = view
					_highlighted_socket_name = s_name
					if ok:
						_drop_target = {
							"mode": "socket",
							"owner": view,
							"socket_name": s_name,
						}
					return

	# Priority 2: C-block body / branch / else insertion (hats stay top-level, value blocks plug into sockets).
	if dragged_def.kind != NCETypes.BlockKind.HAT and dragged_def.kind != NCETypes.BlockKind.VALUE:
		for view: NCEBlockView in candidates:
			var zones: Array[Dictionary] = view.get_body_drop_zones()
			for zone: Dictionary in zones:
				var panel: PanelContainer = zone["panel"] as PanelContainer
				if panel == null or not panel.is_visible_in_tree():
					continue
				var panel_rect: Rect2 = _get_scaled_global_rect(panel)
				if panel_rect.grow(4.0).has_point(global_mouse_pos):
					var vbox: VBoxContainer = zone["vbox"] as VBoxContainer
					var insert_info: Dictionary = _compute_insertion_index(vbox, panel_rect, global_mouse_pos)
					view.set_zone_highlight(panel, true)
					_highlighted_zone_owner = view
					_highlighted_zone_panel = panel
					_show_drop_line(insert_info["global_y"], panel_rect.position.x + 6.0, maxf(120.0, panel_rect.size.x - 12.0))
					_drop_target = {
						"mode": "body",
						"owner": view,
						"vbox": vbox,
						"index": insert_info["index"],
					}
					return

		# Priority 2b: Function Editor body canvas when on the Function Editor tab.
		if _active_tab == "func_editor" and _func_editor != null:
			var fe_zone: Dictionary = _func_editor.get_body_drop_zone()
			var fe_panel: PanelContainer = fe_zone.get("panel", null) as PanelContainer
			var fe_vbox: VBoxContainer = fe_zone.get("vbox", null) as VBoxContainer
			if fe_panel != null and fe_vbox != null and fe_panel.is_visible_in_tree():
				var fe_rect: Rect2 = _get_scaled_global_rect(fe_panel)
				if fe_rect.grow(6.0).has_point(global_mouse_pos):
					var fe_info: Dictionary = _compute_insertion_index(fe_vbox, fe_rect, global_mouse_pos)
					_func_editor.set_body_highlight(true)
					_show_drop_line(fe_info["global_y"], fe_rect.position.x + 8.0, maxf(160.0, fe_rect.size.x - 16.0))
					_drop_target = {
						"mode": "func_body",
						"index": fe_info["index"],
					}
					return


func _finish_drag(global_mouse_pos: Vector2) -> void:
	if _dragging_view == null:
		return
	var view: NCEBlockView = _dragging_view
	view.reset_drag_state()
	view.modulate = Color.WHITE
	view.z_index = 0
	var target: Dictionary = _drop_target.duplicate()
	_clear_highlights()
	_dragging_view = null
	_drop_target = {"mode": "canvas"}

	var mode: String = str(target.get("mode", "canvas"))
	var undo_label: String = "NCE: Add Block" if _drag_from_palette else "NCE: Move Block"
	_drag_from_palette = false
	if mode == "socket":
		var owner: NCEBlockView = target["owner"] as NCEBlockView
		var s_name: String = str(target["socket_name"])
		if owner != null and is_instance_valid(owner):
			owner.attach_value_block(s_name, view)
			_connect_block_view_tree(view)
			if not _drag_before_snapshot.is_empty():
				_record_undo_action(undo_label, _drag_before_snapshot)
			_drag_before_snapshot = {}
			_on_graph_changed()
			return
	elif mode == "body":
		var owner_b: NCEBlockView = target["owner"] as NCEBlockView
		var vbox: VBoxContainer = target["vbox"] as VBoxContainer
		var idx: int = int(target["index"])
		if owner_b != null and is_instance_valid(owner_b) and vbox != null and is_instance_valid(vbox):
			owner_b.insert_statement_view(vbox, view, idx)
			_connect_block_view_tree(view)
			if not _drag_before_snapshot.is_empty():
				_record_undo_action(undo_label, _drag_before_snapshot)
			_drag_before_snapshot = {}
			_on_graph_changed()
			return
	elif mode == "func_body" and _func_editor != null:
		var fe_idx: int = int(target["index"])
		_func_editor.insert_body_view(view, fe_idx)
		_drag_before_snapshot = {}
		return

	# If user released on open space while editing a function, append cleanly to function body instead of hiding on main canvas.
	if _active_tab == "func_editor" and _func_editor != null and dragged_def_is_statement(view):
		_func_editor.insert_body_view(view, _func_editor.get_body_block_views().size())
		_drag_before_snapshot = {}
		return

	# Priority 3: Drop onto open canvas as a top-level block.
	var drop_canvas_pos: Vector2 = _global_to_canvas_local(global_mouse_pos - _drag_offset)
	_add_top_level_view(view, drop_canvas_pos)
	if not _drag_before_snapshot.is_empty():
		_record_undo_action(undo_label, _drag_before_snapshot)
	_drag_before_snapshot = {}
	_on_graph_changed()


func _compute_insertion_index(
	vbox: VBoxContainer,
	panel_rect: Rect2,
	global_mouse_pos: Vector2
) -> Dictionary:
	var child_views: Array[NCEBlockView] = []
	for child: Node in vbox.get_children():
		if child is NCEBlockView and is_instance_valid(child):
			child_views.append(child as NCEBlockView)

	if child_views.is_empty():
		return {
			"index": 0,
			"global_y": panel_rect.position.y + 12.0,
		}

	for i: int in range(child_views.size()):
		var rect: Rect2 = _get_scaled_global_rect(child_views[i])
		var mid_y: float = rect.position.y + rect.size.y * 0.5
		if global_mouse_pos.y < mid_y:
			return {
				"index": i,
				"global_y": rect.position.y - 3.0,
			}

	var last_rect: Rect2 = _get_scaled_global_rect(child_views[child_views.size() - 1])
	return {
		"index": child_views.size(),
		"global_y": last_rect.position.y + last_rect.size.y + 2.0,
	}


func _get_scaled_global_rect(ctrl: Control) -> Rect2:
	var xform: Transform2D = ctrl.get_global_transform_with_canvas()
	var top_left: Vector2 = xform * Vector2.ZERO
	var bottom_right: Vector2 = xform * ctrl.size
	return Rect2(top_left, bottom_right - top_left).abs()


func _show_drop_line(global_y: float, global_x: float, width: float) -> void:
	if _drop_line == null:
		return
	_drop_line.visible = true
	_drop_line.global_position = Vector2(global_x, global_y)
	_drop_line.size = Vector2(width, 5.0)


func _clear_highlights() -> void:
	if _highlighted_socket_owner != null and is_instance_valid(_highlighted_socket_owner):
		_highlighted_socket_owner.set_socket_highlight(_highlighted_socket_name, 0)
	_highlighted_socket_owner = null
	_highlighted_socket_name = ""

	if _highlighted_zone_owner != null and is_instance_valid(_highlighted_zone_owner):
		_highlighted_zone_owner.set_zone_highlight(_highlighted_zone_panel, false)
	_highlighted_zone_owner = null
	_highlighted_zone_panel = null

	if _func_editor != null:
		_func_editor.set_body_highlight(false)

	if _drop_line != null:
		_drop_line.visible = false


func _clear_drag_state() -> void:
	_clear_highlights()
	_dragging_view = null
	_palette_drag_def_id = &""
	_palette_drag_active = false
	_drop_target = {"mode": "canvas"}


func _collect_subtree_set(root: NCEBlockView, out_set: Dictionary) -> void:
	if root == null or not is_instance_valid(root):
		return
	out_set[root] = true
	for child: NCEBlockView in root.get_child_block_views():
		_collect_subtree_set(child, out_set)


## Returns all visible block views ordered deepest-first so nested C-blocks/sockets win hit tests.
func _collect_all_canvas_views_depth_first(excluded: Dictionary) -> Array[NCEBlockView]:
	var out: Array[NCEBlockView] = []
	var roots: Array[NCEBlockView] = _func_editor.get_body_block_views() if (_active_tab == "func_editor" and _func_editor != null) else _top_blocks
	for top_view: NCEBlockView in roots:
		_append_depth_first(top_view, excluded, out)
	return out


func _append_depth_first(view: NCEBlockView, excluded: Dictionary, out: Array[NCEBlockView]) -> void:
	if view == null or not is_instance_valid(view) or excluded.has(view):
		return
	for child: NCEBlockView in view.get_child_block_views():
		_append_depth_first(child, excluded, out)
	out.append(view)


# ------------------------------------------------------------------------------
# Compilation, Preview, Saving & Node Attachment
# ------------------------------------------------------------------------------
func _on_graph_changed() -> void:
	_schedule_preview_refresh()
	if _auto_compile_live and not _current_nce_path.is_empty():
		_perform_save_and_compile()


func _schedule_preview_refresh() -> void:
	if _preview_debounce_timer != null and is_instance_valid(_preview_debounce_timer):
		_preview_debounce_timer.start()
	else:
		_refresh_preview()


func _collect_top_instances() -> Array[NCEBlockInstance]:
	var out: Array[NCEBlockInstance] = []
	for view: NCEBlockView in _top_blocks:
		if view != null and is_instance_valid(view):
			view.sync_model_from_ui()
			view.instance.position = view.position
			out.append(view.instance)
	return out


func _refresh_preview() -> void:
	if _preview_edit == null:
		return
	var instances: Array[NCEBlockInstance] = _collect_top_instances()
	_preview_edit.text = _compiler.compile(_extends_type, instances, _class_name_str)


func _refresh_empty_hint() -> void:
	if _empty_hint != null:
		_empty_hint.visible = _top_blocks.is_empty()


func _refresh_status() -> void:
	if _status_label == null:
		return
	var node_text: String = "No node attached"
	if _attached_node != null and is_instance_valid(_attached_node):
		node_text = "Attached: %s (%s)" % [_attached_node.name, _attached_node.get_class()]
	var file_text: String = _current_nce_path.get_file() if not _current_nce_path.is_empty() else "unsaved"
	_status_label.text = "%s  •  extends %s  •  %s" % [node_text, _extends_type, file_text]


func _on_new_script_pressed() -> void:
	var before_snap: Dictionary = _capture_graph_snapshot()
	_clear_canvas()
	_current_nce_path = ""
	_current_gd_path = ""
	_class_name_str = ""
	if _attached_node != null and is_instance_valid(_attached_node):
		_extends_type = _attached_node.get_class()
	else:
		_extends_type = "Node3D"
	if not (before_snap.get("blocks", []) as Array).is_empty():
		_record_undo_action("NCE: Clear Canvas", before_snap)
	_refresh_status()
	_refresh_preview()


func _on_open_pressed() -> void:
	if _open_dialog != null:
		_open_dialog.popup_centered_ratio(0.6)


func _on_attach_selected_node_pressed() -> void:
	var selection: EditorSelection = EditorInterface.get_selection()
	if selection == null:
		return
	var selected_nodes: Array[Node] = selection.get_selected_nodes()
	if selected_nodes.is_empty():
		push_warning("NCE: Select a node in the Scene tree first.")
		return
	_attached_node = selected_nodes[0]
	_extends_type = _attached_node.get_class()

	if _current_nce_path.is_empty():
		var safe_name: String = String(_attached_node.name).to_snake_case()
		if safe_name.is_empty():
			safe_name = "nce_script"
		_current_nce_path = "%s/%s.nce" % [_DEFAULT_SAVE_DIR, safe_name]
		_current_gd_path = "%s/%s.gd" % [_DEFAULT_SAVE_DIR, safe_name]

	_perform_save_and_compile()
	_refresh_status()


func _on_save_and_compile_pressed() -> void:
	if _current_nce_path.is_empty():
		_ensure_default_save_dir()
		if _save_dialog != null:
			_save_dialog.current_dir = _DEFAULT_SAVE_DIR
			_save_dialog.current_file = "new_nce_script.nce"
			_save_dialog.popup_centered_ratio(0.6)
		return
	_perform_save_and_compile()


func _perform_save_and_compile() -> void:
	var instances: Array[NCEBlockInstance] = _collect_top_instances()
	var graph_dict: Dictionary = NCECompiler.build_graph_dict(_extends_type, instances, _class_name_str)
	var err: Error = _compiler.save_compiled_script(graph_dict, _current_nce_path, _current_gd_path)
	if err != OK:
		push_error("NCE: Failed to save & compile (error %d) to %s" % [err, _current_gd_path])
		return

	var fs: EditorFileSystem = EditorInterface.get_resource_filesystem()
	if fs != null:
		fs.update_file(_current_nce_path)
		fs.update_file(_current_gd_path)

	var compiled_script: Resource = ResourceLoader.load(_current_gd_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	if _attached_node != null and is_instance_valid(_attached_node) and compiled_script is Script:
		_attached_node.set_script(compiled_script)
		print("NCE: Saved, compiled, and attached %s -> %s" % [_current_gd_path, _attached_node.name])
	else:
		print("NCE: Saved & compiled %s and %s" % [_current_nce_path, _current_gd_path])

	_refresh_status()
	_refresh_preview()


func _load_from_nce_path(nce_path: String) -> void:
	var graph_dict: Dictionary = NCECompiler.load_graph_dict(nce_path)
	if graph_dict.is_empty():
		return
	_clear_canvas()
	_current_nce_path = nce_path
	_current_gd_path = nce_path.get_basename() + ".gd"
	_extends_type = str(graph_dict.get("extends", "Node3D"))
	_class_name_str = str(graph_dict.get("class_name", ""))

	var raw_blocks: Variant = graph_dict.get("blocks", [])
	if raw_blocks is Array:
		for item: Variant in raw_blocks:
			if item is Dictionary:
				var inst: NCEBlockInstance = NCEBlockInstance.from_dict(item)
				var view := NCEBlockView.new()
				view.bind(inst, _registry)
				_add_top_level_view(view, inst.position, true)

	_refresh_status()
	_refresh_preview()


func _clear_canvas() -> void:
	_clear_drag_state()
	_selected_view = null
	for view: NCEBlockView in _top_blocks:
		if view != null and is_instance_valid(view):
			view.queue_free()
	_top_blocks.clear()
	_refresh_empty_hint()


func _ensure_default_save_dir() -> void:
	var global_dir: String = ProjectSettings.globalize_path(_DEFAULT_SAVE_DIR)
	if not DirAccess.dir_exists_absolute(global_dir):
		DirAccess.make_dir_recursive_absolute(global_dir)


# ------------------------------------------------------------------------------
# Phase 3: Tabs, Custom Function Editor & Library Manager
# ------------------------------------------------------------------------------
func dragged_def_is_statement(view: NCEBlockView) -> bool:
	return view != null and view.def != null and view.def.kind != NCETypes.BlockKind.VALUE and view.def.kind != NCETypes.BlockKind.HAT


func _switch_tab(tab_name: String) -> void:
	_active_tab = tab_name
	var editing_custom: bool = (tab_name == "func_editor")
	# Keep main canvas visible above and open the Custom Block editor in-place at the bottom.
	if _canvas_viewport != null:
		_canvas_viewport.visible = true
	if _func_editor != null:
		_func_editor.visible = editing_custom
	if _workspace_vsplit != null:
		_workspace_vsplit.dragger_visibility = SplitContainer.DRAGGER_VISIBLE if editing_custom else SplitContainer.DRAGGER_HIDDEN_COLLAPSED
		if editing_custom:
			_workspace_vsplit.split_offset = int(maxf(220.0, size.y * 0.45))
	_clear_highlights()


func _get_all_available_functions() -> Array[Dictionary]:
	var merged: Dictionary = {}
	# Global + Local library functions first (local overrides global).
	for e: Dictionary in _library.list_functions(true):
		merged[str(e.get("func_name", ""))] = e

	# Script-local custom_func_def blocks override library entries.
	for view: NCEBlockView in _top_blocks:
		if view != null and is_instance_valid(view) and view.instance.def_id == &"custom_func_def":
			view.sync_model_from_ui()
			var fn_name: String = str(view.instance.custom_meta.get("func_name", view.instance.inputs.get("name", ""))).strip_edges()
			if not fn_name.is_empty():
				var body_dicts: Array[Dictionary] = []
				for b_inst: NCEBlockInstance in view.instance.body:
					if b_inst != null:
						body_dicts.append(b_inst.to_dict())
				merged[fn_name] = {
					"id": String(NCELibrary.make_entry_id(fn_name)),
					"func_name": fn_name,
					"display_name": fn_name,
					"scope": "script",
					"params": view.instance.custom_meta.get("params_list", []),
					"return_type": int(view.instance.custom_meta.get("return_type", NCELibrary.RETURN_VOID)),
					"body": body_dicts,
				}

	var out: Array[Dictionary] = []
	for e_var: Variant in merged.values():
		if e_var is Dictionary:
			out.append(e_var as Dictionary)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("func_name", "")).to_lower() < str(b.get("func_name", "")).to_lower()
	)
	return out


func _on_custom_func_new_requested(caller_view: NCEBlockView) -> void:
	_pending_caller_view = caller_view
	_func_editor.open_for_new("", "global")
	_switch_tab("func_editor")


func _on_custom_func_edit_requested(caller_view: NCEBlockView, func_name: String) -> void:
	_pending_caller_view = caller_view
	for e: Dictionary in _get_all_available_functions():
		if str(e.get("func_name", "")) == func_name:
			_func_editor.open_for_entry(e)
			_switch_tab("func_editor")
			return
	_func_editor.open_for_new(func_name, "global")
	_switch_tab("func_editor")


func _on_function_editor_saved(entry: Dictionary) -> void:
	var scope: String = str(entry.get("scope", "local"))
	var fn_name: String = str(entry.get("func_name", "custom_func"))

	if scope == "script":
		_upsert_script_custom_func_def(entry)
	else:
		var err: Error = _library.save_entry(entry, scope, _registry)
		if err != OK:
			push_error("NCE: Failed to save library entry '%s' (error %d)" % [fn_name, err])
		else:
			print("NCE: Saved custom function '%s' to %s library." % [fn_name, scope])
		_populate_palette(_search_edit.text)

	if _pending_caller_view != null and is_instance_valid(_pending_caller_view):
		_pending_caller_view.apply_custom_function_entry(entry)
		_connect_block_view_tree(_pending_caller_view)
	_pending_caller_view = null

	_refresh_all_custom_func_dropdowns()
	_refresh_library_list()
	_switch_tab("main")
	_on_graph_changed()


func _upsert_script_custom_func_def(entry: Dictionary) -> void:
	var fn_name: String = str(entry.get("func_name", "custom_func"))
	var body_insts: Array[NCEBlockInstance] = []
	var raw_body: Variant = entry.get("body", [])
	if raw_body is Array:
		for item: Variant in raw_body:
			if item is Dictionary:
				body_insts.append(NCEBlockInstance.from_dict(item as Dictionary))
			elif item is NCEBlockInstance:
				body_insts.append(item as NCEBlockInstance)

	for view: NCEBlockView in _top_blocks:
		if view != null and is_instance_valid(view) and view.instance.def_id == &"custom_func_def":
			var existing_name: String = str(view.instance.custom_meta.get("func_name", view.instance.inputs.get("name", "")))
			if existing_name == fn_name:
				view.instance.inputs["name"] = fn_name
				view.instance.custom_meta["func_name"] = fn_name
				view.instance.custom_meta["params_list"] = entry.get("params", [])
				view.instance.custom_meta["return_type"] = int(entry.get("return_type", NCELibrary.RETURN_VOID))
				view.instance.body = body_insts
				view.bind(view.instance, _registry)
				_connect_block_view_tree(view)
				return

	var def_inst := NCEBlockInstance.create(
		&"custom_func_def",
		{"name": fn_name, "params": "", "return_type": NCELibrary.return_type_to_gd(entry.get("return_type", NCELibrary.RETURN_VOID))},
		body_insts,
		[],
		[],
		{
			"func_name": fn_name,
			"params_list": entry.get("params", []),
			"return_type": int(entry.get("return_type", NCELibrary.RETURN_VOID)),
		}
	)
	var def_view := NCEBlockView.new()
	def_view.bind(def_inst, _registry)
	_add_top_level_view(def_view, Vector2(40, 260 + _top_blocks.size() * 40))


func _refresh_all_custom_func_dropdowns() -> void:
	var excluded: Dictionary = {}
	var all_views: Array[NCEBlockView] = []
	for tv: NCEBlockView in _top_blocks:
		_append_depth_first(tv, excluded, all_views)
	if _func_editor != null:
		for fv: NCEBlockView in _func_editor.get_body_block_views():
			_append_depth_first(fv, excluded, all_views)
	for view: NCEBlockView in all_views:
		if view.def != null and view.def.id == &"custom_func_call":
			view.refresh_custom_func_dropdown()
			_connect_block_view_tree(view)


func _build_library_window() -> void:
	_library_window = Window.new()
	_library_window.title = "NCE Block Library Manager"
	_library_window.size = Vector2i(580, 440)
	_library_window.visible = false
	_library_window.transient = true
	_library_window.close_requested.connect(func() -> void: _library_window.hide())
	add_child(_library_window)

	var bg := PanelContainer.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", NCETheme.make_glass_panel_style(0))
	_library_window.add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	bg.add_child(vbox)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 8)
	vbox.add_child(top_bar)

	var title_lbl := Label.new()
	title_lbl.text = "Reusable Local & Global Blocks"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_color_override("font_color", NCETheme.TEXT_PRIMARY)
	top_bar.add_child(title_lbl)

	var imp_local_btn := Button.new()
	imp_local_btn.text = "Import -> Local"
	imp_local_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(imp_local_btn, Color(0.84, 0.34, 0.56))
	imp_local_btn.pressed.connect(func() -> void:
		_import_target_scope = "local"
		_import_dialog.popup_centered_ratio(0.55)
	)
	top_bar.add_child(imp_local_btn)

	var imp_global_btn := Button.new()
	imp_global_btn.text = "Import -> Global"
	imp_global_btn.focus_mode = Control.FOCUS_NONE
	NCETheme.style_button(imp_global_btn, Color(0.18, 0.72, 0.78))
	imp_global_btn.pressed.connect(func() -> void:
		_import_target_scope = "global"
		_import_dialog.popup_centered_ratio(0.55)
	)
	top_bar.add_child(imp_global_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_library_list_vbox = VBoxContainer.new()
	_library_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_library_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_library_list_vbox)


func _on_open_library_manager() -> void:
	_refresh_library_list()
	if _library_window != null:
		_library_window.popup_centered()


func _refresh_library_list() -> void:
	if _library_list_vbox == null:
		return
	for child: Node in _library_list_vbox.get_children():
		child.queue_free()

	for scope_pair: Array in [["local", "Local Project Library (res://nce_library/)"], ["global", "Global User Library (user://nce_global_library/)"]]:
		var scope_key: String = str(scope_pair[0])
		var hdr := Label.new()
		hdr.text = str(scope_pair[1])
		hdr.add_theme_color_override("font_color", Color(0.84, 0.34, 0.56) if scope_key == "local" else Color(0.18, 0.72, 0.78))
		hdr.add_theme_font_size_override("font_size", 12)
		_library_list_vbox.add_child(hdr)

		var entries: Array[Dictionary] = _library.list_by_scope(scope_key)
		if entries.is_empty():
			var none_lbl := Label.new()
			none_lbl.text = "  (empty)"
			none_lbl.add_theme_color_override("font_color", NCETheme.TEXT_DIM)
			_library_list_vbox.add_child(none_lbl)
			continue

		for e: Dictionary in entries:
			var row_panel := PanelContainer.new()
			var col: Color = Color(0.84, 0.34, 0.56) if scope_key == "local" else Color(0.18, 0.72, 0.78)
			row_panel.add_theme_stylebox_override("panel", NCETheme.make_palette_item_style(col, false))
			_library_list_vbox.add_child(row_panel)

			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			row_panel.add_child(row)

			var info := Label.new()
			info.text = "%s  (%s)" % [str(e.get("display_name", "")), str(e.get("func_name", ""))]
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.add_theme_color_override("font_color", NCETheme.TEXT_PRIMARY)
			row.add_child(info)

			var id_sn := StringName(str(e.get("id", "")))
			var edit_b := Button.new()
			edit_b.text = "Edit"
			edit_b.focus_mode = Control.FOCUS_NONE
			NCETheme.style_button(edit_b, col)
			edit_b.pressed.connect(func() -> void:
				_library_window.hide()
				_pending_caller_view = null
				_func_editor.open_for_entry(e)
				_switch_tab("func_editor")
			)
			row.add_child(edit_b)

			var exp_b := Button.new()
			exp_b.text = "Export"
			exp_b.focus_mode = Control.FOCUS_NONE
			NCETheme.style_button(exp_b)
			exp_b.pressed.connect(func() -> void:
				_export_target_id = id_sn
				_export_lib_dialog.current_file = "%s.json" % String(id_sn)
				_export_lib_dialog.popup_centered_ratio(0.55)
			)
			row.add_child(exp_b)

			var del_b := Button.new()
			del_b.text = "Delete"
			del_b.focus_mode = Control.FOCUS_NONE
			NCETheme.style_button(del_b, NCETheme.DANGER)
			del_b.pressed.connect(func() -> void:
				_library.delete_entry(id_sn, scope_key, _registry)
				_populate_palette(_search_edit.text)
				_refresh_all_custom_func_dropdowns()
				_refresh_library_list()
			)
			row.add_child(del_b)


# ------------------------------------------------------------------------------
# Phase 4: Quick-Add, Syntax Highlighting, Script Editor Jump & Undo/Redo
# ------------------------------------------------------------------------------
func _on_quick_add_block_chosen(def_id: StringName, global_spawn_pos: Vector2) -> void:
	_spawn_block_on_canvas(def_id, global_spawn_pos)


func _on_open_gd_in_script_editor() -> void:
	if _current_gd_path.is_empty():
		_on_save_and_compile_pressed()
		return
	_perform_save_and_compile()
	var res: Resource = ResourceLoader.load(_current_gd_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	if res is Script:
		EditorInterface.edit_resource(res)
		EditorInterface.set_main_screen_editor("Script")


func _create_gdscript_highlighter() -> CodeHighlighter:
	var hl := CodeHighlighter.new()
	hl.number_color = Color(0.984, 0.749, 0.141)       # Amber
	hl.symbol_color = Color(0.680, 0.740, 0.850)
	hl.function_color = Color(0.376, 0.647, 0.980)     # Sky blue
	hl.member_variable_color = Color(0.753, 0.835, 0.949)
	hl.add_color_region("\"", "\"", Color(0.290, 0.871, 0.502), false)
	hl.add_color_region("'", "'", Color(0.290, 0.871, 0.502), false)
	hl.add_color_region("#", "", Color(0.392, 0.455, 0.545), true)

	var kw_color := Color(0.957, 0.447, 0.714)         # Soft magenta
	for kw: String in [
		"extends", "class_name", "class", "func", "var", "const", "signal", "enum",
		"static", "if", "elif", "else", "match", "for", "in", "while", "break",
		"continue", "return", "pass", "await", "and", "or", "not", "is", "as",
		"self", "super", "true", "false", "null",
	]:
		hl.add_keyword_color(kw, kw_color)

	var annot_color := Color(0.753, 0.518, 0.988)      # Soft violet
	for annot: String in [
		"@tool", "@export", "@export_range", "@export_enum", "@export_file",
		"@export_node_path", "@export_group", "@export_category", "@onready",
		"@icon", "@warning_ignore", "@rpc",
	]:
		hl.add_keyword_color(annot, annot_color)

	var type_color := NCETheme.ACCENT_CYAN
	for tp: String in [
		"void", "int", "float", "bool", "String", "StringName", "NodePath",
		"Vector2", "Vector2i", "Vector3", "Vector3i", "Vector4", "Rect2",
		"Transform2D", "Transform3D", "Basis", "Quaternion", "Color",
		"Array", "Dictionary", "Node", "Node2D", "Node3D", "InputEvent",
		"Variant", "Callable",
	]:
		hl.add_keyword_color(tp, type_color)
	return hl


func _capture_graph_snapshot() -> Dictionary:
	return NCECompiler.build_graph_dict(_extends_type, _collect_top_instances(), _class_name_str)


func _record_undo_action(action_name: String, before_snapshot: Dictionary) -> void:
	if _undo_redo == null or _is_applying_undo or before_snapshot.is_empty():
		return
	var after_snapshot: Dictionary = _capture_graph_snapshot()
	if JSON.stringify(before_snapshot) == JSON.stringify(after_snapshot):
		return
	_undo_redo.create_action(action_name, UndoRedo.MERGE_DISABLE)
	_undo_redo.add_do_method(self, "_apply_graph_snapshot", after_snapshot)
	_undo_redo.add_undo_method(self, "_apply_graph_snapshot", before_snapshot)
	_undo_redo.commit_action(false)


func _apply_graph_snapshot(snapshot: Dictionary) -> void:
	_is_applying_undo = true
	_clear_canvas()
	_extends_type = str(snapshot.get("extends", "Node3D"))
	_class_name_str = str(snapshot.get("class_name", ""))
	var raw_blocks: Variant = snapshot.get("blocks", [])
	if raw_blocks is Array:
		for item: Variant in raw_blocks:
			if item is Dictionary:
				var inst: NCEBlockInstance = NCEBlockInstance.from_dict(item as Dictionary)
				var view := NCEBlockView.new()
				view.bind(inst, _registry)
				_add_top_level_view(view, inst.position, true)
	_is_applying_undo = false
	_refresh_status()
	_refresh_preview()

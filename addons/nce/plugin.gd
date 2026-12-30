@tool
extends EditorPlugin
## NCE (New Coding Environment) EditorPlugin entry point.
## Mounts the NCE main-screen workspace, docks GDScript Preview in the bottom panel,
## collapses the right Inspector column while NCE is active, and cleans up safely on reload.

var _registry: NCERegistry = null
var _compiler: NCECompiler = null
var _workspace: NCEWorkspace = null
var _preview_panel: Control = null
var _bottom_preview_btn: Button = null
var _hidden_inspector_entries: Array[Dictionary] = []
var _modified_splits: Array[Dictionary] = []


func _enter_tree() -> void:
	_registry = NCERegistry.new()
	_compiler = NCECompiler.new(_registry)

	_workspace = NCEWorkspace.new(_registry, _compiler)
	_workspace.name = "NCEWorkspace"
	_workspace.set_undo_redo(get_undo_redo())
	_workspace.set_preview_visibility_handler(Callable(self, "_on_toggle_bottom_preview"))
	EditorInterface.get_editor_main_screen().add_child(_workspace)

	# Mount live GDScript Preview in Godot's bottom panel (Output/Terminal area).
	_preview_panel = _workspace.create_detached_preview_panel()
	if _preview_panel != null:
		_bottom_preview_btn = add_control_to_bottom_panel(_preview_panel, "NCE GDScript")

	_make_visible(false)


func _exit_tree() -> void:
	_restore_inspector_docks()
	if _preview_panel != null and is_instance_valid(_preview_panel):
		remove_control_from_bottom_panel(_preview_panel)
		_preview_panel.queue_free()
	_preview_panel = null
	_bottom_preview_btn = null

	if _workspace != null and is_instance_valid(_workspace):
		var parent: Node = _workspace.get_parent()
		if parent != null:
			parent.remove_child(_workspace)
		_workspace.queue_free()
	_workspace = null
	_compiler = null
	_registry = null


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if _workspace != null and is_instance_valid(_workspace):
		_workspace.visible = visible
	if _bottom_preview_btn != null and is_instance_valid(_bottom_preview_btn):
		_bottom_preview_btn.visible = visible
	if visible:
		call_deferred("_hide_inspector_docks")
	else:
		_restore_inspector_docks()
		if _preview_panel != null and _preview_panel.is_visible_in_tree():
			hide_bottom_panel()


func _on_toggle_bottom_preview(show_panel: bool) -> void:
	if _preview_panel == null or not is_instance_valid(_preview_panel):
		return
	if show_panel:
		make_bottom_panel_item_visible(_preview_panel)
	else:
		hide_bottom_panel()


## Collapses the entire right-hand Inspector dock column while NCE is active so no empty bar remains.
func _hide_inspector_docks() -> void:
	if _workspace == null or not is_instance_valid(_workspace) or not _workspace.is_inside_tree():
		return
	if not _workspace.visible:
		return
	_restore_inspector_docks()

	var inspector: Control = EditorInterface.get_inspector()
	if inspector == null or not is_instance_valid(inspector):
		return

	var ws_ancestors: Dictionary = {}
	var p: Node = _workspace
	while p != null:
		ws_ancestors[p] = true
		p = p.get_parent()

	# Walk up from the Inspector to find every HSplitContainer shared with NCEWorkspace
	# and collapse the right-hand branch completely (including dragger & min width).
	var curr: Node = inspector
	while curr != null and curr.get_parent() != null:
		var par: Node = curr.get_parent()
		if ws_ancestors.has(par) and par is HSplitContainer:
			if curr is Control:
				var branch: Control = curr as Control
				var split := par as HSplitContainer
				# Only collapse branches on the right side (leave left Scene/FileSystem docks intact).
				if branch.global_position.x >= _workspace.global_position.x:
					_hidden_inspector_entries.append({
						"node": branch,
						"was_visible": branch.visible,
						"was_min": branch.custom_minimum_size,
					})
					_modified_splits.append({
						"split": split,
						"was_offset": split.split_offset,
						"was_dragger": split.dragger_visibility,
					})
					branch.custom_minimum_size = Vector2.ZERO
					branch.visible = false
					split.dragger_visibility = SplitContainer.DRAGGER_HIDDEN_COLLAPSED
					split.queue_sort()
		curr = par


## Restores any Inspector dock branches and split settings modified while NCE was active.
func _restore_inspector_docks() -> void:
	for entry: Dictionary in _hidden_inspector_entries:
		var node: Control = entry.get("node", null) as Control
		if node != null and is_instance_valid(node):
			node.custom_minimum_size = entry.get("was_min", Vector2.ZERO)
			node.visible = bool(entry.get("was_visible", true))
	_hidden_inspector_entries.clear()

	for s_entry: Dictionary in _modified_splits:
		var split: SplitContainer = s_entry.get("split", null) as SplitContainer
		if split != null and is_instance_valid(split):
			split.dragger_visibility = int(s_entry.get("was_dragger", SplitContainer.DRAGGER_VISIBLE)) as SplitContainer.DraggerVisibility
			split.split_offset = int(s_entry.get("was_offset", 0))
			split.queue_sort()
	_modified_splits.clear()


func _get_plugin_name() -> String:
	return "NCE"


func _get_plugin_icon() -> Texture2D:
	var base: Control = EditorInterface.get_base_control()
	if base != null and base.has_theme_icon("Script", "EditorIcons"):
		return base.get_theme_icon("Script", "EditorIcons")
	return null


func get_registry() -> NCERegistry:
	return _registry


func get_compiler() -> NCECompiler:
	return _compiler


func get_workspace() -> NCEWorkspace:
	return _workspace

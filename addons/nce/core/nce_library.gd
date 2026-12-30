@tool
class_name NCELibrary
extends RefCounted
## Manages reusable NCE custom functions & blocks across two persistent scopes:
##   - Local Project Library: `res://nce_library/`
##   - Global User Library:   `user://nce_global_library/`

const LOCAL_DIR := "res://nce_library"
const GLOBAL_DIR := "user://nce_global_library"
const CATEGORY_LOCAL := "Custom / Library"
const CATEGORY_GLOBAL := "Global Library"
const RETURN_VOID := -1

const _COL_LOCAL := Color(0.84, 0.34, 0.56)
const _COL_GLOBAL := Color(0.18, 0.72, 0.78)

var _local_entries: Dictionary = {}   # id (StringName) -> entry Dictionary
var _global_entries: Dictionary = {}  # id (StringName) -> entry Dictionary


func _init() -> void:
	ensure_directories()


## Ensures both local project and global user library directories exist on disk.
func ensure_directories() -> void:
	for res_or_user: String in [LOCAL_DIR, GLOBAL_DIR]:
		var abs_path: String = ProjectSettings.globalize_path(res_or_user)
		if not DirAccess.dir_exists_absolute(abs_path):
			DirAccess.make_dir_recursive_absolute(abs_path)


## Converts any free-form function name into a valid snake_case GDScript identifier.
static func sanitize_func_name(raw: String) -> String:
	var s: String = raw.strip_edges().to_lower()
	s = s.replace("-", "_").replace(" ", "_")
	var cleaned: String = ""
	for i: int in range(s.length()):
		var ch: String = s[i]
		var code: int = ch.unicode_at(0)
		var is_lower: bool = (code >= 97 and code <= 122)
		var is_digit: bool = (code >= 48 and code <= 57)
		if is_lower or is_digit or ch == "_":
			cleaned += ch
	while cleaned.contains("__"):
		cleaned = cleaned.replace("__", "_")
	cleaned = cleaned.trim_prefix("_").trim_suffix("_")
	if cleaned.is_empty():
		return "custom_func"
	var first_code: int = cleaned[0].unicode_at(0)
	if first_code >= 48 and first_code <= 57:
		cleaned = "fn_" + cleaned
	return cleaned


## Generates a standardized library block ID for a given function name.
static func make_entry_id(func_name: String) -> StringName:
	return StringName("custom_" + sanitize_func_name(func_name))


## Formats a return type sentinel (-1 = void) into a GDScript type name.
static func return_type_to_gd(return_type: Variant) -> String:
	if return_type == null:
		return "void"
	if return_type is String:
		var s: String = str(return_type).strip_edges()
		if s.is_empty() or s.to_lower() == "void":
			return "void"
		return s
	var t_int: int = int(return_type)
	if t_int == RETURN_VOID:
		return "void"
	return NCETypes.socket_type_to_gd_type(t_int as NCETypes.SocketType)


## Loads all JSON entries from both Local and Global libraries and registers them in `registry`.
func load_all(registry: NCERegistry = null) -> void:
	ensure_directories()
	_local_entries.clear()
	_global_entries.clear()

	_load_dir_into(GLOBAL_DIR, "global", _global_entries, registry)
	_load_dir_into(LOCAL_DIR, "local", _local_entries, registry)


## Saves a custom function/block entry to `"local"` or `"global"` scope and registers it dynamically.
func save_entry(entry_dict: Dictionary, scope: String = "local", registry: NCERegistry = null) -> Error:
	ensure_directories()
	var normalized_scope: String = "global" if scope == "global" else "local"
	var normalized: Dictionary = _normalize_entry(entry_dict, normalized_scope)
	var id_sn: StringName = StringName(str(normalized["id"]))
	var dir_path: String = GLOBAL_DIR if normalized_scope == "global" else LOCAL_DIR
	var file_path: String = "%s/%s.json" % [dir_path, String(id_sn)]

	var json_text: String = JSON.stringify(normalized, "\t")
	var file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(json_text + "\n")
	file.close()

	if normalized_scope == "global":
		_global_entries[id_sn] = normalized
	else:
		_local_entries[id_sn] = normalized

	if registry != null:
		register_entry_in_registry(normalized, registry)

	return OK


## Deletes a saved entry from `"local"` or `"global"` scope and unregisters it if requested.
func delete_entry(id: StringName, scope: String, registry: NCERegistry = null) -> Error:
	var normalized_scope: String = "global" if scope == "global" else "local"
	var dir_path: String = GLOBAL_DIR if normalized_scope == "global" else LOCAL_DIR
	var file_path: String = "%s/%s.json" % [dir_path, String(id)]
	var abs_path: String = ProjectSettings.globalize_path(file_path)

	if FileAccess.file_exists(file_path):
		var err: Error = DirAccess.remove_absolute(abs_path)
		if err != OK:
			return err

	if normalized_scope == "global":
		_global_entries.erase(id)
	else:
		_local_entries.erase(id)

	if registry != null:
		# Re-register fallback scope if an entry with the same ID exists in the other scope.
		var fallback: Dictionary = _local_entries.get(id, _global_entries.get(id, {}))
		if not fallback.is_empty():
			register_entry_in_registry(fallback, registry)
		else:
			registry.unregister(id)

	return OK


## Returns an entry by ID (local overrides global when `scope` is empty).
func get_entry(id: StringName, scope: String = "") -> Dictionary:
	if scope == "local":
		return _local_entries.get(id, {})
	if scope == "global":
		return _global_entries.get(id, {})
	if _local_entries.has(id):
		return _local_entries[id]
	if _global_entries.has(id):
		return _global_entries[id]
	return {}


## Looks up a library entry by its GDScript function name (local overrides global).
func get_entry_by_func_name(func_name: String) -> Dictionary:
	var clean: String = sanitize_func_name(func_name)
	for entry_var: Variant in _local_entries.values():
		var e: Dictionary = entry_var
		if str(e.get("func_name", "")) == clean or str(e.get("id", "")) == func_name:
			return e
	for entry_var: Variant in _global_entries.values():
		var e: Dictionary = entry_var
		if str(e.get("func_name", "")) == clean or str(e.get("id", "")) == func_name:
			return e
	return {}


## Returns all unique library functions (local overrides global on ID collision).
func list_functions(include_global: bool = true) -> Array[Dictionary]:
	var merged: Dictionary = {}
	if include_global:
		for id: Variant in _global_entries.keys():
			merged[id] = _global_entries[id]
	for id: Variant in _local_entries.keys():
		merged[id] = _local_entries[id]

	var out: Array[Dictionary] = []
	for entry_var: Variant in merged.values():
		if entry_var is Dictionary:
			out.append(entry_var as Dictionary)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("display_name", "")).to_lower() < str(b.get("display_name", "")).to_lower()
	)
	return out


## Returns all entries stored specifically in `"local"` or `"global"`.
func list_by_scope(scope: String) -> Array[Dictionary]:
	var src: Dictionary = _global_entries if scope == "global" else _local_entries
	var out: Array[Dictionary] = []
	for entry_var: Variant in src.values():
		if entry_var is Dictionary:
			out.append(entry_var as Dictionary)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("display_name", "")).to_lower() < str(b.get("display_name", "")).to_lower()
	)
	return out


## Exports a single saved library entry JSON to `target_path` for sharing.
func export_entry(id: StringName, target_path: String) -> Error:
	var entry: Dictionary = get_entry(id)
	if entry.is_empty():
		return ERR_DOES_NOT_EXIST
	var base_dir: String = target_path.get_base_dir()
	if not base_dir.is_empty():
		var abs_dir: String = ProjectSettings.globalize_path(base_dir)
		if not DirAccess.dir_exists_absolute(abs_dir):
			DirAccess.make_dir_recursive_absolute(abs_dir)
	var file: FileAccess = FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(entry, "\t") + "\n")
	file.close()
	return OK


## Imports a shared block JSON file into `target_scope` (`"local"` or `"global"`).
func import_entry(source_path: String, target_scope: String, registry: NCERegistry = null) -> Dictionary:
	if not FileAccess.file_exists(source_path):
		push_error("NCELibrary: Import file not found: %s" % source_path)
		return {}
	var text: String = FileAccess.get_file_as_string(source_path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_error("NCELibrary: Invalid JSON in %s" % source_path)
		return {}
	var normalized_scope: String = "global" if target_scope == "global" else "local"
	var entry: Dictionary = _normalize_entry(parsed as Dictionary, normalized_scope)
	var err: Error = save_entry(entry, normalized_scope, registry)
	if err != OK:
		push_error("NCELibrary: Failed to import %s (error %d)" % [source_path, err])
		return {}
	return entry


## Dynamically registers a library entry as an NCEBlockDef inside `registry`.
func register_entry_in_registry(entry: Dictionary, registry: NCERegistry) -> NCEBlockDef:
	var id_sn: StringName = StringName(str(entry.get("id", "")))
	var func_name: String = str(entry.get("func_name", sanitize_func_name(String(id_sn))))
	var display_name: String = str(entry.get("display_name", func_name))
	var scope: String = str(entry.get("scope", "local"))
	var default_cat: String = CATEGORY_GLOBAL if scope == "global" else CATEGORY_LOCAL
	var category: String = str(entry.get("category", default_cat))
	if category.is_empty():
		category = default_cat
	var color: Color = _COL_GLOBAL if scope == "global" else _COL_LOCAL

	var sockets: Array[Dictionary] = []
	var placeholders: Array[String] = []
	var raw_params: Variant = entry.get("params", [])
	if raw_params is Array:
		for p_var: Variant in raw_params:
			if p_var is Dictionary:
				var p: Dictionary = p_var
				var p_name: String = sanitize_func_name(str(p.get("name", "param")))
				var p_type: NCETypes.SocketType = int(p.get("type", NCETypes.SocketType.ANY)) as NCETypes.SocketType
				var p_default: Variant = NCEBlockInstance._deserialize_value(p.get("default_value", NCETypes.default_value_for_type(p_type)))
				sockets.append(NCEBlockDef.make_socket(p_name, p_name, p_type, p_default))
				placeholders.append("{" + p_name + "}")

	var ret_raw: Variant = entry.get("return_type", RETURN_VOID)
	var ret_type: NCETypes.SocketType = NCETypes.SocketType.ANY
	if ret_raw is int or ret_raw is float:
		var r_int: int = int(ret_raw)
		if r_int >= 0:
			ret_type = r_int as NCETypes.SocketType

	var gd_template: String = "%s(%s)" % [func_name, ", ".join(placeholders)]
	var def := NCEBlockDef.create(
		id_sn,
		display_name,
		category,
		NCETypes.BlockKind.CUSTOM,
		color,
		gd_template,
		sockets,
		ret_type,
		false
	)
	registry.register(def)
	return def


## Builds a normalized entry dictionary conforming to the NCE library JSON schema.
static func build_entry_dict(
	p_func_name: String,
	p_display_name: String,
	p_scope: String,
	p_params: Array[Dictionary],
	p_return_type: int,
	p_body_instances: Array[NCEBlockInstance],
	p_description: String = "",
	p_author: String = "",
	p_version: String = "1.0.0"
) -> Dictionary:
	var clean_name: String = sanitize_func_name(p_func_name)
	var id_str: String = String(make_entry_id(clean_name))
	var serialized_body: Array[Dictionary] = []
	for inst: NCEBlockInstance in p_body_instances:
		if inst != null:
			serialized_body.append(inst.to_dict())

	var serialized_params: Array[Dictionary] = []
	for p: Dictionary in p_params:
		var p_name: String = sanitize_func_name(str(p.get("name", "param")))
		var p_type: int = int(p.get("type", NCETypes.SocketType.ANY))
		var p_default: Variant = p.get("default_value", NCETypes.default_value_for_type(p_type as NCETypes.SocketType))
		serialized_params.append({
			"name": p_name,
			"type": p_type,
			"default_value": NCEBlockInstance._serialize_value(p_default),
		})

	var cat: String = CATEGORY_GLOBAL if p_scope == "global" else CATEGORY_LOCAL
	return {
		"id": id_str,
		"func_name": clean_name,
		"display_name": p_display_name.strip_edges() if not p_display_name.strip_edges().is_empty() else clean_name,
		"scope": p_scope,
		"description": p_description,
		"category": cat,
		"params": serialized_params,
		"return_type": p_return_type,
		"body": serialized_body,
		"author": p_author,
		"version": p_version,
	}


func _load_dir_into(dir_path: String, scope: String, target: Dictionary, registry: NCERegistry) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	var da: DirAccess = DirAccess.open(abs_dir)
	if da == null:
		return
	da.list_dir_begin()
	var fname: String = da.get_next()
	while not fname.is_empty():
		if not da.current_is_dir() and fname.ends_with(".json"):
			var full_path: String = "%s/%s" % [dir_path, fname]
			var raw_text: String = FileAccess.get_file_as_string(full_path)
			var parsed: Variant = JSON.parse_string(raw_text)
			if parsed is Dictionary:
				var entry: Dictionary = _normalize_entry(parsed as Dictionary, scope)
				var id_sn: StringName = StringName(str(entry["id"]))
				target[id_sn] = entry
				if registry != null:
					register_entry_in_registry(entry, registry)
		fname = da.get_next()
	da.list_dir_end()


func _normalize_entry(src: Dictionary, scope: String) -> Dictionary:
	var raw_func: String = str(src.get("func_name", ""))
	var raw_id: String = str(src.get("id", ""))
	if raw_func.is_empty():
		raw_func = raw_id.trim_prefix("custom_") if not raw_id.is_empty() else str(src.get("display_name", "custom_func"))
	var clean_func: String = sanitize_func_name(raw_func)
	var final_id: String = raw_id if not raw_id.is_empty() else String(make_entry_id(clean_func))
	var display: String = str(src.get("display_name", clean_func)).strip_edges()
	if display.is_empty():
		display = clean_func
	var default_cat: String = CATEGORY_GLOBAL if scope == "global" else CATEGORY_LOCAL
	var cat: String = str(src.get("category", default_cat))
	if cat.is_empty() or (scope == "global" and cat == CATEGORY_LOCAL):
		cat = default_cat

	var params_out: Array[Dictionary] = []
	var raw_params: Variant = src.get("params", [])
	if raw_params is Array:
		for p_var: Variant in raw_params:
			if p_var is Dictionary:
				var p: Dictionary = p_var
				params_out.append({
					"name": sanitize_func_name(str(p.get("name", "param"))),
					"type": int(p.get("type", NCETypes.SocketType.ANY)),
					"default_value": p.get("default_value", null),
				})

	var body_out: Array = []
	var raw_body: Variant = src.get("body", [])
	if raw_body is Array:
		body_out = (raw_body as Array).duplicate(true)

	var ret_raw: Variant = src.get("return_type", RETURN_VOID)
	var ret_val: int = RETURN_VOID
	if ret_raw is int or ret_raw is float:
		ret_val = int(ret_raw)

	return {
		"id": final_id,
		"func_name": clean_func,
		"display_name": display,
		"scope": scope,
		"description": str(src.get("description", "")),
		"category": cat,
		"params": params_out,
		"return_type": ret_val,
		"body": body_out,
		"author": str(src.get("author", "")),
		"version": str(src.get("version", "1.0.0")),
	}

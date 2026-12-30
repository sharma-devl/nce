@tool
class_name NCECompiler
extends RefCounted
## Recursively compiles an NCE block graph into clean, idiomatic GDScript 2.0 code
## and provides helpers to persist both `.nce` JSON sources and compiled `.gd` files.

const _INDENT := "\t"
const _FORMAT_VERSION := 1
const _RAW_SOCKET_NAMES: Array[String] = [
	"name", "type", "params", "return_type", "item", "items",
	"pairs", "values", "args", "declaration", "property", "signal",
	"iterable", "expression", "scene", "types", "instance",
]

var _registry: NCERegistry = null
var _library: NCELibrary = null
## Parameter names in scope for the currently compiling function body (never auto-quoted as strings).
var _active_param_names: Dictionary = {}


func _init(registry: NCERegistry = null, library: NCELibrary = null) -> void:
	if registry != null:
		_registry = registry
	else:
		_registry = NCERegistry.new()
	_library = library


## Returns the NCERegistry used by this compiler.
func get_registry() -> NCERegistry:
	return _registry


## Attaches or replaces the NCELibrary used to inline self-contained custom function definitions.
func set_library(library: NCELibrary) -> void:
	_library = library


## Returns the attached NCELibrary (or null if none is attached).
func get_library() -> NCELibrary:
	return _library


## Builds a standardized `.nce` graph Dictionary ready for JSON serialization or saving.
static func build_graph_dict(
	extends_type: String,
	blocks: Array[NCEBlockInstance],
	class_name_str: String = ""
) -> Dictionary:
	var serialized_blocks: Array[Dictionary] = []
	for block: NCEBlockInstance in blocks:
		if block != null:
			serialized_blocks.append(block.to_dict())
	return {
		"nce_version": _FORMAT_VERSION,
		"extends": extends_type,
		"class_name": class_name_str,
		"blocks": serialized_blocks,
	}


## Compiles a graph Dictionary (loaded from `.nce` JSON) directly into GDScript 2.0 source.
func compile_graph_dict(graph_dict: Dictionary) -> String:
	var extends_type: String = str(graph_dict.get("extends", "Node"))
	var class_name_str: String = str(graph_dict.get("class_name", ""))
	var blocks: Array[NCEBlockInstance] = []
	var raw_blocks: Variant = graph_dict.get("blocks", [])
	if raw_blocks is Array:
		for item: Variant in raw_blocks:
			if item is Dictionary:
				blocks.append(NCEBlockInstance.from_dict(item))
			elif item is NCEBlockInstance:
				blocks.append(item)
	return compile(extends_type, blocks, class_name_str)


## Compiles top-level blocks into clean, idiomatic GDScript 2.0 source code.
func compile(
	extends_type: String,
	blocks: Array[NCEBlockInstance],
	class_name_str: String = ""
) -> String:
	var file_annotations: Array[String] = []
	var resolved_extends: String = extends_type.strip_edges()
	var resolved_class_name: String = class_name_str.strip_edges()

	var signals_sec: Array[String] = []
	var enums_sec: Array[String] = []
	var consts_sec: Array[String] = []
	var vars_sec: Array[String] = []
	var inner_classes_sec: Array[String] = []
	var hats_sec: Array[String] = []
	var funcs_sec: Array[String] = []
	var pending_func_annotations: Array[String] = []
	var warnings_sec: Array[String] = []
	var defined_func_names: Dictionary = {}

	var ordered_top: Array[NCEBlockInstance] = _flatten_chain(blocks)
	for block: NCEBlockInstance in ordered_top:
		var def: NCEBlockDef = _registry.get_def(block.def_id)
		if def == null:
			warnings_sec.append("# [NCE] Unknown block def_id: %s" % String(block.def_id))
			continue

		match block.def_id:
			&"@tool":
				if not file_annotations.has("@tool"):
					file_annotations.append("@tool")
			&"@icon":
				var icon_line: String = _compile_single_line(block, def)
				file_annotations.append(icon_line)
			&"@warning_ignore":
				file_annotations.append(_compile_single_line(block, def))
			&"@rpc":
				pending_func_annotations.append(_compile_single_line(block, def))
			&"extends":
				var ext_val: String = _resolve_socket_expr(block, def, "type")
				if not ext_val.is_empty():
					resolved_extends = ext_val
			&"class_name":
				var cn_val: String = _resolve_socket_expr(block, def, "name")
				if not cn_val.is_empty():
					resolved_class_name = cn_val
			&"signal":
				signals_sec.append(_compile_single_line(block, def))
			&"enum":
				enums_sec.append(_compile_single_line(block, def))
			&"const":
				consts_sec.append(_compile_single_line(block, def))
			&"var", &"@export", &"@export_range", &"@export_enum", &"@export_file", \
			&"@export_node_path", &"@export_group", &"@export_category", &"@onready":
				vars_sec.append(_compile_single_line(block, def))
			&"class":
				inner_classes_sec.append(_compile_block_with_body(block, def, 0))
			&"func", &"custom_func_def":
				var fn_name: String = _get_func_def_name(block)
				if not fn_name.is_empty():
					defined_func_names[fn_name] = true
				var prev_params: Dictionary = _active_param_names.duplicate()
				_set_active_params_for_block(block)
				var func_code: String = _compile_custom_func_def(block, def) if block.def_id == &"custom_func_def" else _compile_block_with_body(block, def, 0)
				_active_param_names = prev_params
				if not pending_func_annotations.is_empty():
					func_code = "\n".join(pending_func_annotations) + "\n" + func_code
					pending_func_annotations.clear()
				funcs_sec.append(func_code)
			&"static":
				var decl_line: String = _compile_single_line(block, def)
				if block.body.is_empty():
					funcs_sec.append(decl_line)
				else:
					funcs_sec.append(_compile_block_with_body(block, def, 0))
			_:
				if def.kind == NCETypes.BlockKind.HAT:
					var prev_hat_params: Dictionary = _active_param_names.duplicate()
					_set_active_params_for_hat(block.def_id)
					var hat_code: String = _compile_block_with_body(block, def, 0)
					_active_param_names = prev_hat_params
					if not pending_func_annotations.is_empty():
						hat_code = "\n".join(pending_func_annotations) + "\n" + hat_code
						pending_func_annotations.clear()
					hats_sec.append(hat_code)
				else:
					warnings_sec.append(
						"# [NCE] Stray top-level block (%s): %s"
						% [String(block.def_id), _compile_single_line(block, def)]
					)

	# Inline self-contained definitions for any Local/Global library functions referenced by the graph.
	if _library != null:
		var referenced: Array[String] = []
		var seen_refs: Dictionary = {}
		for block: NCEBlockInstance in ordered_top:
			_collect_referenced_custom_funcs(block, seen_refs, referenced)
		var queue_idx: int = 0
		while queue_idx < referenced.size():
			var ref_name: String = referenced[queue_idx]
			queue_idx += 1
			if defined_func_names.has(ref_name):
				continue
			var lib_entry: Dictionary = _library.get_entry_by_func_name(ref_name)
			if lib_entry.is_empty():
				continue
			var lib_func_name: String = str(lib_entry.get("func_name", ref_name))
			if defined_func_names.has(lib_func_name):
				continue
			defined_func_names[lib_func_name] = true
			var entry_body: Array[NCEBlockInstance] = _extract_block_array(lib_entry.get("body", []))
			for body_blk: NCEBlockInstance in entry_body:
				_collect_referenced_custom_funcs(body_blk, seen_refs, referenced)
			funcs_sec.append(_compile_library_entry_func(lib_entry, entry_body))

	# Keep any trailing dangling @rpc annotation visible rather than silently dropping it.
	for leftover: String in pending_func_annotations:
		warnings_sec.append("# [NCE] Unattached annotation: %s" % leftover)

	var sections: Array[String] = []

	var header_lines: Array[String] = []
	for annot: String in file_annotations:
		header_lines.append(annot)
	if not resolved_extends.is_empty():
		header_lines.append("extends %s" % resolved_extends)
	if not resolved_class_name.is_empty():
		header_lines.append("class_name %s" % resolved_class_name)
	if not header_lines.is_empty():
		sections.append("\n".join(header_lines))

	if not signals_sec.is_empty():
		sections.append("\n".join(signals_sec))
	if not enums_sec.is_empty():
		sections.append("\n".join(enums_sec))
	if not consts_sec.is_empty():
		sections.append("\n".join(consts_sec))
	if not vars_sec.is_empty():
		sections.append("\n".join(vars_sec))
	if not inner_classes_sec.is_empty():
		sections.append("\n\n".join(inner_classes_sec))
	if not hats_sec.is_empty():
		sections.append("\n\n".join(hats_sec))
	if not funcs_sec.is_empty():
		sections.append("\n\n".join(funcs_sec))
	if not warnings_sec.is_empty():
		sections.append("\n".join(warnings_sec))

	return "\n\n".join(sections) + "\n"


## Saves both the `.nce` JSON graph source and the compiled `.gd` script file.
func save_compiled_script(graph_dict: Dictionary, nce_path: String, gd_path: String) -> Error:
	var nce_err: Error = _ensure_parent_dir(nce_path)
	if nce_err != OK:
		return nce_err
	var gd_err: Error = _ensure_parent_dir(gd_path)
	if gd_err != OK:
		return gd_err

	var json_text: String = JSON.stringify(graph_dict, "\t")
	var nce_file: FileAccess = FileAccess.open(nce_path, FileAccess.WRITE)
	if nce_file == null:
		return FileAccess.get_open_error()
	nce_file.store_string(json_text + "\n")
	nce_file.close()

	var compiled_code: String = compile_graph_dict(graph_dict)
	var gd_file: FileAccess = FileAccess.open(gd_path, FileAccess.WRITE)
	if gd_file == null:
		return FileAccess.get_open_error()
	gd_file.store_string(compiled_code)
	gd_file.close()

	return OK


## Loads and parses a `.nce` JSON graph file into a Dictionary.
static func load_graph_dict(nce_path: String) -> Dictionary:
	if not FileAccess.file_exists(nce_path):
		push_error("NCECompiler: File not found: %s" % nce_path)
		return {}
	var text: String = FileAccess.get_file_as_string(nce_path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_error("NCECompiler: Invalid JSON in %s" % nce_path)
	return {}


# ------------------------------------------------------------------------------
# Statement & Body Compilation
# ------------------------------------------------------------------------------
func _compile_statements(blocks: Array[NCEBlockInstance], indent_level: int) -> String:
	var flat: Array[NCEBlockInstance] = _flatten_chain(blocks)
	var indent: String = _indent_str(indent_level)
	if flat.is_empty():
		return indent + "pass"

	var lines: Array[String] = []
	for block: NCEBlockInstance in flat:
		var def: NCEBlockDef = _registry.get_def(block.def_id)
		if def == null:
			lines.append(indent + "# [NCE] Unknown block: %s" % String(block.def_id))
			continue
		lines.append(_compile_statement(block, def, indent_level))
	return "\n".join(lines)


func _compile_statement(block: NCEBlockInstance, def: NCEBlockDef, indent_level: int) -> String:
	var indent: String = _indent_str(indent_level)

	if block.def_id == &"if":
		return _compile_if(block, def, indent_level)
	if block.def_id == &"match":
		return _compile_match(block, def, indent_level)
	if def.has_body:
		return _compile_block_with_body(block, def, indent_level)

	var raw_stmt: String = _compile_single_line(block, def)
	var split_lines: PackedStringArray = raw_stmt.split("\n")
	var indented_lines: Array[String] = []
	for l: String in split_lines:
		indented_lines.append(indent + l)
	return "\n".join(indented_lines)


func _compile_block_with_body(block: NCEBlockInstance, def: NCEBlockDef, indent_level: int) -> String:
	var indent: String = _indent_str(indent_level)
	var header: String = indent + _compile_single_line(block, def)
	var body_text: String = _compile_statements(block.body, indent_level + 1)
	return header + "\n" + body_text


func _compile_if(block: NCEBlockInstance, def: NCEBlockDef, indent_level: int) -> String:
	var indent: String = _indent_str(indent_level)
	var parts: Array[String] = []
	parts.append(indent + _compile_single_line(block, def))
	parts.append(_compile_statements(block.body, indent_level + 1))

	for branch: Dictionary in block.branches:
		var cond_val: Variant = branch.get("condition", true)
		var cond_expr: String = _format_variant_or_block(cond_val, NCETypes.SocketType.BOOL, false)
		parts.append(indent + "elif %s:" % cond_expr)
		var branch_body: Array[NCEBlockInstance] = _extract_block_array(branch.get("body", []))
		parts.append(_compile_statements(branch_body, indent_level + 1))

	if not block.else_body.is_empty():
		parts.append(indent + "else:")
		parts.append(_compile_statements(block.else_body, indent_level + 1))

	return "\n".join(parts)


func _compile_match(block: NCEBlockInstance, def: NCEBlockDef, indent_level: int) -> String:
	var indent: String = _indent_str(indent_level)
	var case_indent: String = _indent_str(indent_level + 1)
	var parts: Array[String] = []
	parts.append(indent + _compile_single_line(block, def))

	if block.branches.is_empty():
		parts.append(case_indent + "pass")
		return "\n".join(parts)

	for branch: Dictionary in block.branches:
		var pattern_val: Variant = branch.get("condition", "_")
		var pattern_expr: String = "_"
		if pattern_val is NCEBlockInstance:
			pattern_expr = _compile_expression(pattern_val as NCEBlockInstance)
		elif pattern_val is String:
			var s: String = str(pattern_val).strip_edges()
			pattern_expr = s if not s.is_empty() else "_"
		elif pattern_val != null:
			pattern_expr = _format_variant_or_block(pattern_val, NCETypes.SocketType.ANY, false)
		parts.append(case_indent + "%s:" % pattern_expr)
		var branch_body: Array[NCEBlockInstance] = _extract_block_array(branch.get("body", []))
		parts.append(_compile_statements(branch_body, indent_level + 2))

	return "\n".join(parts)


# ------------------------------------------------------------------------------
# Expressions & Templates
# ------------------------------------------------------------------------------
func _compile_single_line(block: NCEBlockInstance, def: NCEBlockDef) -> String:
	if block.def_id == &"return":
		var has_value: bool = block.inputs.has("value") and block.inputs["value"] != null
		if not has_value:
			return "return"
		var ret_expr: String = _resolve_socket_expr(block, def, "value")
		if ret_expr.is_empty() or ret_expr == "null":
			return "return"
		return "return %s" % ret_expr

	return _apply_template(block, def)


func _compile_expression(block: NCEBlockInstance) -> String:
	var def: NCEBlockDef = _registry.get_def(block.def_id)
	if def == null:
		return "null"
	return _apply_template(block, def)


func _apply_template(block: NCEBlockInstance, def: NCEBlockDef) -> String:
	# Smart custom_func_call compilation with typed parameter sockets from custom_meta.
	if block.def_id == &"custom_func_call" and block.custom_meta.has("param_defs"):
		var fn_name: String = str(block.custom_meta.get("func_name", block.inputs.get("name", "custom_func"))).strip_edges()
		if fn_name.is_empty():
			fn_name = "custom_func"
		var arg_exprs: Array[String] = []
		var raw_pdefs: Variant = block.custom_meta.get("param_defs", [])
		if raw_pdefs is Array:
			for p_var: Variant in raw_pdefs:
				if p_var is Dictionary:
					var p: Dictionary = p_var
					var p_name: String = str(p.get("name", "param"))
					var p_type: NCETypes.SocketType = int(p.get("type", NCETypes.SocketType.ANY)) as NCETypes.SocketType
					var raw_val: Variant = block.inputs.get(p_name, NCEBlockInstance._deserialize_value(p.get("default_value", null)))
					arg_exprs.append(_format_variant_or_block(raw_val, p_type, false))
		return "%s(%s)" % [fn_name, ", ".join(arg_exprs)]

	var output: String = def.gd_template

	for socket: Dictionary in def.sockets:
		var s_name: String = str(socket.get("name", ""))
		var placeholder: String = "{" + s_name + "}"
		var expr: String = _resolve_socket_expr(block, def, s_name)

		# Allow custom_meta hook to override custom function name.
		if (block.def_id == &"custom_func_call" or block.def_id == &"custom_func_def") and s_name == "name":
			if block.custom_meta.has("func_name"):
				var meta_name: String = str(block.custom_meta["func_name"]).strip_edges()
				if not meta_name.is_empty():
					expr = meta_name

		# Simplify `{target}.position += ...` -> `position += ...` when target is self/empty.
		if s_name == "target" and (expr == "self" or expr.is_empty()) and output.contains(placeholder + "."):
			output = output.replace(placeholder + ".", "")
		else:
			output = output.replace(placeholder, expr)

	return output


func _resolve_socket_expr(block: NCEBlockInstance, def: NCEBlockDef, socket_name: String) -> String:
	var socket: Dictionary = def.get_socket(socket_name)
	var socket_type: NCETypes.SocketType = socket.get("type", NCETypes.SocketType.ANY) as NCETypes.SocketType
	var raw_value: Variant = null

	if block.inputs.has(socket_name):
		raw_value = block.inputs[socket_name]
	elif socket.has("default_value"):
		raw_value = socket["default_value"]

	var is_raw: bool = _is_raw_socket(def.id, socket_name, socket_type)
	return _format_variant_or_block(raw_value, socket_type, is_raw)


func _format_variant_or_block(
	value: Variant,
	expected_type: NCETypes.SocketType,
	is_raw_code: bool
) -> String:
	if value is NCEBlockInstance:
		return _compile_expression(value as NCEBlockInstance)
	if value == null:
		return "null"

	match typeof(value):
		TYPE_BOOL:
			return "true" if value else "false"
		TYPE_INT:
			if expected_type == NCETypes.SocketType.FLOAT:
				return _format_float(float(value))
			return str(value)
		TYPE_FLOAT:
			if expected_type == NCETypes.SocketType.INT:
				return str(int(round(value as float)))
			return _format_float(value as float)
		TYPE_STRING:
			var s: String = value
			if is_raw_code or _active_param_names.has(s.strip_edges()):
				return s.strip_edges() if _active_param_names.has(s.strip_edges()) else s
			if expected_type == NCETypes.SocketType.NODE_PATH:
				return "NodePath(%s)" % _quote_string(s)
			if expected_type == NCETypes.SocketType.STRING_NAME:
				return "&%s" % _quote_string(s)
			return _quote_string(s)
		TYPE_STRING_NAME:
			var sn: String = String(value)
			if is_raw_code:
				return sn
			return "&%s" % _quote_string(sn)
		TYPE_NODE_PATH:
			var np: String = String(value)
			return "NodePath(%s)" % _quote_string(np)
		TYPE_VECTOR2:
			var v: Vector2 = value
			return "Vector2(%s, %s)" % [_format_float(v.x), _format_float(v.y)]
		TYPE_VECTOR2I:
			var v: Vector2i = value
			return "Vector2i(%d, %d)" % [v.x, v.y]
		TYPE_VECTOR3:
			var v: Vector3 = value
			return "Vector3(%s, %s, %s)" % [
				_format_float(v.x),
				_format_float(v.y),
				_format_float(v.z),
			]
		TYPE_VECTOR3I:
			var v: Vector3i = value
			return "Vector3i(%d, %d, %d)" % [v.x, v.y, v.z]
		TYPE_VECTOR4:
			var v: Vector4 = value
			return "Vector4(%s, %s, %s, %s)" % [
				_format_float(v.x),
				_format_float(v.y),
				_format_float(v.z),
				_format_float(v.w),
			]
		TYPE_COLOR:
			var c: Color = value
			return "Color(%s, %s, %s, %s)" % [
				_format_float(c.r),
				_format_float(c.g),
				_format_float(c.b),
				_format_float(c.a),
			]
		TYPE_RECT2:
			var r: Rect2 = value
			return "Rect2(%s, %s, %s, %s)" % [
				_format_float(r.position.x),
				_format_float(r.position.y),
				_format_float(r.size.x),
				_format_float(r.size.y),
			]
		TYPE_TRANSFORM2D:
			var t: Transform2D = value
			return "Transform2D(%s, %s, %s)" % [
				_format_variant_or_block(t.x, NCETypes.SocketType.VECTOR2, false),
				_format_variant_or_block(t.y, NCETypes.SocketType.VECTOR2, false),
				_format_variant_or_block(t.origin, NCETypes.SocketType.VECTOR2, false),
			]
		TYPE_TRANSFORM3D:
			var t: Transform3D = value
			return "Transform3D(%s, %s)" % [
				_format_variant_or_block(t.basis, NCETypes.SocketType.BASIS, false),
				_format_variant_or_block(t.origin, NCETypes.SocketType.VECTOR3, false),
			]
		TYPE_BASIS:
			var b: Basis = value
			return "Basis(%s, %s, %s)" % [
				_format_variant_or_block(b.x, NCETypes.SocketType.VECTOR3, false),
				_format_variant_or_block(b.y, NCETypes.SocketType.VECTOR3, false),
				_format_variant_or_block(b.z, NCETypes.SocketType.VECTOR3, false),
			]
		TYPE_QUATERNION:
			var q: Quaternion = value
			return "Quaternion(%s, %s, %s, %s)" % [
				_format_float(q.x),
				_format_float(q.y),
				_format_float(q.z),
				_format_float(q.w),
			]
		TYPE_ARRAY:
			var elems: Array[String] = []
			for item: Variant in value:
				elems.append(_format_variant_or_block(item, NCETypes.SocketType.ANY, false))
			return "[%s]" % ", ".join(elems)
		TYPE_DICTIONARY:
			var pairs: Array[String] = []
			var d: Dictionary = value
			for k: Variant in d.keys():
				var ks: String = _format_variant_or_block(k, NCETypes.SocketType.ANY, false)
				var vs: String = _format_variant_or_block(d[k], NCETypes.SocketType.ANY, false)
				pairs.append("%s: %s" % [ks, vs])
			return "{%s}" % ", ".join(pairs)
		TYPE_CALLABLE:
			var c: Callable = value
			return String(c.get_method())
		_:
			return str(value)


## Determines whether a literal String in a socket represents raw GDScript code/identifiers
## rather than a quoted String literal.
func _is_raw_socket(
	def_id: StringName,
	socket_name: String,
	socket_type: NCETypes.SocketType
) -> bool:
	if socket_type == NCETypes.SocketType.NODE or socket_type == NCETypes.SocketType.CALLABLE:
		return true

	# Explicitly raw identifier/expression sockets shared across definitions.
	if _RAW_SOCKET_NAMES.has(socket_name):
		# `@export_group(name)` and `@export_category(name)` expect quoted strings.
		if (def_id == &"@export_group" or def_id == &"@export_category") and socket_name == "name":
			return false
		return true

	if def_id == &"@onready" and socket_name == "value":
		return true
	if (def_id == &"assign" or def_id == &"add_assign" or def_id == &"sub_assign") and socket_name == "target":
		return true
	if (def_id == &"is" or def_id == &"as") and (socket_name == "value" or socket_name == "type"):
		return true
	if def_id == &"custom_func_call" and socket_name == "name":
		return true
	if def_id == &"custom_func_def" and (socket_name == "name" or socket_name == "params" or socket_name == "return_type"):
		return true

	return false


func _format_float(value: float) -> String:
	if is_nan(value):
		return "NAN"
	if is_inf(value):
		return "INF" if value > 0.0 else "-INF"
	var text: String = str(value)
	if not text.contains(".") and not text.contains("e") and not text.contains("E"):
		text += ".0"
	return text


func _quote_string(text: String) -> String:
	var escaped: String = text.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t")
	return "\"%s\"" % escaped


func _indent_str(level: int) -> String:
	var s: String = ""
	for _i: int in range(level):
		s += _INDENT
	return s


## Flattens an array of blocks while also following optional `.next` linked pointers safely.
func _flatten_chain(blocks: Array[NCEBlockInstance]) -> Array[NCEBlockInstance]:
	var result: Array[NCEBlockInstance] = []
	var visited: Dictionary = {}
	for b: NCEBlockInstance in blocks:
		var curr: NCEBlockInstance = b
		while curr != null:
			if visited.has(curr.uid) and not curr.uid.is_empty():
				break
			if not curr.uid.is_empty():
				visited[curr.uid] = true
			result.append(curr)
			curr = curr.next
	return result


func _extract_block_array(raw: Variant) -> Array[NCEBlockInstance]:
	var out: Array[NCEBlockInstance] = []
	if raw is Array:
		for item: Variant in raw:
			if item is NCEBlockInstance:
				out.append(item)
			elif item is Dictionary:
				out.append(NCEBlockInstance.from_dict(item))
	return out


func _ensure_parent_dir(res_path: String) -> Error:
	var base_dir: String = res_path.get_base_dir()
	if base_dir.is_empty():
		return OK
	var global_dir: String = ProjectSettings.globalize_path(base_dir)
	if DirAccess.dir_exists_absolute(global_dir):
		return OK
	return DirAccess.make_dir_recursive_absolute(global_dir)


# ------------------------------------------------------------------------------
# Custom Function & Library Inlining Helpers
# ------------------------------------------------------------------------------
func _get_func_def_name(block: NCEBlockInstance) -> String:
	if block.custom_meta.has("func_name"):
		var mn: String = str(block.custom_meta["func_name"]).strip_edges()
		if not mn.is_empty():
			return mn
	return str(block.inputs.get("name", "")).strip_edges()


func _set_active_params_for_hat(def_id: StringName) -> void:
	_active_param_names.clear()
	if def_id == &"always" or def_id == &"on_physics":
		_active_param_names["delta"] = true
	elif def_id == &"on_input" or def_id == &"on_unhandled_input" or def_id == &"on_shortcut_input":
		_active_param_names["event"] = true
	elif def_id == &"on_notification":
		_active_param_names["what"] = true


func _set_active_params_for_block(block: NCEBlockInstance) -> void:
	_active_param_names.clear()
	var raw_list: Variant = block.custom_meta.get("params_list", [])
	if raw_list is Array and not (raw_list as Array).is_empty():
		for p_var: Variant in raw_list:
			if p_var is Dictionary:
				var pn: String = str((p_var as Dictionary).get("name", "")).strip_edges()
				if not pn.is_empty():
					_active_param_names[pn] = true
		return
	var raw_params_str: String = str(block.inputs.get("params", "")).strip_edges()
	if not raw_params_str.is_empty():
		for part: String in raw_params_str.split(","):
			var p_token: String = part.strip_edges().split(":")[0].split("=")[0].strip_edges()
			if not p_token.is_empty():
				_active_param_names[p_token] = true


func _compile_custom_func_def(block: NCEBlockInstance, def: NCEBlockDef) -> String:
	if block.custom_meta.has("params_list"):
		var fn_name: String = _get_func_def_name(block)
		var params_list: Array = block.custom_meta.get("params_list", []) as Array
		var param_str: String = _format_param_signature(params_list)
		var ret_str: String = NCELibrary.return_type_to_gd(block.custom_meta.get("return_type", NCELibrary.RETURN_VOID))
		var header: String = "func %s(%s) -> %s:" % [fn_name, param_str, ret_str]
		return header + "\n" + _compile_statements(block.body, 1)
	return _compile_block_with_body(block, def, 0)


func _compile_library_entry_func(entry: Dictionary, body_blocks: Array[NCEBlockInstance]) -> String:
	var fn_name: String = str(entry.get("func_name", "custom_func"))
	var raw_params: Variant = entry.get("params", [])
	var param_arr: Array = raw_params as Array if raw_params is Array else []
	var param_str: String = _format_param_signature(param_arr)
	var ret_str: String = NCELibrary.return_type_to_gd(entry.get("return_type", NCELibrary.RETURN_VOID))

	var prev_params: Dictionary = _active_param_names.duplicate()
	_active_param_names.clear()
	for p_var: Variant in param_arr:
		if p_var is Dictionary:
			var pn: String = str((p_var as Dictionary).get("name", "")).strip_edges()
			if not pn.is_empty():
				_active_param_names[pn] = true

	var header: String = "func %s(%s) -> %s:" % [fn_name, param_str, ret_str]
	var body_code: String = _compile_statements(body_blocks, 1)
	_active_param_names = prev_params
	return header + "\n" + body_code


func _format_param_signature(params: Array) -> String:
	var parts: Array[String] = []
	for p_var: Variant in params:
		if p_var is Dictionary:
			var p: Dictionary = p_var
			var pn: String = str(p.get("name", "param"))
			var pt: NCETypes.SocketType = int(p.get("type", NCETypes.SocketType.ANY)) as NCETypes.SocketType
			var gd_type: String = NCETypes.socket_type_to_gd_type(pt)
			var raw_def: Variant = NCEBlockInstance._deserialize_value(p.get("default_value", null))
			if raw_def != null:
				var def_expr: String = _format_variant_or_block(raw_def, pt, false)
				parts.append("%s: %s = %s" % [pn, gd_type, def_expr])
			else:
				parts.append("%s: %s" % [pn, gd_type])
	return ", ".join(parts)


func _collect_referenced_custom_funcs(
	block: NCEBlockInstance,
	seen: Dictionary,
	out_names: Array[String]
) -> void:
	if block == null:
		return
	var curr: NCEBlockInstance = block
	var chain_seen: Dictionary = {}
	while curr != null:
		if not curr.uid.is_empty() and chain_seen.has(curr.uid):
			break
		if not curr.uid.is_empty():
			chain_seen[curr.uid] = true

		if curr.def_id == &"custom_func_call":
			var fn: String = str(curr.custom_meta.get("func_name", curr.inputs.get("name", ""))).strip_edges()
			if not fn.is_empty() and not seen.has(fn):
				seen[fn] = true
				out_names.append(fn)
		elif _library != null and not _library.get_entry(curr.def_id).is_empty():
			var lib_e: Dictionary = _library.get_entry(curr.def_id)
			var lfn: String = str(lib_e.get("func_name", "")).strip_edges()
			if not lfn.is_empty() and not seen.has(lfn):
				seen[lfn] = true
				out_names.append(lfn)

		for val: Variant in curr.inputs.values():
			if val is NCEBlockInstance:
				_collect_referenced_custom_funcs(val as NCEBlockInstance, seen, out_names)
		for child: NCEBlockInstance in curr.body:
			_collect_referenced_custom_funcs(child, seen, out_names)
		for child: NCEBlockInstance in curr.else_body:
			_collect_referenced_custom_funcs(child, seen, out_names)
		for branch: Dictionary in curr.branches:
			var cond: Variant = branch.get("condition", null)
			if cond is NCEBlockInstance:
				_collect_referenced_custom_funcs(cond as NCEBlockInstance, seen, out_names)
			var b_body: Array[NCEBlockInstance] = _extract_block_array(branch.get("body", []))
			for child: NCEBlockInstance in b_body:
				_collect_referenced_custom_funcs(child, seen, out_names)

		curr = curr.next

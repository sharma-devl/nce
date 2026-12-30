@tool
class_name NCERegistry
extends RefCounted
## Data-driven registry containing all built-in GDScript keywords, annotations, types,
## math/utility helpers, operators, lifecycle hats, game actions, and custom block templates.

const CAT_HATS := "Lifecycle Hats"
const CAT_CONTROL := "Control Flow & Logic"
const CAT_DECL := "Declarations & OOP"
const CAT_LIT := "Literals & Constants"
const CAT_DEBUG := "Debug & Loading"
const CAT_ANNOT := "Annotations"
const CAT_TYPES := "Types & Constructors"
const CAT_MATH := "Math & Utility"
const CAT_OPS := "Operators"
const CAT_ACTIONS := "Game Actions"
const CAT_CUSTOM := "Custom"

const _COL_HATS := Color(0.88, 0.52, 0.16)
const _COL_CONTROL := Color(0.82, 0.62, 0.18)
const _COL_DECL := Color(0.56, 0.34, 0.78)
const _COL_LIT := Color(0.24, 0.62, 0.54)
const _COL_DEBUG := Color(0.70, 0.36, 0.44)
const _COL_ANNOT := Color(0.66, 0.42, 0.76)
const _COL_TYPES := Color(0.22, 0.56, 0.80)
const _COL_MATH := Color(0.26, 0.66, 0.38)
const _COL_OPS := Color(0.32, 0.68, 0.42)
const _COL_ACTIONS := Color(0.25, 0.46, 0.86)
const _COL_CUSTOM := Color(0.84, 0.32, 0.48)

var _defs: Dictionary = {}
## Legacy ID aliases (old_id -> canonical_id) so saved .nce graphs keep loading seamlessly.
var _aliases: Dictionary = {}
var _category_order: Array[String] = [
	CAT_HATS,
	CAT_ACTIONS,
	CAT_CONTROL,
	CAT_DECL,
	CAT_ANNOT,
	CAT_TYPES,
	CAT_MATH,
	CAT_OPS,
	CAT_LIT,
	CAT_DEBUG,
	CAT_CUSTOM,
]


func _init() -> void:
	_register_all()


## Registers a block definition into the registry, keyed by def.id.
func register(def: NCEBlockDef) -> void:
	if def == null or def.id == &"":
		push_warning("NCERegistry: Attempted to register invalid block definition.")
		return
	_defs[def.id] = def
	if not _category_order.has(def.category):
		_category_order.append(def.category)


## Removes a registered block definition by ID (used when deleting library entries).
func unregister(id: StringName) -> void:
	_defs.erase(id)


## Registers a legacy ID alias pointing to a canonical registered block ID.
func register_alias(alias_id: StringName, canonical_id: StringName) -> void:
	if alias_id == &"" or canonical_id == &"":
		return
	_aliases[alias_id] = canonical_id


## Returns the block definition matching `id` (or its canonical alias target), or null if not found.
func get_def(id: StringName) -> NCEBlockDef:
	var resolved_id: StringName = _aliases.get(id, id) as StringName
	return _defs.get(resolved_id, null) as NCEBlockDef


## Returns true if a definition (or legacy alias) with `id` exists.
func has_def(id: StringName) -> bool:
	var resolved_id: StringName = _aliases.get(id, id) as StringName
	return _defs.has(resolved_id)


## Returns all registered definitions.
func get_all_defs() -> Array[NCEBlockDef]:
	var result: Array[NCEBlockDef] = []
	for def: Variant in _defs.values():
		if def is NCEBlockDef:
			result.append(def)
	return result


## Returns all block definitions belonging to `category`.
func get_by_category(category: String) -> Array[NCEBlockDef]:
	var result: Array[NCEBlockDef] = []
	for def: Variant in _defs.values():
		if def is NCEBlockDef and (def as NCEBlockDef).category == category:
			result.append(def)
	return result


## Returns all registered categories in logical display order.
func get_all_categories() -> Array[String]:
	var result: Array[String] = []
	for cat: String in _category_order:
		if not get_by_category(cat).is_empty():
			result.append(cat)
	return result


## Case-insensitive search across block id, title, and category.
func search(query: String) -> Array[NCEBlockDef]:
	var q: String = query.strip_edges().to_lower()
	if q.is_empty():
		return get_all_defs()
	var result: Array[NCEBlockDef] = []
	for def: Variant in _defs.values():
		if def is NCEBlockDef:
			var d: NCEBlockDef = def
			var matched: bool = (
				String(d.id).to_lower().contains(q)
				or d.title.to_lower().contains(q)
				or d.category.to_lower().contains(q)
			)
			if not matched:
				for alias_key: Variant in _aliases.keys():
					if _aliases[alias_key] == d.id and String(alias_key).to_lower().contains(q):
						matched = true
						break
			if matched:
				result.append(d)
	return result


func _s(
	socket_name: String,
	label: String,
	type: NCETypes.SocketType = NCETypes.SocketType.ANY,
	default_value: Variant = null,
	is_inline: bool = true
) -> Dictionary:
	return NCEBlockDef.make_socket(socket_name, label, type, default_value, is_inline)


func _register_all() -> void:
	_register_control_flow()
	_register_declarations()
	_register_literals()
	_register_debug_and_loading()
	_register_annotations()
	_register_types()
	_register_math_and_utility()
	_register_operators()
	_register_lifecycle_hats()
	_register_game_actions()
	_register_custom()


# ------------------------------------------------------------------------------
# Control Flow & Logic
# ------------------------------------------------------------------------------
func _register_control_flow() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	register(NCEBlockDef.create(
		&"if", "If", CAT_CONTROL, K.FLOW, _COL_CONTROL,
		"if {condition}:",
		[_s("condition", "Condition", T.BOOL, true)],
		T.ANY, true, true, true, false
	))
	register(NCEBlockDef.create(
		&"elif", "Else If (elif)", CAT_CONTROL, K.FLOW, _COL_CONTROL,
		"elif {condition}:",
		[_s("condition", "Condition", T.BOOL, true)],
		T.ANY, true, false, false, false
	))
	register(NCEBlockDef.create(
		&"else", "Else", CAT_CONTROL, K.FLOW, _COL_CONTROL,
		"else:",
		[],
		T.ANY, true, false, false, false
	))
	register(NCEBlockDef.create(
		&"match", "Match", CAT_CONTROL, K.FLOW, _COL_CONTROL,
		"match {value}:",
		[_s("value", "Value", T.ANY, null)],
		T.ANY, false, false, false, true
	))
	register(NCEBlockDef.create(
		&"for_in", "For Each (for ... in)", CAT_CONTROL, K.FLOW, _COL_CONTROL,
		"for {item} in {iterable}:",
		[
			_s("item", "Item", T.STRING, "i"),
			_s("iterable", "In", T.ANY, "range(10)"),
		],
		T.ANY, true
	))
	register(NCEBlockDef.create(
		&"while", "While", CAT_CONTROL, K.FLOW, _COL_CONTROL,
		"while {condition}:",
		[_s("condition", "Condition", T.BOOL, false)],
		T.ANY, true
	))
	register(NCEBlockDef.create(
		&"break", "Break", CAT_CONTROL, K.FLOW, _COL_CONTROL,
		"break"
	))
	register(NCEBlockDef.create(
		&"continue", "Continue", CAT_CONTROL, K.FLOW, _COL_CONTROL,
		"continue"
	))
	register(NCEBlockDef.create(
		&"return", "Return", CAT_CONTROL, K.FLOW, _COL_CONTROL,
		"return {value}",
		[_s("value", "Value", T.ANY, null)]
	))
	register(NCEBlockDef.create(
		&"pass", "Pass", CAT_CONTROL, K.FLOW, _COL_CONTROL,
		"pass"
	))
	register(NCEBlockDef.create(
		&"await", "Await", CAT_CONTROL, K.VALUE, _COL_CONTROL,
		"await {expression}",
		[_s("expression", "Expression", T.ANY, "")],
		T.ANY
	))
	register(NCEBlockDef.create(
		&"and", "And", CAT_CONTROL, K.VALUE, _COL_CONTROL,
		"({a} and {b})",
		[
			_s("a", "A", T.BOOL, true),
			_s("b", "B", T.BOOL, true),
		],
		T.BOOL
	))
	register(NCEBlockDef.create(
		&"or", "Or", CAT_CONTROL, K.VALUE, _COL_CONTROL,
		"({a} or {b})",
		[
			_s("a", "A", T.BOOL, false),
			_s("b", "B", T.BOOL, false),
		],
		T.BOOL
	))
	register(NCEBlockDef.create(
		&"not", "Not", CAT_CONTROL, K.VALUE, _COL_CONTROL,
		"(not {value})",
		[_s("value", "Value", T.BOOL, false)],
		T.BOOL
	))
	register(NCEBlockDef.create(
		&"in", "In", CAT_CONTROL, K.VALUE, _COL_CONTROL,
		"({item} in {container})",
		[
			_s("item", "Item", T.ANY, null),
			_s("container", "In", T.ANY, []),
		],
		T.BOOL
	))
	register(NCEBlockDef.create(
		&"is", "Is Type", CAT_CONTROL, K.VALUE, _COL_CONTROL,
		"({value} is {type})",
		[
			_s("value", "Value", T.ANY, "self"),
			_s("type", "Type", T.STRING, "Node"),
		],
		T.BOOL
	))
	register(NCEBlockDef.create(
		&"as", "Cast As", CAT_CONTROL, K.VALUE, _COL_CONTROL,
		"({value} as {type})",
		[
			_s("value", "Value", T.ANY, "self"),
			_s("type", "Type", T.STRING, "Node"),
		],
		T.ANY
	))
	register(NCEBlockDef.create(
		&"ternary", "If Expression (a if cond else b)", CAT_CONTROL, K.VALUE, _COL_CONTROL,
		"({a} if {cond} else {b})",
		[
			_s("a", "Then", T.ANY, 1),
			_s("cond", "If", T.BOOL, true),
			_s("b", "Else", T.ANY, 0),
		],
		T.ANY
	))


# ------------------------------------------------------------------------------
# Declarations & OOP
# ------------------------------------------------------------------------------
func _register_declarations() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	register(NCEBlockDef.create(
		&"extends", "Extends", CAT_DECL, K.DECLARATION, _COL_DECL,
		"extends {type}",
		[_s("type", "Base Class", T.STRING, "Node")]
	))
	register(NCEBlockDef.create(
		&"class_name", "Class Name", CAT_DECL, K.DECLARATION, _COL_DECL,
		"class_name {name}",
		[_s("name", "Name", T.STRING, "MyClass")]
	))
	register(NCEBlockDef.create(
		&"class", "Inner Class", CAT_DECL, K.DECLARATION, _COL_DECL,
		"class {name}:",
		[_s("name", "Name", T.STRING, "SubClass")],
		T.ANY, true
	))
	register(NCEBlockDef.create(
		&"enum", "Enum", CAT_DECL, K.DECLARATION, _COL_DECL,
		"enum {name} { {values} }",
		[
			_s("name", "Name", T.STRING, "State"),
			_s("values", "Values", T.STRING, "IDLE, WALK, JUMP"),
		]
	))
	register(NCEBlockDef.create(
		&"static", "Static", CAT_DECL, K.DECLARATION, _COL_DECL,
		"static {declaration}",
		[_s("declaration", "Declaration", T.ANY, "")]
	))
	register(NCEBlockDef.create(
		&"var", "Variable (var)", CAT_DECL, K.DECLARATION, _COL_DECL,
		"var {name}: {type} = {value}",
		[
			_s("name", "Name", T.STRING, "my_var"),
			_s("type", "Type", T.STRING, "Variant"),
			_s("value", "Value", T.ANY, null),
		]
	))
	register(NCEBlockDef.create(
		&"const", "Constant (const)", CAT_DECL, K.DECLARATION, _COL_DECL,
		"const {name} = {value}",
		[
			_s("name", "Name", T.STRING, "MY_CONST"),
			_s("value", "Value", T.ANY, 0),
		]
	))
	register(NCEBlockDef.create(
		&"signal", "Signal", CAT_DECL, K.DECLARATION, _COL_DECL,
		"signal {name}({params})",
		[
			_s("name", "Name", T.STRING, "my_signal"),
			_s("params", "Params", T.STRING, ""),
		]
	))
	register(NCEBlockDef.create(
		&"func", "Function (func)", CAT_DECL, K.DECLARATION, _COL_DECL,
		"func {name}({params}) -> {return_type}:",
		[
			_s("name", "Name", T.STRING, "my_func"),
			_s("params", "Params", T.STRING, ""),
			_s("return_type", "Return Type", T.STRING, "void"),
		],
		T.ANY, true
	))
	register(NCEBlockDef.create(
		&"self", "Self", CAT_DECL, K.VALUE, _COL_DECL,
		"self",
		[],
		T.NODE
	))
	register(NCEBlockDef.create(
		&"super", "Super Call", CAT_DECL, K.VALUE, _COL_DECL,
		"super({args})",
		[_s("args", "Args", T.STRING, "")],
		T.ANY
	))


# ------------------------------------------------------------------------------
# Literals & Constants
# ------------------------------------------------------------------------------
func _register_literals() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	register(NCEBlockDef.create(&"true", "True", CAT_LIT, K.VALUE, _COL_LIT, "true", [], T.BOOL))
	register(NCEBlockDef.create(&"false", "False", CAT_LIT, K.VALUE, _COL_LIT, "false", [], T.BOOL))
	register(NCEBlockDef.create(&"null", "Null", CAT_LIT, K.VALUE, _COL_LIT, "null", [], T.ANY))
	register(NCEBlockDef.create(&"PI", "PI", CAT_LIT, K.VALUE, _COL_LIT, "PI", [], T.FLOAT))
	register(NCEBlockDef.create(&"TAU", "TAU", CAT_LIT, K.VALUE, _COL_LIT, "TAU", [], T.FLOAT))
	register(NCEBlockDef.create(&"INF", "INF", CAT_LIT, K.VALUE, _COL_LIT, "INF", [], T.FLOAT))
	register(NCEBlockDef.create(&"NAN", "NAN", CAT_LIT, K.VALUE, _COL_LIT, "NAN", [], T.FLOAT))


# ------------------------------------------------------------------------------
# Debug & Loading
# ------------------------------------------------------------------------------
func _register_debug_and_loading() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	register(NCEBlockDef.create(
		&"assert", "Assert", CAT_DEBUG, K.STATEMENT, _COL_DEBUG,
		"assert({condition}, {message})",
		[
			_s("condition", "Condition", T.BOOL, true),
			_s("message", "Message", T.STRING, "Assertion failed"),
		]
	))
	register(NCEBlockDef.create(
		&"breakpoint", "Breakpoint", CAT_DEBUG, K.STATEMENT, _COL_DEBUG,
		"breakpoint"
	))
	register(NCEBlockDef.create(
		&"print", "Print", CAT_DEBUG, K.STATEMENT, _COL_DEBUG,
		"print({value})",
		[_s("value", "Value", T.ANY, "Hello")]
	))
	register(NCEBlockDef.create(
		&"preload", "Preload Resource", CAT_DEBUG, K.VALUE, _COL_DEBUG,
		"preload({path})",
		[_s("path", "Resource Path", T.STRING, "res://")],
		T.ANY
	))
	register(NCEBlockDef.create(
		&"load", "Load Resource", CAT_DEBUG, K.VALUE, _COL_DEBUG,
		"load({path})",
		[_s("path", "Resource Path", T.STRING, "res://")],
		T.ANY
	))


# ------------------------------------------------------------------------------
# Annotations
# ------------------------------------------------------------------------------
func _register_annotations() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	register(NCEBlockDef.create(
		&"@export", "@export", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@export var {name}: {type} = {value}",
		[
			_s("name", "Name", T.STRING, "exported_var"),
			_s("type", "Type", T.STRING, "float"),
			_s("value", "Default", T.ANY, 0.0),
		]
	))
	register(NCEBlockDef.create(
		&"@export_range", "@export_range", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@export_range({min}, {max}, {step}) var {name}: float = {value}",
		[
			_s("min", "Min", T.NUMBER, 0.0),
			_s("max", "Max", T.NUMBER, 100.0),
			_s("step", "Step", T.NUMBER, 1.0),
			_s("name", "Name", T.STRING, "value"),
			_s("value", "Default", T.NUMBER, 0.0),
		]
	))
	register(NCEBlockDef.create(
		&"@export_enum", "@export_enum", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@export_enum({values}) var {name}: int = {value}",
		[
			_s("values", "Options", T.STRING, "\"Option A\", \"Option B\""),
			_s("name", "Name", T.STRING, "choice"),
			_s("value", "Default", T.INT, 0),
		]
	))
	register(NCEBlockDef.create(
		&"@export_file", "@export_file", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@export_file({filter}) var {name}: String = {value}",
		[
			_s("filter", "Filter", T.STRING, "*.tscn"),
			_s("name", "Name", T.STRING, "file_path"),
			_s("value", "Default", T.STRING, ""),
		]
	))
	register(NCEBlockDef.create(
		&"@export_node_path", "@export_node_path", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@export_node_path({types}) var {name}: NodePath",
		[
			_s("types", "Node Types", T.STRING, "\"Node\""),
			_s("name", "Name", T.STRING, "target_path"),
		]
	))
	register(NCEBlockDef.create(
		&"@export_group", "@export_group", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@export_group({name})",
		[_s("name", "Group Name", T.STRING, "Group")]
	))
	register(NCEBlockDef.create(
		&"@export_category", "@export_category", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@export_category({name})",
		[_s("name", "Category Name", T.STRING, "Category")]
	))
	register(NCEBlockDef.create(
		&"@onready", "@onready", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@onready var {name}: {type} = {value}",
		[
			_s("name", "Name", T.STRING, "node_ref"),
			_s("type", "Type", T.STRING, "Node"),
			_s("value", "Expr", T.ANY, "$Node"),
		]
	))
	register(NCEBlockDef.create(
		&"@tool", "@tool", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@tool"
	))
	register(NCEBlockDef.create(
		&"@icon", "@icon", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@icon({path})",
		[_s("path", "Icon Path", T.STRING, "res://icon.svg")]
	))
	register(NCEBlockDef.create(
		&"@warning_ignore", "@warning_ignore", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@warning_ignore({warning})",
		[_s("warning", "Warning", T.STRING, "unused_parameter")]
	))
	register(NCEBlockDef.create(
		&"@rpc", "@rpc", CAT_ANNOT, K.ANNOTATION, _COL_ANNOT,
		"@rpc({mode})",
		[_s("mode", "Mode", T.STRING, "any_peer")]
	))


# ------------------------------------------------------------------------------
# Built-in Types & Constructors
# ------------------------------------------------------------------------------
func _register_types() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	register(NCEBlockDef.create(
		&"int", "Integer (int)", CAT_TYPES, K.VALUE, _COL_TYPES,
		"int({value})",
		[_s("value", "Value", T.ANY, 0)],
		T.INT
	))
	register(NCEBlockDef.create(
		&"float", "Float (float)", CAT_TYPES, K.VALUE, _COL_TYPES,
		"float({value})",
		[_s("value", "Value", T.ANY, 0.0)],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"bool", "Boolean (bool)", CAT_TYPES, K.VALUE, _COL_TYPES,
		"bool({value})",
		[_s("value", "Value", T.ANY, false)],
		T.BOOL
	))
	register(NCEBlockDef.create(
		&"String", "String", CAT_TYPES, K.VALUE, _COL_TYPES,
		"String({value})",
		[_s("value", "Value", T.ANY, "")],
		T.STRING
	))
	register(NCEBlockDef.create(
		&"StringName", "StringName", CAT_TYPES, K.VALUE, _COL_TYPES,
		"StringName({value})",
		[_s("value", "Value", T.STRING, "")],
		T.STRING_NAME
	))
	register(NCEBlockDef.create(
		&"NodePath", "NodePath", CAT_TYPES, K.VALUE, _COL_TYPES,
		"NodePath({value})",
		[_s("value", "Path", T.STRING, "")],
		T.NODE_PATH
	))
	register(NCEBlockDef.create(
		&"Vector2", "Vector2 (x, y)", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Vector2({x}, {y})",
		[
			_s("x", "X", T.FLOAT, 0.0),
			_s("y", "Y", T.FLOAT, 0.0),
		],
		T.VECTOR2
	))
	register(NCEBlockDef.create(
		&"Vector2i", "Vector2i (x, y)", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Vector2i({x}, {y})",
		[
			_s("x", "X", T.INT, 0),
			_s("y", "Y", T.INT, 0),
		],
		T.VECTOR2I
	))
	register(NCEBlockDef.create(
		&"Vector3", "Coordinate (x, y, z)", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Vector3({x}, {y}, {z})",
		[
			_s("x", "X", T.FLOAT, 0.0),
			_s("y", "Y", T.FLOAT, 0.0),
			_s("z", "Z", T.FLOAT, 0.0),
		],
		T.VECTOR3
	))
	register(NCEBlockDef.create(
		&"Vector3i", "Vector3i (x, y, z)", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Vector3i({x}, {y}, {z})",
		[
			_s("x", "X", T.INT, 0),
			_s("y", "Y", T.INT, 0),
			_s("z", "Z", T.INT, 0),
		],
		T.VECTOR3I
	))
	register(NCEBlockDef.create(
		&"Vector4", "Vector4 (x, y, z, w)", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Vector4({x}, {y}, {z}, {w})",
		[
			_s("x", "X", T.FLOAT, 0.0),
			_s("y", "Y", T.FLOAT, 0.0),
			_s("z", "Z", T.FLOAT, 0.0),
			_s("w", "W", T.FLOAT, 0.0),
		],
		T.VECTOR4
	))
	register(NCEBlockDef.create(
		&"Rect2", "Rect2", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Rect2({x}, {y}, {w}, {h})",
		[
			_s("x", "X", T.FLOAT, 0.0),
			_s("y", "Y", T.FLOAT, 0.0),
			_s("w", "W", T.FLOAT, 0.0),
			_s("h", "H", T.FLOAT, 0.0),
		],
		T.RECT2
	))
	register(NCEBlockDef.create(
		&"Transform2D", "Transform2D", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Transform2D({rotation}, {position})",
		[
			_s("rotation", "Rotation", T.FLOAT, 0.0),
			_s("position", "Position", T.VECTOR2, Vector2.ZERO),
		],
		T.TRANSFORM2D
	))
	register(NCEBlockDef.create(
		&"Transform3D", "Transform3D", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Transform3D({basis}, {origin})",
		[
			_s("basis", "Basis", T.BASIS, Basis.IDENTITY),
			_s("origin", "Origin", T.VECTOR3, Vector3.ZERO),
		],
		T.TRANSFORM3D
	))
	register(NCEBlockDef.create(
		&"Basis", "Basis", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Basis({axis}, {angle})",
		[
			_s("axis", "Axis", T.VECTOR3, Vector3.UP),
			_s("angle", "Angle", T.FLOAT, 0.0),
		],
		T.BASIS
	))
	register(NCEBlockDef.create(
		&"Quaternion", "Quaternion", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Quaternion({x}, {y}, {z}, {w})",
		[
			_s("x", "X", T.FLOAT, 0.0),
			_s("y", "Y", T.FLOAT, 0.0),
			_s("z", "Z", T.FLOAT, 0.0),
			_s("w", "W", T.FLOAT, 1.0),
		],
		T.QUATERNION
	))
	register(NCEBlockDef.create(
		&"Color", "Color (r, g, b, a)", CAT_TYPES, K.VALUE, _COL_TYPES,
		"Color({r}, {g}, {b}, {a})",
		[
			_s("r", "R", T.FLOAT, 1.0),
			_s("g", "G", T.FLOAT, 1.0),
			_s("b", "B", T.FLOAT, 1.0),
			_s("a", "A", T.FLOAT, 1.0),
		],
		T.COLOR
	))
	register(NCEBlockDef.create(
		&"Array", "Array", CAT_TYPES, K.VALUE, _COL_TYPES,
		"[{items}]",
		[_s("items", "Items", T.STRING, "")],
		T.ARRAY
	))
	register(NCEBlockDef.create(
		&"Dictionary", "Dictionary", CAT_TYPES, K.VALUE, _COL_TYPES,
		"{{{pairs}}}",
		[_s("pairs", "Entries", T.STRING, "")],
		T.DICTIONARY
	))


# ------------------------------------------------------------------------------
# Math & Utility Helpers
# ------------------------------------------------------------------------------
func _register_math_and_utility() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	register(NCEBlockDef.create(
		&"range", "Range", CAT_MATH, K.VALUE, _COL_MATH,
		"range({start}, {end}, {step})",
		[
			_s("start", "Start", T.INT, 0),
			_s("end", "End", T.INT, 10),
			_s("step", "Step", T.INT, 1),
		],
		T.ARRAY
	))
	register(NCEBlockDef.create(
		&"clamp", "Clamp", CAT_MATH, K.VALUE, _COL_MATH,
		"clamp({value}, {min}, {max})",
		[
			_s("value", "Value", T.NUMBER, 0.0),
			_s("min", "Min", T.NUMBER, 0.0),
			_s("max", "Max", T.NUMBER, 1.0),
		],
		T.NUMBER
	))
	register(NCEBlockDef.create(
		&"lerp", "Lerp", CAT_MATH, K.VALUE, _COL_MATH,
		"lerp({from}, {to}, {weight})",
		[
			_s("from", "From", T.ANY, 0.0),
			_s("to", "To", T.ANY, 1.0),
			_s("weight", "Weight", T.FLOAT, 0.5),
		],
		T.ANY
	))
	register(NCEBlockDef.create(
		&"move_toward", "Move Toward", CAT_MATH, K.VALUE, _COL_MATH,
		"move_toward({from}, {to}, {delta})",
		[
			_s("from", "From", T.FLOAT, 0.0),
			_s("to", "To", T.FLOAT, 1.0),
			_s("delta", "Step", T.FLOAT, 0.1),
		],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"abs", "Abs", CAT_MATH, K.VALUE, _COL_MATH,
		"abs({value})",
		[_s("value", "Value", T.NUMBER, 0.0)],
		T.NUMBER
	))
	register(NCEBlockDef.create(
		&"min", "Min", CAT_MATH, K.VALUE, _COL_MATH,
		"min({a}, {b})",
		[
			_s("a", "A", T.NUMBER, 0.0),
			_s("b", "B", T.NUMBER, 0.0),
		],
		T.NUMBER
	))
	register(NCEBlockDef.create(
		&"max", "Max", CAT_MATH, K.VALUE, _COL_MATH,
		"max({a}, {b})",
		[
			_s("a", "A", T.NUMBER, 0.0),
			_s("b", "B", T.NUMBER, 0.0),
		],
		T.NUMBER
	))
	register(NCEBlockDef.create(
		&"round", "Round", CAT_MATH, K.VALUE, _COL_MATH,
		"round({value})",
		[_s("value", "Value", T.FLOAT, 0.0)],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"floor", "Floor", CAT_MATH, K.VALUE, _COL_MATH,
		"floor({value})",
		[_s("value", "Value", T.FLOAT, 0.0)],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"ceil", "Ceil", CAT_MATH, K.VALUE, _COL_MATH,
		"ceil({value})",
		[_s("value", "Value", T.FLOAT, 0.0)],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"sin", "Sin", CAT_MATH, K.VALUE, _COL_MATH,
		"sin({angle})",
		[_s("angle", "Angle", T.FLOAT, 0.0)],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"cos", "Cos", CAT_MATH, K.VALUE, _COL_MATH,
		"cos({angle})",
		[_s("angle", "Angle", T.FLOAT, 0.0)],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"sqrt", "Sqrt", CAT_MATH, K.VALUE, _COL_MATH,
		"sqrt({value})",
		[_s("value", "Value", T.FLOAT, 1.0)],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"randf", "Random Float (0..1)", CAT_MATH, K.VALUE, _COL_MATH,
		"randf()",
		[],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"randi", "Random Int", CAT_MATH, K.VALUE, _COL_MATH,
		"randi()",
		[],
		T.INT
	))
	register(NCEBlockDef.create(
		&"randf_range", "Random Float Range", CAT_MATH, K.VALUE, _COL_MATH,
		"randf_range({from}, {to})",
		[
			_s("from", "From", T.FLOAT, 0.0),
			_s("to", "To", T.FLOAT, 1.0),
		],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"randi_range", "Random Int Range", CAT_MATH, K.VALUE, _COL_MATH,
		"randi_range({from}, {to})",
		[
			_s("from", "From", T.INT, 0),
			_s("to", "To", T.INT, 10),
		],
		T.INT
	))
	register(NCEBlockDef.create(
		&"snapped", "Snapped", CAT_MATH, K.VALUE, _COL_MATH,
		"snapped({value}, {step})",
		[
			_s("value", "Value", T.NUMBER, 0.0),
			_s("step", "Step", T.NUMBER, 1.0),
		],
		T.NUMBER
	))
	register(NCEBlockDef.create(
		&"wrap", "Wrap", CAT_MATH, K.VALUE, _COL_MATH,
		"wrap({value}, {min}, {max})",
		[
			_s("value", "Value", T.NUMBER, 0.0),
			_s("min", "Min", T.NUMBER, 0.0),
			_s("max", "Max", T.NUMBER, 1.0),
		],
		T.NUMBER
	))
	register(NCEBlockDef.create(
		&"str", "To String (str)", CAT_MATH, K.VALUE, _COL_MATH,
		"str({value})",
		[_s("value", "Value", T.ANY, "")],
		T.STRING
	))
	register(NCEBlockDef.create(
		&"typeof", "Type Of", CAT_MATH, K.VALUE, _COL_MATH,
		"typeof({value})",
		[_s("value", "Value", T.ANY, null)],
		T.INT
	))
	register(NCEBlockDef.create(
		&"is_instance_valid", "Is Instance Valid", CAT_MATH, K.VALUE, _COL_MATH,
		"is_instance_valid({instance})",
		[_s("instance", "Instance", T.ANY, "self")],
		T.BOOL
	))


# ------------------------------------------------------------------------------
# Operators
# ------------------------------------------------------------------------------
func _register_operators() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	var bin_ops: Array[Array] = [
		[&"add", "Add (+)", "({a} + {b})", T.ANY],
		[&"sub", "Subtract (-)", "({a} - {b})", T.ANY],
		[&"mul", "Multiply (*)", "({a} * {b})", T.ANY],
		[&"div", "Divide (/)", "({a} / {b})", T.ANY],
		[&"mod", "Modulo (%)", "({a} % {b})", T.NUMBER],
		[&"pow", "Power (pow)", "pow({a}, {b})", T.FLOAT],
		[&"eq", "Equals (==)", "({a} == {b})", T.BOOL],
		[&"neq", "Not Equals (!=)", "({a} != {b})", T.BOOL],
		[&"lt", "Less Than (<)", "({a} < {b})", T.BOOL],
		[&"lte", "Less or Equal (<=)", "({a} <= {b})", T.BOOL],
		[&"gt", "Greater Than (>)", "({a} > {b})", T.BOOL],
		[&"gte", "Greater or Equal (>=)", "({a} >= {b})", T.BOOL],
	]
	for op: Array in bin_ops:
		register(NCEBlockDef.create(
			op[0] as StringName,
			op[1] as String,
			CAT_OPS,
			K.VALUE,
			_COL_OPS,
			op[2] as String,
			[
				_s("a", "A", T.ANY, 0),
				_s("b", "B", T.ANY, 0),
			],
			op[3] as NCETypes.SocketType
		))

	register(NCEBlockDef.create(
		&"assign", "Set (=)", CAT_OPS, K.STATEMENT, _COL_OPS,
		"{target} = {value}",
		[
			_s("target", "Target", T.ANY, "my_var"),
			_s("value", "Value", T.ANY, 0),
		]
	))
	register(NCEBlockDef.create(
		&"add_assign", "Add To (+=)", CAT_OPS, K.STATEMENT, _COL_OPS,
		"{target} += {value}",
		[
			_s("target", "Target", T.ANY, "my_var"),
			_s("value", "Value", T.ANY, 1),
		]
	))
	register(NCEBlockDef.create(
		&"sub_assign", "Subtract From (-=)", CAT_OPS, K.STATEMENT, _COL_OPS,
		"{target} -= {value}",
		[
			_s("target", "Target", T.ANY, "my_var"),
			_s("value", "Value", T.ANY, 1),
		]
	))


# ------------------------------------------------------------------------------
# Lifecycle Hats
# ------------------------------------------------------------------------------
func _register_lifecycle_hats() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	register(NCEBlockDef.create(
		&"on_ready", "_ready", CAT_HATS, K.HAT, _COL_HATS,
		"func _ready() -> void:", [], T.ANY, true
	))
	register(NCEBlockDef.create(
		&"on_enter_tree", "_enter_tree", CAT_HATS, K.HAT, _COL_HATS,
		"func _enter_tree() -> void:", [], T.ANY, true
	))
	register(NCEBlockDef.create(
		&"on_exit_tree", "_exit_tree", CAT_HATS, K.HAT, _COL_HATS,
		"func _exit_tree() -> void:", [], T.ANY, true
	))
	register(NCEBlockDef.create(
		&"always", "_process (Delta)", CAT_HATS, K.HAT, _COL_HATS,
		"func _process(delta: float) -> void:", [], T.ANY, true
	))
	register(NCEBlockDef.create(
		&"on_physics", "_physics_process (Delta)", CAT_HATS, K.HAT, _COL_HATS,
		"func _physics_process(delta: float) -> void:", [], T.ANY, true
	))
	register(NCEBlockDef.create(
		&"on_input", "_input (InputEvent)", CAT_HATS, K.HAT, _COL_HATS,
		"func _input(event: InputEvent) -> void:", [], T.ANY, true
	))
	register(NCEBlockDef.create(
		&"on_unhandled_input", "_unhandled_input", CAT_HATS, K.HAT, _COL_HATS,
		"func _unhandled_input(event: InputEvent) -> void:", [], T.ANY, true
	))
	register(NCEBlockDef.create(
		&"on_shortcut_input", "_shortcut_input", CAT_HATS, K.HAT, _COL_HATS,
		"func _shortcut_input(event: InputEvent) -> void:", [], T.ANY, true
	))
	register(NCEBlockDef.create(
		&"on_draw", "_draw", CAT_HATS, K.HAT, _COL_HATS,
		"func _draw() -> void:", [], T.ANY, true
	))
	register(NCEBlockDef.create(
		&"on_notification", "_notification", CAT_HATS, K.HAT, _COL_HATS,
		"func _notification(what: int) -> void:", [], T.ANY, true
	))
	register(NCEBlockDef.create(
		&"on_signal", "Signal Callback (_on_signal)", CAT_HATS, K.HAT, _COL_HATS,
		"func _on_{signal}({params}) -> void:",
		[
			_s("signal", "Signal Name", T.STRING, "pressed"),
			_s("params", "Parameters", T.STRING, ""),
		],
		T.ANY, true
	))


# ------------------------------------------------------------------------------
# Game Actions (Composable Godot Node, Transform & Input Operations)
# ------------------------------------------------------------------------------
func _register_game_actions() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	# Transform & physics property actions.
	register(NCEBlockDef.create(
		&"position", "Position", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.position += {offset} * delta",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("offset", "Offset", T.ANY, Vector3.ZERO),
		]
	))
	register_alias(&"moving", &"position")

	register(NCEBlockDef.create(
		&"set_position", "Set Position", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.position = {value}",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("value", "Position", T.ANY, Vector3.ZERO),
		]
	))
	register(NCEBlockDef.create(
		&"global_position", "Global Position", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.global_position += {offset} * delta",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("offset", "Offset", T.ANY, Vector3.ZERO),
		]
	))
	register(NCEBlockDef.create(
		&"set_global_position", "Set Global Position", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.global_position = {value}",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("value", "Global Position", T.ANY, Vector3.ZERO),
		]
	))

	register(NCEBlockDef.create(
		&"rotation", "Rotation", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.rotation += {offset} * delta",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("offset", "Offset", T.ANY, Vector3.ZERO),
		]
	))
	register_alias(&"rotating", &"rotation")

	register(NCEBlockDef.create(
		&"set_rotation", "Set Rotation", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.rotation = {value}",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("value", "Rotation", T.ANY, Vector3.ZERO),
		]
	))
	register(NCEBlockDef.create(
		&"global_rotation", "Global Rotation", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.global_rotation += {offset} * delta",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("offset", "Offset", T.ANY, Vector3.ZERO),
		]
	))

	register(NCEBlockDef.create(
		&"scale", "Scale", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.scale += {offset} * delta",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("offset", "Offset", T.ANY, Vector3.ZERO),
		]
	))
	register_alias(&"scaling", &"scale")

	register(NCEBlockDef.create(
		&"set_scale", "Set Scale", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.scale = {value}",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("value", "Scale", T.ANY, Vector3.ONE),
		]
	))

	register(NCEBlockDef.create(
		&"velocity", "Velocity", CAT_ACTIONS, K.VALUE, _COL_ACTIONS,
		"{target}.velocity",
		[_s("target", "Target Node", T.NODE, "self")],
		T.ANY
	))
	register(NCEBlockDef.create(
		&"set_velocity", "Set Velocity", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.velocity = {value}",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("value", "Velocity", T.ANY, Vector3.ZERO),
		]
	))
	register(NCEBlockDef.create(
		&"delta", "Delta", CAT_ACTIONS, K.VALUE, _COL_LIT,
		"delta",
		[],
		T.FLOAT
	))

	register(NCEBlockDef.create(
		&"look_at", "Look At", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.look_at({point})",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("point", "Target Point", T.ANY, Vector3.ZERO),
		]
	))
	register(NCEBlockDef.create(
		&"move_and_slide", "Move And Slide", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.move_and_slide()",
		[_s("target", "Target Node", T.NODE, "self")]
	))

	# Input actions.
	register(NCEBlockDef.create(
		&"is_action_pressed", "Is Action Pressed", CAT_ACTIONS, K.VALUE, _COL_CONTROL,
		"Input.is_action_pressed({action})",
		[_s("action", "Input Action", T.STRING, "ui_accept")],
		T.BOOL
	))
	register(NCEBlockDef.create(
		&"is_action_just_pressed", "Is Action Just Pressed", CAT_ACTIONS, K.VALUE, _COL_CONTROL,
		"Input.is_action_just_pressed({action})",
		[_s("action", "Input Action", T.STRING, "ui_accept")],
		T.BOOL
	))
	register(NCEBlockDef.create(
		&"input_action", "Input Action", CAT_ACTIONS, K.VALUE, _COL_CONTROL,
		"Input.get_action_strength({action})",
		[_s("action", "Input Action", T.STRING, "ui_right")],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"input_axis", "Input Axis", CAT_ACTIONS, K.VALUE, _COL_CONTROL,
		"Input.get_axis({negative}, {positive})",
		[
			_s("negative", "Negative Action", T.STRING, "ui_left"),
			_s("positive", "Positive Action", T.STRING, "ui_right"),
		],
		T.FLOAT
	))
	register(NCEBlockDef.create(
		&"input_vector", "Input Vector", CAT_ACTIONS, K.VALUE, _COL_CONTROL,
		"Input.get_vector({left}, {right}, {up}, {down})",
		[
			_s("left", "Left", T.STRING, "ui_left"),
			_s("right", "Right", T.STRING, "ui_right"),
			_s("up", "Up", T.STRING, "ui_up"),
			_s("down", "Down", T.STRING, "ui_down"),
		],
		T.VECTOR2
	))

	# Node, SceneTree & Signal actions.
	register(NCEBlockDef.create(
		&"get_node", "Get Node", CAT_ACTIONS, K.VALUE, _COL_ACTIONS,
		"get_node({path})",
		[_s("path", "NodePath", T.NODE_PATH, NodePath(""))],
		T.NODE
	))
	register(NCEBlockDef.create(
		&"get_parent", "Get Parent", CAT_ACTIONS, K.VALUE, _COL_ACTIONS,
		"get_parent()",
		[],
		T.NODE
	))
	register(NCEBlockDef.create(
		&"get_tree", "Get Tree", CAT_ACTIONS, K.VALUE, _COL_ACTIONS,
		"get_tree()",
		[],
		T.ANY
	))
	register(NCEBlockDef.create(
		&"spawn_scene", "Instantiate Scene", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"var _spawned = {scene}.instantiate()\n{parent}.add_child(_spawned)",
		[
			_s("scene", "PackedScene", T.ANY, "preload(\"res://scene.tscn\")"),
			_s("parent", "Parent Node", T.NODE, "self"),
		]
	))
	register_alias(&"instantiate", &"spawn_scene")
	register(NCEBlockDef.create(
		&"queue_free", "Queue Free", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.queue_free()",
		[_s("target", "Target Node", T.NODE, "self")]
	))
	register(NCEBlockDef.create(
		&"change_scene", "Change Scene To File", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"get_tree().change_scene_to_file({path})",
		[_s("path", "Scene Path", T.STRING, "res://main.tscn")]
	))
	register(NCEBlockDef.create(
		&"reload_scene", "Reload Current Scene", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"get_tree().reload_current_scene()"
	))
	register(NCEBlockDef.create(
		&"add_to_group", "Add To Group", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.add_to_group({group})",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("group", "Group Name", T.STRING, "enemies"),
		]
	))
	register(NCEBlockDef.create(
		&"emit_signal", "Emit Signal", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.emit_signal({signal_name})",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("signal_name", "Signal Name", T.STRING, "my_signal"),
		]
	))
	register(NCEBlockDef.create(
		&"connect_signal", "Connect Signal", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.connect({signal_name}, {callable})",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("signal_name", "Signal Name", T.STRING, "pressed"),
			_s("callable", "Callable", T.CALLABLE, "_on_pressed"),
		]
	))
	register(NCEBlockDef.create(
		&"create_timer", "Create Timer", CAT_ACTIONS, K.VALUE, _COL_ACTIONS,
		"get_tree().create_timer({duration})",
		[_s("duration", "Time Sec", T.FLOAT, 1.0)],
		T.ANY
	))
	register(NCEBlockDef.create(
		&"create_tween", "Create Tween", CAT_ACTIONS, K.VALUE, _COL_ACTIONS,
		"create_tween()",
		[],
		T.ANY
	))
	register(NCEBlockDef.create(
		&"play_animation", "Play Animation", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{player}.play({animation})",
		[
			_s("player", "AnimationPlayer", T.NODE, "$AnimationPlayer"),
			_s("animation", "Animation Name", T.STRING, "idle"),
		]
	))
	register(NCEBlockDef.create(
		&"play_sound", "Play Audio", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{player}.play()",
		[_s("player", "AudioStreamPlayer", T.NODE, "$AudioStreamPlayer")]
	))
	register(NCEBlockDef.create(
		&"set_property", "Set Property", CAT_ACTIONS, K.STATEMENT, _COL_ACTIONS,
		"{target}.{property} = {value}",
		[
			_s("target", "Target Node", T.NODE, "self"),
			_s("property", "Property Name", T.STRING, "visible"),
			_s("value", "Value", T.ANY, true),
		]
	))


# ------------------------------------------------------------------------------
# Custom Function Placeholders
# ------------------------------------------------------------------------------
func _register_custom() -> void:
	var K := NCETypes.BlockKind
	var T := NCETypes.SocketType

	# `custom_meta` hook supports e.g. {"func_name": "jump", "dropdown_options": ["jump", "dash"]}.
	register(NCEBlockDef.create(
		&"custom_func_call", "Custom Block", CAT_CUSTOM, K.CUSTOM, _COL_CUSTOM,
		"{name}({args})",
		[
			_s("name", "Block", T.STRING, "custom_func"),
			_s("args", "Args", T.STRING, ""),
		],
		T.ANY
	))
	register_alias(&"custom_block", &"custom_func_call")
	register(NCEBlockDef.create(
		&"custom_func_def", "Define Custom Block", CAT_CUSTOM, K.CUSTOM, _COL_CUSTOM,
		"func {name}({params}) -> {return_type}:",
		[
			_s("name", "Name", T.STRING, "custom_func"),
			_s("params", "Params", T.STRING, ""),
			_s("return_type", "Return Type", T.STRING, "void"),
		],
		T.ANY, true
	))

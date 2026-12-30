@tool
class_name NCEBlockDef
extends Resource
## Data definition (template) for a block stored in NCERegistry.

@export var id: StringName = &""
@export var title: String = ""
@export var category: String = ""
@export var kind: NCETypes.BlockKind = NCETypes.BlockKind.STATEMENT
@export var color: Color = Color(0.29, 0.45, 0.75)
@export var return_type: NCETypes.SocketType = NCETypes.SocketType.ANY
## Each entry: { "name": String, "label": String, "type": NCETypes.SocketType, "default_value": Variant, "is_inline": bool }
@export var sockets: Array[Dictionary] = []
@export var has_body: bool = false
@export var has_else: bool = false
@export var has_elif: bool = false
@export var is_repeatable_branches: bool = false
@export var gd_template: String = ""


## Convenience factory for creating a strongly typed socket descriptor dictionary.
static func make_socket(
	socket_name: String,
	label: String,
	type: NCETypes.SocketType = NCETypes.SocketType.ANY,
	default_value: Variant = null,
	is_inline: bool = true
) -> Dictionary:
	return {
		"name": socket_name,
		"label": label,
		"type": type,
		"default_value": default_value,
		"is_inline": is_inline,
	}


## Convenience factory for building a complete NCEBlockDef in the registry.
static func create(
	p_id: StringName,
	p_title: String,
	p_category: String,
	p_kind: NCETypes.BlockKind,
	p_color: Color,
	p_gd_template: String,
	p_sockets: Array[Dictionary] = [],
	p_return_type: NCETypes.SocketType = NCETypes.SocketType.ANY,
	p_has_body: bool = false,
	p_has_else: bool = false,
	p_has_elif: bool = false,
	p_is_repeatable_branches: bool = false
) -> NCEBlockDef:
	var def := NCEBlockDef.new()
	def.id = p_id
	def.title = p_title
	def.category = p_category
	def.kind = p_kind
	def.color = p_color
	def.return_type = p_return_type
	def.sockets = p_sockets
	def.has_body = p_has_body
	def.has_else = p_has_else
	def.has_elif = p_has_elif
	def.is_repeatable_branches = p_is_repeatable_branches
	def.gd_template = p_gd_template
	return def


## Returns the socket dictionary matching `socket_name`, or an empty Dictionary if not found.
func get_socket(socket_name: String) -> Dictionary:
	for s: Dictionary in sockets:
		if str(s.get("name", "")) == socket_name:
			return s
	return {}


## Returns true if this definition declares a socket with `socket_name`.
func has_socket(socket_name: String) -> bool:
	for s: Dictionary in sockets:
		if str(s.get("name", "")) == socket_name:
			return true
	return false

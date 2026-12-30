@tool
class_name NCEBlockInstance
extends Resource
## Runtime and serialized instance of a block inside an NCE script graph.

const _TYPE_KEY := "__type"
static var _uid_counter: int = 0

@export var uid: String = ""
@export var def_id: StringName = &""
@export var position: Vector2 = Vector2.ZERO
## Maps socket_name (String) -> literal Variant OR nested NCEBlockInstance.
@export var inputs: Dictionary = {}
## Child blocks for hats, functions, loops, if-then body, etc.
@export var body: Array[NCEBlockInstance] = []
## Additional branches for elif / match cases: each item is { "condition": Variant|NCEBlockInstance, "body": Array[NCEBlockInstance] }.
@export var branches: Array[Dictionary] = []
## Child blocks for the `else:` clause of an `if` block.
@export var else_body: Array[NCEBlockInstance] = []
## Optional linked next sibling block when chaining blocks as a linked list.
@export var next: NCEBlockInstance = null
## Extra metadata (e.g., custom function name, parameter list, dropdown selections).
@export var custom_meta: Dictionary = {}


func _init(p_def_id: StringName = &"", p_uid: String = "") -> void:
	def_id = p_def_id
	if p_uid.is_empty():
		uid = generate_uid()
	else:
		uid = p_uid


## Generates a lightweight unique ID for newly instantiated blocks.
static func generate_uid() -> String:
	_uid_counter += 1
	var ticks: int = Time.get_ticks_usec()
	return "nce_%x_%d" % [ticks, _uid_counter]


## Convenience factory for creating a block instance with optional inputs and body.
static func create(
	p_def_id: StringName,
	p_inputs: Dictionary = {},
	p_body: Array[NCEBlockInstance] = [],
	p_else_body: Array[NCEBlockInstance] = [],
	p_branches: Array[Dictionary] = [],
	p_custom_meta: Dictionary = {},
	p_position: Vector2 = Vector2.ZERO
) -> NCEBlockInstance:
	var inst := NCEBlockInstance.new(p_def_id)
	inst.inputs = p_inputs.duplicate(true)
	inst.body = p_body.duplicate()
	inst.else_body = p_else_body.duplicate()
	inst.branches = p_branches.duplicate(true)
	inst.custom_meta = p_custom_meta.duplicate(true)
	inst.position = p_position
	return inst


## Serializes this block instance and all nested blocks/values into a JSON-safe Dictionary.
func to_dict() -> Dictionary:
	var serialized_inputs: Dictionary = {}
	for key: Variant in inputs.keys():
		serialized_inputs[str(key)] = _serialize_value(inputs[key])

	var serialized_body: Array[Dictionary] = []
	for child: NCEBlockInstance in body:
		if child != null:
			serialized_body.append(child.to_dict())

	var serialized_branches: Array[Dictionary] = []
	for branch: Dictionary in branches:
		var branch_body: Array[Dictionary] = []
		var raw_body: Variant = branch.get("body", [])
		if raw_body is Array:
			for child_variant: Variant in raw_body:
				if child_variant is NCEBlockInstance:
					branch_body.append((child_variant as NCEBlockInstance).to_dict())
		serialized_branches.append({
			"condition": _serialize_value(branch.get("condition", null)),
			"body": branch_body,
		})

	var serialized_else: Array[Dictionary] = []
	for child: NCEBlockInstance in else_body:
		if child != null:
			serialized_else.append(child.to_dict())

	var serialized_meta: Dictionary = {}
	for key: Variant in custom_meta.keys():
		serialized_meta[str(key)] = _serialize_value(custom_meta[key])

	var result: Dictionary = {
		"uid": uid,
		"def_id": String(def_id),
		"position": {"x": position.x, "y": position.y},
		"inputs": serialized_inputs,
		"body": serialized_body,
		"branches": serialized_branches,
		"else_body": serialized_else,
		"next": next.to_dict() if next != null else null,
		"custom_meta": serialized_meta,
	}
	return result


## Reconstructs an NCEBlockInstance (and its nested subtree) from a Dictionary produced by to_dict().
static func from_dict(data: Dictionary) -> NCEBlockInstance:
	var def_id_str: String = str(data.get("def_id", ""))
	var raw_uid: String = str(data.get("uid", ""))
	var inst := NCEBlockInstance.new(StringName(def_id_str), raw_uid)

	var pos_val: Variant = data.get("position", null)
	if pos_val is Dictionary:
		var pos_dict: Dictionary = pos_val
		inst.position = Vector2(float(pos_dict.get("x", 0.0)), float(pos_dict.get("y", 0.0)))
	elif pos_val is Vector2:
		inst.position = pos_val

	var inputs_val: Variant = data.get("inputs", {})
	if inputs_val is Dictionary:
		var inputs_dict: Dictionary = inputs_val
		for key: Variant in inputs_dict.keys():
			inst.inputs[str(key)] = _deserialize_value(inputs_dict[key])

	var body_val: Variant = data.get("body", [])
	if body_val is Array:
		for item: Variant in body_val:
			if item is Dictionary:
				inst.body.append(NCEBlockInstance.from_dict(item))
			elif item is NCEBlockInstance:
				inst.body.append(item)

	var branches_val: Variant = data.get("branches", [])
	if branches_val is Array:
		for branch_item: Variant in branches_val:
			if branch_item is Dictionary:
				var branch_dict: Dictionary = branch_item
				var decoded_body: Array[NCEBlockInstance] = []
				var raw_branch_body: Variant = branch_dict.get("body", [])
				if raw_branch_body is Array:
					for b_item: Variant in raw_branch_body:
						if b_item is Dictionary:
							decoded_body.append(NCEBlockInstance.from_dict(b_item))
						elif b_item is NCEBlockInstance:
							decoded_body.append(b_item)
				inst.branches.append({
					"condition": _deserialize_value(branch_dict.get("condition", null)),
					"body": decoded_body,
				})

	var else_val: Variant = data.get("else_body", [])
	if else_val is Array:
		for item: Variant in else_val:
			if item is Dictionary:
				inst.else_body.append(NCEBlockInstance.from_dict(item))
			elif item is NCEBlockInstance:
				inst.else_body.append(item)

	var next_val: Variant = data.get("next", null)
	if next_val is Dictionary:
		inst.next = NCEBlockInstance.from_dict(next_val)
	elif next_val is NCEBlockInstance:
		inst.next = next_val

	var meta_val: Variant = data.get("custom_meta", {})
	if meta_val is Dictionary:
		var meta_dict: Dictionary = meta_val
		for key: Variant in meta_dict.keys():
			inst.custom_meta[str(key)] = _deserialize_value(meta_dict[key])

	return inst


## Encodes any Godot value (including nested NCEBlockInstance and math structs) into JSON-safe data.
static func _serialize_value(value: Variant) -> Variant:
	if value == null:
		return null
	if value is NCEBlockInstance:
		var block_dict: Dictionary = (value as NCEBlockInstance).to_dict()
		return {
			_TYPE_KEY: "block",
			"data": block_dict,
		}
	match typeof(value):
		TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return value
		TYPE_STRING_NAME:
			return {_TYPE_KEY: "StringName", "value": String(value)}
		TYPE_NODE_PATH:
			return {_TYPE_KEY: "NodePath", "value": String(value)}
		TYPE_VECTOR2:
			var v: Vector2 = value
			return {_TYPE_KEY: "Vector2", "x": v.x, "y": v.y}
		TYPE_VECTOR2I:
			var v: Vector2i = value
			return {_TYPE_KEY: "Vector2i", "x": v.x, "y": v.y}
		TYPE_VECTOR3:
			var v: Vector3 = value
			return {_TYPE_KEY: "Vector3", "x": v.x, "y": v.y, "z": v.z}
		TYPE_VECTOR3I:
			var v: Vector3i = value
			return {_TYPE_KEY: "Vector3i", "x": v.x, "y": v.y, "z": v.z}
		TYPE_VECTOR4:
			var v: Vector4 = value
			return {_TYPE_KEY: "Vector4", "x": v.x, "y": v.y, "z": v.z, "w": v.w}
		TYPE_COLOR:
			var c: Color = value
			return {_TYPE_KEY: "Color", "r": c.r, "g": c.g, "b": c.b, "a": c.a}
		TYPE_RECT2:
			var r: Rect2 = value
			return {
				_TYPE_KEY: "Rect2",
				"x": r.position.x,
				"y": r.position.y,
				"w": r.size.x,
				"h": r.size.y,
			}
		TYPE_TRANSFORM2D:
			var t: Transform2D = value
			return {
				_TYPE_KEY: "Transform2D",
				"x": _serialize_value(t.x),
				"y": _serialize_value(t.y),
				"origin": _serialize_value(t.origin),
			}
		TYPE_TRANSFORM3D:
			var t: Transform3D = value
			return {
				_TYPE_KEY: "Transform3D",
				"basis": _serialize_value(t.basis),
				"origin": _serialize_value(t.origin),
			}
		TYPE_BASIS:
			var b: Basis = value
			return {
				_TYPE_KEY: "Basis",
				"x": _serialize_value(b.x),
				"y": _serialize_value(b.y),
				"z": _serialize_value(b.z),
			}
		TYPE_QUATERNION:
			var q: Quaternion = value
			return {_TYPE_KEY: "Quaternion", "x": q.x, "y": q.y, "z": q.z, "w": q.w}
		TYPE_ARRAY:
			var out_arr: Array = []
			for item: Variant in value:
				out_arr.append(_serialize_value(item))
			return out_arr
		TYPE_DICTIONARY:
			var out_dict: Dictionary = {}
			var src_dict: Dictionary = value
			for k: Variant in src_dict.keys():
				out_dict[str(k)] = _serialize_value(src_dict[k])
			return out_dict
		TYPE_CALLABLE:
			var c: Callable = value
			return {_TYPE_KEY: "Callable", "method": String(c.get_method())}
		_:
			return str(value)


## Decodes a JSON-safe value previously produced by _serialize_value().
static func _deserialize_value(value: Variant) -> Variant:
	if value == null:
		return null
	if value is Array:
		var out_arr: Array = []
		for item: Variant in value:
			out_arr.append(_deserialize_value(item))
		return out_arr
	if value is Dictionary:
		var d: Dictionary = value
		if d.has(_TYPE_KEY):
			var tag: String = str(d[_TYPE_KEY])
			match tag:
				"block":
					var inner: Variant = d.get("data", null)
					if inner is Dictionary:
						return NCEBlockInstance.from_dict(inner)
					return null
				"StringName":
					return StringName(str(d.get("value", "")))
				"NodePath":
					return NodePath(str(d.get("value", "")))
				"Vector2":
					return Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
				"Vector2i":
					return Vector2i(int(round(float(d.get("x", 0)))), int(round(float(d.get("y", 0)))))
				"Vector3":
					return Vector3(
						float(d.get("x", 0.0)),
						float(d.get("y", 0.0)),
						float(d.get("z", 0.0))
					)
				"Vector3i":
					return Vector3i(
						int(round(float(d.get("x", 0)))),
						int(round(float(d.get("y", 0)))),
						int(round(float(d.get("z", 0))))
					)
				"Vector4":
					return Vector4(
						float(d.get("x", 0.0)),
						float(d.get("y", 0.0)),
						float(d.get("z", 0.0)),
						float(d.get("w", 0.0))
					)
				"Color":
					return Color(
						float(d.get("r", 1.0)),
						float(d.get("g", 1.0)),
						float(d.get("b", 1.0)),
						float(d.get("a", 1.0))
					)
				"Rect2":
					return Rect2(
						float(d.get("x", 0.0)),
						float(d.get("y", 0.0)),
						float(d.get("w", 0.0)),
						float(d.get("h", 0.0))
					)
				"Transform2D":
					var x_v: Vector2 = _deserialize_value(d.get("x", Vector2.RIGHT)) as Vector2
					var y_v: Vector2 = _deserialize_value(d.get("y", Vector2.DOWN)) as Vector2
					var o_v: Vector2 = _deserialize_value(d.get("origin", Vector2.ZERO)) as Vector2
					return Transform2D(x_v, y_v, o_v)
				"Transform3D":
					var basis_v: Basis = _deserialize_value(d.get("basis", Basis.IDENTITY)) as Basis
					var origin_v: Vector3 = _deserialize_value(d.get("origin", Vector3.ZERO)) as Vector3
					return Transform3D(basis_v, origin_v)
				"Basis":
					var bx: Vector3 = _deserialize_value(d.get("x", Vector3.RIGHT)) as Vector3
					var by: Vector3 = _deserialize_value(d.get("y", Vector3.UP)) as Vector3
					var bz: Vector3 = _deserialize_value(d.get("z", Vector3.BACK)) as Vector3
					return Basis(bx, by, bz)
				"Quaternion":
					return Quaternion(
						float(d.get("x", 0.0)),
						float(d.get("y", 0.0)),
						float(d.get("z", 0.0)),
						float(d.get("w", 1.0))
					)
				"Callable":
					return str(d.get("method", ""))
		# Regular dictionary without type tag.
		var out_dict: Dictionary = {}
		for k: Variant in d.keys():
			out_dict[str(k)] = _deserialize_value(d[k])
		return out_dict
	return value

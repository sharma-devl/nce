@tool
class_name NCETypes
extends RefCounted
## Core enums, socket type compatibility rules, and type conversion helpers for NCE.

enum BlockKind {
	HAT,
	FLOW,
	STATEMENT,
	VALUE,
	DECLARATION,
	ANNOTATION,
	CUSTOM,
}

enum SocketType {
	ANY,
	INT,
	FLOAT,
	NUMBER,
	BOOL,
	STRING,
	STRING_NAME,
	NODE_PATH,
	VECTOR2,
	VECTOR2I,
	VECTOR3,
	VECTOR3I,
	VECTOR4,
	COLOR,
	RECT2,
	TRANSFORM2D,
	TRANSFORM3D,
	BASIS,
	QUATERNION,
	ARRAY,
	DICTIONARY,
	NODE,
	CALLABLE,
}


## Returns true if a value/block of type `actual` can be connected to a socket expecting `expected`.
static func is_compatible(expected: SocketType, actual: SocketType) -> bool:
	if expected == SocketType.ANY or actual == SocketType.ANY:
		return true
	if expected == actual:
		return true
	if expected == SocketType.NUMBER:
		return actual == SocketType.INT or actual == SocketType.FLOAT
	if expected == SocketType.FLOAT and actual == SocketType.INT:
		return true
	if expected == SocketType.STRING and actual == SocketType.STRING_NAME:
		return true
	if expected == SocketType.STRING_NAME and actual == SocketType.STRING:
		return true
	if expected == SocketType.NODE_PATH and actual == SocketType.STRING:
		return true
	return false


## Alias kept for readability when checking socket connections.
static func is_type_compatible(expected: SocketType, actual: SocketType) -> bool:
	return is_compatible(expected, actual)


## Returns the human-readable name for a BlockKind enum value.
static func block_kind_name(kind: BlockKind) -> String:
	match kind:
		BlockKind.HAT:
			return "HAT"
		BlockKind.FLOW:
			return "FLOW"
		BlockKind.STATEMENT:
			return "STATEMENT"
		BlockKind.VALUE:
			return "VALUE"
		BlockKind.DECLARATION:
			return "DECLARATION"
		BlockKind.ANNOTATION:
			return "ANNOTATION"
		BlockKind.CUSTOM:
			return "CUSTOM"
		_:
			return "UNKNOWN"


## Returns the human-readable name for a SocketType enum value.
static func socket_type_name(type: SocketType) -> String:
	match type:
		SocketType.ANY:
			return "ANY"
		SocketType.INT:
			return "INT"
		SocketType.FLOAT:
			return "FLOAT"
		SocketType.NUMBER:
			return "NUMBER"
		SocketType.BOOL:
			return "BOOL"
		SocketType.STRING:
			return "STRING"
		SocketType.STRING_NAME:
			return "STRING_NAME"
		SocketType.NODE_PATH:
			return "NODE_PATH"
		SocketType.VECTOR2:
			return "VECTOR2"
		SocketType.VECTOR2I:
			return "VECTOR2I"
		SocketType.VECTOR3:
			return "VECTOR3"
		SocketType.VECTOR3I:
			return "VECTOR3I"
		SocketType.VECTOR4:
			return "VECTOR4"
		SocketType.COLOR:
			return "COLOR"
		SocketType.RECT2:
			return "RECT2"
		SocketType.TRANSFORM2D:
			return "TRANSFORM2D"
		SocketType.TRANSFORM3D:
			return "TRANSFORM3D"
		SocketType.BASIS:
			return "BASIS"
		SocketType.QUATERNION:
			return "QUATERNION"
		SocketType.ARRAY:
			return "ARRAY"
		SocketType.DICTIONARY:
			return "DICTIONARY"
		SocketType.NODE:
			return "NODE"
		SocketType.CALLABLE:
			return "CALLABLE"
		_:
			return "ANY"


## Returns the corresponding GDScript 2.0 type annotation string for a SocketType.
static func socket_type_to_gd_type(type: SocketType) -> String:
	match type:
		SocketType.ANY:
			return "Variant"
		SocketType.INT:
			return "int"
		SocketType.FLOAT, SocketType.NUMBER:
			return "float"
		SocketType.BOOL:
			return "bool"
		SocketType.STRING:
			return "String"
		SocketType.STRING_NAME:
			return "StringName"
		SocketType.NODE_PATH:
			return "NodePath"
		SocketType.VECTOR2:
			return "Vector2"
		SocketType.VECTOR2I:
			return "Vector2i"
		SocketType.VECTOR3:
			return "Vector3"
		SocketType.VECTOR3I:
			return "Vector3i"
		SocketType.VECTOR4:
			return "Vector4"
		SocketType.COLOR:
			return "Color"
		SocketType.RECT2:
			return "Rect2"
		SocketType.TRANSFORM2D:
			return "Transform2D"
		SocketType.TRANSFORM3D:
			return "Transform3D"
		SocketType.BASIS:
			return "Basis"
		SocketType.QUATERNION:
			return "Quaternion"
		SocketType.ARRAY:
			return "Array"
		SocketType.DICTIONARY:
			return "Dictionary"
		SocketType.NODE:
			return "Node"
		SocketType.CALLABLE:
			return "Callable"
		_:
			return "Variant"


## Returns a sensible default value for a SocketType.
static func default_value_for_type(type: SocketType) -> Variant:
	match type:
		SocketType.INT:
			return 0
		SocketType.FLOAT, SocketType.NUMBER:
			return 0.0
		SocketType.BOOL:
			return false
		SocketType.STRING:
			return ""
		SocketType.STRING_NAME:
			return &""
		SocketType.NODE_PATH:
			return NodePath("")
		SocketType.VECTOR2:
			return Vector2.ZERO
		SocketType.VECTOR2I:
			return Vector2i.ZERO
		SocketType.VECTOR3:
			return Vector3.ZERO
		SocketType.VECTOR3I:
			return Vector3i.ZERO
		SocketType.VECTOR4:
			return Vector4.ZERO
		SocketType.COLOR:
			return Color.WHITE
		SocketType.RECT2:
			return Rect2()
		SocketType.TRANSFORM2D:
			return Transform2D.IDENTITY
		SocketType.TRANSFORM3D:
			return Transform3D.IDENTITY
		SocketType.BASIS:
			return Basis.IDENTITY
		SocketType.QUATERNION:
			return Quaternion.IDENTITY
		SocketType.ARRAY:
			return []
		SocketType.DICTIONARY:
			return {}
		SocketType.NODE:
			return "self"
		SocketType.CALLABLE:
			return ""
		_:
			return null


## Infers the closest SocketType for a runtime Variant value.
static func infer_socket_type(value: Variant) -> SocketType:
	match typeof(value):
		TYPE_INT:
			return SocketType.INT
		TYPE_FLOAT:
			return SocketType.FLOAT
		TYPE_BOOL:
			return SocketType.BOOL
		TYPE_STRING:
			return SocketType.STRING
		TYPE_STRING_NAME:
			return SocketType.STRING_NAME
		TYPE_NODE_PATH:
			return SocketType.NODE_PATH
		TYPE_VECTOR2:
			return SocketType.VECTOR2
		TYPE_VECTOR2I:
			return SocketType.VECTOR2I
		TYPE_VECTOR3:
			return SocketType.VECTOR3
		TYPE_VECTOR3I:
			return SocketType.VECTOR3I
		TYPE_VECTOR4:
			return SocketType.VECTOR4
		TYPE_COLOR:
			return SocketType.COLOR
		TYPE_RECT2:
			return SocketType.RECT2
		TYPE_TRANSFORM2D:
			return SocketType.TRANSFORM2D
		TYPE_TRANSFORM3D:
			return SocketType.TRANSFORM3D
		TYPE_BASIS:
			return SocketType.BASIS
		TYPE_QUATERNION:
			return SocketType.QUATERNION
		TYPE_ARRAY:
			return SocketType.ARRAY
		TYPE_DICTIONARY:
			return SocketType.DICTIONARY
		TYPE_OBJECT:
			if value is Node:
				return SocketType.NODE
			return SocketType.ANY
		TYPE_CALLABLE:
			return SocketType.CALLABLE
		_:
			return SocketType.ANY

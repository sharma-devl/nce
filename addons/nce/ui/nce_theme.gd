@tool
class_name NCETheme
extends RefCounted
## Programmatic matte-black & translucent glass UI styling for the NCE editor workspace.

const BG_WORKSPACE := Color(0.043, 0.051, 0.071, 1.0)       # #0B0D12 deep obsidian canvas
const BG_PANEL := Color(0.063, 0.075, 0.102, 0.94)          # #10131A translucent glass
const BG_PANEL_SOLID := Color(0.063, 0.075, 0.102, 1.0)     # #10131A
const BG_BLOCK := Color(0.090, 0.106, 0.141, 0.96)          # #171B24
const BG_BLOCK_VALUE := Color(0.106, 0.129, 0.176, 0.97)    # #1B212D
const BG_BODY_INSET := Color(0.039, 0.047, 0.063, 0.80)     # #0A0C10
const BG_INPUT := Color(0.035, 0.043, 0.059, 0.96)          # #090B0F
const BG_BUTTON := Color(0.114, 0.133, 0.176, 0.94)         # #1D222D
const BG_BUTTON_HOVER := Color(0.157, 0.188, 0.247, 0.98)   # #28303F

const GRID_MINOR := Color(0.118, 0.141, 0.192, 0.55)
const GRID_MAJOR := Color(0.180, 0.220, 0.302, 0.80)

const BORDER_SUBTLE := Color(0.165, 0.188, 0.239, 1.0)      # #2A303D
const BORDER_HOVER := Color(0.290, 0.337, 0.427, 1.0)       # #4A566D
const ACCENT_CYAN := Color(0.220, 0.741, 0.973, 1.0)        # #38BDF8
const ACCENT_CYAN_SOFT := Color(0.220, 0.741, 0.973, 0.18)
const DANGER := Color(0.973, 0.443, 0.443, 1.0)             # #F87171
const DANGER_SOFT := Color(0.973, 0.443, 0.443, 0.18)

const TEXT_PRIMARY := Color(0.914, 0.933, 0.965, 1.0)       # #E9EEF6
const TEXT_MUTED := Color(0.569, 0.616, 0.698, 1.0)         # #919DB2
const TEXT_DIM := Color(0.388, 0.427, 0.506, 1.0)           # #636D81

const SOCKET_LINE_EDIT_MIN_WIDTH := 128.0
const SOCKET_VECTOR_MIN_WIDTH := 144.0
const SOCKET_SPIN_INT_MIN_WIDTH := 80.0
const SOCKET_SPIN_FLOAT_MIN_WIDTH := 90.0


## Returns the matte-black workspace background StyleBoxFlat.
static func make_workspace_bg_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = BG_WORKSPACE
	return s


## Returns a translucent glass panel StyleBoxFlat used for sidebars and floating containers.
static func make_glass_panel_style(corner_radius: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = BG_PANEL
	s.border_color = BORDER_SUBTLE
	s.set_border_width_all(1)
	s.set_corner_radius_all(corner_radius)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


## Returns the top toolbar StyleBoxFlat.
static func make_toolbar_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = BG_PANEL
	s.border_color = BORDER_SUBTLE
	s.border_width_bottom = 1
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


## Returns a clean rounded button StyleBoxFlat.
static func make_button_style(hovered: bool = false, active: bool = false, accent: Color = ACCENT_CYAN) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	if active:
		s.bg_color = Color(accent.r, accent.g, accent.b, 0.22)
		s.border_color = Color(accent.r, accent.g, accent.b, 0.85)
	elif hovered:
		s.bg_color = BG_BUTTON_HOVER
		s.border_color = BORDER_HOVER
	else:
		s.bg_color = BG_BUTTON
		s.border_color = BORDER_SUBTLE
	s.set_border_width_all(1)
	s.set_corner_radius_all(6)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 5
	s.content_margin_bottom = 5
	return s


## Returns a dark inset input StyleBoxFlat for LineEdit / SpinBox / CodeEdit.
static func make_input_style(focused: bool = false) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = BG_INPUT
	s.border_color = ACCENT_CYAN if focused else BORDER_SUBTLE
	s.set_border_width_all(1)
	s.set_corner_radius_all(5)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	return s


## Returns a visually distinct block container StyleBoxFlat based on BlockKind,
## selection glow, and hover state.
static func make_block_style(
	accent_color: Color,
	selected: bool = false,
	is_value: bool = false,
	kind: int = -1,
	hovered: bool = false
) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	var is_hat: bool = (kind == NCETypes.BlockKind.HAT)
	var is_cblock: bool = (
		kind == NCETypes.BlockKind.FLOW
		or kind == NCETypes.BlockKind.HAT
		or kind == NCETypes.BlockKind.CUSTOM
	)

	if is_value:
		# Pill-shaped value/reporter capsule softly tinted by its accent/type color.
		s.bg_color = Color(
			lerpf(BG_BLOCK_VALUE.r, accent_color.r, 0.10),
			lerpf(BG_BLOCK_VALUE.g, accent_color.g, 0.10),
			lerpf(BG_BLOCK_VALUE.b, accent_color.b, 0.10),
			0.97
		)
		s.set_corner_radius_all(14)
		s.set_border_width_all(1)
		s.border_width_left = 3
		s.content_margin_left = 10
		s.content_margin_right = 10
		s.content_margin_top = 4
		s.content_margin_bottom = 4
	elif is_hat:
		# Curved-top event hat block with unmistakable colored left rail and top rim.
		s.bg_color = BG_BLOCK
		s.corner_radius_top_left = 18
		s.corner_radius_top_right = 18
		s.corner_radius_bottom_left = 10
		s.corner_radius_bottom_right = 10
		s.border_width_left = 6
		s.border_width_top = 2
		s.border_width_right = 1
		s.border_width_bottom = 1
		s.content_margin_left = 11
		s.content_margin_right = 11
		s.content_margin_top = 8
		s.content_margin_bottom = 8
	else:
		# Statement, Declaration, Annotation, and C-blocks.
		s.bg_color = BG_BLOCK
		s.set_corner_radius_all(9)
		s.border_width_left = 5 if is_cblock else 4
		s.border_width_top = 1
		s.border_width_right = 1
		s.border_width_bottom = 1
		s.content_margin_left = 11
		s.content_margin_right = 11
		s.content_margin_top = 7
		s.content_margin_bottom = 7

	if selected:
		s.border_color = ACCENT_CYAN
		s.border_width_top = 2
		s.border_width_right = 2
		s.border_width_bottom = 2
		s.shadow_color = Color(ACCENT_CYAN.r, ACCENT_CYAN.g, ACCENT_CYAN.b, 0.42)
		s.shadow_size = 14
		s.shadow_offset = Vector2(0, 0)
	elif hovered:
		s.border_color = accent_color.lightened(0.22)
		s.shadow_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.24)
		s.shadow_size = 10
		s.shadow_offset = Vector2(0, 3)
	else:
		s.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.78 if is_hat or is_value else 0.65)
		s.shadow_color = Color(0.0, 0.0, 0.0, 0.50)
		s.shadow_size = 9 if is_hat else 7
		s.shadow_offset = Vector2(0, 3)
	return s


## Returns a distinct tinted header strip StyleBoxFlat matching the card's shape.
static func make_block_header_style(accent_color: Color, kind: int = -1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	var is_hat: bool = (kind == NCETypes.BlockKind.HAT)
	s.bg_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.22 if is_hat else 0.14)
	s.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.42 if is_hat else 0.22)
	s.border_width_bottom = 1
	s.corner_radius_top_left = 12 if is_hat else 6
	s.corner_radius_top_right = 12 if is_hat else 6
	s.corner_radius_bottom_left = 6
	s.corner_radius_bottom_right = 6
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 5
	s.content_margin_bottom = 5
	return s


## Returns a crisp event/kind pill badge StyleBoxFlat used on Hat block headers.
static func make_kind_badge_style(accent_color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.28)
	s.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.75)
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 6
	s.content_margin_right = 6
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	return s


## Returns an indented C-block body drop zone StyleBoxFlat with an unmistakable colored left rail.
static func make_body_drop_zone_style(accent_color: Color, highlighted: bool = false) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = ACCENT_CYAN_SOFT if highlighted else BG_BODY_INSET
	s.set_corner_radius_all(7)
	s.border_width_left = 5
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	if highlighted:
		s.border_color = ACCENT_CYAN
		s.shadow_color = Color(ACCENT_CYAN.r, ACCENT_CYAN.g, ACCENT_CYAN.b, 0.25)
		s.shadow_size = 8
	else:
		s.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.58)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


## Returns a generous socket pill StyleBoxFlat color-coded by NCETypes.SocketType.
## highlight_state: 0 = normal, 1 = compatible drop target, 2 = incompatible drop target.
static func make_socket_pill_style(
	socket_type: NCETypes.SocketType,
	highlight_state: int = 0
) -> StyleBoxFlat:
	var c: Color = get_socket_color(socket_type)
	var s := StyleBoxFlat.new()
	s.set_corner_radius_all(11)
	s.set_border_width_all(1)
	if highlight_state == 1:
		s.bg_color = ACCENT_CYAN_SOFT
		s.border_color = ACCENT_CYAN
		s.set_border_width_all(2)
		s.shadow_color = Color(ACCENT_CYAN.r, ACCENT_CYAN.g, ACCENT_CYAN.b, 0.45)
		s.shadow_size = 8
	elif highlight_state == 2:
		s.bg_color = DANGER_SOFT
		s.border_color = DANGER
		s.set_border_width_all(2)
	else:
		s.bg_color = Color(c.r, c.g, c.b, 0.14)
		s.border_color = Color(c.r, c.g, c.b, 0.65)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	return s


## Returns the bright cyan horizontal insertion bar StyleBoxFlat for stacking drops.
static func make_drop_line_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = ACCENT_CYAN
	s.set_corner_radius_all(3)
	s.shadow_color = Color(ACCENT_CYAN.r, ACCENT_CYAN.g, ACCENT_CYAN.b, 0.85)
	s.shadow_size = 9
	return s


## Returns a palette card StyleBoxFlat tinted by the block's category accent color.
static func make_palette_item_style(accent_color: Color, hovered: bool = false) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.18 if hovered else 0.08)
	s.border_color = accent_color if hovered else Color(accent_color.r, accent_color.g, accent_color.b, 0.40)
	s.border_width_left = 3
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.set_corner_radius_all(6)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 5
	s.content_margin_bottom = 5
	return s


## Returns a subtle rounded badge StyleBoxFlat for socket type hints.
static func make_type_badge_style(socket_type: NCETypes.SocketType) -> StyleBoxFlat:
	var c: Color = get_socket_color(socket_type)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(c.r, c.g, c.b, 0.18)
	s.set_corner_radius_all(6)
	s.content_margin_left = 5
	s.content_margin_right = 5
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	return s


## Applies clean matte-black styling to a Button control.
static func style_button(btn: Button, accent: Color = ACCENT_CYAN) -> void:
	btn.add_theme_stylebox_override("normal", make_button_style(false, false, accent))
	btn.add_theme_stylebox_override("hover", make_button_style(true, false, accent))
	btn.add_theme_stylebox_override("pressed", make_button_style(true, true, accent))
	btn.add_theme_stylebox_override("focus", make_button_style(true, false, accent))
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", accent)


## Applies clean dark inset styling to a LineEdit control.
static func style_line_edit(edit: LineEdit) -> void:
	edit.add_theme_stylebox_override("normal", make_input_style(false))
	edit.add_theme_stylebox_override("focus", make_input_style(true))
	edit.add_theme_color_override("font_color", TEXT_PRIMARY)
	edit.add_theme_color_override("font_placeholder_color", TEXT_DIM)
	edit.add_theme_color_override("caret_color", ACCENT_CYAN)


## Applies consistent styling and minimum width to a socket SpinBox control.
static func style_spin_box(spin: SpinBox, min_width: float = SOCKET_SPIN_FLOAT_MIN_WIDTH) -> void:
	spin.custom_minimum_size = Vector2(min_width, 0)
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var le: LineEdit = spin.get_line_edit()
	if le != null:
		style_line_edit(le)
		le.custom_minimum_size = Vector2(min_width - 18.0, 0)
		le.add_theme_font_size_override("font_size", 11)


## Returns a distinct, cohesive accent color for each NCETypes.SocketType.
static func get_socket_color(socket_type: NCETypes.SocketType) -> Color:
	match socket_type:
		NCETypes.SocketType.BOOL:
			return Color(0.957, 0.447, 0.714)       # Soft magenta
		NCETypes.SocketType.INT:
			return Color(0.376, 0.647, 0.980)       # Sky blue
		NCETypes.SocketType.FLOAT, NCETypes.SocketType.NUMBER:
			return Color(0.220, 0.741, 0.973)       # Cyan
		NCETypes.SocketType.STRING, NCETypes.SocketType.STRING_NAME:
			return Color(0.984, 0.749, 0.141)       # Warm amber
		NCETypes.SocketType.NODE_PATH:
			return Color(0.984, 0.573, 0.235)       # Orange
		NCETypes.SocketType.VECTOR2, NCETypes.SocketType.VECTOR2I:
			return Color(0.290, 0.871, 0.502)       # Emerald
		NCETypes.SocketType.VECTOR3, NCETypes.SocketType.VECTOR3I, NCETypes.SocketType.VECTOR4:
			return Color(0.176, 0.831, 0.749)       # Teal
		NCETypes.SocketType.COLOR:
			return Color(0.957, 0.561, 0.694)       # Rose
		NCETypes.SocketType.RECT2, NCETypes.SocketType.TRANSFORM2D, \
		NCETypes.SocketType.TRANSFORM3D, NCETypes.SocketType.BASIS, \
		NCETypes.SocketType.QUATERNION:
			return Color(0.655, 0.545, 0.980)       # Violet
		NCETypes.SocketType.ARRAY, NCETypes.SocketType.DICTIONARY:
			return Color(0.976, 0.659, 0.831)       # Pink
		NCETypes.SocketType.NODE:
			return Color(0.506, 0.549, 0.973)       # Indigo
		NCETypes.SocketType.CALLABLE:
			return Color(0.980, 0.451, 0.451)       # Coral
		_:
			return Color(0.580, 0.639, 0.722)       # Cool slate (ANY)


## Returns a compact type tag displayed inside socket pills for instant readability.
static func get_socket_short_tag(socket_type: NCETypes.SocketType) -> String:
	match socket_type:
		NCETypes.SocketType.BOOL:
			return "bool"
		NCETypes.SocketType.INT:
			return "int"
		NCETypes.SocketType.FLOAT:
			return "float"
		NCETypes.SocketType.NUMBER:
			return "num"
		NCETypes.SocketType.STRING:
			return "str"
		NCETypes.SocketType.STRING_NAME:
			return "&str"
		NCETypes.SocketType.NODE_PATH:
			return "path"
		NCETypes.SocketType.VECTOR2:
			return "v2"
		NCETypes.SocketType.VECTOR2I:
			return "v2i"
		NCETypes.SocketType.VECTOR3:
			return "v3"
		NCETypes.SocketType.VECTOR3I:
			return "v3i"
		NCETypes.SocketType.VECTOR4:
			return "v4"
		NCETypes.SocketType.COLOR:
			return "col"
		NCETypes.SocketType.RECT2:
			return "rect"
		NCETypes.SocketType.TRANSFORM2D:
			return "t2d"
		NCETypes.SocketType.TRANSFORM3D:
			return "t3d"
		NCETypes.SocketType.BASIS:
			return "bas"
		NCETypes.SocketType.QUATERNION:
			return "quat"
		NCETypes.SocketType.ARRAY:
			return "arr"
		NCETypes.SocketType.DICTIONARY:
			return "dict"
		NCETypes.SocketType.NODE:
			return "Node"
		NCETypes.SocketType.CALLABLE:
			return "fn"
		_:
			return "any"

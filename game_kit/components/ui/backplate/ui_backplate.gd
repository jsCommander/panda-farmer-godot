@tool
class_name Backplate extends PanelContainer

# --- Constants ---

const STYLE: StyleBoxFlat = preload("res://game_kit/resources/ui_backplate.tres")

# --- Exports ---

## Optional artwork for projects with illustrated panels.
@export var surface: StyleBox:
	set(value):
		surface = value
		_refresh_style()

## Only an outermost floating surface may cast a shadow. Nested backplates stay flat.
@export var drop_shadow: bool = true:
	set(value):
		drop_shadow = value
		_refresh_style()
## Horizontal/vertical content insets. -1 keeps the shared style's default.
@export var content_padding: Vector2 = Vector2(-1, -1):
	set(value):
		content_padding = value
		_refresh_style()


# --- Lifecycle ---

func _enter_tree() -> void:
	# Recompute when an existing card is moved into or out of another surface.
	_refresh_style()


func _ready() -> void:
	if not STYLE.changed.is_connected(_on_style_changed):
		STYLE.changed.connect(_on_style_changed)
	_refresh_style()


# --- Handlers ---

func _on_style_changed() -> void:
	_refresh_style()

# --- Private ---

func _refresh_style() -> void:
	var panel: StyleBox = (surface if surface != null else STYLE).duplicate()
	if panel is StyleBoxFlat and (not drop_shadow or _inside_backplate()):
		panel.shadow_size = 0
		panel.shadow_offset = Vector2.ZERO
		panel.shadow_color = Color.TRANSPARENT
	if content_padding.x >= 0:
		panel.content_margin_left = content_padding.x
		panel.content_margin_right = content_padding.x
	if content_padding.y >= 0:
		panel.content_margin_top = content_padding.y
		panel.content_margin_bottom = content_padding.y
	add_theme_stylebox_override("panel", panel)


func _inside_backplate() -> bool:
	var ancestor: Node = get_parent()
	while ancestor != null:
		# A separate overlay is not part of its parent's visual surface.
		if ancestor is CanvasLayer:
			return false
		if ancestor is Backplate:
			return true
		ancestor = ancestor.get_parent()
	return false

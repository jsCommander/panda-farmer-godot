class_name LoadingTitle extends Label

# --- State ---

var _max_font_size: int

# --- Lifecycle ---

func _ready() -> void:
	_max_font_size = label_settings.font_size
	label_settings = label_settings.duplicate() as LabelSettings
	resized.connect(_fit_title)
	_fit_title()

# --- Public ---

func set_title(title: String) -> void:
	text = title
	_fit_title()

# --- Private ---

func _fit_title() -> void:
	var text_width: float = label_settings.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _max_font_size).x
	var available: float = size.x - label_settings.outline_size * 2.0
	var scale_factor: float = clampf(available / maxf(text_width, 1.0), 0.0, 1.0)
	var font_size: int = maxi(1, floori(_max_font_size * scale_factor))
	if label_settings.font_size != font_size:
		label_settings.font_size = font_size

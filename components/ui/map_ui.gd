class_name MapUI extends LevelUI

# --- Signals ---

signal level_preview_closed
signal level_play_requested(level_id: String)

# --- @onready ---

@onready var save_error_plate: Backplate = %SaveErrorPlate
@onready var save_error: Label = %SaveError
@onready var preview_layout: CenterContainer = %PreviewLayout
@onready var panda_slot: Control = %PandaSlot
@onready var level_card: MapLevelCard = %LevelPreview

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	SB.save_failed.connect(_on_save_failed)
	save_error_plate.hide()
	level_card.close_requested.connect(level_preview_closed.emit)
	level_card.play_requested.connect(level_play_requested.emit)


# --- Handlers ---

func _on_save_failed(reason: String) -> void:
	save_error.text = "Не удалось сохранить прогресс"
	save_error.tooltip_text = reason
	save_error_plate.show()

# --- Public ---

func is_level_preview_visible() -> bool:
	return preview_layout.visible


func show_level_preview(level: CampaignLevelData) -> void:
	level_card.show_level(level)
	preview_layout.show()


func show_zone_gate(zone: ZoneData) -> void:
	level_card.show_zone_gate(zone)
	preview_layout.show()


func hide_level_preview() -> void:
	preview_layout.hide()


func contains_pointer(point: Vector2) -> bool:
	if super.contains_pointer(point):
		return true
	return _contains_pointer(save_error_plate, point) or _contains_pointer(level_card, point)

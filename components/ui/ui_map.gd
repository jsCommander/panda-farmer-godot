class_name MapUI extends LevelUI

# --- Signals ---

signal shop_requested
signal codex_requested
signal level_preview_closed
signal level_play_requested(level_id: String)
signal zoom_requested(direction: int)

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var panda_status: PandaStatus = %PandaStatus
@onready var shop_button: Button = %ShopButton
@onready var codex_button: Button = %CodexButton
@onready var shop: ShopDialog = %Shop
@onready var codex: BaseDialog = %Codex
@onready var save_error_plate: Backplate = %SaveErrorPlate
@onready var save_error: Label = %SaveError
@onready var preview_layout: CenterContainer = %PreviewLayout
@onready var panda_slot: Control = %PandaSlot
@onready var level_card: MapLevelCard = %LevelPreview
@onready var zoom_controls: HBoxContainer = %ZoomControls
@onready var zoom_out_button: Button = %ZoomOutButton
@onready var zoom_in_button: Button = %ZoomInButton

# --- State ---

var panda_data: PandaStatusData = PandaStatusData.new()

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	shop_button.pressed.connect(shop_requested.emit)
	codex_button.pressed.connect(codex_requested.emit)
	zoom_out_button.pressed.connect(func() -> void: zoom_requested.emit(-1))
	zoom_in_button.pressed.connect(func() -> void: zoom_requested.emit(1))
	panda_status.data = panda_data
	SB.player_changed.connect(_on_player_changed)
	SB.save_failed.connect(_on_save_failed)
	save_error_plate.hide()
	level_card.close_requested.connect(level_preview_closed.emit)
	level_card.play_requested.connect(level_play_requested.emit)
	_refresh_player()


# --- Handlers ---

func _on_player_changed() -> void:
	_refresh_player()


func _on_save_failed(reason: String) -> void:
	save_error.text = "Не удалось сохранить прогресс"
	save_error.accessibility_description = reason
	save_error_plate.show()

# --- Public ---

func set_cinematic_active(active: bool) -> void:
	actions.visible = not active
	panda_status.visible = not active
	zoom_controls.visible = not active
	if active:
		get_viewport().gui_release_focus()


func set_zoom_availability(can_zoom_out: bool, can_zoom_in: bool) -> void:
	zoom_out_button.disabled = not can_zoom_out
	zoom_in_button.disabled = not can_zoom_in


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
	level_card.clear()


func contains_pointer(point: Vector2) -> bool:
	if super.contains_pointer(point):
		return true
	return _contains_pointer(panda_status, point) or _contains_pointer(save_error_plate, point) \
		or _contains_pointer(level_card, point) or _contains_pointer(zoom_controls, point)


# --- Private ---

func _refresh_player() -> void:
	panda_data.money = PD.player.money
	var stats: CharacterData = PD.effective_stats
	panda_data.max_health = stats.value("max_health")
	panda_data.health = panda_data.max_health
	panda_data.attack = stats.value("strength")
	panda_data.magic = stats.value("magic")
	panda_data.defense = stats.value("physical_defense")
	panda_data.magic_defense = stats.value("magic_defense")

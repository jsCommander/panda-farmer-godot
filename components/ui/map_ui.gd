class_name MapUI extends LevelUI

# --- Signals ---

signal shop_requested
signal codex_requested
signal level_preview_closed
signal level_play_requested(level_id: String)

# --- @onready ---

@onready var panda_status: PandaStatus = %PandaStatus
@onready var shop_button: Button = %ShopButton
@onready var codex_button: Button = %CodexButton
@onready var save_error_plate: Backplate = %SaveErrorPlate
@onready var save_error: Label = %SaveError
@onready var preview_layout: CenterContainer = %PreviewLayout
@onready var panda_slot: Control = %PandaSlot
@onready var level_card: MapLevelCard = %LevelPreview

# --- State ---

var panda_data: PandaStatusData = PandaStatusData.new()

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	shop_button.pressed.connect(shop_requested.emit)
	codex_button.pressed.connect(codex_requested.emit)
	panda_status.data = panda_data
	SB.profile_changed.connect(_on_profile_changed)
	SB.save_failed.connect(_on_save_failed)
	save_error_plate.hide()
	level_card.close_requested.connect(level_preview_closed.emit)
	level_card.play_requested.connect(level_play_requested.emit)
	_refresh_panda_profile()


# --- Handlers ---

func _on_profile_changed() -> void:
	_refresh_panda_profile()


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
	return _contains_pointer(panda_status, point) or _contains_pointer(save_error_plate, point) or _contains_pointer(level_card, point)


# --- Private ---

func _refresh_panda_profile() -> void:
	panda_data.coins = PD.profile.coins
	panda_data.stars = PD.profile.total_stars()
	var level: CampaignLevelData = DR.level_by_id(PD.profile.last_level)
	if level == null or not PD.profile.is_level_unlocked(level.id, DR.campaign):
		level = DR.campaign.zones[0].levels[0]
	var config: BattleData = EquipmentUtils.apply(level.encounter, PD.profile, DR.cosmetics)
	panda_data.max_health = config.player.max_health
	panda_data.health = panda_data.max_health
	panda_data.attack = config.hit_damage
	panda_data.defense = config.player.defense + config.equipment_armor

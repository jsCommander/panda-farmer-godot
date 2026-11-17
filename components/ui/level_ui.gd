class_name LevelUI extends CanvasLayer

signal pause_requested
signal shop_requested
signal skills_requested
signal codex_requested

var panda_data: PandaStatusData = PandaStatusData.new()
var _in_battle: bool = false
var _battle_config: BattleData
var _coin_flash: Tween

@onready var dialog_manager: DialogManager = %DialogManager
@onready var menu_button: Button = %MenuButton
@onready var actions: HBoxContainer = %Actions
@onready var panda_status: PandaStatus = %PandaStatus
@onready var coin_flight: CoinFlight = %CoinFlight


func _ready() -> void:
	menu_button.pressed.connect(pause_requested.emit)
	%ShopButton.pressed.connect(shop_requested.emit)
	%SkillsButton.pressed.connect(skills_requested.emit)
	%CodexButton.pressed.connect(codex_requested.emit)
	panda_status.data = panda_data
	SB.profile_changed.connect(_refresh_panda_profile)
	SB.battle_started.connect(_on_panda_battle_started)
	SB.battle_changed.connect(_on_panda_battle_changed)
	SB.player_health_presented.connect(_show_player_health)
	SB.player_stats_presented.connect(_show_player_defense)
	SB.coin_pickup_presented.connect(_on_coin_pickup)
	coin_flight.arrived.connect(_on_coin_arrived)
	_refresh_panda_profile()


func set_battle_mode(enabled: bool) -> void:
	_in_battle = enabled
	for button: Button in [%ShopButton, %SkillsButton, %CodexButton]:
		button.visible = not enabled
	menu_button.show()
	_refresh_panda_profile()


func contains_pointer(point: Vector2) -> bool:
	return _contains_pointer(actions, point) or _contains_pointer(panda_status, point)


func _contains_pointer(control: Control, point: Vector2) -> bool:
	if not control.is_visible_in_tree():
		return false
	var local_point: Vector2 = control.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, control.size).has_point(local_point)


func _refresh_panda_profile() -> void:
	panda_data.coins = PD.profile.coins
	panda_data.stars = PD.profile.total_stars()
	if _in_battle:
		return # Wallet changes must not overwrite live combat HP, attack or defense.
	var level: CampaignLevelData = DR.level_by_id(PD.profile.last_level)
	if level == null or not PD.profile.is_level_unlocked(level.id, DR.campaign):
		level = DR.campaign.zones[0].levels[0]
	var config: BattleData = EquipmentUtils.apply(level.encounter, PD.profile, DR.cosmetics)
	panda_data.max_health = config.player.max_health
	panda_data.health = panda_data.max_health
	panda_data.attack = config.hit_damage
	panda_data.defense = config.player.defense + config.equipment_armor


func _on_panda_battle_started(config: BattleData) -> void:
	if not _in_battle:
		return
	_battle_config = config
	panda_data.max_health = config.player.max_health
	panda_data.health = config.player.max_health
	panda_data.attack = config.hit_damage
	_show_player_defense(config.equipment_armor)
	coin_flight.cancel()
	if _coin_flash != null:
		_coin_flash.kill()
	panda_status.coins_value.modulate = Color.WHITE


func _on_panda_battle_changed(session: BattleSession) -> void:
	if not _in_battle:
		return
	panda_data.max_health = session.config.player.max_health
	panda_data.health = session.player_health
	panda_data.attack = session.hit_damage()
	_show_player_defense(session.armor)


func _show_player_health(current: int) -> void:
	if _in_battle:
		panda_data.health = current


func _show_player_defense(armor: int) -> void:
	if _in_battle and _battle_config != null:
		panda_data.defense = _battle_config.player.defense + armor


func _on_coin_pickup(origin: Vector2, amount: int) -> void:
	if _in_battle:
		coin_flight.launch(origin, panda_status.coins_icon.get_global_rect().get_center(), amount)


func _on_coin_arrived() -> void:
	if _coin_flash != null:
		_coin_flash.kill()
	panda_status.coins_value.modulate = Color("e4a42e")
	_coin_flash = create_tween()
	_coin_flash.tween_property(panda_status.coins_value, "modulate", Color.WHITE, 0.2)

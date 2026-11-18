class_name LevelUI extends CanvasLayer

# --- Signals ---

signal pause_requested
signal shop_requested
signal codex_requested

# --- @onready ---

@onready var dialog_manager: DialogManager = %DialogManager
@onready var menu_button: Button = %MenuButton
@onready var actions: HBoxContainer = %Actions
@onready var panda_status: PandaStatus = %PandaStatus
@onready var coin_flight: CoinFlight = %CoinFlight
@onready var shop_button: Button = %ShopButton
@onready var codex_button: Button = %CodexButton


# --- State ---

var panda_data: PandaStatusData = PandaStatusData.new()
var _in_battle: bool = false
var _battle_config: BattleData

# --- Lifecycle ---

func _ready() -> void:
	menu_button.pressed.connect(pause_requested.emit)
	shop_button.pressed.connect(shop_requested.emit)
	codex_button.pressed.connect(codex_requested.emit)
	panda_status.data = panda_data
	SB.profile_changed.connect(_on_profile_changed)
	SB.battle_started.connect(_on_panda_battle_started)
	SB.battle_changed.connect(_on_panda_battle_changed)
	SB.player_health_presented.connect(_on_player_health_presented)
	SB.player_stats_presented.connect(_on_player_stats_presented)
	SB.coin_pickup_presented.connect(_on_coin_pickup)
	coin_flight.arrived.connect(_on_coin_arrived)
	_refresh_panda_profile()


# --- Handlers ---

func _on_profile_changed() -> void:
	_refresh_panda_profile()


func _on_player_health_presented(current: int) -> void:
	_show_player_health(current)


func _on_player_stats_presented(armor: int) -> void:
	_show_player_defense(armor)


func _on_panda_battle_started(config: BattleData) -> void:
	if not _in_battle:
		return
	_battle_config = config
	panda_data.max_health = config.player.max_health
	panda_data.health = config.player.max_health
	panda_data.attack = config.hit_damage
	_show_player_defense(config.equipment_armor)
	coin_flight.cancel()
	panda_status.reset_coin_flash()


func _on_panda_battle_changed(session: BattleSession) -> void:
	if not _in_battle:
		return
	panda_data.max_health = session.config.player.max_health
	panda_data.health = session.player_health
	panda_data.attack = session.hit_damage()
	_show_player_defense(session.armor)


func _on_coin_pickup(origin: Vector2, amount: int) -> void:
	if _in_battle:
		coin_flight.launch(origin, panda_status.coin_target(), amount)


func _on_coin_arrived() -> void:
	panda_status.flash_coins()

# --- Public ---

func set_battle_mode(enabled: bool) -> void:
	_in_battle = enabled
	for button: Button in [shop_button, codex_button]:
		button.visible = not enabled
	menu_button.show()
	_refresh_panda_profile()


func contains_pointer(point: Vector2) -> bool:
	return _contains_pointer(actions, point) or _contains_pointer(panda_status, point)


# --- Private ---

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




func _show_player_health(current: int) -> void:
	if _in_battle:
		panda_data.health = current


func _show_player_defense(armor: int) -> void:
	if _in_battle and _battle_config != null:
		panda_data.defense = _battle_config.player.defense + armor

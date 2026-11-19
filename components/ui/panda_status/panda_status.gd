@tool
class_name PandaStatus extends HBoxContainer

# --- Exports ---

@export var show_combat_stats: bool = true:
	set(value):
		show_combat_stats = value
		if is_node_ready():
			stats_panel.visible = value

@export var show_current_health: bool = true:
	set(value):
		show_current_health = value
		if is_node_ready():
			_render()

## Only renders the supplied resource; no profile, equipment or combat lookups.
@export var data: PandaStatusData:
	set(value):
		if data != null and data.changed.is_connected(_on_data_changed):
			data.changed.disconnect(_on_data_changed)
		data = value
		if data != null:
			data.changed.connect(_on_data_changed)
		if is_node_ready():
			_render()

# --- @onready ---

@onready var coins_icon: TextureRect = %CoinsIcon
@onready var coins_value: Label = %CoinsValue
@onready var health_row: HBoxContainer = %Health
@onready var health_value: Label = %HealthValue
@onready var attack_value: Label = %AttackValue
@onready var defense_value: Label = %DefenseValue
@onready var stars_value: Label = %StarsValue
@onready var stats_panel: Backplate = %StatsPanel

# --- State ---

var _coin_flash: Tween

# --- Lifecycle ---

func _ready() -> void:
	stats_panel.visible = show_combat_stats
	_render()


# --- Handlers ---

func _on_data_changed() -> void:
	_render()

# --- Public ---

func coin_target() -> Vector2:
	return coins_icon.get_global_rect().get_center()


func reset_coin_flash() -> void:
	if _coin_flash != null:
		_coin_flash.kill()
	coins_value.modulate = Color.WHITE


func flash_coins() -> void:
	reset_coin_flash()
	coins_value.modulate = Color("e4a42e")
	_coin_flash = create_tween()
	_coin_flash.tween_property(coins_value, "modulate", Color.WHITE, 0.2)

# --- Private ---

func _render() -> void:
	if not is_instance_valid(health_value):
		return
	health_row.tooltip_text = "Здоровье: текущее / максимальное" if show_current_health else "Максимальное здоровье"
	health_value.text = "—"
	if data != null:
		health_value.text = "%d/%d" % [data.health, data.max_health] if show_current_health else str(data.max_health)
	attack_value.text = str(data.attack) if data != null else "—"
	defense_value.text = str(data.defense) if data != null else "—"
	coins_value.text = str(data.coins) if data != null else "—"
	stars_value.text = str(data.stars) if data != null else "—"

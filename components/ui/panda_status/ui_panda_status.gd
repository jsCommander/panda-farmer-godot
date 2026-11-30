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

@onready var money_icon: TextureRect = %MoneyIcon
@onready var money_value: Label = %MoneyValue
@onready var health_row: HBoxContainer = %Health
@onready var health_value: Label = %HealthValue
@onready var attack_value: Label = %AttackValue
@onready var defense_value: Label = %DefenseValue
@onready var stats_panel: Backplate = %StatsPanel
@onready var magic_stat: SkillParameter = %MagicStat
@onready var magic_defense_stat: SkillParameter = %MagicDefenseStat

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
	return money_icon.get_global_rect().get_center()


func reset_coin_flash() -> void:
	if _coin_flash != null:
		_coin_flash.kill()
	money_value.modulate = Color.WHITE


func flash_coins() -> void:
	reset_coin_flash()
	money_value.modulate = Color("e4a42e")
	_coin_flash = create_tween()
	_coin_flash.tween_property(money_value, "modulate", Color.WHITE, 0.2)

# --- Private ---

func _render() -> void:
	if not is_instance_valid(health_value):
		return
	health_row.accessibility_name = "Здоровье: текущее / максимальное" if show_current_health else "Максимальное здоровье"
	health_value.text = "—"
	if data != null:
		health_value.text = "%d/%d" % [data.health, data.max_health] if show_current_health else str(data.max_health)
	attack_value.text = SkillText.stat_number(data.attack) if data != null else "—"
	defense_value.text = SkillText.stat_number(data.defense) if data != null else "—"
	_show_stat(magic_stat, Constants.CombatStat.MAGIC, data.magic if data != null else 0.0)
	_show_stat(magic_defense_stat, Constants.CombatStat.MAGIC_DEFENSE, data.magic_defense if data != null else 0.0)
	money_value.text = str(data.money) if data != null else "—"


func _show_stat(row: SkillParameter, stat: Constants.CombatStat, value: float) -> void:
	var text: String = SkillText.stat_number(value) if data != null else "—"
	row.configure({"icon": SkillText.stat_icon(stat), "value": text,
		"meaning": SkillText.stat_name(stat) + ": " + text, "effect_id": "", "metric": "stat"})

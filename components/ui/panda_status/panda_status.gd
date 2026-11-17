@tool
class_name PandaStatus extends HBoxContainer

## Only renders the supplied resource; no profile, equipment or combat lookups.
@export var data: PandaStatusData:
	set(value):
		if data != null and data.changed.is_connected(_render):
			data.changed.disconnect(_render)
		data = value
		if data != null:
			data.changed.connect(_render)
		if is_node_ready():
			_render()

@onready var coins_icon: TextureRect = %CoinsIcon
@onready var coins_value: Label = %CoinsValue


func _ready() -> void:
	_render()


func _render() -> void:
	if not is_node_ready():
		return
	%HealthValue.text = "%d/%d" % [data.health, data.max_health] if data != null else "—"
	%AttackValue.text = str(data.attack) if data != null else "—"
	%DefenseValue.text = str(data.defense) if data != null else "—"
	%CoinsValue.text = str(data.coins) if data != null else "—"
	%StarsValue.text = str(data.stars) if data != null else "—"

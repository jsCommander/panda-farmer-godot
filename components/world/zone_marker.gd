class_name ZoneMarker extends Button

# --- Signals ---

signal zone_selected(id: String)

# --- @onready ---

@onready var number_label: Label = %NumberLabel
@onready var name_label: Label = %NameLabel
@onready var theme_label: Label = %ThemeLabel
@onready var stars_label: Label = %StarsLabel
@onready var status_label: Label = %StatusLabel

# --- State ---

var _zone: ZoneData
var _index: int

# --- Lifecycle ---

func _ready() -> void:
	pressed.connect(func() -> void: zone_selected.emit(_zone.id))

# --- Public ---

func configure(zone: ZoneData, index: int) -> void:
	_zone = zone
	_index = index
	position = zone.map_position
	number_label.text = zone.icon
	number_label.modulate = zone.color
	name_label.text = zone.display_name
	theme_label.text = zone.theme_name
	refresh()


func refresh() -> void:
	var unlocked: bool = PD.profile.is_zone_unlocked(_index, DR.campaign)
	disabled = not unlocked
	stars_label.text = BattleBalance.stars_text(PD.profile.stars.get(_zone.id, 0))
	status_label.text = "В бой  →" if unlocked else "Нужно %d ★ всего" % _zone.required_stars
	if not unlocked and PD.profile.incomplete_zone_before(_index, DR.campaign) != null:
		status_label.text = "Сначала все уровни предыдущих зон на 1 ★"
	modulate = Color.WHITE if unlocked else Color(0.82, 0.85, 0.83, 0.88)
	tooltip_text = _zone.description + "\nБазовая награда: %d монет" % _zone.encounter.base_coins

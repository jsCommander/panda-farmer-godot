class_name FighterStatus extends Node2D

# --- Constants ---

const BADGE: PackedScene = preload("res://components/fighter/status_badge.tscn")
const STATUS_ICONS: Array[Texture2D] = [
	preload("res://assets/battle/icons/skills/shield.png"),
	preload("res://assets/battle/icons/skills/ice.png"),
	preload("res://assets/battle/icons/skills/thorns.png"),
	preload("res://assets/battle/icons/skills/renewal.png"),
	preload("res://assets/battle/icons/skills/fireball.png"),
	preload("res://assets/battle/icons/skills/poison.png"),
]
# --- @onready ---

@onready var statuses: HBoxContainer = %Statuses

# --- State ---

var _amounts: Array[int] = [0, 0, 0, 0, 0, 0]
var _badges: Array[StatusBadge] = []


# --- Lifecycle ---

func _ready() -> void:
	for icon: Texture2D in STATUS_ICONS:
		var badge: StatusBadge = BADGE.instantiate()
		statuses.add_child(badge)
		badge.configure(icon)
		_badges.append(badge)
	statuses.resized.connect(_on_statuses_resized)
	_refresh()


# --- Handlers ---

func _on_statuses_resized() -> void:
	_center_statuses()

# --- Public ---

func display(shield_amount: int, freeze_amount: int, reflect_amount: int, hint_amount: int,
		burn_turns: int = 0, poison_turns: int = 0) -> void:
	_amounts.assign([shield_amount, freeze_amount, reflect_amount, hint_amount, burn_turns, poison_turns])
	visible = _amounts.any(func(amount: int) -> bool: return amount > 0)
	_refresh()


# --- Private ---

func _refresh() -> void:
	for kind: int in _badges.size():
		_badges[kind].display(_amounts[kind])
	if is_node_ready():
		statuses.reset_size()
		_center_statuses()


func _center_statuses() -> void:
	statuses.position = -statuses.size * 0.5

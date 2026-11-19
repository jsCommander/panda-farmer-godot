class_name FighterStatus extends Node2D

# --- Constants ---

const BADGE: PackedScene = preload("res://components/fighter/status_badge.tscn")
const MAX_HEIGHT: float = 70.0
const STATUS_ICONS: Array[Texture2D] = [
	preload("res://assets/battle/icons/skills/shield.png"),
	preload("res://assets/battle/icons/skills/ice.png"),
	preload("res://assets/battle/icons/skills/thorns.png"),
	preload("res://assets/battle/icons/skills/renewal.png"),
	preload("res://assets/battle/icons/skills/fireball.png"),
	preload("res://assets/battle/icons/skills/poison.png"),
]
# --- @onready ---

@onready var statuses: GridContainer = %Statuses

# --- State ---

var _amounts: Array[int] = [0, 0, 0, 0, 0, 0]
var _totals: Array[int] = [0, 0, 0, 0, 0, 0]
var _badges: Array[StatusBadge] = []
var _timed_badges: Dictionary[int, StatusBadge] = {}
var _retiring_badges: Array[StatusBadge] = []
var _using_instances: bool = false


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


func _on_badge_expired(badge: StatusBadge) -> void:
	_retiring_badges.erase(badge)
	statuses.remove_child(badge)
	badge.queue_free()
	_refresh()

# --- Public ---

func display(shield_amount: int, freeze_amount: int, reflect_amount: int, hint_amount: int,
		burn_turns: int = 0, poison_turns: int = 0) -> void:
	_amounts.assign([shield_amount, freeze_amount, reflect_amount, hint_amount, burn_turns, poison_turns])
	for index: int in _amounts.size():
		_totals[index] = maxi(_totals[index], _amounts[index]) if _amounts[index] > 0 else 0
	_refresh()


func display_modifiers(effects: Array[BattleStatusEffect]) -> void:
	display_timed(effects)


func display_timed(effects: Array[BattleStatusEffect]) -> void:
	_using_instances = true
	var active: Dictionary[int, bool] = {}
	for effect: BattleStatusEffect in effects:
		if effect.remaining <= 0:
			continue
		var key: int = effect.instance_id
		active[key] = true
		if not _timed_badges.has(key):
			var badge: StatusBadge = BADGE.instantiate()
			statuses.add_child(badge)
			badge.expired.connect(_on_badge_expired.bind(badge))
			_timed_badges[key] = badge
		var icon: Texture2D = effect.data.icon_texture
		if icon == null:
			icon = SkillText.stat_icon(effect.data.modified_stat) if effect.data.kind == SkillEffectData.Kind.MODIFY_STAT else SkillText.EFFECT_ICONS[effect.data.kind]
		_timed_badges[key].configure(icon)
		_timed_badges[key].display_duration(effect.remaining, effect.total_duration)
		_timed_badges[key].accessibility_name = "%s. Осталось %d из %d ответов" % [effect.data.display_name, effect.remaining, effect.total_duration]
	for key: int in _timed_badges.keys():
		if not active.has(key):
			var badge: StatusBadge = _timed_badges[key]
			_timed_badges.erase(key)
			_retiring_badges.append(badge)
			badge.expire()
	_refresh()


func clear() -> void:
	for badge: StatusBadge in _timed_badges.values():
		statuses.remove_child(badge)
		badge.queue_free()
	for badge: StatusBadge in _retiring_badges:
		statuses.remove_child(badge)
		badge.queue_free()
	_timed_badges.clear()
	_retiring_badges.clear()
	_using_instances = false
	_amounts.fill(0)
	_totals.fill(0)
	for badge: StatusBadge in _badges:
		badge.reset()
	_refresh()


# --- Private ---

func _refresh() -> void:
	for kind: int in _badges.size():
		if kind >= 4 and _using_instances:
			_badges[kind].reset()
		else:
			_badges[kind].display(_amounts[kind], _totals[kind])
	visible = _badges.any(func(badge: StatusBadge) -> bool: return badge.visible) \
		or not _timed_badges.is_empty() or not _retiring_badges.is_empty()
	if is_node_ready():
		statuses.reset_size()
		_center_statuses()


func _center_statuses() -> void:
	# Extra rows stay in the overhead gap, not on the upper enemy's HP card.
	statuses.scale = Vector2.ONE * minf(1.0, MAX_HEIGHT / maxf(1.0, statuses.size.y))
	statuses.position = -statuses.size * statuses.scale * 0.5

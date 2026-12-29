class_name FighterStatus extends Node2D

# --- Constants ---

const BADGE: PackedScene = preload("res://components/ui/fighter_status/ui_status_badge.tscn")
const STATUS_ICONS: Array[Texture2D] = [
	preload("res://assets/images/icons/skills/shield.png"),
	preload("res://assets/images/icons/skills/ice.png"),
	preload("res://assets/images/icons/skills/thorns.png"),
	preload("res://assets/images/icons/stats/periodic_magical_damage.png"),
	preload("res://assets/images/icons/stats/periodic_physical_damage.png"),
]
# --- @onready ---

@onready var statuses: GridContainer = %Statuses

# --- State ---

var _amounts: Array[int] = [0, 0, 0, 0, 0]
var _totals: Array[int] = [0, 0, 0, 0, 0]
var _badges: Array[StatusBadge] = []
var _timed_badges: Dictionary[int, StatusBadge] = {}
var _retiring_badges: Array[StatusBadge] = []
var _using_instances: bool = false


# --- Lifecycle ---

func _ready() -> void:
	for icon: Texture2D in STATUS_ICONS:
		var badge: StatusBadge = BADGE.instantiate()
		statuses.add_child(badge)
		badge.configure(icon, null, icon == STATUS_ICONS[0])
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

func display(shield_amount: int, freeze_amount: int, reflect_amount: int,
		burn_turns: int = 0, poison_turns: int = 0, shield_capacity: int = 0) -> void:
	assert(shield_capacity >= shield_amount, "Shield presentation requires its applied capacity and remaining HP.")
	_amounts.assign([shield_amount, freeze_amount, reflect_amount, burn_turns, poison_turns])
	for index: int in _amounts.size():
		_totals[index] = maxi(_totals[index], _amounts[index]) if _amounts[index] > 0 else 0
	_totals[0] = shield_capacity
	_refresh()


func display_modifiers(effects: Array[BattleStatusEffect]) -> void:
	display_timed(effects)


func display_timed(effects: Array[BattleStatusEffect]) -> void:
	_using_instances = true
	var active: Dictionary[int, bool] = {}
	for effect: BattleStatusEffect in effects:
		if not effect.is_active() or effect.data.hidden:
			continue
		var key: int = effect.instance_id
		active[key] = true
		if not _timed_badges.has(key):
			var badge: StatusBadge = BADGE.instantiate()
			statuses.add_child(badge)
			badge.expired.connect(_on_badge_expired.bind(badge))
			_timed_badges[key] = badge
		_timed_badges[key].configure(SkillText.effect_icon(effect.data), SkillText.modifier_icon(effect.data))
		var stacks: bool = effect.data.kind in [SkillEffectData.Kind.FROST, SkillEffectData.Kind.VULNERABILITY,
			SkillEffectData.Kind.WATER_GUARD, SkillEffectData.Kind.CHARGE]
		_timed_badges[key].display_duration(effect.remaining, effect.total_duration, stacks)
		if stacks:
			_timed_badges[key].accessibility_name = "%s: %d из %d" % [effect.data.display_name, effect.remaining, effect.total_duration]
			continue
		_timed_badges[key].accessibility_name = effect.data.display_name + ". Постоянный эффект" if effect.remaining == -1 \
			else "%s. Осталось %d из %d ответов" % [effect.data.display_name, effect.remaining, effect.total_duration]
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
		if kind >= 3 and _using_instances:
			_badges[kind].reset()
		else:
			_badges[kind].display(_amounts[kind], _totals[kind])
			if kind == 0:
				_badges[kind].accessibility_name = "Щит: %d из %d HP" % [_amounts[kind], _totals[kind]]
			elif kind == 1:
				_badges[kind].accessibility_name = "Заморозка. Пропуски: %d" % _amounts[kind]
	visible = _badges.any(func(badge: StatusBadge) -> bool: return badge.visible) \
		or not _timed_badges.is_empty() or not _retiring_badges.is_empty()
	if is_node_ready():
		statuses.reset_size()
		_center_statuses()


func _center_statuses() -> void:
	# The bottom edge is fixed above the frame; extra rows grow upward at full badge size.
	statuses.position = Vector2(-statuses.size.x * 0.5, -statuses.size.y)

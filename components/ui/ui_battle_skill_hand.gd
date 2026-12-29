class_name BattleSkillHand extends Control

# --- Constants ---

const LIGHT: Texture2D = preload("res://assets/images/effects/particles/light.png")

# --- Signals ---

signal skill_requested(slot: int, target: int)

# --- @onready ---

@onready var cards: Array[BattleSkillCard] = [%AttackCard, %SupportCard, %UltimateCard, %FourthCard]

# --- State ---

var _lights: Array[TextureRect] = []
var _light: int = 0
var _origin: Vector2
var _battle: BattleLevel
var _selected: BattleSkillCard
var _arrow_end: Vector2 = Vector2.INF

# --- Lifecycle ---

func _ready() -> void:
	for index: int in Constants.MAX_LIGHT:
		var icon: TextureRect = TextureRect.new()
		icon.texture = LIGHT
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.size = Vector2(49, 49)
		icon.position = Vector2(-72, 202 - 49 * index)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		_lights.append(icon)
	_show_light(0)
	for index: int in cards.size():
		var card: BattleSkillCard = cards[index]
		card.slot = index
		card.z_index = index
		card.pressed.connect(_on_card_pressed.bind(card))
		card.highlighted.connect(_on_card_highlighted)

func _input(event: InputEvent) -> void:
	if _selected != null and (event.is_action_pressed("ui_cancel") or
			(event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)):
		_cancel_selection()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	if _selected == null or _arrow_end == Vector2.INF:
		return
	var local: Transform2D = get_global_transform_with_canvas().affine_inverse()
	var start: Vector2 = local * (_selected.get_global_transform_with_canvas() * Vector2(_selected.size.x / 2, -55))
	_draw_arrow(start, local * _arrow_end)


# --- Handlers ---

func _on_card_pressed(card: BattleSkillCard) -> void:
	if _selected == card:
		_cancel_selection()
		return
	_origin = card.get_global_rect().get_center()
	_selected = card
	_on_card_highlighted(card, true)
	_show_targets()


func _on_enemy_aimed(slot: int) -> void:
	if _selected != null and _battle.skill_slots[_selected.slot].skill.chooses_enemy():
		_show_targets(slot)


func _on_target_chosen(slot: int) -> void:
	if _selected != null:
		var single: bool = _battle.skill_slots[_selected.slot].skill.chooses_enemy()
		skill_requested.emit(_selected.slot, slot if single else -1)


func _on_card_highlighted(card: BattleSkillCard, active: bool) -> void:
	if _selected != null and (_selected != card or not active):
		return
	# Input follows tree order. Focus can change while Godot is updating children.
	move_child.call_deferred(card, -1 if active else cards.find(card))
	for other: BattleSkillCard in cards:
		if other == card or active:
			other.set_raised(other == card and active)
		other.z_index = 10 if other.raised else cards.find(other)

# --- Public ---

func configure(battle: BattleLevel) -> void:
	_battle = battle
	if not battle.player.chosen.is_connected(_on_target_chosen):
		battle.player.chosen.connect(_on_target_chosen)
	for fighter: BattleFighter in battle.enemies:
		if not fighter.chosen.is_connected(_on_target_chosen):
			fighter.chosen.connect(_on_target_chosen)
			fighter.aimed.connect(_on_enemy_aimed)
	_show_light(battle.light)
	var active: Array[int] = []
	for index: int in cards.size():
		if battle.skill_slots[index].skill != null:
			active.append(index)
	for index: int in cards.size():
		var card: BattleSkillCard = cards[index]
		card.visible = index < active.size()
		card.slot = active[index] if card.visible else -1
		if card.visible:
			var rule: SkillSlotData = battle.skill_slots[card.slot]
			card.configure(rule.skill, rule, battle.light, battle.can_use_skill(card.slot))


func collect_from(origin: Vector2) -> void:
	_origin = origin


func lock(light: int) -> void:
	_clear_targets()
	_battle = null
	for index: int in range(mini(_light, light), maxi(_light, light)):
		var center: Vector2 = _lights[index].get_global_rect().get_center()
		if light > _light:
			_fly(_origin, center, index - _light)
		else:
			_fly(center, _origin, index - light)
	_show_light(light)
	for card: BattleSkillCard in cards:
		card.z_index = cards.find(card)
		if card.visible:
			card.lock(light)


func flash(slot: int) -> void:
	for card: BattleSkillCard in cards:
		if card.slot == slot:
			card.flash()

# --- Private ---

func _draw_arrow(start: Vector2, end: Vector2) -> void:
	var bend: Vector2 = start.lerp(end, 0.48)
	bend.y += clampf((start.y - end.y) * 0.7, -85, 180)
	var direction: Vector2 = bend.direction_to(end)
	var tip: Vector2 = end - direction * 82
	var base: Vector2 = tip - direction * 38
	var side: Vector2 = direction.orthogonal() * 21
	var ink: Color = Color("412618")
	var gold: Color = Color("ffdf54")
	var count: int = maxi(2, roundi(start.distance_to(base) / 28))
	for i: int in count:
		var t: float = float(i) / count
		var dot: Vector2 = start.lerp(bend, t).lerp(bend.lerp(base, t), t)
		draw_circle(dot, 10, ink, true, -1, true)
		draw_circle(dot, 6, gold, true, -1, true)
	var head: PackedVector2Array = [tip, base + side, base - side, tip]
	draw_colored_polygon([tip, base + side, base - side], gold)
	draw_polyline(head, ink, 5, true)


func _cancel_selection() -> void:
	var card: BattleSkillCard = _selected
	_clear_targets()
	_on_card_highlighted(card, false)


func _clear_targets() -> void:
	if _selected != null:
		_battle.player.show_target(false, false)
		_battle.pet_visual.show_target(false, false)
		for fighter: BattleFighter in _battle.enemies:
			fighter.show_target(false, false)
	_selected = null
	_arrow_end = Vector2.INF
	queue_redraw()


func _show_targets(target: int = -1) -> void:
	var skill: SkillData = _battle.skill_slots[_selected.slot].skill
	var single: bool = skill.chooses_enemy()
	var changes: Dictionary[int, int] = _battle.simulation.skill_preview(_selected.slot, target)
	var attacks: bool = false
	_arrow_end = Vector2.INF
	for index: int in _battle.enemies.size():
		var marked: bool = changes.has(index)
		var selectable: bool = _battle.enemy_health[index] > 0 if single else marked
		_battle.enemies[index].show_target(marked, selectable, changes.get(index, 0),
			marked and skill.has_effect(SkillEffectData.Kind.DAMAGE))
		if marked:
			attacks = true
			if single and (target == index or _arrow_end == Vector2.INF):
				_arrow_end = _battle.skill_target_point(index)
	_battle.player.show_target(not attacks or changes.has(Constants.BATTLE_PLAYER_SLOT), not attacks,
		changes.get(Constants.BATTLE_PLAYER_SLOT, 0))
	_battle.pet_visual.show_target(changes.has(Constants.BATTLE_PET_SLOT), false)
	queue_redraw()


func _show_light(amount: int) -> void:
	_light = amount
	for index: int in _lights.size():
		_lights[index].modulate = Color.WHITE if index < amount else Color(.35, .39, .5, .52)
	accessibility_description = "Свет: %d из %d. Каждый третий верный ответ подряд полностью заполняет шкалу." % [amount, Constants.MAX_LIGHT]


func _fly(origin: Vector2, target: Vector2, index: int) -> void:
	var mote: Sprite2D = Sprite2D.new()
	mote.texture = LIGHT
	mote.scale = Vector2.ONE * (52.0 / LIGHT.get_width())
	mote.z_index = 12
	add_child(mote)
	mote.global_position = origin
	var flight: Tween = mote.create_tween()
	flight.tween_property(mote, "global_position", target, .32).set_delay(.045 * index).set_trans(Tween.TRANS_QUAD)
	flight.tween_callback(mote.queue_free)

class_name BattleSkillHand extends Control

# --- Constants ---

# Visual order is independent of saved slot indices and charge routing.
const CARD_DISPLAY_ORDER: Array[int] = [0, 2, 3, 1]

# --- Signals ---

signal skill_requested(slot: int)
signal skill_preview_requested(slot: int)

# --- @onready ---

@onready var cards: Array[BattleSkillCard] = [%AttackCard, %SupportCard, %UltimateCard, %TacticCard]

# --- Lifecycle ---

func _ready() -> void:
	for index: int in cards.size():
		var card: BattleSkillCard = cards[index]
		card.slot = index
		card.z_index = CARD_DISPLAY_ORDER.find(index)
		card.pressed.connect(_on_card_pressed.bind(card))
		card.highlighted.connect(_on_card_highlighted)

# --- Handlers ---

func _on_card_pressed(card: BattleSkillCard) -> void:
	skill_requested.emit(card.slot)


func _on_card_highlighted(card: BattleSkillCard, active: bool) -> void:
	skill_preview_requested.emit(card.slot if active else -1)
	if active:
		# Input order follows tree order, not z_index. Promote both together.
		move_child(card, -1)
	for other: BattleSkillCard in cards:
		if other == card or active:
			other.set_raised(other == card and active)
		other.z_index = 10 if other.raised else CARD_DISPLAY_ORDER.find(cards.find(other))

# --- Public ---

func configure(battle: BattleLevel) -> void:
	var active: Array[int] = []
	for index: int in battle.skill_slots.size():
		if battle.skill_slots[index].trigger != Constants.SkillTrigger.CORRECT_ANSWER:
			active.append(index)
	for index: int in cards.size():
		var card: BattleSkillCard = cards[index]
		card.visible = index < active.size() and battle.skill_slots[active[index]].skill != null
		if card.visible:
			card.slot = active[index]
			var rule: SkillSlotData = battle.skill_slots[card.slot]
			card.configure(rule.skill, rule, battle.charges[card.slot], battle.can_use_skill(card.slot))


func configure_shared_charge(slots: Array[SkillSlotData], charge: int, usable: Array[bool],
		display_order: Array[int]) -> void:
	for index: int in CARD_DISPLAY_ORDER.size():
		var card: BattleSkillCard = cards[CARD_DISPLAY_ORDER[index]]
		card.visible = index < display_order.size()
		if card.visible:
			var slot: int = display_order[index]
			card.slot = slot
			var rule: SkillSlotData = slots[slot]
			card.configure(rule.skill, rule, charge, usable[slot])


func lock(charges: Array[int]) -> void:
	for card: BattleSkillCard in cards:
		card.z_index = CARD_DISPLAY_ORDER.find(cards.find(card))
		if card.slot < charges.size():
			card.lock(charges[card.slot])


func flash(slot: int) -> void:
	for card: BattleSkillCard in cards:
		if card.slot == slot:
			card.flash()

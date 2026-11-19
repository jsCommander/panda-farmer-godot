class_name BattleSkillHand extends Control

# --- Constants ---

# Visual order is independent of saved slot indices and charge routing.
const CARD_DISPLAY_ORDER: Array[int] = [Constants.SkillKind.ATTACK, Constants.SkillKind.ULTIMATE, Constants.SkillKind.SUPPORT]

# --- Signals ---

signal skill_requested(slot: int)
signal skill_preview_requested(slot: int)

# --- @onready ---

@onready var cards: Array[BattleSkillCard] = [%AttackCard, %SupportCard, %UltimateCard]

# --- Lifecycle ---

func _ready() -> void:
	for index: int in cards.size():
		var card: BattleSkillCard = cards[index]
		card.slot = index
		card.z_index = CARD_DISPLAY_ORDER.find(index)
		card.pressed.connect(_on_card_pressed.bind(index))
		card.highlighted.connect(_on_card_highlighted)

# --- Handlers ---

func _on_card_pressed(slot: int) -> void:
	skill_requested.emit(slot)


func _on_card_highlighted(card: BattleSkillCard, active: bool) -> void:
	skill_preview_requested.emit(card.slot if active else -1)
	if active:
		# Input order follows tree order, not z_index. Promote both together.
		move_child(card, -1)
	for other: BattleSkillCard in cards:
		if other == card or active:
			other.set_raised(other == card and active)
		other.z_index = 10 if other.raised else CARD_DISPLAY_ORDER.find(other.slot)

# --- Public ---

func configure(session: BattleSession) -> void:
	for index: int in cards.size():
		var card: BattleSkillCard = cards[index]
		card.visible = index < session.skills.size() and index < session.slot_rules.size() and session.skills[index] != null
		if card.visible:
			card.configure(session.skills[index], session.slot_rules[index], session.charges[index],
				session.can_use_skill(index))


func lock(charges: Array[int]) -> void:
	for card: BattleSkillCard in cards:
		card.z_index = CARD_DISPLAY_ORDER.find(card.slot)
		if card.slot < charges.size():
			card.lock(charges[card.slot])


func flash(slot: int) -> void:
	if slot >= 0 and slot < cards.size():
		cards[slot].flash()

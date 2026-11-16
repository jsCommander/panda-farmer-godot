extends Control

# --- Constants ---

const CARD: PackedScene = preload("res://components/ui/choice_card.tscn")

# --- @onready ---

@onready var slots: Array[SkillSlotButton] = [%Slot1Button, %Slot2Button, %Slot3Button]
@onready var grid: GridContainer = %SkillGrid

# --- State ---

var _selected_slot: int = 0

# --- Lifecycle ---

func _ready() -> void:
	SB.loadout_requested.connect(_on_open_requested)
	SB.profile_changed.connect(_refresh)
	%CloseButton.pressed.connect(hide)
	for index: int in slots.size():
		slots[index].pressed.connect(_on_slot_selected.bind(index))
	hide()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		hide()

# --- Handlers ---

func _on_open_requested() -> void:
	_refresh()
	show()


func _on_slot_selected(index: int) -> void:
	_selected_slot = index
	_refresh()

# --- Private ---

func _refresh() -> void:
	%LoadoutCoins.text = str(PD.profile.coins)
	%LoadoutStars.text = str(PD.profile.total_stars())
	for index: int in slots.size():
		var skill: SkillData = DR.skills[PD.profile.skill_slots[index]]
		var rule: SkillSlotData = DR.campaign.skill_slots[index]
		slots[index].configure(skill, rule)
		slots[index].button_pressed = index == _selected_slot
	var selected_rule: SkillSlotData = DR.campaign.skill_slots[_selected_slot]
	%AvailableTitle.text = selected_rule.display_name
	for child: Node in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var skills: Array[SkillData] = []
	skills.assign(DR.skills.values())
	skills.sort_custom(func(a: SkillData, b: SkillData) -> bool: return a.price < b.price)
	for skill: SkillData in skills:
		if skill.slot.kind != _selected_slot:
			continue
		var card: ChoiceCard = CARD.instantiate()
		grid.add_child(card)
		card.configure(skill.display_name, skill.description, skill.icon_texture, skill.icon, skill.color)
		var selected: bool = PD.profile.skill_slots[_selected_slot] == skill.id
		if PD.profile.owned_skills.has(skill.id):
			card.set_action("Выбран" if selected else "Назначить", selected)
			card.activated.connect(func() -> void: SB.skill_equip_requested.emit(skill.slot.kind, skill.id))
		elif PD.profile.total_stars() < skill.required_stars:
			card.set_action("Откроется за %d★" % skill.required_stars, true)
		else:
			card.set_price(skill.price, PD.profile.coins < skill.price)
			card.activated.connect(func() -> void: SB.skill_purchase_requested.emit(skill.id))

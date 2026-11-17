class_name SkillLoadout extends HBoxContainer

const TILE: PackedScene = preload("res://components/ui/catalog_tile.tscn")

var _selected_slot: int = 0
var _selected_id: String = ""
var _buttons: Dictionary[String, CatalogTile] = {}
var _selection: ButtonGroup = ButtonGroup.new()

@onready var slots: Array[SkillSlotButton] = [%Slot1Button, %Slot2Button, %Slot3Button]


func _ready() -> void:
	for index: int in slots.size():
		slots[index].pressed.connect(select_slot.bind(index))
	%SkillAction.pressed.connect(_activate)
	SB.profile_changed.connect(_refresh)
	select_slot(0)


func select_slot(index: int) -> void:
	_selected_slot = index
	_selected_id = PD.profile.skill_slots[index]
	for child: Node in %SkillGrid.get_children():
		%SkillGrid.remove_child(child)
		child.queue_free()
	_buttons.clear()
	var skills: Array[SkillData] = DR.loadout_skills()
	skills.sort_custom(func(a: SkillData, b: SkillData) -> bool: return a.price < b.price)
	for skill: SkillData in skills:
		if skill.slot.kind != index:
			continue
		var tile: CatalogTile = TILE.instantiate()
		tile.custom_minimum_size = Vector2(144, 144)
		tile.button_group = _selection
		%SkillGrid.add_child(tile)
		tile.pressed.connect(select_skill.bind(skill.id))
		_buttons[skill.id] = tile
	_refresh()


func select_skill(id: String) -> void:
	_selected_id = id
	_refresh()


func _refresh() -> void:
	for index: int in slots.size():
		slots[index].configure(DR.skills[PD.profile.skill_slots[index]], DR.campaign.skill_slots[index])
		slots[index].set_pressed_no_signal(index == _selected_slot)
	for id: String in _buttons:
		var skill: SkillData = DR.skills[id]
		_buttons[id].configure(skill.icon_texture, skill.display_name, false, PD.profile.skill_slots[_selected_slot] == id)
		_buttons[id].set_pressed_no_signal(id == _selected_id)
	var selected: SkillData = DR.skills[_selected_id]
	%SkillName.text = selected.display_name
	%SkillIcon.texture = selected.icon_texture
	var base: BattleData = DR.campaign.zones[0].encounter
	%SkillFacts.text = SkillText.facts(selected, base.hit_damage + EquipmentUtils.attack(PD.profile, DR.cosmetics))
	var owned: bool = PD.profile.owned_skills.has(_selected_id)
	var equipped: bool = PD.profile.skill_slots[_selected_slot] == _selected_id
	%SkillRequirement.text = "Нужно %d ★" % selected.required_stars if not owned and PD.profile.total_stars() < selected.required_stars else ""
	%SkillAction.text = "Назначить" if owned else "Купить за %d" % selected.price
	%SkillAction.visible = not equipped
	%SkillAction.disabled = equipped or (not owned and (PD.profile.coins < selected.price or PD.profile.total_stars() < selected.required_stars))
	%SkillRequirement.visible = not %SkillRequirement.text.is_empty()
	if not owned and %SkillRequirement.text.is_empty() and PD.profile.coins < selected.price:
		%SkillRequirement.text = "Не хватает %d монет" % (selected.price - PD.profile.coins)
		%SkillRequirement.show()
	%SkillAction.icon = null if owned else preload("res://assets/battle/icons/rough/coin.png")


func _activate() -> void:
	if PD.profile.owned_skills.has(_selected_id):
		SB.skill_equip_requested.emit(_selected_slot, _selected_id)
	else:
		SB.skill_purchase_requested.emit(_selected_id)

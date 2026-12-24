class_name SkillLoadout extends HBoxContainer

# --- Constants ---

const SLOT_BUTTON: PackedScene = preload("res://components/ui/ui_skill_slot_button.tscn")

# --- Exports ---

@export var catalog: MapCatalog

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var slot_list: VBoxContainer = %Slots
@onready var skill_action: Button = %SkillAction
@onready var skill_catalog: BuildCatalog = %SkillGroups
@onready var catalog_scroll: ScrollContainer = %CatalogScroll
@onready var skill_scroll: ScrollContainer = %SkillScroll
@onready var skill_description: SkillDescription = %SkillDescription
@onready var skill_name: Label = skill_description.title
@onready var skill_icon: TextureRect = skill_description.icon
@onready var skill_behavior: Label = %SkillBehavior
@onready var skill_level_label: Label = %SkillLevel
@onready var skill_stats: SkillParameters = skill_description.skill_stats
@onready var pet_skill_description: SkillDescription = %PetSkillDescription
@onready var ordinary_button: SkillSlotButton = %OrdinaryButton


# --- State ---

var _selected_slot: int = -1
var _selected_id: String = ""
var slots: Array[SkillSlotButton] = []

# --- Lifecycle ---

func _ready() -> void:
	_build_slots()
	skill_catalog.entry_selected.connect(select_skill)
	ordinary_button.pressed.connect(_on_ordinary_pressed)
	skill_action.pressed.connect(_on_action_pressed)
	SB.player_changed.connect(_on_player_changed)
	visibility_changed.connect(_on_visibility_changed)
	select_slot(0)


# --- Handlers ---

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		return
	_on_player_changed()


func _on_ordinary_pressed() -> void:
	for index: int in PD.player.skill_slots.size():
		if PD.player.skill_slots[index].trigger == Constants.SkillTrigger.CORRECT_ANSWER:
			select_slot(index)
			return


func _on_player_changed() -> void:
	if is_visible_in_tree() and _selected_slot >= 0:
		if slots.size() != PD.player.skill_slots.size():
			_build_slots()
			select_slot(0)
			return
		_refresh()


func _on_action_pressed() -> void:
	var slot_id: String = PD.player.skill_slots[_selected_slot].id
	if PD.campaign.owned_skill_ids.has(_selected_id):
		SB.skill_equip_requested.emit(slot_id, _selected_id)
	else:
		SB.skill_purchase_requested.emit(_selected_id, slot_id)

# --- Public ---

func select_slot(index: int) -> void:
	if index < 0 or index >= PD.player.skill_slots.size():
		return
	_selected_slot = index
	var rule: SkillSlotData = PD.player.skill_slots[index]
	_selected_id = rule.skill.id if rule.skill != null else ""
	var entries: Array[BuildCatalog.Entry] = []
	for skill: SkillData in DR.find_skills(rule.accepts):
		entries.append(BuildCatalog.entry_from(skill, catalog))
	entries.sort_custom(func(a: BuildCatalog.Entry, b: BuildCatalog.Entry) -> bool:
		return a.title.naturalnocasecmp_to(b.title) < 0 if a.price == b.price else a.price < b.price)
	skill_catalog.configure(entries)
	if not skill_catalog.has_entry(_selected_id) and not entries.is_empty():
		_selected_id = entries[0].id
	_refresh()
	skill_scroll.scroll_vertical = 0
	_scroll_to_selection.call_deferred()


func select_skill(id: String) -> void:
	_selected_id = id
	_refresh()
	skill_scroll.scroll_vertical = 0
	_scroll_to_selection.call_deferred()


# --- Private ---

func _build_slots() -> void:
	for button: SkillSlotButton in slots:
		if button == ordinary_button:
			continue
		slot_list.remove_child(button)
		button.queue_free()
	slots.clear()
	for index: int in PD.player.skill_slots.size():
		if PD.player.skill_slots[index].trigger == Constants.SkillTrigger.CORRECT_ANSWER:
			slots.append(ordinary_button)
			continue
		var button: SkillSlotButton = SLOT_BUTTON.instantiate()
		button.theme_type_variation = &"CatalogSlot"
		button.custom_minimum_size = Vector2(0, 124)
		slot_list.add_child(button)
		button.pressed.connect(select_slot.bind(index))
		slots.append(button)
	# Display order does not change stable saved slot IDs or charge routing.
	for kind: Constants.SkillKind in [Constants.SkillKind.ATTACK, Constants.SkillKind.ULTIMATE,
			Constants.SkillKind.PET, Constants.SkillKind.SUPPORT]:
		for index: int in slots.size():
			if PD.player.skill_slots[index].kind == kind and slots[index] != ordinary_button:
				slot_list.move_child(slots[index], -1)


func _scroll_to_selection() -> void:
	for frame: int in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree() or not skill_catalog.has_entry(_selected_id):
		return
	catalog_scroll.ensure_control_visible(skill_catalog.entry_control(_selected_id))


func _refresh() -> void:
	for index: int in slots.size():
		var rule: SkillSlotData = PD.player.skill_slots[index]
		slots[index].configure(rule.skill, null if rule.trigger == Constants.SkillTrigger.CORRECT_ANSWER else rule,
			catalog.skill_icon(rule.skill))
		slots[index].set_pressed_no_signal(index == _selected_slot)
	for id: String in skill_catalog.entry_ids():
		var skill_owned: bool = PD.campaign.owned_skill_ids.has(id)
		var known: bool = skill_owned or PD.campaign.unlocked_skill_ids.has(id)
		skill_catalog.refresh_entry(id, known, PD.player.is_skill_equipped(id), skill_owned)
	skill_catalog.select_entry(_selected_id)
	var selected: SkillData = DR.skill_by_id(_selected_id)
	skill_level_label.hide()
	if selected == null:
		skill_action.hide()
		skill_behavior.text = ""
		skill_behavior.hide()
		skill_description.configure(null)
		pet_skill_description.hide()
		pet_skill_description.configure(null)
		return
	var owned: bool = PD.campaign.owned_skill_ids.has(_selected_id)
	var unlocked: bool = owned or PD.campaign.is_content_unlocked(selected)
	var player: CharacterData = PD.effective_stats
	skill_behavior.text = "" if unlocked else ProgressionUtils.unlock_text(selected, PD.campaign)
	skill_behavior.visible = not skill_behavior.text.is_empty()
	var attack: int = player.value("strength")
	var stats: Dictionary[int, int] = {Constants.CombatStat.STRENGTH: attack,
		Constants.CombatStat.MAGIC: player.value("magic")}
	var skill_level: int = PD.player.skill_level(selected)
	if owned and selected.can_upgrade:
		var experience: int = PD.player.skill_experience.get(selected.id, 0)
		var level_xp: int = selected.experience_per_level()
		skill_level_label.text = ProgressionUtils.level_label(skill_level)
		skill_level_label.show()
		skill_behavior.text = "Опыт %d/%d" % [experience % level_xp, level_xp]
		skill_behavior.show()
	skill_description.configure(selected.at_level(skill_level), attack, stats, unlocked, false, catalog.skill_icon(selected))
	var companion: PetData = catalog.companion(selected)
	var pet: PetData = companion if unlocked else null
	pet_skill_description.visible = pet != null
	var pet_skill: SkillData = pet.actor.skills[0] if pet != null else null
	pet_skill_description.configure(pet_skill, -1, {}, true, false, catalog.skill_icon(pet_skill))
	var assigned: SkillData = PD.player.skill_slots[_selected_slot].skill
	var equipped: bool = assigned != null and assigned.id == _selected_id
	var price: int = SkillPricing.purchase_price(selected.effects, companion)
	skill_action.text = "Назначить" if owned else ("Взять" if price == 0 else "Купить за %d" % price)
	skill_action.visible = unlocked and not equipped
	skill_action.icon = null if owned else preload("res://assets/battle/icons/rough/coin.png")
	skill_action.accessibility_name = skill_action.text if owned else "Купить за %d монет" % price
	var missing_money: int = maxi(0, price - PD.player.money)
	skill_action.accessibility_description = "Не хватает %d монет" % missing_money if not owned and missing_money > 0 else ""
	skill_action.disabled = equipped or (not owned and (missing_money > 0 or not unlocked))

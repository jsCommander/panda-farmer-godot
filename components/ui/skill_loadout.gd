class_name SkillLoadout extends HBoxContainer

# --- Constants ---

const TILE: PackedScene = preload("res://components/ui/catalog_tile.tscn")
const GROUP: PackedScene = preload("res://components/ui/catalog_group.tscn")
const SLOT_BUTTON: PackedScene = preload("res://components/ui/skill_slot_button.tscn")

# --- @onready ---

@onready var slot_list: VBoxContainer = %Slots
@onready var skill_action: Button = %SkillAction
@onready var skill_groups: VBoxContainer = %SkillGroups
@onready var catalog_scroll: ScrollContainer = %CatalogScroll
@onready var skill_name: Label = %SkillName
@onready var skill_icon: TextureRect = %SkillIcon
@onready var skill_behavior: Label = %SkillBehavior
@onready var skill_stats: SkillParameters = %SkillStats
@onready var ordinary_button: SkillSlotButton = %OrdinaryButton


# --- State ---

var _selected_slot: int = -1
var _selected_id: String = ""
var _buttons: Dictionary[String, CatalogTile] = {}
var _groups: Dictionary[String, CatalogGroup] = {}
var _selection: ButtonGroup = ButtonGroup.new()
var slots: Array[SkillSlotButton] = []

# --- Lifecycle ---

func _ready() -> void:
	_build_slots()
	ordinary_button.pressed.connect(_on_ordinary_pressed)
	skill_action.pressed.connect(_on_action_pressed)
	SB.player_changed.connect(_on_player_changed)
	select_slot(0)


# --- Handlers ---

func _on_ordinary_pressed() -> void:
	for index: int in PD.player.skill_slots.size():
		if PD.player.skill_slots[index].trigger == Constants.SkillTrigger.CORRECT_ANSWER:
			select_slot(index)
			return


func _on_player_changed() -> void:
	if is_inside_tree():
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
	for child: Node in skill_groups.get_children():
		skill_groups.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_groups.clear()
	_add_group("", "Общее")
	for zone: ZoneData in DR.campaign.zones:
		_add_group(zone.id, zone.display_name)
	var skills: Array[SkillData] = DR.ordinary_attacks() if rule.trigger == Constants.SkillTrigger.CORRECT_ANSWER else DR.loadout_skills()
	skills.sort_custom(func(a: SkillData, b: SkillData) -> bool: return a.price < b.price)
	for skill: SkillData in skills:
		if not rule.accepts(skill):
			continue
		var tile: CatalogTile = TILE.instantiate()
		tile.custom_minimum_size = Vector2(112, 112)
		tile.show_ownership = true
		tile.button_group = _selection
		_groups[ProgressionUtils.zone_id(skill, DR.campaign)].add_entry(tile)
		tile.pressed.connect(select_skill.bind(skill.id))
		_buttons[skill.id] = tile
	for group: CatalogGroup in _groups.values():
		group.visible = group.entry_count() > 0
	if not _buttons.has(_selected_id) and not _buttons.is_empty():
		_selected_id = _buttons.keys()[0]
	_refresh()
	_scroll_to_selection.call_deferred()


func select_skill(id: String) -> void:
	_selected_id = id
	_refresh()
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
		button.custom_minimum_size = Vector2(0, 144)
		slot_list.add_child(button)
		button.pressed.connect(select_slot.bind(index))
		slots.append(button)
	# Keep the approved attack / ultimate / support visual order, without fixing the count.
	for index: int in slots.size():
		if PD.player.skill_slots[index].kind == Constants.SkillKind.SUPPORT:
			slot_list.move_child(slots[index], -1)


func _add_group(id: String, title: String) -> void:
	var group: CatalogGroup = GROUP.instantiate()
	skill_groups.add_child(group)
	group.configure(title, 4)
	_groups[id] = group


func _scroll_to_selection() -> void:
	for frame: int in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree() or not _buttons.has(_selected_id):
		return
	catalog_scroll.ensure_control_visible(_groups[ProgressionUtils.zone_id(DR.skills[_selected_id], DR.campaign)].heading)
	catalog_scroll.ensure_control_visible(_buttons[_selected_id])


func _refresh() -> void:
	for index: int in slots.size():
		var rule: SkillSlotData = PD.player.skill_slots[index]
		slots[index].configure(rule.skill, null if rule.trigger == Constants.SkillTrigger.CORRECT_ANSWER else rule)
		slots[index].set_pressed_no_signal(index == _selected_slot)
	for id: String in _buttons:
		var skill: SkillData = DR.skills[id]
		var skill_owned: bool = PD.campaign.owned_skill_ids.has(id)
		var known: bool = skill_owned or PD.campaign.is_content_unlocked(skill)
		_buttons[id].configure(skill.icon_texture, skill.display_name, not known,
			PD.player.is_skill_equipped(id), skill_owned, true)
		_buttons[id].set_pressed_no_signal(id == _selected_id)
	var selected: SkillData = DR.skills.get(_selected_id)
	if selected == null:
		skill_action.hide()
		skill_name.text = "Нет подходящих навыков"
		skill_icon.texture = null
		skill_behavior.text = ""
		skill_stats.configure(null)
		return
	var owned: bool = PD.campaign.owned_skill_ids.has(_selected_id)
	var unlocked: bool = owned or PD.campaign.is_content_unlocked(selected)
	skill_name.text = selected.display_name
	skill_icon.texture = selected.icon_texture
	skill_icon.material = null if unlocked else CatalogTile.CONCEALED
	var player: CharacterData = PD.effective_stats
	skill_behavior.text = SkillText.behavior(selected) if unlocked else ProgressionUtils.unlock_text(selected, DR.campaign)
	var attack: int = player.value("strength")
	var stats: Dictionary[int, int] = {Constants.CombatStat.STRENGTH: attack,
		Constants.CombatStat.MAGIC: player.value("magic"),
		Constants.CombatStat.SUMMONING: player.value("summoning")}
	skill_stats.configure(selected, attack, stats, unlocked)
	var assigned: SkillData = PD.player.skill_slots[_selected_slot].skill
	var equipped: bool = assigned != null and assigned.id == _selected_id
	skill_action.text = "Назначить" if owned else ("Взять" if selected.price == 0 else "Купить за %d" % selected.price)
	skill_action.visible = unlocked and not equipped
	skill_action.icon = null if owned else preload("res://assets/battle/icons/rough/coin.png")
	skill_action.accessibility_name = skill_action.text if owned else "Купить за %d монет" % selected.price
	var missing_money: int = maxi(0, selected.price - PD.player.money)
	skill_action.tooltip_text = "Не хватает %d монет" % missing_money if not owned and missing_money > 0 else ""
	skill_action.disabled = equipped or (not owned and (missing_money > 0 or not unlocked))

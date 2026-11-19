class_name SkillLoadout extends HBoxContainer

# --- Constants ---

const TILE: PackedScene = preload("res://components/ui/catalog_tile.tscn")
const GROUP: PackedScene = preload("res://components/ui/catalog_group.tscn")

# --- @onready ---

@onready var slots: Array[SkillSlotButton] = [%Slot1Button, %Slot2Button, %Slot3Button]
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

# --- Lifecycle ---

func _ready() -> void:
	for index: int in slots.size():
		slots[index].pressed.connect(select_slot.bind(index))
	ordinary_button.pressed.connect(select_slot.bind(-1))
	skill_action.pressed.connect(_on_action_pressed)
	SB.profile_changed.connect(_on_profile_changed)
	select_slot(-1)


# --- Handlers ---

func _on_profile_changed() -> void:
	if is_inside_tree():
		_refresh()


func _on_action_pressed() -> void:
	if _selected_slot == -1 or PD.profile.owned_skills.has(_selected_id):
		SB.skill_equip_requested.emit(_selected_slot, _selected_id)
	else:
		SB.skill_purchase_requested.emit(_selected_id)

# --- Public ---

func select_slot(index: int) -> void:
	_selected_slot = index
	_selected_id = PD.profile.ordinary_attack if index == -1 else PD.profile.skill_slots[index]
	for child: Node in skill_groups.get_children():
		skill_groups.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_groups.clear()
	_add_group("", "Общее")
	for zone: ZoneData in DR.campaign.zones:
		_add_group(zone.id, zone.display_name)
	var skills: Array[SkillData] = DR.ordinary_attacks() if index == -1 else DR.loadout_skills()
	skills.sort_custom(func(a: SkillData, b: SkillData) -> bool: return a.price < b.price)
	for skill: SkillData in skills:
		if index != -1 and skill.slot.kind != index:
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
	_refresh()
	_scroll_to_selection.call_deferred()


func select_skill(id: String) -> void:
	_selected_id = id
	_refresh()
	_scroll_to_selection.call_deferred()


# --- Private ---

func _add_group(id: String, title: String) -> void:
	var group: CatalogGroup = GROUP.instantiate()
	skill_groups.add_child(group)
	group.configure(title, 6)
	_groups[id] = group


func _scroll_to_selection() -> void:
	for frame: int in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree():
		return
	catalog_scroll.ensure_control_visible(_groups[ProgressionUtils.zone_id(DR.skills[_selected_id], DR.campaign)].heading)
	catalog_scroll.ensure_control_visible(_buttons[_selected_id])


func _refresh() -> void:
	for index: int in slots.size():
		slots[index].configure(DR.skills[PD.profile.skill_slots[index]], DR.campaign.skill_slots[index])
		slots[index].set_pressed_no_signal(index == _selected_slot)
	ordinary_button.configure(DR.skills[PD.profile.ordinary_attack], null)
	ordinary_button.set_pressed_no_signal(_selected_slot == -1)
	for id: String in _buttons:
		var skill: SkillData = DR.skills[id]
		var skill_owned: bool = skill.ordinary_attack or PD.profile.owned_skills.has(id)
		var known: bool = skill_owned or PD.profile.is_content_unlocked(skill, DR.campaign)
		_buttons[id].configure(skill.icon_texture, skill.display_name, not known,
			PD.profile.skill_slots.has(id) or PD.profile.ordinary_attack == id, skill_owned, true)
		_buttons[id].set_pressed_no_signal(id == _selected_id)
	var selected: SkillData = DR.skills[_selected_id]
	var owned: bool = selected.ordinary_attack or PD.profile.owned_skills.has(_selected_id)
	var unlocked: bool = owned or PD.profile.is_content_unlocked(selected, DR.campaign)
	skill_name.text = selected.display_name
	skill_icon.texture = selected.icon_texture
	skill_icon.material = null if unlocked else CatalogTile.CONCEALED
	var base: BattleData = DR.campaign.zones[0].encounter
	skill_behavior.text = SkillText.behavior(selected) if unlocked else ProgressionUtils.unlock_text(selected, DR.campaign)
	var attack: int = base.hit_damage + EquipmentUtils.attack(PD.profile, DR.cosmetics)
	var stats: Dictionary[int, int] = {Constants.CombatStat.STRENGTH: attack,
		Constants.CombatStat.MAGIC: base.player.magic + EquipmentUtils.magic(PD.profile, DR.cosmetics),
		Constants.CombatStat.SUMMONING: base.player.summoning + EquipmentUtils.summoning(PD.profile, DR.cosmetics)}
	skill_stats.configure(selected, attack, stats, unlocked)
	var equipped: bool = PD.profile.ordinary_attack == _selected_id if _selected_slot == -1 else PD.profile.skill_slots[_selected_slot] == _selected_id
	skill_action.text = "Назначить" if owned else ("Взять" if selected.price == 0 else "Купить за %d" % selected.price)
	skill_action.visible = unlocked and not equipped
	skill_action.icon = null if owned else preload("res://assets/battle/icons/rough/coin.png")
	skill_action.accessibility_name = skill_action.text if owned else "Купить за %d монет" % selected.price
	var missing_coins: int = maxi(0, selected.price - PD.profile.coins)
	skill_action.tooltip_text = "Не хватает %d монет" % missing_coins if not owned and missing_coins > 0 else ""
	skill_action.disabled = equipped or (not owned and (missing_coins > 0 or not unlocked))
